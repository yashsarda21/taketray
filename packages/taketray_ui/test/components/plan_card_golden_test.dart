import 'package:flutter/material.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../support/tt_golden.dart';

// Fake product details: the prices of the design's hub screen 41, as strings.
Widget _yearly({bool selected = false, bool offer = true, bool on = true}) =>
    TtPlanCard(
      name: 'Yearly',
      badge: 'Best value',
      price: offer ? '₹899' : '₹1,199',
      regularPrice: offer ? '₹1,199' : null,
      per: offer ? 'first year' : 'a year',
      sub: offer
          ? 'About ₹75 a month in your first year. Then ₹1,199 a year.'
          : 'About ₹100 a month, billed once a year',
      selected: selected,
      onTap: on ? () {} : null,
      semanticsLabel: 'Yearly',
    );

Widget _monthly({bool selected = false, bool offer = true, bool on = true}) =>
    TtPlanCard(
      name: 'Monthly',
      price: offer ? '₹129' : '₹149',
      regularPrice: offer ? '₹149' : null,
      per: 'a month',
      sub: offer
          ? 'For your first 12 months. Then ₹149 a month.'
          : 'Billed every month',
      selected: selected,
      onTap: on ? () {} : null,
      semanticsLabel: 'Monthly',
    );

/// The cards on the page, 16 dp from the sides.
Widget _page(List<Widget> children) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  child: TtPlanGroup(label: 'Choose a plan', children: children),
);

void main() {
  ttGoldenTest(
    'Plan cards',
    fileName: 'plan_card',
    scenarios: [
      TtScenario(
        'launch offer: yearly picked, monthly',
        _page([_yearly(selected: true), _monthly()]),
      ),
      TtScenario(
        'launch offer: monthly picked',
        _page([_yearly(), _monthly(selected: true)]),
      ),
      TtScenario(
        'no offer: yearly picked, monthly',
        _page([_yearly(selected: true, offer: false), _monthly(offer: false)]),
      ),
      TtScenario(
        'no offer: monthly picked',
        _page([_yearly(offer: false), _monthly(selected: true, offer: false)]),
      ),
      TtScenario(
        'off (Google Play is busy)',
        _page([_yearly(selected: true, on: false), _monthly(on: false)]),
      ),
      TtScenario(
        'loading',
        _page(const [TtPlanCardSkeleton(), TtPlanCardSkeleton()]),
      ),
    ],
  );
}
