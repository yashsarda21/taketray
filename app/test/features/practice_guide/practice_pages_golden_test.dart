import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/router/routes.dart';

import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../editors/copy_support.dart';
import 'practice_pages_support.dart';

/// The hand-off page and the done page (D-218), in light and dark, and at
/// text 2x.
///
/// **macOS only, and not on CI** (D-61, D-97), like the other app screens:
/// the images are made with real text on the owner's Mac (`goldens/macos/`).
/// Make or update them with `tool/flutter test --update-goldens
/// test/features/practice_guide/practice_pages_golden_test.dart` from `app/`.
final bool _goldens =
    Platform.isMacOS && !Platform.environment.containsKey('CI');

void main() {
  Future<void> showPictures(WidgetTester tester) async {
    bool pending() => find
        .byType(Image)
        .evaluate()
        .map((e) => e.renderObject)
        .whereType<RenderImage>()
        .any((r) => r.image == null);
    for (var i = 0; i < 40 && (i < 8 || pending()); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await settleApp(tester);
  }

  Future<void> page(
    WidgetTester tester, {
    required String location,
    required String name,
    required Brightness brightness,
    double textScale = 1,
    Size size = const Size(360, 800),
  }) async {
    final rig = PracticeRig(reelHarness());
    // The four clips, in the order they were filmed: the prototype's street,
    // food, river and sunset stand-ins in four different colours.
    final colours = [
      for (final (from, to) in [
        (const Color(0xFF3A6EA5), const Color(0xFF1B2A41)),
        (const Color(0xFFC06C3A), const Color(0xFF3B1F14)),
        (const Color(0xFF4E8B5F), const Color(0xFF16301F)),
        (const Color(0xFFB5513E), const Color(0xFF4A1F2E)),
      ])
        (await tester.runAsync(() => flatPicture(from, to)))!,
    ];
    await rig.setUp(tester, colours: colours);
    await pumpPracticePage(
      tester,
      rig,
      location: location,
      brightness: brightness,
      textScale: textScale,
      size: size,
      settle: false,
    );
    await showPictures(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/macos/$name.png'),
    );
  }

  for (final (brightness, mode) in [
    (Brightness.light, 'light'),
    (Brightness.dark, 'dark'),
  ]) {
    for (final pick in [EditorPick.capcut, EditorPick.vn, EditorPick.other]) {
      testApp('hand-off, ${pick.name}, $mode', (tester) async {
        await page(
          tester,
          location: Routes.practiceSendOf(pick),
          name: 'practice_send_${pick.name}_$mode',
          brightness: brightness,
        );
      }, skip: !_goldens);
    }

    testApp('hand-off, CapCut, 2x, $mode', (tester) async {
      await page(
        tester,
        location: Routes.practiceSendOf(EditorPick.capcut),
        name: 'practice_send_capcut_2x_$mode',
        brightness: brightness,
        textScale: 2,
      );
    }, skip: !_goldens);

    testApp('done, $mode', (tester) async {
      await page(
        tester,
        location: Routes.practiceDone,
        name: 'practice_done_$mode',
        brightness: brightness,
      );
    }, skip: !_goldens);

    testApp('done, 2x, $mode', (tester) async {
      await page(
        tester,
        location: Routes.practiceDone,
        name: 'practice_done_2x_$mode',
        brightness: brightness,
        textScale: 2,
      );
    }, skip: !_goldens);
  }
}
