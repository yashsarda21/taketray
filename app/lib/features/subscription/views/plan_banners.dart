import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/core/midnight_tick.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/plans_controller.dart';
import 'package:taketray/features/subscription/views/plan_text.dart';
import 'package:taketray/features/tagging/view_models/to_tag_controller.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The banners at the top of Reels (hub 42 and 43, D-237, `subs.js` `banner`):
///
/// - **the free week ends soon** (an `attention` banner, `hourglass_top`,
///   one button): from the local midnight before the end day until the week
///   ends, "Your free week ends tomorrow" (on the end day, "today") with
///   Monthly's price from Play. Its tap opens Plans (from `banner`);
/// - **read-only** (an `info` banner, `lock`, in a region read "Read-only"),
///   only once Google Play has answered (R15-27):
///   "Read-only" after the free week or a plan, "Payment pending" while Play
///   confirms a payment, with the text for the state and a tonal **See
///   plans** (none while pending);
/// - otherwise nothing: a subscriber never sees one.
///
/// The days follow the local day (`localDayProvider`), so the banner appears
/// at the local midnight without a restart.
class ReelsPlanBanner extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entitlement = ref.watch(entitlementControllerProvider).value;
    if (entitlement == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    if (!entitlement.unlocks) {
      // R15-27: a payer is never shown a lock, before Google Play has
      // answered included (the phone may not know their plan yet).
      if (!entitlement.confirmed) return const SizedBox.shrink();
      return _ReadOnlyBanner(
        title: entitlement.state == PlanState.pending
            ? l10n.readOnlyPendingTitle
            : l10n.readOnlyTitle,
        body: switch (entitlement.state) {
          PlanState.pending => l10n.readOnlyPendingBody,
          PlanState.lapsed => l10n.readOnlyLapsedBody,
          _ => l10n.readOnlyEndedBody,
        },
        seePlans: entitlement.state != PlanState.pending,
      );
    }
    final today =
        ref.watch(localDayProvider).value ??
        ref.watch(clockProvider).now().toLocal();
    if (entitlement.state != PlanState.trial ||
        !entitlement.freeWeek.endsSoon(today)) {
      return const SizedBox.shrink();
    }
    final locale = Localizations.localeOf(context).toString();
    final from = monthlyFrom(ref.watch(planPricesProvider), locale);
    final ends = entitlement.freeWeek.daysLeft(today) == 0
        ? 'today'
        : 'tomorrow';
    return TtBanner(
      kind: TtBannerKind.attention,
      icon: Symbols.hourglass_top_rounded,
      title: l10n.freeWeekBannerTitle(ends),
      body: from == null
          ? l10n.freeWeekBannerBodyUnknown
          : from.offer
          ? l10n.freeWeekBannerBodyOffer(from.price)
          : l10n.freeWeekBannerBody(from.price),
      onTap: () =>
          unawaited(context.push<void>(Routes.plansFrom(PlansFrom.banner))),
    );
  }
}

/// To tag's banner (hub 43): read-only with clips waiting, "{n} clips
/// waiting", that Shooting mode keeps collecting, and **See plans**. Nothing
/// when the person can tag, or when no clip waits.
class ToTagPlanBanner extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entitlement = ref.watch(entitlementControllerProvider).value;
    // Read-only and confirmed by Google Play (R15-27, as on Reels).
    if (entitlement == null || entitlement.unlocks || !entitlement.confirmed) {
      return const SizedBox.shrink();
    }
    final waiting = ref.watch(toTagControllerProvider).value?.length ?? 0;
    if (waiting == 0) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return _ReadOnlyBanner(
      title: l10n.readOnlyWaitingTitle(waiting),
      body: l10n.readOnlyWaitingBody,
      seePlans: true,
    );
  }
}

/// The read-only banner: an `info` banner with the lock, in a region read
/// "Read-only", and **See plans** (tonal, small) unless [seePlans] is false.
class _ReadOnlyBanner extends StatelessWidget {
  const _ReadOnlyBanner({
    required this.title,
    required this.body,
    required this.seePlans,
  });

  final String title;
  final String body;
  final bool seePlans;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Semantics(
      // handoff: "Read-only banner: a region labelled "Read-only"."
      container: true,
      label: l10n.readOnlyRegion,
      child: TtBanner(
        kind: TtBannerKind.info,
        icon: Symbols.lock_rounded,
        title: title,
        body: body,
        action: seePlans
            ? TtButton(
                label: l10n.readOnlySeePlans,
                kind: TtButtonKind.tonal,
                size: TtButtonSize.small,
                onPressed: () => unawaited(
                  context.push<void>(Routes.plansFrom(PlansFrom.banner)),
                ),
              )
            : null,
      ),
    );
  }
}
