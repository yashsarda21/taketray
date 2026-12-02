import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/plan_prices.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/plans_controller.dart';
import 'package:taketray/features/subscription/views/restore_purchase.dart';
import 'package:taketray/features/subscription/views/subscribed_dialog.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

// Where Plans came from (D-10: no price, ever).
final Logger _log = Logger('plans');

/// Plans (hub 41, D-234; `subs.js` `RH.routes.plans`): one screen for every
/// way in ([from], logged only).
///
/// **Order:** Close (✕) at the top left; the title and its line; the error,
/// buy-failed or pending notice; "Choose a plan" with the Launch offer tag;
/// the plan cards (yearly, then monthly); "Your subscription includes" with
/// its four lines and the "Always free" note; Restore purchase · Terms ·
/// Privacy; and the bottom bar ("Cancel anytime", Subscribe, the full terms,
/// and Continue read-only after the week only). The cards are above the fold
/// at 360 × 800. From text 1.5× the bar scrolls with the page.
///
/// **Title:** "Your plan has ended" when lapsed, "Your free week has ended"
/// once the week is over (ended, or pending after it), otherwise "Keep
/// sorting after your free week" with the week's last day.
///
/// **Prices** are Play's only (R15-8): skeleton cards while they load; on an
/// error the warning banner with Try again, and no plans. A payment pending
/// (from the entitlement) shows the callout, and Subscribe is off.
///
/// **Subscribe** (`PlansController.subscribe`): "Opening Google Play…" with
/// the spinner while Play's sheet is open; then the success dialog
/// (**Done** closes it and Plans), nothing (cancelled), the "Couldn't
/// finish" banner, the pending callout, or, when Play says the plan is
/// already owned and shows it, Plans closes with "Your subscription is
/// active" (R15-22).
///
/// **Close and Back** pop when something is under Plans, else go to Reels.
/// They work while Play's sheet is open; Play's late answer still reaches the
/// entitlement, because the controller hands it over, not this screen.
class PlansScreen extends ConsumerStatefulWidget {
  const new({required this.from, super.key});

  /// Where Plans was opened from.
  final PlansFrom from;

  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  @override
  void initState() {
    super.initState();
    _log.info('Plans opened from ${widget.from.name}');
  }

  /// Back where the person was: the screen under Plans, or Reels when
  /// nothing is under it.
  void _close() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.reels);
    }
  }

  Future<void> _subscribe() async {
    final l10n = AppLocalizations.of(context);
    final messenger = rootMessengerOf(context);
    final outcome = await ref
        .read(plansControllerProvider.notifier)
        .subscribe();
    // Closed while Play's sheet was open: the entitlement already has the
    // answer, and nothing is shown.
    if (!mounted) return;
    switch (outcome) {
      case Subscribed():
        await showSubscribedDialog(context, outcome);
        _close();
      case AlreadyActive():
        _close();
        showTtSnackOn(
          messenger,
          message: l10n.restoreActive,
          icon: Symbols.check_circle_rounded,
        );
      case Cancelled():
      case Failed():
      case Pending():
      case NotStarted():
        // The banner and the callout follow the state.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final plans = ref.watch(plansControllerProvider);
    final entitlement = ref.watch(entitlementControllerProvider).value;
    final pending = entitlement?.state == PlanState.pending;
    final weekOver = entitlement?.weekOver ?? false;
    final locale = Localizations.localeOf(context).toString();
    final scrollsBar =
        MediaQuery.textScalerOf(context).scale(1) >=
        TtMetrics.plansFootScrollsTextScale;

    final body = <Widget>[
      _Hero(entitlement: entitlement, locale: locale),
      if (plans.phase == PlansPhase.error)
        TtBanner(
          kind: TtBannerKind.warning,
          icon: Symbols.wifi_off_rounded,
          iconFilled: false,
          title: l10n.plansErrorTitle,
          body: l10n.plansErrorBody,
          action: TtButton(
            label: l10n.plansTryAgain,
            kind: TtButtonKind.text,
            onPressed: () =>
                unawaited(ref.read(plansControllerProvider.notifier).retry()),
          ),
        ),
      if (plans.buyFailed)
        TtBanner(
          kind: TtBannerKind.warning,
          icon: Symbols.error_rounded,
          title: l10n.plansBuyFailedTitle,
          body: l10n.plansBuyFailedBody,
        ),
      if (pending)
        Padding(
          padding: EdgeInsets.fromLTRB(
            tt.spacing.gutter,
            TtMetrics.bannerMarginTop,
            tt.spacing.gutter,
            tt.spacing.xs,
          ),
          child: TtCallout(
            icon: Symbols.hourglass_top_rounded,
            title: l10n.plansPendingTitle,
            body: l10n.plansPendingBody,
          ),
        ),
      _Choose(plans: plans, locale: locale),
      const _Includes(),
      _Links(onRestore: () => unawaited(restorePurchase(context, ref))),
    ];
    final foot = _Foot(
      plans: plans,
      pending: pending,
      weekOver: weekOver,
      locale: locale,
      onSubscribe: () => unawaited(_subscribe()),
      onReadOnly: _close,
    );

    return PopScope(
      // With nothing under Plans, Back goes to Reels instead of leaving the
      // app.
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: TtAppBar(
          title: '',
          leading: TtIconButton(
            icon: Symbols.close_rounded,
            semanticLabel: l10n.plansClose,
            style: TtIconButtonStyle.circle,
            onPressed: _close,
          ),
        ),
        body: scrollsBar
            ? SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...body, foot],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: body,
                      ),
                    ),
                  ),
                  foot,
                ],
              ),
      ),
    );
  }
}

/// The title and its line (`.pl-hero`).
class _Hero extends StatelessWidget {
  const _Hero({required this.entitlement, required this.locale});

  final Entitlement? entitlement;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final scheme = context.scheme;
    final text = tt.text.material;
    final known = entitlement;
    final String title;
    final String? line;
    if (known?.state == PlanState.lapsed) {
      title = l10n.plansTitleLapsed;
      line = l10n.plansLineEnded;
    } else if (known != null && known.weekOver) {
      title = l10n.plansTitleEnded;
      line = l10n.plansLineEnded;
    } else {
      title = l10n.plansTitleTrial;
      line = known == null
          ? null
          : l10n.plansLineTrial(
              DateFormat(
                'EEE d MMM',
                locale,
              ).format(known.freeWeek.endsAt.toLocal()),
            );
    }
    // proto.css: .pl-hero { gap: 6px; padding: 0 16px 4px }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tt.spacing.gutter,
        tt.spacing.none,
        tt.spacing.gutter,
        TtMetrics.plansHeroPaddingBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: TtMetrics.plansHeroGap,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: text.headlineSmall!.copyWith(color: scheme.onSurface),
            ),
          ),
          if (line != null)
            Text(
              line,
              style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

/// One Plans section (`.pl-sec`): a [heading] (with an optional [trailing]
/// beside it) over [children].
class _Section extends StatelessWidget {
  const _Section({
    required this.heading,
    required this.children,
    this.trailing,
  });

  final String heading;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tt = context.tt;
    final heading = Semantics(
      header: true,
      child: Text(
        this.heading,
        style: tt.text.material.titleSmall!.copyWith(
          color: context.scheme.onSurfaceVariant,
        ),
      ),
    );
    final trailing = this.trailing;
    // proto.css: .pl-sec { padding: 12px 16px 4px; gap: 10px }; .pl-hrow
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tt.spacing.gutter,
        TtMetrics.plansSectionPaddingTop,
        tt.spacing.gutter,
        TtMetrics.plansSectionPaddingBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: TtMetrics.plansSectionGap,
        children: [
          if (trailing == null)
            heading
          else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: TtMetrics.plansHeadingRowGap,
              runSpacing: TtMetrics.plansHeadingRowGap,
              children: [heading, trailing],
            ),
          ...children,
        ],
      ),
    );
  }
}

/// "Choose a plan", the Launch offer tag and the plan cards.
class _Choose extends ConsumerWidget {
  const _Choose({required this.plans, required this.locale});

  final PlansState plans;
  final String locale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final prices = plans.prices;
    final shown =
        plans.phase == PlansPhase.ready || plans.phase == PlansPhase.buying;
    // R15-10: the tag shows when any card has its offer.
    final offer = shown && prices.values.any((p) => p.offerId != null);
    final controller = ref.read(plansControllerProvider.notifier);
    return _Section(
      heading: l10n.plansChoose,
      trailing: offer
          ? TtTagPill(l10n.plansLaunchOffer, icon: Symbols.sell_rounded)
          : null,
      children: [
        TtPlanGroup(
          label: l10n.plansChoose,
          busy: plans.phase == PlansPhase.loading,
          children: [
            if (!shown)
              for (var i = 0; i < PlanProduct.values.length; i++)
                const TtPlanCardSkeleton()
            else
              for (final product in const [
                PlanProduct.yearly,
                PlanProduct.monthly,
              ])
                if (prices[product] case final price?)
                  _card(
                    l10n,
                    price,
                    selected: plans.pick == product,
                    onTap: plans.phase == PlansPhase.ready
                        ? () => controller.pick(product)
                        : null,
                  ),
          ],
        ),
      ],
    );
  }

  Widget _card(
    AppLocalizations l10n,
    PlanPrice price, {
    required bool selected,
    required VoidCallback? onTap,
  }) {
    final yearly = price.product == PlanProduct.yearly;
    final name = planName(l10n, price.product);
    final now = formatMoney(price.price, locale);
    final regular = price.regular;
    final offer = price.offerId != null && regular != null;
    final then = regular == null ? null : formatMoney(regular, locale);
    final per = yearly
        ? (offer ? l10n.plansPerFirstYear : l10n.plansPerYear)
        : l10n.plansPerMonth;
    final sub = switch ((price.product, offer)) {
      (PlanProduct.yearly, true) => l10n.plansSubYearlyOffer(
        formatMoney(perMonth(price.price), locale),
        then!,
      ),
      (PlanProduct.monthly, true) => l10n.plansSubMonthlyOffer(
        price.offerCycles,
        then!,
      ),
      (PlanProduct.yearly, false) => l10n.plansSubYearly(
        formatMoney(perMonth(price.price), locale),
      ),
      (PlanProduct.monthly, false) => l10n.plansSubMonthly,
    };
    final best = yearly ? 'yes' : 'no';
    return TtPlanCard(
      name: name,
      badge: yearly ? l10n.plansBestValue : null,
      price: now,
      regularPrice: offer ? then : null,
      per: per,
      sub: sub,
      selected: selected,
      onTap: onTap,
      semanticsLabel: offer
          ? l10n.plansCardLabelOffer(name, best, now, per, then!, sub)
          : l10n.plansCardLabel(name, best, now, per, sub),
    );
  }
}

/// "Your subscription includes": four lines, then the "Always free" note.
class _Includes extends StatelessWidget {
  const _Includes();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final scheme = context.scheme;
    final text = tt.text.material;
    // subs.js: incl
    final lines = [
      (Symbols.sell_rounded, l10n.plansIncludeTag),
      (Symbols.movie_edit_rounded, l10n.plansIncludeSend),
      (Symbols.library_add_rounded, l10n.plansIncludeAdd),
      (Symbols.lightbulb_rounded, l10n.plansIncludeReels),
    ];
    return _Section(
      heading: l10n.plansIncludes,
      children: [
        // proto.css: .pl-incl { gap: 10px }; li { gap: 12px }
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
                      style: text.bodyMedium!.copyWith(color: scheme.onSurface),
                    ),
                  ),
                ],
              ),
          ],
        ),
        // proto.css: .pl-free { margin: 2px 0 0; padding: 10px 12px;
        // border-radius: 12px; background: surface-container; gap: 10px }
        Padding(
          padding: const EdgeInsets.only(top: TtMetrics.plansFreeMarginTop),
          child: DecoratedBox(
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
                      l10n.plansAlwaysFree,
                      style: text.bodySmall!.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Restore purchase · Terms · Privacy (`.pl-links`).
class _Links extends StatelessWidget {
  const _Links({required this.onRestore});

  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // proto.css: .pl-links { justify-content: center; gap: 0 4px;
    // padding: 8px 8px 0 }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        TtMetrics.plansLinksPadding,
        TtMetrics.plansLinksPadding,
        TtMetrics.plansLinksPadding,
        context.tt.spacing.none,
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: TtMetrics.plansLinksGap,
        children: [
          TtButton(
            label: l10n.plansRestore,
            kind: TtButtonKind.text,
            onPressed: onRestore,
          ),
          TtButton(
            label: l10n.plansTerms,
            kind: TtButtonKind.text,
            onPressed: () => unawaited(context.push<void>(Routes.terms)),
          ),
          TtButton(
            label: l10n.plansPrivacy,
            kind: TtButtonKind.text,
            onPressed: () => unawaited(context.push<void>(Routes.privacy)),
          ),
        ],
      ),
    );
  }
}

/// The bottom bar (`.pl-foot`): "Cancel anytime", Subscribe, the full terms,
/// and Continue read-only after the week.
class _Foot extends StatelessWidget {
  const _Foot({
    required this.plans,
    required this.pending,
    required this.weekOver,
    required this.locale,
    required this.onSubscribe,
    required this.onReadOnly,
  });

  final PlansState plans;
  final bool pending;
  final bool weekOver;
  final String locale;
  final VoidCallback onSubscribe;
  final VoidCallback onReadOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final scheme = context.scheme;
    final text = tt.text.material;
    final small = text.bodySmall!.copyWith(color: scheme.onSurfaceVariant);
    final price = plans.prices[plans.pick];
    final buying = plans.phase == PlansPhase.buying;
    final canBuy = plans.phase == PlansPhase.ready && !pending && price != null;
    final String label;
    if (buying) {
      label = l10n.plansOpeningPlay;
    } else if (canBuy) {
      label = l10n.plansSubscribeFor(_cta(l10n, price));
    } else {
      label = l10n.plansSubscribe;
    }
    final terms = price == null ? null : planTerms(l10n, price, locale);
    final fine = terms == null
        ? null
        : price!.offerId != null
        ? l10n.plansFineOffer(terms)
        : l10n.plansFine(terms);

    // proto.css: .pl-foot { gap: 6px; padding: 12px 16px 16px;
    // background: surface; border-top: 1px solid on-surface 9 % }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(
            color: scheme.onSurface.withValues(
              alpha: TtMetrics.plansFootHairlineOpacity,
            ),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            TtMetrics.plansFootPaddingHorizontal,
            TtMetrics.plansFootPaddingTop,
            TtMetrics.plansFootPaddingHorizontal,
            TtMetrics.plansFootPaddingBottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TtMetrics.plansFootGap,
            children: [
              // proto.css: .pl-cancel { gap: 8px; margin: 0 0 2px }
              Padding(
                padding: const EdgeInsets.only(
                  bottom: TtMetrics.plansCancelMarginBottom,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: TtMetrics.plansCancelIconGap,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Symbols.check_circle_rounded,
                        fill: 1,
                        size: TtMetrics.plansCancelIconSize,
                        color: scheme.primary,
                      ),
                    ),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: l10n.plansCancelLead,
                              style: small
                                  .merge(TtTextStyles.weight(FontWeight.w700))
                                  .copyWith(color: scheme.onSurface),
                            ),
                            TextSpan(text: ' ${l10n.plansCancelRest}'),
                          ],
                        ),
                        style: small,
                      ),
                    ),
                  ],
                ),
              ),
              TtButton(
                label: label,
                size: TtButtonSize.large,
                expand: true,
                busy: buying,
                busyLabel: l10n.plansOpeningPlayLabel,
                // It states what is bought: never cut short.
                wrapLabel: true,
                onPressed: canBuy ? onSubscribe : null,
              ),
              if (fine != null)
                Text(fine, style: small, textAlign: TextAlign.center),
              if (weekOver)
                TtButton(
                  label: l10n.plansContinueReadOnly,
                  kind: TtButtonKind.text,
                  expand: true,
                  onPressed: onReadOnly,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// What Subscribe buys: "{price} for the first year", "{price} a month"
  /// or "{price} a year".
  String _cta(AppLocalizations l10n, PlanPrice price) {
    final now = formatMoney(price.price, locale);
    return switch (price.product) {
      PlanProduct.yearly when price.offerId != null => l10n.plansCtaYearlyOffer(
        now,
      ),
      PlanProduct.yearly => l10n.plansCtaYear(now),
      PlanProduct.monthly => l10n.plansCtaMonth(now),
    };
  }
}
