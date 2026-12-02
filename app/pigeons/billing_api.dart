// The contract between Dart and Kotlin for the subscription (D-170, D-229):
// Google Play's product details, the purchases the person owns, and buying.
// Pigeon turns this file into `lib/platform/billing_api.g.dart` and
// `android/.../billing/BillingApi.g.kt`; regenerate with
// `cd app && ../tool/dart run pigeon --input pigeons/billing_api.dart`
// (`tool/check_generated` does it for you and fails on a stale copy).
//
// Kotlin talks to Google's Play Billing Library (D-226) through its own seam,
// `PlayPort` (R15-2). It checks every purchase's signature and acknowledges
// purchased ones before anything reaches Dart.
//
// R15-3: tokens stay in Kotlin. Dart buys by `(productId, offerId?)`; Kotlin
// keeps Play's last product details and picks the offer's token, or the base
// plan's. No purchase token, offer token, order id, signature, purchase JSON
// or account is ever in a message here (a test reads the generated Dart).
//
// Errors reach Dart as these codes: `no-activity` (the activity closed first,
// or closed while a buy waited) and `native-error` (anything else, with the
// exception's class name only). Everything Play itself answers is a
// [BillingStatusMsg], not an error.
//
// Privacy: logs (tag `TakeTrayBilling`) say the method, the status, product
// names and counts only (D-10).
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/platform/billing_api.g.dart',
    kotlinOut:
        'android/app/src/main/kotlin/app/taketray/billing/BillingApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'app.taketray.billing',
      errorClassName: 'BillingError',
    ),
  ),
)
class BillingApiConfig;

/// What Google Play answered. `unavailable`: Play billing cannot be used on
/// this phone (no Play Store, or not signed in). `error`: anything else that
/// failed, Play unreachable included. `userCancelled` and `alreadyOwned`
/// answer a buy only. `busy`: a buy is already waiting for Play.
enum BillingStatusMsg {
  ok,
  unavailable,
  error,
  userCancelled,
  alreadyOwned,
  busy,
}

/// How a price phase repeats: for ever (`infinite`), for
/// [PricePhaseMsg.billingCycleCount] cycles (`finite`), or once. A mode Play
/// adds later reads `once`.
enum RecurrenceMsg { infinite, finite, once }

/// One price phase of an offer, as Play gives it: the amount in millionths of
/// [currencyCode] (ISO 4217), the ISO 8601 [billingPeriod] (`P1M`, `P1Y`),
/// and the number of cycles (0 for an infinite phase).
class PricePhaseMsg {
  PricePhaseMsg({
    required this.priceMicros,
    required this.currencyCode,
    required this.billingPeriod,
    required this.billingCycleCount,
    required this.recurrence,
  });

  int priceMicros;
  String currencyCode;
  String billingPeriod;
  int billingCycleCount;
  RecurrenceMsg recurrence;
}

/// One offer of a subscription: [offerId] null is the base plan itself; an
/// offer (`launch`) is the base plan with other phases first.
class OfferMsg {
  OfferMsg({
    required this.basePlanId,
    required this.offerId,
    required this.phases,
  });

  String basePlanId;
  String? offerId;
  List<PricePhaseMsg> phases;
}

/// A subscription product (`taketray_monthly` or `taketray_yearly`) with
/// every offer Play returned for this person, in Play's order.
class ProductMsg {
  ProductMsg({required this.productId, required this.offers});

  String productId;
  List<OfferMsg> offers;
}

/// [products] is empty unless [status] is `ok`. A product Play did not
/// return is absent.
class ProductsMsg {
  ProductsMsg({required this.status, required this.products});

  BillingStatusMsg status;
  List<ProductMsg> products;
}

/// A purchase Kotlin has checked. Every one reported here has passed the
/// signature check and names one of TakeTray's two products; a purchase
/// whose signature fails, of another product, or in neither the purchased
/// nor the pending state is never reported. So [pending] false means a
/// verified `PURCHASED` purchase (the only kind that may mark "a purchase
/// was ever seen", R15-5), and [pending] true a verified one whose payment
/// waits. [purchaseTimeMs] is UTC milliseconds.
class PurchaseMsg {
  PurchaseMsg({
    required this.productId,
    required this.pending,
    required this.autoRenewing,
    required this.purchaseTimeMs,
  });

  String productId;
  bool pending;
  bool autoRenewing;
  int purchaseTimeMs;
}

/// [purchases] is empty unless [status] is `ok`. An empty list with `ok` is
/// Play saying the person owns nothing; with any other status it says
/// nothing about what they own.
class PurchasesMsg {
  PurchasesMsg({required this.status, required this.purchases});

  BillingStatusMsg status;
  List<PurchaseMsg> purchases;
}

@HostApi()
abstract class BillingHostApi {
  /// The details of `taketray_monthly` and `taketray_yearly` (subscriptions),
  /// with every offer Play returned. Kotlin keeps the offer tokens for [buy].
  @async
  ProductsMsg products();

  /// What the person owns now: checked, purchased ones acknowledged (Play
  /// refunds a purchase not acknowledged within 3 days), then reported.
  @async
  PurchasesMsg purchases();

  /// Opens Play's purchase sheet for [productId] with the offer [offerId], or
  /// the base plan when it is null, and answers when Play's listener does:
  /// `ok` with the checked purchases Play reported, `userCancelled`,
  /// `alreadyOwned`, or `error`. An unknown product or offer is `error` with
  /// nothing launched; a buy while one waits is `busy`.
  @async
  PurchasesMsg buy(String productId, String? offerId);
}

@FlutterApi()
abstract class BillingFlutterApi {
  /// A full, checked purchases list after Play changed something outside buy().
  void onPurchasesChanged(PurchasesMsg purchases);
}
