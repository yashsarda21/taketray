import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/onboarding/view_models/onboarding_controller.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';
import 'package:taketray/features/subscription/views/free_week_sheet.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_billing_bridge.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/fixed_onboarding.dart';
import '../../support/pump_screen.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'moments_support.dart';

PlayPurchase _bought({bool pending = false}) => PlayPurchase(
  product: PlanProduct.monthly,
  pending: pending,
  autoRenewing: true,
  purchasedAt: momentsT0.subtract(const Duration(days: 1)),
);

void main() {
  group('the free-week sheet, after a tagging session', () {
    testApp('the first session that tags 2 clips: back on To tag, the sheet '
        'shows once', (tester) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();
      app.router.go(Routes.toTag);
      await app.frames();
      expect(find.byType(ToTagScreen), findsOneWidget);
      expect(app.sheet, findsNothing, reason: 'nothing before a session');

      await app.sessionTagging(2);

      expect(find.byType(ToTagScreen), findsOneWidget);
      expect(app.sheet, findsOneWidget);
      expect(find.text("You're on your free week"), findsOneWidget);
      // The flag is marked when the sheet closes, not when it shows.
      expect(await app.real(app.phone.freeWeekSheetShown), isFalse);

      await app.tapButton('Got it');
      expect(app.sheet, findsNothing);
      expect(app.plans, findsNothing);
      expect(await app.real(app.phone.freeWeekSheetShown), isTrue);
    });

    testApp('a session that tags nothing (only skips): no sheet', (
      tester,
    ) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();
      await app.openPlayer();
      await app.skipClip();
      await app.skipClip();
      await app.close();

      expect(find.byType(ReelsScreen), findsOneWidget);
      expect(app.sheet, findsNothing);
      expect(await app.real(app.phone.freeWeekSheetShown), isFalse);
    });

    testApp('tag then Undo back to 0: no sheet', (tester) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();
      await app.openPlayer();
      await app.tagInto('Goa');
      await tester.tap(find.text('Undo'));
      await app.frames();
      await app.close();

      expect(app.sheet, findsNothing);
    });

    testApp('See your reels from the done screen: the sheet shows on Reels', (
      tester,
    ) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(1);
      await app.pump();
      await app.openPlayer();
      await app.tagInto('Goa');
      expect(find.text('See your reels'), findsOneWidget);

      await tester.tap(find.text('See your reels'));
      await app.frames();

      expect(find.byType(ReelsScreen), findsOneWidget);
      expect(app.sheet, findsOneWidget);
    });

    testApp('a second session: no sheet again', (tester) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(4);
      await app.pump();
      await app.sessionTagging(1);
      expect(app.sheet, findsOneWidget);
      await app.tapButton('Got it');

      await app.sessionTagging(1);

      expect(app.sheet, findsNothing);
    });

    testApp('subscribed before the first session: no sheet', (tester) async {
      final app = MomentsApp(tester);
      app.h.billing.owned = [_bought()];
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();

      await app.sessionTagging(2);

      expect(app.sheet, findsNothing);
      expect(await app.real(app.phone.freeWeekSheetShown), isFalse);
    });

    testApp('the sheet waits while a dialog is open, then shows', (
      tester,
    ) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();
      // A dialog is open on Reels while the person tags (a prompt that
      // came meanwhile); the session ends with it still there.
      unawaited(
        showTtDialog<void>(
          tester.element(find.byType(ReelsScreen)),
          icon: Symbols.info_rounded,
          title: 'A dialog',
          body: 'Open while the player goes.',
          actions: [const TtDialogAction<void>(null, 'OK')],
        ),
      );
      await app.frames();
      await app.sessionTagging(1);
      expect(find.text('A dialog'), findsOneWidget);
      expect(app.sheet, findsNothing, reason: 'it waits for the dialog');

      await tester.tap(find.text('OK'));
      await app.frames();

      expect(find.text('A dialog'), findsNothing);
      expect(app.sheet, findsOneWidget);
    });

    testApp('See plans: the sheet closes, Plans opens from the offer, and '
        'the flag is marked', (tester) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();
      await app.sessionTagging(1);

      await app.tapButton('See plans');

      expect(app.sheet, findsNothing);
      expect(app.plansFrom, PlansFrom.offer);
      expect(await app.real(app.phone.freeWeekSheetShown), isTrue);
    });

    testApp('the sheet shows no matter how it is closed: a tap outside marks '
        'the flag', (tester) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();
      await app.sessionTagging(1);
      expect(app.sheet, findsOneWidget);

      await tester.tapAt(const Offset(180, 20));
      await app.frames();

      expect(app.sheet, findsNothing);
      expect(await app.real(app.phone.freeWeekSheetShown), isTrue);
    });

    testApp('a kill while the sheet is open: it shows after the next '
        'session that tags', (tester) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(4);
      await app.pump();
      await app.sessionTagging(1);
      expect(app.sheet, findsOneWidget);
      expect(await app.real(app.phone.freeWeekSheetShown), isFalse);

      // The app is killed with the sheet open, and starts again.
      await tester.pumpWidget(const SizedBox.shrink());
      await app.pump();
      app.router.go(Routes.toTag);
      await app.frames();
      expect(app.sheet, findsNothing, reason: 'no session yet');

      await app.sessionTagging(1);

      expect(app.sheet, findsOneWidget);
    });
  });

  testApp('the logs say which moment showed or waited, and nothing of a '
      'price, a date or a purchase (D-10)', (tester) async {
    final records = <LogRecord>[];
    Logger.root.level = Level.ALL;
    final sub = Logger.root.onRecord.listen(records.add);
    addTearDown(sub.cancel);
    final app = MomentsApp(tester);
    await app.newReel('Goa');
    await app.waiting(2);
    await app.pump();
    await app.sessionTagging(1);
    await app.tapButton('See plans');

    final lines = [
      for (final r in records)
        if (r.loggerName == 'subscriptionMoments' ||
            r.loggerName == 'freeWeekMoments')
          r.message,
    ];
    expect(lines, contains('The free-week sheet shows'));
    expect(lines, contains('The free-week sheet closed (plans)'));
    expect(lines, contains('A session that tagged ended'));
    final text = lines.join('\n');
    for (final leak in ['₹', '129', '149', 'Oct', 'taketray_', 'token']) {
      expect(text, isNot(contains(leak)), reason: leak);
    }
  });

  group('the moments wait for onboarding (D-136, D-237)', () {
    // Not onboarded; the practice guide's start card (a popup of its own)
    // is answered, so it does not hold the sheet back after setup.
    MomentsApp fresh(WidgetTester tester) => MomentsApp(
      tester,
      onboarding: () =>
          FixedOnboarding(done: false, introPlayed: true, homeTipSeen: true),
    );

    Future<void> finishOnboarding(MomentsApp app) async {
      await app.real(
        () =>
            app.container.read(onboardingControllerProvider.notifier).finish(),
      );
      await app.frames();
    }

    testApp('the sheet never shows during onboarding, and shows once '
        'onboarding is done', (tester) async {
      final app = fresh(tester);
      await app.pump();
      expect(app.path, isNot(Routes.reels), reason: 'the welcome flow');
      // A session that tagged ended, somehow, before onboarding is done.
      app.container.read(freeWeekMomentsProvider.notifier).sessionEnded(2);
      await app.frames();
      expect(app.sheet, findsNothing);
      expect(await app.real(app.phone.freeWeekSheetShown), isFalse);

      await finishOnboarding(app);

      expect(app.path, Routes.reels);
      expect(app.sheet, findsOneWidget);
    });

    testApp('Plans once never opens during onboarding, and opens at the '
        'first look after onboarding is done', (tester) async {
      final app = fresh(tester);
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();
      await app.pass(const Duration(seconds: 5));
      expect(app.plans, findsNothing);
      expect(
        await app.real(app.phone.plansAtEndShown),
        isFalse,
        reason: 'the flag is kept for later',
      );
      app.resume();
      await app.frames();
      expect(app.plans, findsNothing, reason: 'a resume is no exception');

      await finishOnboarding(app);

      expect(app.plansFrom, PlansFrom.ended);
      expect(await app.real(app.phone.plansAtEndShown), isTrue);
    });
  });

  group('the host waits for the right screen', () {
    testApp('a due sheet waits while another page is in front, and shows '
        'when Reels is back', (tester) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();
      await app.openPlayer();
      await app.tagInto('Goa');

      // The session ends on Settings, not on a tab that shows the sheet.
      app.router.go(Routes.settings);
      await app.frames();
      expect(app.path, Routes.settings);
      expect(app.sheet, findsNothing, reason: 'Settings is in front');

      app.router.go(Routes.toTag);
      await app.frames();
      expect(app.sheet, findsOneWidget);
    });

    testApp('a due sheet waits while Plans is pushed over Reels', (
      tester,
    ) async {
      final app = MomentsApp(tester);
      await app.newReel('Goa');
      await app.waiting(3);
      await app.pump();
      await app.openPlayer();
      await app.tagInto('Goa');
      app.router.go(Routes.reels);
      unawaited(app.router.push<void>(Routes.plansFrom(PlansFrom.settings)));
      await app.frames();
      expect(app.plans, findsOneWidget);
      expect(app.sheet, findsNothing);

      app.router.pop();
      await app.frames();

      expect(app.sheet, findsOneWidget);
    });

    testApp('Plans-once skips while Plans is already open, and marks '
        'nothing', (tester) async {
      final app = MomentsApp(tester);
      // Play is away at the start, so nothing opens by itself.
      app.h.billing.purchasesStatus = BillingStatus.unavailable;
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();
      await tester.pump(firstCheckLimit + const Duration(seconds: 1));
      await app.frames();
      expect(app.plans, findsNothing);
      // The person opens Plans themselves, and Play is back at a resume.
      unawaited(app.router.push<void>(Routes.plansFrom(PlansFrom.settings)));
      await app.frames();
      expect(app.plansFrom, PlansFrom.settings);
      app.h.billing.purchasesStatus = BillingStatus.ok;

      app.resume();
      await app.frames();

      expect(app.entitlement.state, PlanState.ended);
      expect(app.entitlement.confirmed, isTrue);
      expect(app.plansFrom, PlansFrom.settings, reason: 'no second Plans');
      expect(await app.real(app.phone.plansAtEndShown), isFalse);
      app.router.pop();
      await app.frames();
      expect(app.plans, findsNothing, reason: 'only one Plans was open');
    });
  });

  group('a pending payment that completes, and what is on top', () {
    Future<MomentsApp> pendingApp(WidgetTester tester) async {
      final app = MomentsApp(tester);
      app.h.billing.owned = [_bought(pending: true)];
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();
      return app;
    }

    Future<void> complete(MomentsApp app) async {
      app.h.billing.owned = [_bought()];
      app.h.billing.emit(
        PlayPurchases(status: BillingStatus.ok, purchases: [_bought()]),
      );
      await app.frames();
      await app.tester.pump(const Duration(milliseconds: 500));
    }

    testApp('another page on top stays: the snack shows, nothing is popped', (
      tester,
    ) async {
      final app = await pendingApp(tester);
      unawaited(app.router.push<void>(Routes.backup));
      await app.frames();
      expect(app.path, Routes.backup);

      await complete(app);

      expect(find.text('Your subscription is active'), findsOneWidget);
      expect(app.path, Routes.backup, reason: 'not Plans: left alone');
    });

    testApp('Plans with nothing under it goes to Reels', (tester) async {
      final app = await pendingApp(tester);
      app.router.go(Routes.plansFrom(PlansFrom.settings));
      await app.frames();
      expect(app.plans, findsOneWidget);
      expect(app.router.canPop(), isFalse);

      await complete(app);

      expect(find.text('Your subscription is active'), findsOneWidget);
      expect(app.plans, findsNothing);
      expect(app.path, Routes.reels);
    });
  });

  group('the read-only banners wait for Google Play (R15-27)', () {
    // The same anti-goal as F17: a paying person never sees a lock, before
    // Google Play has answered included.
    for (final (name, lastKnown) in [
      ('last known active', true),
      ('never seen by this phone', false),
    ]) {
      testApp('Play held, $name, week over: no Read-only banner; a payer '
          'never sees one', (tester) async {
        final app = MomentsApp(tester);
        app.h.billing
          ..owned = [_bought()]
          ..hold();
        if (lastKnown) {
          await app.real(
            () => app.phone.recordPlanCheck(
              LastKnownPlan(
                state: PlanState.active,
                product: PlanProduct.monthly,
                checkedAt: momentsT0.subtract(const Duration(days: 20)),
              ),
            ),
          );
        }
        await app.real(app.phone.markPlansAtEndShown);
        await app.weekStartedAgo(const Duration(days: 8));
        await app.pump();
        expect(app.entitlement.confirmed, isFalse);
        expect(find.text('Read-only'), findsNothing);

        app.h.billing.release();
        await app.frames();

        expect(app.entitlement.state, PlanState.active);
        expect(find.text('Read-only'), findsNothing);
      });
    }

    testApp('a read-only person sees the banner once Play has answered', (
      tester,
    ) async {
      final app = MomentsApp(tester);
      app.h.billing.hold();
      await app.real(app.phone.markPlansAtEndShown);
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();
      expect(app.entitlement.state, PlanState.ended);
      expect(find.text('Read-only'), findsNothing, reason: 'Play is silent');

      app.h.billing.release();
      await app.frames();

      expect(app.entitlement.confirmed, isTrue);
      expect(find.text('Read-only'), findsOneWidget);
      expect(
        find.text('Your free week has ended. Subscribe to keep tagging.'),
        findsOneWidget,
      );
    });
  });

  group('the sheet', () {
    final entitlements = <int, Entitlement>{};
    Future<void> openSheet(
      WidgetTester tester, {
      int day = 4,
      void Function(FakeBillingBridge billing)? plays,
    }) async {
      final h = VmHarness();
      plays?.call(h.billing);
      entitlements[day] = fixedEntitlement(PlanState.trial, day: day);
      await pumpScreen(
        tester,
        const _OpenSheetPage(),
        overrides: h.overrides,
        entitlement: entitlements[day],
        // Friday 9 October 2026, local.
        localDay: Stream.value(DateTime(2026, 10, 9)),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testApp("the sheet's day line on day 4: Day 4 of 7 · 4 days left", (
      tester,
    ) async {
      await openSheet(tester);

      expect(find.text("You're on your free week"), findsOneWidget);
      expect(
        find.text(
          'Nice, your first clips are in their reels. TakeTray is free '
          'until Tue 13 Oct, with no card needed.',
        ),
        findsOneWidget,
      );
      expect(find.text('Day 4 of 7 · 4 days left'), findsOneWidget);
      final bar = tester.widget<TtDayBar>(find.byType(TtDayBar));
      expect(bar.day, 4);
      expect(bar.semanticsLabel, 'Day 4 of 7 · 4 days left');
      expect(find.text("We'll remind you the day before it ends."), findsOne);
      expect(
        find.text('No card now, and cancel anytime once you subscribe.'),
        findsOneWidget,
      );
      expect(
        find.text('Your reels and clips stay yours either way.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TtButton, 'Got it'), findsOneWidget);
      expect(find.widgetWithText(TtButton, 'See plans'), findsOneWidget);
    });

    testApp('at 2x text the buttons stay on screen under the scrolling '
        'text', (tester) async {
      final h = VmHarness();
      await pumpScreen(
        tester,
        const _OpenSheetPage(),
        overrides: h.overrides,
        entitlement: fixedEntitlement(PlanState.trial, day: 4),
        localDay: Stream.value(DateTime(2026, 10, 9)),
        textScale: 2,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      for (final label in ['Got it', 'See plans']) {
        final box = tester.getRect(find.widgetWithText(TtButton, label));
        expect(box.bottom, lessThanOrEqualTo(800), reason: label);
        expect(box.top, greaterThanOrEqualTo(0), reason: label);
      }
      expect(tester.takeException(), isNull);
    });

    testApp('on the last day: Day 7 of 7 · ends tomorrow', (tester) async {
      await openSheet(tester, day: 7);

      expect(find.text('Day 7 of 7 · ends tomorrow'), findsOneWidget);
      expect(
        tester.widget<TtDayBar>(find.byType(TtDayBar)).semanticsLabel,
        'Day 7 of 7 · ends tomorrow',
      );
    });

    testApp('the price line with the launch offer: ₹129', (tester) async {
      await openSheet(tester);

      expect(
        find.text(
          'After that, keep tagging from ₹129 a month with the launch offer.',
        ),
        findsOneWidget,
      );
    });

    testApp('the price line without the offer: ₹149', (tester) async {
      await openSheet(
        tester,
        plays: (billing) =>
            billing.productList = launchProducts(monthlyOffer: false),
      );

      expect(
        find.text('After that, keep tagging from ₹149 a month.'),
        findsOneWidget,
      );
      expect(find.textContaining('launch offer'), findsNothing);
    });

    testApp('the price line offline names no price', (tester) async {
      await openSheet(
        tester,
        plays: (billing) => billing.productsStatus = BillingStatus.unavailable,
      );

      expect(
        find.text('After that, keep tagging with a monthly or yearly plan.'),
        findsOneWidget,
      );
      expect(find.textContaining('₹'), findsNothing);
    });
  });

  group('Plans once, when the free week ends', () {
    testApp('ended at start-up: Plans opens over Reels once', (tester) async {
      final app = MomentsApp(tester);
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();

      expect(app.plansFrom, PlansFrom.ended);
      expect(await app.real(app.phone.plansAtEndShown), isTrue);

      // Back to Reels; nothing opens it again.
      app.router.pop();
      await app.frames();
      expect(find.byType(ReelsScreen), findsOneWidget);
      app.resume();
      await app.frames();
      expect(app.plans, findsNothing);
    });

    testApp('the week ended: on the next resume Plans opens once from ended; '
        'the next resume: not again', (tester) async {
      final app = MomentsApp(tester);
      await app.pump();
      expect(app.plans, findsNothing);

      // The week ends while the app is open: nothing opens by itself.
      await app.pass(const Duration(days: 7, hours: 1));
      expect(app.plans, findsNothing);

      app.resume();
      await app.frames();
      expect(app.plansFrom, PlansFrom.ended);
      expect(await app.real(app.phone.plansAtEndShown), isTrue);

      app.router.pop();
      await app.frames();
      app.resume();
      await app.frames();
      expect(app.plans, findsNothing);
    });

    for (final (name, owned, seen) in [
      ('lapsed', <PlayPurchase>[], true),
      ('pending', [_bought(pending: true)], false),
    ]) {
      testApp('lapsed or pending at the end: no Plans-once ($name)', (
        tester,
      ) async {
        final app = MomentsApp(tester);
        app.h.billing.owned = owned;
        if (seen) await app.real(app.phone.markPurchaseSeen);
        await app.weekStartedAgo(const Duration(days: 8));
        await app.pump();
        app.resume();
        await app.frames();

        final state = app.entitlement.state;
        expect(state, name == 'lapsed' ? PlanState.lapsed : PlanState.pending);
        expect(app.plans, findsNothing);
        expect(await app.real(app.phone.plansAtEndShown), isFalse);
      });
    }

    testApp("Plans-once waits for Play's answer; active: never shown", (
      tester,
    ) async {
      final app = MomentsApp(tester);
      // The phone has never seen a purchase, and Play is slow to answer.
      app.h.billing.hold();
      app.h.billing.owned = [_bought()];
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();
      expect(app.plans, findsNothing, reason: 'Play has not answered');

      app.h.billing.release();
      await app.frames();

      expect(app.plans, findsNothing, reason: 'a payer is never shown Plans');
      expect(await app.real(app.phone.plansAtEndShown), isFalse);
    });

    testApp('Play never answers: no Plans, the flag is kept, the next resume '
        'tries again', (tester) async {
      final app = MomentsApp(tester);
      app.h.billing.purchasesStatus = BillingStatus.unavailable;
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();
      await tester.pump(firstCheckLimit + const Duration(seconds: 1));
      await app.frames();
      expect(app.plans, findsNothing);
      expect(await app.real(app.phone.plansAtEndShown), isFalse);

      // Play is back at the next resume.
      app.h.billing.purchasesStatus = BillingStatus.ok;
      app.resume();
      await app.frames();

      expect(app.plansFrom, PlansFrom.ended);
    });
  });

  group('a pending payment that completes later', () {
    testApp('Your subscription is active, and Plans closes', (tester) async {
      final app = MomentsApp(tester);
      app.h.billing.owned = [_bought(pending: true)];
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();
      expect(app.plans, findsNothing);
      unawaited(app.router.push<void>(Routes.plansFrom(PlansFrom.settings)));
      await app.frames();
      expect(app.plans, findsOneWidget);

      app.h.billing.owned = [_bought()];
      app.h.billing.emit(
        PlayPurchases(status: BillingStatus.ok, purchases: [_bought()]),
      );
      await app.frames();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Your subscription is active'), findsOneWidget);
      expect(app.plans, findsNothing);
      expect(find.byType(ReelsScreen), findsOneWidget);
      // The success dialog is for a purchase finished in the Plans flow.
      expect(find.text("You're subscribed"), findsNothing);
    });
  });

  group('after the entitlement is rebuilt (Patrol clears the known plan)', () {
    // `clearKnownPlan` in Patrol invalidates the controller after the app has
    // started: the host must follow the new one, not the first build's.
    testApp('a pending payment that completes: the snack shows and Plans '
        'closes', (tester) async {
      final app = MomentsApp(tester);
      app.h.billing.owned = [_bought(pending: true)];
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();

      app.container.invalidate(entitlementControllerProvider);
      await app.frames();
      expect(app.entitlement.state, PlanState.pending);
      unawaited(app.router.push<void>(Routes.plansFrom(PlansFrom.settings)));
      await app.frames();
      expect(app.plans, findsOneWidget);

      app.h.billing.owned = [_bought()];
      app.h.billing.emit(
        PlayPurchases(status: BillingStatus.ok, purchases: [_bought()]),
      );
      await app.frames();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Your subscription is active'), findsOneWidget);
      expect(app.plans, findsNothing);
      expect(find.byType(ReelsScreen), findsOneWidget);
    });

    testApp('and again after a second rebuild: one snack for one payment', (
      tester,
    ) async {
      final app = MomentsApp(tester);
      app.h.billing.owned = [_bought(pending: true)];
      await app.weekStartedAgo(const Duration(days: 8));
      await app.pump();
      app.container.invalidate(entitlementControllerProvider);
      await app.frames();
      app.container.invalidate(entitlementControllerProvider);
      await app.frames();

      app.h.billing.owned = [_bought()];
      app.h.billing.emit(
        PlayPurchases(status: BillingStatus.ok, purchases: [_bought()]),
      );
      await app.frames();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Your subscription is active'), findsOneWidget);
    });

    testApp('Plans once on a resume still waits for its own check: a payer '
        'is never shown Plans', (tester) async {
      final app = MomentsApp(tester);
      await app.pump();
      app.container.invalidate(entitlementControllerProvider);
      await app.frames();
      expect(app.plans, findsNothing);

      // The week ends while the app is open, and the person pays in the Play
      // Store meanwhile: only a check shows it.
      app.h.billing.owned = [_bought()];
      await app.pass(const Duration(days: 7, hours: 1));
      expect(app.entitlement.state, PlanState.ended);
      app.resume();
      await app.frames();

      expect(app.entitlement.state, PlanState.active);
      expect(app.plans, findsNothing, reason: 'a payer is never shown Plans');
      expect(await app.real(app.phone.plansAtEndShown), isFalse);
    });

    testApp('Plans once on a resume after a rebuild: the week ended, Play '
        'says no plan, Plans opens once', (tester) async {
      final app = MomentsApp(tester);
      await app.pump();
      app.container.invalidate(entitlementControllerProvider);
      await app.frames();

      await app.pass(const Duration(days: 7, hours: 1));
      app.resume();
      await app.frames();

      expect(app.plansFrom, PlansFrom.ended);
      expect(await app.real(app.phone.plansAtEndShown), isTrue);
    });
  });

  group('FreeWeekMoments', () {
    ProviderContainer container(VmHarness h, Entitlement entitlement) {
      return ProviderContainer.test(
        overrides: [
          ...h.overrides,
          freeWeekMomentsProvider.overrideWith(FreeWeekMoments.new),
          entitlementControllerProvider.overrideWith(
            () => FixedEntitlement(entitlement),
          ),
        ],
      )..listen(freeWeekMomentsProvider, (_, _) {});
    }

    test('a session of 0 is nothing; one tagged clip makes the sheet due, '
        'in the free week only', () async {
      final h = VmHarness();
      final trial = container(h, fixedEntitlement(PlanState.trial));
      await trial.read(entitlementControllerProvider.future);
      await trial.read(freeWeekMomentsProvider.future);
      final moments = trial.read(freeWeekMomentsProvider.notifier);
      expect(moments.sheetDue, isFalse);
      moments.sessionEnded(0);
      await Future<void>.delayed(Duration.zero);
      expect(moments.sheetDue, isFalse);
      moments.sessionEnded(1);
      await Future<void>.delayed(Duration.zero);
      expect(moments.sheetDue, isTrue);
      expect(
        trial.read(freeWeekMomentsProvider).value!.taggedSessionEnded,
        true,
      );

      for (final state in [
        PlanState.active,
        PlanState.ended,
        PlanState.lapsed,
      ]) {
        final other = container(h, fixedEntitlement(state));
        await other.read(entitlementControllerProvider.future);
        await other.read(freeWeekMomentsProvider.future);
        other.read(freeWeekMomentsProvider.notifier).sessionEnded(3);
        await Future<void>.delayed(Duration.zero);
        expect(
          other.read(freeWeekMomentsProvider.notifier).sheetDue,
          isFalse,
          reason: state.name,
        );
      }
    });

    test(
      'the sheet is due until it is marked shown, and never after',
      () async {
        final h = VmHarness();
        final c = container(h, fixedEntitlement(PlanState.trial));
        await c.read(entitlementControllerProvider.future);
        await c.read(freeWeekMomentsProvider.future);
        final moments = c.read(freeWeekMomentsProvider.notifier)
          ..sessionEnded(2);
        await Future<void>.delayed(Duration.zero);
        expect(moments.sheetDue, isTrue);

        await moments.markSheetShown();

        expect(moments.sheetDue, isFalse);
        expect(await h.media.phoneState.freeWeekSheetShown(), isTrue);
        moments.sessionEnded(5);
        await Future<void>.delayed(Duration.zero);
        expect(moments.sheetDue, isFalse);
      },
    );

    test(
      'a failing write is logged and does not bring the sheet back',
      () async {
        final h = VmHarness();
        final c = container(h, fixedEntitlement(PlanState.trial));
        await c.read(entitlementControllerProvider.future);
        await c.read(freeWeekMomentsProvider.future);
        final moments = c.read(freeWeekMomentsProvider.notifier)
          ..sessionEnded(2);
        await Future<void>.delayed(Duration.zero);
        await h.media.db.close();

        await moments.markSheetShown();

        expect(moments.sheetDue, isFalse);
      },
    );
  });
}

/// A page with one button that opens the free-week sheet.
class _OpenSheetPage extends StatelessWidget {
  const _OpenSheetPage();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => unawaited(showFreeWeekSheet(context)),
        child: const Text('open'),
      ),
    ),
  );
}
