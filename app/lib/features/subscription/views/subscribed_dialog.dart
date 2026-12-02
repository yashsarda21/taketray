import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/plan_prices.dart';
import 'package:taketray/features/subscription/view_models/plans_controller.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// The plan's name: "Yearly" or "Monthly".
String planName(AppLocalizations l10n, PlanProduct product) =>
    switch (product) {
      PlanProduct.yearly => l10n.plansYearly,
      PlanProduct.monthly => l10n.plansMonthly,
    };

/// The full terms of [price], as Play's disclosure rule asks (price, period,
/// what it changes to): "{price} for your first year, then {regular} a
/// year", or without the offer "{price} a year". Plans' fine print and the
/// success dialog both say it, with Play's amounts in [locale].
String planTerms(AppLocalizations l10n, PlanPrice price, String locale) {
  final now = formatMoney(price.price, locale);
  final regular = price.regular;
  if (price.offerId != null && regular != null) {
    final then = formatMoney(regular, locale);
    return switch (price.product) {
      PlanProduct.yearly => l10n.plansTermsYearlyOffer(now, then),
      PlanProduct.monthly => l10n.plansTermsMonthlyOffer(
        now,
        price.offerCycles,
        then,
      ),
    };
  }
  return switch (price.product) {
    PlanProduct.yearly => l10n.plansTermsYear(now),
    PlanProduct.monthly => l10n.plansTermsMonth(now),
  };
}

/// "You're subscribed" (hub 45, D-234): a `check_circle` dialog with the
/// plan, the terms of the price that was passed to Play (Play's purchase
/// does not say which offer applied, R15-11), the next payment's date
/// (`d MMM y`, the purchase time plus the first period, R15-21), the
/// thanks, and **Done**. It completes when the dialog is closed.
Future<void> showSubscribedDialog(
  BuildContext context,
  Subscribed outcome,
) async {
  final l10n = AppLocalizations.of(context);
  final locale = Localizations.localeOf(context).toString();
  final scheme = context.scheme;
  final text = context.tt.text.material;
  await showTtDialog<void>(
    context,
    icon: Symbols.check_circle_rounded,
    title: l10n.subscribedTitle,
    body: l10n.subscribedBody(
      planName(l10n, outcome.product),
      planTerms(l10n, outcome.price, locale),
      DateFormat('d MMM y', locale).format(outcome.nextPaymentOn),
    ),
    content: Text(
      l10n.subscribedThanks,
      style: text.bodyMedium!.copyWith(color: scheme.onSurfaceVariant),
    ),
    actions: [TtDialogAction<void>(null, l10n.subscribedDone)],
  );
}
