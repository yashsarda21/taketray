import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/platform/billing_bridge.dart';

// Products and counts only: never a price or a currency (D-10).
final Logger _log = Logger('planPrices');

/// The offer id of the launch offer in Play Console (D-170, R15-9).
const String launchOfferId = 'launch';

/// An amount of money as Google Play gives it: [micros] millionths of
/// [currency] (an ISO 4217 code).
@immutable
class Money {
  const Money(this.micros, this.currency);

  final int micros;
  final String currency;

  @override
  bool operator ==(Object other) =>
      other is Money && other.micros == micros && other.currency == currency;

  @override
  int get hashCode => Object.hash(micros, currency);

  // Never logged: it is a price (D-10).
  @override
  String toString() => 'Money($micros $currency)';
}

/// What one plan card shows, from Play (R15-9): the launch offer when Play
/// returned a usable one for this person, otherwise the base plan.
@immutable
class PlanPrice {
  const PlanPrice({
    required this.product,
    required this.offerId,
    required this.price,
    required this.regular,
    required this.offerCycles,
  });

  final PlanProduct product;

  /// [launchOfferId] when the offer is used, else null (the base plan). It is
  /// what is passed to Play's purchase sheet, and the success dialog's terms
  /// are this offer's (R15-11).
  final String? offerId;

  /// What is paid now: the offer's price, or the base plan's.
  final Money price;

  /// The base plan's price, only with the offer (it is shown crossed out
  /// because it is really paid afterwards).
  final Money? regular;

  /// How many periods the offer's price lasts (12 for monthly, 1 for
  /// yearly); 0 without the offer.
  final int offerCycles;

  @override
  String toString() =>
      'PlanPrice(${product.name}, ${offerId ?? 'base plan'}, $offerCycles)';
}

/// The billing period of [product]'s base plan, as Play writes it (ISO 8601).
String _periodOf(PlanProduct product) => switch (product) {
  PlanProduct.monthly => 'P1M',
  PlanProduct.yearly => 'P1Y',
};

/// One [PlanPrice] for each product Play returned with a usable base plan
/// (R15-9, R15-10).
///
/// - **The base plan:** the offer with no offer id, one infinite phase of the
///   product's own period (`P1M`, `P1Y`) and a price above zero. A product
///   without one is dropped.
/// - **The launch offer:** offer id [launchOfferId] on that base plan, with
///   exactly two phases: a finite discount of the same period and currency,
///   below the base price and above zero, then the base plan's own price,
///   infinite. Yearly's discount is one cycle; monthly's count is Play's.
///   Anything else is ignored (logged by count) and the card shows the base
///   plan.
///
/// Each product follows its own offer: Play hides an offer from a person who
/// had that subscription before, so one card may have it and the other not.
Map<PlanProduct, PlanPrice> planPricesOf(List<PlayProduct> products) {
  final prices = <PlanProduct, PlanPrice>{};
  var dropped = 0;
  var ignored = 0;
  for (final product in products) {
    if (prices.containsKey(product.product)) continue;
    final period = _periodOf(product.product);
    PlayOffer? base;
    for (final offer in product.offers) {
      if (_isBase(offer, period)) {
        base = offer;
        break;
      }
    }
    if (base == null) {
      dropped++;
      continue;
    }
    final regular = base.phases.single;
    PricePhase? discount;
    for (final offer in product.offers) {
      if (offer.offerId != launchOfferId) continue;
      final phase = _launchDiscount(offer, base, product.product);
      if (phase != null) {
        discount = phase;
        break;
      }
      ignored++;
    }
    final regularMoney = Money(regular.priceMicros, regular.currency);
    prices[product.product] = discount == null
        ? PlanPrice(
            product: product.product,
            offerId: null,
            price: regularMoney,
            regular: null,
            offerCycles: 0,
          )
        : PlanPrice(
            product: product.product,
            offerId: launchOfferId,
            price: Money(discount.priceMicros, discount.currency),
            regular: regularMoney,
            offerCycles: discount.cycles,
          );
  }
  if (dropped > 0) _log.warning('Dropped $dropped products: no base plan');
  if (ignored > 0) _log.info('Ignored $ignored launch offers of another shape');
  return prices;
}

bool _isBase(PlayOffer offer, String period) {
  if (offer.offerId != null || offer.phases.length != 1) return false;
  final phase = offer.phases.single;
  return phase.recurrence == Recurrence.infinite &&
      phase.period == period &&
      phase.priceMicros > 0;
}

/// The launch offer's discount phase, or null when [offer] is not the
/// launch offer's shape on [base] (R15-9).
PricePhase? _launchDiscount(
  PlayOffer offer,
  PlayOffer base,
  PlanProduct product,
) {
  if (offer.basePlanId != base.basePlanId || offer.phases.length != 2) {
    return null;
  }
  final regular = base.phases.single;
  final [discount, then] = offer.phases;
  final sameAsBase =
      then.recurrence == Recurrence.infinite &&
      then.period == regular.period &&
      then.priceMicros == regular.priceMicros &&
      then.currency == regular.currency;
  final cyclesOk = product == PlanProduct.yearly
      ? discount.cycles == 1
      : discount.cycles >= 1;
  final isDiscount =
      discount.recurrence == Recurrence.finite &&
      cyclesOk &&
      discount.period == regular.period &&
      discount.currency == regular.currency &&
      discount.priceMicros > 0 &&
      discount.priceMicros < regular.priceMicros;
  return sameAsBase && isDiscount ? discount : null;
}

const int _microsPerUnit = 1000000;

/// [money] in the app's [locale] (`Localizations.localeOf`), with the
/// currency's symbol (R15-8): no decimals when the amount is whole (899
/// rupees has none), two otherwise (129.5 rupees has two; the tests show the
/// written forms).
String formatMoney(Money money, String locale) {
  final whole = money.micros % _microsPerUnit == 0;
  return NumberFormat.simpleCurrency(
    locale: locale,
    name: money.currency,
    decimalDigits: whole ? 0 : 2,
  ).format(money.micros / _microsPerUnit);
}

/// The yearly price ÷ 12, rounded to a whole unit, half up (75 rupees a
/// month for 899 a year, R15-8).
Money perMonth(Money yearly) => Money(
  (yearly.micros / (12 * _microsPerUnit)).round() * _microsPerUnit,
  yearly.currency,
);

/// When the first payment after a purchase at [purchasedAt] falls due: the
/// purchase plus [product]'s first period (P1M or P1Y), in local calendar
/// terms (R15-21). A day the month does not have is that month's last day
/// (31 Jan + 1 month is 28 Feb), as Play bills. The answer is local time.
DateTime nextPaymentOn(DateTime purchasedAt, PlanProduct product) {
  final at = purchasedAt.toLocal();
  final months = product == PlanProduct.yearly ? 12 : 1;
  final index = at.month - 1 + months;
  final year = at.year + index ~/ 12;
  final month = index % 12 + 1;
  // Day 0 of the month after is the last day of this one.
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(
    year,
    month,
    at.day > lastDay ? lastDay : at.day,
    at.hour,
    at.minute,
    at.second,
  );
}
