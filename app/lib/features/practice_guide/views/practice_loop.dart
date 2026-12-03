import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The whole loop in five tiles: On, Film, Off, Tag, Edit (Phase 14, D-218;
/// `guide.css` `.gd-loop`).
///
/// [mini] is the start card's small one (40 dp tiles, labelMedium). From text
/// 1.5 it is a list, one tile and its label to a line, with no chevrons. It is
/// one node to a screen reader: "Shooting mode on, film, off, tag, edit".
class PracticeLoop extends StatelessWidget {
  const new({this.mini = false, super.key});

  final bool mini;

  /// The key of tile [index] (0 to 4), for tests.
  static Key tileKey(int index) => ValueKey('practice-loop-tile-$index');

  /// The key of each chevron, for tests.
  static const Key chevronKey = ValueKey('practice-loop-chevron');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final scheme = context.scheme;
    final tile = mini
        ? TtMetrics.practiceLoopTileMini
        : TtMetrics.practiceLoopTile;
    final radius = mini
        ? TtMetrics.practiceLoopTileMiniRadius
        : TtMetrics.practiceLoopTileRadius;
    final iconSize = mini
        ? TtMetrics.practiceLoopIconMini
        : TtMetrics.practiceLoopIcon;
    final label = (mini
        ? tt.text.material.labelMedium
        : tt.text.material.labelLarge)!;
    final list =
        MediaQuery.textScalerOf(context).scale(1) >= TtMetrics.largeTextScale;

    final steps = <({String text, IconData icon, Color fill, Color ink})>[
      (
        text: l10n.guideLoopOn,
        icon: Symbols.videocam_rounded,
        fill: scheme.secondaryContainer,
        ink: scheme.onSecondaryContainer,
      ),
      (
        text: l10n.guideLoopFilm,
        icon: Symbols.fiber_manual_record_rounded,
        fill: scheme.surfaceContainerHigh,
        ink: tt.colors.record,
      ),
      (
        text: l10n.guideLoopOff,
        icon: Symbols.videocam_off_rounded,
        fill: scheme.surfaceContainerHigh,
        ink: scheme.onSurface,
      ),
      (
        text: l10n.guideLoopTag,
        icon: Symbols.sell_rounded,
        fill: scheme.tertiaryContainer,
        ink: scheme.onTertiaryContainer,
      ),
      (
        text: l10n.guideLoopEdit,
        icon: Symbols.movie_edit_rounded,
        fill: scheme.primary,
        ink: scheme.onPrimary,
      ),
    ];

    Widget tileOf(int i) => SizedBox.square(
      key: tileKey(i),
      dimension: tile,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: steps[i].fill,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Center(
          child: Icon(
            steps[i].icon,
            fill: 1,
            size: iconSize,
            color: steps[i].ink,
          ),
        ),
      ),
    );

    Widget textOf(int i) => Text(
      steps[i].text,
      style: label.copyWith(color: scheme.onSurface),
      textAlign: list ? TextAlign.start : TextAlign.center,
    );

    final Widget body;
    if (list) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: TtMetrics.practiceLoopListGap,
        children: [
          for (var i = 0; i < steps.length; i++)
            Row(
              spacing: TtMetrics.practiceLoopListLabelGap,
              children: [
                tileOf(i),
                Expanded(child: textOf(i)),
              ],
            ),
        ],
      );
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: TtMetrics.practiceLoopGap,
        children: [
          for (var i = 0; i < steps.length; i++)
            Expanded(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Column(
                      spacing: TtMetrics.practiceLoopLabelGap,
                      children: [tileOf(i), textOf(i)],
                    ),
                  ),
                  if (i > 0)
                    Positioned(
                      key: chevronKey,
                      left: TtMetrics.practiceLoopChevronLeft,
                      top: mini
                          ? TtMetrics.practiceLoopChevronTopMini
                          : TtMetrics.practiceLoopChevronTop,
                      child: _Chevron(color: scheme.outline),
                    ),
                ],
              ),
            ),
        ],
      );
    }
    return Semantics(
      container: true,
      label: l10n.guideLoopLabel,
      excludeSemantics: true,
      child: body,
    );
  }
}

/// The chevron between two tiles: a square's top and right edges, turned 45
/// degrees (`.gd-loop li + li::before`).
class _Chevron extends StatelessWidget {
  const new({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final side = BorderSide(
      color: color,
      width: TtMetrics.practiceLoopChevronStroke,
    );
    return Transform.rotate(
      angle: math.pi / 4,
      child: SizedBox.square(
        dimension: TtMetrics.practiceLoopChevron,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: side, right: side),
          ),
        ),
      ),
    );
  }
}
