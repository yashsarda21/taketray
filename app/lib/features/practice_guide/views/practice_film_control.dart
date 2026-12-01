import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taketray/data/media/thumbnail_cache.dart';
import 'package:taketray/domain/models/clip.dart';
import 'package:taketray/features/clips/widgets/clip_thumbnail.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/features/practice_guide/view_models/practice_guide_controller.dart';
import 'package:taketray/features/tagging/view_models/pending_clips.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// Step 2's control in the guide's note (Phase 14, D-221).
///
/// - **Before the tap:** **Add 5 sample clips**, a filled button with a
///   40 dp face (`videocam` and labelLarge) in a 48 dp target, inside a
///   `TtCoachGlow`: glow always means "tap this". It lands the clips
///   (`PracticeGuideController.addSamples`), all at once when the phone
///   asks to remove animations.
/// - **From the tap:** five 40 x 53 dp slots (32 dp wide from a text scale
///   of `TtMetrics.largeTextScale`), radius 8, 6 dp apart: an empty one has
///   a 1.5 dp dashed outline; a landed one shows its clip's poster and pops
///   in from 40 % over `short4` (it only fades in when animations are
///   removed). The slots are hidden from TalkBack: the note's body, a live
///   region, says "Adding clips… 3 of 5".
/// - **A clip that fails to land** leaves the landed ones on show, and the
///   button comes back under the slots for the rest (D-225).
class PracticeFilmControl extends ConsumerWidget {
  const new({super.key});

  /// The key of slot [k] (0 to 4).
  static Key slotKey(int k) => ValueKey('guide.slot.$k');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guide = ref.watch(practiceGuideControllerProvider);
    // The button is on while no clip is landing and some are still to land:
    // before the first tap, and again if one failed to land.
    final more = !guide.filming && guide.samples.length < practiceSampleCount;
    final add = _AddSamples(
      onPressed: () => unawaited(
        ref
            .read(practiceGuideControllerProvider.notifier)
            .addSamples(reducedMotion: MediaQuery.disableAnimationsOf(context)),
      ),
    );
    if (more && guide.samples.isEmpty) return add;
    final pending = {
      for (final clip in ref.watch(pendingClipsProvider).value ?? <Clip>[])
        clip.id: clip,
    };
    final cache = ref.watch(thumbnailCacheProvider).value;
    final landed = guide.samples.keys.toList();
    final large =
        MediaQuery.textScalerOf(context).scale(1) >= TtMetrics.largeTextScale;
    final width = large
        ? TtMetrics.practiceSlotWidthLarge
        : TtMetrics.practiceSlotWidth;
    final slots = ExcludeSemantics(
      child: Wrap(
        spacing: TtMetrics.practiceSlotGap,
        runSpacing: TtMetrics.practiceSlotGap,
        children: [
          for (var k = 0; k < practiceSampleCount; k++)
            _Slot(
              key: slotKey(k),
              width: width,
              clip: k < landed.length ? pending[landed[k]] : null,
              landed: k < landed.length,
              cache: cache,
            ),
        ],
      ),
    );
    if (!more) return slots;
    // Some landed and one failed: the landed ones stay, the button is back.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [slots, add],
    );
  }
}

/// **Add 5 sample clips**: a 40 dp face with the glow round it, in a 48 dp
/// target (a tap just above or below the face counts too).
class _AddSamples extends StatelessWidget {
  const new({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    const margin =
        (kMinInteractiveDimension - TtMetrics.practiceFilmButtonHeight) / 2;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: margin),
        child: TtCoachGlow(
          radius: TtMetrics.practiceFilmButtonHeight / 2,
          haloSpread: TtMetrics.coachButtonHaloSpread,
          child: FilledButton.icon(
            key: const ValueKey(PracticeTargets.addSamples),
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, TtMetrics.practiceFilmButtonHeight),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
              shape: const StadiumBorder(),
              textStyle: tt.text.material.labelLarge,
              iconSize: tt.sizes.iconSmall,
            ),
            icon: const Icon(Symbols.videocam_rounded, fill: 1),
            label: Text(l10n.guideAddSamples),
          ),
        ),
      ),
    );
  }
}

/// One sample slot: dashed and empty, or its clip's poster once landed.
class _Slot extends StatefulWidget {
  const new({
    required this.width,
    required this.clip,
    required this.landed,
    required this.cache,
    super.key,
  });

  final double width;

  /// The landed clip, once To tag has it.
  final Clip? clip;

  /// The slot's clip has landed (its picture may still be on its way).
  final bool landed;

  final ThumbnailCache? cache;

  @override
  State<_Slot> createState() => _SlotState();
}

class _SlotState extends State<_Slot> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    value: widget.landed ? 1 : 0,
  );

  @override
  void didUpdateWidget(_Slot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.landed && !oldWidget.landed) {
      _pop
        ..duration = context.tt.motion.short4
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    // The note's text colour (guide.css --gd-note-fg).
    final ink = scheme.brightness == Brightness.light
        ? scheme.onSurface
        : scheme.onInverseSurface;
    final height =
        TtMetrics.practiceSlotHeight *
        widget.width /
        TtMetrics.practiceSlotWidth;
    final radius = BorderRadius.circular(TtMetrics.practiceSlotRadius);
    final clip = widget.clip;
    final empty = SizedBox(
      width: widget.width,
      height: height,
      child: CustomPaint(
        foregroundPainter: widget.landed
            ? null
            : DashedBorderPainter(
                color: ink.withValues(
                  alpha: TtMetrics.practiceSlotOutlineOpacity,
                ),
                radius: TtMetrics.practiceSlotRadius,
                width: TtMetrics.practiceSlotDash,
                dash: TtMetrics.practiceSlotDashLength,
                gap: TtMetrics.practiceSlotDashGap,
              ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ink.withValues(alpha: TtMetrics.practiceSlotFillOpacity),
            borderRadius: radius,
          ),
        ),
      ),
    );
    if (!widget.landed) return empty;
    return AnimatedBuilder(
      animation: _pop,
      builder: (context, child) {
        final t = tt.motion.emphasizedDecelerate.transform(_pop.value);
        final scale = tt.motion.isReduced
            ? 1.0
            : TtMetrics.practiceSlotPopFrom +
                  (1 - TtMetrics.practiceSlotPopFrom) * t;
        return Opacity(
          opacity: t,
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: Stack(
        children: [
          empty,
          if (clip != null)
            ClipRRect(
              borderRadius: radius,
              child: Image(
                image: clipThumbnail(
                  clip: clip,
                  logicalSize: widget.width,
                  cache: widget.cache,
                ),
                width: widget.width,
                height: height,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    );
  }
}
