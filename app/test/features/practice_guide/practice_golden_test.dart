import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';

import '../../support/fake_video_player.dart';
import '../../support/test_app.dart';
import 'practice_support.dart';

/// The practice guide on the whole app, hub screens 47 to 53 (R14-16,
/// D-223): each state the hub lists, light and dark at 360 x 800; the hub's
/// own "2x text" states at text 2x; reduced motion on step 1 (the still
/// ring) and step 2 (the button's still ring). Hub 46 is Task 10's
/// `practice_start_golden_test.dart`; the send and done pages of 52 and 53
/// are Task 6's `practice_pages_golden_test.dart`.
///
/// **macOS only, and not on CI** (D-61, D-97), like the other app screens:
/// the images are made with real text on the owner's Mac (`goldens/macos/`).
/// Make or update them with `tool/flutter test --update-goldens
/// test/features/practice_guide/practice_golden_test.dart` from `app/`.
final bool _goldens =
    Platform.isMacOS && !Platform.environment.containsKey('CI');

const _capcut = 'com.lemon.lvoverseas';
const _edits = 'com.instagram.basel';
const _vn = 'com.frontrow.vlog';

/// How a golden's phone is set: the theme, the text scale, reduced motion
/// and the installed editors.
typedef _Phone = ({
  Brightness brightness,
  double text,
  bool still,
  bool capcut,
});

_Phone _phoneOf(
  Brightness brightness, {
  double text = 1,
  bool still = false,
  bool capcut = true,
}) => (brightness: brightness, text: text, still: still, capcut: capcut);

void _setPhone(WidgetTester tester, _Phone phone) {
  FakeVideoPlayerPlatform.install();
  tester.view
    ..physicalSize = const Size(360, 800) * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final dispatcher = tester.platformDispatcher;
  if (phone.text != 1) {
    dispatcher.textScaleFactorTestValue = phone.text;
    addTearDown(dispatcher.clearTextScaleFactorTestValue);
  }
  if (phone.still) {
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
  }
  if (phone.brightness == Brightness.dark) {
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
  }
}

/// A run started from setup on [phone], walked to [until] (its
/// [occurrence]-th arrival).
Future<PracticeHarness> _at(
  WidgetTester tester,
  _Phone phone,
  PracticeBeat until, {
  int occurrence = 1,
}) async {
  _setPhone(tester, phone);
  final p = await PracticeHarness.pump(tester);
  p.h.editors.installed = {_capcut: phone.capcut, _edits: true, _vn: true};
  expect(await p.start(tester), isTrue);
  await p.runWholeGuide(tester, until: until, occurrence: occurrence);
  await _showPictures(tester);
  return p;
}

/// Lets every picture on screen decode, without moving the test clock (the
/// clips' landing and step 3's 1.6 s wait on it).
Future<void> _showPictures(WidgetTester tester) async {
  bool pending() => find
      .byType(Image)
      .evaluate()
      .map((e) => e.renderObject)
      .whereType<RenderImage>()
      .any((r) => r.image == null);
  for (var i = 0; i < 40 && (i < 6 || pending()); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

Future<void> _golden(WidgetTester tester, String name) => expectLater(
  find.byType(MaterialApp),
  matchesGoldenFile('goldens/macos/$name.png'),
);

/// Step 2: **Add 5 sample clips** tapped, and [landed] clips in (one every
/// 450 ms, the first at 300 ms), the last one's entrance played out (300 ms,
/// before the next lands and well before step 3's 1.6 s); the clock stops
/// there.
Future<void> _landed(WidgetTester tester, int landed) async {
  await tester.tap(PracticeHarness.lit(PracticeTargets.addSamples));
  await tester.pump(const Duration(milliseconds: 300));
  for (var k = 1; k < landed; k++) {
    await tester.pump(const Duration(milliseconds: 450));
  }
  // The landed clip's insert runs on the real event loop.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(milliseconds: 300));
  await _showPictures(tester);
}

void main() {
  for (final (brightness, mode) in [
    (Brightness.light, 'light'),
    (Brightness.dark, 'dark'),
  ]) {
    final at1x = _phoneOf(brightness);
    final at2x = _phoneOf(brightness, text: 2);
    final still = _phoneOf(brightness, still: true);

    // 47, step 1: Shooting mode on.
    testApp('47 on, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.on);
      await _golden(tester, 'guide_47_on_$mode');
    });
    testApp('47 on, text 2x, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at2x, PracticeBeat.on);
      await _golden(tester, 'guide_47_on_2x_$mode');
    });
    testApp('47 on, reduced motion, $mode', skip: !_goldens, (tester) async {
      await _at(tester, still, PracticeBeat.on);
      await _golden(tester, 'guide_47_on_still_$mode');
    });
    testApp('47 Back: Leave the practice run?, $mode', skip: !_goldens, (
      tester,
    ) async {
      final p = await _at(tester, at1x, PracticeBeat.on);
      await tester.binding.handlePopRoute();
      await p.settle(tester);
      await _golden(tester, 'guide_47_leave_$mode');
    });

    // 48, step 2: film.
    testApp('48 film, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.film);
      await _golden(tester, 'guide_48_film_$mode');
    });
    testApp('48 film, text 2x, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at2x, PracticeBeat.film);
      await _golden(tester, 'guide_48_film_2x_$mode');
    });
    testApp('48 film, reduced motion, $mode', skip: !_goldens, (tester) async {
      await _at(tester, still, PracticeBeat.film);
      await _golden(tester, 'guide_48_film_still_$mode');
    });
    testApp('48 adding, 3 of 5, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.film);
      await _landed(tester, 3);
      await _golden(tester, 'guide_48_adding_$mode');
    });
    testApp('48 filmed, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.film);
      await _landed(tester, 5);
      await _golden(tester, 'guide_48_filmed_$mode');
    });

    // 49, step 3: Shooting mode off.
    testApp('49 off, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.off);
      await _golden(tester, 'guide_49_off_$mode');
    });
    testApp('49 off, text 2x, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at2x, PracticeBeat.off);
      await _golden(tester, 'guide_49_off_2x_$mode');
    });

    // 50, step 4: the To tag tab, then Start tagging.
    testApp('50 tab, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.tab);
      await _golden(tester, 'guide_50_tab_$mode');
    });
    testApp('50 start, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.startTagging);
      await _golden(tester, 'guide_50_start_$mode');
    });
    testApp('50 start, text 2x, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at2x, PracticeBeat.startTagging);
      await _golden(tester, 'guide_50_start_2x_$mode');
    });

    // 51, step 5: tag the clips, skip the bad take.
    testApp('51 first, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.tag);
      await _golden(tester, 'guide_51_first_$mode');
    });
    testApp('51 next, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.tag, occurrence: 2);
      await _golden(tester, 'guide_51_next_$mode');
    });
    testApp('51 skip, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.skip);
      await _golden(tester, 'guide_51_skip_$mode');
    });
    testApp('51 skip, text 2x, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at2x, PracticeBeat.skip);
      await _golden(tester, 'guide_51_skip_2x_$mode');
    });
    testApp('51 after, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.tag, occurrence: 3);
      await _golden(tester, 'guide_51_after_$mode');
    });
    testApp('51 done, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.sorted);
      await _golden(tester, 'guide_51_done_$mode');
    });

    // 52, step 6: Home, the reel page and the editor sheet.
    testApp('52 reel, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.reel);
      await _golden(tester, 'guide_52_reel_$mode');
    });
    testApp('52 edit, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.edit);
      await _golden(tester, 'guide_52_edit_$mode');
    });
    testApp('52 editor, $mode', skip: !_goldens, (tester) async {
      await _at(tester, at1x, PracticeBeat.editor);
      await _golden(tester, 'guide_52_editor_$mode');
    });
    testApp('52 no CapCut on the phone, $mode', skip: !_goldens, (
      tester,
    ) async {
      await _at(
        tester,
        _phoneOf(brightness, capcut: false),
        PracticeBeat.editor,
      );
      await _golden(tester, 'guide_52_nocap_$mode');
    });

    // 53, after Finish: the person's own Home, untouched.
    testApp('53 after Finish, $mode', skip: !_goldens, (tester) async {
      _setPhone(tester, at1x);
      final p = await PracticeHarness.withRealData(tester);
      await p.startFromCard(tester);
      await p.runWholeGuide(tester, editor: EditorPick.edits);
      await _showPictures(tester);
      await _golden(tester, 'guide_53_after_$mode');
    });
  }
}
