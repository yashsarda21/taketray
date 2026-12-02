import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../support/tt_accessibility.dart';
import '../support/tt_test_app.dart';

Widget _pill(String label, {IconData? icon}) => Align(
  alignment: Alignment.topLeft,
  child: TtTagPill(label, icon: icon),
);

BoxDecoration _decoration(WidgetTester tester) =>
    tester
            .widget<DecoratedBox>(
              find.descendant(
                of: find.byType(TtTagPill),
                matching: find.byType(DecoratedBox),
              ),
            )
            .decoration
        as BoxDecoration;

void main() {
  group('TtTagPill', () {
    testWidgets('with an icon: a 16 dp icon, 4 dp, the label; padding '
        '2 / 10 / 2 / 8', (tester) async {
      await tester.pumpWidget(
        ttTestApp(_pill('Launch offer', icon: Symbols.sell_rounded)),
      );
      final scheme = Theme.of(tester.element(find.byType(TtTagPill)))
          .colorScheme;
      expect(_decoration(tester).color, scheme.tertiaryContainer);
      expect(_decoration(tester).borderRadius, BorderRadius.circular(999));
      final pill = tester.getRect(find.byType(TtTagPill));
      final icon = tester.getRect(find.byIcon(Symbols.sell_rounded));
      final text = tester.getRect(find.text('Launch offer'));
      expect(icon.size, const Size.square(16));
      expect(icon.left - pill.left, 8);
      expect(text.left - icon.right, 4);
      expect(pill.right - text.right, 10);
      expect(pill.height, 20);
      expect(
        tester.widget<Text>(find.text('Launch offer')).style!.color,
        scheme.onTertiaryContainer,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Symbols.sell_rounded)).color ??
            IconTheme.of(tester.element(find.byIcon(Symbols.sell_rounded)))
                .color,
        scheme.onTertiaryContainer,
      );
    });

    testWidgets('without an icon: padding 2 / 8 and no gap', (tester) async {
      await tester.pumpWidget(ttTestApp(_pill('Best value')));
      final pill = tester.getRect(find.byType(TtTagPill));
      final text = tester.getRect(find.text('Best value'));
      expect(find.byType(Icon), findsNothing);
      expect(text.left - pill.left, 8);
      expect(pill.right - text.right, 8);
      expect(pill.height, 20);
    });

    testWidgets('the label is one text node, the icon is not announced', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        ttTestApp(_pill('Launch offer', icon: Symbols.sell_rounded)),
      );
      expect(find.bySemanticsLabel('Launch offer'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('.+')).evaluate().length, 1);
      semantics.dispose();
    });

    testWidgets('at 2x the pill grows and the label wraps rather than clips', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(360, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ttTestApp(
          _pill('Launch offer', icon: Symbols.sell_rounded),
          textScale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(TtTagPill)).height, greaterThan(20));
    });

    for (final brightness in Brightness.values) {
      testWidgets('passes the accessibility guidelines (${brightness.name})', (
        tester,
      ) async {
        await tester.pumpWidget(
          ttTestApp(
            Column(
              children: [
                _pill('Launch offer', icon: Symbols.sell_rounded),
                _pill('Best value'),
              ],
            ),
            brightness: brightness,
          ),
        );
        await expectTtAccessible(tester);
      });
    }
  });
}
