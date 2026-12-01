import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/app.dart';
import 'package:taketray/features/reels/views/reels_screen.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../patrol_test/support/large_title.dart';
import '../support/test_app.dart';
import '../support/vm_harness.dart';

/// `expandedLargeTitle`, which the on-device app-shell test reads Home's title
/// with: Material draws the large header's title twice (D-195), and the first
/// S24 run of Phase 12B found 2 where the test expected 1.
void main() {
  Future<void> pumpHome(WidgetTester tester) async {
    final h = VmHarness();
    await tester.pumpWidget(
      ProviderScope(overrides: h.appOverrides, child: const TakeTrayApp()),
    );
    await tester.pumpAndSettle();
  }

  Finder inHome(Finder matching) =>
      find.descendant(of: find.byType(ReelsScreen), matching: matching);

  testApp('the words alone find the header twice, the heading once', (
    tester,
  ) async {
    await pumpHome(tester);

    // The old finder: the heading and the toolbar's copy.
    expect(inHome(find.text('Reels')), findsNWidgets(2));
    // The new one: the heading.
    expect(inHome(expandedLargeTitle('Reels')), findsOneWidget);
  });

  testApp('it is not the copy in the bar (the one under the toolbar)', (
    tester,
  ) async {
    await pumpHome(tester);

    expect(
      find.descendant(
        of: find.byType(NavigationToolbar),
        matching: expandedLargeTitle('Reels'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(NavigationToolbar),
        matching: find.text('Reels'),
      ),
      findsOneWidget,
      reason: 'the toolbar does hold the other copy',
    );
    // It is the page title: the bigger style, not the bar's.
    final heading = tester.widget<Text>(inHome(expandedLargeTitle('Reels')));
    final tt = tester.element(find.byType(ReelsScreen)).tt;
    expect(heading.style?.fontSize, tt.text.pageTitle.fontSize);
  });

  testApp('other words, or no header, find nothing', (tester) async {
    await pumpHome(tester);

    expect(inHome(expandedLargeTitle('To tag')), findsNothing);
    expect(inHome(expandedLargeTitle('')), findsNothing);
  });
}
