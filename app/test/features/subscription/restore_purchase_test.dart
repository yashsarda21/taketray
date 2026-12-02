import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/views/plans_screen.dart';
import 'package:taketray/platform/billing_bridge.dart';

import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'plans_support.dart';

/// Restore purchase (D-234), from its link on Plans.
void main() {
  late VmHarness h;
  setUp(() => h = VmHarness(now: plansNow));

  Future<void> tapRestore(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Restore purchase'));
    await tester.pump();
    await tester.tap(find.text('Restore purchase'));
  }

  testApp('active: Checking Google Play…, then Your subscription is active', (
    tester,
  ) async {
    final container = await pumpPlans(tester, h, real: true);
    h.billing.owned = [boughtOn12Oct(PlanProduct.yearly)];
    h.billing.hold();
    await tapRestore(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Checking Google Play…'), findsOneWidget);

    h.billing.release();
    await settlePlans(tester);
    expect(find.text('Checking Google Play…'), findsNothing);
    expect(find.text('Your subscription is active'), findsOneWidget);
    // The answer reached the entitlement.
    expect(entitlementIn(container).state, PlanState.active);
    expect(find.text('No subscription found'), findsNothing);
  });

  testApp('cancelled (still paid for) is active too', (tester) async {
    h.billing.owned = [
      PlayPurchase(
        product: PlanProduct.monthly,
        pending: false,
        autoRenewing: false,
        purchasedAt: DateTime.utc(2026, 10, 2),
      ),
    ];
    await pumpPlans(tester, h);
    await tapRestore(tester);
    await settlePlans(tester);
    expect(find.text('Your subscription is active'), findsOneWidget);
  });

  testApp('none: the No subscription found dialog, OK closes', (tester) async {
    await pumpPlans(tester, h);
    await tapRestore(tester);
    await settlePlans(tester);

    expect(find.text('No subscription found'), findsOneWidget);
    expect(
      find.text(
        "There's no TakeTray subscription on the Google account signed in to "
        'Play. If you subscribed with another account, switch to it in the '
        'Play Store, then try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Checking Google Play…'), findsNothing);
    await tester.tap(find.text('OK'));
    await settlePlans(tester);
    expect(find.text('No subscription found'), findsNothing);
    expect(find.byType(PlansScreen), findsOneWidget);
  });

  testApp('pending: the pending snack; unreachable: the failed snack', (
    tester,
  ) async {
    h.billing.owned = [boughtOn12Oct(PlanProduct.yearly, pending: true)];
    await pumpPlans(tester, h);
    await tapRestore(tester);
    await settlePlans(tester);
    expect(
      find.text('Google Play is still confirming your payment'),
      findsOneWidget,
    );

    for (final status in const [
      BillingStatus.error,
      BillingStatus.unavailable,
    ]) {
      h.billing.purchasesStatus = status;
      await pumpPlans(tester, h);
      await tapRestore(tester);
      await settlePlans(tester);
      expect(
        find.text("Couldn't reach Google Play. Try again."),
        findsOneWidget,
        reason: status.name,
      );
      expect(find.text('No subscription found'), findsNothing);
    }
  });

  testApp('Restore twice fast: one query', (tester) async {
    await pumpPlans(tester, h);
    final asked = h.billing.purchasesAsked;
    h.billing.hold();
    await tapRestore(tester);
    await tester.tap(find.text('Restore purchase'));
    await tester.pump();
    await tester.tap(find.text('Restore purchase'));
    await tester.pump();
    h.billing.release();
    await settlePlans(tester);

    expect(h.billing.purchasesAsked, asked + 1);
    expect(find.text('No subscription found'), findsOneWidget);

    // Once it is done, Restore works again.
    await tester.tap(find.text('OK'));
    await settlePlans(tester);
    await tapRestore(tester);
    await settlePlans(tester);
    expect(h.billing.purchasesAsked, asked + 2);
  });
}
