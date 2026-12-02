import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/plan_prices.dart';
import 'package:taketray/platform/billing_bridge.dart';

import '../../support/fake_billing_bridge.dart';

/// True when the test runs in Europe/London (`TZ=Europe/London`): its clocks
/// go back on 2026-10-25 at 01:00 UTC.
bool get _inLondon {
  const hour = Duration(hours: 1);
  return DateTime(2026, 10, 24, 12).timeZoneOffset == hour &&
      DateTime(2026, 10, 26, 12).timeZoneOffset == Duration.zero;
}

/// tool/check runs this file a second time with `TZ=Europe/London` (the
/// DST_TESTS list, F11): the next payment is a local calendar date (R15-21).
final Object _londonOnly = _inLondon
    ? false
    : 'needs TZ=Europe/London; tool/check runs it so';

const _inr = 'INR';

PricePhase _phase(
  int rupees, {
  String period = 'P1Y',
  int cycles = 0,
  Recurrence recurrence = Recurrence.infinite,
  String currency = _inr,
}) => PricePhase(
  priceMicros: rupees * 1000000,
  currency: currency,
  period: period,
  cycles: cycles,
  recurrence: recurrence,
);

/// Yearly's base plan at ₹1,199 a year.
PlayOffer _yearlyBase({String period = 'P1Y'}) => PlayOffer(
  basePlanId: 'yearly',
  offerId: null,
  phases: [_phase(1199, period: period)],
);

/// Yearly with [offer] before its base plan.
PlayProduct _yearlyWith(PlayOffer offer) =>
    PlayProduct(product: PlanProduct.yearly, offers: [offer, _yearlyBase()]);

/// A yearly `launch` offer shaped by its arguments (by default the design's:
/// ₹899 for one year, then ₹1,199 a year).
PlayOffer _yearlyLaunch({
  String offerId = 'launch',
  int discount = 899,
  int cycles = 1,
  List<PricePhase>? phases,
}) => PlayOffer(
  basePlanId: 'yearly',
  offerId: offerId,
  phases:
      phases ??
      [
        _phase(discount, cycles: cycles, recurrence: Recurrence.finite),
        _phase(1199),
      ],
);

void main() {
  test('the design products: yearly launch ₹899 over ₹1,199, 1 cycle; monthly '
      '₹129 over ₹149, 12 cycles', () {
    final prices = planPricesOf(launchProducts());

    expect(prices.keys, unorderedEquals(PlanProduct.values));
    final yearly = prices[PlanProduct.yearly]!;
    expect(yearly.product, PlanProduct.yearly);
    expect(yearly.offerId, 'launch');
    expect(yearly.price, const Money(899000000, _inr));
    expect(yearly.regular, const Money(1199000000, _inr));
    expect(yearly.offerCycles, 1);

    final monthly = prices[PlanProduct.monthly]!;
    expect(monthly.product, PlanProduct.monthly);
    expect(monthly.offerId, 'launch');
    expect(monthly.price, const Money(129000000, _inr));
    expect(monthly.regular, const Money(149000000, _inr));
    expect(monthly.offerCycles, 12);
  });

  test('no launch offer: the base plan, no regular', () {
    final prices = planPricesOf(
      launchProducts(monthlyOffer: false, yearlyOffer: false),
    );

    for (final (product, micros) in [
      (PlanProduct.yearly, 1199000000),
      (PlanProduct.monthly, 149000000),
    ]) {
      final price = prices[product]!;
      expect(price.offerId, isNull, reason: product.name);
      expect(price.price, Money(micros, _inr), reason: product.name);
      expect(price.regular, isNull, reason: product.name);
      expect(price.offerCycles, 0, reason: product.name);
    }
  });

  test('an offer named otherwise, three phases, a discount above the base, or '
      'yearly with 2 cycles: ignored, base used', () {
    final odd = <String, PlayOffer>{
      'named otherwise': _yearlyLaunch(offerId: 'spring'),
      'three phases': _yearlyLaunch(
        phases: [
          _phase(499, cycles: 1, recurrence: Recurrence.finite),
          _phase(899, cycles: 1, recurrence: Recurrence.finite),
          _phase(1199),
        ],
      ),
      'a discount above the base': _yearlyLaunch(discount: 1299),
      'no discount at all': _yearlyLaunch(discount: 1199),
      'yearly with 2 cycles': _yearlyLaunch(cycles: 2),
      'a free phase (a Play free trial)': _yearlyLaunch(discount: 0),
      'a discount of another period': _yearlyLaunch(
        phases: [
          _phase(75, period: 'P1M', cycles: 12, recurrence: Recurrence.finite),
          _phase(1199),
        ],
      ),
      'then another price than the base': _yearlyLaunch(
        phases: [
          _phase(899, cycles: 1, recurrence: Recurrence.finite),
          _phase(999),
        ],
      ),
      'a discount that never ends': _yearlyLaunch(
        phases: [_phase(899), _phase(1199)],
      ),
      'another currency': _yearlyLaunch(
        phases: [
          _phase(9, cycles: 1, recurrence: Recurrence.finite, currency: 'USD'),
          _phase(1199),
        ],
      ),
    };
    for (final MapEntry(key: why, value: offer) in odd.entries) {
      final price = planPricesOf([_yearlyWith(offer)])[PlanProduct.yearly];
      expect(price, isNotNull, reason: why);
      expect(price!.offerId, isNull, reason: why);
      expect(price.price, const Money(1199000000, _inr), reason: why);
      expect(price.regular, isNull, reason: why);
      expect(price.offerCycles, 0, reason: why);
    }

    // Monthly's cycle count is Play's: 6 is taken as it is.
    final monthly = planPricesOf([
      const PlayProduct(
        product: PlanProduct.monthly,
        offers: [
          PlayOffer(
            basePlanId: 'monthly',
            offerId: 'launch',
            phases: [
              PricePhase(
                priceMicros: 129000000,
                currency: _inr,
                period: 'P1M',
                cycles: 6,
                recurrence: Recurrence.finite,
              ),
              PricePhase(
                priceMicros: 149000000,
                currency: _inr,
                period: 'P1M',
                cycles: 0,
                recurrence: Recurrence.infinite,
              ),
            ],
          ),
          PlayOffer(
            basePlanId: 'monthly',
            offerId: null,
            phases: [
              PricePhase(
                priceMicros: 149000000,
                currency: _inr,
                period: 'P1M',
                cycles: 0,
                recurrence: Recurrence.infinite,
              ),
            ],
          ),
        ],
      ),
    ])[PlanProduct.monthly]!;
    expect(monthly.offerId, 'launch');
    expect(monthly.offerCycles, 6);
  });

  test("a product with no base plan, or a period other than its product's: "
      'dropped', () {
    final noBase = PlayProduct(
      product: PlanProduct.yearly,
      offers: [_yearlyLaunch()],
    );
    expect(planPricesOf([noBase]), isEmpty);

    final monthlyPeriod = PlayProduct(
      product: PlanProduct.yearly,
      offers: [_yearlyBase(period: 'P1M')],
    );
    expect(planPricesOf([monthlyPeriod]), isEmpty);

    // A base plan of two phases, or one that ends, is no base plan.
    final twoPhaseBase = PlayProduct(
      product: PlanProduct.yearly,
      offers: [
        PlayOffer(
          basePlanId: 'yearly',
          offerId: null,
          phases: [
            _phase(899, cycles: 1, recurrence: Recurrence.finite),
            _phase(1199),
          ],
        ),
      ],
    );
    expect(planPricesOf([twoPhaseBase]), isEmpty);
    final endingBase = PlayProduct(
      product: PlanProduct.yearly,
      offers: [
        PlayOffer(
          basePlanId: 'yearly',
          offerId: null,
          phases: [_phase(1199, cycles: 1, recurrence: Recurrence.finite)],
        ),
      ],
    );
    expect(planPricesOf([endingBase]), isEmpty);

    // The other product is kept.
    final prices = planPricesOf([monthlyPeriod, launchProducts().first]);
    expect(prices.keys, [PlanProduct.monthly]);
  });

  test('formatMoney: 899000000 INR "₹899"; 129500000 INR "₹129.50"; USD '
      r'4990000 "$4.99"', () {
    expect(formatMoney(const Money(899000000, _inr), 'en_US'), '₹899');
    expect(formatMoney(const Money(1199000000, _inr), 'en_US'), '₹1,199');
    expect(formatMoney(const Money(129500000, _inr), 'en_US'), '₹129.50');
    expect(formatMoney(const Money(4990000, 'USD'), 'en_US'), r'$4.99');
    expect(formatMoney(const Money(5000000, 'USD'), 'en_US'), r'$5');
    // An English (India) phone writes the rupee the same way.
    expect(formatMoney(const Money(1199000000, _inr), 'en_IN'), '₹1,199');
  });

  test('perMonth: ₹899 is ₹75, ₹1,199 is ₹100', () {
    expect(perMonth(const Money(899000000, _inr)), const Money(75000000, _inr));
    expect(
      perMonth(const Money(1199000000, _inr)),
      const Money(100000000, _inr),
    );
    // Rounded to a whole unit, half up: 18 / 12 = 1.5 is 2; 17 / 12 is 1.
    expect(perMonth(const Money(18000000, 'USD')), const Money(2000000, 'USD'));
    expect(perMonth(const Money(17000000, 'USD')), const Money(1000000, 'USD'));
  });

  test('next payment: the purchase plus the first period, in local calendar '
      'terms (R15-21)', () {
    final oct12 = DateTime(2026, 10, 12, 10).toUtc();
    expect(
      nextPaymentOn(oct12, PlanProduct.yearly),
      DateTime(2027, 10, 12, 10),
    );
    expect(
      nextPaymentOn(oct12, PlanProduct.monthly),
      DateTime(2026, 11, 12, 10),
    );
    // A day the next month does not have is its last day, as Play bills.
    expect(
      nextPaymentOn(DateTime(2027, 1, 31, 9).toUtc(), PlanProduct.monthly),
      DateTime(2027, 2, 28, 9),
    );
    expect(
      nextPaymentOn(DateTime(2028, 2, 29, 9).toUtc(), PlanProduct.yearly),
      DateTime(2029, 2, 28, 9),
    );
    expect(
      nextPaymentOn(DateTime(2026, 12, 15, 9).toUtc(), PlanProduct.monthly),
      DateTime(2027, 1, 15, 9),
    );
  });

  test('next payment in London: 00:30 on the morning the clocks go back is the '
      '25th, and so is the next payment', () {
    // 23:30 UTC on Sat 24 Oct 2026 is 00:30 BST on Sun 25 Oct.
    final bought = DateTime.utc(2026, 10, 24, 23, 30);
    final next = nextPaymentOn(bought, PlanProduct.monthly);
    expect((next.year, next.month, next.day), (2026, 11, 25));
    final year = nextPaymentOn(bought, PlanProduct.yearly);
    expect((year.year, year.month, year.day), (2027, 10, 25));
  }, skip: _londonOnly);
}
