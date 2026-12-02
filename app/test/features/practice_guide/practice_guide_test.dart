import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/data/repositories/clips_repository.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/enums.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/models/reel_clip.dart';
import 'package:taketray/features/clips/widgets/clip_thumbnail_image.dart';
import 'package:taketray/features/practice_guide/practice_samples.dart';
import 'package:taketray/features/practice_guide/practice_scope.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/practice_guide/view_models/practice_guide_controller.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/features/practice_guide/views/practice_film_control.dart';
import 'package:taketray/features/reels/view_models/reel_detail_controller.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/shooting_mode/view_models/shooting_mode_controller.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/tagging/view_models/pending_clips.dart';
import 'package:taketray/features/tagging/view_models/tag_session_controller.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/coach_targets.dart';
import '../../support/fake_video_player.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart' show VmHarness, captureLogs;
import '../subscription/locked_support.dart' show lockedSheet;
import 'practice_support.dart';

// The practice guide, beat by beat, on the whole app (Phase 14, D-221). Each
// test starts a run from setup on a 360 x 800 phone and drives it with real
// taps through the coach overlay's hole.

const _capcut = 'com.lemon.lvoverseas';
const _edits = 'com.instagram.basel';
const _vn = 'com.frontrow.vlog';

const _onTitle = 'Going out to film? Turn on Shooting mode first.';
const _filmTitle = 'Now film like you normally do.';
const _filmedTitle = 'Done: 5 clips filmed.';
const _filmedBody =
    'In real use, they land in To tag by themselves while you film.';
const _offTitle = 'Done filming? Turn Shooting mode off.';
const _tagTitle = 'Watch the clip, then tap the reel it belongs to.';
const _tagNextTitle = 'One tap per clip.';
const _backTitle = 'Good. Back to one tap per clip.';
const _skipTitle = 'Not every take is a keeper. Tap Skip.';
const _sortedBody =
    '4 in My first reel, 1 skipped. Next, send them to your editor: tap See '
    'your reels.';
const _editTitle =
    'Your reel has the 4 clips you kept, in the order you filmed them.';
const _closed = 'Guide closed. Replay it any time from Settings.';

/// The phone: 360 x 800 dp.
const _phone = Size(360, 800);

/// A runner that counts how the run is asked to end (the practice's
/// `practiceExit` is its `end`).
class _CountingRunner extends PracticeRunner {
  final List<PracticeEnd> ends = [];

  @override
  Future<void> end(PracticeEnd how) {
    ends.add(how);
    return super.end(how);
  }
}

/// Starts a run from setup on the phone, with [installed] editors (CapCut,
/// Instagram Edits and VN by default), [text] scale, [reduced] motion and
/// the [dark] theme.
Future<PracticeHarness> _start(
  WidgetTester tester, {
  Map<String, bool>? installed,
  double text = 1,
  bool reduced = false,
  bool dark = false,
  PracticeRunner Function()? runner,
  Size phone = _phone,
}) async {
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
  if (reduced) {
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
  }
  if (dark) {
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
  }
  final p = await PracticeHarness.pump(tester, runner: runner);
  p.h.editors.installed = installed ?? {_capcut: true, _edits: true, _vn: true};
  expect(await p.start(tester), isTrue);
  return p;
}

ProviderContainer _c(PracticeHarness p) => p.run!.container;

PracticeBeat _beat(PracticeHarness p) => _c(p).read(practiceBeatProvider);

PracticeGuideState _guide(PracticeHarness p) =>
    _c(p).read(practiceGuideControllerProvider);

int _reelId(PracticeHarness p) => _c(p).read(practiceReelIdProvider);

/// The top page's location (a pushed page's own, as the guide reads it).
String _location(PracticeHarness p) => p.run!.router.state.uri.toString();

TtCoachOverlay _overlay(WidgetTester tester) =>
    tester.widget<TtCoachOverlay>(find.byType(TtCoachOverlay));

/// The note on screen (not one fading out).
Finder get _note => find.descendant(
  of: find.byKey(const ValueKey('tt-coach-note')),
  matching: find.byType(TtCoachNote),
);

TtCoachNote _noteWidget(WidgetTester tester) =>
    tester.widget<TtCoachNote>(_note);

Finder _lit(String id) => find.byKey(ValueKey(id));

/// The waiting clips, in shooting order.
List<Clip> _pending(PracticeHarness p) =>
    inShootingOrder(_c(p).read(pendingClipsProvider).value ?? const []);

List<ReelClip> _kept(PracticeHarness p) =>
    _c(p).read(reelClipsProvider(_reelId(p))).value ?? const [];

int _skipped(PracticeHarness p) => _c(p).read(skippedCountProvider).value ?? 0;

/// The tag session the player shows.
TagSessionState? _session(PracticeHarness p) {
  final uri = p.run!.router.state.uri;
  final from = int.tryParse(uri.queryParameters[Routes.tagFromParameter] ?? '');
  return _c(p).read(tagSessionControllerProvider(from)).value;
}

/// Keeps the streams the tests read alive in the practice container.
void _listen(PracticeHarness p) {
  final c = _c(p);
  final subs = [
    c.listen(pendingClipsProvider, (_, _) {}),
    c.listen(skippedCountProvider, (_, _) {}),
    c.listen(reelClipsProvider(_reelId(p)), (_, _) {}),
  ];
  addTearDown(() {
    for (final s in subs) {
      s.close();
    }
  });
}

Future<void> _tap(WidgetTester tester, PracticeHarness p, Finder f) async {
  await tester.tap(f);
  await p.settle(tester);
}

/// The Shooting mode switch on Home.
Finder get _switch => find.descendant(
  of: find.byType(TtShootingModeCard),
  matching: find.byType(TtSwitch),
);

Finder get _addSamples => _lit(PracticeTargets.addSamples);

/// Step 1: Shooting mode on.
Future<void> _turnOn(WidgetTester tester, PracticeHarness p) async {
  await _tap(tester, p, _switch);
  expect(_beat(p), PracticeBeat.film);
}

/// Step 2: Add 5 sample clips, then the clips land and step 3 comes.
Future<void> _film(
  WidgetTester tester,
  PracticeHarness p, {
  bool reduced = false,
}) async {
  await tester.tap(_addSamples);
  if (reduced) {
    await tester.pump();
  } else {
    await tester.pump(const Duration(milliseconds: 300));
    for (var k = 1; k < practiceSampleCount; k++) {
      await tester.pump(const Duration(milliseconds: 450));
    }
  }
  await tester.pump(const Duration(milliseconds: 1600));
  await p.settle(tester);
  expect(_beat(p), PracticeBeat.off);
}

/// Steps 1 to 3: on, film, off; Home with To tag lit.
Future<void> _toTab(WidgetTester tester, PracticeHarness p) async {
  _listen(p);
  await _turnOn(tester, p);
  await _film(tester, p);
  await _tap(tester, p, _switch);
  expect(_beat(p), PracticeBeat.tab);
}

/// Step 4: To tag, then Start tagging; the player on clip 1.
Future<void> _toPlayer(WidgetTester tester, PracticeHarness p) async {
  await _toTab(tester, p);
  await _tap(tester, p, _lit(PracticeTargets.toTagTab));
  expect(_beat(p), PracticeBeat.startTagging);
  await _tap(tester, p, _lit(PracticeTargets.startTagging));
  expect(_beat(p), PracticeBeat.tag);
}

Future<void> _tagClip(WidgetTester tester, PracticeHarness p) async {
  await _tap(tester, p, _lit(PracticeTargets.reelChip(_reelId(p))));
  await p.settle(tester);
}

Future<void> _skipClip(WidgetTester tester, PracticeHarness p) async {
  await _tap(tester, p, _lit(PracticeTargets.skip));
  await p.settle(tester);
}

/// Step 5 to All done: tag, tag, Skip, tag, tag.
Future<void> _toSorted(WidgetTester tester, PracticeHarness p) async {
  await _toPlayer(tester, p);
  await _tagClip(tester, p);
  await _tagClip(tester, p);
  expect(_beat(p), PracticeBeat.skip);
  await _skipClip(tester, p);
  await _tagClip(tester, p);
  await _tagClip(tester, p);
  expect(_beat(p), PracticeBeat.sorted);
}

/// To the editor sheet over the practice reel's page, by the shortest real
/// path: the sample clips straight into the reel, the reel's page, Edit
/// video.
Future<void> _toEditorSheet(WidgetTester tester, PracticeHarness p) async {
  await p.putSamplesInReel(tester);
  p.run!.router.go(Routes.reel(_reelId(p)));
  await p.settle(tester);
  expect(_beat(p), PracticeBeat.edit);
  await _tap(tester, p, _lit(PracticeTargets.editVideo));
  expect(_beat(p), PracticeBeat.editor);
}

/// Everything in the semantics tree, in traversal order, with a label.
List<String> _labels(WidgetTester tester) {
  final out = <String>[];
  void visit(SemanticsNode node) {
    if (node.label.isNotEmpty) out.add(node.label);
    node
        .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
        .forEach(visit);
  }

  final root = tester
      .renderObject(find.byType(TtCoachOverlay))
      .owner!
      .semanticsOwner
      ?.rootSemanticsNode;
  if (root != null) visit(root);
  return out;
}

/// The live regions in the semantics tree.
List<String> _liveRegions(WidgetTester tester) {
  final out = <String>[];
  void visit(SemanticsNode node) {
    if (node.getSemanticsData().flagsCollection.isLiveRegion) {
      out.add(node.label);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  final root = tester
      .renderObject(find.byType(TtCoachOverlay))
      .owner!
      .semanticsOwner
      ?.rootSemanticsNode;
  if (root != null) visit(root);
  return out;
}

/// The note's semantics label for [step], [title] and [body].
String _noteLabel(int step, String title, String body) =>
    'Practice guide, step $step of 7\n$title\n$body';

/// A guide state seeded for the F9 test.
class _Seeded extends PracticeGuideController {
  _Seeded(this._seed);

  final PracticeGuideState _seed;

  @override
  PracticeGuideState build() => _seed;
}

/// A clips repository that only counts the checked adds it is asked for.
class _CountingClips implements ClipsRepository {
  int adds = 0;
  int _next = 100;

  @override
  Future<DetectedClips> addCheckedClips(
    List<NewClip> clips, {
    required bool Function(Clip stored, NewClip incoming) sameVideo,
  }) async {
    adds++;
    final ids = [for (final _ in clips) _next++];
    return DetectedClips(ids: ids, inserted: ids, detached: const {});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _At extends PracticeLocation {
  _At(this._uri);

  final Uri _uri;

  @override
  Uri build() => _uri;
}

class _Closed extends PracticePopupOpen {
  @override
  bool build() => false;
}

class _ShootingOn extends ShootingModeController {
  @override
  Stream<ShootingState> build() =>
      Stream.value(const ShootingState(on: true, baselines: {}));
}

/// Android's predictive-back swipe, as the engine sends it: start, update,
/// commit on `flutter/backgesture`. A page route that takes the gesture
/// (the Material page transition) would pop the page by itself; the practice
/// guide's pages must fall back to Back, which opens Leave (R14-10).
Future<void> _predictiveBack(WidgetTester tester) async {
  const codec = StandardMethodCodec();
  Future<void> send(String method, Map<String, Object?> arguments) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/backgesture',
      codec.encodeMethodCall(MethodCall(method, arguments)),
      (_) {},
    );
  }

  Map<String, Object?> event(double progress) => {
    'touchOffset': <double>[4, 400],
    'progress': progress,
    'swipeEdge': 0,
  };
  await send('startBackGesture', event(0));
  await tester.pump();
  await send('updateBackGestureProgress', event(0.5));
  await tester.pump();
  await send('commitBackGesture', event(0.5));
  await _pumpAfter(tester);
}

Future<void> _pumpAfter(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testApp('step 1: the switch is lit, 62 % dim; the note "Going out to '
      'film? …", Step 1 of 7', (tester) async {
    final p = await _start(tester);

    expect(_beat(p), PracticeBeat.on);
    final overlay = _overlay(tester);
    expect(overlay.litId, PracticeTargets.shootingSwitch);
    expect(overlay.light, TtCoachLight.tap);
    expect(overlay.scrimOpacity, TtMetrics.coachScrimLight);
    expect(overlay.scrimOpacity, 0.62);
    expect(overlay.video, isFalse);
    expect(overlay.visible, isTrue);
    final note = _noteWidget(tester);
    expect(note.title, _onTitle);
    expect(
      note.body,
      "While it's on, every new video you record waits for you in To tag.",
    );
    expect(note.stepLabel, 'Step 1 of 7');
    expect(note.step, 1);
    expect(note.semanticsLabel, 'Practice guide, step 1 of 7');
    expect(note.control, isNull);
    // The hole is on the switch.
    final hole = litOf(tester, p.run!.targets, PracticeTargets.shootingSwitch);
    expect(hole.rect.contains(tester.getCenter(_switch)), isTrue);

    // The dark theme dims at 70 %.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await p.settle(tester);
    expect(_overlay(tester).scrimOpacity, TtMetrics.coachScrimDark);
    expect(_overlay(tester).scrimOpacity, 0.70);
  });

  testApp('only the lit control acts: a tap on New reel, a card, To tag or '
      'Settings changes nothing and nudges', (tester) async {
    final p = await _start(tester);
    expect(_guide(p).nudges, 0);

    final taps = <Finder>[
      find.text('New'),
      _lit(PracticeTargets.reelCard(_reelId(p))),
      find.descendant(
        of: find.byType(TtNavPill),
        matching: find.text('To tag'),
      ),
      find.descendant(
        of: find.byType(TtNavPill),
        matching: find.text('Settings'),
      ),
    ];
    for (final (k, target) in taps.indexed) {
      await tester.tap(target.first, warnIfMissed: false);
      await p.settle(tester);
      expect(_location(p), Routes.reels, reason: 'tap ${k + 1}');
      expect(find.byType(TtSheet), findsNothing, reason: 'tap ${k + 1}');
      expect(_guide(p).nudges, k + 1, reason: 'tap ${k + 1} nudges');
      expect(_overlay(tester).nudge, k + 1);
    }
    expect(_beat(p), PracticeBeat.on);
    expect(
      tester.widget<TtShootingModeCard>(find.byType(TtShootingModeCard)).on,
      isFalse,
    );

    // The lit switch does act.
    await _tap(tester, p, _switch);
    expect(_beat(p), PracticeBeat.film);
    expect(_guide(p).nudges, 4);
  });

  testApp("the real Settings (Send error log) and the reel page's Add "
      'reference (the clipboard) cannot be reached: no tap gets there, and '
      'the clipboard and the error log are never touched (T7-M4)', (
    tester,
  ) async {
    final p = await _start(tester);
    final clipboard = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method.startsWith('Clipboard.')) clipboard.add(call.method);
        return null;
      },
    );
    final settings = find
        .descendant(of: find.byType(TtNavPill), matching: find.text('Settings'))
        .first;
    Future<void> settingsStaysOut(String beat) async {
      await tester.tap(settings, warnIfMissed: false);
      await p.settle(tester);
      expect(_location(p), isNot(startsWith(Routes.settings)), reason: beat);
      expect(find.text('Send error log'), findsNothing, reason: beat);
    }

    // Step 1 (Home), then step 4's tab beat (the nav pill is lit, but only
    // its To tag item).
    await settingsStaysOut('on');
    await _toTab(tester, p);
    await settingsStaysOut('tab');
    expect(_beat(p), PracticeBeat.tab);

    // The reel page (step 6): the clipboard's own row is dimmed and dead.
    await p.putSamplesInReel(tester);
    p.run!.router.go(Routes.reel(_reelId(p)));
    await p.settle(tester);
    expect(_beat(p), PracticeBeat.edit);
    await settingsStaysOut('edit');
    final add = find.text('Add reference');
    expect(add, findsWidgets);
    await tester.tap(add.first, warnIfMissed: false);
    await p.settle(tester);
    expect(find.text('Paste'), findsNothing);
    expect(find.byType(TtSheet), findsNothing);
    expect(_beat(p), PracticeBeat.edit);

    expect(clipboard, isEmpty);
    expect(_guide(p).nudges, greaterThanOrEqualTo(3));
  });

  testApp('step 2: the card is lit with no ring; a tap on it nudges; Add 5 '
      'sample clips glows in the note', (tester) async {
    final p = await _start(tester);
    await _turnOn(tester, p);

    final overlay = _overlay(tester);
    expect(overlay.litId, PracticeTargets.shootingCard);
    expect(overlay.light, TtCoachLight.look);
    expect(overlay.move, TtCoachMove.glide);
    expect(_noteWidget(tester).title, _filmTitle);
    expect(
      _noteWidget(tester).body,
      "For practice, TakeTray adds 5 sample clips, as if you'd just filmed "
      'them.',
    );
    expect(_noteWidget(tester).step, 2);

    // The card, Open camera on it, and its switch: absorbed, and they nudge.
    final camera = p.run!.container;
    await tester.tap(find.text('Open camera'), warnIfMissed: false);
    await p.settle(tester);
    expect(_guide(p).nudges, 1);
    await tester.tap(_switch, warnIfMissed: false);
    await p.settle(tester);
    expect(_guide(p).nudges, 2);
    expect(_beat(p), PracticeBeat.film);
    expect(camera, same(p.run!.container));
    expect(_pending(p), isEmpty);

    // The button: in the note, glowing, 40 dp tall, named.
    expect(find.descendant(of: _note, matching: _addSamples), findsOneWidget);
    expect(
      find.ancestor(of: _addSamples, matching: find.byType(TtCoachGlow)),
      findsOneWidget,
    );
    // Its halo is gdBtnGlow's: 12 dp from the button, not the hole's 15 (T3).
    expect(
      tester
          .widget<TtCoachGlow>(
            find.ancestor(of: _addSamples, matching: find.byType(TtCoachGlow)),
          )
          .haloSpread,
      TtMetrics.coachButtonHaloSpread,
    );
    expect(tester.getSize(_addSamples).height, 40);
    expect(find.text('Add 5 sample clips'), findsOneWidget);
    expect(
      find.descendant(
        of: _addSamples,
        matching: find.byIcon(Symbols.videocam_rounded),
      ),
      findsOneWidget,
    );
  });

  testApp('Add 5 sample clips: one clip every 450 ms, "Adding clips… 3 of '
      '5", the badge counts up behind the dim, the card shows the newest '
      'clip', (tester) async {
    final p = await _start(tester);
    _listen(p);
    await _turnOn(tester, p);
    final tapped = p.h.media.clock.now();

    await tester.tap(_addSamples);
    await tester.pump();
    // Filming from the tap, before any clip: the button gives way to five
    // empty slots.
    expect(_guide(p).filming, isTrue);
    expect(_addSamples, findsNothing);
    expect(
      find.descendant(of: _note, matching: find.byType(PracticeFilmControl)),
      findsOneWidget,
    );
    for (var k = 0; k < practiceSampleCount; k++) {
      expect(find.byKey(PracticeFilmControl.slotKey(k)), findsOneWidget);
    }
    expect(_noteWidget(tester).body, 'Adding clips… 0 of 5');

    int landed() => _guide(p).samples.length;
    await tester.pump(const Duration(milliseconds: 298));
    expect(landed(), 0);
    await tester.pump(const Duration(milliseconds: 2));
    expect(landed(), 1);
    await tester.pump(const Duration(milliseconds: 448));
    expect(landed(), 1);
    await tester.pump(const Duration(milliseconds: 2));
    expect(landed(), 2);
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();
    expect(landed(), 3);
    expect(_guide(p).filming, isTrue);
    expect(_beat(p), PracticeBeat.film);
    expect(_noteWidget(tester).body, 'Adding clips… 3 of 5');
    // The To tag badge behind the dim.
    expect(
      find.descendant(of: find.byType(TtNavPill), matching: find.text('3')),
      findsOneWidget,
    );
    // The card's picture is the newest clip (the third, the bad take).
    final newest = _guide(p).samples.entries.last;
    expect(newest.value.name, 'bad_take');
    final backdrop =
        tester
                .widget<TtShootingModeCard>(find.byType(TtShootingModeCard))
                .backdrop!
            as ClipThumbnailImage;
    expect(backdrop.clip.id, newest.key);
    // Three slots hold their clip's picture; two are still empty.
    for (var k = 0; k < practiceSampleCount; k++) {
      expect(
        find.descendant(
          of: find.byKey(PracticeFilmControl.slotKey(k)),
          matching: find.byType(Image),
        ),
        k < 3 ? findsOneWidget : findsNothing,
        reason: 'slot $k',
      );
    }

    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump();
    expect(landed(), 5);
    // In To tag, in sample order, taken at the tap plus k seconds (R14-19).
    final waiting = _pending(p);
    expect(waiting.map((c) => c.fingerprint.displayName), [
      for (final s in practiceSamples) '${s.name}.mp4',
    ]);
    for (final (k, clip) in waiting.indexed) {
      expect(
        clip.fingerprint.dateTakenUtc,
        tapped.add(Duration(seconds: k)),
        reason: 'clip $k',
      );
      expect(clip.source, ClipSource.picker);
      expect(
        clip.pickerUri,
        _c(p)
            .read(practiceSampleFilesProvider)
            .uriOf(practiceSamples[k])
            .toString(),
      );
    }
    await tester.pump(const Duration(milliseconds: 1600));
    await p.settle(tester);
  });

  testApp('then "Done: 5 clips filmed."; 1.6 s later step 3 by itself', (
    tester,
  ) async {
    final p = await _start(tester);
    _listen(p);
    await _turnOn(tester, p);
    await tester.tap(_addSamples);
    await tester.pump(const Duration(milliseconds: 300));
    for (var k = 1; k < practiceSampleCount; k++) {
      await tester.pump(const Duration(milliseconds: 450));
    }
    await tester.pump();

    expect(_guide(p).samples, hasLength(5));
    expect(_beat(p), PracticeBeat.film);
    expect(_noteWidget(tester).title, _filmedTitle);
    expect(_noteWidget(tester).body, _filmedBody);
    // All five slots full.
    expect(
      find.descendant(
        of: find.descendant(
          of: _note,
          matching: find.byType(PracticeFilmControl),
        ),
        matching: find.byType(Image),
      ),
      findsNWidgets(5),
    );

    await tester.pump(const Duration(milliseconds: 1590));
    expect(_guide(p).filming, isTrue);
    expect(_beat(p), PracticeBeat.film);
    await tester.pump(const Duration(milliseconds: 10));
    expect(_guide(p).filming, isFalse);
    await p.settle(tester);
    expect(_beat(p), PracticeBeat.off);
    expect(_overlay(tester).litId, PracticeTargets.shootingSwitch);
    expect(_overlay(tester).move, TtCoachMove.glide);
    expect(_noteWidget(tester).title, _offTitle);
    expect(_noteWidget(tester).step, 3);
  });

  testApp('a clip that fails to land keeps the landed ones on show, with '
      'the button back for the rest; the rest land when it works (T9-M)', (
    tester,
  ) async {
    final p = await _start(tester);
    _listen(p);
    await _turnOn(tester, p);
    // The third sample's copy is gone: its insert fails after two landed.
    final files = _c(p).read(practiceSampleFilesProvider);
    final bad = File.fromUri(files.uriOf(practiceSamples[2]));
    final bytes = bad.readAsBytesSync();
    bad.deleteSync();
    final logs = captureLogs();

    await tester.tap(_addSamples);
    await tester.pump(const Duration(milliseconds: 300));
    for (var k = 1; k < 3; k++) {
      await tester.pump(const Duration(milliseconds: 450));
    }
    await p.settle(tester);

    expect(_guide(p).samples, hasLength(2));
    expect(_guide(p).filming, isFalse);
    expect(_beat(p), PracticeBeat.film);
    expect(
      logs.where((r) => r.message.contains('Adding the sample clips failed')),
      hasLength(1),
    );
    // The two landed clips are still on show, and the button is back.
    for (var k = 0; k < practiceSampleCount; k++) {
      expect(find.byKey(PracticeFilmControl.slotKey(k)), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(PracticeFilmControl.slotKey(k)),
          matching: find.byType(Image),
        ),
        k < 2 ? findsOneWidget : findsNothing,
        reason: 'slot $k',
      );
    }
    expect(_addSamples, findsOneWidget);
    expect(_pending(p), hasLength(2));

    // The file is back: the button lands the three that are left.
    bad.writeAsBytesSync(bytes);
    await tester.tap(_addSamples);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 450));
    }
    await tester.pump(const Duration(milliseconds: 1600));
    await p.settle(tester);
    expect(_pending(p), hasLength(5));
    expect(_beat(p), PracticeBeat.off);
  });

  testApp('Add 5 sample clips twice: 5 clips', (tester) async {
    final p = await _start(tester);
    _listen(p);
    await _turnOn(tester, p);
    final guide = _c(p).read(practiceGuideControllerProvider.notifier);

    await tester.tap(_addSamples);
    await tester.pump(const Duration(milliseconds: 150));
    // A second ask while the clips land (a double-tap through TalkBack, say)
    // does nothing: still one clip every 450 ms.
    unawaited(guide.addSamples(reducedMotion: false));
    await tester.pump(const Duration(milliseconds: 160));
    expect(_guide(p).samples, hasLength(1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_guide(p).samples, hasLength(1));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_guide(p).samples, hasLength(2));
    await tester.pump(const Duration(milliseconds: 1350));
    expect(_guide(p).samples, hasLength(5));
    await tester.pump(const Duration(milliseconds: 1600));
    await p.settle(tester);
    expect(_guide(p).filming, isFalse);

    // And once all five are in.
    unawaited(guide.addSamples(reducedMotion: true));
    await tester.pump();
    expect(_guide(p).filming, isFalse);
    await p.settle(tester);
    expect(_guide(p).samples, hasLength(5));
    expect(_pending(p), hasLength(5));
    expect(_beat(p), PracticeBeat.off);
  });

  testApp('reduced motion: all 5 land at once, in sample order', (
    tester,
  ) async {
    final p = await _start(tester, reduced: true);
    _listen(p);
    await _turnOn(tester, p);
    final tapped = p.h.media.clock.now();

    await tester.tap(_addSamples);
    await tester.pump();

    expect(_guide(p).samples, hasLength(5));
    expect(_guide(p).samples.values.map((s) => s.name), [
      for (final s in practiceSamples) s.name,
    ]);
    final waiting = _pending(p);
    expect(waiting.map((c) => c.fingerprint.displayName), [
      for (final s in practiceSamples) '${s.name}.mp4',
    ]);
    for (final (k, clip) in waiting.indexed) {
      expect(clip.fingerprint.dateTakenUtc, tapped.add(Duration(seconds: k)));
    }
    // The slots are full at once, with no pop.
    expect(
      find.descendant(
        of: find.descendant(
          of: _note,
          matching: find.byType(PracticeFilmControl),
        ),
        matching: find.byType(Image),
      ),
      findsNWidgets(5),
    );
    for (var k = 0; k < practiceSampleCount; k++) {
      final scale = tester.widget<Transform>(
        find
            .descendant(
              of: find.byKey(PracticeFilmControl.slotKey(k)),
              matching: find.byType(Transform),
            )
            .first,
      );
      expect(scale.transform.getMaxScaleOnAxis(), 1, reason: 'slot $k');
    }
    // Step 3 still waits its 1.6 s.
    expect(_beat(p), PracticeBeat.film);
    await tester.pump(const Duration(milliseconds: 1600));
    await p.settle(tester);
    expect(_beat(p), PracticeBeat.off);
  });

  testApp('step 3: off; step 4: To tag tab (badge 5), then Start tagging', (
    tester,
  ) async {
    final p = await _start(tester);
    _listen(p);
    await _turnOn(tester, p);
    await _film(tester, p);

    // Step 3: the switch again.
    expect(_overlay(tester).litId, PracticeTargets.shootingSwitch);
    await _tap(tester, p, _switch);
    expect(_beat(p), PracticeBeat.tab);
    expect(_overlay(tester).litId, PracticeTargets.toTagTab);
    // The same screen: the hole glides.
    expect(_overlay(tester).move, TtCoachMove.glide);
    expect(_noteWidget(tester).title, 'Your clips went straight to To tag.');
    expect(_noteWidget(tester).step, 4);
    expect(
      find.descendant(of: find.byType(TtNavPill), matching: find.text('5')),
      findsOneWidget,
    );

    await _tap(tester, p, _lit(PracticeTargets.toTagTab));
    expect(_location(p), Routes.toTag);
    expect(_beat(p), PracticeBeat.startTagging);
    expect(_overlay(tester).litId, PracticeTargets.startTagging);
    // Another screen: the hole pops.
    expect(_overlay(tester).move, TtCoachMove.pop);
    expect(_noteWidget(tester).title, 'Your 5 clips are already here.');

    await _tap(tester, p, _lit(PracticeTargets.startTagging));
    expect(_location(p), startsWith(Routes.tagPlayer));
    expect(_beat(p), PracticeBeat.tag);
    expect(_overlay(tester).move, TtCoachMove.pop);
    expect(_session(p)!.index, 0);
  });

  testApp('step 5: clip 1 lit reel chip, 38 % dim, "Watch the clip…"; a '
      'tap tags it', (tester) async {
    final p = await _start(tester);
    await _toPlayer(tester, p);

    final overlay = _overlay(tester);
    expect(overlay.litId, PracticeTargets.reelChip(_reelId(p)));
    expect(overlay.light, TtCoachLight.tap);
    expect(overlay.scrimOpacity, TtMetrics.coachScrimVideo);
    expect(overlay.scrimOpacity, 0.38);
    expect(overlay.video, isTrue);
    expect(_noteWidget(tester).title, _tagTitle);
    expect(
      _noteWidget(tester).body,
      "For now, that's My first reel. In real use, you'll see your own reels "
      'here.',
    );
    expect(_noteWidget(tester).step, 5);
    final first = _session(p)!.currentClipId;

    await _tagClip(tester, p);

    expect(_kept(p).map((c) => c.clip.id), [first]);
    expect(_session(p)!.index, 1);
    expect(_beat(p), PracticeBeat.tag);
    expect(_noteWidget(tester).title, _tagNextTitle);
    expect(_noteWidget(tester).body, 'The next one comes up on its own.');
    // The same control: the hole stays.
    expect(_overlay(tester).litId, PracticeTargets.reelChip(_reelId(p)));
  });

  testApp('a double tap on the reel chip tags one clip', (tester) async {
    final p = await _start(tester);
    await _toPlayer(tester, p);
    final chip = _lit(PracticeTargets.reelChip(_reelId(p)));

    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(chip);
    await p.settle(tester);
    await p.settle(tester);

    expect(_kept(p), hasLength(1));
    expect(_pending(p), hasLength(4));
    expect(_session(p)!.index, 1);
    expect(_beat(p), PracticeBeat.tag);
  });

  testApp('the bad take: Skip lit; a tap on the reel nudges and tags '
      'nothing; Skip moves it to Skipped', (tester) async {
    final p = await _start(tester);
    await _toPlayer(tester, p);
    await _tagClip(tester, p);
    await _tagClip(tester, p);

    expect(_beat(p), PracticeBeat.skip);
    final bad = _session(p)!.currentClipId!;
    expect(_guide(p).samples[bad]!.bad, isTrue);
    expect(
      _c(p).read(practiceGuideControllerProvider.notifier).isBad(bad),
      isTrue,
    );
    expect(_overlay(tester).litId, PracticeTargets.skip);
    expect(_overlay(tester).move, TtCoachMove.glide);
    expect(_overlay(tester).scrimOpacity, 0.38);
    expect(_noteWidget(tester).title, _skipTitle);
    expect(
      _noteWidget(tester).body,
      'Skip takes it out of To tag. The video stays in your gallery, and you '
      'can bring it back from Skipped.',
    );

    // The reel is under the dim: a tap only nudges.
    final nudges = _guide(p).nudges;
    await tester.tap(
      _lit(PracticeTargets.reelChip(_reelId(p))),
      warnIfMissed: false,
    );
    await p.settle(tester);
    expect(_guide(p).nudges, nudges + 1);
    expect(_kept(p), hasLength(2));
    expect(_session(p)!.currentClipId, bad);
    expect(_beat(p), PracticeBeat.skip);

    await _skipClip(tester, p);
    expect(_skipped(p), 1);
    expect(_pending(p).map((c) => c.id), isNot(contains(bad)));
    expect(_kept(p).map((c) => c.clip.id), isNot(contains(bad)));
    expect(_beat(p), PracticeBeat.tag);
    expect(_noteWidget(tester).title, _backTitle);
  });

  testApp('the bad take is found by its flag: with the list reordered, Skip '
      'still comes on bad_take', (tester) async {
    final p = await _start(tester);
    await _toPlayer(tester, p);
    await _tagClip(tester, p);
    await _tagClip(tester, p);
    // Back to To tag and tagging again: the session is now the three clips
    // left, with the bad take first.
    p.run!.router.go(Routes.toTag);
    await p.settle(tester);
    expect(_beat(p), PracticeBeat.startTagging);
    await _tap(tester, p, _lit(PracticeTargets.startTagging));

    final session = _session(p)!;
    expect(session.session, hasLength(3));
    expect(session.index, 0);
    expect(_guide(p).samples[session.currentClipId]!.name, 'bad_take');
    expect(_beat(p), PracticeBeat.skip);
    expect(_overlay(tester).litId, PracticeTargets.skip);

    await _skipClip(tester, p);
    expect(_beat(p), PracticeBeat.tag);
    expect(_guide(p).samples[_session(p)!.currentClipId]!.name, 'river');
    await _tagClip(tester, p);
    expect(_beat(p), PracticeBeat.tag);
    expect(_guide(p).samples[_session(p)!.currentClipId]!.name, 'sunset');
  });

  testApp('clip 4: "Good. Back to one tap per clip."; clip 5: "One tap per '
      'clip."', (tester) async {
    final p = await _start(tester);
    await _toPlayer(tester, p);
    await _tagClip(tester, p);
    expect(_noteWidget(tester).title, _tagNextTitle);
    await _tagClip(tester, p);
    await _skipClip(tester, p);

    expect(_session(p)!.index, 3);
    expect(_noteWidget(tester).title, _backTitle);
    expect(_noteWidget(tester).body, 'The next one comes up on its own.');
    await _tagClip(tester, p);
    expect(_session(p)!.index, 4);
    expect(_noteWidget(tester).title, _tagNextTitle);
    expect(_noteWidget(tester).body, 'The next one comes up on its own.');
  });

  testApp('All done: "4 in My first reel, 1 skipped. …"; See your reels '
      'lit', (tester) async {
    final p = await _start(tester);
    await _toSorted(tester, p);

    expect(_session(p)!.done, isTrue);
    expect(_location(p), startsWith(Routes.tagPlayer));
    final overlay = _overlay(tester);
    expect(overlay.litId, PracticeTargets.seeReels);
    expect(overlay.scrimOpacity, 0.38);
    expect(overlay.video, isTrue);
    expect(_noteWidget(tester).title, 'All 5 clips are sorted.');
    expect(_noteWidget(tester).body, _sortedBody);
    expect(_kept(p), hasLength(4));
    expect(_skipped(p), 1);

    await _tap(tester, p, _lit(PracticeTargets.seeReels));
    expect(_location(p), Routes.reels);
    expect(_beat(p), PracticeBeat.reel);
  });

  testApp('step 6: the reel card, then Edit video ("…4 clips you kept…"), '
      'then the editor list lit as a group', (tester) async {
    final p = await _start(tester);
    await _toSorted(tester, p);
    await _tap(tester, p, _lit(PracticeTargets.seeReels));

    expect(_overlay(tester).litId, PracticeTargets.reelCard(_reelId(p)));
    expect(_overlay(tester).move, TtCoachMove.pop);
    expect(_noteWidget(tester).title, 'Open your reel.');
    expect(_noteWidget(tester).step, 6);

    await _tap(tester, p, _lit(PracticeTargets.reelCard(_reelId(p))));
    expect(_location(p), Routes.reel(_reelId(p)));
    expect(_beat(p), PracticeBeat.edit);
    expect(_overlay(tester).litId, PracticeTargets.editVideo);
    expect(_noteWidget(tester).title, _editTitle);
    expect(
      _noteWidget(tester).body,
      "When you're ready to edit, tap Edit video.",
    );

    // The Leave dialog is not the editor sheet: the beat stays.
    await tester.binding.handlePopRoute();
    await p.settle(tester);
    expect(find.text('Leave the practice run?'), findsOneWidget);
    expect(_beat(p), PracticeBeat.edit);
    expect(_overlay(tester).visible, isFalse);
    await _tap(tester, p, find.text('Keep going'));
    expect(_beat(p), PracticeBeat.edit);
    expect(_overlay(tester).visible, isTrue);

    await _tap(tester, p, _lit(PracticeTargets.editVideo));
    expect(_beat(p), PracticeBeat.editor);
    final overlay = _overlay(tester);
    expect(overlay.litId, PracticeTargets.editorList);
    expect(overlay.light, TtCoachLight.group);
    expect(overlay.move, TtCoachMove.glide);
    expect(_noteWidget(tester).title, 'Pick the app you edit in.');
    expect(
      _noteWidget(tester).body,
      'Tap the one you use. A practice run sends nothing.',
    );
  });

  testApp('every installed editor opens its own hand-off; an uninstalled one '
      'and Choose clips instead do nothing', (tester) async {
    final p = await _start(
      tester,
      installed: {_capcut: true, _edits: true, _vn: false},
    );

    for (final (row, pick) in [
      ('CapCut', EditorPick.capcut),
      ('Instagram Edits', EditorPick.edits),
      ('Other app…', EditorPick.other),
    ]) {
      if (_beat(p) != PracticeBeat.edit) {
        await _toEditorSheet(tester, p);
      } else {
        await _tap(tester, p, _lit(PracticeTargets.editVideo));
      }
      await _tap(tester, p, find.text(row));
      expect(_location(p), Routes.practiceSendOf(pick), reason: row);
      expect(_beat(p), PracticeBeat.send);
      expect(_overlay(tester).visible, isFalse);
      p.run!.router.go(Routes.reel(_reelId(p)));
      await p.settle(tester);
    }

    await _tap(tester, p, _lit(PracticeTargets.editVideo));
    expect(_beat(p), PracticeBeat.editor);
    final sheet = _location(p);
    final nudges = _guide(p).nudges;
    await tester.tap(find.text('VN').last);
    await p.settle(tester);
    expect(_location(p), sheet);
    expect(_beat(p), PracticeBeat.editor);
    expect(find.byType(TtSheet), findsOneWidget);

    // Choose clips instead, where the note does not cover it (a tap on the
    // note is the note's own, not a nudge).
    final choose = tester.getRect(find.text('Choose clips instead'));
    final note = tester.getRect(_note);
    final at = Offset(
      choose.center.dx,
      choose.top >= note.bottom
          ? choose.center.dy
          : (note.bottom + choose.bottom) / 2,
    );
    expect(choose.contains(at) && !note.contains(at), isTrue);
    await tester.tapAt(at);
    await p.settle(tester);
    expect(_location(p), sheet);
    expect(_beat(p), PracticeBeat.editor);
    expect(find.byType(TtSheet), findsOneWidget);
    expect(_guide(p).nudges, nudges + 1);
    expect(p.h.editors.sent, isEmpty);
    expect(p.h.editors.chooserShares, isEmpty);
  });

  testApp('a pause and resume mid-guide keeps the beat and the clip', (
    tester,
  ) async {
    Future<void> pauseAndResume(PracticeHarness p) async {
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await p.settle(tester);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await p.settle(tester);
      await p.settle(tester);
    }

    final p = await _start(tester);
    // On Home: the same beat, and no tag session is read off the player.
    await pauseAndResume(p);
    expect(_beat(p), PracticeBeat.on);
    expect(_location(p), Routes.reels);
    expect(_c(p).read(practiceFactsProvider).tag, isNull);
    expect(_c(p).exists(tagSessionControllerProvider(null)), isFalse);

    // On the player, at clip 2.
    await _toPlayer(tester, p);
    await _tagClip(tester, p);
    final before = _session(p)!;
    expect(before.index, 1);
    final location = _location(p);

    await pauseAndResume(p);

    expect(_location(p), location);
    expect(_beat(p), PracticeBeat.tag);
    final after = _session(p)!;
    expect(after.session, before.session);
    expect(after.currentClipId, before.currentClipId);
    expect(_overlay(tester).litId, PracticeTargets.reelChip(_reelId(p)));
    expect(_noteWidget(tester).title, _tagNextTitle);
    // Back on To tag, the player's session is no longer read.
    p.run!.router.go(Routes.toTag);
    await p.settle(tester);
    expect(_c(p).read(practiceFactsProvider).tag, isNull);
  });

  testApp('the whole guide runs with the real entitlement ended', (
    tester,
  ) async {
    // R15-14, D-235: the person's own free week ended long ago, so every
    // gate outside the run locks; inside it nothing is gated (the practice
    // container's entitlement is its own), and Google Play is never asked.
    FakeVideoPlayerPlatform.install();
    tester.view
      ..physicalSize = _phone * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final vm = VmHarness();
    await tester.runAsync(
      () => vm.media.phoneState.touchPlanClock(
        vm.media.clock.now().subtract(const Duration(days: 30)),
      ),
    );
    final p = await PracticeHarness.pump(tester, vm: vm);
    p.h.editors.installed = {_capcut: true, _edits: true, _vn: true};
    final real = (await tester.runAsync(
      () =>
          p.real.read(entitlementControllerProvider.notifier).afterFirstCheck(),
    ))!;
    expect(real.state, PlanState.ended);
    expect(real.unlocks, isFalse);
    expect(await p.start(tester), isTrue);
    final standIn = p.practice.read(billingBridgeProvider);

    await p.runWholeGuide(
      tester,
      onBeat: (beat) => expect(lockedSheet, findsNothing, reason: '$beat'),
    );

    expect(lockedSheet, findsNothing);
    expect((standIn as PracticeBillingBridge).refused, isEmpty);
    expect(vm.billing.bought, isEmpty);
  });

  testApp('no snack in the whole run', (tester) async {
    final p = await _start(tester);
    void noSnack(String where) {
      expect(find.byType(SnackBar), findsNothing, reason: where);
      expect(find.byType(TtSnack), findsNothing, reason: where);
    }

    await _toPlayer(tester, p);
    noSnack('step 4');
    await _tagClip(tester, p);
    noSnack('a tag');
    await _tagClip(tester, p);
    await _skipClip(tester, p);
    noSnack('a skip');
    await _tagClip(tester, p);
    await _tagClip(tester, p);
    noSnack('all done');
    await _tap(tester, p, _lit(PracticeTargets.seeReels));
    await _tap(tester, p, _lit(PracticeTargets.reelCard(_reelId(p))));
    await _tap(tester, p, _lit(PracticeTargets.editVideo));
    await _tap(tester, p, find.text('CapCut'));
    noSnack('the hand-off');
    await _tap(tester, p, find.text('Next'));
    noSnack('the done page');
    expect(p.h.editors.sent, isEmpty);
  });

  testApp('TalkBack: on each beat the semantics order is note, lit control, '
      'Skip guide; one announcement per beat', (tester) async {
    final handle = tester.ensureSemantics();
    final p = await _start(tester);
    tester.takeAnnouncements();

    /// The note, then the lit control's proxy (and a group's rows, or
    /// step 2's button in the note), then Skip guide.
    void expectOrder(String beat, int step, [List<String> more = const []]) {
      final proxy = litOf(
        tester,
        p.run!.targets,
        _overlay(tester).litId!,
      ).proxy!;
      final note = _noteWidget(tester);
      final label = _noteLabel(step, note.title, note.body);
      expect(_labels(tester), [
        label,
        proxy.label,
        for (final item in proxy.items) item.label,
        ...more,
        'Skip guide',
      ], reason: beat);
      expect(_liveRegions(tester), [label], reason: beat);
      expect(tester.takeAnnouncements(), isEmpty, reason: beat);
    }

    expectOrder('on', 1);
    _listen(p);
    await _turnOn(tester, p);
    expectOrder('film', 2, ['Add 5 sample clips']);
    await _film(tester, p);
    expectOrder('off', 3);
    await _tap(tester, p, _switch);
    expectOrder('tab', 4);
    await _tap(tester, p, _lit(PracticeTargets.toTagTab));
    expectOrder('startTagging', 4);
    await _tap(tester, p, _lit(PracticeTargets.startTagging));
    expectOrder('tag', 5);
    await _tagClip(tester, p);
    await _tagClip(tester, p);
    expectOrder('skip', 5);
    await _skipClip(tester, p);
    await _tagClip(tester, p);
    await _tagClip(tester, p);
    expectOrder('sorted', 5);
    await _tap(tester, p, _lit(PracticeTargets.seeReels));
    expectOrder('reel', 6);
    await _tap(tester, p, _lit(PracticeTargets.reelCard(_reelId(p))));
    expectOrder('edit', 6);
    await _tap(tester, p, _lit(PracticeTargets.editVideo));
    expectOrder('editor', 6);
    handle.dispose();
  });

  testApp('2x text at 360: on every beat the note does not overlap the hole '
      'and Skip guide is reachable', (tester) async {
    final p = await _start(tester, text: 2);
    final screen = Offset.zero & _phone;

    void check(String beat) {
      final overlay = _overlay(tester);
      final lit = litOf(tester, p.run!.targets, overlay.litId!);
      final hole = coachHoleOf(lit.rect, _phone);
      final note = tester.getRect(_note);
      expect(note.overlaps(hole), isFalse, reason: '$beat: $note over $hole');
      expect(
        screen.intersect(lit.rect).height,
        greaterThan(0),
        reason: '$beat: the lit control is on screen',
      );
      final skip = find.descendant(
        of: _note,
        matching: find.text('Skip guide'),
      );
      final at = tester.getCenter(skip);
      expect(
        screen.contains(at),
        isTrue,
        reason: '$beat: Skip guide on screen',
      );
      final hits = tester.hitTestOnBinding(at);
      expect(
        hits.path.any(
          (e) =>
              e.target is RenderObject &&
              find
                  .descendant(of: _note, matching: find.byType(TextButton))
                  .evaluate()
                  .any((el) => el.renderObject == e.target),
        ),
        isTrue,
        reason: '$beat: Skip guide takes the tap',
      );
    }

    check('on');
    _listen(p);
    await _turnOn(tester, p);
    check('film');
    await _film(tester, p);
    check('off');
    await _tap(tester, p, _switch);
    check('tab');
    await _tap(tester, p, _lit(PracticeTargets.toTagTab));
    check('startTagging');
    await _tap(tester, p, _lit(PracticeTargets.startTagging));
    check('tag');
    await _tagClip(tester, p);
    await _tagClip(tester, p);
    check('skip');
    await _skipClip(tester, p);
    await _tagClip(tester, p);
    await _tagClip(tester, p);
    check('sorted');
    await _tap(tester, p, _lit(PracticeTargets.seeReels));
    check('reel');
    await _tap(tester, p, _lit(PracticeTargets.reelCard(_reelId(p))));
    check('edit');
    await _tap(tester, p, _lit(PracticeTargets.editVideo));
    check('editor');
  });

  testApp('a lit control off screen is brought into view before it is lit '
      '(D-216)', (tester) async {
    // A short phone: back on Home after tagging, the reel's card starts
    // under the nav pill.
    const short = Size(360, 560);
    final p = await _start(tester, phone: short);
    await _toSorted(tester, p);

    await _tap(tester, p, _lit(PracticeTargets.seeReels));

    expect(_beat(p), PracticeBeat.reel);
    final card = tester.getRect(_lit(PracticeTargets.reelCard(_reelId(p))));
    final pill = tester.getRect(find.byType(TtNavPill));
    expect(card.top, greaterThanOrEqualTo(0));
    expect(card.bottom, lessThanOrEqualTo(pill.top), reason: '$card, $pill');
    final lit = litOf(tester, p.run!.targets, _overlay(tester).litId!);
    expect(lit.rect, card);
    // And it acts.
    await _tap(tester, p, _lit(PracticeTargets.reelCard(_reelId(p))));
    expect(_beat(p), PracticeBeat.edit);
  });

  testApp('the ring lights only once the scroll has brought the control into '
      'view: no ring while it scrolls, the ring after (T9-M)', (tester) async {
    const short = Size(360, 560);
    final p = await _start(tester, phone: short);
    await _toSorted(tester, p);

    await tester.tap(_lit(PracticeTargets.seeReels));
    await tester.pump();
    // The page is built and the scroll starts on the next frames.
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_beat(p), PracticeBeat.reel);
    expect(_overlay(tester).light, TtCoachLight.look, reason: 'scrolling');

    await p.settle(tester);
    expect(_overlay(tester).light, TtCoachLight.tap, reason: 'in view');
    final card = tester.getRect(_lit(PracticeTargets.reelCard(_reelId(p))));
    final pill = tester.getRect(find.byType(TtNavPill));
    expect(card.bottom, lessThanOrEqualTo(pill.top));
  });

  testApp('a lit control scrolled out of view again (Leave, Keep going) is '
      'brought back and lit again (T9-M)', (tester) async {
    const short = Size(360, 560);
    final p = await _start(tester, phone: short);
    await _toSorted(tester, p);
    await _tap(tester, p, _lit(PracticeTargets.seeReels));
    expect(_beat(p), PracticeBeat.reel);
    final card = _lit(PracticeTargets.reelCard(_reelId(p)));
    final pill = tester.getRect(find.byType(TtNavPill));
    expect(tester.getRect(card).bottom, lessThanOrEqualTo(pill.top));

    // The page is put back at the top, under the nav pill again.
    final scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ReelsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    scrollable.position.jumpTo(0);
    await tester.pump();
    expect(tester.getRect(card).bottom, greaterThan(pill.top));

    await tester.binding.handlePopRoute();
    await p.settle(tester);
    await tester.tap(find.text('Keep going'));
    await p.settle(tester);

    expect(tester.getRect(card).bottom, lessThanOrEqualTo(pill.top));
    expect(_overlay(tester).light, TtCoachLight.tap);
  });

  testApp('a rotation or a window change that pushes the lit control out of '
      'view brings it back and lights it again (R-M2)', (tester) async {
    // Tall enough for the card to be in view when it is lit.
    final p = await _start(tester);
    await _toSorted(tester, p);
    await _tap(tester, p, _lit(PracticeTargets.seeReels));
    expect(_beat(p), PracticeBeat.reel);
    final card = _lit(PracticeTargets.reelCard(_reelId(p)));
    expect(_overlay(tester).light, TtCoachLight.tap);

    // The phone turns: the same window, now short, as in landscape.
    tester.view.physicalSize = const Size(360, 560) * 3;
    await tester.pump();
    await p.settle(tester);

    final pill = tester.getRect(find.byType(TtNavPill));
    expect(tester.getRect(card).bottom, lessThanOrEqualTo(pill.top));
    expect(tester.getRect(card).top, greaterThanOrEqualTo(0));
    expect(_overlay(tester).light, TtCoachLight.tap);
    // And it acts.
    await _tap(tester, p, card);
    expect(_beat(p), PracticeBeat.edit);
  });

  testApp('a text size change that pushes the lit control out of view brings '
      'it back and lights it again (R-M2)', (tester) async {
    // At 1x the card is in view; at 2x it is twice as tall and runs past the
    // nav pill.
    final p = await _start(tester);
    await _toSorted(tester, p);
    await _tap(tester, p, _lit(PracticeTargets.seeReels));
    expect(_beat(p), PracticeBeat.reel);
    final card = _lit(PracticeTargets.reelCard(_reelId(p)));
    expect(_overlay(tester).light, TtCoachLight.tap);

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pump();
    await p.settle(tester);

    final pill = tester.getRect(find.byType(TtNavPill));
    expect(tester.getRect(card).bottom, lessThanOrEqualTo(pill.top));
    expect(tester.getRect(card).top, greaterThanOrEqualTo(0));
    expect(_overlay(tester).light, TtCoachLight.tap);
  });

  group("Android's predictive-back swipe (R14-10)", () {
    // Each page is a go_router custom transition page, which does not take
    // the gesture; if a later change gave them Material page transitions the
    // gesture would pop the page and skip Leave. These pin it.
    for (final (name, open)
        in <(String, Future<void> Function(WidgetTester, PracticeHarness))>[
          ('the tag player', _toPlayer),
          (
            'the reel page',
            (tester, p) async {
              p.run!.router.go(Routes.reel(_reelId(p)));
              await p.settle(tester);
            },
          ),
          (
            'the hand-off page',
            (tester, p) async {
              unawaited(
                p.run!.router.push(Routes.practiceSendOf(EditorPick.capcut)),
              );
              await p.settle(tester);
            },
          ),
        ]) {
      testApp('on $name it opens Leave and the page stays', (tester) async {
        final p = await _start(tester);
        await open(tester, p);
        final run = p.run!;
        final at = _location(p);

        await _predictiveBack(tester);

        expect(find.text('Leave the practice run?'), findsOneWidget);
        expect(_c(p).read(practiceLeavingProvider), isTrue);
        expect(_location(p), at);
        expect(p.run, same(run));

        await tester.tap(find.text('Keep going'));
        await p.settle(tester);
        expect(find.text('Leave the practice run?'), findsNothing);
        expect(_location(p), at);
        expect(p.run, same(run));
      });
    }
  });

  testApp('Skip guide on any note ends the run (practiceExit(skip) once)', (
    tester,
  ) async {
    late _CountingRunner runner;
    final p = await _start(tester, runner: () => runner = _CountingRunner());

    Future<void> skipGuide(String beat) async {
      final skip = find.descendant(
        of: _note,
        matching: find.text('Skip guide'),
      );
      await tester.tap(skip);
      await tester.tap(skip, warnIfMissed: false);
      await p.waitFor(tester, Future<void>.value());
      for (var i = 0; i < 5 && p.run != null; i++) {
        await p.settle(tester);
      }
      expect(p.run, isNull, reason: beat);
      expect(runner.ends, [PracticeEnd.skip], reason: beat);
      expect(find.text(_closed), findsOneWidget, reason: beat);
      expect(find.byType(TtCoachOverlay), findsNothing, reason: beat);
      runner.ends.clear();
      await tester.pump(const Duration(seconds: 6));
      await p.settle(tester);
    }

    // Step 1.
    await skipGuide('on');

    // Step 2, while the clips land.
    expect(await p.start(tester), isTrue);
    await _turnOn(tester, p);
    await tester.tap(_addSamples);
    await tester.pump(const Duration(milliseconds: 800));
    expect(_guide(p).filming, isTrue);
    await skipGuide('film');

    // Step 6, the editor sheet.
    expect(await p.start(tester), isTrue);
    await _toEditorSheet(tester, p);
    await skipGuide('editor');
  });

  testWidgets('a nudge changes no fact, so nothing that watches the facts '
      'is told again (T5-M3)', (tester) async {
    final container = ProviderContainer.test(
      overrides: [
        practiceLocationProvider.overrideWith(
          () => _At(Uri(path: Routes.reels)),
        ),
        practicePopupOpenProvider.overrideWith(_Closed.new),
        practiceReelIdProvider.overrideWithValue(1),
        practiceGuideControllerProvider.overrideWith(
          () => _Seeded(const PracticeGuideState()),
        ),
        pendingClipsProvider.overrideWith((ref) => Stream.value(const [])),
        skippedCountProvider.overrideWith((ref) => Stream.value(0)),
        reelClipsProvider(1).overrideWith((ref) => Stream.value(const [])),
        shootingModeControllerProvider.overrideWith(_ShootingOn.new),
      ],
    );
    var told = 0;
    container.listen(practiceFactsProvider, (_, _) => told++);
    await tester.pump();
    final before = told;

    container.read(practiceGuideControllerProvider.notifier)
      ..nudge()
      ..nudge();
    await tester.pump();

    expect(container.read(practiceGuideControllerProvider).nudges, 2);
    // Read, so the facts are worked out again for sure.
    container.read(practiceFactsProvider);
    await tester.pump();
    expect(told, before);
    container.dispose();
    await tester.pump();
  });

  group('the landing ends with the run (T9-M)', () {
    Future<(ProviderContainer, _CountingClips)> landing(
      WidgetTester tester,
    ) async {
      final cache = Directory.systemTemp.createTempSync('practice_landing');
      addTearDown(() {
        if (cache.existsSync()) cache.deleteSync(recursive: true);
      });
      final files = (await tester.runAsync(
        () => PracticeSampleFiles.copy(cacheDir: cache),
      ))!;
      final clips = _CountingClips();
      final container = ProviderContainer.test(
        overrides: [
          practiceSampleFilesProvider.overrideWithValue(files),
          clipsRepositoryProvider.overrideWithValue(clips),
        ],
      );
      unawaited(
        container
            .read(practiceGuideControllerProvider.notifier)
            .addSamples(reducedMotion: false),
      );
      // The first lands at 300 ms, the second 450 ms later.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 10));
      expect(clips.adds, 2);
      return (container, clips);
    }

    testWidgets('the container going stops the wait: no timer is left', (
      tester,
    ) async {
      final (container, clips) = await landing(tester);

      container.dispose();
      // No pump from here: a timer the landing left would fail the test.
      expect(clips.adds, 2);
    });

    testWidgets('the container going lands no more clips', (tester) async {
      final (container, clips) = await landing(tester);

      container.dispose();
      await tester.pump(const Duration(seconds: 10));

      expect(clips.adds, 2);
    });
  });

  testWidgets('while the clips land a To tag stream that lags still shows '
      'step 2 (F9)', (tester) async {
    // A To tag stream that has not answered yet.
    final never = StreamController<List<Clip>>.broadcast();
    addTearDown(() => unawaited(never.close()));
    ProviderContainer containerWith(PracticeGuideState guide) =>
        ProviderContainer.test(
          overrides: [
            practiceLocationProvider.overrideWith(
              () => _At(Uri(path: Routes.reels)),
            ),
            practicePopupOpenProvider.overrideWith(_Closed.new),
            practiceReelIdProvider.overrideWithValue(1),
            practiceGuideControllerProvider.overrideWith(() => _Seeded(guide)),
            pendingClipsProvider.overrideWith((ref) => never.stream),
            skippedCountProvider.overrideWith((ref) => Stream.value(0)),
            reelClipsProvider(1).overrideWith((ref) => Stream.value(const [])),
            shootingModeControllerProvider.overrideWith(_ShootingOn.new),
          ],
        );
    const street = PracticeSample(name: 'street', durationMs: 4000);

    final landing = containerWith(
      const PracticeGuideState(filming: true, samples: {7: street}),
    )..listen(practiceBeatProvider, (_, _) {});
    await tester.pump();
    expect(landing.read(practiceFactsProvider).recorded, 1);
    expect(landing.read(practiceFactsProvider).pending, 0);
    expect(landing.read(practiceFactsProvider).filming, isTrue);
    expect(landing.read(practiceBeatProvider), PracticeBeat.film);

    // The same facts once the landing is over: the reel beat (rule 5).
    final over = containerWith(const PracticeGuideState(samples: {7: street}))
      ..listen(practiceBeatProvider, (_, _) {});
    await tester.pump();
    expect(over.read(practiceBeatProvider), PracticeBeat.reel);
    landing.dispose();
    over.dispose();
    await tester.pump();
  });
}
