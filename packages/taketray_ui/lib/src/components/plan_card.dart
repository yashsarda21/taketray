import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:taketray_ui/src/components/selection.dart';
import 'package:taketray_ui/src/components/skeleton.dart';
import 'package:taketray_ui/src/components/tag_pill.dart';
import 'package:taketray_ui/src/theme/tt_metrics.dart';
import 'package:taketray_ui/src/theme/tt_theme_data.dart';

/// A plan as a radio card (`.pl-plan`): a radio mark, the [name] with an
/// optional [badge], the price column (an optional crossed-out
/// [regularPrice], the [price] and its [per]iod) and a [sub] line under it all.
///
/// The card is at least 72 dp high and the whole of it is the target. Picked
/// ([selected]), it has a 2 dp `primary` border on `secondaryContainer`, and
/// the padding is one dp less so the text stays put. A null [onTap] turns the
/// card off (no ink, not enabled) without changing how it looks.
///
/// At text scale [TtMetrics.largeTextScale] and up the price moves under the
/// name and runs inline (strike, price, period on one baseline), as a price
/// column beside the name would squeeze the name to a few letters.
///
/// **Screen readers.** A struck-through price is not announced, so the card
/// is one node, labelled [semanticsLabel], with nothing inside it read on its
/// own: a radio (`checked`, in a mutually exclusive group, as
/// `TtReelPickRow`; this Flutter has no `SemanticsRole.radio`, F8). Put the
/// cards in a [TtPlanGroup].
class TtPlanCard extends StatelessWidget {
  /// A card for the plan [name] at [price] [per] period.
  const new({
    required this.name,
    required this.price,
    required this.per,
    required this.sub,
    required this.selected,
    required this.onTap,
    required this.semanticsLabel,
    this.badge,
    this.regularPrice,
    super.key,
  });

  /// The plan's name, such as "Yearly".
  final String name;

  /// A pill after the name, such as "Best value", or null for none.
  final String? badge;

  /// What is paid, such as "₹899".
  final String price;

  /// The price before an offer, shown crossed out, or null when there is no
  /// offer. It is not announced: [semanticsLabel] says it.
  final String? regularPrice;

  /// What the price is for, such as "first year" or "a month".
  final String per;

  /// The line under the rest, such as "About ₹75 a month in your first year.
  /// Then ₹1,199 a year."
  final String sub;

  /// Whether this plan is the one picked.
  final bool selected;

  /// Called when the card is tapped; null turns it off.
  final VoidCallback? onTap;

  /// What a screen reader says for the whole card.
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    final text = tt.text.material;
    final large =
        MediaQuery.textScalerOf(context).scale(1) >=
        TtMetrics.planCardInlinePriceTextScale;
    // proto.css: .pl-plan, .pl-plan[aria-checked="true"]
    final ink = selected ? scheme.onSecondaryContainer : scheme.onSurface;
    final muted = selected ? ink : scheme.onSurfaceVariant;
    final borderWidth = selected
        ? TtMetrics.planCardPickedBorder
        : TtMetrics.planCardBorder;
    final padH =
        borderWidth +
        (selected
            ? TtMetrics.planCardPickedPaddingHorizontal
            : TtMetrics.planCardPaddingHorizontal);
    final padV =
        borderWidth +
        (selected
            ? TtMetrics.planCardPickedPaddingVertical
            : TtMetrics.planCardPaddingVertical);

    final nameStyle = text.titleMedium!.copyWith(color: ink);
    final priceStyle = tt.text.numeric(text.titleMedium!).copyWith(color: ink);
    final perStyle = tt.text
        .numeric(text.labelSmall!)
        .copyWith(
          color: ink.withValues(alpha: TtMetrics.planPricePeriodOpacity),
        );
    final strikeStyle = tt.text
        .numeric(text.labelMedium!)
        .copyWith(
          color: muted,
          decoration: TextDecoration.lineThrough,
          decorationThickness: TtMetrics.planPriceStrikeThickness,
        );
    final struck = regularPrice;
    final badgeText = badge;

    final nameRow = Wrap(
      spacing: TtMetrics.planNameGap,
      runSpacing: TtMetrics.planNameRunGap,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(name, style: nameStyle),
        if (badgeText != null) TtTagPill(badgeText),
      ],
    );
    final subLine = Text(sub, style: text.bodySmall!.copyWith(color: muted));

    final Widget body;
    if (large) {
      // proto.css: .fs2 .pl-plan, .fs2 .pl-price, .fs2 .pl-price s
      final inlinePrice = Text.rich(
        TextSpan(
          children: [
            if (struck != null) ...[
              TextSpan(text: struck, style: strikeStyle),
              const WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: SizedBox(
                  width:
                      TtMetrics.planPriceInlineGap +
                      TtMetrics.planPriceStrikeInlineMargin,
                ),
              ),
            ],
            TextSpan(text: price, style: priceStyle),
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: SizedBox(width: TtMetrics.planPriceInlineGap),
            ),
            TextSpan(text: per, style: perStyle),
          ],
        ),
      );
      body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TtRadioMark(selected: selected),
              const SizedBox(width: TtMetrics.planCardColumnGap),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: TtMetrics.planCardRowGap,
                  children: [nameRow, inlinePrice],
                ),
              ),
            ],
          ),
          const SizedBox(height: TtMetrics.planCardRowGap),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: TtMetrics.radioMarkSize + TtMetrics.planCardColumnGap,
            ),
            child: subLine,
          ),
        ],
      );
    } else {
      final priceColumn = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (struck != null)
            Text(struck, style: strikeStyle, textAlign: TextAlign.end),
          Text(price, style: priceStyle, textAlign: TextAlign.end),
          Text(per, style: perStyle, textAlign: TextAlign.end),
        ],
      );
      body = Row(
        children: [
          TtRadioMark(selected: selected),
          const SizedBox(width: TtMetrics.planCardColumnGap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: TtMetrics.planCardRowGap,
              children: [
                Row(
                  spacing: TtMetrics.planCardColumnGap,
                  children: [
                    Expanded(child: nameRow),
                    priceColumn,
                  ],
                ),
                subLine,
              ],
            ),
          ),
        ],
      );
    }

    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: onTap != null,
      label: semanticsLabel,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: TtMetrics.planCardMinHeight,
        ),
        child: Material(
          color: selected
              ? scheme.secondaryContainer
              : scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tt.radii.l),
            side: BorderSide(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: borderWidth,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: body,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A plan card that is still loading (`.pl-plan.skel`): the card's box with two
/// skeleton lines. Hidden from a screen reader: the group says it is busy.
class TtPlanCardSkeleton extends StatelessWidget {
  /// A loading card.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    // proto.css: .pl-plan, .pl-plan.skel
    return ExcludeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: TtMetrics.planCardMinHeight,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(tt.radii.l),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(
              horizontal:
                  TtMetrics.planCardBorder +
                  TtMetrics.planCardPaddingHorizontal,
              vertical:
                  TtMetrics.planCardBorder + TtMetrics.planCardPaddingVertical,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: TtMetrics.planSkeletonGap,
              children: [
                TtSkeletonLine(), // 40 %, the default (subs.js .skel-line)
                TtSkeletonLine(widthFactor: TtMetrics.planSkeletonSecondLine),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A group of [TtPlanCard]s (or [TtPlanCardSkeleton]s), 10 dp apart
/// (`.pl-plans`), announced as a radio group called [label].
///
/// [busy] marks the group while its prices load. Flutter has no "busy" flag
/// for a screen reader, so it is announced as off, which is what it is.
class TtPlanGroup extends StatelessWidget {
  /// A radio group of [children] called [label].
  const new({
    required this.label,
    required this.children,
    this.busy = false,
    super.key,
  });

  /// What a screen reader says for the group, such as "Choose a plan".
  final String label;

  /// The cards, first to last.
  final List<Widget> children;

  /// Whether the cards are loading.
  final bool busy;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    role: SemanticsRole.radioGroup,
    label: label,
    enabled: busy ? false : null,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TtMetrics.planGroupGap,
      children: children,
    ),
  );
}
