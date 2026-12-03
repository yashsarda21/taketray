import 'dart:async';

import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/platform/billing_bridge.dart';

/// A [BillingBridge] with no phone and no Google Play, for tests.
///
/// - [productsStatus] and [productList] are what `products` answers (the
///   list only when the status is ok).
/// - [purchasesStatus] and [owned] are what `purchases` answers (the list
///   only when the status is ok); [purchasesAsked] counts the calls.
/// - [onBuy] answers `buy`; by default the bought product is purchased and
///   renewing, bought now. [bought] records every buy, in order.
/// - [hold] makes the calls wait, after they are recorded, until [release]
///   (as `FakeLinksBridge`): a test can act while Play has not answered.
/// - [emit] is Kotlin's `onPurchasesChanged`: it reaches [changes].
class FakeBillingBridge implements BillingBridge {
  BillingStatus productsStatus = BillingStatus.ok;
  List<PlayProduct> productList = launchProducts();
  BillingStatus purchasesStatus = BillingStatus.ok;

  /// When set, `purchases()` throws it (a bridge that fails outright).
  Error? purchasesError;
  List<PlayPurchase> owned = const [];
  PlayPurchases Function(PlanProduct product, String? offerId)? onBuy;

  final List<(PlanProduct, String?)> bought = [];
  int purchasesAsked = 0;

  final StreamController<PlayPurchases> _changes =
      StreamController<PlayPurchases>.broadcast();
  Completer<void>? _hold;

  /// Makes the calls wait until [release].
  void hold() => _hold = Completer<void>();

  /// Ends the hold; the calls that wait go on.
  void release() {
    _hold?.complete();
    _hold = null;
  }

  /// Play changed something outside a buy.
  void emit(PlayPurchases change) => _changes.add(change);

  @override
  Future<PlayProducts> products() async {
    await _hold?.future;
    return PlayProducts(
      status: productsStatus,
      products: productsStatus == BillingStatus.ok
          ? List.of(productList)
          : const [],
    );
  }

  @override
  Future<PlayPurchases> purchases() async {
    purchasesAsked++;
    await _hold?.future;
    final error = purchasesError;
    if (error != null) throw error;
    return PlayPurchases(
      status: purchasesStatus,
      purchases: purchasesStatus == BillingStatus.ok
          ? List.of(owned)
          : const [],
    );
  }

  @override
  Future<PlayPurchases> buy(PlanProduct product, {String? offerId}) async {
    bought.add((product, offerId));
    await _hold?.future;
    final answer = onBuy;
    if (answer != null) return answer(product, offerId);
    return PlayPurchases(
      status: BillingStatus.ok,
      purchases: [
        PlayPurchase(
          product: product,
          pending: false,
          autoRenewing: true,
          purchasedAt: DateTime.now().toUtc(),
        ),
      ],
    );
  }

  @override
  Stream<PlayPurchases> get changes => _changes.stream;
}

/// The launch products as the handoff sets them in Play Console, in micros
/// of `INR`: Monthly ₹149 (P1M), with the launch offer ₹129 a month for 12
/// months; Yearly ₹1,199 (P1Y), with the launch offer ₹899 for the first
/// year. Play lists the launch offer first. Without [monthlyOffer] or
/// [yearlyOffer] that product has only its base plan (a returning
/// subscriber of it, R15-10).
List<PlayProduct> launchProducts({
  bool monthlyOffer = true,
  bool yearlyOffer = true,
}) => [
  PlayProduct(
    product: PlanProduct.monthly,
    offers: [
      if (monthlyOffer)
        const PlayOffer(
          basePlanId: 'monthly',
          offerId: 'launch',
          phases: [
            PricePhase(
              priceMicros: 129000000,
              currency: 'INR',
              period: 'P1M',
              cycles: 12,
              recurrence: Recurrence.finite,
            ),
            PricePhase(
              priceMicros: 149000000,
              currency: 'INR',
              period: 'P1M',
              cycles: 0,
              recurrence: Recurrence.infinite,
            ),
          ],
        ),
      const PlayOffer(
        basePlanId: 'monthly',
        offerId: null,
        phases: [
          PricePhase(
            priceMicros: 149000000,
            currency: 'INR',
            period: 'P1M',
            cycles: 0,
            recurrence: Recurrence.infinite,
          ),
        ],
      ),
    ],
  ),
  PlayProduct(
    product: PlanProduct.yearly,
    offers: [
      if (yearlyOffer)
        const PlayOffer(
          basePlanId: 'yearly',
          offerId: 'launch',
          phases: [
            PricePhase(
              priceMicros: 899000000,
              currency: 'INR',
              period: 'P1Y',
              cycles: 1,
              recurrence: Recurrence.finite,
            ),
            PricePhase(
              priceMicros: 1199000000,
              currency: 'INR',
              period: 'P1Y',
              cycles: 0,
              recurrence: Recurrence.infinite,
            ),
          ],
        ),
      const PlayOffer(
        basePlanId: 'yearly',
        offerId: null,
        phases: [
          PricePhase(
            priceMicros: 1199000000,
            currency: 'INR',
            period: 'P1Y',
            cycles: 0,
            recurrence: Recurrence.infinite,
          ),
        ],
      ),
    ],
  ),
];
