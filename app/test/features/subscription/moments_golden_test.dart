import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/views/free_week_sheet.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart';

import '../../support/fixed_entitlement.dart';
import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'banner_support.dart';

/// The screenshots of the free-week moments and the read-only banners (hubs
/// 42 and 43, D-237): the once-only sheet over To tag, the Reels banner on
/// the last day, the read-only banners on Reels and To tag, and Reels after
/// a plan ended; light and dark at 360 x 800, and the hub's "2× text" states
/// of screen 42 at 2x (R15-16).
///
/// **macOS only, and not on CI** (D-61): the images are made with real text
/// on the owner's Mac (`goldens/macos/`). Make or update them with
/// `tool/flutter test --update-goldens
/// test/features/subscription/moments_golden_test.dart` from `app/`.
final bool _goldens =
    Platform.isMacOS && !Platform.environment.containsKey('CI');

Future<void> _sheet(
  WidgetTester tester, {
  required Brightness brightness,
  required double scale,
}) async {
  // Day 4 of the week of 9 to 16 October, on Monday the 12th (the hub).
  final h = reelHarness();
  await pumpToTag(
    tester,
    h,
    entitlement: trialOnDay(4),
    brightness: brightness,
    textScale: scale,
  );
  unawaited(showFreeWeekSheet(tester.element(find.byType(ToTagScreen))));
  await tester.runAsync(settle);
  await tester.pump();
  await tester.pumpAndSettle();
}

Future<void> _banner(
  WidgetTester tester, {
  required Brightness brightness,
  required double scale,
}) => pumpReels(
  tester,
  entitlement: trialOnDay(7),
  brightness: brightness,
  textScale: scale,
);

Future<void> _readOnlyReels(
  WidgetTester tester, {
  required Brightness brightness,
  required double scale,
}) => pumpReels(
  tester,
  entitlement: fixedEntitlement(PlanState.ended, at: bannerNow),
  brightness: brightness,
  textScale: scale,
);

Future<void> _lapsedReels(
  WidgetTester tester, {
  required Brightness brightness,
  required double scale,
}) => pumpReels(
  tester,
  entitlement: fixedEntitlement(PlanState.lapsed, at: bannerNow),
  brightness: brightness,
  textScale: scale,
);

Future<void> _readOnlyToTag(
  WidgetTester tester, {
  required Brightness brightness,
  required double scale,
}) => pumpToTag(
  tester,
  reelHarness(),
  entitlement: fixedEntitlement(PlanState.ended, at: bannerNow),
  brightness: brightness,
  textScale: scale,
);

typedef _Body = Future<void> Function(
  WidgetTester tester, {
  required Brightness brightness,
  required double scale,
});

final List<(String, _Body, double)> _states = [
  ('week_sheet', _sheet, 1),
  ('week_sheet_2x', _sheet, 2),
  ('week_banner', _banner, 1),
  ('week_banner_2x', _banner, 2),
  ('read_only_reels', _readOnlyReels, 1),
  ('read_only_to_tag', _readOnlyToTag, 1),
  ('lapsed_reels', _lapsedReels, 1),
];

void main() {
  for (final (name, body, scale) in _states) {
    for (final brightness in Brightness.values) {
      final file = '${name}_${brightness.name}';
      testApp(file, (tester) async {
        await body(tester, brightness: brightness, scale: scale);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/macos/$file.png'),
        );
      }, skip: !_goldens);
    }
  }
}
