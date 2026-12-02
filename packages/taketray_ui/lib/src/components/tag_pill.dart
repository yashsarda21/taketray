import 'package:flutter/material.dart';
import 'package:taketray_ui/src/theme/tt_metrics.dart';
import 'package:taketray_ui/src/theme/tt_theme_data.dart';

/// A small pill on the tertiary container: the "Launch offer" tag with its
/// [icon], or, without one, the "Best value" badge of a plan.
///
/// With an [icon] the padding is 2 / 10 / 2 / 8 and the icon 16 dp
/// (`.pl-tag`); without it, 2 dp above and below and 8 dp at the sides
/// (`.pl-save`). It is only a label: it is not a control and has no target.
/// The label wraps instead of being cut at large text.
class TtTagPill extends StatelessWidget {
  /// A pill saying [label], with [icon] before it, or none.
  const new(this.label, {this.icon, super.key});

  /// The words in the pill.
  final String label;

  /// A glyph before the label, or null for none. It is not announced.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    final glyph = icon;
    // proto.css: .pl-tag, .pl-save
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(tt.radii.full),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          TtMetrics.tagPillPaddingStart,
          TtMetrics.tagPillPaddingVertical,
          glyph == null
              ? TtMetrics.tagPillPaddingStart
              : TtMetrics.tagPillPaddingEndWithIcon,
          TtMetrics.tagPillPaddingVertical,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (glyph != null) ...[
              ExcludeSemantics(
                child: Icon(
                  glyph,
                  size: TtMetrics.tagPillIconSize,
                  color: scheme.onTertiaryContainer,
                ),
              ),
              const SizedBox(width: TtMetrics.tagPillGap),
            ],
            Flexible(
              child: Text(
                label,
                style: tt.text.material.labelMedium!.copyWith(
                  color: scheme.onTertiaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
