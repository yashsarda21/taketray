import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/require_plan.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/reel_videos.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import 'locked_support.dart';

/// A controller whose first read fails (a broken database, say).
class _BrokenEntitlement extends EntitlementController {
  @override
  Future<Entitlement> build() async =>
      throw StateError('the plan row at /data/secret could not be read');
}

/// A controller whose first read never ends (a database that hangs).
class _StalledEntitlement extends EntitlementController {
  @override
  Future<Entitlement> build() => Completer<Entitlement>().future;
}

/// A payment still pending once the free week is over (R15-4, R15-20).
Entitlement _pendingAfterWeek() => Entitlement(
  state: PlanState.pending,
  product: PlanProduct.monthly,
  freeWeek: FreeWeek(
    fixedEntitlementAt.subtract(freeWeekLength + const Duration(days: 1)),
  ),
  seenAt: fixedEntitlementAt,
  confirmed: true,
);

void main() {
  /// What each gate call answered, in order.
  late List<(LockContext, bool)> answers;

  setUp(() => answers = []);

  /// A screen with one button per context, each asking `requirePlan`.
  Widget host() => Scaffold(
    body: Builder(
      builder: (context) => ListView(
        children: [
          for (final lock in LockContext.values)
            TextButton(
              onPressed: () async =>
                  answers.add((lock, await requirePlan(context, lock))),
              child: Text('act ${lock.name}'),
            ),
        ],
      ),
    ),
  );

  Future<void> settleApp(WidgetTester tester) async {
    await tester.runAsync(settle);
    await tester.pump();
    await tester.pumpAndSettle();
  }

  Future<VmHarness> pumpHost(
    WidgetTester tester, {
    Entitlement? entitlement,
    VmHarness? vm,
    List<Override> overrides = const [],
    bool realEntitlement = false,
  }) async {
    final h = vm ?? reelHarness();
    await pumpScreen(
      tester,
      host(),
      overrides: [...h.appOverrides, ...overrides],
      entitlement: entitlement,
      realEntitlement: realEntitlement,
      settle: false,
    );
    await settleApp(tester);
    return h;
  }

  Future<void> act(WidgetTester tester, LockContext lock) async {
    await tester.tap(find.text('act ${lock.name}'));
    await settleApp(tester);
  }

  Finder inSheet(Finder finder) =>
      find.descendant(of: lockedSheet, matching: finder);

  testApp('unlocked: true, no sheet', (tester) async {
    // A day-1 trial, then a paid plan after the week (active and
    // cancelled), and a pending payment inside the week (R15-4).
    final unlocked = [
      fixedEntitlement(PlanState.trial),
      fixedEntitlement(PlanState.trial, day: 7),
      fixedEntitlement(PlanState.active, day: 30),
      fixedEntitlement(PlanState.cancelled, day: 30),
      fixedEntitlement(PlanState.pending),
    ];
    for (final entitlement in unlocked) {
      expect(entitlement.unlocks, isTrue);
      await pumpHost(tester, entitlement: entitlement);
      answers.clear();
      for (final lock in LockContext.values) {
        await act(tester, lock);
        expectNoLock();
      }
      expect(answers, [for (final lock in LockContext.values) (lock, true)]);
    }
  });

  testApp('ended: the sheet for each context with its title and reason; Not '
      'now returns false', (tester) async {
    await pumpHost(tester, entitlement: weekEnded);

    for (final lock in LockContext.values) {
      answers.clear();
      await act(tester, lock);

      expectLocked(lock);
      expect(inSheet(find.text(lockedReason(lock))), findsOneWidget);
      expect(inSheet(find.text(lockedSafeNote)), findsOneWidget);
      expect(
        inSheet(find.widgetWithText(TtButton, 'See plans')),
        findsOneWidget,
      );
      expect(inSheet(find.widgetWithText(TtButton, 'Not now')), findsOneWidget);
      expect(inSheet(find.text('OK')), findsNothing);
      // The answer waits for the sheet.
      expect(answers, isEmpty);

      await notNow(tester);

      expectNoLock();
      expect(answers, [(lock, false)]);
      expect(find.text(plansRouteMarker('locked')), findsNothing);
    }
  });

  testApp('lapsed: Your plan has ended, so …', (tester) async {
    await pumpHost(tester, entitlement: fixedEntitlement(PlanState.lapsed));

    for (final lock in LockContext.values) {
      await act(tester, lock);

      expectLocked(lock);
      expect(
        inSheet(find.text(lockedReason(lock, lapsed: true))),
        findsOneWidget,
      );
      expect(inSheet(find.textContaining('free week')), findsNothing);
      await notNow(tester);
    }
    expect(answers, [for (final lock in LockContext.values) (lock, false)]);
  });

  testApp('tag: "3 clips are waiting in To tag." first; none waiting: the '
      'reason only', (tester) async {
    final h = reelHarness();
    await pumpHost(tester, vm: h, entitlement: weekEnded);

    // None waiting: the reason only.
    await act(tester, LockContext.tag);
    expect(inSheet(find.text(lockedReason(LockContext.tag))), findsOneWidget);
    expect(inSheet(find.textContaining('waiting')), findsNothing);
    await notNow(tester);

    // One waiting: the singular.
    await tester.runAsync(() => h.media.store([reelVideo(1)]));
    await act(tester, LockContext.tag);
    expect(
      inSheet(
        find.text(
          '1 clip is waiting in To tag. ${lockedReason(LockContext.tag)}',
        ),
      ),
      findsOneWidget,
    );
    await notNow(tester);

    // Three waiting: the count first, then the reason.
    await tester.runAsync(() => h.media.store([reelVideo(2), reelVideo(3)]));
    await act(tester, LockContext.tag);
    expect(
      inSheet(
        find.text(
          '3 clips are waiting in To tag. ${lockedReason(LockContext.tag)}',
        ),
      ),
      findsOneWidget,
    );
    await notNow(tester);

    // Only the tag sheet counts them.
    await act(tester, LockContext.reel);
    expect(inSheet(find.textContaining('waiting')), findsNothing);
    await notNow(tester);
  });

  testApp('addPhotos: Subscribe to add videos and photos', (tester) async {
    await pumpHost(tester, entitlement: weekEnded);

    await act(tester, LockContext.addPhotos);

    expectLocked(LockContext.addPhotos);
    expect(
      inSheet(find.text('Subscribe to add videos and photos')),
      findsOneWidget,
    );
    expect(
      inSheet(
        find.text(
          'Your free week has ended, so adding videos and photos needs a plan.',
        ),
      ),
      findsOneWidget,
    );
    // Add videos keeps its own words.
    await notNow(tester);
    await act(tester, LockContext.add);
    expect(inSheet(find.text('Subscribe to add videos')), findsOneWidget);
    expect(
      inSheet(find.text('Subscribe to add videos and photos')),
      findsNothing,
    );
    await notNow(tester);
  });

  testApp('See plans: the sheet closes and Plans opens from locked', (
    tester,
  ) async {
    await pumpHost(tester, entitlement: weekEnded);

    await act(tester, LockContext.send);
    await tester.tap(inSheet(find.widgetWithText(TtButton, 'See plans')));
    await settleApp(tester);

    expectNoLock();
    expect(find.text(plansRouteMarker('locked')), findsOneWidget);
    // The action itself does not run: Plans is where the person decides.
    expect(answers, [(LockContext.send, false)]);
  });

  testApp('pending after the week: the Payment pending sheet with OK only', (
    tester,
  ) async {
    final pending = _pendingAfterWeek();
    expect(pending.unlocks, isFalse);
    await pumpHost(tester, entitlement: pending);

    for (final lock in LockContext.values) {
      await act(tester, lock);

      expect(lockedSheet, findsOneWidget);
      expect(inSheet(find.text('Payment pending')), findsOneWidget);
      expect(
        inSheet(
          find.text(
            'Google Play is still confirming your payment. This unlocks as '
            "soon as it's done.",
          ),
        ),
        findsOneWidget,
      );
      expect(inSheet(find.text(lockedTitle(lock))), findsNothing);
      expect(inSheet(find.textContaining('has ended')), findsNothing);
      expect(inSheet(find.text(lockedSafeNote)), findsOneWidget);
      expect(inSheet(find.byType(TtButton)), findsOneWidget);
      expect(inSheet(find.widgetWithText(TtButton, 'OK')), findsOneWidget);
      expect(inSheet(find.text('See plans')), findsNothing);
      expect(inSheet(find.text('Not now')), findsNothing);

      await tester.tap(inSheet(find.widgetWithText(TtButton, 'OK')));
      await tester.pumpAndSettle();
      expectNoLock();
    }
    expect(answers, [for (final lock in LockContext.values) (lock, false)]);
    expect(find.textContaining('the Plans route'), findsNothing);
  });

  testApp('a locked action tapped twice: one sheet', (tester) async {
    await pumpHost(tester, entitlement: weekEnded);

    // Two taps before the first answer has come.
    await tester.tap(find.text('act tag'));
    await tester.tap(find.text('act tag'));
    await settleApp(tester);

    expectLocked(LockContext.tag);
    // The second call opened nothing and answered false at once.
    expect(answers, [(LockContext.tag, false)]);

    await notNow(tester);
    expectNoLock();
    expect(answers, [(LockContext.tag, false), (LockContext.tag, false)]);

    // Closed, the next locked tap opens it again.
    await act(tester, LockContext.reel);
    expectLocked(LockContext.reel);
    await notNow(tester);
  });

  testApp('the entitlement read throws: unlocked, logged by type', (
    tester,
  ) async {
    final records = <LogRecord>[];
    final sub = Logger.root.onRecord.listen(records.add);
    addTearDown(sub.cancel);
    await pumpHost(
      tester,
      realEntitlement: true,
      overrides: [
        entitlementControllerProvider.overrideWith(_BrokenEntitlement.new),
      ],
    );

    await act(tester, LockContext.tag);

    expectNoLock();
    expect(answers, [(LockContext.tag, true)]);
    final lines = [
      for (final r in records)
        if (r.loggerName == 'locked') r.message,
    ];
    expect(
      lines.any((l) => l.contains('StateError')),
      isTrue,
      reason: '$lines',
    );
    for (final line in lines) {
      expect(line, isNot(contains('secret')));
      expect(line, isNot(contains('/data')));
    }
  });

  testApp('the entitlement read never ends: unlocked after firstCheckLimit, '
      'logged by type, no sheet', (tester) async {
    final records = <LogRecord>[];
    final sub = Logger.root.onRecord.listen(records.add);
    addTearDown(sub.cancel);
    await pumpHost(
      tester,
      realEntitlement: true,
      overrides: [
        entitlementControllerProvider.overrideWith(_StalledEntitlement.new),
      ],
    );

    await tester.tap(find.text('act tag'));
    await tester.pump();
    // Inside the bound it still waits, and shows nothing.
    await tester.pump(firstCheckLimit - const Duration(seconds: 1));
    expect(answers, isEmpty);
    expectNoLock();

    // At the bound the read counts as broken: the action runs.
    await tester.pump(const Duration(seconds: 1, milliseconds: 1));
    await settleApp(tester);

    expectNoLock();
    expect(answers, [(LockContext.tag, true)]);
    final lines = [
      for (final r in records)
        if (r.loggerName == 'locked') r.message,
    ];
    expect(
      lines.any((l) => l.contains('TimeoutException')),
      isTrue,
      reason: '$lines',
    );
  });

  testApp('a context that is gone: unlocked, logged by type, nothing thrown', (
    tester,
  ) async {
    final records = <LogRecord>[];
    final sub = Logger.root.onRecord.listen(records.add);
    addTearDown(sub.cancel);
    late BuildContext gone;
    await pumpScreen(
      tester,
      Builder(
        builder: (context) {
          gone = context;
          return const Scaffold(body: Text('here'));
        },
      ),
      entitlement: weekEnded,
      settle: false,
    );
    await settleApp(tester);
    expect(gone.mounted, isTrue);
    // The screen goes away (a route popped while a tap was on its way).
    await pumpScreen(
      tester,
      const Scaffold(body: Text('somewhere else')),
      entitlement: weekEnded,
      settle: false,
    );
    await settleApp(tester);
    expect(gone.mounted, isFalse);

    final allowed = await tester.runAsync(
      () => requirePlan(gone, LockContext.tag),
    );

    expect(allowed, isTrue);
    expectNoLock();
    final lines = [
      for (final r in records)
        if (r.loggerName == 'locked') r.message,
    ];
    expect(lines.any((l) => l.contains('Reading the plan failed')), isTrue);
  });

  group('before Play answers at start-up (F17, F21)', () {
    /// Friday 9 October 2026, 10:00 UTC.
    final t0 = DateTime.utc(2026, 10, 9, 10);

    /// A phone whose free week started [ago] before now, whose Play has not
    /// answered yet (held), with the real controller built.
    Future<VmHarness> startUp(
      WidgetTester tester, {
      required Duration ago,
      LastKnownPlan? lastKnown,
      List<PlayPurchase> owned = const [],
    }) async {
      final h = VmHarness(now: t0);
      await tester.runAsync(() async {
        await h.media.phoneState.touchPlanClock(t0.subtract(ago));
        if (lastKnown != null) {
          await h.media.phoneState.recordPlanCheck(lastKnown);
        }
      });
      h.billing
        ..owned = owned
        ..hold();
      await pumpHost(tester, vm: h, realEntitlement: true);
      return h;
    }

    testApp('start-up, Play held, last known active, week over: a locked '
        'action runs, no sheet', (tester) async {
      final h = await startUp(
        tester,
        ago: const Duration(days: 60),
        lastKnown: LastKnownPlan(
          state: PlanState.active,
          product: PlanProduct.yearly,
          checkedAt: t0.subtract(const Duration(days: 30)),
        ),
      );

      for (final lock in LockContext.values) {
        await act(tester, lock);
        expectNoLock();
      }

      // Play has still not answered: the gate never waited for it.
      expect(answers, [for (final lock in LockContext.values) (lock, true)]);
      h.billing.release();
      await settleApp(tester);
    });

    testApp('Play slow, week over, Play then answers active: no sheet, the '
        'action runs', (tester) async {
      final h = await startUp(
        tester,
        ago: const Duration(days: 9),
        owned: [
          PlayPurchase(
            product: PlanProduct.monthly,
            pending: false,
            autoRenewing: true,
            purchasedAt: t0.subtract(const Duration(days: 1)),
          ),
        ],
      );

      await tester.tap(find.text('act reel'));
      await settleApp(tester);

      // It waits for Play, showing nothing.
      expectNoLock();
      expect(answers, isEmpty);

      h.billing.release();
      await settleApp(tester);
      await settleApp(tester);

      expectNoLock();
      expect(answers, [(LockContext.reel, true)]);
    });

    testApp('Play never answers within firstCheckLimit: the locked sheet '
        'then', (tester) async {
      final h = await startUp(tester, ago: const Duration(days: 9));

      await tester.tap(find.text('act reel'));
      await settleApp(tester);
      expectNoLock();

      await tester.pump(firstCheckLimit);
      await settleApp(tester);

      expectLocked(LockContext.reel);
      await notNow(tester);
      expect(answers, [(LockContext.reel, false)]);
      h.billing.release();
      await settleApp(tester);
    });

    testApp('Play answers ended: the locked sheet', (tester) async {
      final h = await startUp(tester, ago: const Duration(days: 9));

      await tester.tap(find.text('act send'));
      await settleApp(tester);
      expectNoLock();

      h.billing.release();
      await settleApp(tester);
      await settleApp(tester);

      expectLocked(LockContext.send);
      await notNow(tester);
      expect(answers, [(LockContext.send, false)]);
    });
  });
}
