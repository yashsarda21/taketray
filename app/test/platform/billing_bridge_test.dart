import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/platform/billing_api.g.dart';
import 'package:taketray/platform/billing_bridge.dart';

/// A [BillingHostApi] whose answers a test sets, and which remembers what it
/// was called with.
class _StubApi extends BillingHostApi {
  ProductsMsg productsAnswer = ProductsMsg(
    status: BillingStatusMsg.ok,
    products: [],
  );
  PurchasesMsg purchasesAnswer = PurchasesMsg(
    status: BillingStatusMsg.ok,
    purchases: [],
  );
  PurchasesMsg buyAnswer = PurchasesMsg(
    status: BillingStatusMsg.ok,
    purchases: [],
  );
  Exception? error;

  final List<String> calls = [];
  final List<(String, String?)> buys = [];

  void _record(String name) {
    calls.add(name);
    final e = error;
    if (e != null) throw e;
  }

  @override
  Future<ProductsMsg> products() async {
    _record('products');
    return productsAnswer;
  }

  @override
  Future<PurchasesMsg> purchases() async {
    _record('purchases');
    return purchasesAnswer;
  }

  @override
  Future<PurchasesMsg> buy(String productId, String? offerId) async {
    buys.add((productId, offerId));
    _record('buy');
    return buyAnswer;
  }
}

PricePhaseMsg _phase(
  int micros,
  String period,
  int cycles,
  RecurrenceMsg recurrence,
) => PricePhaseMsg(
  priceMicros: micros,
  currencyCode: 'INR',
  billingPeriod: period,
  billingCycleCount: cycles,
  recurrence: recurrence,
);

PurchaseMsg _purchase(
  String productId, {
  bool pending = false,
  bool autoRenewing = true,
  int timeMs = 1760000000000,
}) => PurchaseMsg(
  productId: productId,
  pending: pending,
  autoRenewing: autoRenewing,
  purchaseTimeMs: timeMs,
);

/// Captures log lines (the raw message, so a leak cannot hide).
List<LogRecord> _record() {
  final records = <LogRecord>[];
  final sub = Logger.root.onRecord.listen(records.add);
  addTearDown(sub.cancel);
  return records;
}

void main() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const flutterChannel =
      'dev.flutter.pigeon.taketray.BillingFlutterApi.onPurchasesChanged';

  late _StubApi api;
  late PigeonBillingBridge bridge;

  setUp(() {
    api = _StubApi();
    bridge = PigeonBillingBridge(api: api);
  });

  tearDown(() => bridge.dispose());

  /// Kotlin calling `BillingFlutterApi.onPurchasesChanged(purchases)`.
  Future<void> nativeSends(PurchasesMsg purchases) async {
    final reply = Completer<ByteData?>();
    await messenger.handlePlatformMessage(
      flutterChannel,
      BillingFlutterApi.pigeonChannelCodec.encodeMessage(<Object?>[purchases]),
      reply.complete,
    );
    await reply.future;
  }

  test('products map phases, periods, cycles and recurrence; an unknown '
      'product id is dropped', () async {
    api.productsAnswer = ProductsMsg(
      status: BillingStatusMsg.ok,
      products: [
        ProductMsg(
          productId: 'taketray_monthly',
          offers: [
            OfferMsg(
              basePlanId: 'monthly',
              offerId: 'launch',
              phases: [
                _phase(129000000, 'P1M', 12, RecurrenceMsg.finite),
                _phase(149000000, 'P1M', 0, RecurrenceMsg.infinite),
              ],
            ),
            OfferMsg(
              basePlanId: 'monthly',
              phases: [_phase(149000000, 'P1M', 0, RecurrenceMsg.infinite)],
            ),
          ],
        ),
        ProductMsg(productId: 'someone_elses_product', offers: []),
        ProductMsg(
          productId: 'taketray_yearly',
          offers: [
            OfferMsg(
              basePlanId: 'yearly',
              offerId: 'launch',
              phases: [
                _phase(899000000, 'P1Y', 1, RecurrenceMsg.once),
                _phase(1199000000, 'P1Y', 0, RecurrenceMsg.infinite),
              ],
            ),
          ],
        ),
      ],
    );

    final answer = await bridge.products();

    expect(api.calls, ['products']);
    expect(answer.status, BillingStatus.ok);
    expect(answer.products.map((p) => p.product), [
      PlanProduct.monthly,
      PlanProduct.yearly,
    ]);
    final monthly = answer.products.first;
    expect(
      [for (final o in monthly.offers) (o.basePlanId, o.offerId)],
      [('monthly', 'launch'), ('monthly', null)],
    );
    final launch = monthly.offers.first.phases;
    expect(
      [
        for (final p in launch)
          (p.priceMicros, p.currency, p.period, p.cycles, p.recurrence),
      ],
      [
        (129000000, 'INR', 'P1M', 12, Recurrence.finite),
        (149000000, 'INR', 'P1M', 0, Recurrence.infinite),
      ],
    );
    final yearly = answer.products.last.offers.single.phases;
    expect(
      [
        for (final p in yearly)
          (p.priceMicros, p.currency, p.period, p.cycles, p.recurrence),
      ],
      [
        (899000000, 'INR', 'P1Y', 1, Recurrence.once),
        (1199000000, 'INR', 'P1Y', 0, Recurrence.infinite),
      ],
    );
  });

  test('every status Kotlin can answer maps to its own', () async {
    final table = {
      BillingStatusMsg.ok: BillingStatus.ok,
      BillingStatusMsg.unavailable: BillingStatus.unavailable,
      BillingStatusMsg.error: BillingStatus.error,
      BillingStatusMsg.userCancelled: BillingStatus.userCancelled,
      BillingStatusMsg.alreadyOwned: BillingStatus.alreadyOwned,
      BillingStatusMsg.busy: BillingStatus.busy,
    };
    expect(table.keys, BillingStatusMsg.values);
    for (final MapEntry(key: msg, value: status) in table.entries) {
      api
        ..productsAnswer = ProductsMsg(status: msg, products: [])
        ..purchasesAnswer = PurchasesMsg(status: msg, purchases: [])
        ..buyAnswer = PurchasesMsg(status: msg, purchases: []);
      expect((await bridge.products()).status, status, reason: '$msg');
      expect((await bridge.purchases()).status, status, reason: '$msg');
      expect(
        (await bridge.buy(PlanProduct.monthly)).status,
        status,
        reason: '$msg',
      );
    }
  });

  test('purchases map to PlayPurchase in UTC; a PlatformException is status '
      'error, code logged', () async {
    api.purchasesAnswer = PurchasesMsg(
      status: BillingStatusMsg.ok,
      purchases: [
        _purchase('taketray_yearly'),
        _purchase('another_app_product'),
        _purchase(
          'taketray_monthly',
          pending: true,
          autoRenewing: false,
          timeMs: 1760086400123,
        ),
      ],
    );

    final answer = await bridge.purchases();

    expect(answer.status, BillingStatus.ok);
    expect(
      [
        for (final p in answer.purchases)
          (p.product, p.pending, p.autoRenewing, p.purchasedAt),
      ],
      [
        (PlanProduct.yearly, false, true, DateTime.utc(2025, 10, 9, 8, 53, 20)),
        (
          PlanProduct.monthly,
          true,
          false,
          DateTime.utc(2025, 10, 10, 8, 53, 20, 123),
        ),
      ],
    );
    expect(answer.purchases.every((p) => p.purchasedAt.isUtc), isTrue);

    final records = _record();
    const secret = 'GPA.1234-5678-SECRET purchase token abc';
    for (final call in ['products', 'purchases', 'buy']) {
      api.error = PlatformException(
        code: 'native-error',
        message: secret,
        details: secret,
      );
      final status = switch (call) {
        'products' => (await bridge.products()).status,
        'purchases' => (await bridge.purchases()).status,
        _ => (await bridge.buy(PlanProduct.yearly, offerId: 'launch')).status,
      };
      expect(status, BillingStatus.error, reason: call);
    }
    // An unknown failure (not a PlatformException) is an error too.
    api.error = const FormatException('boom');
    expect((await bridge.purchases()).status, BillingStatus.error);
    expect((await bridge.purchases()).purchases, isEmpty);

    final logged = [
      for (final r in records)
        if (r.loggerName == 'billingBridge') r.message,
    ];
    expect(logged.where((m) => m.contains('native-error')), hasLength(3));
    expect(logged.any((m) => m.contains('FormatException')), isTrue);
    for (final message in logged) {
      expect(message, isNot(contains('SECRET')));
      expect(message, isNot(contains('boom')));
      expect(message, isNot(contains('token')));
    }
  });

  test('buy passes the product id and offer id', () async {
    api.buyAnswer = PurchasesMsg(
      status: BillingStatusMsg.ok,
      purchases: [_purchase('taketray_monthly')],
    );

    final launch = await bridge.buy(PlanProduct.monthly, offerId: 'launch');
    final base = await bridge.buy(PlanProduct.yearly);

    expect(api.buys, [
      ('taketray_monthly', 'launch'),
      ('taketray_yearly', null),
    ]);
    expect(launch.status, BillingStatus.ok);
    expect(launch.purchases.single.product, PlanProduct.monthly);
    expect(base.purchases.single.product, PlanProduct.monthly);
  });

  test('onPurchasesChanged reaches changes', () async {
    final seen = <PlayPurchases>[];
    final sub = bridge.changes.listen(seen.add);
    addTearDown(sub.cancel);

    await nativeSends(
      PurchasesMsg(
        status: BillingStatusMsg.ok,
        purchases: [
          _purchase('taketray_monthly', pending: true),
          _purchase('not_ours'),
        ],
      ),
    );
    await nativeSends(
      PurchasesMsg(status: BillingStatusMsg.error, purchases: []),
    );
    await pumpEventQueue();

    expect(seen.map((s) => s.status), [BillingStatus.ok, BillingStatus.error]);
    expect(seen.first.purchases.single.product, PlanProduct.monthly);
    expect(seen.first.purchases.single.pending, isTrue);
    expect(seen.last.purchases, isEmpty);
  });

  test('the provider is the Pigeon bridge; disposed, Kotlin no longer reaches '
      'it', () async {
    final container = ProviderContainer.test();
    final real = container.read(billingBridgeProvider);
    expect(real, isA<PigeonBillingBridge>());
    final seen = <PlayPurchases>[];
    real.changes.listen(seen.add);
    container.dispose();

    await nativeSends(PurchasesMsg(status: BillingStatusMsg.ok, purchases: []));
    await pumpEventQueue();
    expect(seen, isEmpty);
  });
}
