import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';
import 'package:taketray/features/subscription/views/free_week_sheet.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/onboarding_redirect.dart';
import 'package:taketray/router/popup_route_tracker.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

// Which moment, and whether it showed or waited (and for what): never a
// price, a date or anything of a purchase (D-10).
final Logger _log = Logger('subscriptionMoments');

/// The free-week moments that need the whole app in view (D-237, R15-11,
/// R15-19), above the router in the app's `builder`, beside
/// `LaunchActionsListener`; it shows [child] unchanged and draws nothing
/// itself.
///
/// - **The free-week sheet** (hub 42): when a tagging session that tagged
///   ended and the person is in the free week (`FreeWeekMoments.sheetDue`),
///   once. It waits until Reels or To tag is the screen in front (the router's
///   location is `/reels` or `/to-tag`), no popup route is open and onboarding
///   is done, and it never shows during a practice run. The flag is marked
///   when the sheet closes, by any way; **See plans** then opens Plans (from
///   `offer`).
/// - **Plans once** (R15-19): when the free week has ended (`ended`, never
///   `lapsed` or `pending`), once, at the first frame after onboarding is
///   known done and on every resume, never during a practice run (it waits
///   for the run's end) and never when Plans is already open. It waits for
///   Google Play's answer, at most `firstCheckLimit`, so a payer is never
///   shown Plans (F17); if Play did not answer, it tries again at the next
///   resume. The flag is marked when the route is pushed.
/// - **A pending payment that completes later** (`pendingCompleted`, R15-11):
///   the root snack "Your subscription is active", and Plans closes if it is
///   on top. It is followed here, above every page, because the stream is
///   broadcast: a page that was not listening would lose the event.
class SubscriptionMomentsHost extends ConsumerStatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SubscriptionMomentsHost> createState() =>
      _SubscriptionMomentsHostState();
}

class _SubscriptionMomentsHostState
    extends ConsumerState<SubscriptionMomentsHost> {
  late final PopupRouteTracker _popups;
  late final OnboardingGate _onboarding;
  late final GoRouter _router;
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<void>? _pending;

  /// The sheet is on screen, or its answer is being acted on.
  bool _showing = false;

  /// Plans-once is being worked out (waiting for Play, or pushing).
  bool _plansRunning = false;

  /// Whether the plans-once look is wanted again as soon as the app is ready
  /// (it came while onboarding was not done, or a practice run was on).
  bool _plansOwed = true;

  @override
  void initState() {
    super.initState();
    _popups = ref.read(popupRouteTrackerProvider)..addListener(_popupsChanged);
    _onboarding = ref.read(onboardingGateProvider)
      ..addListener(_onboardingChanged);
    _router = ref.read(appRouterProvider);
    _router.routerDelegate.addListener(_checkSoon);
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_plansOnce(resumed: true)),
    );
    // The events' own provider, not the controller: a rebuild of the
    // controller must not end this listening (D-241).
    _pending = ref
        .read(pendingCompletedEventsProvider)
        .stream
        .listen((_) => _paymentCompleted());
    ref
      ..listenManual(freeWeekMomentsProvider, (_, _) => _checkSoon())
      ..listenManual(entitlementControllerProvider, (_, _) => _checkSoon())
      ..listenManual(practiceRunnerProvider, (was, run) {
        if (run != null) return;
        // The run is over: what waited for it comes now.
        _checkSoon();
        unawaited(_plansOnce(resumed: true));
      });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _check();
      unawaited(_plansOnce(resumed: false));
    });
  }

  @override
  void dispose() {
    _popups.removeListener(_popupsChanged);
    _onboarding.removeListener(_onboardingChanged);
    _router.routerDelegate.removeListener(_checkSoon);
    _lifecycle.dispose();
    unawaited(_pending?.cancel());
    super.dispose();
  }

  /// Onboarding is done and no practice run is on: the moments may show.
  bool get _ready =>
      _onboarding.value?.done == true &&
      ref.read(practiceRunnerProvider) == null;

  /// Where the person is, a pushed route (Plans) included.
  String get _path => _router.state.uri.path;

  void _popupsChanged() {
    if (!_popups.isOpen) _checkSoon();
  }

  /// The flags changed: once onboarding is done, whatever waited for it
  /// comes (Plans once is the first frame's after that).
  void _onboardingChanged() {
    if (_onboarding.value?.done != true) return;
    _checkSoon();
    if (_plansOwed) unawaited(_plansOnce(resumed: false));
  }

  /// Looks once the call that told us is over: a pop is still inside the
  /// navigator when its observers are told, and a build is no time to push.
  void _checkSoon() => scheduleMicrotask(_check);

  // The free-week sheet --------------------------------------------------

  /// Looks at whether the sheet may show now. A sheet that may show waits one
  /// frame first and is looked at again ([settled]): the router may be in the
  /// middle of changing its pages (onboarding has just ended), and a sheet
  /// pushed then would be taken away with the page under it, closing at once
  /// and spending the flag.
  void _check({bool settled = false}) {
    if (!mounted || _showing || !_ready) return;
    if (!ref.read(freeWeekMomentsProvider.notifier).sheetDue) return;
    if (_popups.isOpen) {
      _log.info('The free-week sheet waits: a popup is open');
      return;
    }
    final path = _path;
    if (path != Routes.reels && path != Routes.toTag) {
      _log.info('The free-week sheet waits: a tab is not in front');
      return;
    }
    final overlay = _router.routerDelegate.navigatorKey.currentState?.overlay;
    if (overlay == null) {
      // The router is not on screen yet (a practice run just ended and the
      // app is swapping back): look again after the next frame.
      _log.info('The free-week sheet waits: no navigator yet');
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _check())
        ..ensureVisualUpdate();
      return;
    }
    _showing = true;
    if (!settled) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          _showing = false;
          _check(settled: true);
        })
        ..ensureVisualUpdate();
      return;
    }
    unawaited(_showSheet(overlay.context));
  }

  Future<void> _showSheet(BuildContext context) async {
    final moments = ref.read(freeWeekMomentsProvider.notifier);
    try {
      _log.info('The free-week sheet shows');
      final seePlans = await showFreeWeekSheet(context);
      // Marked when it closes, by any way (D-237): a kill while it is open
      // shows it again after the next session that tags.
      await moments.markSheetShown();
      _log.info(
        'The free-week sheet closed (${seePlans ? 'plans' : 'got it'})',
      );
      if (seePlans && mounted) {
        unawaited(_router.push<void>(Routes.plansFrom(PlansFrom.offer)));
      }
    } finally {
      _showing = false;
    }
  }

  // Plans once ------------------------------------------------------------

  Future<void> _plansOnce({required bool resumed}) async {
    if (!mounted || _plansRunning) return;
    if (!_ready) {
      _plansOwed = true;
      _log.info('Plans once waits: onboarding or a practice run');
      return;
    }
    _plansRunning = true;
    try {
      final moments = ref.read(freeWeekMomentsProvider.notifier);
      final flags = await ref.read(freeWeekMomentsProvider.future);
      if (flags.plansAtEndShown) {
        _plansOwed = false;
        return;
      }
      // F17: Google Play's answer first (bounded), so a payer is never shown
      // Plans, and a week that ended while the app was away is seen.
      final controller = ref.read(entitlementControllerProvider.notifier);
      final entitlement = resumed
          ? await controller.afterCheck()
          : await controller.afterFirstCheck();
      if (!mounted) return;
      if (!_ready) {
        _plansOwed = true;
        _log.info('Plans once waits: onboarding or a practice run');
        return;
      }
      _plansOwed = false;
      if (entitlement.state != PlanState.ended) return;
      if (!entitlement.confirmed) {
        _log.info('Plans once waits: Google Play has not answered');
        return;
      }
      if (_path == Routes.plans) {
        _log.info('Plans once waits: Plans is open');
        return;
      }
      _log.info('Plans once opens');
      await moments.markPlansAtEndShown();
      if (!mounted) return;
      unawaited(_router.push<void>(Routes.plansFrom(PlansFrom.ended)));
    } finally {
      _plansRunning = false;
    }
  }

  // A pending payment that completed --------------------------------------

  void _paymentCompleted() {
    if (!mounted) return;
    _log.info('A pending payment completed');
    final messenger = ref.read(rootMessengerKeyProvider).currentState;
    if (messenger != null) {
      showTtSnackOn(
        messenger,
        message: AppLocalizations.of(context).restoreActive,
        icon: Symbols.check_circle_rounded,
      );
    }
    if (_path == Routes.plans) {
      if (_router.canPop()) {
        _router.pop();
      } else {
        _router.go(Routes.reels);
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
