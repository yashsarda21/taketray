import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The Ready to edit question (D-212, D-213) in the Patrol flows that send a
/// reel to CapCut or Instagram Edits.
///
/// With the editors hook recording intents the editor never takes the front,
/// so the question is not asked after a send; it is asked only after
/// `simulateEditorRoundTrip` (`lifecycle.dart`). [expectNoReadyQuestion] is
/// the absent half of that.

final AppLocalizations _l10n = lookupAppLocalizations(const Locale('en'));

/// "Mark {reel} as Ready to edit?", inside a dialog.
Finder readyQuestionOf(String reelName) => find.descendant(
  of: find.byWidgetPredicate((w) => w is TtDialog, description: 'TtDialog'),
  matching: find.text(_l10n.markStatusTitle(reelName, _l10n.statusReady)),
);

/// The Ready to edit question for [reelName] is not on the screen at any
/// frame for [within] (3 s: the app waits 2 s for the editor to take the
/// front, and drops the question after that).
///
/// A wait that only ends by time, so it is for an absence only: the caller
/// has already waited for a positive sign (the send's snack, the banner), and
/// no dialog of any kind may be open at the end.
Future<void> expectNoReadyQuestion(
  PatrolIntegrationTester $,
  String reelName, {
  Duration within = const Duration(seconds: 3),
}) async {
  final question = readyQuestionOf(reelName);
  final end = DateTime.now().add(within);
  while (DateTime.now().isBefore(end)) {
    expect(
      question.evaluate().length,
      0,
      reason: 'no Ready to edit question while the editor is not in front',
    );
    await $.tester.pump(const Duration(milliseconds: 250));
  }
  expect(
    find
        .byWidgetPredicate((w) => w is TtDialog, description: 'TtDialog')
        .evaluate()
        .length,
    0,
    reason: 'no dialog of any kind',
  );
}
