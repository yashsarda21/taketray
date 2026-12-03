import 'package:flutter/material.dart';
import 'package:taketray_ui/src/components/internal/bar_scope.dart';
import 'package:taketray_ui/src/components/internal/button_row.dart';
import 'package:taketray_ui/src/components/internal/snack_height.dart';
import 'package:taketray_ui/src/theme/tt_metrics.dart';
import 'package:taketray_ui/src/theme/tt_theme_data.dart';

/// How a [TtButton] looks.
enum TtButtonKind {
  /// Primary fill: the one main action of a screen.
  filled,

  /// Quiet fill (the highest surface container): secondary actions.
  tonal,

  /// Outline with no fill.
  outlined,

  /// Just a label in the primary colour.
  text,

  /// White outline for use on video and media.
  ghost,

  /// Error fill: a destructive action.
  danger,

  /// Marigold fill: "clips waiting" and other things that want attention.
  attention,
}

/// How tall a [TtButton] is. The tap target is 48 dp in every size.
enum TtButtonSize {
  /// 36 dp.
  small,

  /// 44 dp.
  medium,

  /// 56 dp, with a larger label.
  large,

  /// 48 dp with 12 dp sides, for the equal-width actions of a dialog
  /// (`.dlg .acts .btn`). Its label wraps to a second line instead of being
  /// cut short.
  dialog,
}

/// A pill-shaped button.
///
/// Sized by [size] (36, 44, 56 or, in a dialog, 48 dp tall) and coloured
/// by [kind]. The tap target is at least 48 x 48 dp even for the small size.
/// A null [onPressed] disables it. While [busy] it is off too, with a spinner
/// in place of its icon (see [busy]).
class TtButton extends StatelessWidget {
  /// A button showing [label] that calls [onPressed] when tapped.
  const new({
    required this.label,
    required this.onPressed,
    this.kind = TtButtonKind.filled,
    this.size = TtButtonSize.medium,
    this.icon,
    this.semanticLabel,
    this.expand = false,
    this.busy = false,
    this.busyLabel,
    this.wrapLabel = false,
    super.key,
  });

  /// The text shown on the button; one line, with an ellipsis if too long.
  /// Two lines for [TtButtonSize.dialog] and from [TtMetrics.largeTextScale]
  /// up, so a long label stays readable at large text; with [wrapLabel], as
  /// many lines as it needs.
  final String label;

  /// Called when the button is tapped; null disables the button.
  final VoidCallback? onPressed;

  /// Which look the button has.
  final TtButtonKind kind;

  /// How tall the button is.
  final TtButtonSize size;

  /// An icon before the label, or null for none.
  final IconData? icon;

  /// What a screen reader says instead of [label], or null to say [label].
  final String? semanticLabel;

  /// Whether the button fills the width it is given.
  final bool expand;

  /// While true: an 18 dp spinner in place of the [icon], the button off (a
  /// tap does nothing and it is announced as not enabled) and [busyLabel] as
  /// its name. It keeps its colours: it is off because it is working, not
  /// because it is unavailable (`.btn[aria-disabled]` is not greyed in the
  /// prototype). Without animations the spinner stands still.
  final bool busy;

  /// What a screen reader says while [busy], such as "Opening Google Play";
  /// null says [semanticLabel] or [label]. The spinner adds no name of its own.
  final String? busyLabel;

  /// Whether the label may take as many lines as it needs at any text size,
  /// centred, instead of ending in an ellipsis; the button grows to hold
  /// them. For a label that must be read whole, such as Plans' "Subscribe
  /// for {price}", which states what is bought.
  final bool wrapLabel;

  @override
  Widget build(BuildContext context) {
    final style = _style(context);
    // At large text a label wraps to a second line instead of being cut to a
    // few letters (not in the prototype, which has no text scaling).
    final largeText =
        MediaQuery.textScalerOf(context).scale(1) >= TtMetrics.largeTextScale;
    final wrap = wrapLabel || size == TtButtonSize.dialog || largeText;
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy) ...[
          const _BusySpinner(),
          SizedBox(width: context.tt.spacing.xs),
        ] else if (icon != null) ...[
          Icon(icon),
          SizedBox(width: context.tt.spacing.xs),
        ],
        Flexible(
          // A label that takes as many lines as it needs keeps off the pill's
          // curved top and bottom at large text (at 2x, three lines). At 1x
          // the button's own height does it, as in the prototype.
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: wrapLabel && largeText
                  ? TtMetrics.buttonWrapLabelPaddingVertical
                  : 0,
            ),
            child: Text(
              label,
              semanticsLabel: busy ? busyLabel ?? semanticLabel : semanticLabel,
              // wrapLabel: as many lines as the label needs (it is never cut);
              // otherwise two at most when wrapping, else one.
              maxLines: wrapLabel
                  ? null
                  : wrap
                  ? TtMetrics.buttonDialogMaxLines.toInt()
                  : 1,
              // A wrapped label is centred like the one-line ones.
              textAlign: wrap ? TextAlign.center : null,
              // An ellipsis with no line cap would still cut after one line.
              overflow: wrapLabel
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
    // A busy button is off: it ignores taps and is not enabled.
    final onTap = busy ? null : onPressed;
    final button = switch (kind) {
      TtButtonKind.filled ||
      TtButtonKind.tonal ||
      TtButtonKind.danger ||
      TtButtonKind.attention => FilledButton(
        onPressed: onTap,
        style: style,
        child: child,
      ),
      TtButtonKind.outlined || TtButtonKind.ghost => OutlinedButton(
        onPressed: onTap,
        style: style,
        child: child,
      ),
      TtButtonKind.text => TextButton(
        onPressed: onTap,
        style: style,
        child: child,
      ),
    };
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }

  ButtonStyle _style(BuildContext context) {
    final scheme = context.scheme;
    final tt = context.tt;
    final large = size == TtButtonSize.large;

    // tt-style.css: .style-tt .btn (+ .tonal, .outlined), proto.css: .btn.*
    final (fill, content, edge) = switch (kind) {
      TtButtonKind.filled => (scheme.primary, scheme.onPrimary, null),
      TtButtonKind.tonal => (
        scheme.surfaceContainerHighest,
        scheme.onSurface,
        null,
      ),
      TtButtonKind.outlined => (null, scheme.onSurface, scheme.outlineVariant),
      TtButtonKind.text => (null, scheme.primary, null),
      TtButtonKind.ghost => (
        null,
        tt.colors.onMedia,
        tt.colors.onMedia.withValues(alpha: TtMetrics.buttonGhostBorderOpacity),
      ),
      TtButtonKind.danger => (scheme.error, scheme.onError, null),
      TtButtonKind.attention => (
        tt.colors.waitingContainer,
        tt.colors.onWaitingContainer,
        null,
      ),
    };
    // proto.css: .btn[disabled]: on-surface at 12 % (fill, border) and 38 %
    // (content); on media the white takes the place of on-surface.
    final base = kind == TtButtonKind.ghost
        ? tt.colors.onMedia
        : scheme.onSurface;
    final disabledContent = base.withValues(
      alpha: TtMetrics.disabledContentOpacity,
    );
    final disabledContainer = base.withValues(
      alpha: TtMetrics.disabledContainerOpacity,
    );

    final (height, paddingValue) = switch (size) {
      TtButtonSize.small => (
        TtMetrics.buttonMinHeightSmall,
        TtMetrics.buttonPaddingHorizontalSmall,
      ),
      TtButtonSize.medium => (
        TtMetrics.buttonMinHeight,
        TtMetrics.buttonPaddingHorizontal,
      ),
      TtButtonSize.large => (
        TtMetrics.buttonMinHeightLarge,
        TtMetrics.buttonPaddingHorizontalLarge,
      ),
      TtButtonSize.dialog => (
        TtMetrics.buttonMinHeightDialog,
        TtMetrics.buttonPaddingHorizontalDialog,
      ),
    };
    final sides = switch (kind) {
      TtButtonKind.text => TtMetrics.buttonPaddingHorizontalText,
      TtButtonKind.ghost when size == TtButtonSize.medium =>
        TtMetrics.buttonPaddingHorizontalGhost,
      _ => paddingValue,
    };
    final iconInset = kind == TtButtonKind.text
        ? TtMetrics.buttonIconInsetText
        : TtMetrics.buttonIconInset;

    final text = tt.text.material;
    // Off and greyed; a busy button is off but keeps its colours.
    bool dimmed(Set<WidgetState> states) =>
        !busy && states.contains(WidgetState.disabled);
    return ButtonStyle(
      backgroundColor: fill == null
          ? null
          : WidgetStateProperty.resolveWith(
              (states) => dimmed(states) ? disabledContainer : fill,
            ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => dimmed(states) ? disabledContent : content,
      ),
      side: edge == null
          ? null
          : WidgetStateProperty.resolveWith(
              (states) =>
                  BorderSide(color: dimmed(states) ? disabledContainer : edge),
            ),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      minimumSize: WidgetStatePropertyAll(Size(0, height)),
      padding: WidgetStatePropertyAll(
        EdgeInsetsDirectional.only(
          start: icon == null && !busy ? sides : sides - iconInset,
          end: sides,
        ),
      ),
      textStyle: WidgetStatePropertyAll(
        large ? text.titleMedium : text.labelLarge,
      ),
      iconSize: WidgetStatePropertyAll(
        large ? TtMetrics.buttonIconSizeLarge : tt.sizes.iconSmall,
      ),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );
  }
}

/// The spinner of a busy [TtButton]: 18 dp, 2 dp stroke, in the colour of the
/// button's label. Still, as a quarter arc, without animations. Not announced:
/// the button says [TtButton.busyLabel].
class _BusySpinner extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final still = context.tt.motion.isReduced;
    // proto.css: .pl-foot .btn.lg .spin { color: currentColor }
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: TtMetrics.buttonSpinnerSize,
        child: CircularProgressIndicator(
          strokeWidth: TtMetrics.buttonSpinnerStroke,
          color: IconTheme.of(context).color,
          value: still ? TtMetrics.rowSpinnerStillValue : null,
        ),
      ),
    );
  }
}

/// Equal-width buttons side by side, [TtMetrics.buttonRowSpacing] apart, as
/// in a dialog's actions (`.dlg .acts`) or a sheet's footer (`.sh-foot`).
///
/// When a button's label does not fit its share of the width on one line
/// (long labels, large text), the buttons are stacked one per row at the
/// full width instead, so no label is cut to a few letters. Needs a bounded
/// width.
class TtButtonRow extends StatelessWidget {
  /// A row of [children], usually [TtButton]s, first to last.
  const new({required this.children, super.key});

  /// The buttons; when stacked, the first is on top.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => TtButtonRowLayout(
    spacing: TtMetrics.buttonRowSpacing,
    children: children,
  );
}

/// How a [TtIconButton] sits on its surroundings.
enum TtIconButtonStyle {
  /// Just the icon, in the secondary content colour.
  plain,

  /// On a small solid circle (`surfaceContainerHigh`), as in the top app
  /// bar. Inside a `TtAppBar` in selection mode the circle is left out.
  circle,

  /// White, for use on video.
  onVideo,
}

/// A round icon-only button with a 48 x 48 dp tap target.
///
/// [semanticLabel] is required because there is no visible text. Giving
/// [pressed] makes it a toggle: it is announced as on or off and drawn in the
/// accent colour while on.
class TtIconButton extends StatelessWidget {
  /// A button showing [icon] that a screen reader calls [semanticLabel].
  const new({
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.style = TtIconButtonStyle.plain,
    this.filled = false,
    this.pressed,
    super.key,
  });

  /// The glyph.
  final IconData icon;

  /// What a screen reader says for this button.
  final String semanticLabel;

  /// Called when the button is tapped; null disables the button.
  final VoidCallback? onPressed;

  /// Where the button sits: on a plain surface, on a circle or on video.
  final TtIconButtonStyle style;

  /// Whether the glyph is drawn in its filled variant (a selected look).
  final bool filled;

  /// Whether the toggle is on, or null if this is not a toggle.
  final bool? pressed;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    final on = pressed ?? false;
    // proto.css: .appbar.sel .ib { color: on-secondary-container } and
    // tt-style.css: .appbar:not(.sel) .ib::before (no circle in selection).
    final inSelectionBar =
        style == TtIconButtonStyle.circle && TtBarScope.selectionOf(context);
    final color = switch (style) {
      TtIconButtonStyle.plain => on ? scheme.primary : scheme.onSurfaceVariant,
      TtIconButtonStyle.circle =>
        on
            ? scheme.primary
            : inSelectionBar
            ? scheme.onSecondaryContainer
            : scheme.onSurface,
      TtIconButtonStyle.onVideo =>
        on ? tt.colors.readyOnMedia : tt.colors.onVideo,
    };
    final disabled =
        (style == TtIconButtonStyle.onVideo
                ? tt.colors.onVideo
                : scheme.onSurface)
            .withValues(alpha: TtMetrics.disabledContentOpacity);
    final target = tt.sizes.touchTarget;

    final button = IconButton(
      onPressed: onPressed,
      icon: Icon(icon, fill: filled ? 1 : 0),
      style: IconButton.styleFrom(
        foregroundColor: color,
        disabledForegroundColor: disabled,
        fixedSize: Size.square(target),
        minimumSize: Size.square(target),
        padding: EdgeInsets.zero,
        iconSize: tt.sizes.icon,
        shape: const CircleBorder(),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
    );

    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      enabled: onPressed != null,
      toggled: pressed,
      label: semanticLabel,
      onTap: onPressed,
      child: SizedBox.square(
        dimension: target,
        child: style == TtIconButtonStyle.circle && !inSelectionBar
            ? Stack(
                fit: StackFit.expand,
                children: [
                  // tt-style.css: .appbar:not(.sel) .ib::before { inset: 5px;
                  // border-radius: 50%; background: surface-container-high }
                  // A solid circle, as in the prototype (D-43): no blur.
                  Padding(
                    padding: const EdgeInsets.all(
                      TtMetrics.iconButtonCircleInset,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.surfaceContainerHigh,
                      ),
                    ),
                  ),
                  button,
                ],
              )
            : button,
      ),
    );
  }
}

/// The extended floating action button: an icon and a label on a primary
/// stadium, 52 dp tall, with a primary-tinted shadow.
///
/// It has no position of its own. Above the nav pill, a screen puts it at
/// `TtNavPill.fabBottom(context)` from the bottom of a `Stack`; without the
/// pill, 16 dp from the edge.
///
/// **It rises above a snack by itself.** While a snack shows (`showTtSnack`),
/// the button listens to `TtSnackHeight` and is drawn that much higher plus
/// one 12 dp step (`TtSpacing.s`), so a one-line snack, or a three-line one at
/// large text, never covers it. It glides up over `motion.medium1` and back
/// down when the snack is gone; under "remove animations" it jumps. [liftBy]
/// replaces this with a fixed number of dp (0 for never). The lift is a
/// paint-time shift: the space the button takes does not change, and a tap
/// lands where the button is drawn.
class TtFab extends StatelessWidget {
  /// A FAB showing [icon] and [label] that calls [onPressed] when tapped.
  const new({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.liftBy,
    super.key,
  });

  /// The text next to the icon; one line, with an ellipsis if too long.
  final String label;

  /// The glyph before the label.
  final IconData icon;

  /// Called when the button is tapped.
  final VoidCallback onPressed;

  /// How far above its place the button is drawn, in dp, whatever snack is
  /// showing; null (the default) follows the snack that is showing.
  final double? liftBy;

  @override
  Widget build(BuildContext context) {
    final fixed = liftBy;
    final button = _buildButton(context);
    if (fixed != null) return _Lift(lift: fixed, child: button);
    // screens.js: fab() adds the snack's height to the button's `bottom`; the
    // real height is measured (`TtSnackHeight`), plus a 12 dp gap.
    final gap = context.tt.spacing.s;
    return ValueListenableBuilder<double>(
      valueListenable: TtSnackHeight.of(context),
      child: button,
      builder: (context, snack, child) =>
          _Lift(lift: snack > 0 ? snack + gap : 0, child: child!),
    );
  }

  Widget _buildButton(BuildContext context) {
    final scheme = context.scheme;
    final tt = context.tt;
    // tt-style.css: .style-tt .fab { border-radius: 26px } is a stadium at
    // 52 dp; .fab.ext { padding: 0 20px 0 16px; gap: 12px }.
    const shape = StadiumBorder();
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      enabled: true,
      label: label,
      onTap: onPressed,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: shape,
          shadows: [
            BoxShadow(
              color: scheme.primary.withValues(
                alpha: TtMetrics.fabShadowOpacity,
              ),
              blurRadius: TtMetrics.fabShadowBlur,
              offset: const Offset(0, TtMetrics.fabShadowOffsetY),
              spreadRadius: TtMetrics.fabShadowSpread,
            ),
          ],
        ),
        child: Material(
          color: scheme.primary,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: TtMetrics.fabHeight),
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  start: tt.spacing.m,
                  end: tt.spacing.l,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: scheme.onPrimary,
                    size: tt.sizes.icon,
                  ),
                  child: DefaultTextStyle.merge(
                    style: tt.text.material.labelLarge?.copyWith(
                      color: scheme.onPrimary,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon),
                        SizedBox(width: tt.spacing.s),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
      ),
    );
  }
}

/// Draws [child] [lift] dp higher, gliding there when [lift] changes.
class _Lift extends StatelessWidget {
  const new({required this.lift, required this.child});

  final double lift;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: lift),
      duration: tt.motion.medium1,
      curve: tt.motion.emphasizedDecelerate,
      builder: (context, value, child) =>
          Transform.translate(offset: Offset(0, -value), child: child),
      child: child,
    );
  }
}
