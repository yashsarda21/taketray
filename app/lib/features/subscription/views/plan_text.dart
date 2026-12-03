import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/plan_prices.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';

/// A plan's name for a person: "Yearly" or "Monthly". A plan state without a
/// product (which Play never reports) reads as Monthly.
String planName(AppLocalizations l10n, PlanProduct? product) =>
    product == PlanProduct.yearly ? l10n.plansYearly : l10n.plansMonthly;

/// Monthly's price for "keep tagging from … a month" (the free-week sheet and
/// the Reels banner, D-237): Monthly's offer price when Play has the launch
/// offer for this person (`offer`), else its regular price; null while the
/// prices load, when Play did not answer, or when Monthly has no usable base
/// plan, which the caller says without a price.
({String price, bool offer})? monthlyFrom(
  AsyncValue<Map<PlanProduct, PlanPrice>> prices,
  String locale,
) {
  final monthly = prices.value?[PlanProduct.monthly];
  if (monthly == null) return null;
  return (
    price: formatMoney(monthly.price, locale),
    offer: monthly.offerId != null,
  );
}
