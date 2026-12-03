import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/core/guarded.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/entitlement.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/practice_guide/view_models/practice_run.dart';
import 'package:taketray/platform/billing_bridge.dart';

part 'entitlement_controller.g.dart';

// States, product names (monthly, yearly), statuses, counts and error types
// only: never a time, a date or anything of a purchase (D-10).
final Logger _log = Logger('entitlement');

/// How long a caller that must not lock a payer waits for Google Play's
/// first answer of the session before it decides on what it has (F17): the
/// gate (Task 10) when the entitlement it has is locked and unconfirmed, and
/// Plans-once (Task 12).
// style-check: allow a time limit on Play's first answer, not motion
const Duration firstCheckLimit = Duration(seconds: 3);

/// The events of a pending payment that completed (R15-11), kept apart from
/// the controller so a rebuild of the controller (a debug invalidate, a retry
/// policy, a later `ref.watch` in its `build`) never closes the stream the
/// moments host listens to for good (D-241). The controller adds to it; the
/// provider owns and closes it.
@Riverpod(keepAlive: true)
StreamController<void> pendingCompletedEvents(Ref ref) {
  final events = StreamController<void>.broadcast();
  ref.onDispose(() => unawaited(events.close()));
  return events;
}

/// What the person has, for the whole app (D-230, building D-170 decisions 1
/// and 5): the one place that asks Google Play and the one entitlement every
/// lock reads.
///
/// - **Start:** [build] touches the free week's clock (the first launch of
///   this build starts the week, R15-6), reads the last known plan and
///   whether a purchase was ever seen, and answers at once with the
///   provisional entitlement (`entitlementOf` with no answer from Play: a
///   last known plan of any age stands in for a payer). Then it checks in
///   the background.
/// - **When Play is asked:** at start, on every resume (an
///   [AppLifecycleListener]), on every change Play reports
///   (`BillingBridge.changes`) and after [apply]. One check at a time: a
///   check asked for while one runs costs one more after it, never two (as
///   `BackgroundSync`).
/// - **A check** touches the clock again (so a debug switch's new week is
///   seen, F20), asks Play for the purchases and, on an ok answer, works the
///   entitlement out with it, emits it, records it (`recordPlanCheck`) and
///   marks a purchase seen when the answer holds a purchased one (never a
///   pending one, R15-5). Any other answer keeps what it has: the last
///   answer of this session, else the last known plan, else the clock.
/// - **Without Play:** a timer at the end of the free week works the
///   entitlement out again from what it has, so the lock arrives at the end
///   instant without a restart; it writes nothing.
/// - **A pending payment that completes later** (found by a check or a
///   change) fires [pendingCompleted] once (R15-11). A purchase from the
///   Plans flow ([apply]) does not: Plans shows its own dialog.
/// - **Practice (F16):** while a practice run is on, nothing is written to
///   the person's database: resumes, changes and checks wait, and the run's
///   end does one check. The end-of-week timer still works it out again.
@Riverpod(keepAlive: true, retry: noRetry)
class EntitlementController extends _$EntitlementController {
  // What the entitlement is worked out from.
  DateTime? _startedAt;
  DateTime? _latestSeenAt;
  LastKnownPlan? _lastKnown;
  bool _seen = false;
  bool _seenStored = false;

  /// Play's last ok answer in this session; null until one comes.
  List<PlayPurchase>? _play;

  Timer? _weekEnd;
  AppLifecycleListener? _lifecycle;
  StreamSubscription<PlayPurchases>? _changes;

  /// The check loop: running, and asked for one more pass.
  Completer<void>? _idle;
  bool _again = false;

  /// A check or a write waits for the practice run to end.
  bool _deferred = false;

  /// How many purchase answers [apply] has taken: a check whose answer was
  /// asked before the latest one is set aside (a newer check follows).
  int _applied = 0;

  /// Completes when the session's first check has ended, whatever Play said.
  Completer<void>? _firstCheck;

  @override
  Future<Entitlement> build() async {
    final first = _firstCheck = Completer<void>();
    _play = null;
    _deferred = false;
    ref
      ..onDispose(() {
        _weekEnd?.cancel();
        _weekEnd = null;
        _lifecycle?.dispose();
        _lifecycle = null;
        unawaited(_changes?.cancel());
        _changes = null;
        if (!first.isCompleted) first.complete();
      })
      ..listen<PracticeRun?>(practiceRunnerProvider, (was, run) {
        if (was == null || run != null || !_deferred) return;
        _deferred = false;
        _log.info('The practice run ended: checking now');
        unawaited(_request());
      });
    _changes = ref.read(billingBridgeProvider).changes.listen(
      (change) {
        _log.info('Play changed the purchases (${change.status.name})');
        unawaited(_request());
      },
      onError: (Object error) =>
          _log.warning('Following Play failed: ${error.runtimeType}'),
    );
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_request()));

    await _touch();
    final phone = ref.read(phoneStateRepositoryProvider);
    await guarded(_log, 'Reading the plan', () async {
      _lastKnown = await phone.lastKnownPlan();
      _seen = _seenStored = await phone.purchaseEverSeen();
    });
    final provisional = _evaluate();
    _arm(provisional);
    _logState('Before Play answers', provisional);
    // After this build has given its value: a check sets the state.
    scheduleMicrotask(
      () => unawaited(
        _request().whenComplete(() {
          if (!first.isCompleted) first.complete();
        }),
      ),
    );
    return provisional;
  }

  /// Asks Play for the purchases now (or after the check that runs, or when
  /// the practice run ends) and completes when that is done. It never
  /// throws: a failure keeps what the controller has, logged by status.
  Future<void> check() => _request();

  /// A purchases list from buy() or restore, taken as an ok answer of Play:
  /// emitted at once, recorded, a purchase marked seen when one is
  /// purchased; then Play is asked for the full list. Any other status, or
  /// ok with nothing in it (a buy where nothing was bought), changes nothing.
  Future<void> apply(PlayPurchases answer) async {
    try {
      await future;
    } on Object {
      return;
    }
    if (!ref.mounted) return;
    if (answer.status != BillingStatus.ok) {
      _log.info('Nothing to apply: ${answer.status.name}');
      return;
    }
    if (answer.purchases.isEmpty) {
      _log.info('Nothing to apply: no purchase');
    } else {
      _applied++;
      await _take(answer.purchases, completesPending: false);
    }
    unawaited(_request());
  }

  /// Fires once each time a pending purchase becomes purchased (R15-11). The
  /// stream outlives a rebuild of this controller.
  Stream<void> get pendingCompleted =>
      ref.read(pendingCompletedEventsProvider).stream;

  /// The entitlement once Play has answered this session's first check (or
  /// that check ended without an answer), or after [limit], whichever comes
  /// first (F17). An entitlement already confirmed answers at once.
  Future<Entitlement> afterFirstCheck({
    Duration limit = firstCheckLimit,
  }) async {
    final now = await future;
    if (now.confirmed) return now;
    final first = _firstCheck;
    if (first != null && !first.isCompleted) {
      await first.future.timeout(
        limit,
        onTimeout: () =>
            _log.info('Play did not answer within ${limit.inSeconds} s'),
      );
    }
    return state.value ?? now;
  }

  /// The entitlement once the check that runs now has ended, or after
  /// [limit], whichever comes first (Plans once on a resume, F17). With no
  /// check running it asks Play itself, so it never depends on which
  /// listener of the resume came first.
  Future<Entitlement> afterCheck({Duration limit = firstCheckLimit}) async {
    final now = await future;
    await (_idle?.future ?? _request()).timeout(
      limit,
      onTimeout: () =>
          _log.info('The check did not end within ${limit.inSeconds} s'),
    );
    return state.value ?? now;
  }

  bool get _practiceOn => ref.read(practiceRunnerProvider) != null;

  DateTime _now() => ref.read(clockProvider).now();

  /// Starts the check loop, or asks the running one for one more pass.
  Future<void> _request() {
    if (!ref.mounted) return Future<void>.value();
    if (_practiceOn) {
      if (!_deferred) _log.info('A check waits for the practice run to end');
      _deferred = true;
      return Future<void>.value();
    }
    final running = _idle;
    if (running != null) {
      _again = true;
      return running.future;
    }
    final idle = _idle = Completer<void>();
    unawaited(_loop(idle));
    return idle.future;
  }

  Future<void> _loop(Completer<void> idle) async {
    try {
      do {
        _again = false;
        await _checkOnce();
      } while (_again && ref.mounted);
    } finally {
      _idle = null;
      idle.complete();
    }
  }

  Future<void> _checkOnce() async {
    try {
      await future;
    } on Object {
      return;
    }
    if (!ref.mounted) return;
    await _touch();
    if (!ref.mounted) return;
    final applied = _applied;
    final answer = await _askPlay();
    if (!ref.mounted) return;
    if (answer.status != BillingStatus.ok) {
      _log.info('Play answered ${answer.status.name}: keeping what is known');
      // The touch may have moved the clock (a resume, a debug switch).
      _emit(_evaluate());
      return;
    }
    if (applied != _applied) {
      _log.info('An answer older than a purchase is set aside');
      return;
    }
    await _take(answer.purchases, completesPending: true);
  }

  Future<PlayPurchases> _askPlay() async {
    try {
      return await ref.read(billingBridgeProvider).purchases();
    } on Object catch (error) {
      _log.warning('Asking Play failed: ${error.runtimeType}');
      return const PlayPurchases(status: BillingStatus.error, purchases: []);
    }
  }

  /// Moves the free week's clock to now and keeps what is stored (in a
  /// practice run, only reads it). A failure keeps what was read before.
  Future<void> _touch() async {
    final phone = ref.read(phoneStateRepositoryProvider);
    try {
      if (_practiceOn) {
        final stored = await phone.planClock();
        _startedAt = stored.startedAt;
        _latestSeenAt = stored.latestSeenAt;
        _deferred = true;
      } else {
        final stored = await phone.touchPlanClock(_now());
        _startedAt = stored.startedAt;
        _latestSeenAt = stored.latestSeenAt;
      }
    } on Object catch (error) {
      _log.warning('Touching the plan clock failed: ${error.runtimeType}');
    }
  }

  /// Takes Play's ok answer [purchases]: works the entitlement out, emits
  /// it, fires [pendingCompleted] when [completesPending] and a pending
  /// payment became a plan, and records it.
  Future<void> _take(
    List<PlayPurchase> purchases, {
    required bool completesPending,
  }) async {
    final before = state.value;
    _play = List.unmodifiable(purchases);
    // R15-5: only a purchased one is "a purchase was seen", never a pending.
    if (purchases.any((p) => !p.pending)) _seen = true;
    final waiting = purchases.where((p) => p.pending).length;
    _log.info(
      'Play answered ok: ${purchases.length} purchases, $waiting pending',
    );
    final entitlement = _evaluate();
    _emit(entitlement);
    if (completesPending &&
        before?.state == PlanState.pending &&
        (entitlement.state == PlanState.active ||
            entitlement.state == PlanState.cancelled)) {
      _log.info('A pending payment completed');
      final completed = ref.read(pendingCompletedEventsProvider);
      if (!completed.isClosed) completed.add(null);
    }
    await _record(entitlement);
  }

  /// Records [entitlement] as the last known plan, and a purchase as seen,
  /// unless a practice run is on (then the run's end checks and records).
  Future<void> _record(Entitlement entitlement) async {
    if (_practiceOn) {
      _deferred = true;
      return;
    }
    final phone = ref.read(phoneStateRepositoryProvider);
    final plan = LastKnownPlan(
      state: entitlement.state,
      product: entitlement.product,
      checkedAt: ref.read(clockProvider).storedNow(),
    );
    final known = _lastKnown;
    if (known == null ||
        known.state != plan.state ||
        known.product != plan.product ||
        known.checkedAt != plan.checkedAt) {
      await guarded(_log, 'Recording the plan check', () async {
        await phone.recordPlanCheck(plan);
        _lastKnown = plan;
      });
    }
    if (_seen && !_seenStored) {
      await guarded(_log, 'Marking a purchase seen', () async {
        await phone.markPurchaseSeen();
        _seenStored = true;
      });
    }
  }

  Entitlement _evaluate() => entitlementOf(
    now: _now(),
    trialStartedAt: _startedAt,
    latestSeenAt: _latestSeenAt,
    play: _play,
    purchaseEverSeen: _seen,
    lastKnown: _lastKnown,
  );

  void _emit(Entitlement entitlement) {
    if (!ref.mounted) return;
    state = AsyncData(entitlement);
    _arm(entitlement);
    _logState('Now', entitlement);
  }

  /// A timer at the end of the free week while it is on (it is cancelled
  /// with the controller).
  void _arm(Entitlement entitlement) {
    _weekEnd?.cancel();
    _weekEnd = null;
    final week = entitlement.freeWeek;
    if (!week.isOn(entitlement.seenAt)) return;
    final wait = week.endsAt.difference(_now());
    _weekEnd = Timer(wait.isNegative ? Duration.zero : wait, _onWeekEnd);
  }

  void _onWeekEnd() {
    _weekEnd = null;
    if (!ref.mounted) return;
    _log.info('The free week ends: working it out again');
    _emit(_evaluate());
  }

  void _logState(String when, Entitlement e) => _log.info(
    '$when: ${e.state.name}, ${e.product?.name ?? 'no plan'}, '
    '${e.confirmed ? 'confirmed' : 'not confirmed'}, '
    '${e.unlocks ? 'unlocked' : 'locked'}',
  );
}

/// The practice's entitlement (R15-14, R14-15): a free week that starts at
/// [now], so it unlocks everything whatever the person's own plan is. It
/// counts as confirmed, so nothing ever waits for Play.
Entitlement practiceEntitlement(DateTime now) => Entitlement(
  state: PlanState.trial,
  product: null,
  freeWeek: FreeWeek(now.toUtc()),
  seenAt: now.toUtc(),
  confirmed: true,
);

/// The practice container's controller (D-230): builds
/// [practiceEntitlement]; it never asks Play, arms no timer, writes nothing,
/// and `check` and `apply` do nothing.
class PracticeEntitlement extends EntitlementController {
  @override
  Future<Entitlement> build() async =>
      practiceEntitlement(ref.read(clockProvider).now());

  @override
  Future<void> check() async {}

  @override
  Future<void> apply(PlayPurchases answer) async {}
}
