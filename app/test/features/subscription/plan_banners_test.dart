import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/subscription/views/plan_banners.dart';
import 'package:taketray/features/tagging/view_models/to_tag_controller.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/clips.dart';
import '../../support/fake_billing_bridge.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'banner_support.dart';

/// The Reels banner on its own, over a page with a TakeTray theme.
class _Page extends StatelessWidget {
  const _Page(this.banner);

  final Widget banner;

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: ListView(children: [banner]));
}

/// To tag's list of clips, fixed.
class _Waiting extends ToTagController {
  _Waiting(this.count);

  final int count;

  @override
  Stream<List<Clip>> build() =>
      Stream.value([for (var i = 1; i <= count; i++) testClip(i)]);
}

/// The Reels banner in the week of 9 to 16 October 2026 (ends at 10:00 UTC
/// on the 16th), on the local day [day] (a Reels banner reads the local
/// calendar, R15-7).
Future<void> _reelsBanner(
  WidgetTester tester,
  DateTime day, {
  Stream<DateTime>? localDay,
  List<Override> overrides = const [],
}) => pumpScreen(
  tester,
  const _Page(ReelsPlanBanner()),
  overrides: overrides,
  entitlement: fixedEntitlement(PlanState.trial, at: momentsWeekStart),
  localDay: localDay ?? Stream.value(day),
);

/// 9 October 2026, 10:00 UTC: day 1 of the week the banner tests use.
final DateTime momentsWeekStart = DateTime.utc(2026, 10, 9, 10);

const String _tomorrow = 'Your free week ends tomorrow';
const String _today = 'Your free week ends today';
const String _offer =
    'Keep tagging from ₹129 a month with the launch offer. Your reels stay '
    'safe either way.';

Finder _banner(String title) => find.widgetWithText(TtBanner, title);

Finder get _anyBanner => find.byType(TtBanner);

void main() {
  group('the Reels banner in the free week', () {
    testApp('Reels on day 6: no banner; on day 7: Your free week ends '
        'tomorrow; the end morning: ends today', (tester) async {
      // Day 5 of 9-16 October is Tue 13? No: day 1 is Fri 9, so day 5 is
      // Tue 13 (3 days left), day 6 is Wed 14 (2 days left), day 7 is Thu 15
      // (1 day left) and the end morning is Fri 16 (0 days left).
      await _reelsBanner(tester, DateTime(2026, 10, 13));
      expect(_anyBanner, findsNothing, reason: 'day 5, 3 days left');

      await _reelsBanner(tester, DateTime(2026, 10, 14));
      expect(_anyBanner, findsNothing, reason: 'day 6, 2 days left');

      await _reelsBanner(tester, DateTime(2026, 10, 15));
      expect(_banner(_tomorrow), findsOneWidget, reason: 'day 7');

      await _reelsBanner(tester, DateTime(2026, 10, 16));
      expect(_banner(_today), findsOneWidget, reason: 'the end morning');
      expect(_banner(_tomorrow), findsNothing);
    });

    testApp('the banner says what Play says: the offer price, the regular '
        'price, or no price', (tester) async {
      Future<void> pump(void Function(FakeBillingBridge) plays) async {
        final h = VmHarness();
        plays(h.billing);
        await _reelsBanner(
          tester,
          DateTime(2026, 10, 15),
          overrides: h.overrides,
        );
      }

      await pump((_) {});
      expect(find.text(_offer), findsOneWidget);

      await pump((b) => b.productList = launchProducts(monthlyOffer: false));
      expect(
        find.text(
          'Keep tagging from ₹149 a month. Your reels stay safe either way.',
        ),
        findsOneWidget,
      );

      await pump((b) => b.productsStatus = BillingStatus.unavailable);
      expect(
        find.text(
          'Choose a plan to keep tagging. Your reels stay safe either way.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('₹'), findsNothing);
    });

    testApp('the banner appears at the local midnight of the day before '
        'without a restart', (tester) async {
      // Broadcast: a mutant that never listens must not hang the clean-up.
      final days = StreamController<DateTime>.broadcast();
      addTearDown(days.close);
      await _reelsBanner(tester, DateTime(2026, 10, 14), localDay: days.stream);
      days.add(DateTime(2026, 10, 14));
      await tester.pumpAndSettle();
      expect(_anyBanner, findsNothing, reason: '2 days left');

      // Midnight: Thursday 15 October is 1 day left.
      days.add(DateTime(2026, 10, 15));
      await tester.pumpAndSettle();
      expect(_banner(_tomorrow), findsOneWidget);

      // The end day's midnight: ends today.
      days.add(DateTime(2026, 10, 16));
      await tester.pumpAndSettle();
      expect(_banner(_today), findsOneWidget);
    });

    testApp('the banner tap opens Plans from banner', (tester) async {
      await _reelsBanner(tester, DateTime(2026, 10, 15));

      await tester.tap(_banner(_tomorrow));
      await tester.pumpAndSettle();

      expect(find.text(plansRouteMarker('banner')), findsOneWidget);
    });

    testApp('the banner is attention, with the hourglass and a chevron', (
      tester,
    ) async {
      await _reelsBanner(tester, DateTime(2026, 10, 15));

      final banner = tester.widget<TtBanner>(_anyBanner);
      expect(banner.kind, TtBannerKind.attention);
      expect(banner.icon, Symbols.hourglass_top_rounded);
      expect(banner.onTap, isNotNull);
      expect(banner.action, isNull);
    });

    testApp('Reels itself shows it above Shooting mode', (tester) async {
      await pumpReels(
        tester,
        entitlement: trialOnDay(7),
        localDay: Stream.value(DateTime(2026, 10, 12)),
      );

      expect(
        find.descendant(
          of: find.byType(ReelsScreen),
          matching: _banner(_tomorrow),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(_banner(_tomorrow)).dy,
        lessThan(tester.getTopLeft(find.text('Shooting mode')).dy),
      );
    });
  });

  group('the read-only banners', () {
    Finder region() => find.byWidgetPredicate(
      (w) => w is Semantics && w.container && w.properties.label == 'Read-only',
      description: 'the "Read-only" region',
    );

    testApp('Reels after the free week: the Read-only region with See '
        'plans', (tester) async {
      await pumpScreen(
        tester,
        const _Page(ReelsPlanBanner()),
        entitlement: fixedEntitlement(PlanState.ended),
      );

      expect(region(), findsOneWidget);
      final banner = tester.widget<TtBanner>(_anyBanner);
      expect(banner.kind, TtBannerKind.info);
      expect(banner.icon, Symbols.lock_rounded);
      expect(banner.title, 'Read-only');
      expect(
        banner.body,
        'Your free week has ended. Subscribe to keep tagging.',
      );
      expect(find.widgetWithText(TtButton, 'See plans'), findsOneWidget);
      final button = tester.widget<TtButton>(
        find.widgetWithText(TtButton, 'See plans'),
      );
      expect(button.kind, TtButtonKind.tonal);
      expect(button.size, TtButtonSize.small);

      await tester.tap(find.widgetWithText(TtButton, 'See plans'));
      await tester.pumpAndSettle();
      expect(find.text(plansRouteMarker('banner')), findsOneWidget);
    });

    testApp('Reels after a plan ended: its own words', (tester) async {
      await pumpScreen(
        tester,
        const _Page(ReelsPlanBanner()),
        entitlement: fixedEntitlement(PlanState.lapsed),
      );

      expect(find.text('Read-only'), findsOneWidget);
      expect(
        find.text('Your plan has ended. Subscribe again to keep tagging.'),
        findsOneWidget,
      );
      expect(region(), findsOneWidget);
    });

    testApp('Reels with a payment pending after the week: Payment pending, '
        'no button', (tester) async {
      await pumpScreen(
        tester,
        const _Page(ReelsPlanBanner()),
        entitlement: pendingAfterTheWeek(),
      );

      expect(find.text('Payment pending'), findsOneWidget);
      expect(
        find.text('Unlocks as soon as Google Play confirms it.'),
        findsOneWidget,
      );
      expect(find.byType(TtButton), findsNothing);
      expect(region(), findsOneWidget);
    });

    testApp('To tag locked with 3 waiting: 3 clips waiting; with 1: 1 clip '
        'waiting; with none: no banner', (tester) async {
      Future<void> pump(int count) => pumpScreen(
        tester,
        const _Page(ToTagPlanBanner()),
        overrides: [
          toTagControllerProvider.overrideWith(() => _Waiting(count)),
        ],
        entitlement: fixedEntitlement(PlanState.ended),
      );

      await pump(3);
      expect(find.text('3 clips waiting'), findsOneWidget);
      expect(
        find.text('Shooting mode keeps collecting. Subscribe to tag them.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TtButton, 'See plans'), findsOneWidget);
      expect(region(), findsOneWidget);
      expect(tester.widget<TtBanner>(_anyBanner).kind, TtBannerKind.info);

      await pump(1);
      expect(find.text('1 clip waiting'), findsOneWidget);

      await pump(0);
      expect(_anyBanner, findsNothing);
    });

    testApp('To tag itself shows it, above the clips', (tester) async {
      final h = VmHarness();
      await pumpToTag(
        tester,
        h,
        entitlement: fixedEntitlement(PlanState.ended),
      );

      expect(find.text('3 clips waiting'), findsOneWidget);
    });
  });

  group('no read-only banner before Google Play has answered (R15-27)', () {
    testApp('Reels and To tag: an unconfirmed read-only entitlement shows '
        'none; a confirmed one shows it', (tester) async {
      Future<void> pump(Entitlement entitlement) => pumpScreen(
        tester,
        const _Page(Column(children: [ReelsPlanBanner(), ToTagPlanBanner()])),
        overrides: [toTagControllerProvider.overrideWith(() => _Waiting(3))],
        entitlement: entitlement,
      );

      await pump(fixedEntitlement(PlanState.ended, confirmed: false));
      expect(_anyBanner, findsNothing);
      await pump(fixedEntitlement(PlanState.lapsed, confirmed: false));
      expect(_anyBanner, findsNothing);

      await pump(fixedEntitlement(PlanState.ended));
      expect(_anyBanner, findsNWidgets(2));
    });
  });

  group('a person who can tag sees no banner at all', () {
    final unlocked = <String, Entitlement>{
      'day 1': fixedEntitlement(PlanState.trial),
      'active': fixedEntitlement(PlanState.active),
      'cancelled': fixedEntitlement(PlanState.cancelled),
      // A payment pending inside the free week still unlocks (R15-4).
      'pending in the week': fixedEntitlement(PlanState.pending),
    };
    for (final MapEntry(key: name, value: entitlement) in unlocked.entries) {
      testApp('$name: Reels and To tag', (tester) async {
        await pumpScreen(
          tester,
          const _Page(Column(children: [ReelsPlanBanner(), ToTagPlanBanner()])),
          overrides: [toTagControllerProvider.overrideWith(() => _Waiting(3))],
          entitlement: entitlement,
          localDay: Stream.value(DateTime(2026, 10, 9)),
        );

        expect(_anyBanner, findsNothing);
      });
    }

    testApp('a subscriber on the last day of a week that is over for the '
        'clock: still no banner', (tester) async {
      // Active with a free week that ends tomorrow: the plan wins.
      await pumpScreen(
        tester,
        const _Page(ReelsPlanBanner()),
        entitlement: Entitlement(
          state: PlanState.active,
          product: PlanProduct.yearly,
          freeWeek: FreeWeek(momentsWeekStart),
          seenAt: momentsWeekStart,
          confirmed: true,
        ),
        localDay: Stream.value(DateTime(2026, 10, 15)),
      );

      expect(_anyBanner, findsNothing);
    });
  });
}
