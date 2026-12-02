import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/core/guarded.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/plan_prices.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/platform/billing_bridge.dart';

part 'plans_controller.g.dart';

// Where Plans came from, its phase, the pick, statuses and outcomes only:
// never a price, a currency or anything of a purchase (D-10).
final Logger _log = Logger('plans');

/// Google Play's prices could not be shown: Play answered [status], or (ok)
/// no product had a usable base plan.
class PricesUnavailable implements Exception {
  const PricesUnavailable(this.status);

  final BillingStatus status;

  @override
  String toString() => 'PricesUnavailable(${status.name})';
}

/// Google Play's prices for this person (R15-8 to R15-10): one [PlanPrice]
/// for each product with a usable base plan. Plans reads it, and so do the
/// free-week sheet and the Reels banner (Task 12). It throws
/// [PricesUnavailable] when Play does not answer ok, or answers with no
/// usable product. It is not retried by itself: Plans has Try again.
@Riverpod(retry: noRetry)
Future<Map<PlanProduct, PlanPrice>> planPrices(Ref ref) async {
  final answer = await ref.read(billingBridgeProvider).products();
  if (answer.status != BillingStatus.ok) {
    _log.info('Prices: Play answered ${answer.status.name}');
    throw PricesUnavailable(answer.status);
  }
  final prices = planPricesOf(answer.products);
  if (prices.isEmpty) {
    _log.warning('Prices: no usable product');
    throw const PricesUnavailable(BillingStatus.ok);
  }
  final shapes = [
    for (final p in prices.values)
      '${p.product.name} ${p.offerId == null ? 'base plan' : 'launch offer'}',
  ];
  _log.info('Prices: ${shapes.join(', ')}');
  return prices;
}

/// Plans' phase: the prices [loading], [ready], an [error] reaching Play, or
/// [buying] (Play's purchase sheet is open).
enum PlansPhase { loading, ready, error, buying }

/// What Plans shows (D-234).
@immutable
class PlansState {
  const PlansState({
    required this.phase,
    required this.prices,
    required this.pick,
    required this.buyFailed,
  });

  final PlansPhase phase;

  /// Play's prices; empty unless they loaded.
  final Map<PlanProduct, PlanPrice> prices;

  /// The plan picked: yearly unless the person picked monthly (or Play has
  /// only monthly).
  final PlanProduct pick;

  /// The last buy failed: the "Couldn't finish the purchase" banner.
  final bool buyFailed;

  PlansState _with({PlansPhase? phase, PlanProduct? pick, bool? buyFailed}) =>
      PlansState(
        phase: phase ?? this.phase,
        prices: prices,
        pick: pick ?? this.pick,
        buyFailed: buyFailed ?? this.buyFailed,
      );
}

/// What a Subscribe tap ended in, for the screen to show (D-234).
sealed class BuyOutcome {
  const BuyOutcome();
}

/// A verified purchased one: the success dialog. [price] is what was passed
/// to Play (the dialog's terms, R15-11); [nextPaymentOn] is the purchase
/// time plus the first period, local (R15-21).
final class Subscribed extends BuyOutcome {
  const Subscribed({
    required this.product,
    required this.price,
    required this.nextPaymentOn,
  });

  final PlanProduct product;
  final PlanPrice price;
  final DateTime nextPaymentOn;
}

/// The person closed Play's sheet, or Play bought nothing: nothing is shown.
final class Cancelled extends BuyOutcome {
  const Cancelled();
}

/// Play failed the purchase (or, after "already owned", still shows no
/// plan): the "Couldn't finish" banner.
final class Failed extends BuyOutcome {
  const Failed();
}

/// Only a pending payment: the entitlement is pending, and Plans shows the
/// callout.
final class Pending extends BuyOutcome {
  const Pending();
}

/// Play said the person already owns a plan, and asking again shows it
/// (R15-22): Plans closes with "Your subscription is active".
final class AlreadyActive extends BuyOutcome {
  const AlreadyActive();
}

/// The tap came while a buy was running, or with no prices: nothing
/// happens, and nothing is shown.
final class NotStarted extends BuyOutcome {
  const NotStarted();
}

/// Plans' prices, pick and buying (D-234, hub 41).
///
/// - **Prices** come from [planPricesProvider]: loading, then ready, or the
///   error phase. [retry] asks Play again.
/// - **The pick** is yearly, or monthly when Play has only monthly; [pick]
///   changes it only while ready.
/// - **One buy at a time:** [subscribe] starts only from ready, and moves to
///   buying before it waits, so a second tap does nothing.
/// - **The answer goes to the entitlement, not the screen** (R15-11, Review
///   Focus 5): [subscribe] hands Play's answer to the keep-alive
///   [EntitlementController] before it returns. Plans may be closed while
///   Play's sheet is open; this controller is then gone, but the purchase
///   still unlocks.
@riverpod
class PlansController extends _$PlansController {
  @override
  PlansState build() {
    final prices = ref.watch(planPricesProvider);
    final before = stateOrNull;
    final PlansState next;
    if (prices.isLoading) {
      next = PlansState(
        phase: PlansPhase.loading,
        prices: const {},
        pick: before?.pick ?? PlanProduct.yearly,
        buyFailed: false,
      );
    } else if (prices.hasError || !prices.hasValue) {
      next = PlansState(
        phase: PlansPhase.error,
        prices: const {},
        pick: before?.pick ?? PlanProduct.yearly,
        buyFailed: false,
      );
    } else {
      final value = prices.requireValue;
      final wanted = before?.pick ?? PlanProduct.yearly;
      next = PlansState(
        phase: PlansPhase.ready,
        prices: value,
        pick: value.containsKey(wanted) ? wanted : value.keys.first,
        buyFailed: false,
      );
    }
    _log.info('Phase: ${next.phase.name}, pick ${next.pick.name}');
    return next;
  }

  /// Picks [product]; only while the prices are ready.
  void pick(PlanProduct product) {
    if (state.phase != PlansPhase.ready || !state.prices.containsKey(product)) {
      return;
    }
    if (state.pick == product) return;
    _log.info('Pick: ${product.name}');
    state = state._with(pick: product);
  }

  /// Asks Play for the prices again (Try again).
  Future<void> retry() async {
    if (state.phase != PlansPhase.error) return;
    _log.info('Try again');
    ref.invalidate(planPricesProvider);
    try {
      await ref.read(planPricesProvider.future);
    } on Object {
      // The error phase shows it.
    }
  }

  /// Opens Play's purchase sheet for the picked plan (its offer, or the base
  /// plan) and returns what the screen shows next. One buy at a time.
  ///
  /// - ok with a purchased one: [Subscribed];
  /// - ok with only a pending one: [Pending];
  /// - ok with nothing, or cancelled by the person: [Cancelled];
  /// - already owned: Play is asked again (R15-22): [AlreadyActive] when it
  ///   shows a plan, else [Failed];
  /// - error, unavailable or busy: [Failed].
  ///
  /// Every ok answer is handed to the entitlement
  /// ([EntitlementController.apply]) before this returns, whether Plans is
  /// still open or not.
  Future<BuyOutcome> subscribe() async {
    final ready = state;
    final price = ready.prices[ready.pick];
    if (ready.phase != PlansPhase.ready || price == null) {
      _log.info('Subscribe ignored: ${ready.phase.name}');
      return const NotStarted();
    }
    // Before any wait: from here on this controller may be disposed (Plans
    // closed), and these keep working.
    final bridge = ref.read(billingBridgeProvider);
    final entitlement = ref.read(entitlementControllerProvider.notifier);
    state = ready._with(phase: PlansPhase.buying, buyFailed: false);
    _log.info(
      'Subscribe: ${price.product.name}, '
      '${price.offerId == null ? 'base plan' : 'launch offer'}',
    );

    final answer = await _ask(
      'buy',
      () => bridge.buy(price.product, offerId: price.offerId),
    );
    final BuyOutcome outcome;
    switch (answer.status) {
      case BillingStatus.ok:
        await entitlement.apply(answer);
        outcome = _outcomeOf(answer, price);
      case BillingStatus.userCancelled:
        outcome = const Cancelled();
      case BillingStatus.alreadyOwned:
        // R15-22: ask Play again; the answer is the entitlement's too.
        final owned = await _ask('purchases', bridge.purchases);
        await entitlement.apply(owned);
        outcome =
            owned.status == BillingStatus.ok &&
                owned.purchases.any((p) => !p.pending)
            ? const AlreadyActive()
            : const Failed();
      case BillingStatus.error:
      case BillingStatus.unavailable:
      case BillingStatus.busy:
        outcome = const Failed();
    }
    _log.info(
      'Buy ended: Play ${answer.status.name}, ${_nameOf(outcome)}'
      '${ref.mounted ? '' : ' (Plans closed)'}',
    );
    if (ref.mounted) {
      state = state._with(
        phase: PlansPhase.ready,
        buyFailed: outcome is Failed,
      );
    }
    return outcome;
  }

  /// [answer] is ok: what it holds.
  BuyOutcome _outcomeOf(PlayPurchases answer, PlanPrice price) {
    final bought = [
      for (final purchase in answer.purchases)
        if (!purchase.pending) purchase,
    ];
    if (bought.isNotEmpty) {
      // The plan bought here, else whichever Play reports.
      final purchase = bought.firstWhere(
        (p) => p.product == price.product,
        orElse: () => bought.first,
      );
      return Subscribed(
        product: purchase.product,
        price: price,
        nextPaymentOn: nextPaymentOn(purchase.purchasedAt, purchase.product),
      );
    }
    if (answer.purchases.isNotEmpty) return const Pending();
    return const Cancelled();
  }
}

Future<PlayPurchases> _ask(
  String what,
  Future<PlayPurchases> Function() call,
) async {
  try {
    return await call();
  } on Object catch (error) {
    _log.warning('Asking Play ($what) failed: ${error.runtimeType}');
    return const PlayPurchases(status: BillingStatus.error, purchases: []);
  }
}

String _nameOf(BuyOutcome outcome) => switch (outcome) {
  Subscribed() => 'subscribed',
  Cancelled() => 'cancelled',
  Failed() => 'failed',
  Pending() => 'pending',
  AlreadyActive() => 'already active',
  NotStarted() => 'not started',
};
