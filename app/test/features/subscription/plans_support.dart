import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/plans_screen.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/vm_harness.dart';

/// Shared by the Plans tests (D-234): Friday 9 October 2026, 10:00 UTC is the
/// harness's "now", so the free week runs to Fri 16 Oct.
final DateTime plansNow = DateTime.utc(2026, 10, 9, 10);

/// What the screen under Plans shows, when a test opens Plans over one.
const plansOpener = 'the screen under Plans';

/// An entitlement in [state] whose free week ended a day before [plansNow]
/// (`pending` with yearly, as after a buy on the last day).
Entitlement afterTheWeek(PlanState state) => Entitlement(
  state: state,
  product: state == PlanState.pending ? PlanProduct.yearly : null,
  freeWeek: FreeWeek(
    plansNow.subtract(freeWeekLength + const Duration(days: 1)),
  ),
  seenAt: plansNow,
  confirmed: true,
);

/// A purchase of [product], bought on Mon 12 Oct 2026 at noon, local time
/// (so its date is the 12th in any zone).
PlayPurchase boughtOn12Oct(PlanProduct product, {bool pending = false}) =>
    PlayPurchase(
      product: product,
      pending: pending,
      autoRenewing: true,
      purchasedAt: DateTime(2026, 10, 12, 12).toUtc(),
    );

/// Makes the fake Google Play sell what is asked for: the purchase (pending
/// with [pending]) is its answer, and from then on the person owns it.
void sellOn(VmHarness h, {bool pending = false}) {
  h.billing.onBuy = (product, offerId) {
    final purchase = boughtOn12Oct(product, pending: pending);
    h.billing.owned = [purchase];
    return PlayPurchases(status: BillingStatus.ok, purchases: [purchase]);
  };
}

/// Lets the database (real async) and the fake Play (microtasks) answer, then
/// settles the frames.
Future<void> settlePlans(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => pumpEventQueue(times: 50));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Pumps Plans opened [from] with nothing under it, over [h]'s fakes. The
/// entitlement is [entitlement] (a day-1 trial by default), or with [real]
/// the app's own controller over the harness's database and fake Play.
Future<ProviderContainer> pumpPlans(
  WidgetTester tester,
  VmHarness h, {
  PlansFrom from = PlansFrom.settings,
  Entitlement? entitlement,
  bool real = false,
  double textScale = 1,
  Brightness brightness = Brightness.light,
  Size size = const Size(360, 800),
  bool settle = true,
}) async {
  final container = await pumpScreen(
    tester,
    PlansScreen(from: from),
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

/// Pumps a plain screen ([plansOpener]) and pushes Plans over it, as Settings
/// or a locked sheet does, with the app's own Plans, Terms and Privacy
/// routes.
Future<ProviderContainer> pumpPlansOverOpener(
  WidgetTester tester,
  VmHarness h, {
  PlansFrom from = PlansFrom.settings,
  Entitlement? entitlement,
  bool real = false,
}) async {
  final container = await pumpScreen(
    tester,
    const Scaffold(body: Text(plansOpener)),
    overrides: h.overrides,
    entitlement: entitlement,
    realEntitlement: real,
    subscription: true,
    settle: false,
  );
  if (real) container.read(entitlementControllerProvider);
  await settlePlans(tester);
  unawaited(routerOf(tester).push(Routes.plansFrom(from)));
  await settlePlans(tester);
  return container;
}

/// The plan card named [name] ("Yearly", "Monthly").
Finder planCard(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(TtPlanCard));

/// The bottom bar's Subscribe button, whatever it says.
final Finder subscribeButton = find.byWidgetPredicate(
  (w) =>
      w is TtButton &&
      w.kind == TtButtonKind.filled &&
      w.size == TtButtonSize.large,
);

/// The Subscribe button's widget.
TtButton subscribeOf(WidgetTester tester) =>
    tester.widget<TtButton>(subscribeButton);

/// The texts drawn crossed out inside [within].
List<String> struckIn(WidgetTester tester, Finder within) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: within, matching: find.byType(Text)),
  ))
    if (text.style?.decoration == TextDecoration.lineThrough) text.data!,
];

/// The entitlement the container holds now.
Entitlement entitlementIn(ProviderContainer container) =>
    container.read(entitlementControllerProvider).requireValue;

/// A day-1 trial (the default of `pumpScreen`), for a test that says so.
Entitlement get trialDay1 => fixedEntitlement(PlanState.trial);
