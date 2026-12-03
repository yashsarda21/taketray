import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/app.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/data/repositories/reels_repository.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/models/reel.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';
import 'package:taketray/features/subscription/views/free_week_sheet.dart';
import 'package:taketray/features/subscription/views/plans_screen.dart';
import 'package:taketray/features/tagging/view_models/tag_session_controller.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_hold.dart';
import '../../support/fake_video_player.dart';
import '../../support/reel_videos.dart';
import '../../support/vm_harness.dart';

/// Friday 9 October 2026, 10:00 UTC: the day the free week of these tests
/// starts, and (unless a test moves it) "now".
final DateTime momentsT0 = DateTime.utc(2026, 10, 9, 10);

/// The whole app over a harness for the free-week moments (D-237): the real
/// entitlement and the real moments, a fake Google Play, fake players, and
/// the free week starting at [momentsT0].
///
/// Everything is in real time for the database (`settle`) and in test time
/// for the frames, as the tag player's own whole-app tests do.
class MomentsApp {
  MomentsApp(
    this.tester, {
    DateTime? now,
    OnboardingController Function()? onboarding,
  }) : h = VmHarness(
         now: now ?? momentsT0,
         moments: FreeWeekMoments.new,
         onboarding: onboarding,
       ),
       holds = FakeHolds() {
    platform = FakeVideoPlayerPlatform.install();
  }

  final WidgetTester tester;
  final VmHarness h;
  final FakeHolds holds;
  late final FakeVideoPlayerPlatform platform;

  GoRouter get router =>
      GoRouter.of(tester.element(find.byType(Scaffold).first));

  PhoneStateRepository get phone =>
      h.container.read(phoneStateRepositoryProvider);

  Future<T> real<T>(Future<T> Function() job) async =>
      (await tester.runAsync(job)) as T;

  /// Runs the frames of the app with real time between them for the
  /// database; the skeletons loop, so it never settles.
  Future<void> frames([int count = 30]) async {
    for (var i = 0; i < count; i++) {
      await tester.runAsync(settle);
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  /// The free week started [ago] before the harness's now.
  Future<void> weekStartedAgo(Duration ago) => real(
    () => phone.debugSetFreeWeek(
      h.media.clock.now().subtract(ago),
      now: h.media.clock.now(),
    ),
  );

  /// Starts the app. [overrides] come last (a test's own).
  Future<void> pump({List<Override> overrides = const []}) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...h.appOverrides,
          holdTimerProvider.overrideWithValue(holds.call),
          ...overrides,
        ],
        child: const TakeTrayApp(),
      ),
    );
    await frames();
  }

  /// [count] clips in To tag, a minute apart; the ids in order.
  Future<List<int>> waiting(int count) => real(
    () => h.media.store([for (var i = 1; i <= count; i++) reelVideo(i)]),
  );

  Future<Reel> newReel(String name) =>
      real(() => h.container.read(reelsRepositoryProvider).create(name));

  Finder chip(String name) => find.byWidgetPredicate(
    (w) => w is TtReelChip && w.name == name,
    description: 'the "$name" chip',
  );

  Finder get skip => find.byWidgetPredicate(
    (w) => w is TtRailButton && w.label == 'Skip',
    description: 'the Skip rail button',
  );

  Finder get closePlayer => find.byWidgetPredicate(
    (w) => w is TtIconButton && w.semanticLabel == 'Close tagging',
    description: 'the Close tagging button',
  );

  /// The tag player, pushed over the tab that is in front, as To tag does.
  Future<void> openPlayer() async {
    unawaited(router.push<void>('/to-tag/play'));
    await frames();
  }

  /// Taps the chip of reel [name], lets the hold end and the tag land.
  Future<void> tagInto(String name) async {
    await tester.tap(chip(name));
    await tester.pump();
    holds.fireAll();
    await frames();
  }

  Future<void> skipClip() async {
    await tester.tap(skip);
    await frames();
  }

  /// Closes the player with its Close button.
  Future<void> close() async {
    await tester.tap(closePlayer);
    await frames();
  }

  /// A session in the player that tags [count] clips into [reel], then
  /// closes it with its Close button.
  Future<void> sessionTagging(int count, {String reel = 'Goa'}) async {
    await openPlayer();
    for (var i = 0; i < count; i++) {
      await tagInto(reel);
    }
    await close();
  }

  /// TakeTray goes to the background and comes back, as Android reports it.
  void resume() {
    final binding = TestWidgetsFlutterBinding.instance;
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);
  }

  /// A day's worth of time passes: the phone's clock moves, and the app's
  /// timers (the end of the free week) run.
  Future<void> pass(Duration time) async {
    h.media.clock.advance(time);
    await tester.pump(time);
    await frames(5);
  }

  /// The app's own container.
  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(TakeTrayApp)));

  /// What the app's entitlement is now.
  Entitlement get entitlement =>
      ProviderScope.containerOf(tester.element(find.byType(TakeTrayApp)))
          .read(entitlementControllerProvider)
          .requireValue;

  Finder get sheet => find.byType(FreeWeekSheet);
  Finder get plans => find.byType(PlansScreen);

  /// Where Plans was opened from, when it is on screen.
  PlansFrom? get plansFrom => tester.widgetList<PlansScreen>(plans).isEmpty
      ? null
      : tester.widget<PlansScreen>(plans).from;

  /// The current location's path.
  String get path => router.state.uri.path;

  Finder button(String label) => find.byWidgetPredicate(
    (w) => w is TtButton && w.label == label,
    description: 'the "$label" button',
  );

  Future<void> tapButton(String label) async {
    await tester.tap(button(label));
    await frames();
  }
}
