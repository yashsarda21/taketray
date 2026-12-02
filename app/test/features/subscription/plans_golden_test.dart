import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/platform/billing_bridge.dart';

import '../../support/fake_billing_bridge.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'plans_support.dart';

/// The screenshots of Plans (hub 41) and of buying and restoring (hub 45),
/// D-234: every state light and dark at 360 x 800, and the hub's 2x states
/// at 2x (R15-16).
///
/// **macOS only, and not on CI** (D-61): the images are made with real text on
/// the owner's Mac (`goldens/macos/`). Make or update them with
/// `tool/flutter test --update-goldens
/// test/features/subscription/plans_golden_test.dart` from `app/`.
final bool _goldens =
    Platform.isMacOS && !Platform.environment.containsKey('CI');

/// One state: what the fake Play and the entitlement are, and what is done on
/// the screen before the picture.
typedef _State = ({
  String name,
  double scale,
  Entitlement? entitlement,
  void Function(VmHarness h)? before,
  bool settle,
  Future<void> Function(WidgetTester tester, VmHarness h)? act,
});

_State _state(
  String name, {
  double scale = 1,
  Entitlement? entitlement,
  void Function(VmHarness h)? before,
  bool settle = true,
  Future<void> Function(WidgetTester tester, VmHarness h)? act,
}) => (
  name: name,
  scale: scale,
  entitlement: entitlement,
  before: before,
  settle: settle,
  act: act,
);

Future<void> _tapSubscribe(WidgetTester tester, VmHarness h) async {
  // From 1.5x the bar scrolls with the page.
  await tester.ensureVisible(subscribeButton);
  await tester.pumpAndSettle();
  await tester.tap(subscribeButton);
  await settlePlans(tester);
}

Future<void> _tapRestore(WidgetTester tester, VmHarness h) async {
  await tester.ensureVisible(find.text('Restore purchase'));
  await tester.pump();
  await tester.tap(find.text('Restore purchase'));
  await settlePlans(tester);
}

final List<_State> _states = [
  // Hub 41.
  _state('plans_trial'),
  _state(
    'plans_monthly',
    act: (tester, h) async {
      await tester.tap(planCard('Monthly'));
      await tester.pumpAndSettle();
    },
  ),
  _state(
    'plans_no_offer',
    entitlement: fixedEntitlement(PlanState.lapsed),
    before: (h) => h.billing.productList = launchProducts(
      monthlyOffer: false,
      yearlyOffer: false,
    ),
  ),
  _state('plans_ended', entitlement: fixedEntitlement(PlanState.ended)),
  _state('plans_loading', before: (h) => h.billing.hold(), settle: false),
  _state(
    'plans_error',
    before: (h) => h.billing.productsStatus = BillingStatus.error,
  ),
  _state(
    'plans_buying',
    act: (tester, h) async {
      h.billing.hold();
      await tester.tap(subscribeButton);
      await tester.pump();
    },
  ),
  _state(
    'plans_pending',
    entitlement: fixedEntitlement(
      PlanState.pending,
      product: PlanProduct.yearly,
    ),
  ),
  _state('plans_2x', scale: 2),
  _state(
    'plans_ended_2x',
    scale: 2,
    entitlement: fixedEntitlement(PlanState.ended),
  ),
  // The bottom of the page at 2x: the bar scrolls with it, and Subscribe's
  // label is whole however many lines it takes (D-234, fix round 1).
  _state(
    'plans_foot_2x',
    scale: 2,
    act: (tester, h) async {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -6000));
      await tester.pumpAndSettle();
    },
  ),
  // Hub 45.
  _state('buy_done', before: sellOn, act: _tapSubscribe),
  _state(
    'buy_failed',
    before: (h) =>
        h.billing.onBuy = (_, _) =>
            const PlayPurchases(status: BillingStatus.error, purchases: []),
    act: _tapSubscribe,
  ),
  _state('restore_none', act: _tapRestore),
  _state(
    'restore_active',
    before: (h) => h.billing.owned = [boughtOn12Oct(PlanProduct.yearly)],
    act: _tapRestore,
  ),
  _state('buy_done_2x', scale: 2, before: sellOn, act: _tapSubscribe),
];

void main() {
  for (final state in _states) {
    for (final brightness in Brightness.values) {
      final file = '${state.name}_${brightness.name}';
      testApp(file, (tester) async {
        final h = VmHarness(now: plansNow);
        state.before?.call(h);
        await pumpPlans(
          tester,
          h,
          entitlement: state.entitlement,
          brightness: brightness,
          textScale: state.scale,
          settle: state.settle,
        );
        await state.act?.call(tester, h);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/macos/$file.png'),
        );
        // A held Play is let go, so nothing waits at the end.
        h.billing.release();
      }, skip: !_goldens);
    }
  }
}
