import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/subscription_screen.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/accessibility.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'plans_support.dart';
import 'subscription_support.dart';

const String _trialNote =
    'No card needed. Choose a plan any time before it ends to keep tagging.';
const String _endedNote =
    'You can still watch your clips, open your reels and export a backup. '
    'Subscribe to keep tagging and sending reels.';
const String _cancelledLine =
    'You cancelled. Everything keeps working until the end of the time you '
    'paid for; Google Play shows the date.';
const String _lapsedLine =
    'TakeTray is read-only. If a payment failed, fixing it in Google Play '
    'brings your plan back.';
const String _pendingLine =
    'Google Play is confirming your payment for the yearly plan. '
    "TakeTray unlocks as soon as it's done.";

/// An entitlement controller that never answers.
class _Unknown extends EntitlementController {
  @override
  Future<Entitlement> build() => Completer<Entitlement>().future;
}

final Override _unknown = entitlementControllerProvider.overrideWith(
  _Unknown.new,
);

/// Settings › Subscription (hub 44, D-236): the page in every state, its
/// Purchases group and the links to Google Play.
void main() {
  late VmHarness h;
  setUp(() => h = VmHarness(now: plansNow));

  Finder button(String label) => find.byWidgetPredicate(
    (w) => w is TtButton && w.label == label,
    description: 'a button "$label"',
  );

  Finder row(String title) =>
      find.ancestor(of: find.text(title), matching: find.byType(TtListRow));

  group('playSubscriptionsLink (R15-23)', () {
    test('a plan: the sku and the release package', () {
      expect(
        playSubscriptionsLink(product: PlanProduct.yearly).toString(),
        playPage('taketray_yearly'),
      );
      expect(
        playSubscriptionsLink(product: PlanProduct.monthly).toString(),
        playPage('taketray_monthly'),
      );
    });

    test('no plan: the plain subscriptions page, no sku and no package', () {
      final link = playSubscriptionsLink();
      expect(link.toString(), playPageNoPlan);
      expect(link.queryParameters, isEmpty);
    });

    test('the package is the release app, whatever the build', () {
      final link = playSubscriptionsLink(product: PlanProduct.yearly);
      expect(link.queryParameters, {
        'sku': 'taketray_yearly',
        'package': 'app.taketray',
      });
      expect(link.scheme, 'https');
      expect(link.host, 'play.google.com');
    });
  });

  group('the card per state', () {
    // The text of the card, then how many buttons the card has.
    final expected =
        <
          String,
          ({
            List<String> shown,
            List<String> buttons,
            bool playRow,
            String icon,
          })
        >{
          'trial': (
            shown: [
              'Free week',
              '4 days left · free until Tue 13 Oct',
              _trialNote,
            ],
            buttons: ['See plans'],
            playRow: true,
            icon: 'hourglass_top',
          ),
          'ended': (
            shown: [
              'Read-only',
              'Your free week ended on Thu 8 Oct.',
              _endedNote,
            ],
            buttons: ['See plans'],
            playRow: true,
            icon: 'lock',
          ),
          'yearly': (
            shown: [
              'Yearly plan',
              'Renews automatically · cancel anytime',
              'Google Play shows your price and the next payment date.',
            ],
            buttons: ['Manage in Google Play'],
            playRow: false,
            icon: 'workspace_premium',
          ),
          'monthly': (
            shown: [
              'Monthly plan',
              'Renews automatically · cancel anytime',
              'Google Play shows your price and the next payment date.',
            ],
            buttons: ['Manage in Google Play'],
            playRow: false,
            icon: 'workspace_premium',
          ),
          'cancelled': (
            shown: ["Monthly plan · won't renew", _cancelledLine],
            buttons: ['Keep my plan'],
            playRow: false,
            icon: 'event_busy',
          ),
          'lapsed': (
            shown: ['Your plan has ended', _lapsedLine],
            buttons: ['See plans', 'Fix in Google Play'],
            playRow: false,
            icon: 'lock',
          ),
          'pending': (
            shown: ['Payment pending', _pendingLine],
            buttons: <String>[],
            playRow: true,
            icon: 'hourglass_top',
          ),
        };

    // Every card text and button there is, so each state can say what it
    // does not show.
    const everyButton = [
      'See plans',
      'Manage in Google Play',
      'Keep my plan',
      'Fix in Google Play',
    ];
    const everyText = [
      'Free week',
      'Read-only',
      'Yearly plan',
      'Monthly plan',
      "Monthly plan · won't renew",
      'Your plan has ended',
      'Payment pending',
      _trialNote,
      'Renews automatically · cancel anytime',
    ];

    for (final entry in expected.entries) {
      testApp('${entry.key}: its card and buttons, and nothing else', (
        tester,
      ) async {
        await pumpSubscription(
          tester,
          h,
          entitlement: subscriptionStates[entry.key],
        );
        final want = entry.value;

        for (final text in want.shown) {
          expect(find.text(text), findsOneWidget, reason: text);
        }
        for (final text in everyText) {
          if (!want.shown.contains(text)) {
            expect(find.text(text), findsNothing, reason: 'not "$text"');
          }
        }
        // Exactly these buttons, in the card.
        for (final label in everyButton) {
          expect(
            button(label),
            want.buttons.contains(label) ? findsOneWidget : findsNothing,
            reason: label,
          );
        }
        expect(
          find.byType(TtButton),
          findsNWidgets(want.buttons.length),
          reason: 'no other button',
        );
        expect(
          find.byIcon(switch (want.icon) {
            'hourglass_top' => Symbols.hourglass_top_rounded,
            'lock' => Symbols.lock_rounded,
            'workspace_premium' => Symbols.workspace_premium_rounded,
            _ => Symbols.event_busy_rounded,
          }),
          findsOneWidget,
          reason: 'the icon of ${entry.key}',
        );
        // The page's name and the Purchases group are always there.
        expect(find.text('Subscription'), findsOneWidget);
        expect(row('Restore purchase'), findsOneWidget);
        expect(
          find.text('Already subscribed on this Google account?'),
          findsOneWidget,
        );
        expect(row('Terms'), findsOneWidget);
        expect(row('Privacy'), findsOneWidget);
        expect(
          find.text(
            'Cancel any time in Google Play. You keep everything until the '
            'end of the time you paid for, and your reels and clips are never '
            'deleted.',
          ),
          findsOneWidget,
        );
        expect(
          row('Google Play subscriptions'),
          want.playRow ? findsOneWidget : findsNothing,
          reason: 'the Google Play row only without a plan',
        );
        expect(tester.takeException(), isNull);
      });
    }

    testApp('before the entitlement is known: no card and no Play row, the '
        'rest is there', (tester) async {
      await pumpScreen(
        tester,
        const SubscriptionScreen(),
        overrides: [...h.overrides, _unknown],
        realEntitlement: true,
      );
      await settlePlans(tester);

      expect(find.byType(TtButton), findsNothing);
      expect(find.text('Free week'), findsNothing);
      expect(find.text('Read-only'), findsNothing);
      expect(row('Google Play subscriptions'), findsNothing);
      expect(row('Restore purchase'), findsOneWidget);
      expect(row('Terms'), findsOneWidget);
      expect(row('Privacy'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testApp('read-only but Google Play has not answered: no card yet, as the '
      'banners wait (M3, R15-27)', (tester) async {
    await pumpSubscription(
      tester,
      h,
      entitlement: fixedEntitlement(PlanState.ended, confirmed: false),
    );

    expect(find.text('Read-only'), findsNothing);
    expect(find.byType(TtButton), findsNothing);
    expect(row('Restore purchase'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('the free week card', () {
    testApp('the day bar says the day and the days left', (tester) async {
      await pumpSubscription(tester, h, entitlement: trialDay4);

      final bar = tester.widget<TtDayBar>(find.byType(TtDayBar));
      expect(bar.day, 4);
      expect(bar.of, 7);
      expect(bar.semanticsLabel, 'Day 4 of 7 · 4 days left');
      expect(
        tester.getSemantics(find.byType(TtDayBar)),
        matchesSemantics(label: 'Day 4 of 7 · 4 days left', isImage: true),
      );
    });

    for (final (entitlement, day, left, bar) in [
      (
        fixedEntitlement(PlanState.trial),
        1,
        '7 days left',
        'Day 1 of 7 · 7 days left',
      ),
      (
        fixedEntitlement(PlanState.trial, day: 6),
        6,
        '2 days left',
        'Day 6 of 7 · 2 days left',
      ),
      (
        fixedEntitlement(PlanState.trial, day: 7),
        7,
        'Ends tomorrow',
        'Day 7 of 7 · ends tomorrow',
      ),
      // The last morning: still day 7, and the week ends today.
      (trialEndsToday(), 7, 'Ends today', 'Day 7 of 7 · ends today'),
    ]) {
      testApp('day $day: "$left"', (tester) async {
        await pumpSubscription(tester, h, entitlement: entitlement);

        expect(find.textContaining('$left · free until'), findsOneWidget);
        final dayBar = tester.widget<TtDayBar>(find.byType(TtDayBar));
        expect(dayBar.day, day);
        expect(dayBar.semanticsLabel, bar);
      });
    }

    testApp('the days follow the local day: the next day says one fewer', (
      tester,
    ) async {
      final days = StreamController<DateTime>();
      addTearDown(days.close);
      await pumpScreen(
        tester,
        const SubscriptionScreen(),
        overrides: h.overrides,
        entitlement: trialDay4,
        localDay: days.stream,
      );
      // Local dates counted back from the last day, in any time zone.
      final end = trialDay4.freeWeek.endsAt.toLocal();
      DateTime daysBeforeEnd(int n) =>
          DateTime(end.year, end.month, end.day - n);
      days.add(daysBeforeEnd(4));
      await settlePlans(tester);
      expect(find.textContaining('4 days left · free until'), findsOneWidget);

      days.add(daysBeforeEnd(3));
      await settlePlans(tester);
      expect(find.textContaining('3 days left · free until'), findsOneWidget);
      expect(tester.widget<TtDayBar>(find.byType(TtDayBar)).day, 5);
    });
  });

  group('the plan on the card', () {
    testApp('a pending monthly plan says monthly', (tester) async {
      await pumpSubscription(
        tester,
        h,
        entitlement: fixedEntitlement(PlanState.pending),
      );
      expect(
        find.textContaining('payment for the monthly plan.'),
        findsOneWidget,
      );
    });

    testApp('See plans opens Plans from Settings', (tester) async {
      await pumpSubscription(tester, h, entitlement: trialDay4);
      await tester.tap(button('See plans'));
      await settlePlans(tester);
      expect(find.text(plansRouteMarker('settings')), findsOneWidget);
    });

    testApp('lapsed: See plans opens Plans from Settings too', (tester) async {
      await pumpSubscription(
        tester,
        h,
        entitlement: fixedEntitlement(PlanState.lapsed),
      );
      await tester.tap(button('See plans'));
      await settlePlans(tester);
      expect(find.text(plansRouteMarker('settings')), findsOneWidget);
      expect(h.links.opened, isEmpty);
    });
  });

  group('Google Play links', () {
    testApp('Manage in Google Play opens the page for the yearly plan', (
      tester,
    ) async {
      await pumpSubscription(
        tester,
        h,
        entitlement: subscriptionStates['yearly'],
      );
      await tester.tap(button('Manage in Google Play'));
      await settlePlans(tester);
      const link =
          'https://play.google.com/store/account/subscriptions'
          '?sku=taketray_yearly&package=app.taketray';
      expect(h.links.opened, [link]);
      expect(find.text("Couldn't open Google Play"), findsNothing);
    });

    testApp('Manage in Google Play names the monthly plan', (tester) async {
      await pumpSubscription(
        tester,
        h,
        entitlement: subscriptionStates['monthly'],
      );
      await tester.tap(button('Manage in Google Play'));
      await settlePlans(tester);
      expect(h.links.opened, [playPage('taketray_monthly')]);
    });

    testApp('Keep my plan opens the page for the cancelled plan', (
      tester,
    ) async {
      await pumpSubscription(
        tester,
        h,
        entitlement: fixedEntitlement(
          PlanState.cancelled,
          product: PlanProduct.yearly,
        ),
      );
      await tester.tap(button('Keep my plan'));
      await settlePlans(tester);
      expect(h.links.opened, [playPage('taketray_yearly')]);
    });

    testApp('Fix in Google Play: a lapsed plan has no sku, so none is sent', (
      tester,
    ) async {
      await pumpSubscription(
        tester,
        h,
        entitlement: fixedEntitlement(PlanState.lapsed),
      );
      await tester.tap(button('Fix in Google Play'));
      await settlePlans(tester);
      expect(h.links.opened, [playPageNoPlan]);
    });

    testApp('Google Play subscriptions opens the page without a sku', (
      tester,
    ) async {
      await pumpSubscription(tester, h, entitlement: trialDay4);
      await tester.tap(row('Google Play subscriptions'));
      await settlePlans(tester);
      expect(h.links.opened, [playPageNoPlan]);
      expect(find.text('Payments, plans and cancelling'), findsOneWidget);
    });

    for (final key in ['yearly', 'monthly', 'cancelled', 'lapsed']) {
      testApp('Google Play subscriptions is absent with a plan: $key', (
        tester,
      ) async {
        await pumpSubscription(tester, h, entitlement: subscriptionStates[key]);
        expect(find.text('Google Play subscriptions'), findsNothing);
        expect(find.text('Payments, plans and cancelling'), findsNothing);
      });
    }

    testApp("openLink false: Couldn't open Google Play, for every opener", (
      tester,
    ) async {
      h.links.answer = false;
      await pumpSubscription(
        tester,
        h,
        entitlement: subscriptionStates['yearly'],
      );
      await tester.tap(button('Manage in Google Play'));
      await settlePlans(tester);
      expect(find.text("Couldn't open Google Play"), findsOneWidget);
      expect(h.links.opened, hasLength(1));
    });

    testApp('openLink false from the Google Play row: the same snack', (
      tester,
    ) async {
      h.links.answer = false;
      await pumpSubscription(tester, h, entitlement: trialDay4);
      await tester.tap(row('Google Play subscriptions'));
      await settlePlans(tester);
      expect(find.text("Couldn't open Google Play"), findsOneWidget);
    });

    testApp('a link that opened shows no snack', (tester) async {
      await pumpSubscription(
        tester,
        h,
        entitlement: fixedEntitlement(PlanState.cancelled),
      );
      await tester.tap(button('Keep my plan'));
      await settlePlans(tester);
      expect(find.text("Couldn't open Google Play"), findsNothing);
    });
  });

  group('Purchases', () {
    Future<void> tapRestore(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Restore purchase'));
      await tester.pump();
      await tester.tap(find.text('Restore purchase'));
    }

    testApp('Restore with a plan: Checking, then Your subscription is active, '
        'and the card follows', (tester) async {
      final container = await pumpSubscription(tester, h, real: true);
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
      expect(entitlementIn(container).state, PlanState.active);
      // The page now shows the plan.
      expect(find.text('Yearly plan'), findsOneWidget);
      expect(find.text('Free week'), findsNothing);
      expect(find.text('Google Play subscriptions'), findsNothing);
    });

    testApp('Restore with none: the No subscription found dialog, OK closes', (
      tester,
    ) async {
      await pumpSubscription(tester, h);
      await tapRestore(tester);
      await settlePlans(tester);

      expect(find.text('No subscription found'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await settlePlans(tester);
      expect(find.text('No subscription found'), findsNothing);
      expect(find.byType(SubscriptionScreen), findsOneWidget);
    });

    testApp('Restore when Play cannot be reached: the failed snack', (
      tester,
    ) async {
      h.billing.purchasesStatus = BillingStatus.error;
      await pumpSubscription(tester, h);
      await tapRestore(tester);
      await settlePlans(tester);
      expect(
        find.text("Couldn't reach Google Play. Try again."),
        findsOneWidget,
      );
    });

    testApp('the Terms row opens Terms and the Privacy row opens Privacy', (
      tester,
    ) async {
      await pumpSubscription(tester, h);
      await tester.ensureVisible(find.text('Terms'));
      await tester.pump();
      await tester.tap(find.text('Terms'));
      await settlePlans(tester);
      expect(find.text(termsRouteMarker), findsOneWidget);

      routerOf(tester).pop();
      await settlePlans(tester);
      await tester.ensureVisible(find.text('Privacy'));
      await tester.pump();
      await tester.tap(find.text('Privacy'));
      await settlePlans(tester);
      expect(find.text(privacyRouteMarker), findsOneWidget);
    });

    testApp('Back with nothing under the page goes to Settings', (
      tester,
    ) async {
      await pumpSubscription(tester, h);
      await tester.tap(find.bySemanticsLabel('Back'));
      await settlePlans(tester);
      expect(find.text(settingsRouteMarker), findsOneWidget);
    });
  });

  group('layout', () {
    for (final key in subscriptionStates.keys) {
      for (final (scale, brightness) in [
        (1.0, Brightness.light),
        (1.0, Brightness.dark),
        (2.0, Brightness.light),
        (2.0, Brightness.dark),
      ]) {
        testApp('$key is accessible at ${scale}x, ${brightness.name}', (
          tester,
        ) async {
          await pumpSubscription(
            tester,
            h,
            entitlement: subscriptionStates[key],
            textScale: scale,
            brightness: brightness,
            size: const Size(360, 1700),
          );
          await expectTtAccessible(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testApp("at 2x the card's buttons wrap and nothing clips", (tester) async {
      await pumpSubscription(
        tester,
        h,
        entitlement: fixedEntitlement(PlanState.lapsed),
        textScale: 2,
        size: const Size(360, 1700),
      );

      expect(tester.takeException(), isNull);
      final screen = tester.getRect(find.byType(SubscriptionScreen));
      final buttons = find.byType(TtButton);
      expect(buttons, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        final rect = tester.getRect(buttons.at(i));
        // Inside the card: its 16 dp margin and its 16 dp padding.
        expect(rect.left, greaterThanOrEqualTo(screen.left + 32));
        expect(rect.right, lessThanOrEqualTo(screen.right - 32));
      }
      // Two buttons that do not fit in a row wrap under each other.
      expect(
        tester.getTopLeft(buttons.at(1)).dy,
        greaterThan(tester.getBottomLeft(buttons.at(0)).dy - 1),
      );
      // The long label is whole: it wraps, it is not cut.
      expect(find.text('Fix in Google Play'), findsOneWidget);
      for (final b in tester.widgetList<TtButton>(find.byType(TtButton))) {
        expect(b.wrapLabel, isTrue);
      }
    });
  });
}
