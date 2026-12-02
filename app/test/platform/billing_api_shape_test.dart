import 'package:flutter_test/flutter_test.dart';

import '../support/billing_api_fields.dart';

/// R15-3 (D-229): the billing contract's generated message classes carry no
/// token, signature, JSON, order id or account. Kotlin keeps them.
void main() {
  test('the scan reads the generated message classes and their fields', () {
    final fields = billingMessageFields();
    // Guards the scan itself: an empty or misread file must not pass the
    // shape test by finding nothing.
    expect(
      fields,
      containsAll(<String>[
        'PricePhaseMsg.priceMicros',
        'PricePhaseMsg.currencyCode',
        'OfferMsg.basePlanId',
        'OfferMsg.offerId',
        'OfferMsg.phases',
        'ProductMsg.productId',
        'ProductsMsg.status',
        'PurchaseMsg.productId',
        'PurchaseMsg.pending',
        'PurchaseMsg.autoRenewing',
        'PurchaseMsg.purchaseTimeMs',
        'PurchasesMsg.purchases',
      ]),
    );
    expect(
      billingMessageFieldsWith(['product']),
      contains('PurchaseMsg.productId'),
    );
  });

  test('no generated message field names a token, signature, JSON, order '
      'or account', () {
    expect(
      billingMessageFieldsWith([
        'token',
        'signature',
        'json',
        'order',
        'account',
      ]),
      isEmpty,
    );
  });
}
