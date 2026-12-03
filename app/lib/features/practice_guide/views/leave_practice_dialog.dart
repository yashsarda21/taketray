import 'package:flutter/widgets.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// Asks "Leave the practice run?" (`guide.js` `dialogs.gdLeave`, D-219): no
/// icon, the line that the practice reel and clips will be cleared and the
/// guide can be replayed from Settings, and **Keep going** / **Leave**.
///
/// True for Leave. Keep going, a tap outside and Back (which the practice's
/// back button dispatcher turns into closing the dialog) are false: the run
/// goes on where it was.
Future<bool> showLeavePracticeDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final answer = await showTtDialog<bool>(
    context,
    title: l10n.guideLeaveTitle,
    body: l10n.guideLeaveBody,
    actions: [
      TtDialogAction(false, l10n.guideKeepGoing),
      TtDialogAction(true, l10n.guideLeave),
    ],
  );
  return answer ?? false;
}
