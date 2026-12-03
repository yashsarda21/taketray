import 'package:flutter/material.dart';
import 'package:taketray/features/practice_guide/views/practice_loop.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// Asks "Take a 2-minute practice run?" in a bottom sheet (`guide.js`
/// `sheets.gdStart`, D-222): the small loop, the title and text, **Start**
/// and **Skip**, and a footnote.
///
/// True for Start, false for Skip and null for a swipe down, Back or a tap
/// outside. The caller treats null as Skip: nothing starts, the guide counts
/// as offered and Home's tip shows.
///
/// From text 1.5 the loop and the footnote are left out, and the title and
/// text scroll above the buttons, which stay pinned to the bottom of the
/// sheet.
Future<bool?> showPracticeStartSheet(BuildContext context) =>
    showTtSheet<bool>(context, builder: (_) => const _PracticeStartSheet());

class _PracticeStartSheet extends StatelessWidget {
  const new();

  void _answer(BuildContext context, {required bool start}) =>
      Navigator.of(context).pop(start);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final scheme = context.scheme;
    final large =
        MediaQuery.textScalerOf(context).scale(1) >= TtMetrics.largeTextScale;
    final text = tt.text.material;

    return TtSheet(
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(
          TtMetrics.practiceStartPadSide -
              TtMetrics.sheetFooterPaddingHorizontal,
          // The gap and the buttons' own margin, less what the sheet adds.
          TtMetrics.practiceStartGap +
              TtMetrics.practiceStartActionsTop -
              TtMetrics.sheetFooterPaddingTop,
          TtMetrics.practiceStartPadSide -
              TtMetrics.sheetFooterPaddingHorizontal,
          TtMetrics.practiceStartPadBottom - TtMetrics.sheetFooterPaddingBottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TtMetrics.practiceStartGap,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: TtMetrics.practiceStartActionsGap,
              children: [
                TtButton(
                  label: l10n.guideStart,
                  size: TtButtonSize.large,
                  expand: true,
                  onPressed: () => _answer(context, start: true),
                ),
                TtButton(
                  label: l10n.guideSkip,
                  kind: TtButtonKind.text,
                  expand: true,
                  onPressed: () => _answer(context, start: false),
                ),
              ],
            ),
            if (!large)
              Text(
                l10n.guideStartFoot,
                textAlign: TextAlign.center,
                style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(
          left: TtMetrics.practiceStartPadSide,
          top: TtMetrics.practiceStartPadTop,
          right: TtMetrics.practiceStartPadSide,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TtMetrics.practiceStartGap,
          children: [
            if (!large)
              const Padding(
                padding: EdgeInsets.only(
                  top: TtMetrics.practiceStartLoopTop,
                  bottom: TtMetrics.practiceStartLoopBottom,
                ),
                child: PracticeLoop(mini: true),
              ),
            Semantics(
              header: true,
              child: Text(
                l10n.guideStartTitle,
                style: text.headlineSmall!.copyWith(color: scheme.onSurface),
              ),
            ),
            Text(
              l10n.guideStartBody,
              style: text.bodyLarge!.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
