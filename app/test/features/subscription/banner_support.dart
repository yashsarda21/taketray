import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/clip_local_time.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/media_access/view_models/media_access_controller.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/reels/view_models/home_controller.dart';
import 'package:taketray/features/reels/view_models/reel_edit_state.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/references/view_models/shooting_references.dart';
import 'package:taketray/features/shooting_mode/view_models/shooting_mode_controller.dart';
import 'package:taketray/features/tagging/view_models/pending_clips.dart';
import 'package:taketray/features/tagging/view_models/to_tag_controller.dart';
import 'package:taketray/features/tagging/view_models/to_tag_times.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart';
import 'package:taketray/platform/billing_bridge.dart';

import '../../support/fake_billing_bridge.dart';
import '../../support/fixed_clock.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/fixed_onboarding.dart';
import '../../support/pump_screen.dart';
import '../../support/reel_summaries.dart';
import '../../support/reel_videos.dart';
import '../../support/view_model_fakes.dart';
import '../../support/vm_harness.dart';
import '../tagging/views/to_tag_actions_test.dart' show DbToTag;

/// Monday 12 October 2026, 10:00 UTC: the day the banner states of the hub
/// (screens 42 to 44) are on.
final DateTime bannerNow = DateTime.utc(2026, 10, 12, 10);

/// Local midnight of [bannerNow]'s day: what `localDayProvider` emits.
final DateTime bannerToday = DateTime(2026, 10, 12);

/// A free week on its [day]th day, as of [bannerNow]: day 4 is the week of
/// 9 to 16 October (hub 42's sheet), day 7 ends the next day (the banner).
Entitlement trialOnDay(int day) =>
    fixedEntitlement(PlanState.trial, at: bannerNow, day: day);

/// The free week ended a day before [bannerNow]; a payment still pending
/// after it (R15-20).
Entitlement pendingAfterTheWeek() => Entitlement(
  state: PlanState.pending,
  product: PlanProduct.monthly,
  freeWeek: FreeWeek(
    bannerNow.subtract(freeWeekLength + const Duration(days: 1)),
  ),
  seenAt: bannerNow,
  confirmed: true,
);

/// Reels with fake view models: three reels, Shooting mode off, nothing
/// waiting, the day [bannerToday] (or [localDay]).
Future<void> pumpReels(
  WidgetTester tester, {
  required Entitlement entitlement,
  Stream<DateTime>? localDay,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  List<Override> overrides = const [],
}) => pumpScreen(
  tester,
  const ReelsScreen(),
  overrides: [
    reelSummariesProvider.overrideWith(
      (ref) => Stream.value([
        testSummary(
          3,
          name: 'London Food',
          clipCount: 14,
          liveDurationMs: 330000,
        ),
        testSummary(
          2,
          name: 'Day 1 Vlog',
          status: ReelStatus.ready,
          clipCount: 9,
        ),
        testSummary(1, name: 'Empty one'),
      ]),
    ),
    shootingModeControllerProvider.overrideWith(
      () => FakeShooting(ShootingState.off),
    ),
    mediaAccessControllerProvider.overrideWith(
      () => FakeAccess(MediaAccessLevel.full),
    ),
    pendingClipsProvider.overrideWith((ref) => Stream.value(const <Clip>[])),
    firstShowableClipProvider.overrideWith((ref) => Stream.value(null)),
    reelEditorsProvider.overrideWith(
      (ref) => Stream.value(const <int, EditorApp>{}),
    ),
    referenceCountsProvider.overrideWith(
      (ref) => Stream.value(const <int, int>{}),
    ),
    shootingReferencesProvider.overrideWith((ref) => Stream.value(const [])),
    clockProvider.overrideWithValue(FixedClock(bannerNow)),
    // Google Play with the launch products: the banner names Monthly's price.
    billingBridgeProvider.overrideWithValue(FakeBillingBridge()),
    onboardingControllerProvider.overrideWith(FixedOnboarding.onboarded),
    thumbnailCacheForTests,
    ...overrides,
  ],
  entitlement: entitlement,
  localDay: localDay ?? Stream.value(bannerToday),
  brightness: brightness,
  textScale: textScale,
);

/// To tag over [h]'s database with [waiting] clips waiting (a minute apart).
Future<void> pumpToTag(
  WidgetTester tester,
  VmHarness h, {
  required Entitlement entitlement,
  int waiting = 3,
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) async {
  if (waiting > 0) {
    await tester.runAsync(
      () => h.media.store([for (var i = 1; i <= waiting; i++) reelVideo(i)]),
    );
  }
  await pumpScreen(
    tester,
    const ToTagScreen(),
    overrides: [
      ...h.appOverrides,
      toTagControllerProvider.overrideWith(DbToTag.new),
      toTagTimesProvider.overrideWith(
        (ref) async => const <int, ClipLocalTime>{},
      ),
      mediaAccessControllerProvider.overrideWith(
        () => FakeAccess(MediaAccessLevel.full),
      ),
    ],
    entitlement: entitlement,
    localDay: Stream.value(bannerToday),
    brightness: brightness,
    textScale: textScale,
    settle: false,
  );
  await tester.runAsync(settle);
  await tester.pump();
  await tester.pumpAndSettle();
  await tester.runAsync(settle);
  await tester.pump();
}
