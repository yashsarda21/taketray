import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../patrol_test/support/test_billing.dart';

/// The helper of the on-device subscription flows (patrol_test/support): the
/// channel wrapper sends exactly the method names and keys the Kotlin
/// handler (`DebugBillingHooks.kt`) answers to, only the switches a flow
/// names, and refuses a value Kotlin would refuse before it reaches the
/// phone. The calls that go through the app's container
/// (`moveFreeWeek`, `setFakePlay`) need the app and run on the phone.
void main() {
  group('TestBilling', () {
    const channel = MethodChannel('test/test_billing_fake');
    late List<MethodCall> calls;
    late Object? Function(MethodCall call) reply;

    setUp(() {
      calls = [];
      reply = (_) => null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return reply(call);
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('the channel is the one Kotlin and the Settings group use', () {
      expect(TestBilling.channelName, 'app.taketray/test_billing');
    });

    test('each call is the method of the same name', () async {
      final billing = TestBilling(channel);
      reply = (call) => call.method == 'state' ? <String, Object?>{} : null;

      await billing.state();
      await billing.set(reachable: false);
      await billing.completePending();
      await billing.reset();

      expect(
        [for (final c in calls) c.method],
        ['state', 'set', 'completePending', 'reset'],
      );
    });

    test('set sends only the switches that were named, under their own '
        'names', () async {
      final billing = TestBilling(channel);

      await billing.set(
        owned: 'yearly',
        pending: true,
        autoRenewing: false,
        monthlyOffer: false,
        yearlyOffer: true,
        reachable: false,
        nextBuy: 'already_owned',
      );
      expect(calls.single.arguments, <String, Object?>{
        'owned': 'yearly',
        'pending': true,
        'autoRenewing': false,
        'monthlyOffer': false,
        'yearlyOffer': true,
        'reachable': false,
        'nextBuy': 'already_owned',
      });

      calls.clear();
      await billing.set(nextBuy: 'pending');
      expect(calls.single.arguments, <String, Object?>{'nextBuy': 'pending'});

      calls.clear();
      await billing.set(reachable: true);
      expect(calls.single.arguments, <String, Object?>{
        'reachable': true,
      }, reason: 'a false or true value is a value; only null is "not named"');
    });

    test('set with nothing named sends an empty map, which changes nothing '
        'in Kotlin', () async {
      await TestBilling(channel).set();
      expect(calls.single.arguments, <String, Object?>{});
    });

    test('a value Kotlin would refuse never reaches the phone', () async {
      final billing = TestBilling(channel);

      expect(() => billing.set(owned: 'weekly'), throwsArgumentError);
      expect(() => billing.set(owned: 'Yearly'), throwsArgumentError);
      expect(() => billing.set(nextBuy: 'fail'), throwsArgumentError);
      expect(() => billing.set(nextBuy: 'already owned'), throwsArgumentError);
      expect(calls, isEmpty, reason: 'nothing was sent');
    });

    test('every value of owned and nextBuy Kotlin knows is accepted', () async {
      final billing = TestBilling(channel);
      for (final owned in ['none', 'monthly', 'yearly']) {
        await billing.set(owned: owned);
      }
      for (final next in [
        'success',
        'cancel',
        'error',
        'pending',
        'already_owned',
      ]) {
        await billing.set(nextBuy: next);
      }
      expect(calls.length, 8);
    });

    test('state is the map the handler answers, and an empty one when it '
        'answers nothing', () async {
      final billing = TestBilling(channel);
      reply = (_) => <Object?, Object?>{
        'owned': 'none',
        'acknowledged': <Object?>['taketray_yearly'],
      };
      final state = await billing.state();
      expect(state['owned'], 'none');
      expect(state['acknowledged'], ['taketray_yearly']);

      reply = (_) => null;
      expect(await billing.state(), isEmpty);
    });

    test(
      "a failure of the handler is the caller's: it is not swallowed",
      () async {
        reply = (_) => throw PlatformException(code: 'bad-argument');
        await expectLater(
          TestBilling(channel).set(reachable: true),
          throwsA(isA<PlatformException>()),
        );
      },
    );
  });

  test('the free week is over by the minute the flows move it past', () {
    // The flows move the week's start back by this much (`moveFreeWeek`); the
    // week is exactly seven days (R15-7), so a minute more is "ended".
    expect(freeWeekOver, const Duration(days: 7, minutes: 1));
    expect(freeWeekEndsTomorrow, const Duration(days: 6));
    expect(freeWeekOver, greaterThan(const Duration(days: 7)));
  });
}
