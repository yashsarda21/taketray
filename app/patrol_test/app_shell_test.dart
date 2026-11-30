import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:taketray/app.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray/features/settings/views/settings_screen.dart';
import 'package:taketray/features/tagging/views/to_tag_screen.dart';
import 'package:taketray_ui/taketray_ui.dart';

import 'support/large_title.dart';
import 'support/onboarded.dart';

void main() {
  patrolTest('opens on Reels and switches tabs', ($) async {
    await $.pumpWidgetAndSettle(
      ProviderScope(overrides: onboardedOverrides, child: const TakeTrayApp()),
    );

    // The tab title also appears in the nav pill, so the screen
    // assertions look inside the screen only. Home's large header draws its
    // title twice (the heading, and the toolbar's copy at opacity 0, D-195):
    // the check is on the heading.
    expect($(ReelsScreen).$(expandedLargeTitle('Reels')), findsOneWidget);

    await $(TtNavPill).$('To tag').tap();
    expect($(ToTagScreen).$('To tag'), findsOneWidget);

    await $(TtNavPill).$('Settings').tap();
    expect($(SettingsScreen).$('Settings'), findsOneWidget);
  });
}
