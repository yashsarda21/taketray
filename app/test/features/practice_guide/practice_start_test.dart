import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/features/notifications/views/still_shooting_dialog.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/practice_guide/view_models/practice_guide_controller.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/practice_guide/views/practice_loop.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/settings/views/settings_screen.dart';
import 'package:taketray/features/shooting_mode/views/shooting_tip.dart';
import 'package:taketray/router/app_router.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_video_player.dart';
import '../../support/fixed_onboarding.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'practice_support.dart';

// The start card, Settings > Help > Replay the guide and the offer flag
// (Phase 14, D-222), on the whole app. Each test runs on a 360 x 800 phone.

const _title = 'Take a 2-minute practice run?';
const _body =
    'Film, tag and send to your editor, with 5 sample clips. Your own videos '
    "and reels aren't touched.";
const _foot = 'You can replay it any time from Settings.';
const _tipTitle = 'Going out to shoot?';
const _onTitle = 'Going out to film? Turn on Shooting mode first.';
const _closed = 'Guide closed. Replay it any time from Settings.';

const _phone = Size(360, 800);

/// Setup has just finished: done, the tip not seen, the guide not offered.
OnboardingController _justSetUp() => FixedOnboarding(
  done: true,
  introPlayed: true,
  homeTipSeen: false,
  practiceGuideOffered: false,
);

/// A phone where the card is not due until a test makes it due.
class _Late extends FixedOnboarding {
  _Late()
    : super(
        done: true,
        introPlayed: true,
        homeTipSeen: false,
        practiceGuideOffered: true,
      );

  /// The flags change but the card is still due.
  void touch() => state = const AsyncData(
    OnboardingFlags(
      done: true,
      introPlayed: false,
      homeTipSeen: false,
      practiceGuideOffered: false,
    ),
  );

  void becomeDue() => state = const AsyncData(
    OnboardingFlags(
      done: true,
      introPlayed: true,
      homeTipSeen: false,
      practiceGuideOffered: false,
    ),
  );
}

const _failed = "Couldn't start the practice run. Try again.";

/// How a [_FailingRunner] fails.
enum _Fail { returnsFalse, throws }

/// A runner whose `start` fails while [failing] is true: it answers false, or
/// throws an error that carries a path (only the type may reach the log).
class _FailingRunner extends PracticeRunner {
  _FailingRunner(this.how);

  final _Fail how;
  bool failing = true;
  int starts = 0;

  @override
  Future<bool> start(PracticeFrom from) {
    starts++;
    if (!failing) return super.start(from);
    if (how == _Fail.throws) throw StateError('/storage/secret/path');
    return Future.value(false);
  }
}

/// A bundle that refuses the bad take, the way a missing asset fails.
class _BrokenBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    if (key.contains('bad_take')) {
      return Future.error(FlutterError('Unable to load asset: "$key".'));
    }
    return rootBundle.load(key);
  }
}

/// A runner that counts the starts it is asked for.
class _CountingRunner extends PracticeRunner {
  final List<PracticeFrom> starts = [];

  @override
  Future<bool> start(PracticeFrom from) {
    starts.add(from);
    return super.start(from);
  }
}

Future<PracticeHarness> _pump(
  WidgetTester tester, {
  OnboardingController Function()? onboarding,
  VmHarness? vm,
  double text = 1,
  bool dark = false,
  Size phone = _phone,
  PracticeRunner Function()? runner,
}) {
  FakeVideoPlayerPlatform.install();
  tester.view
    ..physicalSize = phone * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final dispatcher = tester.platformDispatcher;
  if (text != 1) {
    dispatcher.textScaleFactorTestValue = text;
    addTearDown(dispatcher.clearTextScaleFactorTestValue);
  }
  if (dark) {
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
  }
  return PracticeHarness.pump(
    tester,
    vm: vm,
    runner: runner,
    onboarding: vm == null ? (onboarding ?? _justSetUp) : null,
  );
}

OnboardingFlags _flags(PracticeHarness p) =>
    p.real.read(onboardingControllerProvider).value!;

Finder get _card => find.text(_title);

/// The title of the coach note on screen.
String _noteTitle(WidgetTester tester) => tester
    .widget<TtCoachNote>(
      find.descendant(
        of: find.byKey(const ValueKey('tt-coach-note')),
        matching: find.byType(TtCoachNote),
      ),
    )
    .title;
Finder get _start => find.widgetWithText(TtButton, 'Start');
Finder get _skip => find.widgetWithText(TtButton, 'Skip');
Finder get _tip => find.byType(ShootingTip);

/// Taps [target] and lets the app settle.
Future<void> _tap(WidgetTester tester, PracticeHarness p, Finder target) async {
  await tester.tap(target);
  await p.settle(tester);
}

/// Waits until a run is on, after a start that began in the test's zone, and
/// until it has shown: the run is set before the app swaps to the practice
/// router, draws its Home and the first note, and before the offered flag is
/// written (the start does not wait for it). A test that looks at the screen
/// or the flags right after must not depend on how many frames and turns of
/// the real event loop that took, which a busy machine stretches.
///
/// Each wait is bounded (20 settles), so a start that fails, or one that
/// never shows, fails where the test asserts on it.
Future<void> _untilRun(WidgetTester tester, PracticeHarness p) async {
  bool shown() =>
      p.run != null &&
      find.byKey(const ValueKey('tt-coach-note')).evaluate().isNotEmpty &&
      _flags(p).practiceGuideOffered;
  // Bounded by real time, not by a count of settles: starting copies the
  // sample clips to the cache folder, which a slow CI machine can take
  // several seconds to do.
  final limit = DateTime.now().add(const Duration(seconds: 30));
  while (!shown() && DateTime.now().isBefore(limit)) {
    await p.settle(tester);
  }
}

void main() {
  testApp('setup ends: Home shows the start card, not the tip', (tester) async {
    final p = await _pump(tester);

    expect(find.byType(ReelsScreen), findsOneWidget);
    expect(_card, findsOneWidget);
    expect(find.text(_body), findsOneWidget);
    expect(_start, findsOneWidget);
    expect(_skip, findsOneWidget);
    expect(find.text(_foot), findsOneWidget);
    expect(find.byType(PracticeLoop), findsOneWidget);
    expect(tester.widget<PracticeLoop>(find.byType(PracticeLoop)).mini, isTrue);
    expect(_tip, findsNothing);
    expect(find.text(_tipTitle), findsNothing);
    // Showing the card marks nothing: only an answer does.
    expect(_flags(p).practiceGuideOffered, isFalse);
    expect(_flags(p).homeTipSeen, isFalse);
  });

  testApp('the card is a sheet with Start filled and large, Skip text', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.byType(TtSheet), findsOneWidget);
    final start = tester.widget<TtButton>(_start);
    final skip = tester.widget<TtButton>(_skip);
    expect(start.kind, TtButtonKind.filled);
    expect(start.size, TtButtonSize.large);
    expect(start.expand, isTrue);
    expect(skip.kind, TtButtonKind.text);
    expect(skip.expand, isTrue);
    // Both buttons keep a 48 dp target at 1x too.
    expect(tester.getRect(_start).height, greaterThanOrEqualTo(48));
    expect(tester.getRect(_skip).height, greaterThanOrEqualTo(48));
    // The title is the sheet's heading for a screen reader.
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(_card),
      matchesSemantics(
        label: _title,
        isHeader: true,
        textDirection: TextDirection.ltr,
      ),
    );
    handle.dispose();
  });

  testApp('Start: offered marked, the guide starts at step 1', (tester) async {
    final p = await _pump(tester);

    await _tap(tester, p, _start);
    await _untilRun(tester, p);

    expect(p.run, isNotNull);
    expect(p.run!.from, PracticeFrom.setup);
    expect(_flags(p).practiceGuideOffered, isTrue);
    // The tip is not seen: Finish and Skip decide that.
    expect(_flags(p).homeTipSeen, isFalse);
    expect(_card, findsNothing);
    expect(p.run!.container.read(practiceBeatProvider), PracticeBeat.on);
    expect(_noteTitle(tester), _onTitle);
  });

  testApp('Start twice, a frame apart: one start, and the page under the '
      'card is not popped (the route ignores taps while it slides away)', (
    tester,
  ) async {
    final counting = _CountingRunner();
    final p = await _pump(tester, runner: () => counting);

    await tester.tap(_start);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(_start, warnIfMissed: false);
    await p.settle(tester);
    await _untilRun(tester, p);

    expect(counting.starts, [PracticeFrom.setup]);
    expect(p.run, isNotNull);
  });

  testApp('Skip: offered marked, the card closes, the tip shows', (
    tester,
  ) async {
    final p = await _pump(tester);

    await _tap(tester, p, _skip);

    expect(_card, findsNothing);
    expect(p.run, isNull);
    expect(_flags(p).practiceGuideOffered, isTrue);
    expect(_flags(p).homeTipSeen, isFalse);
    expect(_tip, findsOneWidget);
    expect(find.text(_tipTitle), findsOneWidget);
  });

  group('a swipe down, a tap outside or Back: as Skip', () {
    final ways = <String, Future<void> Function(WidgetTester)>{
      'a swipe down on the handle': (tester) async {
        await tester.fling(
          find.byKey(const ValueKey('tt-sheet-handle')),
          const Offset(0, 500),
          1500,
        );
      },
      'a tap outside': (tester) async {
        await tester.tapAt(const Offset(180, 30));
      },
      'Back': (tester) async {
        await tester.binding.handlePopRoute();
      },
    };
    for (final MapEntry(key: how, value: act) in ways.entries) {
      testApp(how, (tester) async {
        final p = await _pump(tester);

        await act(tester);
        await p.settle(tester);

        expect(_card, findsNothing);
        expect(p.run, isNull);
        expect(_flags(p).practiceGuideOffered, isTrue);
        expect(find.text(_tipTitle), findsOneWidget);
      });
    }
  });

  testApp('the card shows again after a kill while it was open', (
    tester,
  ) async {
    // The phone's own storage, shared by both starts of the app: a real
    // onboarding controller, so what it reads is what the first start left.
    final vm = VmHarness(onboarding: OnboardingController.new);
    await vm.media.phoneState.markOnboardingDone();
    await vm.media.phoneState.markIntroPlayed();
    final first = await _pump(tester, vm: vm);
    expect(_card, findsOneWidget);

    // Killed with the card open: nothing was answered.
    await tester.pumpWidget(const SizedBox.shrink());
    first.real.dispose();
    expect(await vm.media.phoneState.practiceGuideOffered(), isFalse);
    expect(await vm.media.phoneState.homeTipSeen(), isFalse);

    final second = await _pump(tester, vm: vm);
    expect(_card, findsOneWidget, reason: 'the next Home asks again');
    expect(find.text(_tipTitle), findsNothing);

    // An answer is written to the phone: the next start shows the tip.
    await _tap(tester, second, _skip);
    await tester.pumpWidget(const SizedBox.shrink());
    second.real.dispose();
    expect(await vm.media.phoneState.practiceGuideOffered(), isTrue);

    final third = await _pump(tester, vm: vm);
    expect(_card, findsNothing);
    expect(find.text(_tipTitle), findsOneWidget);
    expect(_flags(third).practiceGuideOffered, isTrue);
  });

  testApp('someone who dismissed the tip before this phase never sees the '
      'card (R14-3)', (tester) async {
    final vm = VmHarness(onboarding: OnboardingController.new);
    await vm.media.phoneState.markOnboardingDone();
    await vm.media.phoneState.markIntroPlayed();
    await vm.media.phoneState.markHomeTipSeen();
    final p = await _pump(tester, vm: vm);

    expect(find.byType(ReelsScreen), findsOneWidget);
    expect(_card, findsNothing);
    expect(_tip, findsNothing);
    expect(_flags(p).practiceGuideOffered, isFalse);
    expect(_flags(p).startCardDue, isFalse);
  });

  testApp('setup not done: no card', (tester) async {
    final p = await _pump(
      tester,
      onboarding: () => FixedOnboarding(
        done: false,
        introPlayed: true,
        homeTipSeen: false,
        practiceGuideOffered: false,
      ),
    );

    expect(_card, findsNothing);
    expect(p.run, isNull);
  });

  group('the card never opens over a sheet or a dialog; it waits', () {
    testApp('over the New reel sheet', (tester) async {
      final p = await _pump(tester, onboarding: _Late.new);
      await _tap(tester, p, find.text('New'));
      expect(find.byType(TtSheet), findsOneWidget);

      (p.real.read(onboardingControllerProvider.notifier) as _Late).becomeDue();
      await p.settle(tester);
      expect(_card, findsNothing, reason: 'the sheet is in front');
      expect(find.byType(TtSheet), findsOneWidget);

      // Closing the sheet lets the card through.
      await tester.tapAt(const Offset(180, 30));
      await p.settle(tester);
      expect(_card, findsOneWidget);
      expect(_flags(p).practiceGuideOffered, isFalse);
    });

    testApp('over a dialog', (tester) async {
      final p = await _pump(tester, onboarding: _Late.new);
      unawaited(
        showStillShootingDialog(tester.element(find.byType(ReelsScreen))),
      );
      await p.settle(tester);
      expect(find.text('Still shooting?'), findsOneWidget);

      (p.real.read(onboardingControllerProvider.notifier) as _Late).becomeDue();
      await p.settle(tester);
      expect(_card, findsNothing, reason: 'the dialog is in front');

      await _tap(tester, p, find.text('Keep it on'));
      expect(_card, findsOneWidget);
    });

    testApp('while another tab is in front; it shows when Reels returns', (
      tester,
    ) async {
      final p = await _pump(tester, onboarding: _Late.new);
      p.real.read(appRouterProvider).go(Routes.settings);
      await p.settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);

      (p.real.read(onboardingControllerProvider.notifier) as _Late).becomeDue();
      await p.settle(tester);
      expect(_card, findsNothing, reason: 'Settings is in front');

      p.real.read(appRouterProvider).go(Routes.reels);
      await p.settle(tester);
      expect(_card, findsOneWidget);
    });

    testApp('one card only, however often it is checked', (tester) async {
      final p = await _pump(tester, onboarding: _Late.new);
      final late = p.real.read(onboardingControllerProvider.notifier) as _Late
        ..becomeDue();
      await p.settle(tester);
      expect(_card, findsOneWidget);

      // The flags change again while the card is open, and it is still due.
      late.touch();
      await p.settle(tester);

      expect(_card, findsOneWidget);
      expect(find.byType(TtSheet), findsOneWidget);
    });
  });

  group('a start that cannot start (R14-22)', () {
    // The card and Replay with a start that answers false or throws: the
    // offer stays unmarked, a short snack says so, the person stays where
    // they were, and a second try works.
    for (final how in _Fail.values) {
      testApp('Start on the card, start ${how.name}: not marked, the snack '
          'shows, the card asks again at the next Home', (tester) async {
        final logs = captureLogs();
        final vm = VmHarness(onboarding: OnboardingController.new);
        await vm.media.phoneState.markOnboardingDone();
        await vm.media.phoneState.markIntroPlayed();
        final runner = _FailingRunner(how);
        final p = await _pump(tester, vm: vm, runner: () => runner);
        expect(_card, findsOneWidget);

        await _tap(tester, p, _start);

        expect(runner.starts, 1);
        expect(p.run, isNull);
        expect(_card, findsNothing);
        expect(find.byType(ReelsScreen), findsOneWidget);
        expect(find.text(_failed), findsOneWidget);
        expect(_flags(p).practiceGuideOffered, isFalse);
        expect(await vm.media.phoneState.practiceGuideOffered(), isFalse);
        // No tip either: the guide was never offered.
        expect(_tip, findsNothing);
        if (how == _Fail.throws) {
          final text = logs.map((r) => r.message).join('\n');
          expect(text, contains('StateError'));
          expect(text, isNot(contains('/storage/secret')));
        }

        // The next Home asks again, and that start works.
        await tester.pumpWidget(const SizedBox.shrink());
        p.real.dispose();
        final second = await _pump(tester, vm: vm);
        expect(_card, findsOneWidget);
        await _tap(tester, second, _start);
        await _untilRun(tester, second);
        expect(second.run, isNotNull);
        expect(find.text(_failed), findsNothing);
      });

      testApp('Replay, start ${how.name}: not marked, the snack shows, '
          'Settings stays, and a second tap works at once', (tester) async {
        final logs = captureLogs();
        final runner = _FailingRunner(how);
        final p = await _pump(
          tester,
          onboarding: () => FixedOnboarding(
            done: true,
            introPlayed: true,
            homeTipSeen: true,
            practiceGuideOffered: false,
          ),
          runner: () => runner,
        );
        p.real.read(appRouterProvider).go(Routes.settings);
        await p.settle(tester);
        await tester.ensureVisible(find.text('Replay the guide'));

        await tester.tap(find.text('Replay the guide'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();

        expect(runner.starts, 1);
        expect(p.run, isNull);
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(find.text(_failed), findsOneWidget);
        expect(_flags(p).practiceGuideOffered, isFalse);
        if (how == _Fail.throws) {
          final text = logs.map((r) => r.message).join('\n');
          expect(text, contains('StateError'));
          expect(text, isNot(contains('/storage/secret')));
        }

        // The window was released: a tap in the same instant starts again.
        runner.failing = false;
        await tester.tap(find.text('Replay the guide'));
        await _untilRun(tester, p);
        expect(runner.starts, 2);
        expect(p.run, isNotNull);
        expect(_flags(p).practiceGuideOffered, isTrue);
      });
    }

    testApp('a sample copy that fails, from the card: the real runner answers '
        'false, the snack shows, nothing is marked', (tester) async {
      FakeVideoPlayerPlatform.install();
      tester.view
        ..physicalSize = _phone * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final p = await PracticeHarness.pump(
        tester,
        onboarding: _justSetUp,
        bundle: _BrokenBundle(),
      );

      await _tap(tester, p, _start);
      for (var i = 0; i < 20 && find.text(_failed).evaluate().isEmpty; i++) {
        await p.settle(tester);
      }

      expect(p.run, isNull);
      expect(p.practiceFolder.existsSync(), isFalse);
      expect(find.text(_failed), findsOneWidget);
      expect(_flags(p).practiceGuideOffered, isFalse);
    });
  });

  group('large text', () {
    testApp('at 2x: the loop and the footnote are hidden; Start and Skip are '
        'on screen, pinned under the scrolling text', (tester) async {
      await _pump(tester, text: 2, phone: const Size(360, 640));

      expect(find.byType(PracticeLoop), findsNothing);
      expect(find.text(_foot), findsNothing);
      expect(_card, findsOneWidget);
      expect(find.text(_body), findsOneWidget);
      for (final button in [_start, _skip]) {
        final rect = tester.getRect(button);
        expect(rect.bottom, lessThanOrEqualTo(640));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(360));
        expect(rect.height, greaterThanOrEqualTo(48));
      }
      expect(
        tester.getRect(_start).bottom,
        lessThanOrEqualTo(tester.getRect(_skip).top),
      );
      // The buttons are not in the text's scroll view.
      expect(
        find.ancestor(of: _start, matching: find.byType(SingleChildScrollView)),
        findsNothing,
      );
      expect(
        find.ancestor(of: _card, matching: find.byType(SingleChildScrollView)),
        findsOneWidget,
      );
    });

    testApp('on a short phone at 2x the buttons stay on screen and the text '
        'scrolls', (tester) async {
      await _pump(tester, text: 2, phone: const Size(360, 480));

      for (final button in [_start, _skip]) {
        expect(tester.getRect(button).bottom, lessThanOrEqualTo(480));
      }
      final before = tester.getTopLeft(_card).dy;
      await tester.drag(_card, const Offset(0, -200));
      await tester.pump();
      expect(tester.getTopLeft(_card).dy, lessThan(before));
      expect(_start, findsOneWidget);
      expect(tester.getRect(_start).bottom, lessThanOrEqualTo(480));
    });

    testApp('the loop and the footnote hide from text 1.5, not before', (
      tester,
    ) async {
      await _pump(tester, text: 1.4);
      expect(find.byType(PracticeLoop), findsOneWidget);
      expect(find.text(_foot), findsOneWidget);
    });

    testApp('at text 1.5 they are hidden', (tester) async {
      await _pump(tester, text: 1.5);
      expect(find.byType(PracticeLoop), findsNothing);
      expect(find.text(_foot), findsNothing);
      expect(_start, findsOneWidget);
    });
  });

  testApp('the card keeps the sheet padding: 24 dp at the sides', (
    tester,
  ) async {
    await _pump(tester);

    // The panel is the sheet less its 8 dp inset.
    final sheet = tester
        .getRect(find.byType(TtSheet))
        .deflate(TtMetrics.sheetInset);
    final text = tester.getRect(_card);
    expect(text.left - sheet.left, closeTo(24, 0.5));
    final start = tester.getRect(_start);
    expect(start.left - sheet.left, closeTo(24, 0.5));
    expect(sheet.right - start.right, closeTo(24, 0.5));
  });

  group('Settings > Help > Replay the guide', () {
    Future<void> toSettings(WidgetTester tester, PracticeHarness p) async {
      p.real.read(appRouterProvider).go(Routes.settings);
      await p.settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
    }

    testApp('starts at step 1; Skip guide returns to Settings', (tester) async {
      final p = await _pump(tester, onboarding: FixedOnboarding.onboarded);
      await toSettings(tester, p);

      await tester.ensureVisible(find.text('Replay the guide'));
      await tester.tap(find.text('Replay the guide'));
      await _untilRun(tester, p);

      expect(p.run, isNotNull);
      expect(p.run!.from, PracticeFrom.settings);
      expect(p.run!.container.read(practiceBeatProvider), PracticeBeat.on);
      expect(_noteTitle(tester), _onTitle);

      await _tap(tester, p, find.text('Skip guide'));
      for (var i = 0; i < 20 && p.run != null; i++) {
        await p.settle(tester);
      }

      expect(p.run, isNull);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text(_closed), findsOneWidget);
    });

    testApp('Replay marks the offer from Settings too, so the card never '
        'comes later (F21)', (tester) async {
      // A phone the guide was never offered on (the tip was dismissed before
      // this phase), where no card shows.
      final p = await _pump(
        tester,
        onboarding: () => FixedOnboarding(
          done: true,
          introPlayed: true,
          homeTipSeen: true,
          practiceGuideOffered: false,
        ),
      );
      await toSettings(tester, p);
      expect(_flags(p).practiceGuideOffered, isFalse);

      await tester.ensureVisible(find.text('Replay the guide'));
      await tester.tap(find.text('Replay the guide'));
      await _untilRun(tester, p);

      expect(p.run!.from, PracticeFrom.settings);
      expect(_flags(p).practiceGuideOffered, isTrue);
    });

    testApp('Replay twice fast: one run', (tester) async {
      final counting = _CountingRunner();
      final p = await _pump(
        tester,
        onboarding: FixedOnboarding.onboarded,
        runner: () => counting,
      );
      await toSettings(tester, p);

      await tester.ensureVisible(find.text('Replay the guide'));
      await tester.tap(find.text('Replay the guide'));
      await tester.tap(find.text('Replay the guide'), warnIfMissed: false);
      await _untilRun(tester, p);

      expect(counting.starts, [PracticeFrom.settings]);
      expect(p.run, isNotNull);
    });
  });
}
