import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../support/tt_accessibility.dart';
import '../support/tt_test_app.dart';

Widget _bar({int day = 4, int of = 7, String? label}) => Align(
  alignment: Alignment.topCenter,
  child: TtDayBar(day: day, of: of, semanticsLabel: label ?? 'Day $day of $of'),
);

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(360, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

List<Color> _segments(WidgetTester tester) => [
  for (final box in tester.widgetList<DecoratedBox>(
    find.descendant(
      of: find.byType(TtDayBar),
      matching: find.byType(DecoratedBox),
    ),
  ))
    (box.decoration as BoxDecoration).color!,
];

void main() {
  group('TtDayBar', () {
    testWidgets('day 4 lights four segments of seven; one image node '
        '"Day 4 of 7"', (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(ttTestApp(_bar()));
      final scheme = Theme.of(tester.element(find.byType(TtDayBar)))
          .colorScheme;
      expect(_segments(tester), [
        for (var i = 0; i < 4; i++) scheme.primary,
        for (var i = 4; i < 7; i++) scheme.surfaceContainerHighest,
      ]);
      final node = tester.getSemantics(find.byType(TtDayBar));
      final data = node.getSemanticsData();
      expect(data.label, 'Day 4 of 7');
      expect(data.flagsCollection.isImage, isTrue);
      expect(node.childrenCount, 0);
      semantics.dispose();
    });

    testWidgets('seven equal segments, 4 dp apart, 6 dp high, 3 dp corners', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(ttTestApp(_bar()));
      // 360 - 7 segments - 6 gaps of 4 -> (360 - 24) / 7 = 48.
      final rects = [
        for (final box
            in find
                .descendant(
                  of: find.byType(TtDayBar),
                  matching: find.byType(DecoratedBox),
                )
                .evaluate())
          tester.getRect(find.byElementPredicate((e) => e == box)),
      ];
      expect(rects, hasLength(7));
      for (final r in rects) {
        expect(r.width, closeTo(48, 0.01));
        expect(r.height, 6);
      }
      expect(rects[1].left - rects[0].right, closeTo(4, 0.01));
      final decoration =
          tester
                  .widget<DecoratedBox>(find.byType(DecoratedBox).first)
                  .decoration
              as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(3));
      expect(tester.getSize(find.byType(TtDayBar)).height, 6);
    });

    testWidgets('days 1 and 7, and out-of-range days are clamped', (
      tester,
    ) async {
      _phone(tester);
      final scheme = Theme.of(await _pump(tester, 1)).colorScheme;
      int lit() => _segments(tester).where((c) => c == scheme.primary).length;
      expect(lit(), 1);
      await _pump(tester, 7);
      expect(lit(), 7);
      await _pump(tester, 9);
      expect(lit(), 7);
      await _pump(tester, 0);
      expect(lit(), 0);
      await _pump(tester, -3);
      expect(lit(), 0);
    });

    testWidgets("the label is the caller's, not built here", (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        ttTestApp(_bar(label: 'Day 4 of 7 · 4 days left')),
      );
      expect(
        tester.getSemantics(find.byType(TtDayBar)).getSemanticsData().label,
        'Day 4 of 7 · 4 days left',
      );
      semantics.dispose();
    });

    for (final brightness in Brightness.values) {
      testWidgets('passes the accessibility guidelines (${brightness.name})', (
        tester,
      ) async {
        _phone(tester);
        await tester.pumpWidget(ttTestApp(_bar(), brightness: brightness));
        await expectTtAccessible(tester);
        // ui import keeps the semantics enums reachable for readers.
        expect(ui.Brightness, isNotNull);
      });
    }
  });
}

Future<BuildContext> _pump(WidgetTester tester, int day) async {
  await tester.pumpWidget(ttTestApp(_bar(day: day)));
  return tester.element(find.byType(TtDayBar));
}
