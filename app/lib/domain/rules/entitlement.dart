import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';

/// How long a last known **pending** plan stands in for Play when Play cannot
/// be asked. A last known active or cancelled plan stands in for ever: a
/// person who paid is never locked (D-170, D-227).
const Duration lastKnownWindow = Duration(days: 7);

/// What the person has (D-227, building D-170 decisions 1 and 5; R15-4,
/// R15-5, R15-7). Pure: no clock, no storage.
///
/// [now] is read as `max(now, latestSeenAt)` (the effective now), for every
/// clock decision: a phone clock moved back never reopens a week that has
/// ended. The cost, accepted: a clock moved forward and back ends the week.
///
/// [play] is Play's answer in this session, null until a purchases query
/// succeeds. [trialStartedAt] null means the week starts at the effective
/// now. [purchaseEverSeen] means a verified purchased one was seen once
/// (R15-5: a pending payment never counts). [lastKnown] is the plan Play last
/// confirmed.
///
/// 1. Play answered:
///    - a purchased one that renews is `active`; one that does not is
///      `cancelled`;
///    - two purchased (a plan change overlapping): the renewing one wins,
///      both renewing is yearly, neither is the later `purchasedAt`;
///    - a purchased one beside a pending one is as if only the purchased one;
///    - only pending is `pending`;
///    - none is `trial` while the week is on (R15-4), after it `lapsed` if a
///      purchase was ever seen, else `ended`.
/// 2. Play not answered:
///    - last known active or cancelled, of any age, is that plan;
///    - last known pending, checked within [lastKnownWindow], is `pending`;
///    - anything else is the clock, as in "none" above.
Entitlement entitlementOf({
  required DateTime now,
  required DateTime? trialStartedAt,
  required DateTime? latestSeenAt,
  required List<PlayPurchase>? play,
  required bool purchaseEverSeen,
  required LastKnownPlan? lastKnown,
}) {
  final seenAt = _later(now, latestSeenAt).toUtc();
  final week = FreeWeek((trialStartedAt ?? seenAt).toUtc());

  Entitlement of(PlanState state, PlanProduct? product) => Entitlement(
    state: state,
    product: product,
    freeWeek: week,
    seenAt: seenAt,
    confirmed: play != null,
  );

  Entitlement byTheClock() {
    if (week.isOn(seenAt)) return of(PlanState.trial, null);
    return of(purchaseEverSeen ? PlanState.lapsed : PlanState.ended, null);
  }

  if (play != null) {
    final bought = [
      for (final purchase in play)
        if (!purchase.pending) purchase,
    ];
    if (bought.isNotEmpty) {
      final renewing = [
        for (final purchase in bought)
          if (purchase.autoRenewing) purchase,
      ];
      if (renewing.isNotEmpty) {
        return of(PlanState.active, _renewingProduct(renewing));
      }
      return of(PlanState.cancelled, _latestProduct(bought));
    }
    final waiting = [
      for (final purchase in play)
        if (purchase.pending) purchase,
    ];
    if (waiting.isNotEmpty) {
      return of(PlanState.pending, _latestProduct(waiting));
    }
    return byTheClock();
  }

  if (lastKnown != null) {
    switch (lastKnown.state) {
      case PlanState.active:
      case PlanState.cancelled:
        return of(lastKnown.state, lastKnown.product);
      case PlanState.pending:
        if (seenAt.difference(lastKnown.checkedAt) < lastKnownWindow) {
          return of(PlanState.pending, lastKnown.product);
        }
      case PlanState.trial:
      case PlanState.lapsed:
      case PlanState.ended:
        break;
    }
  }
  return byTheClock();
}

/// The product of renewing purchases ([purchases] is not empty): yearly when
/// any is yearly (both renewing is yearly), otherwise monthly.
PlanProduct _renewingProduct(List<PlayPurchase> purchases) =>
    purchases.any((p) => p.product == PlanProduct.yearly)
    ? PlanProduct.yearly
    : PlanProduct.monthly;

/// The product of the latest of [purchases] (not empty): the later
/// `purchasedAt`.
PlanProduct _latestProduct(List<PlayPurchase> purchases) {
  var latest = purchases.first;
  for (final purchase in purchases.skip(1)) {
    if (purchase.purchasedAt.isAfter(latest.purchasedAt)) latest = purchase;
  }
  return latest.product;
}

DateTime _later(DateTime a, DateTime? b) => b != null && b.isAfter(a) ? b : a;
