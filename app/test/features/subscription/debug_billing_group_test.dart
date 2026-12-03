import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/models/app_settings.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/editors/view_models/copies_storage_controller.dart';
import 'package:taketray/features/media_access/view_models/media_access_controller.dart';
import 'package:taketray/features/notifications/view_models/notification_access_controller.dart';
import 'package:taketray/features/settings/view_models/settings_controller.dart';
import 'package:taketray/features/settings/views/settings_screen.dart';
import 'package:taketray/features/subscription/debug/debug_billing_group.dart';
import 'package:taketray/features/subscription/debug/debug_billing_switches.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/platform/files_bridge.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fake_files_bridge.dart';
import '../../support/fake_settings.dart';
import '../../support/pump_screen.dart';
import '../../support/test_app.dart';
import '../../support/view_model_fakes.dart';
import '../../support/vm_harness.dart';

/// Friday 9 October 2026, 10:00 UTC: the harness's "now".
final DateTime _t0 = DateTime.utc(2026, 10, 9, 10);

const _label = 'Fake Google Play · TakeTray Dev only';

/// The debug channel of TakeTray Dev, mocked: it keeps the switches the way
/// `DebugBillingHandler` does and records every call.
class _DebugChannel {
  _DebugChannel() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, _handle);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
  }

  final MethodChannel channel = const MethodChannel(
    'app.taketray/test_billing',
  );
  final List<(String, Object?)> calls = [];

  /// A failure to answer every call with, or null.
  PlatformException? failing;

  Map<String, Object?> switches = defaults();

  static Map<String, Object?> defaults() => {
    'owned': 'none',
    'pending': false,
    'autoRenewing': true,
    'monthlyOffer': true,
    'yearlyOffer': true,
    'reachable': true,
    'nextBuy': 'success',
    'acknowledged': <String>[],
  };

  Future<Object?> _handle(MethodCall call) async {
    calls.add((call.method, call.arguments));
    final failure = failing;
    if (failure != null) throw failure;
    switch (call.method) {
      case 'state':
        return Map<String, Object?>.of(switches);
      case 'set':
        switches.addAll((call.arguments as Map).cast<String, Object?>());
        return Map<String, Object?>.of(switches);
      case 'completePending':
        switches['pending'] = false;
        return null;
      case 'reset':
        switches = defaults();
        return null;
    }
    throw MissingPluginException();
  }

  /// The arguments of every `set`, in order.
  List<Map<Object?, Object?>> get sets => [
    for (final (method, arguments) in calls)
      if (method == 'set') (arguments! as Map).cast<Object?, Object?>(),
  ];

  List<String> get methods => [for (final (method, _) in calls) method];
}

/// What Settings needs besides the group, as `settings_screen_test` gives it.
List<Override> _settingsOverrides() => [
  notificationAccessControllerProvider.overrideWith(
    () => FakeNotificationAccess(
      const NotificationAccess(granted: true, canAsk: false, sdkInt: 34),
    ),
  ),
  settingsControllerProvider.overrideWith(
    () => FakeSettings(const AppSettings()),
  ),
  mediaAccessControllerProvider.overrideWith(
    () => FakeAccess(null, loading: true),
  ),
  lastExportProvider.overrideWith((ref) async => null),
  copiesSummaryProvider.overrideWith(
    (ref) => Stream.value(const CopiesSummary(bytes: 0, reels: 0)),
  ),
];

Finder _groupLabel(String text) => find.byWidgetPredicate(
  (w) => w is TtGroupLabel && w.text == text,
  description: 'a group label "$text"',
);

Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(TtListRow));

Finder _switchOf(String title) =>
    find.descendant(of: _row(title), matching: find.byType(TtSwitch));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => pumpEventQueue(times: 50));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _tapRow(WidgetTester tester, String title) async {
  await tester.ensureVisible(_row(title));
  await tester.pump();
  await tester.tap(_row(title));
  await tester.pump();
}

Future<void> _choose(WidgetTester tester, String row, String item) async {
  await _tapRow(tester, row);
  await tester.pumpAndSettle();
  // The open menu is above the page: its entry is the last one with the text
  // ("Pending" is also a row's title).
  await tester.tap(find.text(item).last);
  await _settle(tester);
}

Future<void> _toggle(WidgetTester tester, String title) async {
  await tester.ensureVisible(_switchOf(title));
  await tester.pump();
  await tester.tap(_switchOf(title));
  await _settle(tester);
}

void main() {
  late VmHarness h;
  late _DebugChannel debug;

  /// Just the group, over the harness's database and a real entitlement.
  Future<ProviderContainer> pumpGroup(
    WidgetTester tester, {
    bool withChannel = true,
    bool realMoments = false,
  }) async {
    h = VmHarness(now: _t0);
    if (withChannel) debug = _DebugChannel();
    final container = await pumpScreen(
      tester,
      const Scaffold(body: SingleChildScrollView(child: DebugBillingGroup())),
      overrides: [
        ...h.overrides,
        if (realMoments)
          freeWeekMomentsProvider.overrideWith(FreeWeekMoments.new),
      ],
      realEntitlement: true,
      size: const Size(360, 1700),
    );
    // The app watches the entitlement for good; here it is started by hand.
    container.read(entitlementControllerProvider);
    await _settle(tester);
    return container;
  }

  Entitlement entitlementOf(ProviderContainer c) =>
      c.read(entitlementControllerProvider).requireValue;

  group('in a debug test build', () {
    testApp(
      'in a debug test build, Settings ends with the Fake Google Play group',
      (tester) async {
        h = VmHarness(now: _t0);
        debug = _DebugChannel();
        // The harness brings the files bridge too.
        final overrides = [..._settingsOverrides(), ...h.overrides];
        await pumpScreen(
          tester,
          const SettingsScreen(),
          overrides: overrides,
          realEntitlement: true,
          size: const Size(360, 3000),
        );
        await _settle(tester);

        final groupLabels = tester
            .widgetList<TtGroupLabel>(find.byType(TtGroupLabel))
            .map((l) => l.text)
            .toList();
        expect(groupLabels.last, _label);
        // The Subscription group (D-236) first, the seven of Phase 10B, and
        // the debug group last.
        expect(groupLabels.first, 'Subscription');
        expect(groupLabels, hasLength(9));
        // Below the About group, the last of the screen's own.
        expect(
          tester.getTopLeft(_groupLabel(_label)).dy,
          greaterThan(tester.getTopLeft(_groupLabel('About')).dy),
        );
        for (final title in const [
          'Purchase',
          'Pending',
          'Renews',
          'Launch offer',
          'Google Play reachable',
          'Next Subscribe',
          'Complete the pending payment',
          'Free week',
          'Show the free-week sheet and Plans-once again',
          'Reset the fake Google Play',
        ]) {
          expect(_row(title), findsOneWidget, reason: title);
        }
      },
    );

    testApp('the rows show what the fake holds', (tester) async {
      debug = _DebugChannel();
      debug.switches
        ..['owned'] = 'yearly'
        ..['pending'] = true
        ..['autoRenewing'] = false
        ..['reachable'] = false
        ..['yearlyOffer'] = false
        ..['nextBuy'] = 'already_owned';
      await pumpGroup(tester, withChannel: false);

      expect(find.text('Now: yearly'), findsOneWidget);
      expect(find.text('Now: yearly only'), findsNothing);
      expect(find.text('Now: already owned'), findsOneWidget);
      expect(tester.widget<TtSwitch>(_switchOf('Pending')).value, isTrue);
      expect(tester.widget<TtSwitch>(_switchOf('Renews')).value, isFalse);
      expect(
        tester.widget<TtSwitch>(_switchOf('Google Play reachable')).value,
        isFalse,
      );
      expect(find.text('Now: monthly only'), findsOneWidget);
    });
  });

  group('without a debug channel behind it (F5)', () {
    testApp('the group renders nothing when the channel is missing', (
      tester,
    ) async {
      final logs = <LogRecord>[];
      final sub = Logger.root.onRecord.listen(logs.add);
      addTearDown(sub.cancel);

      await pumpGroup(tester, withChannel: false);

      expect(find.byType(TtGroupLabel), findsNothing);
      expect(_groupLabel(_label), findsNothing);
      expect(find.byType(TtListRow), findsNothing);
      expect(tester.takeException(), isNull);
      // Logged by type, never by a message.
      expect(
        logs.map((r) => r.message),
        contains(contains('MissingPluginException')),
      );
    });

    testApp('a channel that fails renders nothing too', (tester) async {
      debug = _DebugChannel()
        ..failing = PlatformException(code: 'native-error', message: 'secret');
      await pumpGroup(tester, withChannel: false);

      expect(find.byType(TtListRow), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testApp('Settings without the channel has no Fake Google Play group', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        const SettingsScreen(),
        overrides: [
          ..._settingsOverrides(),
          filesBridgeProvider.overrideWithValue(FakeFilesBridge()),
        ],
        size: const Size(360, 3000),
      );
      await _settle(tester);

      expect(_groupLabel(_label), findsNothing);
      expect(_groupLabel('About'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('each row applies at once, then the entitlement checks again', () {
    testApp('Purchase › yearly: set is sent and the entitlement checks again', (
      tester,
    ) async {
      await pumpGroup(tester);
      final asked = h.billing.purchasesAsked;
      debug.calls.clear();

      await _choose(tester, 'Purchase', 'Yearly');

      expect(debug.sets, [
        {'owned': 'yearly'},
      ]);
      expect(debug.switches['owned'], 'yearly');
      expect(h.billing.purchasesAsked, greaterThan(asked));
      // The row follows the fake's own answer.
      expect(find.text('Now: yearly'), findsOneWidget);
      // The set came before the check: the check asked Play afterwards.
      expect(debug.methods.first, 'set');
    });

    testApp('Purchase › monthly and none send their own value', (tester) async {
      await pumpGroup(tester);
      debug.calls.clear();

      await _choose(tester, 'Purchase', 'Monthly');
      await _choose(tester, 'Purchase', 'None');

      expect(debug.sets, [
        {'owned': 'monthly'},
        {'owned': 'none'},
      ]);
    });

    testApp('the switches send their own key and the opposite value', (
      tester,
    ) async {
      await pumpGroup(tester);
      debug.calls.clear();
      final asked = h.billing.purchasesAsked;

      await _toggle(tester, 'Pending');
      await _toggle(tester, 'Renews');
      await _toggle(tester, 'Google Play reachable');

      expect(debug.sets, [
        {'pending': true},
        {'autoRenewing': false},
        {'reachable': false},
      ]);
      expect(h.billing.purchasesAsked, greaterThanOrEqualTo(asked + 3));
      await _toggle(tester, 'Pending');
      expect(debug.sets.last, {'pending': false});
    });

    testApp('Launch offer sends both offer flags, for each choice', (
      tester,
    ) async {
      await pumpGroup(tester);
      debug.calls.clear();

      await _choose(tester, 'Launch offer', 'Yearly only');
      await _choose(tester, 'Launch offer', 'None');
      await _choose(tester, 'Launch offer', 'Both');

      expect(debug.sets, [
        {'monthlyOffer': false, 'yearlyOffer': true},
        {'monthlyOffer': false, 'yearlyOffer': false},
        {'monthlyOffer': true, 'yearlyOffer': true},
      ]);
    });

    testApp('Next Subscribe sends each choice', (tester) async {
      await pumpGroup(tester);
      debug.calls.clear();

      for (final (item, wire) in const [
        ('Success', 'success'),
        ('Cancel', 'cancel'),
        ('Error', 'error'),
        ('Pending', 'pending'),
        ('Already owned', 'already_owned'),
      ]) {
        await _choose(tester, 'Next Subscribe', item);
        expect(debug.sets.last, {'nextBuy': wire}, reason: item);
      }
      expect(debug.sets, hasLength(5));
    });

    testApp('Complete the pending payment completes it and checks again', (
      tester,
    ) async {
      await pumpGroup(tester);
      debug.switches['pending'] = true;
      debug.calls.clear();
      final asked = h.billing.purchasesAsked;

      await _tapRow(tester, 'Complete the pending payment');
      await _settle(tester);

      expect(debug.methods.first, 'completePending');
      expect(debug.switches['pending'], isFalse);
      expect(h.billing.purchasesAsked, greaterThan(asked));
    });

    testApp('Reset puts the fake back and checks again', (tester) async {
      await pumpGroup(tester);
      await _choose(tester, 'Purchase', 'Monthly');
      debug.calls.clear();
      final asked = h.billing.purchasesAsked;

      await _tapRow(tester, 'Reset the fake Google Play');
      await _settle(tester);

      expect(debug.methods.first, 'reset');
      expect(debug.switches['owned'], 'none');
      expect(find.text('Now: none'), findsWidgets);
      expect(h.billing.purchasesAsked, greaterThan(asked));
    });

    testApp('a set that fails changes nothing and the check is not asked', (
      tester,
    ) async {
      final logs = <LogRecord>[];
      final sub = Logger.root.onRecord.listen(logs.add);
      addTearDown(sub.cancel);
      await pumpGroup(tester);
      final asked = h.billing.purchasesAsked;
      debug.failing = PlatformException(code: 'bad-argument', message: 'x');

      await _choose(tester, 'Purchase', 'Yearly');

      expect(tester.takeException(), isNull);
      expect(h.billing.purchasesAsked, asked);
      expect(find.text('Now: yearly'), findsNothing);
      expect(
        logs.map((r) => r.message),
        contains(contains('PlatformException')),
      );
    });
  });

  group('Free week', () {
    testApp('Free week › ended: the entitlement is ended at once', (
      tester,
    ) async {
      final container = await pumpGroup(tester);
      expect(entitlementOf(container).state, PlanState.trial);

      await _choose(tester, 'Free week', 'Ended');

      final now = entitlementOf(container);
      expect(now.state, PlanState.ended);
      expect(now.unlocks, isFalse);
      // 7 days and 1 minute ago, written as the repository stores it.
      final phone = container.read(phoneStateRepositoryProvider);
      final clock = await phone.planClock();
      expect(clock.startedAt, _t0.subtract(debugEndedAgo));
      expect(clock.latestSeenAt, _t0);
      expect(debugEndedAgo, freeWeekLength + const Duration(minutes: 1));
    });

    testApp('Free week › ends tomorrow: 6 days ago, one day left, unlocked', (
      tester,
    ) async {
      final container = await pumpGroup(tester);

      await _choose(tester, 'Free week', 'Ends tomorrow');

      final now = entitlementOf(container);
      expect(now.state, PlanState.trial);
      expect(now.unlocks, isTrue);
      expect(now.freeWeek.startedAt, _t0.subtract(debugEndsTomorrowAgo));
      expect(debugEndsTomorrowAgo, freeWeekLength - const Duration(days: 1));
      expect(now.freeWeek.daysLeft(_t0), 1);
      expect(now.freeWeek.endsSoon(_t0), isTrue);
    });

    testApp('Free week › start again now: a new week from now, even after '
        'it ended', (tester) async {
      final container = await pumpGroup(tester);
      await _choose(tester, 'Free week', 'Ended');
      expect(entitlementOf(container).state, PlanState.ended);

      await _choose(tester, 'Free week', 'Start again now');

      final now = entitlementOf(container);
      expect(now.state, PlanState.trial);
      expect(now.freeWeek.startedAt, _t0);
      expect(now.freeWeek.dayOf(_t0), 1);
    });

    testApp('the free-week rows never touch the fake Google Play', (
      tester,
    ) async {
      await pumpGroup(tester);
      debug.calls.clear();

      await _choose(tester, 'Free week', 'Ended');

      expect(debug.sets, isEmpty);
      expect(debug.methods, isNot(contains('set')));
    });

    testApp('Show the free-week sheet and Plans-once again clears both flags '
        'and nothing else', (tester) async {
      final container = await pumpGroup(tester);
      final phone = container.read(phoneStateRepositoryProvider);
      await phone.markFreeWeekSheetShown();
      await phone.markPlansAtEndShown();
      await phone.markPurchaseSeen();
      await phone.markPracticeGuideOffered();
      expect(await phone.freeWeekSheetShown(), isTrue);
      expect(await phone.plansAtEndShown(), isTrue);

      await _tapRow(tester, 'Show the free-week sheet and Plans-once again');
      await _settle(tester);

      expect(await phone.freeWeekSheetShown(), isFalse);
      expect(await phone.plansAtEndShown(), isFalse);
      expect(await phone.purchaseEverSeen(), isTrue);
      expect(await phone.practiceGuideOffered(), isTrue);
    });
  });

  testApp('Show the free-week sheet and Plans-once again: the moments read '
      'the cleared flags at once, with no restart (F20)', (tester) async {
    final container = await pumpGroup(tester, realMoments: true);
    final phone = container.read(phoneStateRepositoryProvider);
    await phone.markFreeWeekSheetShown();
    await phone.markPlansAtEndShown();
    container.invalidate(freeWeekMomentsProvider);
    final before = await container.read(freeWeekMomentsProvider.future);
    expect(before.sheetShown, isTrue);
    expect(before.plansAtEndShown, isTrue);

    await _tapRow(tester, 'Show the free-week sheet and Plans-once again');
    await _settle(tester);

    final after = await container.read(freeWeekMomentsProvider.future);
    expect(after.sheetShown, isFalse);
    expect(after.plansAtEndShown, isFalse);
  });

  group('the group is debug-only text', () {
    test('its strings are not in app_en.arb', () {
      final arb = jsonDecode(
        File('lib/l10n/app_en.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final text = jsonEncode(arb);
      expect(text, isNot(contains('Fake Google Play')));
      expect(text, isNot(contains('TakeTray Dev')));
      expect(text, isNot(contains('test_billing')));
    });
  });

  group('DebugBillingSwitches', () {
    test('set sends only the keys it was given', () async {
      final fake = _DebugChannel();
      const switches = DebugBillingSwitches();

      await switches.set(owned: 'yearly', pending: false);
      await switches.set(
        autoRenewing: true,
        monthlyOffer: false,
        yearlyOffer: true,
        reachable: true,
        nextBuy: 'cancel',
      );

      expect(fake.sets, [
        {'owned': 'yearly', 'pending': false},
        {
          'autoRenewing': true,
          'monthlyOffer': false,
          'yearlyOffer': true,
          'reachable': true,
          'nextBuy': 'cancel',
        },
      ]);
    });

    test('state, completePending and reset call their method', () async {
      final fake = _DebugChannel();
      const switches = DebugBillingSwitches();

      expect((await switches.state())['owned'], 'none');
      await switches.completePending();
      await switches.reset();

      expect(fake.methods, ['state', 'completePending', 'reset']);
    });
  });
}
