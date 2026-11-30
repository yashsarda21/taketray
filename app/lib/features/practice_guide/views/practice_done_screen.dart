import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/views/practice_loop.dart';
import 'package:taketray/features/practice_guide/views/practice_page.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The practice guide's last page, step 7 (Phase 14, D-218): the whole loop
/// in one line, and **Finish**, which ends the run (`practiceExit(finish)`).
///
/// There is no Skip guide here: Finish is the only way on. The body scrolls
/// at large text and Finish stays pinned under it. The heading gets the focus
/// when the page appears.
class PracticeDoneScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<PracticeDoneScreen> createState() => _PracticeDoneScreenState();
}

class _PracticeDoneScreenState extends ConsumerState<PracticeDoneScreen>
    with PracticeEnding {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final scheme = context.scheme;
    final text = tt.text.material;
    return PracticePageFrame(
      step: 7,
      fill: true,
      foot: TtButton(
        label: l10n.guideFinish,
        size: TtButtonSize.large,
        expand: true,
        onPressed: () => end(PracticeEnd.finish),
      ),
      children: [
        const Spacer(),
        const PracticeLoop(),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TtMetrics.practiceCopyGap,
          children: [
            PracticeHeading(l10n.guideDoneTitle),
            Text(
              l10n.guideDoneLine,
              style: text.bodyLarge!.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              l10n.guideDoneReplay,
              style: text.bodyLarge!.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: TtMetrics.practiceSafeGap,
          children: [
            ExcludeSemantics(
              child: Icon(
                Symbols.verified_user_rounded,
                fill: 1,
                size: TtMetrics.practiceSafeIcon,
                color: scheme.primary,
              ),
            ),
            Expanded(
              child: Text(
                l10n.guideDoneSafe,
                style: text.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        const Spacer(),
      ],
    );
  }
}
