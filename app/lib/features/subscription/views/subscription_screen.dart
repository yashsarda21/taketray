import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/core/midnight_tick.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/plan_text.dart';
import 'package:taketray/features/subscription/views/restore_purchase.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/platform/links_bridge.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The release app's package: the only one that can buy (TakeTray Dev
/// answers from the fake Google Play), so the link names it whatever build
/// opens it (R15-23).
const String playPackage = 'app.taketray';

/// Google Play's subscriptions page (R15-23, D-236): with [product], that
/// plan's page
/// (`https://play.google.com/store/account/subscriptions?sku=<productId>&package=app.taketray`);
/// without, the plain list. Changing plan, cancelling and fixing a payment
/// all happen there.
Uri playSubscriptionsLink({PlanProduct? product}) => Uri.https(
  'play.google.com',
  '/store/account/subscriptions',
  product == null ? null : {'sku': product.productId, 'package': playPackage},
);

/// Settings › Subscription (hub 44, D-236, `subs.js`
/// `RH.routes.subscription`): one card for what the person has, then the
/// Purchases group.
///
/// - **trial:** Free week, how long is left and the last day, the day bar,
///   a note, **See plans**;
/// - **ended:** Read-only, the day the week ended, a note, **See plans**;
/// - **active:** "{Plan} plan", renews automatically, a note, **Manage in
///   Google Play**;
/// - **cancelled:** the won't-renew title and line, **Keep my plan**;
/// - **lapsed:** the title and line, **See plans** and **Fix in Google
///   Play**;
/// - **pending:** the title and line, no button.
///
/// **Purchases:** Restore purchase (as on Plans); Google Play subscriptions
/// (only without a plan: not active, cancelled or lapsed); Terms; Privacy;
/// then the note that cancelling is in Google Play and nothing is deleted.
/// Until the entitlement is known the card and the Google Play row are not
/// shown. A link that cannot be opened says so on the app's snack.
class SubscriptionScreen extends ConsumerWidget {
  const new({super.key});

  Future<void> _openPlay(
    BuildContext context,
    WidgetRef ref,
    PlanProduct? product,
  ) async {
    final messenger = rootMessengerOf(context);
    final l10n = AppLocalizations.of(context);
    final opened = await ref
        .read(linksBridgeProvider)
        .openLink(playSubscriptionsLink(product: product).toString());
    if (!opened) {
      showTtSnackOn(messenger, message: l10n.subscriptionPlayFailed);
    }
  }

  void _seePlans(BuildContext context) =>
      unawaited(context.push<void>(Routes.plansFrom(PlansFrom.settings)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final known = ref.watch(entitlementControllerProvider).value;
    // Read-only on what the phone remembers, not yet confirmed by Google Play:
    // no card, as the banners wait (R15-27).
    final entitlement = known != null && !known.unlocks && !known.confirmed
        ? null
        : known;
    // The days left follow the local day, as the Settings row's do.
    final today =
        ref.watch(localDayProvider).value ??
        ref.watch(clockProvider).now().toLocal();
    final locale = Localizations.localeOf(context).toString();
    final plan = entitlement?.product;
    // Without a plan: not active, cancelled or lapsed.
    final withoutPlan = switch (entitlement?.state) {
      null ||
      PlanState.active ||
      PlanState.cancelled ||
      PlanState.lapsed => false,
      _ => true,
    };

    return Scaffold(
      appBar: TtAppBar(
        title: l10n.subscriptionTitle,
        leading: TtIconButton(
          icon: Symbols.arrow_back_rounded,
          semanticLabel: l10n.navBack,
          style: TtIconButtonStyle.circle,
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(Routes.settings),
        ),
      ),
      body: SingleChildScrollView(
        // screens.js: the page's scroll has `padding-top: 4px`.
        padding: EdgeInsets.only(top: tt.spacing.xxs, bottom: tt.spacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (entitlement != null)
              _StateCard(
                entitlement: entitlement,
                today: today,
                locale: locale,
                onSeePlans: () => _seePlans(context),
                onPlay: () => unawaited(_openPlay(context, ref, plan)),
              ),
            TtGroupLabel(l10n.subscriptionPurchases),
            TtGroupedRows(
              children: [
                TtListRow(
                  leading: const TtRowIcon(
                    icon: Symbols.restore_rounded,
                    boxed: false,
                  ),
                  title: l10n.plansRestore,
                  subtitle: l10n.subscriptionRestoreSub,
                  onTap: () => unawaited(restorePurchase(context, ref)),
                ),
                if (withoutPlan)
                  TtListRow(
                    leading: const TtRowIcon(
                      icon: Symbols.open_in_new_rounded,
                      boxed: false,
                    ),
                    title: l10n.subscriptionPlayRow,
                    subtitle: l10n.subscriptionPlayRowSub,
                    onTap: () => unawaited(_openPlay(context, ref, null)),
                  ),
                TtListRow(
                  leading: const TtRowIcon(
                    icon: Symbols.description_rounded,
                    boxed: false,
                  ),
                  title: l10n.plansTerms,
                  trailing: const Icon(Symbols.chevron_right_rounded),
                  onTap: () => unawaited(context.push<void>(Routes.terms)),
                ),
                TtListRow(
                  leading: const TtRowIcon(
                    icon: Symbols.shield_rounded,
                    boxed: false,
                  ),
                  title: l10n.plansPrivacy,
                  trailing: const Icon(Symbols.chevron_right_rounded),
                  onTap: () => unawaited(context.push<void>(Routes.privacy)),
                ),
              ],
            ),
            // proto.css: .pl-note { margin: 8px 16px 0 }
            Padding(
              padding: EdgeInsets.fromLTRB(
                tt.spacing.gutter,
                TtMetrics.subscriptionNoteMarginTop,
                tt.spacing.gutter,
                tt.spacing.none,
              ),
              child: Text(
                l10n.subscriptionNote,
                style: tt.text.material.bodySmall!.copyWith(
                  color: context.scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The card for the state (`.pl-card`): an icon and a title, the lines, the
/// day bar in the free week, and the buttons.
class _StateCard extends StatelessWidget {
  const _StateCard({
    required this.entitlement,
    required this.today,
    required this.locale,
    required this.onSeePlans,
    required this.onPlay,
  });

  final Entitlement entitlement;
  final DateTime today;
  final String locale;
  final VoidCallback onSeePlans;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final week = entitlement.freeWeek;
    final lastDay = DateFormat(
      'EEE d MMM',
      locale,
    ).format(week.endsAt.toLocal());
    final plan = planName(l10n, entitlement.product);
    final seePlans = TtButton(
      label: l10n.subscriptionSeePlans,
      wrapLabel: true,
      onPressed: onSeePlans,
    );

    switch (entitlement.state) {
      case PlanState.trial:
        final days = week.daysLeft(today);
        return _Card(
          icon: Symbols.hourglass_top_rounded,
          title: l10n.subscriptionFreeWeek,
          lines: [
            _Line(
              l10n.subscriptionFreeWeekLine(
                l10n.freeWeekLeftUpper(days),
                lastDay,
              ),
            ),
            TtDayBar(
              day: week.dayOf(today),
              semanticsLabel:
                  '${l10n.freeWeekDayBarLabel(week.dayOf(today))} · '
                  '${l10n.freeWeekLeftLower(days)}',
            ),
            _Line(l10n.subscriptionFreeWeekNote, small: true),
          ],
          actions: [seePlans],
        );
      case PlanState.ended:
        return _Card(
          icon: Symbols.lock_rounded,
          title: l10n.subscriptionReadOnly,
          lines: [
            _Line(l10n.subscriptionEndedLine(lastDay)),
            _Line(l10n.subscriptionEndedNote, small: true),
          ],
          actions: [seePlans],
        );
      case PlanState.active:
        return _Card(
          icon: Symbols.workspace_premium_rounded,
          title: l10n.subscriptionPlanTitle(plan),
          lines: [
            _Line(l10n.subscriptionRenews),
            _Line(l10n.subscriptionRenewsNote, small: true),
          ],
          actions: [
            TtButton(
              label: l10n.subscriptionManage,
              kind: TtButtonKind.outlined,
              icon: Symbols.open_in_new_rounded,
              wrapLabel: true,
              onPressed: onPlay,
            ),
          ],
        );
      case PlanState.cancelled:
        return _Card(
          icon: Symbols.event_busy_rounded,
          title: l10n.subscriptionWontRenewTitle(plan),
          lines: [_Line(l10n.subscriptionWontRenewLine)],
          actions: [
            TtButton(
              label: l10n.subscriptionKeepPlan,
              icon: Symbols.open_in_new_rounded,
              wrapLabel: true,
              onPressed: onPlay,
            ),
          ],
        );
      case PlanState.lapsed:
        return _Card(
          icon: Symbols.lock_rounded,
          title: l10n.subscriptionLapsedTitle,
          lines: [_Line(l10n.subscriptionLapsedLine)],
          actions: [
            seePlans,
            TtButton(
              label: l10n.subscriptionFix,
              kind: TtButtonKind.outlined,
              icon: Symbols.open_in_new_rounded,
              wrapLabel: true,
              onPressed: onPlay,
            ),
          ],
        );
      case PlanState.pending:
        return _Card(
          icon: Symbols.hourglass_top_rounded,
          title: l10n.subscriptionPendingTitle,
          lines: [
            _Line(
              l10n.subscriptionPendingLine(
                entitlement.product?.name ?? PlanProduct.monthly.name,
              ),
            ),
          ],
          actions: const [],
        );
    }
  }
}

/// One line of text in a card: `bodyMedium` in `onSurfaceVariant` (`.v`), or
/// `bodySmall` for a note (`.t-bs`).
class _Line extends StatelessWidget {
  const _Line(this.text, {this.small = false});

  final String text;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final text = context.tt.text.material;
    return Text(
      this.text,
      style: (small ? text.bodySmall! : text.bodyMedium!).copyWith(
        color: context.scheme.onSurfaceVariant,
      ),
    );
  }
}

/// The card's frame: `.pl-card` (margin 4 / 16 / 12, padding 16, radius 16,
/// `surfaceContainer`, gap 8), a title row with a filled `primary` icon, the
/// [lines], and the [actions] side by side while they fit, and under each
/// other when they do not.
class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.title,
    required this.lines,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final List<Widget> lines;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final scheme = context.scheme;
    return Container(
      margin: EdgeInsets.fromLTRB(
        tt.spacing.gutter,
        TtMetrics.subscriptionCardMarginTop,
        tt.spacing.gutter,
        TtMetrics.subscriptionCardMarginBottom,
      ),
      padding: EdgeInsets.all(tt.spacing.m),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(tt.radii.l),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: tt.spacing.xs,
        children: [
          Row(
            spacing: TtMetrics.subscriptionCardIconGap,
            children: [
              ExcludeSemantics(
                child: Icon(
                  icon,
                  fill: 1,
                  size: TtMetrics.subscriptionCardIconSize,
                  color: scheme.primary,
                ),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: tt.text.material.titleMedium),
                ),
              ),
            ],
          ),
          ...lines,
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(
                top: TtMetrics.subscriptionCardActionsMarginTop,
              ),
              child: Wrap(
                spacing: TtMetrics.subscriptionCardActionsGap,
                runSpacing: TtMetrics.subscriptionCardActionsGap,
                children: actions,
              ),
            ),
        ],
      ),
    );
  }
}
