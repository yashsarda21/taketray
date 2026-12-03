import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:taketray_ui/src/components/coach_overlay.dart';
import 'package:taketray_ui/src/components/internal/glass_fill.dart';
import 'package:taketray_ui/src/components/rec_dot.dart';
import 'package:taketray_ui/src/components/selection.dart';
import 'package:taketray_ui/src/theme/tt_metrics.dart';
import 'package:taketray_ui/src/theme/tt_theme_data.dart';
import 'package:taketray_ui/src/tokens/tokens.g.dart';

/// A quiet chip on the "on" [TtShootingModeCard], under Open camera: a glyph
/// and a [label] on frosted glass (References, Earlier videos).
///
/// The whole chip is one button named [semanticLabel].
class TtShootingCardChip {
  /// A chip showing [icon] and [label] that calls [onPressed] when tapped; a
  /// screen reader says [semanticLabel] for it.
  const new({
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.onPressed,
  });

  /// The glyph before the label.
  final IconData icon;

  /// The chip's text, such as "References · 4".
  final String label;

  /// What a screen reader says for the chip, such as "References, 4, from
  /// your Collecting reels".
  final String semanticLabel;

  /// Called when the chip is tapped.
  final VoidCallback onPressed;
}

/// The Shooting mode card at the top of Home (D-187, D-193).
///
/// Off, it is one quiet row on `surfaceContainerLow`: a [title] over a
/// [subtitle] after a videocam tile, and a switch. On, the same row (the tile
/// frosted, a record dot on its corner, the texts white) sits on a black
/// card, over the [backdrop] (the latest clip) at 55 % under a brand tint,
/// and under it comes a [cameraLabel] pill (white) and up to two [chips] on
/// frosted glass.
///
/// One widget tree serves both, so the switch (and the screen reader's focus
/// on it) survives a toggle. The card's height animates over `medium2`; the
/// black layer, the pill and the chips fade in over the same time. A chip's
/// blur is the same from its first frame and only its fill and its content
/// fade (a growing blur was lost on the S24, D-172). With reduced motion the
/// size change is instant and the fades remain, over `short4`.
///
/// A [backdrop] that fails to load leaves the plain black card.
class TtShootingModeCard extends StatefulWidget {
  /// A card for shooting mode being [on] or off.
  const new({
    required this.on,
    required this.title,
    required this.subtitle,
    required this.semanticLabel,
    required this.switchSemanticLabel,
    required this.onChanged,
    this.backdrop,
    this.cameraLabel,
    this.onOpenCamera,
    this.chips = const [],
    this.switchCoachId,
    super.key,
  }) : assert(chips.length <= 2, 'The card has room for two chips');

  /// Whether shooting mode is on.
  final bool on;

  /// The headline, such as "Shooting mode" or "Shooting".
  final String title;

  /// The line under the title (any length; it wraps).
  final String subtitle;

  /// What a screen reader says for the card as a whole, such as "Shooting
  /// mode, on". The switch, the camera pill and the chips keep their own
  /// nodes inside it.
  final String semanticLabel;

  /// What a screen reader says for the switch.
  final String switchSemanticLabel;

  /// Called with the new value when the switch is tapped.
  final ValueChanged<bool> onChanged;

  /// The picture behind the "on" card, or null for plain black.
  final ImageProvider? backdrop;

  /// The camera pill's text; with [on], null hides the pill.
  final String? cameraLabel;

  /// Called when the camera pill is tapped.
  final VoidCallback? onOpenCamera;

  /// Up to two chips after the camera pill, left to right. Shown only when
  /// the card is [on].
  final List<TtShootingCardChip> chips;

  /// With an id, the switch is a [TtCoachTarget] of that id for the practice
  /// guide: a stadium round its 48 dp target, read as [switchSemanticLabel],
  /// a switch that is [on], whose double-tap calls [onChanged]. Null builds
  /// the card as it always was.
  final String? switchCoachId;

  @override
  State<TtShootingModeCard> createState() => _TtShootingModeCardState();
}

class _TtShootingModeCardState extends State<TtShootingModeCard> {
  // What the card showed when it was last on. Switching off fades the second
  // row and the picture out over the card's height animation, and the caller
  // (Home) stops passing them the moment the card is off, so they are kept
  // here until the fade is over.
  String? _cameraLabel;
  List<TtShootingCardChip> _chips = const [];
  ImageProvider? _backdrop;

  @override
  void initState() {
    super.initState();
    _remember();
  }

  @override
  void didUpdateWidget(TtShootingModeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _remember();
  }

  void _remember() {
    if (!widget.on) return;
    _cameraLabel = widget.cameraLabel;
    _chips = widget.chips;
    _backdrop = widget.backdrop;
  }

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final on = widget.on;
    // With reduced motion every `tt.motion` duration is zero, but the fades
    // still run over `short4` (only movement goes, F6, D-193).
    final fade = tt.motion.isReduced
        ? TtMotionTokens.short4
        : tt.motion.medium2;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel,
      child: TweenAnimationBuilder<double>(
        // No begin: the first build is already at its end, so a card that
        // starts on is on, not fading in.
        tween: Tween<double>(end: on ? 1 : 0),
        duration: fade,
        curve: tt.motion.standard,
        builder: (context, progress, _) => _card(context, progress),
      ),
    );
  }

  /// [toggle] as the practice guide's target, when the card has a
  /// [TtShootingModeCard.switchCoachId].
  Widget _coached(Widget toggle) {
    final id = widget.switchCoachId;
    if (id == null) return toggle;
    final on = widget.on;
    return TtCoachTarget(
      id: id,
      radius: context.tt.sizes.touchTarget / 2,
      proxy: TtCoachProxy(
        label: widget.switchSemanticLabel,
        toggled: on,
        onActivate: () => widget.onChanged(!on),
      ),
      child: toggle,
    );
  }

  /// The card with the "on" look [progress] of the way (0 off, 1 on).
  Widget _card(BuildContext context, double progress) {
    final tt = context.tt;
    final scheme = context.scheme;
    final on = widget.on;
    final corners = BorderRadius.circular(TtMetrics.shootingCardRadius);
    // Off, what the caller still gives (or the last "on" look) fades out
    // while the height shrinks: the second row and the picture follow
    // [progress], not [on], mirroring switching on. With reduced motion the
    // size is instant, so the row goes at once (the picture still fades).
    final showing = on || progress > 0;
    final showingRow = on || (progress > 0 && !tt.motion.isReduced);
    final label = on
        ? widget.cameraLabel
        : widget.cameraLabel ?? (showing ? _cameraLabel : null);
    final chips = on || widget.chips.isNotEmpty
        ? widget.chips
        : (showing ? _chips : const <TtShootingCardChip>[]);
    final picture = on ? widget.backdrop : (showing ? _backdrop : null);
    // A card that is off takes no tap while its pill and chips fade out.
    final onOpenCamera = on ? widget.onOpenCamera : null;
    final hasSecondRow = showingRow && (label != null || chips.isNotEmpty);
    // The pill and the chips are 40 dp high inside a 48 dp tap target, so the
    // target takes 4 dp of the gaps above and below it.
    final slack = (tt.sizes.touchTarget - TtMetrics.shootingPillHeight) / 2;

    // home2.css:9 (off) and :10 (on)
    final padding = !on
        ? const EdgeInsetsDirectional.fromSTEB(
            TtMetrics.shootingOffPaddingStart,
            TtMetrics.shootingOffPaddingVertical,
            TtMetrics.shootingOffPaddingEnd,
            TtMetrics.shootingOffPaddingVertical,
          )
        : EdgeInsetsDirectional.fromSTEB(
            TtMetrics.shootingOnPadding,
            TtMetrics.shootingOnPadding,
            TtMetrics.shootingOnPadding,
            TtMetrics.shootingOnPadding - (hasSecondRow ? slack : 0),
          );

    final titleStyle = TextStyle.lerp(
      tt.text.material.titleMedium!.copyWith(color: scheme.onSurface),
      // home2.css:14: .h2-shoot.on .h2-txt b { font-weight: 800 }
      tt.text.material.titleMedium!.copyWith(
        color: tt.colors.onMedia,
        fontWeight: FontWeight.w800,
      ),
      progress,
    );
    final subtitleStyle = tt.text.material.bodySmall!.copyWith(
      color: Color.lerp(
        scheme.onSurfaceVariant,
        tt.colors.onMedia.withValues(alpha: TtMetrics.shootingSubtitleOpacity),
        progress,
      ),
    );

    final rowOne = Row(
      spacing: TtMetrics.shootingTopGap,
      children: [
        _IconTile(on: on, progress: progress),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.title, style: titleStyle),
              Text(widget.subtitle, style: subtitleStyle),
            ],
          ),
        ),
        _coached(
          TtSwitch(
            value: on,
            onChanged: widget.onChanged,
            semanticLabel: widget.switchSemanticLabel,
            inverted: on,
          ),
        ),
      ],
    );

    final body = ColoredBox(
      color: scheme.surfaceContainerLow,
      child: Stack(
        children: [
          // Always here, so the tree is the same on and off: it is invisible
          // (and paints nothing) at progress 0.
          Positioned.fill(
            child: Opacity(
              opacity: progress,
              child: _OnLayer(backdrop: picture),
            ),
          ),
          AnimatedPadding(
            duration: tt.motion.medium2,
            curve: tt.motion.emphasizedDecelerate,
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                rowOne,
                if (hasSecondRow)
                  // The row takes [progress] of its height (and of the gap
                  // above it), so the card grows as it turns on and shrinks
                  // as it turns off while the pill and the chips fade.
                  ClipRect(
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      heightFactor: tt.motion.isReduced ? 1 : progress,
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: TtMetrics.shootingRowGap - slack,
                        ),
                        child: Wrap(
                          spacing: TtMetrics.shootingRow2Gap,
                          runSpacing: TtMetrics.shootingRow2Gap - 2 * slack,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (label != null)
                              _CameraPill(
                                label: label,
                                progress: progress,
                                onPressed: onOpenCamera,
                              ),
                            for (final chip in chips)
                              _Chip(
                                chip: chip,
                                progress: progress,
                                enabled: on,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return ClipRRect(borderRadius: corners, child: body);
  }
}

/// The black layer of the "on" card: black, the backdrop picture at 55 %, and
/// the brand tint over it. It holds no glass, so the card fades it as a
/// whole.
class _OnLayer extends StatelessWidget {
  const new({required this.backdrop});

  final ImageProvider? backdrop;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    // home2.css:11: rgba(36, 49, 66, …), the same in light and dark.
    final tint = tt.colors.shootingTint;
    final picture = backdrop;
    return ColoredBox(
      color: tt.colors.videoBackground,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (picture != null)
            Opacity(
              opacity: TtMetrics.shootingBackdropOpacity,
              child: Image(
                image: picture,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.shrink(),
              ),
            ),
          CustomPaint(
            painter: _TintPainter(tint: tint, black: scheme.shadow),
          ),
        ],
      ),
    );
  }
}

/// The rounded icon tile with the videocam; on the "on" card it is frosted
/// white and carries the record dot.
class _IconTile extends StatelessWidget {
  const new({required this.on, required this.progress});

  final bool on;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    final corners = BorderRadius.circular(TtMetrics.shootingIconRadius);
    final glyph = Icon(
      Symbols.videocam_rounded,
      fill: 1,
      // home2.css:20: .h2-ico .ms { font-size: 22px }
      size: TtMetrics.shootingIconGlyphSize,
      color: Color.lerp(
        scheme.onSecondaryContainer,
        tt.colors.onMedia,
        progress,
      ),
    );
    final tile = on
        ? TtGlassFill(
            corners: corners,
            blur: TtMetrics.shootingIconBlur,
            fill: tt.colors.onMedia.withValues(
              alpha: TtMetrics.shootingIconFillOpacity,
            ),
            child: Center(child: glyph),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: corners,
            ),
            child: Center(child: glyph),
          );
    return SizedBox.square(
      dimension: TtMetrics.shootingIconSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: tile),
          if (on)
            PositionedDirectional(
              end: -TtMetrics.shootingRecDotOutset,
              top: -TtMetrics.shootingRecDotOutset,
              child: TtRecDot(outline: tt.colors.videoBackground),
            ),
        ],
      ),
    );
  }
}

/// A 48 dp tap target around a smaller visible [child] (the pill and the
/// chips are 40 dp), one button named [label]. As wide as the child (at least
/// 48 dp), so the pill and the chips sit side by side in a `Wrap`.
class _Target extends StatelessWidget {
  const new({
    required this.label,
    required this.onPressed,
    required this.child,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      enabled: onPressed != null,
      label: label,
      onTap: onPressed,
      // The visible part is shorter than the target: a tap in the margin
      // above or below it counts.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: context.tt.sizes.touchTarget,
            minHeight: context.tt.sizes.touchTarget,
          ),
          // widthFactor 1 too: in a Wrap the child gets a loose width, and a
          // Center without it would take all of it, one to a row.
          child: Center(widthFactor: 1, heightFactor: 1, child: child),
        ),
      ),
    );
  }
}

/// The white "Open camera" pill of the "on" card; it fades in as the card
/// turns on.
class _CameraPill extends StatelessWidget {
  const new({
    required this.label,
    required this.progress,
    required this.onPressed,
  });

  final String label;
  final double progress;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    // home2.css:26: .h2-cam { … background: #fff; color: #111; … }
    final ink = tt.colors.videoBackground;
    return _Target(
      label: label,
      onPressed: onPressed,
      child: Opacity(
        opacity: progress,
        child: Material(
          color: tt.colors.onMedia,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: TtMetrics.shootingPillHeight,
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: TtMetrics.shootingCameraPaddingStart,
                  end: TtMetrics.shootingCameraPaddingEnd,
                ),
                child: Center(
                  widthFactor: 1,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: TtMetrics.shootingCameraGap,
                    children: [
                      Icon(
                        Symbols.videocam_rounded,
                        size: TtMetrics.shootingCameraIconSize,
                        color: ink,
                      ),
                      Flexible(
                        child: Text(
                          label,
                          style: tt.text.material.labelLarge!.copyWith(
                            color: ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A frosted chip under the pill.
///
/// The glass never sits under an `Opacity` or a `FadeTransition`: its blur is
/// the same from the first frame (a growing blur was lost on the S24, D-172).
/// Coming in, only the fill's alpha (0 to .14) and an `Opacity` on the content
/// inside the fill change with [progress].
class _Chip extends StatelessWidget {
  const new({
    required this.chip,
    required this.progress,
    required this.enabled,
  });

  final TtShootingCardChip chip;
  final double progress;

  /// False while the card fades out: the chip takes no tap then.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final onPressed = enabled ? chip.onPressed : null;
    return _Target(
      label: chip.semanticLabel,
      onPressed: onPressed,
      child: TtGlassFill(
        corners: BorderRadius.circular(tt.radii.full),
        blur: TtMetrics.shootingChipBlur,
        // home2.css:28: white .14, over a slight black (R12B-6, for AA): the
        // chips sit where the tint is lightest, over a bright frame.
        fill: Color.alphaBlend(
          tt.colors.onMedia.withValues(
            alpha: TtMetrics.shootingChipFillOpacity * progress,
          ),
          tt.colors.videoBackground.withValues(
            alpha: TtMetrics.shootingChipShadeOpacity * progress,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: TtMetrics.shootingPillHeight,
            ),
            child: Opacity(
              opacity: progress,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: TtMetrics.shootingChipPaddingStart,
                  end: TtMetrics.shootingChipPaddingEnd,
                ),
                child: Center(
                  widthFactor: 1,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: TtMetrics.shootingChipGap,
                    children: [
                      Icon(
                        chip.icon,
                        size: TtMetrics.shootingChipIconSize,
                        color: tt.colors.onMedia,
                      ),
                      Flexible(
                        child: Text(
                          chip.label,
                          style: tt.text.material.labelLarge!.copyWith(
                            color: tt.colors.onMedia,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The brand tint over the backdrop: a CSS `linear-gradient(160deg, …)`,
/// whose line is as long as the box needs rather than corner to corner.
class _TintPainter extends CustomPainter {
  const new({required this.tint, required this.black});

  final Color tint;
  final Color black;

  @override
  void paint(Canvas canvas, Size size) {
    const angle = TtMetrics.shootingTintAngle * math.pi / 180;
    final direction = Offset(math.sin(angle), -math.cos(angle));
    final length =
        size.width * math.sin(angle).abs() +
        size.height * math.cos(angle).abs();
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        center - direction * (length / 2),
        center + direction * (length / 2),
        [
          tint.withValues(alpha: TtMetrics.shootingTintStartOpacity),
          tint.withValues(alpha: TtMetrics.shootingTintMiddleOpacity),
          black.withValues(alpha: TtMetrics.shootingTintEndOpacity),
        ],
        const [0, TtMetrics.shootingTintMiddleStop, 1],
      );
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_TintPainter oldDelegate) =>
      oldDelegate.tint != tint || oldDelegate.black != black;
}
