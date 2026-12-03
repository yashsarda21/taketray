import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/subscription_screen.dart';

import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/vm_harness.dart';
import 'plans_support.dart';

/// Shared by the Settings › Subscription tests (D-236). The harness's "now"
/// is [plansNow], Friday 9 October 2026, 10:00 UTC. The dates the tests spell
/// out ("Tue 13 Oct", "Thu 8 Oct") hold in every zone from UTC-10 to UTC+13,
/// and the day counts in all of them (both ends of a count move together).

/// A day-4 trial: Tue 13 Oct is its last day, 4 days left.
Entitlement get trialDay4 => fixedEntitlement(PlanState.trial, day: 4);

/// Every state of the page with the entitlement that shows it, in the order
/// of the handoff's table.
final Map<String, Entitlement> subscriptionStates = {
  'trial': trialDay4,
  'ended': fixedEntitlement(PlanState.ended),
  'yearly': fixedEntitlement(PlanState.active, product: PlanProduct.yearly),
  'monthly': fixedEntitlement(PlanState.active),
  'cancelled': fixedEntitlement(PlanState.cancelled),
  'lapsed': fixedEntitlement(PlanState.lapsed),
  'pending': fixedEntitlement(PlanState.pending, product: PlanProduct.yearly),
};

/// Google Play's page for a plan, as the handoff gives it.
String playPage(String productId) =>
    'https://play.google.com/store/account/subscriptions'
    '?sku=$productId&package=app.taketray';

/// Google Play's subscriptions page with no plan.
const String playPageNoPlan =
    'https://play.google.com/store/account/subscriptions';

/// Pumps the Subscription page with nothing under it, over [h]'s fakes. The
/// entitlement is [entitlement] (a day-1 trial by default), or with [real]
/// the app's own controller over the harness's database and fake Play.
Future<ProviderContainer> pumpSubscription(
  WidgetTester tester,
  VmHarness h, {
  Entitlement? entitlement,
  bool real = false,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  Size size = const Size(360, 800),
  bool settle = true,
}) async {
  final container = await pumpScreen(
    tester,
    const SubscriptionScreen(),
    overrides: h.overrides,
    entitlement: entitlement,
    realEntitlement: real,
    textScale: textScale,
    brightness: brightness,
    size: size,
    settle: false,
  );
  // The app watches the entitlement for good; here it is started by hand.
  if (real) container.read(entitlementControllerProvider);
  if (settle) {
    await settlePlans(tester);
  } else {
    await tester.pump();
  }
  return container;
}

/// A trial that ends at 23:59 on [at]'s own local date, so it "ends today"
/// in any time zone (an end a fixed hour after [at] would be tomorrow's date
/// in a zone far enough ahead of UTC).
Entitlement trialEndsToday({DateTime? at}) {
  final now = at ?? fixedEntitlementAt;
  final local = now.toLocal();
  final end = DateTime(local.year, local.month, local.day, 23, 59);
  return Entitlement(
    state: PlanState.trial,
    product: null,
    freeWeek: FreeWeek(end.toUtc().subtract(freeWeekLength)),
    seenAt: now,
    confirmed: true,
  );
}
