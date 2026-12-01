import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:taketray/core/guarded.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/practice_guide/views/practice_start_sheet.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/popup_route_tracker.dart';
import 'package:taketray_ui/taketray_ui.dart';

// Error types only, never a path (D-10).
final Logger _log = Logger('practiceStart');

/// Shows the start card once on Home, when setup has just ended (D-222,
/// R14-3). It draws nothing.
///
/// The card is due when `OnboardingFlags.startCardDue` is true. It checks:
/// - after the first frame;
/// - when the flags change (setup ending);
/// - when whatever was in front of Reels goes away, a tab, a page, a sheet or
///   a dialog.
///
/// **Only when Reels is what the person is looking at**, as for "Still
/// shooting?" (`StillShootingPromptHost`): its tickers are on, its own route
/// is the current one and no popup route is open anywhere. A card that is
/// not due yet waits for the screen in front to go.
///
/// The answer: **Start** starts the run (`PracticeRunner.start` marks the
/// guide offered, for this origin and Settings' alike); **Skip**, a swipe
/// down, Back and a tap outside only mark it offered, so Home's tip shows.
/// Nothing is marked when the card shows: if the app is killed with the card
/// open, the next Home shows it again.
class PracticeStartHost extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<PracticeStartHost> createState() => _PracticeStartHostState();
}

class _PracticeStartHostState extends ConsumerState<PracticeStartHost> {
  late final PopupRouteTracker _popups;

  /// Whether Reels is in front as a screen (tickers on, its route current),
  /// as of the last dependency change. Popups are asked of [_popups].
  bool _screenInFront = true;

  /// The card is on screen, or its answer is being acted on.
  bool _showing = false;

  bool get _inFront => _screenInFront && !_popups.isOpen;

  @override
  void initState() {
    super.initState();
    _popups = ref.read(popupRouteTrackerProvider);
    _popups.addListener(_popupsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _popups.removeListener(_popupsChanged);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inFront =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    final returned = inFront && !_screenInFront;
    _screenInFront = inFront;
    // The first frame's own check covers the first time (`_screenInFront`
    // starts true).
    if (returned) _checkSoon();
  }

  /// A popup opened or closed. Only a close can let the card through.
  void _popupsChanged() {
    if (!_popups.isOpen) _checkSoon();
  }

  /// Checks once the call that told us is over: a pop is still inside the
  /// navigator when its observers are told, and a build is no time to push a
  /// route.
  void _checkSoon() => scheduleMicrotask(_check);

  void _check() {
    if (!mounted || _showing || !_inFront) return;
    final flags = ref.read(onboardingControllerProvider).value;
    if (flags == null || !flags.startCardDue) return;
    _showing = true;
    unawaited(_show());
  }

  Future<void> _show() async {
    // Looked up before the card: the answer may come after this screen has
    // gone.
    final runner = ref.read(practiceRunnerProvider.notifier);
    final onboarding = ref.read(onboardingControllerProvider.notifier);
    final messenger = rootMessengerOf(context);
    final failedText = AppLocalizations.of(context).guideStartFailed;
    try {
      final start = await showPracticeStartSheet(context);
      if (start ?? false) {
        // A run that cannot start (it answers false, or throws) marks
        // nothing: the card asks again at the next Home, and a short snack
        // says so now (R14-22). The person stays on Home.
        final started = await guarded(
          _log,
          'Starting the practice run',
          () => runner.start(PracticeFrom.setup),
        );
        if (started != true && messenger.mounted) {
          showTtSnackOn(messenger, message: failedText);
        }
      } else {
        await onboarding.markPracticeGuideOffered();
      }
    } finally {
      _showing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Setup ending changes the flags while Reels is already in front.
    ref.listen(onboardingControllerProvider, (_, _) => _checkSoon());
    return const SizedBox.shrink();
  }
}
