import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:taketray/features/shell/views/root_messenger.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/platform/billing_bridge.dart';
import 'package:taketray_ui/taketray_ui.dart';

// Statuses and counts only (D-10).
final Logger _log = Logger('restore');

/// The restores running, by the entitlement controller they report to (one
/// per app, or per test container).
final Expando<bool> _running = Expando<bool>('restore running');

/// Restore purchase (hub 45, D-234), from Plans and from Settings ›
/// Subscription (Task 11): the snack "Checking Google Play…", then Play is
/// asked for this account's purchases and the answer goes to the
/// entitlement (`apply`, as a buy's does). Then:
///
/// - a purchased one (active or cancelled): the snack "Your subscription is
///   active";
/// - only a pending one: "Google Play is still confirming your payment";
/// - Play not reached: "Couldn't reach Google Play. Try again.";
/// - none: the "No subscription found" dialog with **OK** (only while
///   [context] is still on screen).
///
/// Once at a time however fast the taps: a tap while one runs does nothing.
/// The snacks are on the app's root messenger, so they outlive the screen.
Future<void> restorePurchase(BuildContext context, WidgetRef ref) async {
  final entitlement = ref.read(entitlementControllerProvider.notifier);
  if (_running[entitlement] ?? false) {
    _log.info('Restore: one is running');
    return;
  }
  _running[entitlement] = true;
  try {
    final l10n = AppLocalizations.of(context);
    final messenger = rootMessengerOf(context);
    final bridge = ref.read(billingBridgeProvider);
    showTtSnackOn(messenger, message: l10n.restoreChecking);
    PlayPurchases answer;
    try {
      answer = await bridge.purchases();
    } on Object catch (error) {
      _log.warning('Restore: asking Play failed: ${error.runtimeType}');
      answer = const PlayPurchases(status: BillingStatus.error, purchases: []);
    }
    await entitlement.apply(answer);
    final waiting = answer.purchases.where((p) => p.pending).length;
    _log.info(
      'Restore: Play answered ${answer.status.name}, '
      '${answer.purchases.length} purchases, $waiting pending',
    );
    if (answer.status != BillingStatus.ok) {
      showTtSnackOn(messenger, message: l10n.restoreFailed);
    } else if (answer.purchases.any((p) => !p.pending)) {
      showTtSnackOn(
        messenger,
        message: l10n.restoreActive,
        icon: Symbols.check_circle_rounded,
      );
    } else if (waiting > 0) {
      showTtSnackOn(messenger, message: l10n.restorePending);
    } else {
      messenger.hideCurrentSnackBar();
      if (context.mounted) {
        await showTtDialog<void>(
          context,
          icon: Symbols.search_off_rounded,
          title: l10n.restoreNoneTitle,
          body: l10n.restoreNoneBody,
          actions: [TtDialogAction<void>(null, l10n.restoreOk)],
        );
      }
    }
  } finally {
    _running[entitlement] = null;
  }
}
