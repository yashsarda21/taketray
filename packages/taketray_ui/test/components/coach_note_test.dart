import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray_ui/src/tokens/tokens.g.dart'
    show ttDarkScheme, ttLightScheme;
import 'package:taketray_ui/taketray_ui.dart';

import '../support/tt_accessibility.dart';
import '../support/tt_test_app.dart';

// A phone-sized area, as the overlay gets it.
const _area = Size(360, 800);

const _title = 'Open your reel.';
const _body = 'Every reel you plan lives here, on Reels.';
const _semantics = 'Practice guide, step 1 of 7';

Widget _note({
  int step = 1,
  String title = _title,
  String body = _body,
  VoidCallback? onSkip,
  Widget? control,
  TtCoachSide? side,
  double arrowX = 0,
  bool outlined = false,
  String? semanticsLabel = _semantics,
}) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 16),
  child: TtCoachNote(
    stepLabel: 'Step $step of 7',
    step: step,
    title: title,
    body: body,
    skipLabel: 'Skip guide',
    onSkip: onSkip ?? () {},
    control: control,
    side: side,
    arrowX: arrowX,
    outlined: outlined,
    semanticsLabel: semanticsLabel,
  ),
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool disableAnimations = false,
}) async {
  tester.view
    ..physicalSize = _area
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // A fresh app each time, so a change of theme is not an animation.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    ttTestApp(
      Align(alignment: Alignment.topCenter, child: child),
      brightness: brightness,
      textScale: textScale,
      disableAnimations: disableAnimations,
    ),
  );
}

/// The decoration of the note's box: the one with the elevation.
BoxDecoration _box(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(TtCoachNote),
        matching: find.byType(DecoratedBox),
      ),
    )
    .map((w) => w.decoration)
    .whereType<BoxDecoration>()
    .firstWhere((d) => d.boxShadow != null && d.boxShadow!.isNotEmpty);

Finder _dot(int k) => find.byKey(ValueKey('tt-coach-dot-$k'));

Color _dotColor(WidgetTester tester, int k) =>
    (tester.widget<DecoratedBox>(_dot(k)).decoration as BoxDecoration).color!;

/// Every semantics node, in the order a screen reader walks them.
List<SemanticsNode> _walk(WidgetTester tester) {
  final out = <SemanticsNode>[];
  void visit(SemanticsNode node) {
    out.add(node);
    node
        .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
        .forEach(visit);
  }

  final root = tester
      .renderObject(find.byType(Scaffold))
      .owner!
      .semanticsOwner
      ?.rootSemanticsNode;
  if (root != null) visit(root);
  return out;
}

/// The labels of the semantics nodes that have one, in reading order.
List<String> _labels(WidgetTester tester) => [
  for (final node in _walk(tester))
    if (node.label.isNotEmpty) node.label,
];

void main() {
  group('coachHoleOf', () {
    test('6 dp out on each side; left clamped to 4; width clamped to the '
        'area (guide.js:278-280)', () {
      // The brief's figure was 56; guide.js gives 50 + 12 = 62 (F7).
      expect(
        coachHoleOf(const Rect.fromLTWH(0, 100, 50, 40), const Size(360, 800)),
        const Rect.fromLTWH(4, 94, 62, 52),
      );
    });

    test('a control clear of the edges is just 6 dp out', () {
      expect(
        coachHoleOf(
          const Rect.fromLTWH(100, 200, 80, 48),
          const Size(360, 800),
        ),
        const Rect.fromLTWH(94, 194, 92, 60),
      );
    });

    test('a control at the right edge stops 4 dp short of it', () {
      final hole = coachHoleOf(
        const Rect.fromLTWH(300, 100, 56, 40),
        const Size(360, 800),
      );
      expect(hole.left, 294);
      expect(hole.right, 356);
    });

    test('a control wider than the area is held to 4 dp from both sides', () {
      final hole = coachHoleOf(
        const Rect.fromLTWH(-20, 100, 500, 40),
        const Size(360, 800),
      );
      expect(hole.left, 4);
      expect(hole.right, 356);
    });
  });

  group('coachHoleRadius', () {
    test('the control radius plus 6: 12 + 6 = 18', () {
      expect(coachHoleRadius(12, const Size(200, 60)), 18);
    });

    test('capped at half the height: 26 / 2 = 13', () {
      expect(coachHoleRadius(12, const Size(200, 26)), 13);
    });

    test('capped at half the width', () {
      expect(coachHoleRadius(12, const Size(20, 60)), 10);
    });

    test('a square control (radius 0) gets 6', () {
      expect(coachHoleRadius(0, const Size(200, 60)), 6);
    });
  });

  group('placeCoachNote', () {
    const hole = Rect.fromLTWH(16, 100, 100, 52);

    TtCoachPlacement place({
      Rect at = hole,
      Size area = _area,
      double height = 150,
      EdgeInsets insets = EdgeInsets.zero,
      bool video = false,
    }) => placeCoachNote(
      hole: at,
      area: area,
      noteHeight: height,
      insets: insets,
      video: video,
    );

    test('room below -> below, top = hole.bottom + 14 (above fits too: '
        'below is preferred)', () {
      // below = 800 - 452 - 22 = 326; above = 400 - 22 = 378; both fit 150.
      final p = place(at: const Rect.fromLTWH(16, 400, 100, 52));
      expect(p.side, TtCoachSide.below);
      expect(p.top, 452 + 14);
      expect(p.maxHeight, 326);
    });

    test('room only below -> below', () {
      final p = place();
      expect(p.side, TtCoachSide.below);
      expect(p.top, 152 + 14);
      // 800 - 152 - 14 - 8
      expect(p.maxHeight, 626);
    });

    test(
      'no room below, room above -> above, top = hole.top - 14 - height',
      () {
        final p = place(at: const Rect.fromLTWH(16, 700, 100, 52));
        expect(p.side, TtCoachSide.above);
        expect(p.top, 700 - 14 - 150);
        // 700 - 14 - 8
        expect(p.maxHeight, 678);
      },
    );

    test('a note that just fits below goes below; one a hair taller is cut '
        'to the room below (the larger side)', () {
      // below = 800 - 152 - 14 - 8 = 626; above = 100 - 14 - 8 = 78.
      expect(place(height: 626).side, TtCoachSide.below);
      expect(place(height: 626).maxHeight, 626);
      final cut = place(height: 626.5);
      expect(cut.side, TtCoachSide.below);
      expect(cut.maxHeight, 626);
    });

    test('a note that just fits above (and not below) goes above', () {
      const low = Rect.fromLTWH(16, 700, 100, 52);
      // above = 700 - 14 - 8 = 678; below = 800 - 752 - 22 = 26
      expect(place(at: low, height: 678).side, TtCoachSide.above);
      // Too tall for both: the larger room, above.
      expect(place(at: low, height: 679).side, TtCoachSide.above);
    });

    test('neither fits -> the larger side, maxHeight = its room', () {
      const small = Size(360, 300);
      // above = 140 - 22 = 118; below = 300 - 192 - 22 = 86.
      final up = place(
        at: const Rect.fromLTWH(16, 140, 100, 52),
        area: small,
        height: 400,
      );
      expect(up.side, TtCoachSide.above);
      expect(up.maxHeight, 118);
      // The note is cut to the room, so it ends 14 dp over the hole.
      expect(up.top, 140 - 14 - 118);
      // above = 100 - 22 = 78; below = 300 - 152 - 22 = 126.
      final down = place(area: small, height: 400);
      expect(down.side, TtCoachSide.below);
      expect(down.maxHeight, 126);
      expect(down.top, 152 + 14);
    });

    test('equal rooms: below', () {
      // area 300, hole 100..152 -> below 126; hole top 148 -> above 126.
      final p = place(
        at: const Rect.fromLTWH(16, 148, 100, 52),
        area: const Size(360, 148 + 52 + 14 + 8 + 126),
        height: 400,
      );
      expect(p.side, TtCoachSide.below);
    });

    test('no room on either side: maxHeight is 0, never negative', () {
      final p = place(
        at: const Rect.fromLTWH(16, 8, 100, 90),
        area: const Size(360, 100),
        height: 50,
      );
      expect(p.maxHeight, 0);
    });

    test('the system bars keep the note 8 dp clear (R14-11)', () {
      const high = Rect.fromLTWH(16, 200, 100, 52);
      // Room above, room below, with a note too tall for either.
      final plain = place(at: high, height: 2000);
      final bars = place(
        at: high,
        height: 2000,
        insets: const EdgeInsets.only(top: 40, bottom: 24),
      );
      // below = 800 - 252 - 14 - 8 = 526; with a 24 dp bar: 502.
      expect(plain.side, TtCoachSide.below);
      expect(plain.maxHeight, 526);
      expect(bars.maxHeight, 502);
      // above = 200 - 14 - (40 + 8) = 138 with the bar.
      final above = place(
        at: const Rect.fromLTWH(16, 700, 100, 52),
        height: 2000,
        insets: const EdgeInsets.only(top: 40),
      );
      expect(above.side, TtCoachSide.above);
      expect(above.maxHeight, 700 - 14 - 48);
    });

    test(
      'video keeps 40 dp from the top; insets.top 32 keeps 40 either way',
      () {
        const low = Rect.fromLTWH(16, 700, 100, 52);
        // No insets: 8 dp normally, 40 dp on video.
        expect(place(at: low, height: 2000).maxHeight, 700 - 14 - 8);
        expect(
          place(at: low, height: 2000, video: true).maxHeight,
          700 - 14 - 40,
        );
        // insets.top 32: 32 + 8 = 40 normally, max(40, 40) = 40 on video.
        const bar = EdgeInsets.only(top: 32);
        expect(
          place(at: low, height: 2000, insets: bar).maxHeight,
          700 - 14 - 40,
        );
        expect(
          place(at: low, height: 2000, insets: bar, video: true).maxHeight,
          700 - 14 - 40,
        );
        // insets.top 50: 58 either way.
        const tall = EdgeInsets.only(top: 50);
        expect(
          place(at: low, height: 2000, insets: tall, video: true).maxHeight,
          700 - 14 - 58,
        );
      },
    );

    test('video changes which side fits', () {
      // above (normal) = 60 - 14 - 8 = 38; on video 60 - 14 - 40 = 6.
      const area = Size(360, 160);
      const at = Rect.fromLTWH(16, 60, 100, 52);
      // below = 160 - 112 - 22 = 26
      expect(place(at: at, area: area, height: 30).side, TtCoachSide.above);
      final video = place(at: at, area: area, height: 30, video: true);
      expect(video.side, TtCoachSide.below);
      expect(video.maxHeight, 26);
    });

    test("arrowX is the hole centre - 16 - 7, from the note's left", () {
      // hole 16..116: centre 66.
      expect(place().arrowX, 66 - 23);
      expect(place(at: const Rect.fromLTWH(150, 100, 60, 52)).arrowX, 180 - 23);
    });

    test('arrowX clamps to 18 at the left edge', () {
      // centre 20 -> -3.
      expect(place(at: const Rect.fromLTWH(4, 100, 32, 52)).arrowX, 18);
    });

    test('arrowX clamps to noteWidth - 32 (= area.width - 64) at the right '
        'edge, with a hole centred 5 dp from it (F7)', () {
      // hole 335..375 would leave the area; use the real clamp: centre 355.
      final p = place(at: const Rect.fromLTWH(335, 100, 40, 52));
      expect(p.arrowX, 360 - 64);
      // The arrow (14 wide) then ends 18 dp from the note's right edge.
      const noteWidth = 360 - 32.0;
      expect(p.arrowX + 14, noteWidth - 18);
    });

    test(
      'a very narrow area still puts the arrow at least 18 from the left',
      () {
        expect(
          place(
            at: const Rect.fromLTWH(4, 100, 20, 52),
            area: const Size(80, 800),
          ).arrowX,
          18,
        );
      },
    );

    test('a placement compares by value', () {
      expect(place(), place());
      expect(place().hashCode, place().hashCode);
      expect(place(), isNot(place(at: const Rect.fromLTWH(16, 700, 100, 52))));
    });

    test('coachNoteWidthOf is the area less 16 dp on each side', () {
      expect(coachNoteWidthOf(const Size(360, 800)), 328);
    });
  });

  group('TtColors for the coach', () {
    testWidgets('coachGlow is marigold #FFB952 in light, #FAA800 in dark', (
      tester,
    ) async {
      for (final (brightness, glow) in [
        (Brightness.light, const Color(0xFFFFB952)),
        (Brightness.dark, const Color(0xFFFAA800)),
      ]) {
        await _pump(tester, _note(), brightness: brightness);
        final colors = tester.element(find.byType(TtCoachNote)).tt.colors;
        expect(colors.coachGlow, glow, reason: brightness.name);
        // Read from the scheme constants, not a copy of the hex.
        expect(
          colors.coachGlow,
          brightness == Brightness.light
              ? ttDarkScheme.tertiary
              : ttDarkScheme.tertiaryContainer,
        );
      }
    });

    testWidgets('coachStepInk is #825500 in both themes', (tester) async {
      for (final brightness in Brightness.values) {
        await _pump(tester, _note(), brightness: brightness);
        final colors = tester.element(find.byType(TtCoachNote)).tt.colors;
        expect(colors.coachStepInk, const Color(0xFF825500));
        expect(colors.coachStepInk, ttLightScheme.tertiary);
      }
    });

    test('lerp mixes both', () {
      final light = TtColors.fromScheme(ttLightScheme);
      final dark = TtColors.fromScheme(ttDarkScheme);
      expect(light.lerp(dark, 0).coachGlow, light.coachGlow);
      expect(light.lerp(dark, 1).coachGlow, dark.coachGlow);
      expect(
        light.lerp(dark, 0.5).coachGlow,
        Color.lerp(light.coachGlow, dark.coachGlow, 0.5),
      );
    });
  });

  group('TtCoachNote', () {
    testWidgets('light: white box, radius 20, elevation 3; step, Skip guide, '
        'title, body in order', (tester) async {
      await _pump(tester, _note());
      final decoration = _box(tester);
      expect(decoration.color, const Color(0xFFFFFFFF));
      expect(decoration.borderRadius, BorderRadius.circular(20));
      expect(decoration.boxShadow, TtElevationTokens.level3);
      // 16 dp in from each side of a 360 dp area.
      expect(tester.getSize(find.byType(TtCoachNote)).width, 328);
      expect(tester.getTopLeft(find.byType(TtCoachNote)).dx, 16);

      final step = tester.getTopLeft(find.text('Step 1 of 7'));
      final skip = tester.getTopLeft(find.text('Skip guide'));
      final title = tester.getTopLeft(find.text(_title));
      final body = tester.getTopLeft(find.text(_body));
      expect(step.dx, lessThan(skip.dx));
      expect((step.dy - skip.dy).abs(), lessThan(8));
      expect(skip.dy, lessThan(title.dy));
      expect(title.dy, lessThan(body.dy));

      final scheme = tester.element(find.text(_title)).scheme;
      expect(
        tester.widget<Text>(find.text(_title)).style!.color,
        scheme.onSurface,
      );
      expect(
        tester.widget<Text>(find.text(_body)).style!.color,
        scheme.onSurfaceVariant,
      );
      expect(
        tester.widget<Text>(find.text('Step 1 of 7')).style!.color,
        scheme.onSurfaceVariant,
      );
      expect(
        tester.widget<Text>(find.text(_title)).style!.fontWeight,
        FontWeight.w700,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('padding is 6 / 16 / 14 and the title sits 4 dp over the '
        'body', (tester) async {
      await _pump(tester, _note(title: 'One line', body: 'Two'));
      final note = tester.getRect(find.byType(TtCoachNote));
      expect(tester.getTopLeft(find.text('One line')).dx - note.left, 16);
      final title = tester.getRect(find.text('One line'));
      final body = tester.getRect(find.text('Two'));
      expect(body.top - title.bottom, 4);
      expect(note.bottom - body.bottom, 14);
      // The top row is at least 40 dp tall and starts 6 dp down.
      final row = tester.getRect(find.byKey(const ValueKey('tt-coach-top')));
      expect(row.top - note.top, 6);
      expect(row.height, greaterThanOrEqualTo(40));
      expect(title.top - row.bottom, 4);
    });

    testWidgets('dark: inverseSurface box, inverseOnSurface title, body at '
        '78 %', (tester) async {
      await _pump(tester, _note(), brightness: Brightness.dark);
      final scheme = tester.element(find.text(_title)).scheme;
      expect(_box(tester).color, scheme.inverseSurface);
      expect(
        tester.widget<Text>(find.text(_title)).style!.color,
        scheme.onInverseSurface,
      );
      expect(
        tester.widget<Text>(find.text(_body)).style!.color,
        scheme.onInverseSurface.withValues(alpha: 0.78),
      );
      expect(
        tester.widget<Text>(find.text('Step 1 of 7')).style!.color,
        scheme.onInverseSurface.withValues(alpha: 0.78),
      );
      // Skip guide is the inverse primary.
      expect(
        DefaultTextStyle.of(tester.element(find.text('Skip guide')))
            .style
            .color,
        scheme.inversePrimary,
      );
    });

    testWidgets('light: Skip guide is the primary', (tester) async {
      await _pump(tester, _note());
      expect(
        DefaultTextStyle.of(tester.element(find.text('Skip guide')))
            .style
            .color,
        tester.element(find.text(_title)).scheme.primary,
      );
    });

    testWidgets('step labels use tabular figures', (tester) async {
      await _pump(tester, _note());
      expect(
        tester.widget<Text>(find.text('Step 1 of 7')).style!.fontFeatures,
        contains(const ui.FontFeature.tabularFigures()),
      );
    });

    testWidgets('dots: 7, the current one 16 dp wide in #825500, earlier '
        'ones 55 %, later ones 20 %', (tester) async {
      for (final brightness in Brightness.values) {
        await _pump(tester, _note(step: 3), brightness: brightness);
        final fg = tester.element(find.text(_title)).scheme;
        final ink = brightness == Brightness.light
            ? fg.onSurface
            : fg.onInverseSurface;
        for (var k = 1; k <= 7; k++) {
          expect(_dot(k), findsOneWidget, reason: '$k');
        }
        expect(_dot(8), findsNothing);
        expect(tester.getSize(_dot(3)), const Size(16, 6));
        expect(_dotColor(tester, 3), const Color(0xFF825500));
        for (final k in [1, 2]) {
          expect(tester.getSize(_dot(k)), const Size(6, 6));
          expect(_dotColor(tester, k), ink.withValues(alpha: 0.55));
        }
        for (final k in [4, 5, 6, 7]) {
          expect(tester.getSize(_dot(k)), const Size(6, 6));
          expect(_dotColor(tester, k), ink.withValues(alpha: 0.20));
        }
        // 4 dp between neighbours.
        expect(
          tester.getTopLeft(_dot(2)).dx - tester.getTopRight(_dot(1)).dx,
          4,
        );
        expect(
          tester.getTopLeft(_dot(4)).dx - tester.getTopRight(_dot(3)).dx,
          4,
        );
      }
    });

    testWidgets('step 1 and step 7: the current dot is first and last', (
      tester,
    ) async {
      await _pump(tester, _note());
      expect(tester.getSize(_dot(1)).width, 16);
      expect(_dotColor(tester, 2), isNot(const Color(0xFF825500)));
      await _pump(tester, _note(step: 7));
      expect(tester.getSize(_dot(7)).width, 16);
      expect(_dotColor(tester, 6), isNot(const Color(0xFF825500)));
    });

    testWidgets('text 1.5: no dots, "Step 3 of 7" stays, the row wraps, no '
        'overflow at 360 dp', (tester) async {
      for (final scale in [1.5, 2.0]) {
        await _pump(tester, _note(step: 3), textScale: scale);
        for (var k = 1; k <= 7; k++) {
          expect(_dot(k), findsNothing, reason: '$scale');
        }
        expect(find.text('Step 3 of 7'), findsOneWidget);
        expect(find.text('Skip guide'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$scale');
        // Everything stays inside the note.
        final note = tester.getRect(find.byType(TtCoachNote));
        for (final finder in [
          find.text('Step 3 of 7'),
          find.text('Skip guide'),
          find.text(_title),
          find.text(_body),
        ]) {
          final r = tester.getRect(finder);
          expect(r.left, greaterThanOrEqualTo(note.left));
          expect(r.right, lessThanOrEqualTo(note.right));
        }
        // 2x: radius 24.
        expect(_box(tester).borderRadius, BorderRadius.circular(24));
      }
    });

    testWidgets('text 1.4: the dots stay and the radius stays 20', (
      tester,
    ) async {
      await _pump(tester, _note(step: 3), textScale: 1.4);
      expect(_dot(1), findsOneWidget);
      expect(_box(tester).borderRadius, BorderRadius.circular(20));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a capped note scrolls its text and keeps Skip guide and the '
        'control on screen (2x)', (tester) async {
      const long =
          'When you are ready to edit, tap Edit video. The editor sheet opens '
          'with all four clips in the order you filmed them, and you can '
          'send them on from there. This is a long note on purpose, so that '
          'it has to scroll at large text.';
      await _pump(
        tester,
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: _note(
            body: long,
            control: const TtButton(
              label: 'Add 5 sample clips',
              onPressed: _no,
            ),
          ),
        ),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      final note = tester.getRect(find.byType(TtCoachNote));
      expect(note.height, lessThanOrEqualTo(360));
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scrollable.position.maxScrollExtent, greaterThan(0));
      // Skip guide and the control are outside the scrolled text.
      for (final finder in [
        find.text('Skip guide'),
        find.text('Add 5 sample clips'),
      ]) {
        final r = tester.getRect(finder);
        expect(r.top, greaterThanOrEqualTo(note.top));
        expect(r.bottom, lessThanOrEqualTo(note.bottom));
      }
      // The text never runs over the control.
      final control = tester.getRect(find.byType(TtButton));
      final body = tester.getRect(find.byType(SingleChildScrollView));
      expect(body.bottom, lessThanOrEqualTo(control.top));
      // Scrolling to the end shows the last line.
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      expect(
        tester.getRect(find.textContaining('scroll at large text')).bottom,
        lessThanOrEqualTo(body.bottom + 0.5),
      );
    });

    testWidgets('a short note does not scroll', (tester) async {
      await _pump(tester, _note());
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scrollable.position.maxScrollExtent, 0);
    });

    testWidgets('Skip guide: a 48 dp target, read "Skip guide", calls onSkip', (
      tester,
    ) async {
      var skipped = 0;
      await _pump(tester, _note(onSkip: () => skipped++));
      final handle = tester.ensureSemantics();
      final node = tester.getSemantics(find.bySemanticsLabel('Skip guide'));
      expect(node.rect.height, greaterThanOrEqualTo(48));
      expect(node.rect.width, greaterThanOrEqualTo(48));
      final data = node.getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.label, 'Skip guide');
      await tester.tap(find.text('Skip guide'));
      expect(skipped, 1);
      // The corner of the 48 dp target, outside the 40 dp pill, still taps.
      final target = tester.getRect(find.byType(TextButton));
      await tester.tapAt(target.bottomLeft + const Offset(2, -2));
      expect(skipped, 2);
      handle.dispose();
    });

    testWidgets('semantics: one note node "Practice guide, step 1 of 7" with '
        'title and body, then Skip guide last', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _note());
      expect(_labels(tester), ['$_semantics\n$_title\n$_body', 'Skip guide']);
      final nodes = _walk(tester).where((n) => n.label.isNotEmpty).toList();
      expect((nodes.first.sortKey! as OrdinalSortKey).order, 0);
      expect((nodes.last.sortKey! as OrdinalSortKey).order, 2);
      // The step text and the dots are not read on their own.
      expect(_labels(tester).where((l) => l == 'Step 1 of 7'), isEmpty);
      handle.dispose();
    });

    testWidgets('semantics: note, then the control, then Skip guide', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        _note(
          control: const TtButton(label: 'Add 5 sample clips', onPressed: _no),
        ),
      );
      expect(_labels(tester), [
        '$_semantics\n$_title\n$_body',
        'Add 5 sample clips',
        'Skip guide',
      ]);
      handle.dispose();
    });

    testWidgets('semantics: no semanticsLabel falls back to the step label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _note(semanticsLabel: null));
      expect(_labels(tester).first, startsWith('Step 1 of 7\n$_title'));
      handle.dispose();
    });

    testWidgets('semantics: the same under a block, with a lit control '
        'beside the note', (tester) async {
      // The overlay puts the note, a proxy for the lit control and Skip guide
      // under one parent. The note adds no node of its own around them, so
      // the proxy (order 1) lands between the note (0) and Skip guide (2).
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        Stack(
          children: [
            Semantics(
              container: true,
              label: 'proxy',
              sortKey: const OrdinalSortKey(1),
              child: const SizedBox(width: 50, height: 50),
            ),
            _note(),
          ],
        ),
      );
      expect(_labels(tester), [
        '$_semantics\n$_title\n$_body',
        'proxy',
        'Skip guide',
      ]);
      handle.dispose();
    });

    testWidgets('the body is a live region', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _note());
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp(_body)));
      expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
      // Skip guide is not.
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Skip guide'))
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isFalse,
      );
      handle.dispose();
    });

    testWidgets('outlined: a 3 dp coachGlow outline; not outlined: none', (
      tester,
    ) async {
      await _pump(tester, _note());
      expect(_box(tester).boxShadow, TtElevationTokens.level3);
      await _pump(tester, _note(outlined: true));
      final glow = tester.element(find.text(_title)).tt.colors.coachGlow;
      final shadows = _box(tester).boxShadow!;
      expect(shadows.length, TtElevationTokens.level3.length + 1);
      expect(shadows.last.color, glow);
      expect(shadows.last.spreadRadius, 3);
      expect(shadows.last.blurRadius, 0);
      // It is paint only: the note is the same size.
      expect(tester.getSize(find.byType(TtCoachNote)).width, 328);
    });

    testWidgets('the arrow: 14 dp square turned 45 degrees, 6 dp over the '
        "edge facing the hole, at arrowX from the note's left", (tester) async {
      await _pump(tester, _note(side: TtCoachSide.below, arrowX: 40));
      final note = tester.getRect(find.byType(TtCoachNote));
      final arrow = find.byKey(const ValueKey('tt-coach-arrow'));
      expect(arrow, findsOneWidget);
      expect(tester.getSize(arrow), const Size(14, 14));
      // Un-turned its left is arrowX and it hangs 6 dp over the top edge, so
      // its centre (the turn keeps it) is arrowX + 7 across and 1 dp inside.
      final centre = tester.getCenter(arrow);
      expect(centre.dx - note.left, closeTo(40 + 7, 0.01));
      expect(centre.dy - note.top, closeTo(-6 + 7, 0.01));
      final turned = tester.widget<Transform>(
        find.ancestor(of: arrow, matching: find.byType(Transform)).first,
      );
      expect(turned.transform.getRotation().storage[0], closeTo(0.7071, 0.001));
      final dec =
          tester.widget<DecoratedBox>(arrow).decoration as BoxDecoration;
      expect(dec.color, _box(tester).color);
      expect(dec.borderRadius, BorderRadius.circular(2));

      await _pump(tester, _note(side: TtCoachSide.above, arrowX: 70));
      final above = tester.getRect(find.byType(TtCoachNote));
      final up = tester.getCenter(arrow);
      expect(up.dx - above.left, closeTo(70 + 7, 0.01));
      // 6 dp over the bottom edge: 1 dp inside it.
      expect(above.bottom - up.dy, closeTo(-6 + 7, 0.01));
    });

    testWidgets("the arrow adds nothing to the note's size, and is absent "
        'with no side', (tester) async {
      await _pump(tester, _note());
      final bare = tester.getSize(find.byType(TtCoachNote));
      expect(find.byKey(const ValueKey('tt-coach-arrow')), findsNothing);
      await _pump(tester, _note(side: TtCoachSide.below, arrowX: 20));
      expect(tester.getSize(find.byType(TtCoachNote)), bare);
      await _pump(tester, _note(side: TtCoachSide.above, arrowX: 20));
      expect(tester.getSize(find.byType(TtCoachNote)), bare);
    });

    testWidgets('a note placed by placeCoachNote has its arrow under the '
        'hole', (tester) async {
      // The whole chain, as the overlay does it: hole -> placement -> note.
      final hole = coachHoleOf(const Rect.fromLTWH(250, 300, 80, 48), _area);
      final placement = placeCoachNote(
        hole: hole,
        area: _area,
        noteHeight: 150,
        insets: EdgeInsets.zero,
      );
      await _pump(
        tester,
        _note(side: placement.side, arrowX: placement.arrowX),
      );
      final arrow = tester.getCenter(
        find.byKey(const ValueKey('tt-coach-arrow')),
      );
      // The arrow's centre is under the hole's centre (note left = 16).
      expect(arrow.dx, closeTo(hole.center.dx, 0.5));
    });

    testWidgets('the control sits under the text with a 10 dp gap, left '
        'aligned', (tester) async {
      await _pump(
        tester,
        _note(
          body: 'Two',
          control: const TtButton(label: 'Add 5 sample clips', onPressed: _no),
        ),
      );
      final body = tester.getRect(find.text('Two'));
      final control = tester.getRect(find.byType(TtButton));
      expect(control.top, greaterThanOrEqualTo(body.bottom + 10));
      expect(control.left, 16 + 16);
      final note = tester.getRect(find.byType(TtCoachNote));
      expect(note.bottom - control.bottom, greaterThanOrEqualTo(14));
    });

    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}: accessible (expectTtAccessible)', (
        tester,
      ) async {
        await _pump(
          tester,
          _note(
            step: 2,
            side: TtCoachSide.below,
            arrowX: 40,
            control: const TtCoachGlow(
              radius: 28,
              child: TtButton(label: 'Add 5 sample clips', onPressed: _no),
            ),
          ),
          brightness: brightness,
        );
        await tester.pump();
        await expectTtAccessible(tester);
      });

      testWidgets('${brightness.name}: accessible at 2x text', (tester) async {
        await _pump(
          tester,
          _note(side: TtCoachSide.above, arrowX: 40),
          brightness: brightness,
          textScale: 2,
        );
        await tester.pump();
        await expectTtAccessible(tester);
      });
    }
  });

  group('TtCoachStepRow', () {
    Widget row({
      int step = 3,
      VoidCallback? onSkip,
      bool onPage = true,
      String? skipLabel = 'Skip guide',
    }) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: TtCoachStepRow(
        stepLabel: 'Step $step of 7',
        step: step,
        skipLabel: skipLabel,
        onSkip: onSkip,
        onPage: onPage,
      ),
    );

    testWidgets('onPage: 48 dp, page colours, the current dot tertiary', (
      tester,
    ) async {
      await _pump(tester, row(onSkip: () {}));
      expect(tester.getSize(find.byType(TtCoachStepRow)).height, 48);
      final scheme = tester.element(find.text('Step 3 of 7')).scheme;
      expect(
        tester.widget<Text>(find.text('Step 3 of 7')).style!.color,
        scheme.onSurfaceVariant,
      );
      expect(
        DefaultTextStyle.of(tester.element(find.text('Skip guide')))
            .style
            .color,
        scheme.primary,
      );
      expect(_dotColor(tester, 3), scheme.tertiary);
      expect(tester.getSize(_dot(3)), const Size(16, 6));
      expect(_dotColor(tester, 1), scheme.onSurface.withValues(alpha: 0.50));
      expect(_dotColor(tester, 2), scheme.onSurface.withValues(alpha: 0.50));
      expect(_dotColor(tester, 4), scheme.onSurface.withValues(alpha: 0.18));
      expect(_dotColor(tester, 7), scheme.onSurface.withValues(alpha: 0.18));
    });

    testWidgets('onPage in dark: the dark tertiary, no note colours', (
      tester,
    ) async {
      await _pump(tester, row(onSkip: () {}), brightness: Brightness.dark);
      final scheme = tester.element(find.text('Step 3 of 7')).scheme;
      expect(_dotColor(tester, 3), scheme.tertiary);
      expect(
        tester.widget<Text>(find.text('Step 3 of 7')).style!.color,
        scheme.onSurfaceVariant,
      );
    });

    testWidgets('no Skip guide without onSkip, even with a label; still '
        '48 dp', (tester) async {
      await _pump(tester, row());
      expect(find.text('Skip guide'), findsNothing);
      expect(find.byType(TextButton), findsNothing);
      expect(tester.getSize(find.byType(TtCoachStepRow)).height, 48);
      expect(find.text('Step 3 of 7'), findsOneWidget);
    });

    testWidgets('Skip guide calls onSkip and is a 48 dp button', (
      tester,
    ) async {
      var skipped = 0;
      final handle = tester.ensureSemantics();
      await _pump(tester, row(onSkip: () => skipped++));
      await tester.tap(find.text('Skip guide'));
      expect(skipped, 1);
      final node = tester.getSemantics(find.bySemanticsLabel('Skip guide'));
      expect(node.rect.height, greaterThanOrEqualTo(48));
      expect(node.getSemanticsData().flagsCollection.isButton, isTrue);
      handle.dispose();
    });

    testWidgets('at text 2x: no dots, the step stays, no overflow', (
      tester,
    ) async {
      await _pump(tester, row(onSkip: () {}), textScale: 2);
      expect(_dot(1), findsNothing);
      expect(find.text('Step 3 of 7'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the dots are not read; the step is', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, row());
      expect(_labels(tester), ['Step 3 of 7']);
      handle.dispose();
    });

    for (final brightness in Brightness.values) {
      testWidgets('${brightness.name}: accessible', (tester) async {
        await _pump(tester, row(onSkip: () {}), brightness: brightness);
        await expectTtAccessible(tester);
      });
    }
  });

  group('TtCoachGlow', () {
    Widget glow() => const Center(
      child: TtCoachGlow(radius: 24, child: SizedBox(width: 100, height: 48)),
    );

    RRect around(Rect box, double spread, double radius) =>
        RRect.fromRectAndRadius(
          box.inflate(spread),
          Radius.circular(radius + spread),
        );

    testWidgets('the halo starts at the ring (75 %), grows to 12 dp past it '
        'and fades to 0 by 70 % of 1.6 s', (tester) async {
      await _pump(tester, glow());
      // The painter works in the child's own space.
      final box = Offset.zero & tester.getSize(find.byType(TtCoachGlow));
      final glowColor = tester
          .element(find.byType(TtCoachGlow))
          .tt
          .colors
          .coachGlow;
      final ring = around(box, 3, 24);
      final inner = RRect.fromRectAndRadius(box, const Radius.circular(24));

      // t = 0: the halo is the ring's own width, at 75 %, under the ring.
      expect(
        find.byType(TtCoachGlow),
        paints
          ..drrect(
            color: glowColor.withValues(alpha: 0.75),
            outer: ring,
            inner: inner,
          )
          ..drrect(color: glowColor, outer: ring, inner: inner),
      );

      // 70 % of 1.6 s: the halo is 12 dp past the ring and gone.
      await tester.pump(const Duration(milliseconds: 1120));
      expect(find.byType(TtCoachGlow), paintsExactlyCountTimes(#drawDRRect, 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(TtCoachGlow), paintsExactlyCountTimes(#drawDRRect, 1));
      expect(
        find.byType(TtCoachGlow),
        paints..drrect(color: glowColor, outer: ring, inner: inner),
      );
    });

    testWidgets('halfway out the halo is between 0 and 12 dp and between '
        '75 % and 0 %', (tester) async {
      await _pump(tester, glow());
      await tester.pump(const Duration(milliseconds: 400));
      final at = coachHaloAt(0.25, Curves.linear);
      expect(at.spread, closeTo(12 * (0.25 / 0.7), 1e-9));
      expect(at.alpha, closeTo(0.75 * (1 - 0.25 / 0.7), 1e-9));
      expect(coachHaloAt(0, Curves.linear).spread, 0);
      expect(coachHaloAt(0, Curves.linear).alpha, 0.75);
      expect(coachHaloAt(0.7, Curves.linear).spread, 12);
      expect(coachHaloAt(0.7, Curves.linear).alpha, 0);
      expect(coachHaloAt(0.85, Curves.linear).spread, 12);
      expect(coachHaloAt(1, Curves.linear).alpha, 0);
    });

    testWidgets("a button's glow (gdBtnGlow) reaches 12 dp from the control, "
        '9 dp past its ring, not 15 (T3-M1)', (tester) async {
      await _pump(
        tester,
        const Center(
          child: TtCoachGlow(
            radius: 24,
            haloSpread: TtMetrics.coachButtonHaloSpread,
            child: SizedBox(width: 100, height: 48),
          ),
        ),
      );
      final box = Offset.zero & tester.getSize(find.byType(TtCoachGlow));
      final element = tester.element(find.byType(TtCoachGlow));
      final glowColor = element.tt.colors.coachGlow;
      final curve = element.tt.motion.standard;
      expect(TtMetrics.coachButtonHaloSpread, 9);
      expect(
        coachHaloAt(
          0.7,
          Curves.linear,
          spread: TtMetrics.coachButtonHaloSpread,
        ).spread,
        9,
      );
      expect(coachHaloAt(0.7, Curves.linear).spread, 12);

      // Half a breath in: the halo is the ring's 3 dp plus its own spread of
      // at most 9 dp.
      await tester.pump(const Duration(milliseconds: 800));
      final halo = coachHaloAt(0.5, curve, spread: 9);
      expect(halo.spread, inInclusiveRange(0, 9));
      expect(
        find.byType(TtCoachGlow),
        paints
          ..drrect(
            color: glowColor.withValues(alpha: halo.alpha),
            outer: around(box, 3 + halo.spread, 24),
          )
          ..drrect(color: glowColor),
      );
    });

    testWidgets('it runs for ever, 1.6 s a time', (tester) async {
      await _pump(tester, glow());
      expect(tester.hasRunningAnimations, isTrue);
      // The painter works in the child's own space.
      final box = Offset.zero & tester.getSize(find.byType(TtCoachGlow));
      final glowColor = tester
          .element(find.byType(TtCoachGlow))
          .tt
          .colors
          .coachGlow;
      // A whole cycle later it is back at the start.
      await tester.pump(const Duration(milliseconds: 1600));
      expect(
        find.byType(TtCoachGlow),
        paints
          ..drrect(
            color: glowColor.withValues(alpha: 0.75),
            outer: around(box, 3, 24),
          )
          ..drrect(color: glowColor),
      );
    });

    testWidgets('reduced motion: a still 3 dp ring plus a 4 dp ring at 38 %, '
        'and no animation', (tester) async {
      await _pump(tester, glow(), disableAnimations: true);
      expect(tester.hasRunningAnimations, isFalse);
      // The painter works in the child's own space.
      final box = Offset.zero & tester.getSize(find.byType(TtCoachGlow));
      final glowColor = tester
          .element(find.byType(TtCoachGlow))
          .tt
          .colors
          .coachGlow;
      final inner = RRect.fromRectAndRadius(box, const Radius.circular(24));
      expect(
        find.byType(TtCoachGlow),
        paints
          // 0 0 0 7px at 38 % under 0 0 0 3px: the 4 dp between.
          ..drrect(
            color: glowColor.withValues(alpha: 0.38),
            outer: around(box, 7, 24),
            inner: inner,
          )
          ..drrect(color: glowColor, outer: around(box, 3, 24), inner: inner),
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.byType(TtCoachGlow), paintsExactlyCountTimes(#drawDRRect, 2));
    });

    testWidgets('stops when animations are removed while it is shown, and '
        'starts again when they come back', (tester) async {
      await _pump(tester, glow());
      expect(tester.hasRunningAnimations, isTrue);
      await _pump(tester, glow(), disableAnimations: true);
      expect(tester.hasRunningAnimations, isFalse);
      await _pump(tester, glow());
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('it takes no space: the child keeps its size, and taps pass '
        'through to it', (tester) async {
      var taps = 0;
      await _pump(
        tester,
        Center(
          child: TtCoachGlow(
            radius: 24,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox(width: 100, height: 48),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(TtCoachGlow)), const Size(100, 48));
      await tester.tap(find.byType(GestureDetector));
      expect(taps, 1);
    });

    testWidgets('it adds no semantics of its own', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, glow());
      expect(_labels(tester), isEmpty);
      handle.dispose();
    });
  });
}

void _no() {}
