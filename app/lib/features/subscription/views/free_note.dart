import 'package:flutter/material.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The quiet "nothing is lost" note (`.pl-free`): a shield and [text] in a
/// rounded box. Plans' "Always free" line (D-234) and the locked sheet's
/// "Your reels and clips are safe" (D-235).
class PlansFreeNote extends StatelessWidget {
  const new(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    // proto.css: .pl-free { padding: 10px 12px; border-radius: 12px;
    // background: surface-container; gap: 10px }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(tt.radii.m),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TtMetrics.plansFreePaddingHorizontal,
          vertical: TtMetrics.plansFreePaddingVertical,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: TtMetrics.plansFreeIconGap,
          children: [
            ExcludeSemantics(
              child: Icon(
                Symbols.shield_rounded,
                size: TtMetrics.plansFreeIconSize,
                color: scheme.onSurfaceVariant,
              ),
            ),
            Expanded(
              child: Text(
                text,
                style: tt.text.material.bodySmall!.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
