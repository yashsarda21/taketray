import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:taketray/data/database/app_database.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/practice_stand_ins.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/platform/billing_bridge.dart';

import '../../support/fake_video_player.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/test_app.dart';
import '../../support/vm_harness.dart';
import '../practice_guide/practice_support.dart';

/// A phone state whose plan clock cannot be touched, with a message that must
/// never reach the log.
class _ClockFails extends PhoneStateRepository {
  // The base class's fields are private, so its names are not ours to match.
  // ignore: matching_super_parameters
  _ClockFails(super.db, super.clock);

  @override
  Future<({DateTime startedAt, DateTime latestSeenAt})> touchPlanClock(
    DateTime now,
  ) async => throw StateError('secret-detail');
}

/// Friday 9 October 2026, 10:00 UTC: the harness's "now".
final DateTime _t0 = DateTime.utc(2026, 10, 9, 10);

PlayPurchase _bought(
  PlanProduct product, {
  bool pending = false,
  bool autoRenewing = true,
  DateTime? at,
}) => PlayPurchase(
  product: product,
  pending: pending,
  autoRenewing: autoRenewing,
  purchasedAt: at ?? _t0.subtract(const Duration(days: 1)),
);

PlayPurchases _ok(List<PlayPurchase> purchases) =>
    PlayPurchases(status: BillingStatus.ok, purchases: purchases);

/// Puts [at] under the plan clock's [key] as the repository stores it: a
/// debug switch or an earlier app version wrote it.
Future<void> _putInstant(AppDatabase db, String key, DateTime at) => db
    .into(db.settings)
    .insertOnConflictUpdate(
      SettingsCompanion.insert(
        key: key,
        value: jsonEncode(at.millisecondsSinceEpoch),
      ),
    );

/// The stored value of [key], raw; null when there is none.
Future<String?> _raw(AppDatabase db, String key) async => (await (db.select(
  db.settings,
)..where((s) => s.key.equals(key))).getSingleOrNull())?.value;

/// TakeTray goes to the background and comes back, as Android reports it.
void _resume() {
  final binding = TestWidgetsFlutterBinding.instance;
  [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ].forEach(binding.handleAppLifecycleStateChanged);
}

/// Lets the database and the fake's answers run.
Future<void> _settle() => pumpEventQueue(times: 50);

/// Captures log lines (the raw message, so a leak cannot hide).
List<LogRecord> _record() {
  final records = <LogRecord>[];
  final sub = Logger.root.onRecord.listen(records.add);
  addTearDown(sub.cancel);
  return records;
}

void main() {
  late VmHarness h;

  ProviderContainer c() => h.container;
  EntitlementController notifier() =>
      c().read(entitlementControllerProvider.notifier);
  Future<Entitlement> built() => c().read(entitlementControllerProvider.future);
  Entitlement current() => c().read(entitlementControllerProvider).requireValue;
  PhoneStateRepository phone() => h.media.phoneState;

  setUp(() {
    final binding = TestWidgetsFlutterBinding.instance;
    if (binding.lifecycleState != AppLifecycleState.resumed) {
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
    h = VmHarness(now: _t0);
  });

  /// The free week started [ago] before now; the latest time seen is now.
  Future<void> weekStarted(Duration ago) async {
    await _putInstant(
      h.media.db,
      PhoneStateRepository.freeWeekStartedAtKey,
      _t0.subtract(ago),
    );
    await _putInstant(h.media.db, PhoneStateRepository.latestSeenAtKey, _t0);
  }

  test('first build on an empty store: trial, unconfirmed, then confirmed '
      'after Play answers', () async {
    h.billing.hold();

    final first = await built();

    expect(first.state, PlanState.trial);
    expect(first.confirmed, isFalse);
    expect(first.unlocks, isTrue);
    expect(first.freeWeek.startedAt, _t0);
    // The week starts at this build's first launch (R15-6).
    expect((await phone().planClock()).startedAt, _t0);
    expect(await phone().lastKnownPlan(), isNull);

    h.billing.release();
    await _settle();

    expect(current().state, PlanState.trial);
    expect(current().confirmed, isTrue);
    expect(h.billing.purchasesAsked, 1);
    final recorded = (await phone().lastKnownPlan())!;
    expect(
      (recorded.state, recorded.product, recorded.checkedAt),
      (PlanState.trial, null, _t0),
    );
  });

  test('start-up before Play answers renders unlocked for a payer, '
      'unconfirmed', () async {
    // The week ended long ago; Play last said active a month ago; Play has
    // not answered this session. (That no locked sheet can open is the
    // gate's own test, Task 10: require_plan_test.dart.)
    await weekStarted(const Duration(days: 60));
    await phone().recordPlanCheck(
      LastKnownPlan(
        state: PlanState.active,
        product: PlanProduct.yearly,
        checkedAt: _t0.subtract(const Duration(days: 30)),
      ),
    );
    h.billing.hold();

    final first = await built();

    expect(first.state, PlanState.active);
    expect(first.product, PlanProduct.yearly);
    expect(first.confirmed, isFalse);
    expect(first.freeWeek.isOn(first.seenAt), isFalse);
    expect(first.unlocks, isTrue);
    expect(first.weekOver, isFalse);
    h.billing.release();
  });

  test("Play's bridge throws: the check never throws, the last known plan "
      'stays, and only the error type is logged', () async {
    final records = _record();
    await weekStarted(const Duration(days: 60));
    await phone().recordPlanCheck(
      LastKnownPlan(
        state: PlanState.active,
        product: PlanProduct.yearly,
        checkedAt: _t0.subtract(const Duration(days: 30)),
      ),
    );
    h.billing.purchasesError = StateError('secret-detail');

    final first = await built();
    await _settle();
    await notifier().check();

    final now = current();
    expect(first.state, PlanState.active);
    expect(now.state, PlanState.active);
    expect(now.confirmed, isFalse, reason: 'Play never answered');
    expect(now.unlocks, isTrue, reason: 'a failing Play never locks a payer');
    final lines = [
      for (final r in records)
        if (r.loggerName == 'entitlement') r.message,
    ];
    expect(
      lines.any((l) => l.contains('Asking Play failed: StateError')),
      isTrue,
      reason: '$lines',
    );
    expect(
      lines.any((l) => l.contains('Play answered error')),
      isTrue,
      reason: '$lines',
    );
    for (final r in records) {
      expect(r.message, isNot(contains('secret-detail')));
      expect(r.error, isNull);
    }
  });

  test('the plan clock cannot be touched: a payer keeps the plan, and '
      'only the error type is logged', () async {
    final records = _record();
    h.billing.owned = [_bought(PlanProduct.monthly)];
    final broken = ProviderContainer.test(
      overrides: [
        ...h.overrides,
        phoneStateRepositoryProvider.overrideWithValue(
          _ClockFails(h.media.db, h.media.clock),
        ),
      ],
    );

    await broken.read(entitlementControllerProvider.future);
    await _settle();

    final payer = broken.read(entitlementControllerProvider).requireValue;
    expect(payer.state, PlanState.active);
    expect(payer.unlocks, isTrue);
    expect(payer.confirmed, isTrue);
    final lines = [
      for (final r in records)
        if (r.loggerName == 'entitlement') r.message,
    ];
    expect(
      lines.any(
        (l) => l.contains('Touching the plan clock failed: StateError'),
      ),
      isTrue,
      reason: '$lines',
    );
    for (final r in records) {
      expect(r.message, isNot(contains('secret-detail')));
      expect(r.error, isNull);
    }
  });

  test('the plan clock cannot be touched and nothing is stored: the week '
      'starts now, a non-payer is never locked by a failed read', () async {
    final broken = ProviderContainer.test(
      overrides: [
        ...h.overrides,
        phoneStateRepositoryProvider.overrideWithValue(
          _ClockFails(h.media.db, h.media.clock),
        ),
      ],
    );

    final trial = await broken.read(entitlementControllerProvider.future);
    await _settle();

    final now = broken.read(entitlementControllerProvider).requireValue;
    expect(trial.state, PlanState.trial);
    expect(trial.unlocks, isTrue);
    expect(trial.freeWeek.startedAt, _t0);
    expect(now.state, PlanState.trial);
    expect(now.unlocks, isTrue);
  });

  test('Play unavailable on resume keeps the last known plan', () async {
    await weekStarted(const Duration(days: 20));
    h.billing.owned = [_bought(PlanProduct.monthly)];
    await built();
    await _settle();
    expect(current().state, PlanState.active);
    expect(current().confirmed, isTrue);
    final recorded = await _raw(
      h.media.db,
      PhoneStateRepository.lastKnownPlanKey,
    );

    // Offline from here on: an error, then Play billing unavailable.
    for (final status in [BillingStatus.error, BillingStatus.unavailable]) {
      h.billing.purchasesStatus = status;
      final asked = h.billing.purchasesAsked;
      h.media.clock.advance(const Duration(hours: 1));
      _resume();
      await _settle();
      expect(h.billing.purchasesAsked, asked + 1, reason: '$status');
      expect(current().state, PlanState.active, reason: '$status');
      expect(current().product, PlanProduct.monthly);
      expect(current().unlocks, isTrue);
      // An answer that says nothing records nothing.
      expect(
        await _raw(h.media.db, PhoneStateRepository.lastKnownPlanKey),
        recorded,
      );
    }
  });

  test('Play unavailable from the start keeps the last known plan', () async {
    await weekStarted(const Duration(days: 20));
    await phone().recordPlanCheck(
      LastKnownPlan(
        state: PlanState.cancelled,
        product: PlanProduct.monthly,
        checkedAt: _t0.subtract(const Duration(days: 9)),
      ),
    );
    h.billing.purchasesStatus = BillingStatus.unavailable;

    await built();
    await _settle();

    expect(h.billing.purchasesAsked, 1);
    expect(current().state, PlanState.cancelled);
    expect(current().confirmed, isFalse);
    expect(current().unlocks, isTrue);
  });

  test('an ok answer records the last known plan and marks a purchase '
      'seen', () async {
    h.billing.owned = [_bought(PlanProduct.yearly, autoRenewing: false)];

    await built();
    await _settle();

    expect(current().state, PlanState.cancelled);
    expect(current().confirmed, isTrue);
    final recorded = (await phone().lastKnownPlan())!;
    expect(
      (recorded.state, recorded.product, recorded.checkedAt),
      (PlanState.cancelled, PlanProduct.yearly, _t0),
    );
    expect(await phone().purchaseEverSeen(), isTrue);
  });

  test('a pending purchase, a declined pending and an empty answer never '
      'mark a purchase seen (R15-5)', () async {
    await weekStarted(const Duration(days: 2));
    h.billing.owned = [_bought(PlanProduct.monthly, pending: true)];
    await built();
    await _settle();
    expect(current().state, PlanState.pending);
    expect(current().unlocks, isTrue);
    expect((await phone().lastKnownPlan())!.state, PlanState.pending);
    expect(await phone().purchaseEverSeen(), isFalse);

    // The bank declines: Play reports nothing any more.
    h.billing.owned = const [];
    await notifier().check();
    expect(current().state, PlanState.trial);
    expect(await phone().purchaseEverSeen(), isFalse);

    // A buy that answers ok with nothing in it: nothing was bought.
    await notifier().apply(_ok(const []));
    await _settle();
    expect(await phone().purchaseEverSeen(), isFalse);

    // After the week: the free week ended, not a plan.
    h.media.clock.advance(const Duration(days: 6));
    await notifier().check();
    expect(current().state, PlanState.ended);
    expect(await phone().purchaseEverSeen(), isFalse);
  });

  test('the week ends while the app is open: locked at the end instant, no '
      'restart', () {
    fakeAsync((async) {
      // One hour of the week is left.
      unawaited(
        weekStarted(const Duration(days: 7) - const Duration(hours: 1)),
      );
      async.elapse(Duration.zero);
      unawaited(built());
      async.elapse(Duration.zero);
      expect(current().state, PlanState.trial);
      expect(current().confirmed, isTrue);
      expect(current().unlocks, isTrue);
      final asked = h.billing.purchasesAsked;

      const early = Duration(minutes: 59, seconds: 59);
      h.media.clock.advance(early);
      async.elapse(early);
      expect(current().unlocks, isTrue);

      h.media.clock.advance(const Duration(seconds: 1));
      async.elapse(const Duration(seconds: 1));
      expect(current().state, PlanState.ended);
      expect(current().unlocks, isFalse);
      expect(current().weekOver, isTrue);
      // Worked out again from what it had: Play was not asked again.
      expect(h.billing.purchasesAsked, asked);
      c().dispose();
    });
  });

  test('check() re-reads the stored clock and re-arms the end timer (F20, '
      "a debug switch's new week)", () {
    fakeAsync((async) {
      unawaited(built());
      async.elapse(Duration.zero);
      expect(current().state, PlanState.trial);
      expect(current().freeWeek.startedAt, _t0);

      // A debug switch moves the week's start: one hour is left now.
      final start = _t0.subtract(
        const Duration(days: 7) - const Duration(hours: 1),
      );
      unawaited(
        _putInstant(
          h.media.db,
          PhoneStateRepository.freeWeekStartedAtKey,
          start,
        ),
      );
      async.elapse(Duration.zero);
      unawaited(notifier().check());
      async.elapse(Duration.zero);
      expect(current().freeWeek.startedAt, start);
      expect(current().unlocks, isTrue);

      h.media.clock.advance(const Duration(hours: 1));
      async.elapse(const Duration(hours: 1));
      expect(current().state, PlanState.ended);

      // And a week that is already over reads over at once.
      unawaited(
        _putInstant(
          h.media.db,
          PhoneStateRepository.freeWeekStartedAtKey,
          _t0.subtract(const Duration(days: 30)),
        ),
      );
      async.elapse(Duration.zero);
      h.billing.purchasesStatus = BillingStatus.unavailable;
      unawaited(notifier().check());
      async.elapse(Duration.zero);
      expect(current().state, PlanState.ended);
      expect(
        current().freeWeek.startedAt,
        _t0.subtract(const Duration(days: 30)),
      );
      c().dispose();
    });
  });

  test('disposed, the controller leaves no end-of-week timer (F10)', () {
    fakeAsync((async) {
      unawaited(built());
      async.elapse(Duration.zero);
      expect(current().unlocks, isTrue);
      expect(
        async.pendingTimers.where((t) => t.duration > const Duration(days: 6)),
        hasLength(1),
      );

      c().dispose();
      async.flushMicrotasks();

      expect(
        async.pendingTimers.where((t) => t.duration > const Duration(days: 6)),
        isEmpty,
      );
    });
  });

  test('resume touches the clock and asks Play once', () async {
    await built();
    await _settle();
    expect(h.billing.purchasesAsked, 1);

    h.media.clock.advance(const Duration(minutes: 5));
    _resume();
    await _settle();

    expect(h.billing.purchasesAsked, 2);
    final stored = await phone().planClock();
    expect(stored.latestSeenAt, _t0.add(const Duration(minutes: 5)));
    expect(stored.startedAt, _t0);
    expect(current().seenAt, _t0.add(const Duration(minutes: 5)));
  });

  test('three resumes during a running check: two queries, not four', () async {
    await built();
    await _settle();
    expect(h.billing.purchasesAsked, 1);

    h.billing.hold();
    _resume();
    await _settle();
    expect(h.billing.purchasesAsked, 2);
    _resume();
    _resume();
    await _settle();
    expect(h.billing.purchasesAsked, 2);

    h.billing.release();
    await _settle();
    expect(h.billing.purchasesAsked, 3);
    expect(current().confirmed, isTrue);
  });

  test('a change from Play (pending to purchased) unlocks and fires '
      'pendingCompleted once', () async {
    await weekStarted(const Duration(days: 10));
    h.billing.owned = [_bought(PlanProduct.monthly, pending: true)];
    var completed = 0;
    await built();
    final sub = notifier().pendingCompleted.listen((_) => completed++);
    addTearDown(sub.cancel);
    await _settle();
    expect(current().state, PlanState.pending);
    expect(current().unlocks, isFalse);

    // The UPI payment goes through: Play tells the app.
    final purchased = [_bought(PlanProduct.monthly)];
    h.billing.owned = purchased;
    h.billing.emit(_ok(purchased));
    await _settle();

    expect(current().state, PlanState.active);
    expect(current().unlocks, isTrue);
    expect(completed, 1);
    expect(await phone().purchaseEverSeen(), isTrue);
    expect((await phone().lastKnownPlan())!.state, PlanState.active);

    // Play says the same again, and the app comes back: no second snack.
    h.billing.emit(_ok(purchased));
    await _settle();
    _resume();
    await _settle();
    expect(completed, 1);
  });

  test('a pending purchase found purchased by a check fires pendingCompleted '
      'too; a new purchase from a buy does not', () async {
    await weekStarted(const Duration(days: 3));
    h.billing.owned = [_bought(PlanProduct.yearly, pending: true)];
    var completed = 0;
    await built();
    final sub = notifier().pendingCompleted.listen((_) => completed++);
    addTearDown(sub.cancel);
    await _settle();
    expect(current().state, PlanState.pending);

    h.billing.owned = [_bought(PlanProduct.yearly)];
    _resume();
    await _settle();
    expect(current().state, PlanState.active);
    expect(completed, 1);

    // A buy finished in Plans shows its own dialog (R15-11), not the snack.
    h.billing.owned = const [];
    await notifier().check();
    expect(current().state, PlanState.trial);
    final bought = [_bought(PlanProduct.monthly)];
    h.billing.owned = bought;
    await notifier().apply(_ok(bought));
    await _settle();
    expect(current().state, PlanState.active);
    expect(completed, 1);
  });

  test('pendingCompleted outlives a rebuild of the controller: a listener '
      'of the first build hears the payment that completes after it '
      '(R15-11)', () async {
    await weekStarted(const Duration(days: 3));
    h.billing.owned = [_bought(PlanProduct.yearly, pending: true)];
    await built();
    var completed = 0;
    final sub = notifier().pendingCompleted.listen((_) => completed++);
    addTearDown(sub.cancel);
    await _settle();
    expect(current().state, PlanState.pending);

    c().invalidate(entitlementControllerProvider);
    await built();
    await _settle();
    expect(current().state, PlanState.pending);

    h.billing.owned = [_bought(PlanProduct.yearly)];
    _resume();
    await _settle();

    expect(current().state, PlanState.active);
    expect(completed, 1);
  });

  test('apply(answer) after a buy emits active without waiting for a '
      'query', () async {
    await weekStarted(const Duration(days: 9));
    await built();
    await _settle();
    expect(current().state, PlanState.ended);
    final asked = h.billing.purchasesAsked;

    final bought = [_bought(PlanProduct.yearly)];
    h.billing
      ..owned = bought
      ..hold();
    await notifier().apply(_ok(bought));

    expect(current().state, PlanState.active);
    expect(current().product, PlanProduct.yearly);
    expect(current().unlocks, isTrue);
    expect(await phone().purchaseEverSeen(), isTrue);
    expect((await phone().lastKnownPlan())!.state, PlanState.active);

    // Then Play is asked, and agrees.
    await _settle();
    expect(h.billing.purchasesAsked, asked + 1);
    h.billing.release();
    await _settle();
    expect(current().state, PlanState.active);
    expect(current().confirmed, isTrue);
  });

  test('apply: a cancelled or failed buy, or an ok one with nothing in it, '
      'changes nothing', () async {
    await weekStarted(const Duration(days: 9));
    await built();
    await _settle();
    expect(current().state, PlanState.ended);
    final recorded = await _raw(
      h.media.db,
      PhoneStateRepository.lastKnownPlanKey,
    );

    for (final status in [
      BillingStatus.userCancelled,
      BillingStatus.error,
      BillingStatus.busy,
      BillingStatus.unavailable,
    ]) {
      await notifier().apply(
        PlayPurchases(status: status, purchases: [_bought(PlanProduct.yearly)]),
      );
      await _settle();
      expect(current().state, PlanState.ended, reason: '$status');
    }
    await notifier().apply(_ok(const []));
    await _settle();
    expect(current().state, PlanState.ended);
    expect(await phone().purchaseEverSeen(), isFalse);
    expect(
      await _raw(h.media.db, PhoneStateRepository.lastKnownPlanKey),
      recorded,
    );
  });

  test("a check's answer that Play gave before a buy was applied does not "
      'undo the buy', () async {
    await weekStarted(const Duration(days: 9));
    await built();
    await _settle();
    expect(current().state, PlanState.ended);

    // A resume's check asks Play, which answers "nothing" late.
    h.billing.hold();
    _resume();
    await _settle();
    // Meanwhile the purchase sheet answers.
    final bought = [_bought(PlanProduct.monthly)];
    await notifier().apply(_ok(bought));
    expect(current().state, PlanState.active);
    h.billing.owned = bought;

    h.billing.release();
    await _settle();
    expect(current().state, PlanState.active);
  });

  test('afterFirstCheck waits for Play, and is bounded by '
      'firstCheckLimit (F17)', () async {
    await weekStarted(const Duration(days: 9));
    h.billing
      ..owned = [_bought(PlanProduct.monthly)]
      ..hold();
    final first = await built();
    expect(first.state, PlanState.ended);

    var waited = false;
    Entitlement? answer;
    unawaited(
      notifier().afterFirstCheck().then((e) {
        waited = true;
        answer = e;
      }),
    );
    await _settle();
    expect(waited, isFalse);

    h.billing.release();
    await _settle();
    expect(waited, isTrue);
    expect(answer!.state, PlanState.active);
    expect(answer!.confirmed, isTrue);

    // Once Play has answered, it answers at once.
    expect((await notifier().afterFirstCheck()).confirmed, isTrue);
  });

  test('afterFirstCheck gives up after firstCheckLimit when Play never '
      'answers', () {
    fakeAsync((async) {
      unawaited(weekStarted(const Duration(days: 9)));
      async.elapse(Duration.zero);
      h.billing.hold();
      unawaited(built());
      async.elapse(Duration.zero);

      Entitlement? answer;
      unawaited(notifier().afterFirstCheck().then((e) => answer = e));
      async.elapse(firstCheckLimit - const Duration(milliseconds: 1));
      expect(answer, isNull);
      async.elapse(const Duration(milliseconds: 1));
      expect(answer!.state, PlanState.ended);
      expect(answer!.confirmed, isFalse);
      h.billing.release();
      async.elapse(Duration.zero);
      c().dispose();
    });
  });

  test('afterCheck asks Play itself and waits for that check, whatever else '
      'listens to a resume (Plans once on a resume, D-237)', () async {
    await weekStarted(const Duration(days: 9));
    await built();
    await _settle();
    expect(current().state, PlanState.ended);
    // It asks Play itself, so it never depends on another listener's check.
    final asked = h.billing.purchasesAsked;
    expect((await notifier().afterCheck()).state, PlanState.ended);
    expect(h.billing.purchasesAsked, asked + 1);

    // The phone has a plan on another path; a resume checks, Play is slow.
    h.billing
      ..owned = [_bought(PlanProduct.monthly)]
      ..hold();
    _resume();
    await _settle();
    Entitlement? answer;
    unawaited(notifier().afterCheck().then((e) => answer = e));
    await _settle();
    expect(answer, isNull, reason: 'the check is still running');

    h.billing.release();
    await _settle();
    expect(answer!.state, PlanState.active);
  });

  test('logs hold states and counts only', () async {
    final records = _record();
    await weekStarted(const Duration(days: 9));
    h.billing.owned = [
      _bought(PlanProduct.yearly, at: DateTime.utc(2026, 10, 1, 7, 6, 5)),
      _bought(PlanProduct.monthly, pending: true),
    ];
    await built();
    await _settle();
    h.billing.purchasesStatus = BillingStatus.unavailable;
    _resume();
    await _settle();
    await notifier().apply(_ok([_bought(PlanProduct.monthly)]));
    await _settle();

    final lines = [
      for (final r in records)
        if (r.loggerName == 'entitlement') r.message,
    ];
    expect(lines, isNotEmpty);
    expect(lines.any((l) => l.contains('active')), isTrue);
    expect(lines.any((l) => l.contains('confirmed')), isTrue);
    expect(lines.any((l) => l.contains('unavailable')), isTrue);
    expect(lines.any((l) => l.contains('2 purchases')), isTrue);
    for (final line in lines) {
      expect(line, isNot(contains('taketray_')));
      expect(line, isNot(contains('2026')));
      expect(line, isNot(contains('PlayPurchase')));
      expect(line, isNot(contains('LastKnownPlan')));
      // No time, no id: a number in a line is a small count.
      for (final n in RegExp(r'\d+').allMatches(line)) {
        expect(int.parse(n.group(0)!), lessThan(100), reason: line);
      }
    }
  });

  testApp('the practice container: unlocked with the real week ended, and '
      'Play never asked', (tester) async {
    // The phone of the practice tests: 360 x 800 dp, with the editors.
    FakeVideoPlayerPlatform.install();
    tester.view
      ..physicalSize = const Size(360, 800) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final vm = VmHarness(now: _t0);
    vm.editors.installed = {
      for (final editor in EditorApp.values) editor.packageName: true,
    };
    await tester.runAsync(
      () => vm.media.phoneState.touchPlanClock(
        _t0.subtract(const Duration(days: 30)),
      ),
    );
    final p = await PracticeHarness.pump(tester, vm: vm);
    final real = (await tester.runAsync(
      () =>
          p.real.read(entitlementControllerProvider.notifier).afterFirstCheck(),
    ))!;
    expect(real.state, PlanState.ended);
    expect(real.unlocks, isFalse);
    final asked = vm.billing.purchasesAsked;

    await p.start(tester);
    final practice = p.practice;
    expect(
      practice.read(entitlementControllerProvider.notifier),
      isA<PracticeEntitlement>(),
    );
    final inside = (await tester.runAsync(
      () => practice.read(entitlementControllerProvider.future),
    ))!;
    expect(inside.unlocks, isTrue);
    expect(inside.weekOver, isFalse);
    expect(practice.read(practiceModeProvider), isTrue);
    final standIn = practice.read(billingBridgeProvider);
    expect(standIn, isA<PracticeBillingBridge>());
    // Practice asks and buys nothing, of the real Play or its stand-in.
    final controller = practice.read(entitlementControllerProvider.notifier);
    await tester.runAsync(() async {
      await controller.check();
      await controller.apply(_ok([_bought(PlanProduct.yearly)]));
    });
    await p.settle(tester);
    expect(practice.read(entitlementControllerProvider).value!.unlocks, isTrue);
    await p.runWholeGuide(tester);
    expect((standIn as PracticeBillingBridge).refused, isEmpty);
    expect(vm.billing.purchasesAsked, asked);
    expect(vm.billing.bought, isEmpty);
  });

  testApp("a resume during a practice run writes no plan key; the run's end "
      'checks once (F16)', (tester) async {
    final vm = VmHarness(now: _t0);
    final p = await PracticeHarness.pump(tester, vm: vm);
    final db = vm.media.db;
    Future<Map<String, String?>> planRows() async => {
      for (final key in [
        PhoneStateRepository.freeWeekStartedAtKey,
        PhoneStateRepository.latestSeenAtKey,
        PhoneStateRepository.lastKnownPlanKey,
        PhoneStateRepository.purchaseEverSeenKey,
      ])
        key: await _raw(db, key),
    };
    final before = (await tester.runAsync(planRows))!;
    expect(before[PhoneStateRepository.lastKnownPlanKey], isNotNull);
    final asked = vm.billing.purchasesAsked;

    await p.start(tester);
    // Time passes, Play now knows a plan, and the person leaves the app and
    // comes back mid-run.
    vm.media.clock.advance(const Duration(minutes: 3));
    vm.billing.owned = [_bought(PlanProduct.monthly)];
    _resume();
    await p.settle(tester);
    vm.billing.emit(_ok(vm.billing.owned));
    await p.settle(tester);
    _resume();
    await p.settle(tester);

    expect(await tester.runAsync(planRows), before);
    expect(vm.billing.purchasesAsked, asked);

    await p.end(tester, PracticeEnd.skip);
    await p.settle(tester);

    expect(vm.billing.purchasesAsked, asked + 1);
    final after = (await tester.runAsync(planRows))!;
    expect(
      after[PhoneStateRepository.latestSeenAtKey],
      '${_t0.add(const Duration(minutes: 3)).millisecondsSinceEpoch}',
    );
    expect(
      (await tester.runAsync(vm.media.phoneState.lastKnownPlan))!.state,
      PlanState.active,
    );
    expect(
      p.real.read(entitlementControllerProvider).value!.state,
      PlanState.active,
    );
  });

  testWidgets('pumpScreen gives a fixed entitlement: unlocked, no Play, no '
      'timer (F10)', (tester) async {
    final container = await pumpScreen(tester, const SizedBox());
    expect(
      container.read(entitlementControllerProvider.notifier),
      isA<FixedEntitlement>(),
    );
    final entitlement = await container.read(
      entitlementControllerProvider.future,
    );
    expect(entitlement.state, PlanState.trial);
    expect(entitlement.unlocks, isTrue);

    final ended = await pumpScreen(
      tester,
      const SizedBox(),
      entitlement: fixedEntitlement(PlanState.ended),
    );
    expect(
      (await ended.read(entitlementControllerProvider.future)).unlocks,
      isFalse,
    );
  });
}
