import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

// Which way the guide ended and an error's type only (D-10).
final Logger _log = Logger('practicePage');

/// The frame of the guide's two full pages (Phase 14, D-218; `guide.css`
/// `.gd-page`): the top row, a body that scrolls, and a button pinned under
/// it that stays in place at any text size.
///
/// The body is [children] in a column [TtMetrics.practicePageGap] apart. With
/// [fill] a `Spacer` among them takes the room a short page has left over (the
/// done page centres its content that way) and costs nothing on a long one.
/// That asks the children for their intrinsic height, so only a page of plain
/// text and tiles uses it; the hand-off page, with its card, scrolls as it is.
class PracticePageFrame extends StatelessWidget {
  const new({
    required this.step,
    required this.children,
    required this.foot,
    this.onSkip,
    this.fill = false,
    super.key,
  });

  /// The guide's step this page is, from 1.
  final int step;

  /// What comes under the top row.
  final List<Widget> children;

  /// The pinned button.
  final Widget foot;

  /// Skip guide's action; null for a page with no Skip guide.
  final VoidCallback? onSkip;

  /// Whether the body fills a tall screen, so a `Spacer` in [children] works.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TtMetrics.practicePageGap,
      children: [
        TtCoachStepRow(
          stepLabel: l10n.guideStep(step),
          step: step,
          skipLabel: onSkip == null ? null : l10n.guideSkipGuide,
          onSkip: onSkip,
          onPage: true,
        ),
        ...children,
      ],
    );
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SafeArea(
              bottom: false,
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      TtMetrics.practicePagePadSide,
                      TtMetrics.practicePagePadTop,
                      TtMetrics.practicePagePadSide,
                      TtMetrics.practicePagePadBottom,
                    ),
                    sliver: fill
                        ? SliverFillRemaining(hasScrollBody: false, child: body)
                        : SliverToBoxAdapter(child: body),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                TtMetrics.practicePagePadSide,
                TtMetrics.practiceFootPadTop,
                TtMetrics.practicePagePadSide,
                TtMetrics.practiceFootPadBottom,
              ),
              child: foot,
            ),
          ),
        ],
      ),
    );
  }
}

/// A page's headline: a heading to a screen reader, and the focus when the
/// page appears, so a screen reader starts reading at the page's point.
class PracticeHeading extends StatefulWidget {
  const new(this.text, {super.key});

  final String text;

  @override
  State<PracticeHeading> createState() => _PracticeHeadingState();
}

class _PracticeHeadingState extends State<PracticeHeading> {
  final FocusNode _focus = FocusNode(debugLabel: 'Practice heading');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    autofocus: true,
    child: Semantics(
      header: true,
      child: Text(widget.text, style: context.tt.text.material.headlineSmall),
    ),
  );
}

/// Ends the practice run once: Skip guide and Finish both go through [end].
///
/// A second tap while the first is still being answered does nothing. An exit
/// that failed is logged (its type only) and can be tried again.
mixin PracticeEnding<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool _ending = false;

  void end(PracticeEnd how) {
    if (_ending) return;
    _ending = true;
    unawaited(_end(how));
  }

  Future<void> _end(PracticeEnd how) async {
    try {
      await ref.read(practiceExitProvider)(how);
    } on Object catch (error) {
      _ending = false;
      _log.warning(
        'Ending the guide (${how.name}) failed: ${error.runtimeType}',
      );
    }
  }
}
