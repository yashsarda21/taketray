import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/views/locked_sheet.dart';
import 'package:taketray/features/subscription/views/require_plan.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../../support/fixed_entitlement.dart';

/// The free week ended a day ago, no plan, confirmed by Play: every gate
/// locks.
Entitlement get weekEnded => fixedEntitlement(PlanState.ended);

/// The locked sheet's title for [lock] (hub 43, verbatim).
String lockedTitle(LockContext lock) => switch (lock) {
  LockContext.tag => 'Subscribe to tag clips',
  LockContext.send => 'Subscribe to send reels',
  LockContext.add => 'Subscribe to add videos',
  LockContext.addPhotos => 'Subscribe to add videos and photos',
  LockContext.reel => 'Subscribe to plan new reels',
};

/// The locked sheet's reason for [lock], after the free week (`ended`) or
/// after a plan (`lapsed`).
String lockedReason(LockContext lock, {bool lapsed = false}) {
  final why = lapsed ? 'Your plan has ended' : 'Your free week has ended';
  return switch (lock) {
    LockContext.tag => '$why, so tagging needs a plan.',
    LockContext.send =>
      '$why, so sending clips to CapCut, Instagram Edits or VN needs a plan.',
    LockContext.add =>
      "$why, so adding friends' videos and earlier days needs a plan.",
    LockContext.addPhotos => '$why, so adding videos and photos needs a plan.',
    LockContext.reel => '$why, so new reels need a plan.',
  };
}

const String lockedSafeNote =
    'Your reels and clips are safe. You can still watch them, keep Shooting '
    'mode on and export a backup.';

/// The one locked sheet on screen.
Finder get lockedSheet => find.byType(LockedSheet);

/// Expects exactly one locked sheet, for [lock].
void expectLocked(LockContext lock) {
  expect(lockedSheet, findsOneWidget, reason: 'one locked sheet');
  expect(
    find.descendant(of: lockedSheet, matching: find.text(lockedTitle(lock))),
    findsOneWidget,
    reason: 'the ${lock.name} sheet',
  );
}

/// Expects no locked sheet.
void expectNoLock() => expect(lockedSheet, findsNothing);

/// Closes the locked sheet with Not now.
Future<void> notNow(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: lockedSheet,
      matching: find.widgetWithText(TtButton, 'Not now'),
    ),
  );
  await tester.pumpAndSettle();
}
