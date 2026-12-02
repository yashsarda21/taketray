import 'package:flutter/widgets.dart';
import 'package:taketray/features/subscription/views/legal_page.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';

/// The Privacy page (`Routes.privacy`, D-233): everything stays on the phone,
/// no account, no internet, how payments are handled, and what TakeTray asks
/// the phone for. Opened from Plans and from Settings › Subscription;
/// read-only.
///
/// Each claim is pinned to the code that makes it true by
/// `legal_claims_test`: the manifest and the release check (no INTERNET, no
/// backup), the release permission allow-list, the pubspec's dependencies
/// (no account, ads or analytics package) and the billing bridge's messages
/// (no payment details reach Dart).
class PrivacyScreen extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return LegalPage(
      title: l10n.privacyTitle,
      sections: [
        (heading: l10n.privacyPhoneTitle, body: l10n.privacyPhoneBody),
        (heading: l10n.privacyAccountTitle, body: l10n.privacyAccountBody),
        (heading: l10n.privacyInternetTitle, body: l10n.privacyInternetBody),
        (heading: l10n.privacyPaymentsTitle, body: l10n.privacyPaymentsBody),
        (
          heading: l10n.privacyPermissionsTitle,
          body: l10n.privacyPermissionsBody,
        ),
      ],
    );
  }
}
