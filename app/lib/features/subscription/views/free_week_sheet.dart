import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/core/midnight_tick.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/plans_controller.dart';
import 'package:taketray/features/subscription/views/plan_text.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// Shows the free-week sheet (hub 42, `subs.js` `RH.sheets.trialOffer`,
/// D-237) and completes when it has closed, by any way. It answers true for
/// **See plans** and false for **Got it**, a tap outside, a swipe down and
/// Back; the host marks the sheet shown and opens Plans.
Future<bool> showFreeWeekSheet(BuildContext context) async =>
    await showTtSheet<bool>(context, builder: (_) => const FreeWeekSheet()) ??
    false;

/// The free-week sheet's panel: the title, the text with the last day, the
/// day bar and "Day n of 7 · …", four lines (the reminder, the price, no
/// card, "stays yours"), then **Got it** (filled) over **See plans** (text).
/// It pops true for See plans.
///
/// The price line follows Google Play (`planPricesProvider`): Monthly's offer
/// price, else its regular one; with no answer yet, or none, it names no
/// price.
class FreeWeekSheet extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final scheme = context.scheme;
    final text = tt.text.material;
    final locale = Localizations.localeOf(context).toString();
    final entitlement = ref.watch(entitlementControllerProvider).value;
    final today =
        ref.watch(localDayProvider).value ??
        ref.watch(clockProvider).now().toLocal();
    final from = monthlyFrom(ref.watch(planPricesProvider), locale);
    final week = entitlement?.freeWeek;
    final day = week?.dayOf(today) ?? 1;
    final days = week?.daysLeft(today) ?? 0;
    final lastDay = week == null
        ? ''
        : DateFormat('EEE d MMM', locale).format(week.endsAt.toLocal());
    final priceLine = from == null
        ? l10n.freeWeekFromUnknown
        : from.offer
        ? l10n.freeWeekFromOffer(from.price)
        : l10n.freeWeekFrom(from.price);
    final lines = [
      (Symbols.notifications_rounded, l10n.freeWeekRemind),
      (Symbols.sell_rounded, priceLine),
      (Symbols.check_circle_rounded, l10n.freeWeekNoCard),
      (Symbols.shield_rounded, l10n.freeWeekStaysYours),
    ];

    void close({required bool seePlans}) => Navigator.of(context).pop(seePlans);

    return Semantics(
      // The title is the dialog's label, as the locked sheet's.
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: l10n.freeWeekSheetTitle,
      child: TtSheet(
        // The buttons are pinned under the text, which scrolls: at large
        // text they are never out of reach (proto.css puts them in the
        // body, where the sheet would scroll them away).
        footer: Padding(
          // proto.css: .pl-sheet-acts { gap: 4px }; .sheet .sh-body >
          // .pl-sheet-acts { margin-inline: 16px } (the footer's own 16 dp
          // are the body's padding)
          padding: const EdgeInsets.symmetric(
            horizontal: TtMetrics.sheetActionsMarginSide,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TtMetrics.sheetActionsGap,
            children: [
              TtButton(
                label: l10n.freeWeekGotIt,
                size: TtButtonSize.large,
                expand: true,
                onPressed: () => close(seePlans: false),
              ),
              TtButton(
                label: l10n.freeWeekSeePlans,
                kind: TtButtonKind.text,
                expand: true,
                onPressed: () => close(seePlans: true),
              ),
            ],
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // proto.css: .sheet .sh-head { padding: 4px 24px 12px }
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  TtMetrics.sheetHeaderPaddingHorizontal,
                  TtMetrics.sheetHeaderPaddingTop,
                  TtMetrics.sheetHeaderPaddingHorizontal,
                  TtMetrics.sheetHeaderPaddingBottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.freeWeekSheetTitle,
                        style: text.titleLarge!.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    SizedBox(height: tt.spacing.xxs),
                    Text(
                      l10n.freeWeekSheetBody(lastDay),
                      style: text.bodyMedium!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              // proto.css: .pl-offer { gap: 10px; padding: 0 16px 8px }
              Padding(
                padding: const EdgeInsets.only(
                  left: TtMetrics.freeWeekOfferPaddingHorizontal,
                  right: TtMetrics.freeWeekOfferPaddingHorizontal,
                  bottom: TtMetrics.freeWeekOfferPaddingBottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: TtMetrics.freeWeekOfferGap,
                  children: [
                    TtDayBar(
                      day: day,
                      semanticsLabel:
                          '${l10n.freeWeekDayBarLabel(day)} · '
                          '${l10n.freeWeekLeftLower(days)}',
                    ),
                    Text(
                      l10n.freeWeekDayLine(day, l10n.freeWeekLeftLower(days)),
                      style: text.bodySmall!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    // proto.css: .pl-incl { gap: 10px }; li { gap: 12px };
                    // .pl-incl.small li is body-small
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: TtMetrics.plansIncludesGap,
                      children: [
                        for (final (icon, line) in lines)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: TtMetrics.plansIncludeIconGap,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                  top: TtMetrics.plansIncludeIconOffset,
                                ),
                                child: ExcludeSemantics(
                                  child: Icon(
                                    icon,
                                    size: TtMetrics.plansIncludeIconSize,
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  line,
                                  style: text.bodySmall!.copyWith(
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
