import 'package:flutter/widgets.dart';
import 'package:taketray/features/subscription/views/legal_page.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';

/// The Terms page (`Routes.terms`, D-233): the free week, the plans and their
/// prices, renewal, cancelling, what happens without a plan, that nothing is
/// deleted, and who takes the payments. Opened from Plans and from Settings ›
/// Subscription; read-only.
///
/// Every claim that code makes true is pinned to that code by
/// `legal_claims_test`: the 7 days to `freeWeekLength`, and "prices are set in
/// Google Play" to there being no price in `lib/` or the strings.
class TermsScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return LegalPage(
      title: l10n.termsTitle,
      sections: [
        (heading: l10n.termsFreeWeekTitle, body: l10n.termsFreeWeekBody),
        (heading: l10n.termsPlansTitle, body: l10n.termsPlansBody),
        (heading: l10n.termsRenewTitle, body: l10n.termsRenewBody),
        (heading: l10n.termsCancelTitle, body: l10n.termsCancelBody),
        (heading: l10n.termsReadOnlyTitle, body: l10n.termsReadOnlyBody),
        (
          heading: l10n.termsNothingDeletedTitle,
          body: l10n.termsNothingDeletedBody,
        ),
        (heading: l10n.termsPaymentsTitle, body: l10n.termsPaymentsBody),
      ],
    );
  }
}
