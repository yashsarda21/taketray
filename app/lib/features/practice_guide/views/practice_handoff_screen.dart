import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/data/media/thumbnail_cache.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/domain/models/reel_clip.dart';
import 'package:taketray/domain/rules/shooting_order.dart';
import 'package:taketray/features/clips/widgets/clip_thumbnail.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/practice_guide/views/practice_page.dart';
import 'package:taketray/features/reels/view_models/home_controller.dart'
    show homeCoverSize;
import 'package:taketray/features/reels/view_models/reel_detail_controller.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The practice guide's hand-off page, step 6 (Phase 14, D-218): what happens
/// next in real use after the person picks [editor] in the practice. Nothing
/// is sent, shared or copied from it.
///
/// A dark card stands in for the editor: its tile (the sheet's letters, never
/// the editor's own icon or logo), its name, a "Practice preview" tag, clip 1
/// as a preview and the practice reel's clips in shooting order, numbered 1 to
/// 4, sliding in one after another (all at once at reduced motion). The card
/// is one picture node to a screen reader. **Next** goes to the done page,
/// **Skip guide** ends the run.
class PracticeHandoffScreen extends ConsumerWidget {
  const new({required this.editor, super.key});

  final EditorPick editor;

  /// The card, for tests.
  static const Key cardKey = ValueKey('practice-handoff-card');

  /// The 150 dp (110 dp at large text) preview, for tests.
  static const Key previewKey = ValueKey('practice-handoff-preview');

  /// The timeline's slot for clip [clipId], for tests.
  static Key clipKey(int clipId) => ValueKey('practice-handoff-clip-$clipId');

  /// Each number badge, for tests.
  static const Key badgeKey = ValueKey('practice-handoff-badge');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final reelId = ref.watch(practiceReelIdProvider);
    // The reel's own order already is the shooting order; sorting here makes
    // the page not depend on that.
    final reelClips =
        ref.watch(reelClipsProvider(reelId)).value ?? const <ReelClip>[];
    final clips = inShootingOrder([for (final c in reelClips) c.clip]);
    final cache = ref.watch(thumbnailCacheProvider).value;
    final name = switch (editor) {
      EditorPick.capcut => l10n.editorNameCapcut,
      EditorPick.edits => l10n.editorNameEdits,
      EditorPick.vn => l10n.editorNameVn,
      EditorPick.other => l10n.guideSendYourEditor,
    };
    final (title, body) = switch (editor) {
      EditorPick.vn => (l10n.guideSendTitleVn, l10n.guideSendBodyVn),
      EditorPick.other => (l10n.guideSendTitleShare, l10n.guideSendBodyShare),
      _ => (l10n.guideSendTitle(name), l10n.guideSendBody),
    };
    return PracticePageFrame(
      step: 6,
      onSkip: () =>
          unawaited(ref.read(practiceEnderProvider).end(PracticeEnd.skip)),
      foot: TtButton(
        label: l10n.guideNext,
        size: TtButtonSize.large,
        expand: true,
        onPressed: () {
          // While the run is ending, Next does not move on.
          if (ref.read(practiceEnderProvider).ending) return;
          context.go(Routes.practiceDone);
        },
      ),
      children: [
        _EditorCard(
          editor: editor,
          name: name,
          label: l10n.guideSendArtLabel(name),
          tag: l10n.guideSendTag,
          clips: clips,
          cache: cache,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TtMetrics.practiceCopyGap,
          children: [
            PracticeHeading(title),
            Text(
              body,
              style: tt.text.material.bodyLarge!.copyWith(
                color: context.scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The dark stand-in for the editor (`guide.css` `.gd-art`).
class _EditorCard extends StatelessWidget {
  const new({
    required this.editor,
    required this.name,
    required this.label,
    required this.tag,
    required this.clips,
    required this.cache,
  });

  final EditorPick editor;
  final String name;
  final String label;
  final String tag;
  final List<Clip> clips;
  final ThumbnailCache? cache;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final large =
        MediaQuery.textScalerOf(context).scale(1) >= TtMetrics.largeTextScale;
    return Semantics(
      key: PracticeHandoffScreen.cardKey,
      container: true,
      image: true,
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tt.colors.practiceArt,
          borderRadius: BorderRadius.circular(TtMetrics.practiceArtRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.all(TtMetrics.practiceArtPad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TtMetrics.practiceArtGap,
            children: [
              _Head(editor: editor, name: name, tag: tag, stacked: large),
              _Preview(
                clip: clips.firstOrNull,
                cache: cache,
                height: large
                    ? TtMetrics.practicePreviewHeightLarge
                    : TtMetrics.practicePreviewHeight,
              ),
              _Timeline(clips: clips, cache: cache),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card's head: the editor's tile, its name and the "Practice preview"
/// tag. At large text [stacked] puts the tag under the name, so the name keeps
/// its room instead of wrapping a letter to a line.
class _Head extends StatelessWidget {
  const new({
    required this.editor,
    required this.name,
    required this.tag,
    required this.stacked,
  });

  final EditorPick editor;
  final String name;
  final String tag;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final ink = tt.colors.onVideo;
    final title = Text(
      name,
      style: tt.text.material.titleSmall!.copyWith(color: ink),
    );
    final pill = DecoratedBox(
      decoration: BoxDecoration(
        color: ink.withValues(alpha: TtMetrics.practiceArtTagOpacity),
        borderRadius: BorderRadius.circular(tt.radii.full),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: TtMetrics.practiceArtTagPadV,
          horizontal: TtMetrics.practiceArtTagPadH,
        ),
        child: Text(
          tag,
          style: tt.text.material.labelSmall!.copyWith(
            color: ink.withValues(alpha: TtMetrics.practiceArtTagTextOpacity),
          ),
        ),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: TtMetrics.practiceArtHeadHeight,
      ),
      child: Row(
        crossAxisAlignment: stacked
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        spacing: TtMetrics.practiceArtHeadGap,
        children: [
          _EditorTile(editor: editor),
          if (stacked)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: TtMetrics.practiceArtGap,
                children: [title, pill],
              ),
            )
          else ...[
            Expanded(child: title),
            pill,
          ],
        ],
      ),
    );
  }
}

/// The editor's tile on the card: the sheet's letters, or the apps glyph for
/// Other app, shrunk from the sheet's 40 dp to the card's 32.
class _EditorTile extends StatelessWidget {
  const new({required this.editor});

  final EditorPick editor;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: TtMetrics.practiceArtIcon,
    child: FittedBox(
      child: switch (editor) {
        EditorPick.capcut => const TtAppIcon(fallbackLetters: 'C'),
        EditorPick.edits => const TtAppIcon(fallbackLetters: 'E'),
        EditorPick.vn => const TtAppIcon(fallbackLetters: 'VN'),
        EditorPick.other => const TtRowIcon(icon: Symbols.apps_rounded),
      },
    ),
  );
}

/// Clip 1 at 85 % over black, with a play mark.
class _Preview extends StatelessWidget {
  const new({required this.clip, required this.cache, required this.height});

  final Clip? clip;
  final ThumbnailCache? cache;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final clip = this.clip;
    return SizedBox(
      key: PracticeHandoffScreen.previewKey,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(TtMetrics.practicePreviewRadius),
        child: ColoredBox(
          color: tt.colors.videoBackground,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (clip != null)
                Opacity(
                  opacity: TtMetrics.practicePreviewOpacity,
                  child: Image(
                    image: clipThumbnail(
                      clip: clip,
                      logicalSize: homeCoverSize,
                      cache: cache,
                    ),
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    errorBuilder: (context, error, stack) =>
                        const SizedBox.expand(),
                  ),
                ),
              Center(
                child: Icon(
                  Symbols.play_arrow_rounded,
                  fill: 1,
                  size: TtMetrics.practicePlaySize,
                  color: tt.colors.onVideo,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The reel's clips in shooting order, numbered from 1, four to a row.
class _Timeline extends StatelessWidget {
  const new({required this.clips, required this.cache});

  final List<Clip> clips;
  final ThumbnailCache? cache;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tt.colors.onVideo.withValues(
          alpha: TtMetrics.practiceTimelineOpacity,
        ),
        borderRadius: BorderRadius.circular(TtMetrics.practiceTimelineRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(TtMetrics.practiceTimelinePad),
        child: Column(
          spacing: TtMetrics.practiceTimelineGap,
          children: [
            // Four to a row; the practice reel has four, so one row. While
            // the clips load the row is there with empty places, so the card
            // does not grow when they arrive. (No LayoutBuilder: the page's
            // body asks for intrinsic sizes.)
            for (
              var start = 0;
              start < math.max(clips.length, 1);
              start += TtMetrics.practiceTimelineColumns
            )
              Row(
                spacing: TtMetrics.practiceTimelineGap,
                children: [
                  for (
                    var i = start;
                    i < start + TtMetrics.practiceTimelineColumns;
                    i++
                  )
                    Expanded(
                      child: i < clips.length
                          ? AspectRatio(
                              aspectRatio: TtMetrics.practiceThumbAspect,
                              child: _SlideIn(
                                key: PracticeHandoffScreen.clipKey(clips[i].id),
                                index: i,
                                child: _TimelineClip(
                                  clip: clips[i],
                                  number: i + 1,
                                  cache: cache,
                                ),
                              ),
                            )
                          : const AspectRatio(
                              aspectRatio: TtMetrics.practiceThumbAspect,
                              child: SizedBox.shrink(),
                            ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// One clip's picture with its number badge.
class _TimelineClip extends StatelessWidget {
  const new({required this.clip, required this.number, required this.cache});

  final Clip clip;
  final int number;
  final ThumbnailCache? cache;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    return ClipRRect(
      borderRadius: BorderRadius.circular(TtMetrics.practiceThumbRadius),
      child: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: clipThumbnail(
                clip: clip,
                logicalSize: homeCoverSize,
                cache: cache,
              ),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (context, error, stack) =>
                  ColoredBox(color: tt.colors.videoBackground),
            ),
            Positioned(
              left: TtMetrics.practiceBadgeInset,
              top: TtMetrics.practiceBadgeInset,
              // The number is part of the picture: it keeps its size at
              // large text.
              child: MediaQuery.withNoTextScaling(
                child: DecoratedBox(
                  key: PracticeHandoffScreen.badgeKey,
                  decoration: BoxDecoration(
                    color: tt.colors.practiceBadge,
                    borderRadius: BorderRadius.circular(
                      TtMetrics.practiceBadgeRadius,
                    ),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: TtMetrics.practiceBadgeSize,
                      minHeight: TtMetrics.practiceBadgeSize,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TtMetrics.practiceBadgePadH,
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          '$number',
                          style: tt.text.material.labelSmall!.copyWith(
                            color: tt.colors.onPracticeBadge,
                            fontSize: TtMetrics.practiceBadgeFontSize,
                            fontWeight: TtMetrics.practiceBadgeFontWeight,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A timeline clip sliding in from 28 dp to the right while it fades in
/// (`@keyframes gdSlide`): [index] 110 ms after the one before, the first
/// after 200 ms, `medium2` each, emphasized decelerate. At reduced motion it
/// is in place at the first frame.
class _SlideIn extends StatefulWidget {
  const new({required this.index, required this.child, super.key});

  final int index;
  final Widget child;

  @override
  State<_SlideIn> createState() => _SlideInState();
}

class _SlideInState extends State<_SlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late Animation<double> _progress;
  CurvedAnimation? _curve;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final motion = context.tt.motion;
    if (motion.isReduced) {
      _controller.value = 1;
      _progress = _controller;
      return;
    }
    final delay = Duration(
      microseconds:
          ((TtMetrics.practiceSlideDelayMillis +
                      TtMetrics.practiceSlideStaggerMillis * widget.index) *
                  Duration.microsecondsPerMillisecond)
              .round(),
    );
    final total = delay + motion.medium2;
    _controller.duration = total;
    _progress = _curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: motion.emphasizedDecelerate,
      ),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _curve?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _progress,
    child: AnimatedBuilder(
      animation: _progress,
      builder: (context, child) => Transform.translate(
        offset: Offset(TtMetrics.practiceSlideDx * (1 - _progress.value), 0),
        child: child,
      ),
      child: widget.child,
    ),
  );
}
