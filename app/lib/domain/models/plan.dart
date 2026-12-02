import 'package:meta/meta.dart';
import 'package:taketray/domain/rules/free_week.dart';

/// The two subscription products, as Google Play names them (D-170).
enum PlanProduct {
  monthly('taketray_monthly'),
  yearly('taketray_yearly');

  PlanProduct(this.productId);

  /// The product id in Google Play Console.
  final String productId;

  /// The product with Play's [id], or null for any other (never guessed).
  static PlanProduct? ofId(String id) {
    for (final product in values) {
      if (product.productId == id) return product;
    }
    return null;
  }
}

/// The handoff's entitlement states (design/handoff/subscription.md).
enum PlanState { trial, active, cancelled, pending, lapsed, ended }

/// Where Plans was opened from (its `from` query; logs only).
enum PlansFrom { settings, offer, banner, reminder, locked, ended }

/// What Google Play reported about one subscription, after the Kotlin side's
/// checks (D-229). It never holds an order id, a token or a signature.
@immutable
class PlayPurchase {
  const PlayPurchase({
    required this.product,
    required this.pending,
    required this.autoRenewing,
    required this.purchasedAt,
  });

  final PlanProduct product;

  /// The payment is still waiting (UPI Autopay, a bank): not yet a plan.
  final bool pending;

  /// The subscription renews; false once the person cancelled it.
  final bool autoRenewing;

  /// When Play says it was bought (a UTC instant).
  final DateTime purchasedAt;

  @override
  String toString() =>
      'PlayPurchase(${product.name}, pending: $pending, '
      'autoRenewing: $autoRenewing)';
}

/// The plan as last confirmed by Play, and when (a phone-state row, D-228).
/// It stands in for Play while Play cannot be asked (`entitlementOf`).
@immutable
class LastKnownPlan {
  const LastKnownPlan({
    required this.state,
    required this.product,
    required this.checkedAt,
  });

  final PlanState state;
  final PlanProduct? product;

  /// When Play last said so (a UTC instant).
  final DateTime checkedAt;

  @override
  String toString() => 'LastKnownPlan(${state.name}, ${product?.name})';
}

/// What the person has right now: the answer of `entitlementOf` (D-227).
@immutable
class Entitlement {
  const Entitlement({
    required this.state,
    required this.product,
    required this.freeWeek,
    required this.seenAt,
    required this.confirmed,
  });

  final PlanState state;

  /// Which plan, for active, cancelled and pending; null otherwise.
  final PlanProduct? product;

  final FreeWeek freeWeek;

  /// `max(now, latestSeenAt)` when this was worked out: the effective now
  /// every clock decision used (a clock moved back never reopens the week).
  final DateTime seenAt;

  /// Play answered in this session (otherwise a last known plan or the clock
  /// stood in).
  final bool confirmed;

  /// Whether the app lets the person tag and send: active, cancelled, or
  /// still inside the free week (R15-4). A pending payment unlocks until the
  /// week's end.
  bool get unlocks =>
      state == PlanState.active ||
      state == PlanState.cancelled ||
      freeWeek.isOn(seenAt);

  /// Plans' "after the week" titles, and Continue read-only: ended, lapsed,
  /// or pending once the week is over.
  bool get weekOver =>
      state == PlanState.ended ||
      state == PlanState.lapsed ||
      (state == PlanState.pending && !freeWeek.isOn(seenAt));

  @override
  String toString() =>
      'Entitlement(${state.name}, ${product?.name}, confirmed: $confirmed)';
}
