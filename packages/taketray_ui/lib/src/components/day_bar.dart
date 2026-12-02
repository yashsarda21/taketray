import 'package:flutter/material.dart';
import 'package:taketray_ui/src/theme/tt_metrics.dart';
import 'package:taketray_ui/src/theme/tt_theme_data.dart';

/// Seven equal segments, the first [day] of them on: how far through the free
/// week a person is (`.pl-days`).
///
/// Each segment is 6 dp high with 3 dp corners and 4 dp between them; on is
/// `primary`, off `surfaceContainerHighest`. It is one image to a screen
/// reader, called [semanticsLabel] ("Day 4 of 7 · 4 days left"). It is
/// decoration with a label: no control, no target.
class TtDayBar extends StatelessWidget {
  /// A bar with the first [day] of [of] segments on.
  const new({
    required this.day,
    required this.semanticsLabel,
    this.of = TtMetrics.dayBarSegments,
    super.key,
  });

  /// How many segments are on; below 0 is 0 and above [of] is [of].
  final int day;

  /// How many segments there are.
  final int of;

  /// What a screen reader says for the bar; the caller composes it, so the
  /// package holds no words.
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = context.scheme;
    final lit = day.clamp(0, of);
    // proto.css: .pl-days, .pl-days i, .pl-days i.on
    return Semantics(
      image: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: SizedBox(
        height: TtMetrics.dayBarHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: TtMetrics.dayBarGap,
          children: [
            for (var i = 0; i < of; i++)
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: i < lit
                        ? scheme.primary
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(TtMetrics.dayBarRadius),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
