import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/settings/views/settings_rows/help_group.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_video_player.dart';
import '../../support/fixed_onboarding.dart';
import '../../support/pump_screen.dart';
import '../../support/test_app.dart';
import 'practice_support.dart';

/// The start card, the Help group's Replay row and Home's tip after Skip
/// (D-222), light and dark, and the card at text 2x.
///
/// **macOS only, and not on CI** (D-61, D-97), like the other app screens:
/// the images are made with real text on the owner's Mac (`goldens/macos/`).
/// Make or update them with `tool/flutter test --update-goldens
/// test/features/practice_guide/practice_start_golden_test.dart` from `app/`.
final bool _goldens =
    Platform.isMacOS && !Platform.environment.containsKey('CI');

OnboardingController _justSetUp() => FixedOnboarding(
  done: true,
  introPlayed: true,
  homeTipSeen: false,
  practiceGuideOffered: false,
);

Future<PracticeHarness> _home(
  WidgetTester tester, {
  required Brightness brightness,
  double text = 1,
}) {
  FakeVideoPlayerPlatform.install();
  tester.view
    ..physicalSize = const Size(360, 800) * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final dispatcher = tester.platformDispatcher;
  if (text != 1) {
    dispatcher.textScaleFactorTestValue = text;
    addTearDown(dispatcher.clearTextScaleFactorTestValue);
  }
  if (brightness == Brightness.dark) {
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
  }
  return PracticeHarness.pump(tester, onboarding: _justSetUp);
}

void main() {
  for (final (brightness, mode) in [
    (Brightness.light, 'light'),
    (Brightness.dark, 'dark'),
  ]) {
    testApp('the start card, $mode', skip: !_goldens, (tester) async {
      await _home(tester, brightness: brightness);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/macos/practice_start_$mode.png'),
      );
    });

    testApp('the start card, text 2x, $mode', skip: !_goldens, (tester) async {
      await _home(tester, brightness: brightness, text: 2);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/macos/practice_start_2x_$mode.png'),
      );
    });

    testWidgets('Settings, the Help group with Replay the guide, $mode', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const Scaffold(body: SingleChildScrollView(child: HelpGroup())),
        brightness: brightness,
        size: const Size(360, 400),
      );

      await expectLater(
        find.byType(HelpGroup),
        matchesGoldenFile('goldens/macos/settings_replay_$mode.png'),
      );
    }, skip: !_goldens);
  }

  testApp("Home's tip after Skip, light", skip: !_goldens, (tester) async {
    final p = await _home(tester, brightness: Brightness.light);
    await tester.tap(find.widgetWithText(TtButton, 'Skip'));
    await p.settle(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/macos/home_tip_after_skip_light.png'),
    );
  });
}
