import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/domain/models/app_settings.dart';
import 'package:taketray/domain/models/media.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/editors/view_models/copies_storage_controller.dart';
import 'package:taketray/features/media_access/view_models/media_access_controller.dart';
import 'package:taketray/features/notifications/view_models/notification_access_controller.dart';
import 'package:taketray/features/settings/view_models/settings_controller.dart';
import 'package:taketray/features/settings/views/settings_screen.dart';
import 'package:taketray/platform/background_bridge.dart';
import 'package:taketray/platform/files_bridge.dart';

import '../../support/fake_files_bridge.dart';
import '../../support/fake_settings.dart';
import '../../support/fixed_clock.dart';
import '../../support/fixed_entitlement.dart';
import '../../support/pump_screen.dart';
import '../../support/test_app.dart';
import '../../support/view_model_fakes.dart';
import '../../support/vm_harness.dart';
import 'plans_support.dart';
import 'subscription_support.dart';

/// The screenshots of Settings › Subscription (hub 44) and of its row in
/// Settings (hub 42), D-236: every state light and dark at 360 x 800, and
/// the hub's 2x state at 2x (R15-16).
///
/// **macOS only, and not on CI** (D-61): the images are made with real text on
/// the owner's Mac (`goldens/macos/`). Make or update them with
/// `tool/flutter test --update-goldens
/// test/features/subscription/subscription_golden_test.dart` from `app/`.
final bool _goldens =
    Platform.isMacOS && !Platform.environment.containsKey('CI');

/// The page in one state: its file name, the entitlement, the text size and
/// what is done on the page before the picture.
typedef _Page = ({
  String name,
  Entitlement entitlement,
  double scale,
  Future<void> Function(WidgetTester tester, VmHarness h)? act,
  bool real,
  void Function(VmHarness h)? before,
});

_Page _page(
  String name,
  Entitlement entitlement, {
  double scale = 1,
  Future<void> Function(WidgetTester tester, VmHarness h)? act,
  bool real = false,
  void Function(VmHarness h)? before,
}) => (
  name: name,
  entitlement: entitlement,
  scale: scale,
  act: act,
  real: real,
  before: before,
);

final List<_Page> _pages = [
  _page('sub_trial', trialDay4),
  _page('sub_yearly', subscriptionStates['yearly']!),
  _page('sub_monthly', subscriptionStates['monthly']!),
  _page('sub_cancelled', subscriptionStates['cancelled']!),
  _page('sub_lapsed', subscriptionStates['lapsed']!),
  _page('sub_ended', subscriptionStates['ended']!),
  _page('sub_pending', subscriptionStates['pending']!),
  // Restore purchase found a plan: the snack over the page, now showing it.
  _page(
    'sub_restored',
    trialDay4,
    real: true,
    before: (h) => h.billing.owned = [boughtOn12Oct(PlanProduct.yearly)],
    act: (tester, h) async {
      await tester.tap(find.text('Restore purchase'));
      await settlePlans(tester);
    },
  ),
  // The hub's 2x state: two buttons that wrap, and every line whole.
  _page('sub_yearly_2x', subscriptionStates['yearly']!, scale: 2),
];

/// Settings with the Subscription group first, in a view just tall enough
/// for it and the start of the next group.
Future<void> _pumpSettings(
  WidgetTester tester, {
  required Entitlement entitlement,
  required Brightness brightness,
}) async {
  await pumpScreen(
    tester,
    const SettingsScreen(),
    entitlement: entitlement,
    overrides: <Override>[
      settingsControllerProvider.overrideWith(
        () => FakeSettings(
          const AppSettings(
            watchedFolders: ['DCIM/Camera', 'WhatsApp/Media/WhatsApp Video'],
          ),
        ),
      ),
      mediaAccessControllerProvider.overrideWith(
        () => FakeAccess(MediaAccessLevel.full),
      ),
      notificationAccessControllerProvider.overrideWith(
        () => FakeNotificationAccess(
          const NotificationAccess(granted: true, canAsk: false, sdkInt: 34),
        ),
      ),
      copiesSummaryProvider.overrideWith(
        (ref) => Stream.value(const CopiesSummary(bytes: 0, reels: 0)),
      ),
      lastExportProvider.overrideWith((ref) async => null),
      filesBridgeProvider.overrideWithValue(FakeFilesBridge()),
      clockProvider.overrideWithValue(FixedClock(fixedEntitlementAt)),
    ],
    brightness: brightness,
    use24Hour: true,
    size: const Size(360, 400),
  );
}

void main() {
  for (final page in _pages) {
    for (final brightness in Brightness.values) {
      final file = '${page.name}_${brightness.name}';
      testApp(file, (tester) async {
        final h = VmHarness(now: plansNow);
        page.before?.call(h);
        await pumpSubscription(
          tester,
          h,
          entitlement: page.entitlement,
          real: page.real,
          brightness: brightness,
          textScale: page.scale,
          size: page.scale > 1 ? const Size(360, 1100) : const Size(360, 800),
        );
        await page.act?.call(tester, h);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/macos/$file.png'),
        );
      }, skip: !_goldens);
    }
  }

  for (final (name, entitlement) in [
    ('trial', trialDay4),
    ('yearly', subscriptionStates['yearly']!),
  ]) {
    for (final brightness in Brightness.values) {
      final file = 'settings_sub_row_${name}_${brightness.name}';
      testApp(file, (tester) async {
        await _pumpSettings(
          tester,
          entitlement: entitlement,
          brightness: brightness,
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/macos/$file.png'),
        );
      }, skip: !_goldens);
    }
  }
}
