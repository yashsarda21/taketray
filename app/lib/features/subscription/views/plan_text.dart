import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';

/// A plan's name for a person: "Yearly" or "Monthly". A plan state without a
/// product (which Play never reports) reads as Monthly.
String planName(AppLocalizations l10n, PlanProduct? product) =>
    product == PlanProduct.yearly ? l10n.plansYearly : l10n.plansMonthly;
