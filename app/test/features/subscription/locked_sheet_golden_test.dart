import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/subscription/views/require_plan.dart';

import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';

/// The screenshots of the locked sheet (hub 43, D-235): each context after
/// the free week, and the Payment pending sheet, light and dark at 360 x
/// 800; the hub's "2× text: locked sheet" at 2x (R15-16).
///
/// **macOS only, and not on CI** (D-61): the images are made with real text
/// on the owner's Mac (`goldens/macos/`). Make or update them with
/// `tool/flutter test --update-goldens
/// test/features/subscription/locked_sheet_golden_test.dart` from `app/`.
final bool _goldens =
    Platform.isMacOS && !Platform.environment.containsKey('CI');

/// A payment still pending once the free week is over (R15-20).
final Entitlement _pending = Entitlement(
  state: PlanState.pending,
  product: PlanProduct.monthly,
  freeWeek: FreeWeek(
    fixedEntitlementAt.subtract(freeWeekLength + const Duration(days: 1)),
  ),
  seenAt: fixedEntitlementAt,
  confirmed: true,
);

typedef _State = ({
  String name,
  LockContext lock,
  Entitlement entitlement,
  double scale,
});

final List<_State> _states = [
  (
    name: 'locked_tag',
    lock: LockContext.tag,
    entitlement: fixedEntitlement(PlanState.ended),
    scale: 1,
  ),
  (
    name: 'locked_send',
    lock: LockContext.send,
    entitlement: fixedEntitlement(PlanState.ended),
    scale: 1,
  ),
  (
    name: 'locked_reel',
    lock: LockContext.reel,
    entitlement: fixedEntitlement(PlanState.ended),
    scale: 1,
  ),
  (
    name: 'locked_add',
    lock: LockContext.add,
    entitlement: fixedEntitlement(PlanState.ended),
    scale: 1,
  ),
  (
    name: 'locked_add_photos',
    lock: LockContext.addPhotos,
    entitlement: fixedEntitlement(PlanState.ended),
    scale: 1,
  ),
  (
    name: 'locked_pending',
    lock: LockContext.send,
    entitlement: _pending,
    scale: 1,
  ),
  (
    name: 'locked_tag_2x',
    lock: LockContext.tag,
    entitlement: fixedEntitlement(PlanState.ended),
    scale: 2,
  ),
];

void main() {
  for (final state in _states) {
    for (final brightness in Brightness.values) {
      final file = '${state.name}_${brightness.name}';
      testApp(file, (tester) async {
        final h = reelHarness();
        // Three clips wait in To tag (the prototype's tag sheet counts them).
        await tester.runAsync(
          () => h.media.store([reelVideo(1), reelVideo(2), reelVideo(3)]),
        );
        await pumpScreen(
          tester,
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => requirePlan(context, state.lock),
                  child: const Text('act'),
                ),
              ),
            ),
          ),
          overrides: h.appOverrides,
          entitlement: state.entitlement,
          brightness: brightness,
          textScale: state.scale,
          settle: false,
        );
        await tester.tap(find.text('act'));
        await tester.runAsync(settle);
        await tester.pump();
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/macos/$file.png'),
        );
      }, skip: !_goldens);
    }
  }
}
