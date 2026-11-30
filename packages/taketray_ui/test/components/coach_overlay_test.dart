import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../support/tt_glass_pixels.dart';
import '../support/tt_test_app.dart';

// A small phone, as the brief's placement checks ask.
const _area = Size(360, 640);

const _title = 'Going out to film?';
const _body =
    'Turn on Shooting mode first. While it is on, every new video you record '
    'waits for you in To tag.';
const _longBody =
    'Turn on Shooting mode first. While it is on, every new video you record '
    'waits for you in To tag, in the order you filmed it, so tagging later '
    'takes one tap per clip. A practice run changes nothing of your own.';
const _semantics = 'Practice guide, step 1 of 7';

// The controls of the test screen, in the overlay's space (the whole body).
const _top = Rect.fromLTWH(100, 16, 80, 48);
const _tap = Rect.fromLTWH(100, 100, 80, 48);
// 2 dp right of the tap control: inside its 6 dp hole margin.
const _neighbour = Rect.fromLTWH(182, 100, 60, 48);
const _card = Rect.fromLTWH(16, 170, 328, 72);
const _middle = Rect.fromLTWH(100, 260, 80, 48);
const _list = Rect.fromLTWH(16, 330, 328, 144);
const _late = Rect.fromLTWH(200, 490, 80, 48);
const _bottom = Rect.fromLTWH(100, 560, 80, 48);

/// What the screen and the overlay saw.
class _Log {
  final targets = TtCoachTargets();
  final taps = <String>[];
  final activated = <String>[];
  final built = <(TtCoachSide?, double)>[];
  int blocked = 0;
  int skipped = 0;
}

Widget _box(
  _Log log,
  String id,
  Rect rect, {
  double radius = 8,
  TtCoachProxy? proxy,
  bool target = true,
}) {
  final control = GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => log.taps.add(id),
    onLongPress: () => log.taps.add('$id long'),
    child: ColoredBox(
      color: const Color(0xFF8899AA),
      child: Center(child: Text(id)),
    ),
  );
  return Positioned.fromRect(
    rect: rect,
    child: target
        ? TtCoachTarget(id: id, radius: radius, proxy: proxy, child: control)
        : control,
  );
}

Widget _row(_Log log, String id, {bool enabled = true}) => SizedBox(
  height: 48,
  child: GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: enabled ? () => log.taps.add(id) : null,
    child: Align(alignment: Alignment.centerLeft, child: Text(id)),
  ),
);

/// The screen under the overlay: seven lit-able controls and a label.
Widget _screen(_Log log, {bool withLate = false}) => Stack(
  children: [
    const Positioned(left: 16, top: 612, child: Text('Behind the dim')),
    _box(log, 'top', _top),
    _box(
      log,
      'tap',
      _tap,
      proxy: TtCoachProxy(
        label: 'Shooting mode',
        toggled: false,
        onActivate: () => log.activated.add('tap'),
      ),
    ),
    _box(log, 'neighbour', _neighbour, target: false),
    _box(log, 'card', _card, radius: 20),
    _box(log, 'middle', _middle),
    Positioned.fromRect(
      rect: _list,
      child: TtCoachTarget(
        id: 'list',
        radius: 12,
        proxy: TtCoachProxy(
          label: 'Editors',
          items: [
            TtCoachProxy(
              label: 'Row one',
              onActivate: () => log.activated.add('row1'),
            ),
            TtCoachProxy(
              label: 'Row two',
              onActivate: () => log.activated.add('row2'),
            ),
            const TtCoachProxy(label: 'Row three', enabled: false),
          ],
        ),
        child: Column(
          children: [
            _row(log, 'row1'),
            _row(log, 'row2'),
            _row(log, 'row3', enabled: false),
          ],
        ),
      ),
    ),
    if (withLate) _box(log, 'late', _late),
    _box(log, 'bottom', _bottom),
  ],
);

TtCoachNoteBuilder _noteOf(
  _Log log, {
  String title = _title,
  String body = _body,
}) => (side, arrowX) {
  log.built.add((side, arrowX));
  return TtCoachNote(
    stepLabel: 'Step 1 of 7',
    step: 1,
    title: title,
    body: body,
    skipLabel: 'Skip guide',
    onSkip: () => log.skipped++,
    side: side,
    arrowX: arrowX,
    semanticsLabel: _semantics,
  );
};

Future<void> _pump(
  WidgetTester tester,
  _Log log, {
  String? litId = 'tap',
  TtCoachLight light = TtCoachLight.tap,
  TtCoachMove move = TtCoachMove.glide,
  double scrim = TtMetrics.coachScrimLight,
  int nudge = 0,
  bool visible = true,
  bool video = false,
  bool withLate = false,
  String title = _title,
  String body = _body,
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool reduced = false,
  Widget? screen,
}) async {
  tester.view
    ..physicalSize = _area
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ttTestApp(
      TtCoachScope(
        targets: log.targets,
        child: Stack(
          children: [
            screen ?? _screen(log, withLate: withLate),
            TtCoachOverlay(
              targets: log.targets,
              litId: litId,
              light: light,
              move: move,
              scrimOpacity: scrim,
              note: _noteOf(log, title: title, body: body),
              onBlockedTap: () => log.blocked++,
              nudge: nudge,
              video: video,
              visible: visible,
            ),
          ],
        ),
      ),
      brightness: brightness,
      textScale: textScale,
      disableAnimations: reduced,
    ),
  );
}

/// One frame for the overlay to read the target, then the entrance.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// The overlay's dim, as painted now.
CoachDimState _dim(WidgetTester tester) =>
    coachDimOf(tester.renderObject(find.byKey(const ValueKey('tt-coach-dim'))));

Rect _holeOf(Rect control) => coachHoleOf(control, _area);

void _expectRect(Rect? actual, Rect expected, {String? reason}) {
  expect(actual, isNotNull, reason: reason);
  expect(actual!.left, closeTo(expected.left, 0.01), reason: reason);
  expect(actual.top, closeTo(expected.top, 0.01), reason: reason);
  expect(actual.width, closeTo(expected.width, 0.01), reason: reason);
  expect(actual.height, closeTo(expected.height, 0.01), reason: reason);
}

double _noteOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(find.byKey(const ValueKey('tt-coach-note-fade')))
    .opacity
    .value;

double _noteScale(WidgetTester tester) => tester
    .widget<Transform>(find.byKey(const ValueKey('tt-coach-note-scale')))
    .transform
    .getMaxScaleOnAxis();

Rect _noteRect(WidgetTester tester) => tester.getRect(find.byType(TtCoachNote));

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

List<String> _labels(WidgetTester tester) => [
  for (final node in _walk(tester))
    if (node.label.isNotEmpty) node.label,
];

/// The WCAG contrast of [a] against [b] (both opaque).
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('TtCoachTarget', () {
    testWidgets('TtCoachTarget with no scope builds its child in a '
        'KeyedSubtree, nothing else', (tester) async {
      const child = Text('lit');
      await tester.pumpWidget(
        ttTestApp(
          const TtCoachTarget(
            id: 'x',
            radius: 8,
            proxy: TtCoachProxy(label: 'x'),
            child: child,
          ),
        ),
      );
      final target = tester.element(find.byType(TtCoachTarget));
      final children = <Element>[];
      target.visitChildElements(children.add);
      expect(children, hasLength(1));
      final subtree = children.single.widget;
      expect(subtree, isA<KeyedSubtree>());
      expect(subtree.key, const ValueKey('x'));
      expect((subtree as KeyedSubtree).child, same(child));
    });

    testWidgets('find gives the bounds in the ancestor, the radius and the '
        'proxy; null for an unknown id; it notifies when one comes or goes', (
      tester,
    ) async {
      final log = _Log();
      var notified = 0;
      log.targets.addListener(() => notified++);
      await _pump(tester, log, litId: null);
      expect(notified, greaterThan(0));
      final ancestor = tester.renderObject<RenderBox>(
        find.byType(TtCoachOverlay),
      );
      final found = log.targets.find('tap', ancestor);
      _expectRect(found?.rect, _tap);
      expect(found?.radius, 8);
      expect(found?.proxy?.label, 'Shooting mode');
      expect(log.targets.find('ghost', ancestor), isNull);

      final before = notified;
      await _pump(tester, log, litId: null, withLate: true);
      expect(notified, greaterThan(before), reason: 'one came');
      expect(log.targets.find('late', ancestor), isNotNull);
      final after = notified;
      await _pump(tester, log, litId: null);
      expect(notified, greaterThan(after), reason: 'one went');
      expect(log.targets.find('late', ancestor), isNull);
    });
  });

  group('TtCoachOverlay: the dim and the hole', () {
    testWidgets('the hole is the target + 6 dp; the dim is 62 % light, 70 % '
        'dark, 38 % when asked', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      var dim = _dim(tester);
      _expectRect(dim.hole?.outerRect, _holeOf(_tap));
      // min(8 + 6, 60 / 2, 92 / 2)
      expect(dim.hole!.tlRadiusX, closeTo(14, 0.01));
      expect(dim.color.a, closeTo(0.62, 0.002));
      expect(dim.color.r, 0);
      expect(dim.color.g, 0);
      expect(dim.color.b, 0);

      final dark = _Log();
      await _pump(
        tester,
        dark,
        scrim: TtMetrics.coachScrimDark,
        brightness: Brightness.dark,
      );
      await _settle(tester);
      dim = _dim(tester);
      expect(dim.color.a, closeTo(0.70, 0.002));

      final video = _Log();
      await _pump(tester, video, scrim: TtMetrics.coachScrimVideo, video: true);
      await _settle(tester);
      expect(_dim(tester).color.a, closeTo(0.38, 0.002));
      expect(TtMetrics.coachScrimLight, 0.62);
      expect(TtMetrics.coachScrimDark, 0.70);
      expect(TtMetrics.coachScrimVideo, 0.38);
    });

    testWidgets('first show: the dim fades in over medium2 and the note '
        'fades in 8 dp from its place, moving to it over short4', (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, log);
      expect(_dim(tester).color.a, lessThan(0.05), reason: 'starts clear');
      await tester.pump();
      // The note has come with the hole; it starts clear and 8 dp further
      // from the hole (it is below it).
      final placed = placeCoachNote(
        hole: _holeOf(_tap),
        area: _area,
        noteHeight: tester.getSize(find.byType(TtCoachNote)).height,
        insets: EdgeInsets.zero,
      );
      expect(placed.side, TtCoachSide.below);
      expect(_noteOpacity(tester), lessThan(0.05));
      expect(_noteRect(tester).top, closeTo(placed.top + 8, 0.5));
      await tester.pump(const Duration(milliseconds: 150));
      final half = _dim(tester).color.a;
      expect(half, greaterThan(0.1));
      expect(half, lessThan(0.6));
      await tester.pump(const Duration(milliseconds: 200));
      expect(_dim(tester).color.a, closeTo(0.62, 0.002));
      expect(_noteOpacity(tester), closeTo(1, 0.001));
      expect(_noteRect(tester).top, closeTo(placed.top, 0.01));
      expect(_noteRect(tester).left, 16);
      expect(_noteRect(tester).width, coachNoteWidthOf(_area));
    });

    testWidgets('reduced motion, first show: the note only fades, over '
        '150 ms, and does not move', (tester) async {
      final log = _Log();
      await _pump(tester, log, reduced: true);
      await tester.pump();
      final top = _noteRect(tester).top;
      await tester.pump(const Duration(milliseconds: 75));
      expect(_noteOpacity(tester), greaterThan(0.2));
      expect(_noteOpacity(tester), lessThan(1));
      expect(_noteRect(tester).top, top, reason: 'no movement');
      await tester.pump(const Duration(milliseconds: 80));
      expect(_noteOpacity(tester), 1);
      expect(_noteRect(tester).top, top);
    });

    testWidgets('no target (litId null, or not registered): the dim with no '
        'hole and no note, and every tap absorbed', (tester) async {
      for (final id in <String?>[null, 'ghost']) {
        final log = _Log();
        await _pump(tester, log, litId: id);
        await _settle(tester);
        final dim = _dim(tester);
        expect(dim.hole, isNull, reason: '$id');
        expect(dim.color.a, closeTo(0.62, 0.002), reason: '$id');
        expect(find.byType(TtCoachNote), findsNothing, reason: '$id');
        expect(find.byType(TtCoachGlow), findsNothing, reason: '$id');
        await tester.tapAt(_tap.center);
        expect(log.taps, isEmpty, reason: '$id');
        expect(log.blocked, 1, reason: '$id');
      }
    });

    testWidgets('a target that goes away takes the hole and the note with it', (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, log, litId: 'late', withLate: true);
      await _settle(tester);
      expect(_dim(tester).hole, isNotNull);
      await _pump(tester, log, litId: 'late');
      await _settle(tester);
      expect(_dim(tester).hole, isNull);
      expect(find.byType(TtCoachNote), findsNothing);
    });

    testWidgets('the hole follows a target that scrolls 80 dp: rect after '
        'the frame', (tester) async {
      final log = _Log();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await _pump(
        tester,
        log,
        litId: 'row',
        screen: ListView(
          controller: scroll,
          children: [
            const SizedBox(height: 200),
            TtCoachTarget(id: 'row', child: _row(log, 'row')),
            const SizedBox(height: 2000),
          ],
        ),
      );
      await _settle(tester);
      _expectRect(
        _dim(tester).hole?.outerRect,
        _holeOf(const Rect.fromLTWH(0, 200, 360, 48)),
      );
      scroll.jumpTo(80);
      // The frame that scrolls; the read after it; the frame that paints it.
      await tester.pump();
      await tester.pump();
      _expectRect(
        _dim(tester).hole?.outerRect,
        _holeOf(const Rect.fromLTWH(0, 120, 360, 48)),
      );
      // The note moved with it.
      expect(_noteRect(tester).top, greaterThan(120 + 48));
      expect(_noteRect(tester).overlaps(_dim(tester).hole!.outerRect), isFalse);
    });

    testWidgets('the per-frame read schedules no frame of its own', (
      tester,
    ) async {
      final log = _Log();
      // Reduced motion: the ring is still, so nothing else animates.
      await _pump(tester, log, reduced: true);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_dim(tester).hole, isNotNull);
    });

    testWidgets('the ring and halo: tap and group have the glow round the '
        'hole; look has neither', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      expect(tester.getRect(find.byType(TtCoachGlow)), _holeOf(_tap));
      expect(tester.widget<TtCoachGlow>(find.byType(TtCoachGlow)).radius, 14);

      await _pump(tester, log, litId: 'list', light: TtCoachLight.group);
      await _settle(tester);
      expect(tester.getRect(find.byType(TtCoachGlow)), _holeOf(_list));

      final look = _Log();
      await _pump(tester, look, litId: 'card', light: TtCoachLight.look);
      await _settle(tester);
      expect(find.byType(TtCoachGlow), findsNothing);
      expect(_dim(tester).hole, isNotNull);
    });

    testWidgets('the ring is at least 3:1 against the dim, light and dark, '
        'even over white', (tester) async {
      for (final (brightness, scrim) in [
        (Brightness.light, TtMetrics.coachScrimLight),
        (Brightness.dark, TtMetrics.coachScrimDark),
      ]) {
        final log = _Log();
        await _pump(tester, log, brightness: brightness, scrim: scrim);
        await _settle(tester);
        final context = tester.element(find.byType(TtCoachOverlay));
        final ring = context.tt.colors.coachGlow;
        final dim = _dim(tester).color;
        for (final under in [context.scheme.surface, const Color(0xFFFFFFFF)]) {
          final dimmed = Color.alphaBlend(dim, under);
          expect(
            _contrast(ring, dimmed),
            greaterThanOrEqualTo(3),
            reason: '${brightness.name} ring over the dim on $under',
          );
        }
      }
    });
  });

  group('TtCoachOverlay: hit testing', () {
    testWidgets('a tap in a tap hole reaches the control; outside it calls '
        'onBlockedTap only', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      await tester.tapAt(_tap.center);
      expect(log.taps, ['tap']);
      expect(log.blocked, 0);

      // A dimmed control.
      await tester.tapAt(_bottom.center);
      // A blank, dimmed place.
      await tester.tapAt(const Offset(340, 620));
      expect(log.taps, ['tap']);
      expect(log.blocked, 2);
    });

    testWidgets("a tap on the control's own edge reaches it (F6)", (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      await tester.tapAt(_tap.topLeft + const Offset(0.5, 0.5));
      await tester.tapAt(_tap.bottomRight - const Offset(0.5, 0.5));
      expect(log.taps, ['tap', 'tap']);
      expect(log.blocked, 0);
    });

    testWidgets('a tap in the 6 dp margin over a neighbour is absorbed and '
        'nudges (F6)', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      final hole = _holeOf(_tap);
      // Inside the hole, off the control, on the neighbour.
      final inMargin = Offset(_neighbour.left + 2, _tap.center.dy);
      expect(hole.contains(inMargin), isTrue);
      expect(_tap.contains(inMargin), isFalse);
      expect(_neighbour.contains(inMargin), isTrue);
      await tester.tapAt(inMargin);
      // Inside the hole, above the control.
      await tester.tapAt(Offset(_tap.center.dx, hole.top + 2));
      expect(log.taps, isEmpty);
      expect(log.blocked, 2);
    });

    testWidgets('a look hole: the tap is absorbed and nudges; the control is '
        'not called', (tester) async {
      final log = _Log();
      await _pump(tester, log, litId: 'card', light: TtCoachLight.look);
      await _settle(tester);
      await tester.tapAt(_card.center);
      expect(log.taps, isEmpty);
      expect(log.blocked, 1);
    });

    testWidgets('a group hole: a tap on row 2 reaches row 2', (tester) async {
      final log = _Log();
      await _pump(tester, log, litId: 'list', light: TtCoachLight.group);
      await _settle(tester);
      await tester.tap(find.text('row2'));
      await tester.tapAt(_list.topLeft + const Offset(300, 24));
      expect(log.taps, ['row2', 'row1']);
      expect(log.blocked, 0);
    });

    testWidgets('a long-press outside the hole reaches nothing', (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      await tester.longPressAt(_bottom.center);
      // In the hole's margin, over the neighbour.
      await tester.longPressAt(Offset(_neighbour.left + 2, _tap.center.dy));
      await tester.pump(const Duration(seconds: 1));
      expect(log.taps, isEmpty);
    });

    testWidgets('a drag on the dim scrolls nothing under it', (tester) async {
      final log = _Log();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await _pump(
        tester,
        log,
        litId: 'row',
        screen: ListView(
          controller: scroll,
          children: [
            const SizedBox(height: 200),
            TtCoachTarget(id: 'row', child: _row(log, 'row')),
            const SizedBox(height: 2000),
          ],
        ),
      );
      await _settle(tester);
      await tester.dragFrom(const Offset(180, 600), const Offset(0, -300));
      await tester.pump(const Duration(seconds: 1));
      expect(scroll.offset, 0);
      expect(log.blocked, 0, reason: 'a drag is not a tap');
    });

    testWidgets('the note is hit-testable: Skip guide works, and a tap on the '
        'note is not a blocked tap', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      await tester.tap(find.text('Skip guide'));
      expect(log.skipped, 1);
      await tester.tap(find.text(_title));
      expect(log.blocked, 0);
      expect(log.taps, isEmpty);
    });

    testWidgets('visible false: nothing drawn and nothing absorbed', (
      tester,
    ) async {
      final log = _Log();
      final handle = tester.ensureSemantics();
      await _pump(tester, log, visible: false);
      await _settle(tester);
      expect(find.byType(TtCoachOverlay), paintsNothing);
      expect(find.byType(TtCoachNote), findsNothing);
      await tester.tapAt(_bottom.center);
      expect(log.taps, ['bottom']);
      expect(log.blocked, 0);
      expect(_labels(tester), contains('Behind the dim'));
      handle.dispose();
    });
  });

  group('TtCoachOverlay: the lit control in a scrolling page (R14-21)', () {
    /// A page that scrolls, with the lit row [before] dp down it. Every row is
    /// built, so a row far off screen is still registered.
    Widget page(_Log log, ScrollController scroll, {double before = 200}) =>
        SingleChildScrollView(
          controller: scroll,
          child: Column(
            children: [
              SizedBox(height: before),
              TtCoachTarget(id: 'row', child: _row(log, 'row')),
              const SizedBox(height: 2000),
            ],
          ),
        );

    testWidgets('a drag starting on the lit control does not scroll the page '
        'under it', (tester) async {
      final log = _Log();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await _pump(tester, log, litId: 'row', screen: page(log, scroll));
      await _settle(tester);
      final row = const Rect.fromLTWH(0, 200, 360, 48).center;
      await tester.dragFrom(row, const Offset(0, -150));
      await tester.pump(const Duration(seconds: 1));
      await tester.flingFrom(row, const Offset(0, -300), 2000);
      await tester.pump(const Duration(seconds: 1));
      await tester.dragFrom(row, const Offset(-150, 0));
      await tester.pump(const Duration(seconds: 1));
      expect(scroll.offset, 0);
      expect(log.taps, isEmpty, reason: 'a drag is not a tap');
      expect(log.blocked, 0, reason: 'nor a blocked tap');
    });

    testWidgets('a tap on the lit control still acts, and the pass-through '
        'follows it when the page moves', (tester) async {
      final log = _Log();
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await _pump(tester, log, litId: 'row', screen: page(log, scroll));
      await _settle(tester);
      await tester.tapAt(const Offset(180, 224));
      expect(log.taps, ['row']);
      scroll.jumpTo(80);
      await tester.pump();
      await tester.pump();
      // The row is now at 120..168: there it acts; where it was, the dim
      // (at the left edge, clear of the note now under the hole).
      await tester.tapAt(const Offset(180, 144));
      await tester.tapAt(const Offset(8, 224));
      expect(log.taps, ['row', 'row']);
      expect(log.blocked, 1);
    });

    for (final (where, before, jump) in [
      ('wholly above', 200.0, 600.0),
      ('partly above', 200.0, 224.0),
      ('wholly below', 2000.0, 0.0),
    ]) {
      testWidgets('a target scrolled $where the screen: the note and Skip '
          'guide stay on screen, clear of the bars, and Skip guide works', (
        tester,
      ) async {
        tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
        addTearDown(tester.view.resetViewPadding);
        addTearDown(tester.view.resetPadding);
        final log = _Log();
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        await _pump(
          tester,
          log,
          litId: 'row',
          textScale: 2,
          body: _longBody,
          screen: page(log, scroll, before: before),
        );
        await _settle(tester);
        if (jump > 0) {
          scroll.jumpTo(jump);
          await _settle(tester);
        }
        final note = _noteRect(tester);
        expect(note.top, greaterThanOrEqualTo(24 + 8), reason: '$note');
        expect(
          note.bottom,
          lessThanOrEqualTo(_area.height - 48 - 8),
          reason: '$note',
        );
        expect(note.left, 16);
        final skip = tester.getRect(find.text('Skip guide'));
        expect(
          (Offset.zero & _area).deflate(8).contains(skip.topLeft) &&
              (Offset.zero & _area).deflate(8).contains(skip.bottomRight),
          isTrue,
          reason: '$skip',
        );
        await tester.tap(find.text('Skip guide'));
        expect(log.skipped, 1);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('TtCoachOverlay: the note', () {
    testWidgets('the note is measured with no side first, then built with the '
        "placed side and arrow (F8), 16 dp in, at coachNoteWidthOf's width", (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, log, litId: 'bottom');
      await _settle(tester);
      expect(log.built.first, (null, 0.0));
      final height = tester.getSize(find.byType(TtCoachNote)).height;
      final placed = placeCoachNote(
        hole: _holeOf(_bottom),
        area: _area,
        noteHeight: height,
        insets: EdgeInsets.zero,
      );
      expect(placed.side, TtCoachSide.above);
      final note = tester.widget<TtCoachNote>(find.byType(TtCoachNote));
      expect(note.side, placed.side);
      expect(note.arrowX, placed.arrowX);
      expect(log.built.last, (placed.side, placed.arrowX));
      final rect = _noteRect(tester);
      expect(rect.left, 16);
      expect(rect.width, coachNoteWidthOf(_area));
      expect(rect.top, closeTo(placed.top, 0.01));
    });

    for (final id in ['top', 'middle', 'bottom']) {
      testWidgets('the note never overlaps the hole at 360 x 640 and 2x text, '
          'for targets at the top, middle and bottom ($id)', (tester) async {
        final log = _Log();
        await _pump(tester, log, litId: id, textScale: 2, body: _longBody);
        await _settle(tester);
        final hole = _dim(tester).hole!.outerRect;
        final note = _noteRect(tester);
        expect(note.overlaps(hole), isFalse, reason: '$note over $hole');
        expect(note.top, greaterThanOrEqualTo(8));
        expect(note.bottom, lessThanOrEqualTo(_area.height - 8));
        expect(note.left, 16);
        expect(note.width, coachNoteWidthOf(_area));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the note keeps 8 dp from the system bars and 40 dp from the '
        'top on video (R14-11)', (tester) async {
      final log = _Log();
      await _pump(tester, log, litId: 'bottom', video: true);
      await _settle(tester);
      // The note is above the bottom control and fits; it keeps its place.
      expect(_noteRect(tester).top, greaterThanOrEqualTo(40));
    });

    testWidgets('glide: halfway through medium2 the hole is between the two '
        'rects; the note crossfades to its new place', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      await _pump(tester, log, litId: 'bottom', title: 'Second');
      // The read finds the new target and starts the glide.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final mid = _dim(tester).hole!.outerRect;
      final from = _holeOf(_tap);
      final to = _holeOf(_bottom);
      expect(mid.top, greaterThan(from.top + 1));
      expect(mid.top, lessThan(to.top - 1));
      expect(mid.height, closeTo(60, 0.01));
      // Both notes show while they cross.
      expect(find.text(_title), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      _expectRect(_dim(tester).hole?.outerRect, to);
      expect(find.text(_title), findsNothing);
      expect(find.text('Second'), findsOneWidget);
      expect(_noteOpacity(tester), 1);
    });

    testWidgets('glide: reduced motion: at the new rect at once', (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, log, reduced: true);
      await _settle(tester);
      await _pump(tester, log, litId: 'bottom', reduced: true);
      await tester.pump();
      await tester.pump();
      _expectRect(_dim(tester).hole?.outerRect, _holeOf(_bottom));
    });

    testWidgets('glide: the new control takes no tap until the hole has '
        'reached it', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      await _pump(tester, log, litId: 'bottom');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tapAt(_bottom.center);
      // Nor the old one, once the hole has left it.
      await tester.tapAt(_tap.center);
      expect(log.taps, isEmpty);
      expect(log.blocked, 2);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tapAt(_bottom.center);
      expect(log.taps, ['bottom']);
    });

    testWidgets('a new title on the same control: the note crossfades in '
        'place and its live region changes, with no announcement', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      tester.takeAnnouncements();
      final before = _noteRect(tester).top;
      await _pump(tester, log, title: 'One tap per clip');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(_title), findsOneWidget);
      expect(find.text('One tap per clip'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text(_title), findsNothing);
      expect(_noteRect(tester).top, closeTo(before, 0.01));
      final live = [
        for (final node in _walk(tester))
          if (node.getSemanticsData().flagsCollection.isLiveRegion) node,
      ];
      expect(live.single.label, '$_semantics\nOne tap per clip\n$_body');
      expect(tester.takeAnnouncements(), isEmpty);
      // A new body alone ("Adding clips… 3 of 5") changes the live region in
      // place, with no crossfade.
      await _pump(tester, log, title: 'One tap per clip', body: 'Three of 5');
      await tester.pump();
      expect(_noteOpacity(tester), 1);
      expect(
        find.bySemanticsLabel('$_semantics\nOne tap per clip\nThree of 5'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('pop: no hole until the new target is registered, then the '
        '10 dp halo settles', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      await _pump(tester, log, litId: 'late', move: TtCoachMove.pop);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_dim(tester).hole, isNull);
      expect(_dim(tester).color.a, closeTo(0.62, 0.002), reason: 'dim stays');
      expect(find.byType(TtCoachNote), findsNothing);
      expect(find.byType(TtCoachGlow), findsNothing);

      await _pump(
        tester,
        log,
        litId: 'late',
        move: TtCoachMove.pop,
        withLate: true,
      );
      await tester.pump();
      var dim = _dim(tester);
      _expectRect(dim.hole?.outerRect, _holeOf(_late));
      expect(dim.pop?.spread, closeTo(TtMetrics.coachPopSpread, 0.01));
      expect(dim.pop?.alpha, closeTo(0, 0.01));
      expect(find.byType(TtCoachNote), findsNothing, reason: 'after the pop');
      await tester.pump(const Duration(milliseconds: 125));
      dim = _dim(tester);
      expect(dim.pop?.spread, lessThan(TtMetrics.coachPopSpread));
      expect(dim.pop?.spread, greaterThan(TtMetrics.coachRingWidth));
      await tester.pump(const Duration(milliseconds: 130));
      expect(_dim(tester).pop, isNull);
      expect(find.byType(TtCoachGlow), findsOneWidget);
      // Then the note comes in.
      expect(find.byType(TtCoachNote), findsOneWidget);
      expect(_noteOpacity(tester), lessThan(0.05));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));
      expect(_noteOpacity(tester), 1);
    });

    testWidgets('pop, reduced motion: no pop, the still ring at once, and '
        'the note fades in', (tester) async {
      final log = _Log();
      await _pump(tester, log, reduced: true);
      await _settle(tester);
      await _pump(
        tester,
        log,
        litId: 'late',
        move: TtCoachMove.pop,
        withLate: true,
        reduced: true,
      );
      await tester.pump();
      await tester.pump();
      expect(_dim(tester).pop, isNull);
      expect(find.byType(TtCoachGlow), findsOneWidget);
      expect(find.byType(TtCoachNote), findsOneWidget);
    });

    testWidgets('nudge: scale 1.03 at 40 %; the outline for 600 ms; the halo '
        'flashes once to 8 dp at 70 %', (tester) async {
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      expect(_noteScale(tester), 1);
      await _pump(tester, log, nudge: 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 96));
      expect(_noteScale(tester), closeTo(1.03, 0.001));
      expect(
        tester.widget<TtCoachNote>(find.byType(TtCoachNote)).outlined,
        isTrue,
      );
      await tester.pump(const Duration(milliseconds: 114));
      final flash = _dim(tester).flash;
      expect(flash?.spread, closeTo(8, 0.05));
      expect(flash?.alpha, closeTo(0.7, 0.01));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_noteScale(tester), closeTo(1, 0.001));
      expect(
        tester.widget<TtCoachNote>(find.byType(TtCoachNote)).outlined,
        isTrue,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.widget<TtCoachNote>(find.byType(TtCoachNote)).outlined,
        isFalse,
      );
      expect(_dim(tester).flash, isNull);
    });

    testWidgets('nudge: reduced motion: no scale, the outline only', (
      tester,
    ) async {
      final log = _Log();
      await _pump(tester, log, reduced: true);
      await _settle(tester);
      await _pump(tester, log, nudge: 1, reduced: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 96));
      expect(_noteScale(tester), 1);
      expect(
        tester.widget<TtCoachNote>(find.byType(TtCoachNote)).outlined,
        isTrue,
      );
      await tester.pump(const Duration(milliseconds: 114));
      expect(_dim(tester).flash, isNull);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.widget<TtCoachNote>(find.byType(TtCoachNote)).outlined,
        isFalse,
      );
    });
  });

  group('TtCoachOverlay: TalkBack', () {
    testWidgets('semantics: the screen under is blocked; note, proxy, Skip '
        'guide in that order', (tester) async {
      final handle = tester.ensureSemantics();
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      expect(_labels(tester), [
        '$_semantics\n$_title\n$_body',
        'Shooting mode',
        'Skip guide',
      ]);
      handle.dispose();
    });

    testWidgets('proxy: label, toggled state; a semantics tap runs '
        'onActivate', (tester) async {
      final handle = tester.ensureSemantics();
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      final proxy = find.bySemanticsLabel('Shooting mode');
      expect(
        tester.getSemantics(proxy),
        isSemantics(
          label: 'Shooting mode',
          hasToggledState: true,
          isToggled: false,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      // It lies over the control, so touch exploration finds it there.
      _expectRect(tester.getRect(proxy), _tap);
      tester.semantics.tap(find.semantics.byLabel('Shooting mode'));
      await tester.pump();
      expect(log.activated, ['tap']);
      expect(log.taps, isEmpty);
      handle.dispose();
    });

    testWidgets('a group proxy: one node per row, a disabled row not '
        'tappable', (tester) async {
      final handle = tester.ensureSemantics();
      final log = _Log();
      await _pump(tester, log, litId: 'list', light: TtCoachLight.group);
      await _settle(tester);
      final labels = _labels(tester);
      expect(labels.where((l) => l.startsWith('Row')), [
        'Row one',
        'Row two',
        'Row three',
      ]);
      expect(labels.first, '$_semantics\n$_title\n$_body');
      expect(labels.last, 'Skip guide');
      expect(
        tester.getSemantics(find.bySemanticsLabel('Row two')),
        isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Row three')),
        isSemantics(
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );
      tester.semantics.tap(find.semantics.byLabel('Row two'));
      await tester.pump();
      expect(log.activated, ['row2']);
      handle.dispose();
    });

    testWidgets("a new litId sends one announcement with the note's text: "
        "the note's live region, and no second one", (tester) async {
      final handle = tester.ensureSemantics();
      final log = _Log();
      await _pump(tester, log);
      await _settle(tester);
      List<SemanticsNode> live() => [
        for (final node in _walk(tester))
          if (node.getSemanticsData().flagsCollection.isLiveRegion) node,
      ];
      expect(live().single.label, '$_semantics\n$_title\n$_body');
      tester.takeAnnouncements();

      await _pump(tester, log, litId: 'bottom', title: 'Second');
      await _settle(tester);
      expect(live().single.label, '$_semantics\nSecond\n$_body');
      expect(tester.takeAnnouncements(), isEmpty, reason: 'no doubling');

      // The same note again: no change, nothing to announce.
      await _pump(tester, log, litId: 'bottom', title: 'Second');
      await _settle(tester);
      expect(live().single.label, '$_semantics\nSecond\n$_body');
      expect(tester.takeAnnouncements(), isEmpty);
      handle.dispose();
    });
  });

  testWidgets('glass: an overlay over a TtNavPill leaves its '
      'expectGlassStructure intact', (tester) async {
    final log = _Log();
    final picked = <int>[];
    await _pump(
      tester,
      log,
      litId: 'nav.toTag',
      screen: Align(
        alignment: Alignment.bottomCenter,
        child: TtNavPill(
          items: const [
            TtNavItem(icon: Symbols.video_library_rounded, label: 'Reels'),
            TtNavItem(
              icon: Symbols.sell_rounded,
              label: 'To tag',
              coachId: 'nav.toTag',
            ),
            TtNavItem(icon: Symbols.settings_rounded, label: 'Settings'),
          ],
          currentIndex: 0,
          onSelected: picked.add,
        ),
      ),
    );
    await _settle(tester);
    expectGlassStructure(tester, find.byType(TtNavPill));
    final filter = tester.element(
      find.descendant(
        of: find.byType(TtNavPill),
        matching: find.byType(BackdropFilter),
      ),
    );
    // Up to the scope that holds the screen and the overlay side by side (the
    // test app's own route transition above it is not the overlay's).
    final above = <Widget>[];
    filter.visitAncestorElements((e) {
      if (e.widget is TtCoachScope) return false;
      above.add(e.widget);
      return true;
    });
    expect(
      above.where(
        (w) =>
            w is Opacity ||
            w is FadeTransition ||
            w is AnimatedOpacity ||
            w is ShaderMask,
      ),
      isEmpty,
      reason: 'the overlay is a sibling, never a fade over the glass',
    );
    expect(
      find.descendant(
        of: find.byType(TtCoachOverlay),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
    expect(_dim(tester).hole, isNotNull);
    await tester.tap(find.text('To tag'));
    expect(picked, [1]);
  });
}
