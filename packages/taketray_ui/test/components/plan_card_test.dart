import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../support/tt_accessibility.dart';
import '../support/tt_test_app.dart';

const _label =
    'Yearly, best value, launch offer ₹899 first year, regular price ₹1,199. '
    'About ₹75 a month in your first year. Then ₹1,199 a year.';

Widget _card({
  bool selected = false,
  String? regular = '₹1,199',
  String? badge = 'Best value',
  String label = _label,
  VoidCallback? onTap,
}) => TtPlanCard(
  name: 'Yearly',
  badge: badge,
  price: '₹899',
  regularPrice: regular,
  per: 'first year',
  sub: 'About ₹75 a month in your first year. Then ₹1,199 a year.',
  selected: selected,
  onTap: onTap,
  semanticsLabel: label,
);

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(360, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

SemanticsData _data(WidgetTester tester, Finder finder) =>
    tester.getSemantics(finder).getSemanticsData();

/// Every semantics node's label, flattened, for "is this text announced".
List<String> _allLabels(WidgetTester tester) {
  final labels = <String>[];
  void visit(SemanticsNode node) {
    labels.add(node.getSemanticsData().label);
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester
        .renderObject(find.byType(Scaffold))
        .owner!
        .semanticsOwner!
        .rootSemanticsNode!,
  );
  return labels;
}

void main() {
  group('TtPlanCard', () {
    testWidgets(
      'one radio node with the full label; checked follows selected',
      (tester) async {
        _phone(tester);
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(ttTestApp(_card(onTap: () {})));
        var data = _data(tester, find.byType(TtPlanCard));
        expect(data.label, _label);
        expect(data.flagsCollection.isChecked, ui.CheckedState.isFalse);
        expect(data.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
        expect(data.flagsCollection.isButton, isTrue);
        expect(data.flagsCollection.isEnabled, ui.Tristate.isTrue);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        // The card is one node: nothing inside it is announced on its own.
        expect(_allLabels(tester).where((l) => l.isNotEmpty), [_label]);

        await tester.pumpWidget(ttTestApp(_card(selected: true, onTap: () {})));
        data = _data(tester, find.byType(TtPlanCard));
        expect(data.flagsCollection.isChecked, ui.CheckedState.isTrue);
        semantics.dispose();
      },
    );

    testWidgets('the struck price is not in the semantics tree', (
      tester,
    ) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      // A price that appears nowhere else: a node saying it is the cross-out.
      await tester.pumpWidget(
        ttTestApp(_card(regular: 'STRUCK', onTap: () {})),
      );
      expect(find.text('STRUCK'), findsOneWidget);
      expect(_allLabels(tester).where((l) => l.contains('STRUCK')), isEmpty);
      // Large text puts it in the inline run; still not announced.
      await tester.pumpWidget(
        ttTestApp(_card(regular: 'STRUCK', onTap: () {}), textScale: 2),
      );
      expect(find.textContaining('STRUCK', findRichText: true), findsOneWidget);
      expect(_allLabels(tester).where((l) => l.contains('STRUCK')), isEmpty);
      semantics.dispose();
    });

    testWidgets('the strike is 1.5 dp, in the muted colour; selected takes '
        "the card's", (tester) async {
      _phone(tester);
      await tester.pumpWidget(ttTestApp(_card(regular: 'STRUCK')));
      var style = tester.widget<Text>(find.text('STRUCK')).style!;
      final scheme = Theme.of(tester.element(find.byType(TtPlanCard)))
          .colorScheme;
      expect(style.decoration, TextDecoration.lineThrough);
      expect(style.decorationThickness, 1.5);
      expect(style.color, scheme.onSurfaceVariant);
      await tester.pumpWidget(
        ttTestApp(_card(regular: 'STRUCK', selected: true)),
      );
      style = tester.widget<Text>(find.text('STRUCK')).style!;
      expect(style.color, scheme.onSecondaryContainer);
    });

    testWidgets('no regular price: no cross-out; no badge: no pill', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(ttTestApp(_card(regular: null, badge: null)));
      expect(find.byType(TtTagPill), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.style?.decoration == TextDecoration.lineThrough,
        ),
        findsNothing,
      );
      await tester.pumpWidget(ttTestApp(_card()));
      expect(find.byType(TtTagPill), findsOneWidget);
      expect(find.text('Best value'), findsOneWidget);
    });

    testWidgets('onTap null: not enabled, no ink, still 72 dp', (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(ttTestApp(_card()));
      final data = _data(tester, find.byType(TtPlanCard));
      expect(data.flagsCollection.isEnabled, ui.Tristate.isFalse);
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(tester.widget<InkWell>(find.byType(InkWell)).onTap, isNull);
      // Off changes nothing about the size, and the 72 dp minimum is there.
      final off = tester.getSize(find.byType(TtPlanCard)).height;
      expect(off, greaterThanOrEqualTo(72));
      expect(
        tester
            .widgetList<ConstrainedBox>(
              find.descendant(
                of: find.byType(TtPlanCard),
                matching: find.byType(ConstrainedBox),
              ),
            )
            .map((b) => b.constraints.minHeight),
        contains(72),
      );
      await tester.pumpWidget(ttTestApp(_card(onTap: () {})));
      expect(tester.getSize(find.byType(TtPlanCard)).height, off);
      semantics.dispose();
    });

    testWidgets(
      'a card is 88 dp (never under 72); a tap anywhere calls onTap',
      (tester) async {
        _phone(tester);
        var taps = 0;
        await tester.pumpWidget(
          ttTestApp(
            Align(
              alignment: Alignment.topCenter,
              child: TtPlanCard(
                name: 'Monthly',
                price: '₹149',
                per: 'a month',
                sub: 'Billed every month',
                selected: false,
                onTap: () => taps++,
                semanticsLabel: 'Monthly',
              ),
            ),
          ),
        );
        // 30 padding + border, 40 for the price and its period, 2, 16 for the
        // sub-line: over the 72 dp minimum.
        expect(tester.getSize(find.byType(TtPlanCard)), const Size(360, 88));
        await tester.tap(find.byType(TtPlanCard));
        await tester.tap(find.text('Billed every month'));
        expect(taps, 2);
      },
    );

    testWidgets('selected: 2 dp primary border on secondaryContainer; not: '
        '1 dp outlineVariant on surfaceContainerLow; the text does not move', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(ttTestApp(_card(onTap: () {})));
      final scheme = Theme.of(tester.element(find.byType(TtPlanCard)))
          .colorScheme;
      Material material() => tester.widget<Material>(
        find
            .descendant(
              of: find.byType(TtPlanCard),
              matching: find.byType(Material),
            )
            .first,
      );
      var shape = material().shape! as RoundedRectangleBorder;
      expect(material().color, scheme.surfaceContainerLow);
      expect(shape.side.width, 1);
      expect(shape.side.color, scheme.outlineVariant);
      expect(shape.borderRadius, BorderRadius.circular(16));
      final off = tester.getTopLeft(find.text('Yearly'));

      await tester.pumpWidget(ttTestApp(_card(selected: true, onTap: () {})));
      shape = material().shape! as RoundedRectangleBorder;
      expect(material().color, scheme.secondaryContainer);
      expect(shape.side.width, 2);
      expect(shape.side.color, scheme.primary);
      // 13 + 2 = 14 + 1: selecting does not shift the text.
      expect(tester.getTopLeft(find.text('Yearly')), off);
      expect(
        tester.widget<TtRadioMark>(find.byType(TtRadioMark)).selected,
        isTrue,
      );
      // The sub-line takes the card's colour when selected.
      final sub = tester.widget<Text>(find.textContaining('About ₹75'));
      expect(sub.style!.color, scheme.onSecondaryContainer);
    });

    testWidgets('at 1x the price is beside the name, right-aligned; the radio '
        'is centred over both rows', (tester) async {
      _phone(tester);
      await tester.pumpWidget(ttTestApp(_card(onTap: () {})));
      final card = tester.getRect(find.byType(TtPlanCard));
      final name = tester.getRect(find.text('Yearly'));
      final price = tester.getRect(find.text('₹899'));
      final sub = tester.getRect(find.textContaining('About ₹75'));
      expect(price.left, greaterThan(name.right));
      // The price column ends at the card's padding.
      expect(price.right, closeTo(card.right - 17, 8));
      expect(sub.top, greaterThanOrEqualTo(price.bottom - 1));
      final radio = tester.getRect(find.byType(TtRadioMark));
      expect(radio.size, const Size.square(20));
      expect(radio.center.dy, closeTo(card.center.dy, 1));
      expect(radio.left, 17);
    });

    testWidgets('at 1.5x the price moves under the name, inline', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(ttTestApp(_card(onTap: () {}), textScale: 1.5));
      final name = tester.getRect(find.text('Yearly'));
      final price = tester.getRect(
        find.textContaining('₹899', findRichText: true),
      );
      expect(price.top, greaterThanOrEqualTo(name.bottom - 1));
      expect(price.left, closeTo(name.left, 1));
      // One run: the strike, the price and the period are one text.
      final run = find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            w.text.toPlainText().contains('₹899') &&
            w.text.toPlainText().contains('first year') &&
            w.text.toPlainText().contains('₹1,199'),
      );
      expect(run, findsOneWidget);
      // Just below 1.5 it is still beside the name.
      await tester.pumpWidget(ttTestApp(_card(onTap: () {}), textScale: 1.4));
      expect(
        tester.getRect(find.text('₹899')).left,
        greaterThan(tester.getRect(find.text('Yearly')).right),
      );
    });

    testWidgets('at 2x nothing clips at 360 dp, with a long name and badge', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(
        ttTestApp(
          Align(
            alignment: Alignment.topCenter,
            child: TtPlanCard(
              name: 'Yearly plan for the whole family',
              badge: 'Best value of all',
              price: '₹1,299.00',
              regularPrice: '₹11,199.00',
              per: 'for your first year',
              sub:
                  'About ₹75 a month in your first year. Then ₹1,199 a year, '
                  'billed once.',
              selected: true,
              onTap: () {},
              semanticsLabel: 'x',
            ),
          ),
          textScale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byType(TtPlanCard));
      expect(card.width, 360);
      for (final element
          in find
              .descendant(
                of: find.byType(TtPlanCard),
                matching: find.byType(RichText),
              )
              .evaluate()) {
        final rect = tester.getRect(
          find.byElementPredicate((e) => e == element),
        );
        expect(rect.left, greaterThanOrEqualTo(card.left));
        expect(rect.right, lessThanOrEqualTo(card.right));
      }
    });

    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'passes the accessibility guidelines (${brightness.name}, ${scale}x)',
          (tester) async {
            _phone(tester);
            await tester.pumpWidget(
              ttTestApp(
                SingleChildScrollView(
                  child: Column(
                    children: [
                      _card(selected: true, onTap: () {}),
                      _card(onTap: () {}),
                      _card(regular: null, badge: null, onTap: () {}),
                      _card(),
                    ],
                  ),
                ),
                brightness: brightness,
                textScale: scale,
              ),
            );
            await expectTtAccessible(tester);
          },
        );
      }
    }
  });

  group('TtPlanCardSkeleton', () {
    testWidgets('two skeleton lines, 72 dp, not in the semantics tree', (
      tester,
    ) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        ttTestApp(
          const Align(
            alignment: Alignment.topCenter,
            child: TtPlanCardSkeleton(),
          ),
        ),
      );
      expect(find.byType(TtSkeletonLine), findsNWidgets(2));
      expect(
        tester.getSize(find.byType(TtPlanCardSkeleton)),
        const Size(360, 72),
      );
      expect(_allLabels(tester).where((l) => l.isNotEmpty), isEmpty);
      expect(find.byType(InkWell), findsNothing);
      semantics.dispose();
    });
  });

  group('TtPlanGroup', () {
    Widget group({bool busy = false}) => TtPlanGroup(
      label: 'Choose a plan',
      busy: busy,
      children: [
        _card(selected: true, onTap: () {}),
        _card(onTap: () {}),
      ],
    );

    testWidgets('a radio group with its label, 10 dp between the cards', (
      tester,
    ) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        ttTestApp(Align(alignment: Alignment.topCenter, child: group())),
      );
      final data = _data(tester, find.byType(TtPlanGroup));
      expect(data.role, ui.SemanticsRole.radioGroup);
      expect(data.label, 'Choose a plan');
      final cards = find.byType(TtPlanCard);
      expect(
        tester.getTopLeft(cards.at(1)).dy -
            tester.getBottomLeft(cards.at(0)).dy,
        10,
      );
      // The two cards are radios of one mutually exclusive group, one checked.
      final first = _data(tester, cards.at(0));
      final second = _data(tester, cards.at(1));
      expect(first.flagsCollection.isChecked, ui.CheckedState.isTrue);
      expect(second.flagsCollection.isChecked, ui.CheckedState.isFalse);
      expect(first.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(second.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('busy marks the group as off; not busy leaves it unmarked', (
      tester,
    ) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(ttTestApp(group()));
      expect(
        _data(tester, find.byType(TtPlanGroup)).flagsCollection.isEnabled,
        ui.Tristate.none,
      );
      await tester.pumpWidget(ttTestApp(group(busy: true)));
      final data = _data(tester, find.byType(TtPlanGroup));
      expect(data.flagsCollection.isEnabled, ui.Tristate.isFalse);
      semantics.dispose();
    });
  });
}
