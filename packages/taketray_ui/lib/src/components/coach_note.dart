import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey, SemanticsSortKey;
import 'package:taketray_ui/src/theme/tt_metrics.dart';
import 'package:taketray_ui/src/theme/tt_theme_data.dart';
import 'package:taketray_ui/src/tokens/tokens.g.dart' show TtElevationTokens;

/// Which side of the lit control the practice guide's note is on.
enum TtCoachSide {
  /// The note is under the control; its arrow is on its top edge.
  below,

  /// The note is over the control; its arrow is on its bottom edge.
  above,
}

/// Where the note goes, from [placeCoachNote].
@immutable
class TtCoachPlacement {
  /// A placement.
  const new({
    required this.side,
    required this.top,
    required this.maxHeight,
    required this.arrowX,
  });

  /// The side of the control the note is on (which edge has the arrow).
  final TtCoachSide side;

  /// The note's top in the area.
  final double top;

  /// The room the note has on that side. A taller note is cut to it and
  /// scrolls.
  final double maxHeight;

  /// The arrow's left, from the note's left edge.
  final double arrowX;

  @override
  bool operator ==(Object other) =>
      other is TtCoachPlacement &&
      other.side == side &&
      other.top == top &&
      other.maxHeight == maxHeight &&
      other.arrowX == arrowX;

  @override
  int get hashCode => Object.hash(side, top, maxHeight, arrowX);

  @override
  String toString() =>
      'TtCoachPlacement($side, top: $top, maxHeight: $maxHeight, '
      'arrowX: $arrowX)';
}

/// The hole for a control at [control] in an area of size [area]: 6 dp out
/// on each side, its left at least 4 dp from the area's left and its width
/// at most `area.width - 4 - left` (`guide.js:278-280`).
Rect coachHoleOf(Rect control, Size area) {
  const pad = TtMetrics.coachHolePad;
  final left = math.max(TtMetrics.coachHoleMinLeft, control.left - pad);
  final double width = math.max(
    0,
    math.min(
      control.width + pad * 2,
      area.width - TtMetrics.coachHoleRightMargin - left,
    ),
  );
  return Rect.fromLTWH(
    left,
    control.top - pad,
    width,
    control.height + pad * 2,
  );
}

/// The corner radius of the hole round a control with [controlRadius]:
/// `min(controlRadius + 6, hole.height / 2, hole.width / 2)`
/// (`guide.js:282`).
double coachHoleRadius(double controlRadius, Size hole) => math.min(
  controlRadius + TtMetrics.coachHolePad,
  math.min(hole.height / 2, hole.width / 2),
);

/// The width of the note in an area of size [area]: 16 dp in from each side.
double coachNoteWidthOf(Size area) => area.width - TtMetrics.coachNoteSide * 2;

/// Where the note goes for the lit [hole] in [area], given the [noteHeight]
/// it has when laid out in full (`guide.js:283-295`).
///
/// Below the hole if the note fits there, else above if it fits, else the
/// side with more room, cut to it ([TtCoachPlacement.maxHeight]; the note
/// scrolls). The note stays 14 dp from the hole, and 8 dp clear of the
/// system bars in [insets] (R14-11; the prototype's phone had none): at the
/// bottom `insets.bottom + 8`, at the top `insets.top + 8`, or on a [video]
/// screen at least 40 dp. The arrow's left is the hole's centre, less the
/// note's 16 dp from the area's left and half the arrow, kept 18 dp from
/// the note's corners.
///
/// Both [TtCoachPlacement.side] and [TtCoachPlacement.arrowX] are worked out
/// from the measured height, so the note is built twice: once to measure,
/// once more with the placement.
TtCoachPlacement placeCoachNote({
  required Rect hole,
  required Size area,
  required double noteHeight,
  required EdgeInsets insets,
  bool video = false,
}) {
  final topClear = insets.top + TtMetrics.coachNoteMinTop;
  final minTop = video
      ? math.max(TtMetrics.coachNoteMinTopVideo, topClear)
      : topClear;
  final above = hole.top - TtMetrics.coachNoteGap - minTop;
  final below =
      area.height -
      hole.bottom -
      TtMetrics.coachNoteGap -
      (insets.bottom + TtMetrics.coachNoteBottomMargin);
  final side = below >= noteHeight
      ? TtCoachSide.below
      : above >= noteHeight
      ? TtCoachSide.above
      : below >= above
      ? TtCoachSide.below
      : TtCoachSide.above;
  final double room = math.max(0, side == TtCoachSide.below ? below : above);
  final used = math.min(noteHeight, room);
  final top = side == TtCoachSide.below
      ? hole.bottom + TtMetrics.coachNoteGap
      : hole.top - TtMetrics.coachNoteGap - used;
  final arrowX = math.max(
    TtMetrics.coachArrowMinInset,
    math.min(
      coachNoteWidthOf(area) - TtMetrics.coachArrowMaxInset,
      hole.center.dx - TtMetrics.coachNoteSide - TtMetrics.coachArrowSize / 2,
    ),
  );
  return TtCoachPlacement(
    side: side,
    top: top,
    maxHeight: room,
    arrowX: arrowX,
  );
}

/// The colours of a row of steps: a note's, or a full page's.
@immutable
class _StepColors {
  const new({
    required this.step,
    required this.accent,
    required this.dot,
    required this.dotDone,
    required this.dotCurrent,
  });

  /// The colours on the practice guide's note (`guide.css` `.gd-top`).
  factory note(BuildContext context) {
    final scheme = context.scheme;
    final light = scheme.brightness == Brightness.light;
    final ink = light ? scheme.onSurface : scheme.onInverseSurface;
    return _StepColors(
      step: _noteMuted(context),
      accent: light ? scheme.primary : scheme.inversePrimary,
      dot: ink.withValues(alpha: TtMetrics.coachDotOpacity),
      dotDone: ink.withValues(alpha: TtMetrics.coachDotDoneOpacity),
      dotCurrent: context.tt.colors.coachStepInk,
    );
  }

  /// The colours on a full guide page (`guide.css` `.gd-page`).
  factory page(BuildContext context) {
    final scheme = context.scheme;
    return _StepColors(
      step: scheme.onSurfaceVariant,
      accent: scheme.primary,
      dot: scheme.onSurface.withValues(alpha: TtMetrics.coachPageDotOpacity),
      dotDone: scheme.onSurface.withValues(
        alpha: TtMetrics.coachPageDotDoneOpacity,
      ),
      dotCurrent: scheme.tertiary,
    );
  }

  /// "Step n of 7".
  final Color step;

  /// Skip guide.
  final Color accent;

  /// A dot still to come.
  final Color dot;

  /// A done step's dot.
  final Color dotDone;

  /// The current step's dot.
  final Color dotCurrent;
}

/// The note's muted text: on surface variant, or the inverse on-surface at
/// 78 % over the dark note.
Color _noteMuted(BuildContext context) {
  final scheme = context.scheme;
  return scheme.brightness == Brightness.light
      ? scheme.onSurfaceVariant
      : scheme.onInverseSurface.withValues(
          alpha: TtMetrics.coachNoteMutedOpacityDark,
        );
}

bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) >= TtMetrics.largeTextScale;

/// The top row: "Step n of 7", the dots and Skip guide at the end.
///
/// The step and the dots wrap in the room Skip guide leaves. From a text
/// scale of `TtMetrics.largeTextScale` the dots go and the step stays.
class _TopRow extends StatelessWidget {
  const new({
    required this.stepLabel,
    required this.step,
    required this.stepCount,
    required this.colors,
    required this.minHeight,
    required this.readStep,
    this.skip,
  });

  final String stepLabel;
  final int step;
  final int stepCount;
  final _StepColors colors;
  final double minHeight;

  /// Whether a screen reader reads the step text on its own (a page's row);
  /// on the note the note's own label says it.
  final bool readStep;

  /// Skip guide, or null for none.
  final Widget? skip;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    Widget label = Text(
      stepLabel,
      style: tt.text
          .numeric(tt.text.material.labelMedium!)
          .copyWith(color: colors.step),
    );
    if (!readStep) label = ExcludeSemantics(child: label);
    return ConstrainedBox(
      key: const ValueKey('tt-coach-top'),
      constraints: BoxConstraints(minHeight: minHeight),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: TtMetrics.coachTopRowGap,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                label,
                if (!_largeText(context))
                  ExcludeSemantics(
                    child: _Dots(step: step, count: stepCount, colors: colors),
                  ),
              ],
            ),
          ),
          if (skip != null) ...[
            const SizedBox(width: TtMetrics.coachTopRowGap),
            skip!,
          ],
        ],
      ),
    );
  }
}

/// The progress dots: 6 dp, the current one a 16 dp pill.
class _Dots extends StatelessWidget {
  const new({required this.step, required this.count, required this.colors});

  final int step;
  final int count;
  final _StepColors colors;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var k = 1; k <= count; k++) ...[
        if (k > 1) const SizedBox(width: TtMetrics.coachDotGap),
        DecoratedBox(
          key: ValueKey('tt-coach-dot-$k'),
          decoration: BoxDecoration(
            color: k == step
                ? colors.dotCurrent
                : k < step
                ? colors.dotDone
                : colors.dot,
            borderRadius: BorderRadius.circular(TtMetrics.coachDotSize / 2),
          ),
          child: SizedBox(
            width: k == step
                ? TtMetrics.coachDotCurrentWidth
                : TtMetrics.coachDotSize,
            height: TtMetrics.coachDotSize,
          ),
        ),
      ],
    ],
  );
}

/// Skip guide: a 40 dp face with 10 dp sides inside a 48 dp target.
Widget _skipGuide({
  required String label,
  required VoidCallback onSkip,
  required Color color,
  required BuildContext context,
  SemanticsSortKey? sortKey,
}) => Semantics(
  container: true,
  excludeSemantics: true,
  button: true,
  label: label,
  sortKey: sortKey,
  onTap: onSkip,
  child: TextButton(
    onPressed: onSkip,
    style: TextButton.styleFrom(
      foregroundColor: color,
      padding: const EdgeInsets.symmetric(
        horizontal: TtMetrics.coachSkipPadSide,
      ),
      minimumSize: const Size(0, TtMetrics.coachSkipHeight),
      tapTargetSize: MaterialTapTargetSize.padded,
      shape: const StadiumBorder(),
      textStyle: context.tt.text.material.labelLarge,
    ),
    child: Text(label),
  ),
);

/// The practice guide's note: the step and its dots, a title, a body and,
/// on step 2, a control.
///
/// It fills the width it is given (the overlay gives it
/// [coachNoteWidthOf], 16 dp in from each side) and is as tall as its text.
/// With less height than that, the title and body scroll while the top row
/// (with Skip guide) and the [control] stay put, so the note never covers
/// the control it points at and Skip guide is always in reach. From a text
/// scale of `TtMetrics.largeTextScale` the dots go and the corners are 24 dp.
///
/// [side] says where the note is, so which edge has the arrow, and [arrowX]
/// is the arrow's left from the note's left (both from [placeCoachNote]);
/// null [side] draws no arrow. The arrow hangs 6 dp over the edge, outside
/// the note's box, so it adds nothing to the note's height.
///
/// **Semantics.** The step, title and body are one node labelled
/// [semanticsLabel] first, sorted first (`OrdinalSortKey(0)`). The body is a
/// polite live region, so a change is announced. The dots are not read. The
/// [control] is next (1) and Skip guide is its own button, last (2). The
/// note adds no node around them, so beside the overlay's own proxy for a
/// lit control (order 1) they read: note, lit control, Skip guide.
class TtCoachNote extends StatelessWidget {
  /// A note for step [step] of [stepCount].
  const new({
    required this.stepLabel,
    required this.step,
    required this.title,
    required this.body,
    required this.skipLabel,
    required this.onSkip,
    this.stepCount = 7,
    this.control,
    this.side,
    this.arrowX = 0,
    this.outlined = false,
    this.semanticsLabel,
    super.key,
  }) : assert(step >= 1 && step <= stepCount, 'step is 1 to stepCount');

  /// "Step 2 of 7".
  final String stepLabel;

  /// The current step, from 1.
  final int step;

  /// How many steps there are (the dots).
  final int stepCount;

  /// The title: one line of what to do.
  final String title;

  /// The body: what it does.
  final String body;

  /// "Skip guide".
  final String skipLabel;

  /// Called when Skip guide is tapped.
  final VoidCallback onSkip;

  /// A control in the note (step 2's button), or null.
  final Widget? control;

  /// Which edge has the arrow, or null for no arrow.
  final TtCoachSide? side;

  /// The arrow's left from the note's left.
  final double arrowX;

  /// Whether the note has the 3 dp marigold outline of the nudge.
  final bool outlined;

  /// What a screen reader says first ("Practice guide, step 2 of 7"), or
  /// null to say [stepLabel].
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    final light = scheme.brightness == Brightness.light;
    // guide.css: --gd-note-bg #FFFFFF; dark: the inverse surface.
    final fill = light ? scheme.surfaceContainerLowest : scheme.inverseSurface;
    final ink = light ? scheme.onSurface : scheme.onInverseSurface;
    final radius = BorderRadius.circular(
      _largeText(context)
          ? TtMetrics.coachNoteRadiusLarge
          : TtMetrics.coachNoteRadius,
    );
    final colors = _StepColors.note(context);
    final muted = _noteMuted(context);

    final titleStyle = tt.text.material.titleMedium!.copyWith(
      color: ink,
      fontWeight: TtMetrics.coachNoteTitleWeight,
    );
    final bodyStyle = tt.text.material.bodyMedium!.copyWith(color: muted);

    final top = Padding(
      padding: const EdgeInsetsDirectional.only(
        start: TtMetrics.coachNotePadSide,
        top: TtMetrics.coachNotePadTop,
        // Skip guide reaches 8 dp into the side padding (margin-right: -8).
        end: TtMetrics.coachNotePadSide - TtMetrics.coachSkipEndOverhang,
      ),
      child: _TopRow(
        stepLabel: stepLabel,
        step: step,
        stepCount: stepCount,
        colors: colors,
        minHeight: TtMetrics.coachTopRowHeight,
        readStep: false,
        skip: _skipGuide(
          label: skipLabel,
          onSkip: onSkip,
          color: colors.accent,
          context: context,
          sortKey: const OrdinalSortKey(2),
        ),
      ),
    );

    // The text scrolls under a fixed top row and above a fixed control. A
    // scroll view is a semantics boundary, and its text is already read as
    // the note's label, so it stays out of the tree.
    final text = ExcludeSemantics(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          TtMetrics.coachNotePadSide,
          TtMetrics.coachNoteRowGap,
          TtMetrics.coachNotePadSide,
          control == null ? TtMetrics.coachNotePadBottom : 0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: titleStyle),
            const SizedBox(height: TtMetrics.coachNoteRowGap),
            Text(body, style: bodyStyle),
          ],
        ),
      ),
    );

    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        boxShadow: [
          ...TtElevationTokens.level3,
          // guide.css: .gd-note.nudge { box-shadow: elev-3, 0 0 0 3px glow }
          if (outlined)
            BoxShadow(
              color: tt.colors.coachGlow,
              spreadRadius: TtMetrics.coachRingWidth,
            ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          top,
          Flexible(child: text),
          if (control != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                TtMetrics.coachNotePadSide,
                TtMetrics.coachNoteControlGap,
                TtMetrics.coachNotePadSide,
                TtMetrics.coachNotePadBottom,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(
                  container: true,
                  sortKey: const OrdinalSortKey(1),
                  child: control,
                ),
              ),
            ),
        ],
      ),
    );

    final edge = side;
    final arrow = edge == null
        ? null
        : Positioned(
            left: arrowX,
            top: edge == TtCoachSide.below
                ? -TtMetrics.coachArrowOverlap
                : null,
            bottom: edge == TtCoachSide.above
                ? -TtMetrics.coachArrowOverlap
                : null,
            child: Transform.rotate(
              angle: math.pi * 2 * TtMetrics.coachArrowTurns,
              child: DecoratedBox(
                key: const ValueKey('tt-coach-arrow'),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(
                    TtMetrics.coachArrowRadius,
                  ),
                ),
                child: const SizedBox.square(
                  dimension: TtMetrics.coachArrowSize,
                ),
              ),
            ),
          );

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The one node for the step, title and body, under everything
          // else in the note, so touch exploration reaches Skip guide and the
          // control first. It stands beside them (the note adds no parent
          // node), which is what lets the sort keys order them.
          Positioned.fill(
            child: Semantics(
              container: true,
              liveRegion: true,
              sortKey: const OrdinalSortKey(0),
              label: [semanticsLabel ?? stepLabel, title, body].join('\n'),
              child: const SizedBox.expand(),
            ),
          ),
          box,
          ?arrow,
        ],
      ),
    );
  }
}

/// The top row alone: "Step n of 7", the dots and, with [onSkip], Skip guide,
/// for the guide's full pages.
///
/// With [onPage] it has the page colours (`guide.css` `.gd-page`: the step on
/// surface variant, Skip guide primary, dots at 18 % and 50 % of on-surface,
/// the current one tertiary) and is 48 dp tall. Without it, the colours are
/// the note's. Skip guide shows only when [onSkip] is given.
class TtCoachStepRow extends StatelessWidget {
  /// A row for step [step] of [stepCount].
  const new({
    required this.stepLabel,
    required this.step,
    this.stepCount = 7,
    this.skipLabel,
    this.onSkip,
    this.onPage = false,
    super.key,
  }) : assert(step >= 1 && step <= stepCount, 'step is 1 to stepCount');

  /// "Step 3 of 7".
  final String stepLabel;

  /// The current step, from 1.
  final int step;

  /// How many steps there are (the dots).
  final int stepCount;

  /// "Skip guide"; with [onSkip] null, nothing is shown.
  final String? skipLabel;

  /// Called when Skip guide is tapped; null for no Skip guide.
  final VoidCallback? onSkip;

  /// Whether the row is on a full guide page (its colours, 48 dp tall).
  final bool onPage;

  @override
  Widget build(BuildContext context) {
    final colors = onPage
        ? _StepColors.page(context)
        : _StepColors.note(context);
    final label = skipLabel;
    final skip = onSkip;
    return Material(
      type: MaterialType.transparency,
      child: _TopRow(
        stepLabel: stepLabel,
        step: step,
        stepCount: stepCount,
        colors: colors,
        minHeight: onPage
            ? TtMetrics.coachPageTopRowHeight
            : TtMetrics.coachTopRowHeight,
        readStep: true,
        skip: skip == null || label == null
            ? null
            : _skipGuide(
                label: label,
                onSkip: skip,
                color: colors.accent,
                context: context,
              ),
      ),
    );
  }
}

/// The halo of the glow at [t] (0 to 1 through a breath), shaped by [curve]:
/// how far it has spread past the ring and how opaque it still is.
///
/// It grows from 0 to [spread] (12 dp, the hole's; a button's is
/// `TtMetrics.coachButtonHaloSpread`) while it fades from 75 % to nothing, by
/// 70 % of the breath, and rests there for the rest (`guide.css` `@keyframes
/// gdGlow`, `gdBtnGlow`).
@visibleForTesting
({double spread, double alpha}) coachHaloAt(
  double t,
  Curve curve, {
  double spread = TtMetrics.coachHaloSpread,
}) {
  final leg = (t / TtMetrics.coachHaloPeakAt).clamp(0.0, 1.0);
  final eased = curve.transform(leg);
  return (
    spread: spread * eased,
    alpha: TtMetrics.coachHaloStartOpacity * (1 - eased),
  );
}

/// The marigold ring and breathing halo of a lit control, for a widget
/// inside the note (step 2's button).
///
/// The ring is 3 dp round [child]; the halo spreads from the ring [haloSpread]
/// dp out and fades, 1.6 s a breath, the REC dot's rhythm. The hole's glow
/// spreads 12 dp past its ring (`gdGlow`); a button's reaches 12 dp from the
/// button, 9 dp past the ring (`gdBtnGlow`, `TtMetrics.coachButtonHaloSpread`).
/// [radius] is [child]'s
/// corner radius, so the ring follows it. Under "remove animations" nothing
/// moves: a still 3 dp ring and a 4 dp ring at 38 % outside it, and no
/// animation runs at all.
///
/// It paints outside [child], so it takes no space and lets taps through. It
/// has no semantics of its own.
class TtCoachGlow extends StatefulWidget {
  /// A glow round [child], whose corners have [radius].
  const new({
    required this.child,
    required this.radius,
    this.haloSpread = TtMetrics.coachHaloSpread,
    super.key,
  });

  /// The lit widget.
  final Widget child;

  /// The corner radius of [child], in dp.
  final double radius;

  /// How far the halo spreads past the ring at its widest, in dp.
  final double haloSpread;

  @override
  State<TtCoachGlow> createState() => _TtCoachGlowState();
}

class _TtCoachGlowState extends State<TtCoachGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: TtMetrics.coachHaloMillis.round()),
  );

  bool get _moving => !context.tt.motion.isReduced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_moving) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    return CustomPaint(
      painter: _GlowPainter(
        color: tt.colors.coachGlow,
        radius: widget.radius,
        haloSpread: widget.haloSpread,
        curve: tt.motion.standard,
        breath: _moving ? _controller : null,
      ),
      child: widget.child,
    );
  }
}

/// Paints the glow's rings round the box it is given, outside it.
class _GlowPainter extends CustomPainter {
  new({
    required this.color,
    required this.radius,
    required this.haloSpread,
    required this.curve,
    required this.breath,
  }) : super(repaint: breath);

  final Color color;
  final double radius;
  final double haloSpread;
  final Curve curve;

  /// The breath, or null for the still rings.
  final Animation<double>? breath;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final inner = RRect.fromRectAndRadius(box, Radius.circular(radius));
    RRect around(double spread) => RRect.fromRectAndRadius(
      box.inflate(spread),
      Radius.circular(radius + spread),
    );
    void ring(double spread, Color of) =>
        canvas.drawDRRect(around(spread), inner, Paint()..color = of);

    final still = breath;
    if (still == null) {
      ring(
        TtMetrics.coachStillRingSpread,
        color.withValues(alpha: TtMetrics.coachStillRingOpacity),
      );
    } else {
      // The halo starts at the ring's outer edge and spreads from there.
      final halo = coachHaloAt(still.value, curve, spread: haloSpread);
      if (halo.alpha > 0) {
        ring(
          TtMetrics.coachRingWidth + halo.spread,
          color.withValues(alpha: halo.alpha),
        );
      }
    }
    ring(TtMetrics.coachRingWidth, color);
  }

  /// Paint only: a touch goes to the child, never to the rings.
  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.haloSpread != haloSpread ||
      old.curve != curve ||
      (old.breath == null) != (breath == null);
}
