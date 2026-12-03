import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:taketray/app/database_refresh.dart';
import 'package:taketray/app/media_lifecycle.dart';
import 'package:taketray/core/guarded.dart';
import 'package:taketray/core/locale.dart';
import 'package:taketray/data/background/background_sync.dart';
import 'package:taketray/data/background/debug_evening.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/data/repositories/settings_repository.dart';
import 'package:taketray/features/editors/views/copy_result_opener.dart';
import 'package:taketray/features/notifications/view_models/launch_actions.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/practice_guide/views/practice_coach_layer.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/subscription_moments_host.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/onboarding_redirect.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// Root widget: the TakeTray light and dark themes, following the system
/// (`themeMode` defaults to [ThemeMode.system]).
///
/// [LaunchActionsListener] sits under the router and opens the screen a
/// notification tap asks for (D-107). `CopyResultOpener` sits inside it and
/// opens the copy screen for a copy result nobody has seen, or a copy that
/// still runs, at the start and on resume (D-127). `SubscriptionMomentsHost`
/// sits inside that: the free-week sheet, Plans once when the week ends and
/// the snack for a pending payment that completed (D-237). [MediaLifecycle]
/// wraps the router: it applies shade actions and starts the zone sync, the
/// access checks and the scan at app start and on resume (D-75, D-106). The
/// app also starts `BackgroundSync` once, which writes the phone's copy of
/// the background state now (re-arming the job and the alarms) and after
/// every change (D-106). Then it reads the entitlement (D-230), which touches
/// the free week's clock and asks Google Play.
///
/// [DatabaseRefresh] wraps it all: on resume it re-reads the reels and
/// their references, which the share screen's engine may have written
/// (D-164).
///
/// While a practice run is on (D-219, R14-2), `MaterialApp.router` is given
/// the run's router (its delegate, parser, information provider and back
/// button dispatcher) instead of the real one, which stays alive underneath:
/// anything pushed on it meanwhile shows when the run ends. The `builder`
/// then puts the run's container ([UncontrolledProviderScope]), its silent
/// messenger, the coach scope and the coach overlay's slot round the
/// router; [LaunchActionsListener] and `CopyResultOpener` stay above, on the
/// real container. Every start first deletes a `<cache>/practice/` that a
/// killed run left behind (R14-18).
///
/// The first frame is held until the onboarding flags are read (D-136): the
/// system splash covers the read, so neither Reels nor the welcome shows
/// before the router knows which one is right. After [_firstFrameLimit] the
/// app stops waiting and shows the welcome; the media work, `BackgroundSync`
/// and `CopyResultOpener` start as always, onboarding or not.
class TakeTrayApp extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<TakeTrayApp> createState() => _TakeTrayAppState();
}

/// Debug builds only: `--dart-define=TAKETRAY_EVENING_IN_MINUTES=2` sets the
/// evening reminder to that many minutes from app start (the owner's hand
/// check of the real alarm; `applyDebugEvening`). 0 (the default) does
/// nothing, and a release build never reads it.
final Logger _debugLog = Logger('debugEvening');

const int _debugEveningInMinutes = int.fromEnvironment(
  'TAKETRAY_EVENING_IN_MINUTES',
);

/// How long the first frame waits for the onboarding flags (D-136). A read
/// takes milliseconds; this only bounds a database that hangs, so the user
/// never stares at the splash for ever.
const Duration _firstFrameLimit = Duration(seconds: 2);

// Flags and durations only (D-10).
final Logger _startLog = Logger('appStart');

// Error types only (D-10).
final Logger _sweepLog = Logger('practiceSweep');

class _TakeTrayAppState extends ConsumerState<TakeTrayApp> {
  late final OnboardingGate _onboarding;

  /// Whether this widget still holds Flutter's first frame.
  bool _holdingFirstFrame = false;
  Timer? _firstFrameTimer;

  @override
  void initState() {
    super.initState();
    // First: before the media work, the thumbnail prune or a run reads the
    // cache (R14-18).
    unawaited(_sweepPractice());
    _holdFirstFrame();
    if (kDebugMode && _debugEveningInMinutes > 0) {
      unawaited(_setDebugEvening());
    }
    ref.read(backgroundSyncProvider).start();
    // The first launch of this build touches the free week's clock; then
    // Google Play is asked (D-230).
    ref.read(entitlementControllerProvider);
  }

  /// Holds the first frame until the gate knows the flags, or until
  /// [_firstFrameLimit], whichever comes first.
  void _holdFirstFrame() {
    // Read first: if it throws, nothing is held yet, and `dispose` meets
    // neither an unassigned `_onboarding` nor a frame nobody releases.
    _onboarding = ref.read(onboardingGateProvider);
    WidgetsBinding.instance.deferFirstFrame();
    _holdingFirstFrame = true;
    if (_onboarding.value != null) {
      _allowFirstFrame();
      return;
    }
    _onboarding.addListener(_onOnboarding);
    _firstFrameTimer = Timer(_firstFrameLimit, _firstFrameTooLate);
  }

  void _onOnboarding() {
    if (_onboarding.value != null) _allowFirstFrame();
  }

  void _firstFrameTooLate() {
    _startLog.warning(
      'The onboarding flags took over ${_firstFrameLimit.inSeconds} s; '
      'showing the welcome',
    );
    _onboarding.stopWaiting();
    _allowFirstFrame();
  }

  /// Lets the first frame go, once: the binding asserts on a second call.
  void _allowFirstFrame() {
    if (!_holdingFirstFrame) return;
    _holdingFirstFrame = false;
    _firstFrameTimer?.cancel();
    _onboarding.removeListener(_onOnboarding);
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  void dispose() {
    // Taken down before the flags came (a test, a hot restart): a frame that
    // stays held would hold every later one too.
    _allowFirstFrame();
    super.dispose();
  }

  /// Deletes the sample copies of a run the app was killed in. The run's
  /// memory database died with the process.
  Future<void> _sweepPractice() =>
      guarded(_sweepLog, 'Sweeping a practice folder', () async {
        final cache = await ref.read(practiceCacheDirProvider.future);
        await PracticeSampleFiles.sweep(cache);
      });

  Future<void> _setDebugEvening() async {
    try {
      await applyDebugEvening(
        ref.read(settingsRepositoryProvider),
        inMinutes: _debugEveningInMinutes,
        now: DateTime.now(),
      );
    } on Object catch (error) {
      _debugLog.warning(
        'Setting the debug evening failed: ${error.runtimeType}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final run = ref.watch(practiceRunnerProvider);
    return DatabaseRefresh(
      child: MediaLifecycle(
        child: MaterialApp.router(
          onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
          routerConfig: run == null ? router : null,
          routerDelegate: run?.router.routerDelegate,
          routeInformationParser: run?.router.routeInformationParser,
          routeInformationProvider: run?.router.routeInformationProvider,
          backButtonDispatcher: run?.back,
          // The one root messenger, so a snack outlives its screen (D-85).
          scaffoldMessengerKey: ref.watch(rootMessengerKeyProvider),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          localeListResolutionCallback: resolvePhoneLocale,
          builder: (context, child) => LaunchActionsListener(
            child: CopyResultOpener(
              child: SubscriptionMomentsHost(
                child: run == null
                    ? child!
                    : _PracticeScope(run: run, child: child!),
              ),
            ),
          ),
          theme: TakeTrayTheme.light(),
          darkTheme: TakeTrayTheme.dark(),
          debugShowCheckedModeBanner: false,
        ),
      ),
    );
  }
}

/// What a practice run puts round the router (D-219): its own container,
/// its silent messenger (no snack shows in practice), the coach scope its
/// lit controls register with, and the coach layer (D-221), a sibling
/// painted above the router: over the practice's pages, sheets and dialogs,
/// never round them (the glass rule).
class _PracticeScope extends StatelessWidget {
  const new({required this.run, required this.child});

  final PracticeRun run;
  final Widget child;

  @override
  Widget build(BuildContext context) => UncontrolledProviderScope(
    container: run.container,
    child: PracticeSilentMessenger(
      key: run.messengerKey,
      child: TtCoachScope(
        targets: run.targets,
        child: Stack(children: [child, const PracticeCoachLayer()]),
      ),
    ),
  );
}

// Error types only (D-10).
final Logger _log = Logger('launchActions');

/// Opens the screen a notification tap asks for, for as long as the app lives
/// (D-107).
///
/// It listens to `BackgroundBridge.launchActions` once, in `initState`, and
/// stops in `dispose`; a rebuild never touches the subscription. The stream
/// is broadcast, so a tap that arrives while nobody listens is dropped: this
/// widget is the one place that must always be there, which is why it sits
/// above the navigator, in the app's `builder`, and not on a screen. The
/// first event is the tap the app was started with, taken once by the bridge.
///
/// A tap goes to its screen with `GoRouter.go` (the allow-list is
/// [routeFor]), after the current frame: the start action can arrive while
/// the first frame is being built. A tap waits for the onboarding flags, and
/// one that comes before onboarding is done is dropped (D-136), except
/// [LaunchAction.openReel], the share screen's Open reel (D-165): the newest
/// one is held in memory (never stored, so a kill forgets it) and opened once
/// when `onboardingGateProvider` reports done. A stream error (the start
/// action could not be read) is logged by type and the listener goes on.
class LaunchActionsListener extends ConsumerStatefulWidget {
  const new({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<LaunchActionsListener> createState() =>
      _LaunchActionsListenerState();
}

class _LaunchActionsListenerState extends ConsumerState<LaunchActionsListener> {
  StreamSubscription<Launch>? _subscription;
  late final OnboardingGate _gate;

  /// The newest `openReel` that came before onboarding was done (D-165):
  /// memory only, used up when it is opened.
  Launch? _held;

  @override
  void initState() {
    super.initState();
    _gate = ref.read(onboardingGateProvider)..addListener(_releaseHeld);
    _subscription = ref
        .read(backgroundBridgeProvider)
        .launchActions
        .listen(_open, onError: _failed);
  }

  @override
  void dispose() {
    _gate.removeListener(_releaseHeld);
    _held = null;
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  /// Taps are opened one after the other, in the order they came.
  late final LaunchQueue _queue = LaunchQueue(_openNow);

  void _open(Launch launch) => _queue.add(launch);

  Future<void> _openNow(Launch launch) async {
    // After the current frame: the start action can arrive while the first
    // frame is being built.
    await Future<void>.microtask(() {});
    if (!mounted) return;
    // During onboarding a tap is dropped, not kept for later (D-136): it must
    // not open a screen over onboarding, nor move the user off their step.
    // The start tap comes before the flags are read, so it waits for them.
    final flags = await ref.read(onboardingGateProvider).known();
    if (!mounted) return;
    if (!flags.done) {
      if (launch.action != LaunchAction.openReel) {
        _log.info('A tap during onboarding was dropped');
        return;
      }
      // The id only (D-10).
      _log.info('An openReel during onboarding was held: ${launch.reelId}');
      _held = launch;
      // Done may have come while the flags were awaited.
      _releaseHeld();
      return;
    }
    final reels = ref.read(reelsRepositoryProvider);
    final route = await routeFor(
      launch,
      (id) async => await reels.getById(id) != null,
    );
    if (!mounted) return;
    ref.read(appRouterProvider).go(route);
  }

  /// Opens the held `openReel`, once, when onboarding is done: through the
  /// queue, so it keeps its place among the taps.
  void _releaseHeld() {
    final held = _held;
    if (held == null || _gate.value?.done != true) return;
    _held = null;
    _open(held);
  }

  void _failed(Object error) {
    _log.warning('A launch action failed: ${error.runtimeType}');
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
