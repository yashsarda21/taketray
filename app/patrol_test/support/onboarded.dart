import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';

/// An onboarded phone for the Patrol flows that start on Reels (D-136): the
/// app's onboarding flags are fixed at done, so it opens on Reels and never
/// on the welcome, whatever the phone's own database says (it is cleared
/// before each run). The flows of onboarding itself (Task 10) do not use it.
///
/// The practice guide counts as offered (`practiceGuideOffered`, D-222, F13),
/// so the start card never opens over these flows. A flow about the card
/// builds its own `FixedOnboarding(practiceGuideOffered: false)`, or uses the
/// real flags as `onboarding_test.dart` and `practice_guide_test.dart` do.
final List<Override> onboardedOverrides = [
  onboardingControllerProvider.overrideWith(
    () => FixedOnboarding(done: true, introPlayed: true, homeTipSeen: true),
  ),
];

/// An [OnboardingController] with fixed flags and no database: `build` gives
/// the flags it was made with, and each mark sets its flag in the state
/// without writing anything.
///
/// The unit tests have their own copy (`test/support/fixed_onboarding.dart`):
/// the Patrol and unit test trees import nothing from each other.
class FixedOnboarding extends OnboardingController {
  FixedOnboarding({
    required this.done,
    required this.introPlayed,
    required this.homeTipSeen,
    this.practiceGuideOffered = true,
  });

  final bool done;
  final bool introPlayed;
  final bool homeTipSeen;

  /// True unless a test is about the start card (R14-3): the tip tests then
  /// stay tip tests.
  final bool practiceGuideOffered;

  @override
  Future<OnboardingFlags> build() async => OnboardingFlags(
    done: done,
    introPlayed: introPlayed,
    homeTipSeen: homeTipSeen,
    practiceGuideOffered: practiceGuideOffered,
  );

  @override
  Future<void> finish() => _set(done: true);

  @override
  Future<void> markIntroPlayed() => _set(introPlayed: true);

  @override
  Future<void> markHomeTipSeen() => _set(homeTipSeen: true);

  @override
  Future<void> markPracticeGuideOffered() => _set(practiceGuideOffered: true);

  Future<void> _set({
    bool? done,
    bool? introPlayed,
    bool? homeTipSeen,
    bool? practiceGuideOffered,
  }) async {
    await future;
    final now = state.requireValue;
    state = AsyncData(
      OnboardingFlags(
        done: done ?? now.done,
        introPlayed: introPlayed ?? now.introPlayed,
        homeTipSeen: homeTipSeen ?? now.homeTipSeen,
        practiceGuideOffered: practiceGuideOffered ?? now.practiceGuideOffered,
      ),
    );
  }
}
