import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/views/plans_screen.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/accessibility.dart';
import '../../support/fake_billing_bridge.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'plans_support.dart';

const _yearlyOfferLabel =
    'Yearly, best value, launch offer ₹899 first year, regular price ₹1,199. '
    'About ₹75 a month in your first year. Then ₹1,199 a year.';
const _yearlyOfferFine =
    'Launch offer: ₹899 for your first year, then ₹1,199 a year. Renews '
    'automatically through Google Play.';
const _monthlyOfferFine =
    'Launch offer: ₹129 a month for your first 12 months, then ₹149 a month. '
    'Renews automatically through Google Play.';
const _alwaysFree =
    'Always free: watching your clips, your reels, Shooting mode and backups.';
const _cancelLine =
    'Cancel anytime in Google Play. You keep everything until the end of the '
    'time you paid for.';

void main() {
  late VmHarness h;
  setUp(() => h = VmHarness(now: plansNow));

  group('what Plans shows', () {
    testApp('during the free week: the trial title and Free until Fri 16 Oct; '
        'yearly picked; the offer tag', (tester) async {
      // A week that started at local noon ends on Fri 16 Oct in any zone.
      await pumpPlans(
        tester,
        h,
        entitlement: fixedEntitlement(
          PlanState.trial,
          at: DateTime(2026, 10, 9, 12).toUtc(),
        ),
      );

      expect(find.text('Keep sorting after your free week'), findsOneWidget);
      expect(
        find.text(
          'Free until Fri 16 Oct. If you subscribe now, your plan starts '
          'today.',
        ),
        findsOneWidget,
      );
      expect(tester.widget<TtPlanCard>(planCard('Yearly')).selected, isTrue);
      expect(tester.widget<TtPlanCard>(planCard('Monthly')).selected, isFalse);
      expect(find.text('Choose a plan'), findsOneWidget);
      expect(find.widgetWithText(TtTagPill, 'Launch offer'), findsOneWidget);
      expect(find.widgetWithText(TtTagPill, 'Best value'), findsOneWidget);
      // Close at the top left; no Continue read-only during the week.
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      expect(find.text('Continue read-only'), findsNothing);
      // The four lines, the Always free note and the links.
      for (final line in const [
        'Your subscription includes',
        'Tag clips into reels, one at a time or a whole scene',
        'Send reels to CapCut, Instagram Edits and VN',
        "Add friends' videos and earlier days",
        'Plan new reels with shot ideas and references',
        _alwaysFree,
        'Restore purchase',
        'Terms',
        'Privacy',
      ]) {
        expect(find.text(line), findsOneWidget, reason: line);
      }
      expect(
        find.text(_cancelLine, findRichText: true),
        findsOneWidget,
        reason: 'the Cancel anytime line above Subscribe',
      );
    });

    testApp('the parts are in the order of hub 41', (tester) async {
      await pumpPlans(tester, h, size: const Size(360, 1600));
      double top(Finder f) => tester.getTopLeft(f).dy;
      final order = [
        find.bySemanticsLabel('Close'),
        find.text('Keep sorting after your free week'),
        find.text('Choose a plan'),
        planCard('Yearly'),
        planCard('Monthly'),
        find.text('Your subscription includes'),
        find.textContaining('Always free'),
        find.text('Restore purchase'),
        find.text(_cancelLine, findRichText: true),
        subscribeButton,
        find.text(_yearlyOfferFine),
      ];
      for (var i = 1; i < order.length; i++) {
        expect(
          top(order[i]),
          greaterThan(top(order[i - 1])),
          reason: '${order[i]} is not below ${order[i - 1]}',
        );
      }
    });

    testApp('the cards are above the fold at 360 x 800', (tester) async {
      await pumpPlans(tester, h);
      final barTop =
          tester.getTopLeft(find.text(_cancelLine, findRichText: true)).dy -
          TtMetrics.plansFootPaddingTop;
      for (final name in const ['Yearly', 'Monthly']) {
        final card = tester.getRect(planCard(name));
        expect(card.top, greaterThan(0), reason: name);
        expect(card.bottom, lessThanOrEqualTo(barTop), reason: name);
      }
    });

    testApp('yearly offer card: ₹1,199 struck, ₹899, first year, About ₹75 … ; '
        'its full label', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpPlans(tester, h);
      final yearly = planCard('Yearly');

      expect(struckIn(tester, yearly), ['₹1,199']);
      for (final text in const [
        '₹899',
        'first year',
        'About ₹75 a month in your first year. Then ₹1,199 a year.',
      ]) {
        expect(
          find.descendant(of: yearly, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(tester.getSemantics(yearly).label, _yearlyOfferLabel);

      final monthly = planCard('Monthly');
      expect(struckIn(tester, monthly), ['₹149']);
      expect(
        find.descendant(
          of: monthly,
          matching: find.text('For your first 12 months. Then ₹149 a month.'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(monthly).label,
        'Monthly, launch offer ₹129 a month, regular price ₹149. For your '
        'first 12 months. Then ₹149 a month.',
      );
      semantics.dispose();
    });

    testApp('the Subscribe label is never cut: 1x, 1.5x and 2x on 360 dp, '
        'both plans, with and without the offer, and a long price', (
      tester,
    ) async {
      final cases = <String, List<PlayProduct>>{
        'launch offers': launchProducts(),
        'no offers': launchProducts(monthlyOffer: false, yearlyOffer: false),
        // A long price: another currency, thousands, and decimals.
        'a long price': _pricedProducts(
          currency: 'IDR',
          monthlyOffer: 49999500000,
          monthly: 59999000000,
          yearlyOffer: 449999500000,
          yearly: 599999000000,
        ),
      };
      for (final MapEntry(key: what, value: products) in cases.entries) {
        for (final scale in const [1.0, 1.5, 2.0]) {
          h.billing.productList = products;
          await pumpPlans(tester, h, textScale: scale);
          for (final name in const ['Yearly', 'Monthly']) {
            await tester.ensureVisible(planCard(name));
            await tester.pumpAndSettle();
            await tester.tap(planCard(name));
            await tester.pumpAndSettle();
            final label = subscribeOf(tester).label;
            final text = find.descendant(
              of: subscribeButton,
              matching: find.text(label),
            );
            final paragraph = tester.renderObject<RenderParagraph>(text);
            final why = '$what, ${scale}x, $name: "$label"';
            expect(paragraph.didExceedMaxLines, isFalse, reason: why);
            final button = tester.getRect(subscribeButton);
            final rect = tester.getRect(text);
            expect(rect.left, greaterThanOrEqualTo(button.left), reason: why);
            expect(rect.right, lessThanOrEqualTo(button.right), reason: why);
            expect(rect.bottom, lessThanOrEqualTo(button.bottom), reason: why);
            expect(tester.takeException(), isNull, reason: why);
          }
        }
      }
    });

    testApp('Subscribe for ₹899 for the first year; Launch offer: ₹899 for '
        'your first year, then ₹1,199 a year. …', (tester) async {
      await pumpPlans(tester, h);
      expect(
        subscribeOf(tester).label,
        'Subscribe for ₹899 for the first year',
      );
      expect(subscribeOf(tester).onPressed, isNotNull);
      expect(find.text(_yearlyOfferFine), findsOneWidget);
    });

    testApp('monthly picked: Subscribe for ₹129 a month; its 12-month terms', (
      tester,
    ) async {
      await pumpPlans(tester, h);
      await tester.tap(planCard('Monthly'));
      await tester.pumpAndSettle();

      expect(tester.widget<TtPlanCard>(planCard('Monthly')).selected, isTrue);
      expect(tester.widget<TtPlanCard>(planCard('Yearly')).selected, isFalse);
      expect(subscribeOf(tester).label, 'Subscribe for ₹129 a month');
      expect(find.text(_monthlyOfferFine), findsOneWidget);
      expect(find.text(_yearlyOfferFine), findsNothing);

      // Subscribe buys monthly with its offer.
      sellOn(h);
      await tester.tap(subscribeButton);
      await settlePlans(tester);
      expect(h.billing.bought, [(PlanProduct.monthly, 'launch')]);
    });

    testApp('no offers (returning): regular prices, no strike, no tag, fine '
        'print without "Launch offer:"', (tester) async {
      h.billing.productList = launchProducts(
        monthlyOffer: false,
        yearlyOffer: false,
      );
      final semantics = tester.ensureSemantics();
      await pumpPlans(tester, h);

      expect(struckIn(tester, find.byType(PlansScreen)), isEmpty);
      expect(find.widgetWithText(TtTagPill, 'Launch offer'), findsNothing);
      final yearly = planCard('Yearly');
      for (final text in const [
        '₹1,199',
        'a year',
        'About ₹100 a month, billed once a year',
      ]) {
        expect(
          find.descendant(of: yearly, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(
        tester.getSemantics(yearly).label,
        'Yearly, best value, ₹1,199 a year. About ₹100 a month, billed once '
        'a year',
      );
      final monthly = planCard('Monthly');
      for (final text in const ['₹149', 'a month', 'Billed every month']) {
        expect(
          find.descendant(of: monthly, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(subscribeOf(tester).label, 'Subscribe for ₹1,199 a year');
      expect(
        find.text('₹1,199 a year. Renews automatically through Google Play.'),
        findsOneWidget,
      );
      expect(find.textContaining('Launch offer:'), findsNothing);

      await tester.tap(planCard('Monthly'));
      await tester.pumpAndSettle();
      expect(subscribeOf(tester).label, 'Subscribe for ₹149 a month');
      expect(
        find.text('₹149 a month. Renews automatically through Google Play.'),
        findsOneWidget,
      );
      sellOn(h);
      await tester.tap(subscribeButton);
      await settlePlans(tester);
      // The base plan: no offer passed to Play.
      expect(h.billing.bought, [(PlanProduct.monthly, null)]);
      semantics.dispose();
    });

    testApp('offer on yearly only: yearly crossed out, monthly regular, tag '
        'shown', (tester) async {
      h.billing.productList = launchProducts(monthlyOffer: false);
      await pumpPlans(tester, h);

      expect(struckIn(tester, planCard('Yearly')), ['₹1,199']);
      expect(struckIn(tester, planCard('Monthly')), isEmpty);
      expect(
        find.descendant(
          of: planCard('Monthly'),
          matching: find.text('Billed every month'),
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(TtTagPill, 'Launch offer'), findsOneWidget);

      // Review Focus 4: yearly is bought with its offer, monthly with the
      // base plan.
      sellOn(h);
      await tester.tap(subscribeButton);
      await settlePlans(tester);
      await tester.tap(find.text('Done'));
      await settlePlans(tester);
      expect(h.billing.bought, [(PlanProduct.yearly, 'launch')]);
    });

    testApp('offer on monthly only: the tag still shows (any card with its '
        'offer)', (tester) async {
      h.billing.productList = launchProducts(yearlyOffer: false);
      await pumpPlans(tester, h);
      expect(struckIn(tester, planCard('Yearly')), isEmpty);
      expect(struckIn(tester, planCard('Monthly')), ['₹149']);
      expect(find.widgetWithText(TtTagPill, 'Launch offer'), findsOneWidget);
      expect(subscribeOf(tester).label, 'Subscribe for ₹1,199 a year');
    });

    testApp('Play returns only monthly: monthly is picked', (tester) async {
      h.billing.productList = [launchProducts().first];
      await pumpPlans(tester, h);
      expect(planCard('Yearly'), findsNothing);
      expect(tester.widget<TtPlanCard>(planCard('Monthly')).selected, isTrue);
      expect(subscribeOf(tester).label, 'Subscribe for ₹129 a month');
    });

    testApp('loading: skeletons, Subscribe off; error: the banner, Try again '
        'reloads', (tester) async {
      h.billing.hold();
      await pumpPlans(tester, h, settle: false);
      expect(find.byType(TtPlanCardSkeleton), findsNWidgets(2));
      expect(find.byType(TtPlanCard), findsNothing);
      expect(subscribeOf(tester).label, 'Subscribe');
      expect(subscribeOf(tester).onPressed, isNull);
      expect(find.widgetWithText(TtTagPill, 'Launch offer'), findsNothing);
      expect(tester.widget<TtPlanGroup>(find.byType(TtPlanGroup)).busy, isTrue);

      // Play cannot be reached.
      h.billing.productsStatus = BillingStatus.error;
      h.billing.release();
      await settlePlans(tester);
      expect(find.text("Couldn't reach Google Play"), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      expect(find.byType(TtPlanCard), findsNothing);
      expect(subscribeOf(tester).label, 'Subscribe');
      expect(subscribeOf(tester).onPressed, isNull);

      // Try again: loading, then the plans.
      h.billing.productsStatus = BillingStatus.ok;
      h.billing.hold();
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(find.byType(TtPlanCardSkeleton), findsNWidgets(2));
      expect(find.text("Couldn't reach Google Play"), findsNothing);
      h.billing.release();
      await settlePlans(tester);
      expect(find.byType(TtPlanCard), findsNWidgets(2));
      expect(
        subscribeOf(tester).label,
        'Subscribe for ₹899 for the first year',
      );
    });

    testApp('Play answers ok with no usable product: the error banner', (
      tester,
    ) async {
      h.billing.productList = const [];
      await pumpPlans(tester, h);
      expect(find.text("Couldn't reach Google Play"), findsOneWidget);
      expect(subscribeOf(tester).onPressed, isNull);
    });
  });

  group('buying', () {
    testApp("Subscribe: Opening Google Play…, then You're subscribed with Next "
        'payment on 12 Oct 2027; Done returns, unlocked', (tester) async {
      final container = await pumpPlansOverOpener(tester, h, real: true);
      sellOn(h);
      h.billing.hold();
      await tester.tap(subscribeButton);
      await tester.pump();

      expect(find.text('Opening Google Play…'), findsOneWidget);
      expect(subscribeOf(tester).busy, isTrue);
      expect(find.byType(TtPlanCard), findsNWidgets(2));
      // The cards are off while Play has the purchase sheet.
      expect(tester.widget<TtPlanCard>(planCard('Monthly')).onTap, isNull);

      h.billing.release();
      await settlePlans(tester);
      expect(h.billing.bought, [(PlanProduct.yearly, 'launch')]);
      expect(find.text("You're subscribed"), findsOneWidget);
      expect(
        find.text(
          'Yearly plan: ₹899 for your first year, then ₹1,199 a year. Next '
          'payment on 12 Oct 2027. You can cancel anytime in Google Play.',
        ),
        findsOneWidget,
      );
      expect(find.text('Thanks for supporting TakeTray.'), findsOneWidget);
      expect(entitlementIn(container).state, PlanState.active);

      await tester.tap(find.text('Done'));
      await settlePlans(tester);
      expect(find.byType(PlansScreen), findsNothing);
      expect(find.text(plansOpener), findsOneWidget);
      expect(entitlementIn(container).state, PlanState.active);
      expect(entitlementIn(container).unlocks, isTrue);
    });

    testApp('Subscribe monthly with its offer: the dialog says its 12-month '
        'terms and next month', (tester) async {
      await pumpPlans(tester, h);
      await tester.tap(planCard('Monthly'));
      await tester.pumpAndSettle();
      sellOn(h);
      await tester.tap(subscribeButton);
      await settlePlans(tester);
      expect(
        find.text(
          'Monthly plan: ₹129 a month for your first 12 months, then ₹149 a '
          'month. Next payment on 12 Nov 2026. You can cancel anytime in '
          'Google Play.',
        ),
        findsOneWidget,
      );
      // Done with nothing under Plans goes to Reels.
      await tester.tap(find.text('Done'));
      await settlePlans(tester);
      expect(find.text(reelsRouteMarker), findsOneWidget);
    });

    testApp('cancelled in Play: back to Plans, no message', (tester) async {
      for (final answer in const [
        PlayPurchases(status: BillingStatus.userCancelled, purchases: []),
        // ok with nothing in it: nothing was bought.
        PlayPurchases(status: BillingStatus.ok, purchases: []),
      ]) {
        h.billing.onBuy = (_, _) => answer;
        await pumpPlans(tester, h);
        await tester.tap(subscribeButton);
        await settlePlans(tester);

        expect(find.byType(PlansScreen), findsOneWidget);
        expect(find.byType(TtBanner), findsNothing, reason: '$answer');
        expect(find.byType(SnackBar), findsNothing, reason: '$answer');
        expect(find.text("You're subscribed"), findsNothing);
        expect(
          subscribeOf(tester).label,
          'Subscribe for ₹899 for the first year',
        );
        expect(subscribeOf(tester).onPressed, isNotNull);
      }
    });

    testApp("failed: Couldn't finish the purchase / You weren't charged", (
      tester,
    ) async {
      for (final status in const [
        BillingStatus.error,
        BillingStatus.unavailable,
        BillingStatus.busy,
      ]) {
        h.billing.onBuy = (_, _) =>
            PlayPurchases(status: status, purchases: const []);
        await pumpPlans(tester, h);
        await tester.tap(subscribeButton);
        await settlePlans(tester);

        expect(
          find.text("Couldn't finish the purchase"),
          findsOneWidget,
          reason: status.name,
        );
        expect(find.text("You weren't charged. Try again."), findsOneWidget);
        expect(find.text("You're subscribed"), findsNothing);
        // The banner is under the title, above Choose a plan.
        expect(
          tester.getTopLeft(find.text("Couldn't finish the purchase")).dy,
          lessThan(tester.getTopLeft(find.text('Choose a plan')).dy),
        );
        expect(subscribeOf(tester).onPressed, isNotNull);

        // A new try clears the banner while Play has the sheet.
        h.billing.onBuy = (_, _) => const PlayPurchases(
          status: BillingStatus.userCancelled,
          purchases: [],
        );
        await tester.tap(subscribeButton);
        await settlePlans(tester);
        expect(find.text("Couldn't finish the purchase"), findsNothing);
      }
    });

    testApp('pending: the callout, Subscribe off, the entitlement pending', (
      tester,
    ) async {
      final container = await pumpPlans(tester, h, real: true);
      sellOn(h, pending: true);
      await tester.tap(subscribeButton);
      await settlePlans(tester);

      expect(entitlementIn(container).state, PlanState.pending);
      expect(find.text("You're subscribed"), findsNothing);
      expect(find.byType(TtCallout), findsOneWidget);
      expect(find.text('Payment pending'), findsOneWidget);
      expect(
        find.text(
          'Google Play is confirming your payment. TakeTray unlocks as soon as '
          "it's done; you don't need to keep this screen open.",
        ),
        findsOneWidget,
      );
      expect(subscribeOf(tester).label, 'Subscribe');
      expect(subscribeOf(tester).onPressed, isNull);
      // Still inside the free week: no Continue read-only.
      expect(find.text('Continue read-only'), findsNothing);
    });

    testApp('already owned: checks Play; active closes with the snack', (
      tester,
    ) async {
      h.billing.onBuy = (_, _) => const PlayPurchases(
        status: BillingStatus.alreadyOwned,
        purchases: [],
      );
      h.billing.owned = [boughtOn12Oct(PlanProduct.yearly)];
      await pumpPlansOverOpener(tester, h);
      final asked = h.billing.purchasesAsked;
      await tester.tap(subscribeButton);
      await settlePlans(tester);

      expect(h.billing.purchasesAsked, asked + 1);
      expect(find.byType(PlansScreen), findsNothing);
      expect(find.text(plansOpener), findsOneWidget);
      expect(find.text('Your subscription is active'), findsOneWidget);
      expect(find.text("You're subscribed"), findsNothing);
    });

    testApp("already owned but Play then shows no plan: Couldn't finish "
        '(R15-22)', (tester) async {
      h.billing.onBuy = (_, _) => const PlayPurchases(
        status: BillingStatus.alreadyOwned,
        purchases: [],
      );
      await pumpPlans(tester, h);
      await tester.tap(subscribeButton);
      await settlePlans(tester);

      expect(find.byType(PlansScreen), findsOneWidget);
      expect(find.text("Couldn't finish the purchase"), findsOneWidget);
      expect(find.text('Your subscription is active'), findsNothing);
    });

    testApp('Subscribe twice fast: one buy', (tester) async {
      await pumpPlans(tester, h);
      sellOn(h);
      h.billing.hold();
      await tester.tap(subscribeButton);
      await tester.tap(subscribeButton, warnIfMissed: false);
      await tester.pump();
      await tester.tap(subscribeButton, warnIfMissed: false);
      h.billing.release();
      await settlePlans(tester);

      expect(h.billing.bought, hasLength(1));
      expect(find.text("You're subscribed"), findsOneWidget);
    });

    testApp('Back during Opening Google Play: Plans closes, the late purchase '
        'still unlocks', (tester) async {
      final container = await pumpPlansOverOpener(tester, h, real: true);
      sellOn(h);
      h.billing.hold();
      await tester.tap(subscribeButton);
      await tester.pump();
      expect(find.text('Opening Google Play…'), findsOneWidget);

      // Android's Back.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PlansScreen), findsNothing);
      expect(find.text(plansOpener), findsOneWidget);
      expect(entitlementIn(container).state, PlanState.trial);

      h.billing.release();
      await settlePlans(tester);
      expect(h.billing.bought, hasLength(1));
      expect(entitlementIn(container).state, PlanState.active);
      expect(entitlementIn(container).product, PlanProduct.yearly);
      // Plans is gone, so there is no dialog.
      expect(find.text("You're subscribed"), findsNothing);
    });

    testApp('Close during Opening Google Play: Plans closes, the late '
        'purchase still unlocks', (tester) async {
      final container = await pumpPlans(tester, h, real: true);
      sellOn(h);
      h.billing.hold();
      await tester.tap(subscribeButton);
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(find.text(reelsRouteMarker), findsOneWidget);

      h.billing.release();
      await settlePlans(tester);
      expect(entitlementIn(container).state, PlanState.active);
    });

    testApp('the logs say from, phase, pick and outcome, never a price', (
      tester,
    ) async {
      final records = <LogRecord>[];
      final sub = Logger.root.onRecord.listen(records.add);
      addTearDown(sub.cancel);
      final old = Logger.root.level;
      Logger.root.level = Level.ALL;
      addTearDown(() => Logger.root.level = old);

      await pumpPlans(tester, h, from: PlansFrom.locked);
      await tester.tap(planCard('Monthly'));
      await tester.pumpAndSettle();
      sellOn(h);
      await tester.tap(subscribeButton);
      await settlePlans(tester);

      final lines = [
        for (final r in records)
          if (r.loggerName == 'plans') r.message,
      ];
      expect(lines.any((l) => l.contains('locked')), isTrue, reason: '$lines');
      expect(lines.any((l) => l.contains('ready')), isTrue, reason: '$lines');
      expect(lines.any((l) => l.contains('monthly')), isTrue, reason: '$lines');
      expect(
        lines.any((l) => l.contains('subscribed')),
        isTrue,
        reason: '$lines',
      );
      final all = [for (final r in records) r.message].join('\n');
      for (final secret in const ['₹', '129', '149', '899', '1,199', 'INR']) {
        expect(all, isNot(contains(secret)), reason: secret);
      }
    });
  });

  group('after the week', () {
    testApp('after the week: Your free week has ended, Continue read-only '
        'pops; lapsed: Your plan has ended', (tester) async {
      await pumpPlansOverOpener(
        tester,
        h,
        from: PlansFrom.ended,
        entitlement: fixedEntitlement(PlanState.ended),
      );
      expect(find.text('Your free week has ended'), findsOneWidget);
      const ended =
          'Your reels and clips are safe. Subscribe to keep tagging new clips '
          'and sending reels to your editor.';
      expect(find.text(ended), findsOneWidget);
      expect(find.textContaining('Free until'), findsNothing);
      await tester.ensureVisible(find.text('Continue read-only'));
      await tester.tap(find.text('Continue read-only'));
      await settlePlans(tester);
      expect(find.byType(PlansScreen), findsNothing);
      expect(find.text(plansOpener), findsOneWidget);

      await pumpPlans(
        tester,
        h,
        entitlement: fixedEntitlement(PlanState.lapsed),
      );
      expect(find.text('Your plan has ended'), findsOneWidget);
      expect(find.text(ended), findsOneWidget);
      expect(find.text('Continue read-only'), findsOneWidget);
      // With nothing under Plans it goes to Reels.
      await tester.tap(find.text('Continue read-only'));
      await settlePlans(tester);
      expect(find.text(reelsRouteMarker), findsOneWidget);
    });

    testApp('pending after the week: the ended title, the callout, Subscribe '
        'off, Continue read-only shown', (tester) async {
      await pumpPlans(tester, h, entitlement: afterTheWeek(PlanState.pending));
      expect(find.text('Your free week has ended'), findsOneWidget);
      expect(find.byType(TtCallout), findsOneWidget);
      expect(find.text('Payment pending'), findsOneWidget);
      expect(subscribeOf(tester).label, 'Subscribe');
      expect(subscribeOf(tester).onPressed, isNull);
      expect(find.text('Continue read-only'), findsOneWidget);
    });
  });

  group('large text and narrow phones', () {
    testApp('at 1.5x the bar scrolls with the page; at 2x nothing clips', (
      tester,
    ) async {
      final inScroll = find.descendant(
        of: find.byType(Scrollable),
        matching: subscribeButton,
      );
      await pumpPlans(tester, h, textScale: 1.4);
      expect(subscribeButton, findsOneWidget);
      expect(inScroll, findsNothing, reason: 'below 1.5x the bar is fixed');

      await pumpPlans(tester, h, textScale: 1.5);
      expect(inScroll, findsOneWidget, reason: 'at 1.5x it scrolls');

      await pumpPlans(
        tester,
        h,
        textScale: 2,
        entitlement: fixedEntitlement(PlanState.ended),
      );
      expect(tester.takeException(), isNull);
      final list = find.byType(Scrollable).first;
      for (final text in [
        'Your free week has ended',
        'Choose a plan',
        'Yearly',
        'Monthly',
        'Your subscription includes',
        'Restore purchase',
        'Continue read-only',
      ]) {
        await tester.scrollUntilVisible(find.text(text), 200, scrollable: list);
        final rect = tester.getRect(find.text(text));
        expect(rect.left, greaterThanOrEqualTo(0), reason: text);
        expect(rect.right, lessThanOrEqualTo(360), reason: text);
      }
      await tester.scrollUntilVisible(subscribeButton, 200, scrollable: list);
      final button = tester.getRect(subscribeButton);
      expect(button.left, greaterThanOrEqualTo(0));
      expect(button.right, lessThanOrEqualTo(360));
      expect(tester.takeException(), isNull);
    });

    testApp('meets the accessibility guidelines, light and dark', (
      tester,
    ) async {
      for (final brightness in Brightness.values) {
        await pumpPlans(
          tester,
          h,
          brightness: brightness,
          entitlement: fixedEntitlement(PlanState.ended),
          size: const Size(360, 1600),
        );
        await expectTtAccessible(tester);
      }
    });
  });

  group('links, Close and the route', () {
    testApp('Terms and Privacy open their pages; Close with nothing under '
        'goes to Reels', (tester) async {
      await pumpPlans(tester, h);
      await tester.ensureVisible(find.text('Terms'));
      await tester.tap(find.text('Terms'));
      await tester.pumpAndSettle();
      expect(find.text(termsRouteMarker), findsOneWidget);
      routerOf(tester).pop();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Privacy'));
      await tester.tap(find.text('Privacy'));
      await tester.pumpAndSettle();
      expect(find.text(privacyRouteMarker), findsOneWidget);
      routerOf(tester).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(find.text(reelsRouteMarker), findsOneWidget);
    });

    testApp("Android's Back with nothing under Plans goes to Reels", (
      tester,
    ) async {
      await pumpPlans(tester, h);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(reelsRouteMarker), findsOneWidget);
    });

    testApp('Close with something under returns to it', (tester) async {
      await pumpPlansOverOpener(tester, h);
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(find.text(plansOpener), findsOneWidget);
      expect(find.byType(PlansScreen), findsNothing);
    });

    testApp('the route: /plans?from=…; an unknown or missing from is '
        'settings', (tester) async {
      expect(Routes.plans, '/plans');
      expect(Routes.plansFromParameter, 'from');
      expect(Routes.plansFrom(PlansFrom.ended), '/plans?from=ended');
      expect(Routes.plansFrom(PlansFrom.reminder), '/plans?from=reminder');

      await pumpPlansOverOpener(tester, h, from: PlansFrom.reminder);
      PlansFrom shown() =>
          tester.widget<PlansScreen>(find.byType(PlansScreen)).from;
      expect(shown(), PlansFrom.reminder);
      for (final (location, from) in [
        ('/plans?from=locked', PlansFrom.locked),
        ('/plans?from=nonsense', PlansFrom.settings),
        ('/plans', PlansFrom.settings),
      ]) {
        routerOf(tester).go(location);
        await settlePlans(tester);
        expect(shown(), from, reason: location);
      }
    });
  });
}

/// The launch products' shape with other amounts (micros) in [currency].
List<PlayProduct> _pricedProducts({
  required String currency,
  required int monthlyOffer,
  required int monthly,
  required int yearlyOffer,
  required int yearly,
}) {
  PricePhase phase(int micros, String period, {int cycles = 0}) => PricePhase(
    priceMicros: micros,
    currency: currency,
    period: period,
    cycles: cycles,
    recurrence: cycles == 0 ? Recurrence.infinite : Recurrence.finite,
  );
  PlayProduct product(
    PlanProduct plan,
    String period,
    int offer,
    int base,
    int cycles,
  ) => PlayProduct(
    product: plan,
    offers: [
      PlayOffer(
        basePlanId: plan.name,
        offerId: 'launch',
        phases: [
          phase(offer, period, cycles: cycles),
          phase(base, period),
        ],
      ),
      PlayOffer(
        basePlanId: plan.name,
        offerId: null,
        phases: [phase(base, period)],
      ),
    ],
  );
  return [
    product(PlanProduct.monthly, 'P1M', monthlyOffer, monthly, 12),
    product(PlanProduct.yearly, 'P1Y', yearlyOffer, yearly, 1),
  ];
}
