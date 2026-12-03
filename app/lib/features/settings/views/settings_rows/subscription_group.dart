import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/core/midnight_tick.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';
import 'package:taketray/features/reels/views/open_once.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/views/plan_text.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The Subscription group, first in Settings (hub 42 and 44, D-236, `subs.js`
/// `RH.routes.settings`): one row that opens the Subscription page.
///
/// - **Title:** "TakeTray subscription" with a plan (active or cancelled),
///   otherwise "Free week and plans";
/// - **Icon:** a lock while the app is read-only, otherwise a plan badge;
/// - **Line:** "Free week · 4 days left", "Read-only · free week ended",
///   "Yearly · renews automatically", "Yearly · won't renew", "Read-only ·
///   plan ended" or "Payment pending". The days follow the local day.
///
/// Until the entitlement is known the row has no line and no lock; nor while
/// the app is read-only on what the phone remembers and Google Play has not
/// confirmed it (a person who paid elsewhere sees no lock, R15-27, as the
/// banners wait). Inside a practice run the group is not shown at all (R15-14).
class SubscriptionGroup extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SubscriptionGroup> createState() => _SubscriptionGroupState();
}

class _SubscriptionGroupState extends ConsumerState<SubscriptionGroup> {
  final OpenOnce _page = OpenOnce();

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(practiceModeProvider)) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final known = ref.watch(entitlementControllerProvider).value;
    final entitlement = known != null && !known.unlocks && !known.confirmed
        ? null
        : known;
    // Rebuilt at each local midnight, so the days left count down.
    final today =
        ref.watch(localDayProvider).value ??
        ref.watch(clockProvider).now().toLocal();
    final plan = planName(l10n, entitlement?.product);
    final hasPlan =
        entitlement?.state == PlanState.active ||
        entitlement?.state == PlanState.cancelled;
    final subtitle = switch (entitlement?.state) {
      null => null,
      PlanState.trial => l10n.subscriptionSubTrial(
        l10n.freeWeekLeftLower(entitlement!.freeWeek.daysLeft(today)),
      ),
      PlanState.ended => l10n.subscriptionSubEnded,
      PlanState.active => l10n.subscriptionSubActive(plan),
      PlanState.cancelled => l10n.subscriptionSubCancelled(plan),
      PlanState.lapsed => l10n.subscriptionSubLapsed,
      PlanState.pending => l10n.subscriptionSubPending,
    };
    final locked = entitlement != null && !entitlement.unlocks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TtGroupLabel(l10n.settingsGroupSubscription),
        TtGroupedRows(
          children: [
            TtListRow(
              leading: TtRowIcon(
                icon: locked
                    ? Symbols.lock_rounded
                    : Symbols.workspace_premium_rounded,
                boxed: false,
              ),
              title: hasPlan
                  ? l10n.subscriptionRowPlan
                  : l10n.subscriptionRowFree,
              subtitle: subtitle,
              trailing: const Icon(Symbols.chevron_right_rounded),
              onTap: () =>
                  _page.open(() => context.push<void>(Routes.subscription)),
            ),
          ],
        ),
      ],
    );
  }
}
