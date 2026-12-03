import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/settings/views/settings_rows/switch_row.dart';
import 'package:taketray/features/subscription/debug/debug_billing_switches.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';
import 'package:taketray_ui/taketray_ui.dart';

// Names the step and an error's type only, never a value (D-10).
final Logger _log = Logger('debugBilling');

/// TakeTray Dev's "Fake Google Play" group, last in Settings (R15-12, D-231).
///
/// **Debug builds only:** Settings builds it under `if (kDebugMode)`, and
/// `tool/check_release_permissions` fails if `Fake Google Play` or
/// `test_billing` is in the release `libapp.so`. Its text is plain Dart, not
/// `app_en.arb`: debug-only, never translated, never shipped.
///
/// It draws nothing until the debug channel (`DebugBillingSwitches.state`)
/// answers. `kDebugMode` is also true under `flutter test`, and a test that
/// mocks no channel, or a build without one, must see Settings as it was
/// (F5): the call's failure is logged by type and leaves the group empty.
///
/// Each row applies at once and then asks Play again
/// (`EntitlementController.check`, F20), so the app shows the new state
/// without a restart. A switch that fails changes nothing and asks nothing.
///
/// - **Purchase** (none, monthly, yearly), **Pending**, **Renews**, **Launch
///   offer** (both, yearly only, none), **Google Play reachable**, **Next
///   Subscribe** (success, cancel, error, pending, already owned) and
///   **Complete the pending payment** drive the fake Google Play;
/// - **Free week** moves the week's dates (start again now, ends tomorrow,
///   ended) and **Show the free-week sheet and Plans-once again** clears the
///   two once-only flags; both write the phone state, not the fake;
/// - **Reset** puts the fake back to its defaults.
class DebugBillingGroup extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<DebugBillingGroup> createState() => _DebugBillingGroupState();
}

class _DebugBillingGroupState extends ConsumerState<DebugBillingGroup> {
  static const DebugBillingSwitches _switches = DebugBillingSwitches();

  /// What the fake held at the last read; null until the channel answers.
  Map<String, Object?>? _state;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Future<void> _reload() async {
    try {
      final state = await _switches.state();
      if (mounted) setState(() => _state = state);
    } on Object catch (error) {
      _log.info('The debug channel did not answer: ${error.runtimeType}');
    }
  }

  /// Runs [change]; when it worked, shows the fake's state and checks the
  /// entitlement again. When it failed nothing else happens.
  Future<void> _apply(String what, Future<void> Function() change) async {
    try {
      await change();
    } on Object catch (error) {
      _log.warning('$what failed: ${error.runtimeType}');
      return;
    }
    await _reload();
    if (!mounted) return;
    await ref.read(entitlementControllerProvider.notifier).check();
  }

  void _freeWeek(Duration startedAgo) {
    final now = ref.read(clockProvider).now();
    unawaited(
      _apply(
        'Setting the free week',
        () => ref
            .read(phoneStateRepositoryProvider)
            .debugSetFreeWeek(now.subtract(startedAgo), now: now),
      ),
    );
  }

  bool _flag(String key, {required bool otherwise}) {
    final value = _state?[key];
    return value is bool ? value : otherwise;
  }

  String _text(String key) {
    final value = _state?[key];
    return value is String ? value : 'unknown';
  }

  /// "Now: already owned" for `already_owned`.
  String _now(String wire) => 'Now: ${wire.replaceAll('_', ' ')}';

  /// How the two offer flags read as one choice.
  String _offers() {
    final monthly = _flag('monthlyOffer', otherwise: true);
    final yearly = _flag('yearlyOffer', otherwise: true);
    if (monthly && yearly) return 'both';
    if (yearly) return 'yearly only';
    if (monthly) return 'monthly only';
    return 'none';
  }

  Widget _menuRow<T>({
    required IconData icon,
    required String title,
    required String subtitle,
    required List<(T, String)> choices,
    required String current,
    required ValueChanged<T> onSelected,
  }) {
    return TtMenuButton<T>(
      items: [
        for (final (value, label) in choices)
          TtMenuItem<T>(value, label, checked: label.toLowerCase() == current),
      ],
      onSelected: onSelected,
      builder: (context, open) => TtListRow(
        leading: TtRowIcon(icon: icon, boxed: false),
        title: title,
        subtitle: subtitle,
        onTap: open,
        stackTrailingAtLargeText: true,
      ),
    );
  }

  Widget _actionRow({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) => TtListRow(
    leading: TtRowIcon(icon: icon, boxed: false),
    title: title,
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    if (_state == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TtGroupLabel('Fake Google Play · TakeTray Dev only'),
        TtGroupedRows(
          children: [
            _menuRow<String>(
              icon: Symbols.sell_rounded,
              title: 'Purchase',
              subtitle: _now(_text('owned')),
              current: _text('owned'),
              choices: const [
                ('none', 'None'),
                ('monthly', 'Monthly'),
                ('yearly', 'Yearly'),
              ],
              onSelected: (owned) => unawaited(
                _apply(
                  'Setting the purchase',
                  () => _switches.set(owned: owned),
                ),
              ),
            ),
            SettingsSwitchRow(
              icon: Symbols.hourglass_top_rounded,
              title: 'Pending',
              subtitle: 'A payment Google Play is still waiting for',
              value: _flag('pending', otherwise: false),
              semanticLabel: 'Pending payment',
              onChanged: (on) => unawaited(
                _apply('Setting pending', () => _switches.set(pending: on)),
              ),
            ),
            SettingsSwitchRow(
              icon: Symbols.repeat_rounded,
              title: 'Renews',
              subtitle: 'Off is a cancelled plan that has not run out',
              value: _flag('autoRenewing', otherwise: true),
              semanticLabel: 'Renews automatically',
              onChanged: (on) => unawaited(
                _apply('Setting renews', () => _switches.set(autoRenewing: on)),
              ),
            ),
            _menuRow<(bool, bool)>(
              icon: Symbols.tips_and_updates_rounded,
              title: 'Launch offer',
              subtitle: _now(_offers()),
              current: _offers(),
              choices: const [
                ((true, true), 'Both'),
                ((false, true), 'Yearly only'),
                ((false, false), 'None'),
              ],
              onSelected: (offers) => unawaited(
                _apply(
                  'Setting the launch offer',
                  () => _switches.set(
                    monthlyOffer: offers.$1,
                    yearlyOffer: offers.$2,
                  ),
                ),
              ),
            ),
            SettingsSwitchRow(
              icon: Symbols.link_off_rounded,
              title: 'Google Play reachable',
              subtitle: 'Off: every call answers billing unavailable',
              value: _flag('reachable', otherwise: true),
              semanticLabel: 'Google Play reachable',
              onChanged: (on) => unawaited(
                _apply('Setting reachable', () => _switches.set(reachable: on)),
              ),
            ),
            _menuRow<String>(
              icon: Symbols.touch_app_rounded,
              title: 'Next Subscribe',
              subtitle: _now(_text('nextBuy')),
              current: _text('nextBuy').replaceAll('_', ' '),
              choices: const [
                ('success', 'Success'),
                ('cancel', 'Cancel'),
                ('error', 'Error'),
                ('pending', 'Pending'),
                ('already_owned', 'Already owned'),
              ],
              onSelected: (next) => unawaited(
                _apply(
                  'Setting the next Subscribe',
                  () => _switches.set(nextBuy: next),
                ),
              ),
            ),
            _actionRow(
              icon: Symbols.task_alt_rounded,
              title: 'Complete the pending payment',
              onTap: () => unawaited(
                _apply('Completing the payment', _switches.completePending),
              ),
            ),
            _menuRow<Duration>(
              icon: Symbols.today_rounded,
              title: 'Free week',
              subtitle: 'Moves the week, not the fake',
              current: '',
              choices: const [
                (Duration.zero, 'Start again now'),
                (debugEndsTomorrowAgo, 'Ends tomorrow'),
                (debugEndedAgo, 'Ended'),
              ],
              onSelected: _freeWeek,
            ),
            _actionRow(
              icon: Symbols.history_rounded,
              title: 'Show the free-week sheet and Plans-once again',
              onTap: () => unawaited(
                _apply('Clearing the once-only moments', () async {
                  await ref
                      .read(phoneStateRepositoryProvider)
                      .debugClearMoments();
                  // The moments keep what they read: read it again (F20).
                  if (mounted) ref.invalidate(freeWeekMomentsProvider);
                }),
              ),
            ),
            _actionRow(
              icon: Symbols.settings_backup_restore_rounded,
              title: 'Reset the fake Google Play',
              onTap: () =>
                  unawaited(_apply('Resetting the fake', _switches.reset)),
            ),
          ],
        ),
      ],
    );
  }
}
