import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/entitlement.dart';
import 'package:taketray/domain/rules/free_week.dart';

/// The week of the handoff's prototype, in UTC instants (no zone is involved:
/// `entitlementOf` only compares instants; the local-date days are the free
/// week's, tested in free_week_test.dart).
final DateTime _start = DateTime.utc(2026, 10, 9, 12);
final DateTime _end = _start.add(freeWeekLength); // Fri 16 Oct 12:00 UTC

DateTime get _day3 => _start.add(const Duration(days: 2, hours: 3));
DateTime get _afterWeek => _end.add(const Duration(days: 2));

PlayPurchase _bought(
  PlanProduct product, {
  bool renewing = true,
  bool pending = false,
  DateTime? at,
}) => PlayPurchase(
  product: product,
  pending: pending,
  autoRenewing: renewing,
  purchasedAt: at ?? _start.add(const Duration(days: 2)),
);

Entitlement _of({
  DateTime? now,
  DateTime? start,
  DateTime? latestSeenAt,
  List<PlayPurchase>? play = const [],
  bool everSeen = false,
  LastKnownPlan? lastKnown,
}) => entitlementOf(
  now: now ?? _day3,
  trialStartedAt: start ?? _start,
  latestSeenAt: latestSeenAt,
  play: play,
  purchaseEverSeen: everSeen,
  lastKnown: lastKnown,
);

LastKnownPlan _known(
  PlanState state,
  DateTime checkedAt, [
  PlanProduct? product,
]) => LastKnownPlan(state: state, product: product, checkedAt: checkedAt);

void main() {
  group('the products', () {
    test('ids and lookup', () {
      expect(PlanProduct.monthly.productId, 'taketray_monthly');
      expect(PlanProduct.yearly.productId, 'taketray_yearly');
      expect(PlanProduct.ofId('taketray_monthly'), PlanProduct.monthly);
      expect(PlanProduct.ofId('taketray_yearly'), PlanProduct.yearly);
      expect(PlanProduct.ofId('taketray_weekly'), isNull);
      expect(PlanProduct.ofId(''), isNull);
    });

    test("the states and the Plans origins are the handoff's", () {
      expect(PlanState.values.map((s) => s.name), [
        'trial',
        'active',
        'cancelled',
        'pending',
        'lapsed',
        'ended',
      ]);
      expect(PlansFrom.values.map((s) => s.name), [
        'settings',
        'offer',
        'banner',
        'reminder',
        'locked',
        'ended',
      ]);
    });
  });

  group('Play answered', () {
    test('no purchase, day 3: trial, unlocks', () {
      final e = _of();
      expect(e.state, PlanState.trial);
      expect(e.product, isNull);
      expect(e.unlocks, isTrue);
      expect(e.weekOver, isFalse);
    });

    test('no purchase, the instant the week ends: ended, locked', () {
      final e = _of(now: _end);
      expect(e.state, PlanState.ended);
      expect(e.unlocks, isFalse);
      expect(e.weekOver, isTrue);
      // One microsecond earlier it is still the free week.
      final before = _of(now: _end.subtract(const Duration(microseconds: 1)));
      expect(before.state, PlanState.trial);
      expect(before.unlocks, isTrue);
    });

    test('purchased and renewing: active', () {
      final e = _of(play: [_bought(PlanProduct.monthly)]);
      expect(e.state, PlanState.active);
      expect(e.product, PlanProduct.monthly);
      expect(e.unlocks, isTrue);
      expect(e.weekOver, isFalse);
    });

    test('purchased and renewing, long after the week: active, unlocks', () {
      final e = _of(
        now: _afterWeek,
        play: [_bought(PlanProduct.yearly)],
        everSeen: true,
      );
      expect(e.state, PlanState.active);
      expect(e.product, PlanProduct.yearly);
      expect(e.unlocks, isTrue);
      expect(e.weekOver, isFalse);
    });

    test('purchased, not renewing: cancelled, unlocks', () {
      final e = _of(
        now: _afterWeek,
        play: [_bought(PlanProduct.yearly, renewing: false)],
      );
      expect(e.state, PlanState.cancelled);
      expect(e.product, PlanProduct.yearly);
      expect(e.unlocks, isTrue);
      expect(e.weekOver, isFalse);
    });

    test('two purchased, the renewing one wins; both renewing: yearly; '
        'neither: the later', () {
      final early = _start.add(const Duration(days: 1));
      final late = _start.add(const Duration(days: 3));

      // The monthly renews, the yearly does not (a plan change overlapping).
      var e = _of(
        play: [
          _bought(PlanProduct.monthly, at: early),
          _bought(PlanProduct.yearly, renewing: false, at: late),
        ],
      );
      expect((e.state, e.product), (PlanState.active, PlanProduct.monthly));
      // The same, in the other order.
      e = _of(
        play: [
          _bought(PlanProduct.yearly, renewing: false, at: late),
          _bought(PlanProduct.monthly, at: early),
        ],
      );
      expect((e.state, e.product), (PlanState.active, PlanProduct.monthly));

      // Both renew: yearly, whichever is later and whichever comes first.
      e = _of(
        play: [
          _bought(PlanProduct.yearly, at: early),
          _bought(PlanProduct.monthly, at: late),
        ],
      );
      expect((e.state, e.product), (PlanState.active, PlanProduct.yearly));
      e = _of(
        play: [
          _bought(PlanProduct.monthly, at: late),
          _bought(PlanProduct.yearly, at: early),
        ],
      );
      expect((e.state, e.product), (PlanState.active, PlanProduct.yearly));

      // Neither renews: the later purchase.
      e = _of(
        play: [
          _bought(PlanProduct.yearly, renewing: false, at: early),
          _bought(PlanProduct.monthly, renewing: false, at: late),
        ],
      );
      expect((e.state, e.product), (PlanState.cancelled, PlanProduct.monthly));
      e = _of(
        play: [
          _bought(PlanProduct.monthly, renewing: false, at: late),
          _bought(PlanProduct.yearly, renewing: false, at: early),
        ],
      );
      expect((e.state, e.product), (PlanState.cancelled, PlanProduct.monthly));
      e = _of(
        play: [
          _bought(PlanProduct.monthly, renewing: false, at: early),
          _bought(PlanProduct.yearly, renewing: false, at: late),
        ],
      );
      expect((e.state, e.product), (PlanState.cancelled, PlanProduct.yearly));
    });

    test('purchased and pending together: the purchased one', () {
      final e = _of(
        now: _afterWeek,
        play: [
          _bought(PlanProduct.monthly, pending: true),
          _bought(PlanProduct.yearly, renewing: false),
        ],
      );
      expect((e.state, e.product), (PlanState.cancelled, PlanProduct.yearly));
      final f = _of(
        play: [
          _bought(PlanProduct.yearly, pending: true),
          _bought(PlanProduct.monthly),
        ],
      );
      expect((f.state, f.product), (PlanState.active, PlanProduct.monthly));
    });

    test('pending within the week: pending, unlocks', () {
      final e = _of(play: [_bought(PlanProduct.yearly, pending: true)]);
      expect(e.state, PlanState.pending);
      expect(e.product, PlanProduct.yearly);
      expect(e.unlocks, isTrue);
      expect(e.weekOver, isFalse);
    });

    test('pending after the week: pending, locked', () {
      final e = _of(
        now: _afterWeek,
        play: [_bought(PlanProduct.monthly, pending: true)],
      );
      expect(e.state, PlanState.pending);
      expect(e.product, PlanProduct.monthly);
      expect(e.unlocks, isFalse);
      expect(e.weekOver, isTrue);
    });

    test(
      'none after one was seen: trial while the week is on, lapsed after it',
      () {
        final during = _of(everSeen: true);
        expect(during.state, PlanState.trial);
        expect(during.unlocks, isTrue);
        expect(during.weekOver, isFalse);
        final after = _of(now: _afterWeek, everSeen: true);
        expect(after.state, PlanState.lapsed);
        expect(after.product, isNull);
        expect(after.unlocks, isFalse);
        expect(after.weekOver, isTrue);
      },
    );

    test(
      'a declined pending, never purchased, after the week: ended, not lapsed',
      () {
        // R15-5: the pending payment was declined, so Play now lists nothing,
        // and a pending one never counted as "a purchase was seen".
        final e = _of(now: _afterWeek);
        expect(e.state, PlanState.ended);
        // Even when the last known plan was that pending one (it was declined
        // after the last check): the person never had a plan.
        final withPending = _of(
          now: _afterWeek,
          lastKnown: _known(
            PlanState.pending,
            _afterWeek.subtract(const Duration(days: 1)),
            PlanProduct.yearly,
          ),
        );
        expect(withPending.state, PlanState.ended);
        expect(withPending.unlocks, isFalse);
        expect(e.unlocks, isFalse);
      },
    );

    test('Play answered with an empty list overrides a last known active', () {
      final e = _of(
        now: _afterWeek,
        everSeen: true,
        lastKnown: _known(
          PlanState.active,
          _afterWeek.subtract(const Duration(days: 1)),
          PlanProduct.yearly,
        ),
      );
      expect(e.state, PlanState.lapsed);
      expect(e.unlocks, isFalse);
      // Also inside the week: the empty answer is the clock.
      final f = _of(
        lastKnown: _known(PlanState.active, _start, PlanProduct.monthly),
      );
      expect(f.state, PlanState.trial);
    });
  });

  group('Play not answered', () {
    test('last known active 30 days ago: active, unlocks', () {
      final now = _afterWeek.add(const Duration(days: 30));
      final e = _of(
        now: now,
        play: null,
        everSeen: true,
        lastKnown: _known(
          PlanState.active,
          now.subtract(const Duration(days: 30)),
          PlanProduct.yearly,
        ),
      );
      expect((e.state, e.product), (PlanState.active, PlanProduct.yearly));
      expect(e.unlocks, isTrue);
      expect(e.weekOver, isFalse);
      expect(e.confirmed, isFalse);
    });

    test(
      'last known active a year ago: still active (a payer is never locked)',
      () {
        final now = _afterWeek.add(const Duration(days: 400));
        final e = _of(
          now: now,
          play: null,
          lastKnown: _known(
            PlanState.active,
            now.subtract(const Duration(days: 400)),
            PlanProduct.monthly,
          ),
        );
        expect((e.state, e.unlocks), (PlanState.active, true));
      },
    );

    test('last known cancelled 8 days ago: cancelled, unlocks', () {
      final now = _afterWeek.add(const Duration(days: 20));
      final e = _of(
        now: now,
        play: null,
        lastKnown: _known(
          PlanState.cancelled,
          now.subtract(const Duration(days: 8)),
          PlanProduct.monthly,
        ),
      );
      expect((e.state, e.product), (PlanState.cancelled, PlanProduct.monthly));
      expect(e.unlocks, isTrue);
    });

    test('last known pending 6 days ago: pending; 8 days ago: the clock', () {
      final now = _afterWeek.add(const Duration(days: 20));
      final six = _of(
        now: now,
        play: null,
        everSeen: true,
        lastKnown: _known(
          PlanState.pending,
          now.subtract(const Duration(days: 6)),
          PlanProduct.yearly,
        ),
      );
      expect((six.state, six.product), (PlanState.pending, PlanProduct.yearly));
      expect(six.unlocks, isFalse);
      expect(six.weekOver, isTrue);

      final eight = _of(
        now: now,
        play: null,
        everSeen: true,
        lastKnown: _known(
          PlanState.pending,
          now.subtract(const Duration(days: 8)),
          PlanProduct.yearly,
        ),
      );
      expect(eight.state, PlanState.lapsed);
      expect(eight.product, isNull);

      final neverPaid = _of(
        now: now,
        play: null,
        lastKnown: _known(
          PlanState.pending,
          now.subtract(const Duration(days: 8)),
          PlanProduct.yearly,
        ),
      );
      expect(neverPaid.state, PlanState.ended);
    });

    test('the window is exactly 7 days: at 7 days the clock answers', () {
      expect(lastKnownWindow, const Duration(days: 7));
      final now = _afterWeek.add(const Duration(days: 20));
      LastKnownPlan at(Duration age) =>
          _known(PlanState.pending, now.subtract(age), PlanProduct.monthly);
      expect(
        _of(
          now: now,
          play: null,
          lastKnown: at(lastKnownWindow - const Duration(microseconds: 1)),
        ).state,
        PlanState.pending,
      );
      expect(
        _of(now: now, play: null, lastKnown: at(lastKnownWindow)).state,
        PlanState.ended,
      );
    });

    test(
      'nothing known, day 3: trial; after the week, seen before: lapsed',
      () {
        final trial = _of(play: null);
        expect(trial.state, PlanState.trial);
        expect(trial.unlocks, isTrue);
        expect(trial.confirmed, isFalse);

        final lapsed = _of(now: _afterWeek, play: null, everSeen: true);
        expect(lapsed.state, PlanState.lapsed);
        expect(lapsed.unlocks, isFalse);

        final ended = _of(now: _afterWeek, play: null);
        expect(ended.state, PlanState.ended);
      },
    );

    test('last known lapsed, ended or trial: the clock decides', () {
      for (final state in [
        PlanState.lapsed,
        PlanState.ended,
        PlanState.trial,
      ]) {
        final during = _of(play: null, lastKnown: _known(state, _start));
        expect(during.state, PlanState.trial, reason: '$state inside the week');
        final after = _of(
          now: _afterWeek,
          play: null,
          everSeen: true,
          lastKnown: _known(state, _end),
        );
        expect(after.state, PlanState.lapsed, reason: '$state after the week');
      }
    });

    test('a last known pending inside the week is pending, and unlocks', () {
      final e = _of(
        play: null,
        lastKnown: _known(PlanState.pending, _day3, PlanProduct.monthly),
      );
      expect(e.state, PlanState.pending);
      expect(e.unlocks, isTrue);
    });
  });

  group('the clock', () {
    test(
      'the clock moved back a month: latestSeenAt counts, the week stays ended',
      () {
        final seen = _afterWeek;
        final e = _of(
          now: seen.subtract(const Duration(days: 30)), // back inside the week
          latestSeenAt: seen,
        );
        expect(e.state, PlanState.ended);
        expect(e.unlocks, isFalse);
        expect(e.seenAt, seen);
      },
    );

    test('the clock moved forward then back: the week stays ended '
        '(the accepted cost)', () {
      // The person set the date forward a month and opened TakeTray (that
      // reading became latestSeenAt), then set it back to day 3. The week
      // stays over; a person who did that to themselves reinstalls to
      // restart it (D-227).
      final forward = _start.add(const Duration(days: 30));
      final first = _of(now: forward);
      expect(first.state, PlanState.ended);
      final back = _of(now: _day3, latestSeenAt: first.seenAt);
      expect(back.state, PlanState.ended);
      expect(back.seenAt, forward);
      expect(back.freeWeek.isOn(back.seenAt), isFalse);
    });

    test(
      'a latestSeenAt in the past changes nothing: seenAt is the later one',
      () {
        final e = _of(latestSeenAt: _start);
        expect(e.seenAt, _day3);
        expect(e.state, PlanState.trial);
      },
    );

    test(
      'the clock decisions use the effective now also with last known pending',
      () {
        // Now is inside the 7 days of the pending check, latestSeenAt is not.
        final checked = _afterWeek;
        final e = _of(
          now: checked.add(const Duration(days: 1)),
          latestSeenAt: checked.add(const Duration(days: 9)),
          play: null,
          lastKnown: _known(PlanState.pending, checked, PlanProduct.yearly),
        );
        expect(e.state, PlanState.ended);
      },
    );

    test('trialStartedAt null: the week starts now', () {
      // Called directly: `_of` maps a null start to the fixed week.
      final direct = entitlementOf(
        now: _afterWeek,
        trialStartedAt: null,
        latestSeenAt: null,
        play: const [],
        purchaseEverSeen: false,
        lastKnown: null,
      );
      expect(direct.state, PlanState.trial);
      expect(direct.unlocks, isTrue);
      expect(direct.freeWeek.startedAt, _afterWeek);
      expect(direct.freeWeek.endsAt, _afterWeek.add(freeWeekLength));
    });

    test('trialStartedAt null with a later latestSeenAt: the week starts '
        'at the effective now', () {
      final seen = _afterWeek.add(const Duration(days: 3));
      final e = entitlementOf(
        now: _afterWeek,
        trialStartedAt: null,
        latestSeenAt: seen,
        play: const [],
        purchaseEverSeen: false,
        lastKnown: null,
      );
      expect(e.freeWeek.startedAt, seen);
      expect(e.seenAt, seen);
      expect(e.state, PlanState.trial);
    });
  });

  group('the flags', () {
    test('confirmed is true only with an answer', () {
      expect(_of().confirmed, isTrue);
      expect(_of(play: [_bought(PlanProduct.monthly)]).confirmed, isTrue);
      expect(_of(play: null).confirmed, isFalse);
      expect(
        _of(
          play: null,
          lastKnown: _known(PlanState.active, _start, PlanProduct.monthly),
        ).confirmed,
        isFalse,
      );
    });

    test('weekOver: ended, lapsed and pending after the week; '
        'never active, cancelled or trial', () {
      expect(_of(now: _afterWeek).weekOver, isTrue); // ended
      expect(_of(now: _afterWeek, everSeen: true).weekOver, isTrue); // lapsed
      expect(
        _of(
          now: _afterWeek,
          play: [_bought(PlanProduct.monthly, pending: true)],
        ).weekOver,
        isTrue,
      );
      expect(
        _of(play: [_bought(PlanProduct.monthly, pending: true)]).weekOver,
        isFalse,
      );
      expect(
        _of(now: _afterWeek, play: [_bought(PlanProduct.monthly)]).weekOver,
        isFalse,
      );
      expect(
        _of(
          now: _afterWeek,
          play: [_bought(PlanProduct.monthly, renewing: false)],
        ).weekOver,
        isFalse,
      );
      expect(_of().weekOver, isFalse);
    });

    test('the entitlement carries its free week', () {
      final e = _of();
      expect(e.freeWeek.startedAt, _start);
      expect(e.freeWeek.endsAt, _end);
    });
  });
}
