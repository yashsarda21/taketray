import 'dart:async';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/platform/billing_api.g.dart';

part 'billing_bridge.g.dart';

// The method, Kotlin's error code or an error's type, statuses and counts
// only: never a product's price, a time or anything of a purchase (D-10).
final Logger _log = Logger('billingBridge');

/// What Google Play answered (D-229). `unavailable`: Play billing cannot be
/// used on this phone (no Play Store, or not signed in). `error`: anything
/// else that failed, Play unreachable or the bridge itself included.
/// `userCancelled` and `alreadyOwned` answer a buy only. `busy`: a buy is
/// already waiting for Play.
enum BillingStatus { ok, unavailable, error, userCancelled, alreadyOwned, busy }

/// How a price phase repeats: for ever, for [PricePhase.cycles] cycles, or
/// once. A mode Play adds later reads `once`.
enum Recurrence { infinite, finite, once }

/// One price phase of an offer, as Play gives it: [priceMicros] millionths
/// of [currency] (ISO 4217), the ISO 8601 [period] (`P1M`, `P1Y`) and the
/// number of [cycles] (0 for an infinite phase).
@immutable
class PricePhase {
  const PricePhase({
    required this.priceMicros,
    required this.currency,
    required this.period,
    required this.cycles,
    required this.recurrence,
  });

  final int priceMicros;
  final String currency;
  final String period;
  final int cycles;
  final Recurrence recurrence;
}

/// One offer of a subscription: [offerId] null is the base plan itself; an
/// offer (`launch`) is the base plan with other phases first.
@immutable
class PlayOffer {
  const PlayOffer({
    required this.basePlanId,
    required this.offerId,
    required this.phases,
  });

  final String basePlanId;
  final String? offerId;
  final List<PricePhase> phases;
}

/// One of TakeTray's two products with every offer Play returned for this
/// person, in Play's order.
@immutable
class PlayProduct {
  const PlayProduct({required this.product, required this.offers});

  final PlanProduct product;
  final List<PlayOffer> offers;
}

/// Play's product details: [products] is empty unless [status] is ok.
@immutable
class PlayProducts {
  const PlayProducts({required this.status, required this.products});

  final BillingStatus status;
  final List<PlayProduct> products;
}

/// Play's purchases, checked by Kotlin: [purchases] is empty unless [status]
/// is ok. An empty list with ok is Play saying the person owns nothing (or,
/// answering a buy, that nothing was bought); with any other status it says
/// nothing about what they own.
@immutable
class PlayPurchases {
  const PlayPurchases({required this.status, required this.purchases});

  final BillingStatus status;
  final List<PlayPurchase> purchases;
}

/// Google Play, through Kotlin (D-229, D-230). Every purchase it reports has
/// passed Kotlin's signature check and names one of TakeTray's products, so
/// `pending: false` is always a verified purchased one (R15-5). Tests use a
/// fake instead of a phone.
abstract interface class BillingBridge {
  /// The details of `taketray_monthly` and `taketray_yearly`.
  Future<PlayProducts> products();

  /// What the person owns now.
  Future<PlayPurchases> purchases();

  /// Opens Play's purchase sheet for [product], with the offer [offerId] or
  /// the base plan when it is null, and answers when Play does.
  Future<PlayPurchases> buy(PlanProduct product, {String? offerId});

  /// Play changed something outside buy (Task 4's onPurchasesChanged).
  Stream<PlayPurchases> get changes;
}

/// The [BillingBridge] over the Pigeon-generated [BillingHostApi] and
/// [BillingFlutterApi]. It only converts between message and domain types:
/// - a product or a purchase of a product id that is not TakeTray's is
///   dropped (counted in the log), never guessed;
/// - a purchase time is a UTC instant;
/// - a failure of the call itself (a `PlatformException`, logged by its code
///   only, or anything else, logged by its type) is status `error` with
///   nothing in it, so a caller never meets a throw.
class PigeonBillingBridge implements BillingBridge {
  /// [api] defaults to a real [BillingHostApi]; tests pass a stub.
  /// [messenger] is the channel for both directions (the default one when
  /// null).
  new({BillingHostApi? api, BinaryMessenger? messenger})
    : _api = api ?? BillingHostApi(binaryMessenger: messenger),
      _messenger = messenger;

  final BillingHostApi _api;
  final BinaryMessenger? _messenger;

  late final StreamController<PlayPurchases> _changes =
      StreamController<PlayPurchases>.broadcast(onListen: _listen);
  bool _listening = false;

  @override
  Future<PlayProducts> products() async {
    try {
      final msg = await _api.products();
      final products = <PlayProduct>[];
      for (final product in msg.products) {
        final ours = PlanProduct.ofId(product.productId);
        if (ours != null) products.add(_product(ours, product));
      }
      _dropped('products', msg.products.length - products.length);
      return PlayProducts(status: _status(msg.status), products: products);
    } on Object catch (error) {
      _failed('products', error);
      return const PlayProducts(status: BillingStatus.error, products: []);
    }
  }

  @override
  Future<PlayPurchases> purchases() => _purchases('purchases', _api.purchases);

  @override
  Future<PlayPurchases> buy(PlanProduct product, {String? offerId}) =>
      _purchases('buy', () => _api.buy(product.productId, offerId));

  @override
  Stream<PlayPurchases> get changes => _changes.stream;

  Future<PlayPurchases> _purchases(
    String method,
    Future<PurchasesMsg> Function() call,
  ) async {
    try {
      return _purchasesOf(method, await call());
    } on Object catch (error) {
      _failed(method, error);
      return const PlayPurchases(status: BillingStatus.error, purchases: []);
    }
  }

  /// On the first listen: Kotlin's changes start reaching the stream.
  void _listen() {
    if (_listening) return;
    _listening = true;
    BillingFlutterApi.setUp(
      _ChangeListener((msg) {
        if (!_changes.isClosed) {
          _changes.add(_purchasesOf('onPurchasesChanged', msg));
        }
      }),
      binaryMessenger: _messenger,
    );
  }

  /// Stops receiving Kotlin's changes (the provider is disposed).
  void dispose() {
    if (_listening) BillingFlutterApi.setUp(null, binaryMessenger: _messenger);
    unawaited(_changes.close());
  }
}

class _ChangeListener implements BillingFlutterApi {
  _ChangeListener(this._onChange);

  final void Function(PurchasesMsg) _onChange;

  @override
  void onPurchasesChanged(PurchasesMsg purchases) => _onChange(purchases);
}

PlayPurchases _purchasesOf(String method, PurchasesMsg msg) {
  final purchases = <PlayPurchase>[];
  for (final purchase in msg.purchases) {
    final product = PlanProduct.ofId(purchase.productId);
    if (product == null) continue;
    purchases.add(
      PlayPurchase(
        product: product,
        pending: purchase.pending,
        autoRenewing: purchase.autoRenewing,
        purchasedAt: DateTime.fromMillisecondsSinceEpoch(
          purchase.purchaseTimeMs,
          isUtc: true,
        ),
      ),
    );
  }
  _dropped(method, msg.purchases.length - purchases.length);
  return PlayPurchases(status: _status(msg.status), purchases: purchases);
}

PlayProduct _product(PlanProduct product, ProductMsg msg) => PlayProduct(
  product: product,
  offers: [
    for (final offer in msg.offers)
      PlayOffer(
        basePlanId: offer.basePlanId,
        offerId: offer.offerId,
        phases: [
          for (final phase in offer.phases)
            PricePhase(
              priceMicros: phase.priceMicros,
              currency: phase.currencyCode,
              period: phase.billingPeriod,
              cycles: phase.billingCycleCount,
              recurrence: switch (phase.recurrence) {
                RecurrenceMsg.infinite => Recurrence.infinite,
                RecurrenceMsg.finite => Recurrence.finite,
                RecurrenceMsg.once => Recurrence.once,
              },
            ),
        ],
      ),
  ],
);

BillingStatus _status(BillingStatusMsg msg) => switch (msg) {
  BillingStatusMsg.ok => BillingStatus.ok,
  BillingStatusMsg.unavailable => BillingStatus.unavailable,
  BillingStatusMsg.error => BillingStatus.error,
  BillingStatusMsg.userCancelled => BillingStatus.userCancelled,
  BillingStatusMsg.alreadyOwned => BillingStatus.alreadyOwned,
  BillingStatusMsg.busy => BillingStatus.busy,
};

void _dropped(String method, int count) {
  if (count > 0) _log.warning('$method: dropped $count of another product');
}

/// Logs a failed call by Kotlin's error code, or by the error's type: never
/// its message, which may hold anything.
void _failed(String method, Object error) {
  final why = error is PlatformException ? error.code : '${error.runtimeType}';
  _log.warning('$method failed: $why');
}

@Riverpod(keepAlive: true)
BillingBridge billingBridge(Ref ref) {
  final bridge = PigeonBillingBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
}
