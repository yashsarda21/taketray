import 'package:flutter/material.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../support/tt_golden.dart';

Widget _bar(int day) => Padding(
  padding: const EdgeInsets.all(16),
  child: TtDayBar(day: day, semanticsLabel: 'Day $day of 7'),
);

void main() {
  ttGoldenTest(
    'Day bar and tag pills',
    fileName: 'day_bar',
    scenarios: [
      TtScenario('day 1', _bar(1)),
      TtScenario('day 4', _bar(4)),
      TtScenario('day 7', _bar(7)),
      const TtScenario(
        'launch offer tag and best value badge',
        Padding(
          padding: EdgeInsets.all(16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TtTagPill('Launch offer', icon: Symbols.sell_rounded),
              TtTagPill('Best value'),
            ],
          ),
        ),
      ),
    ],
  );
}
