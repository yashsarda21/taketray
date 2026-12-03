import 'package:riverpod_annotation/riverpod_annotation.dart' show AsyncData;
import 'package:taketray/domain/models/plan.dart';
import 'package:taketray/domain/rules/free_week.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/platform/billing_bridge.dart';

/// Friday 9 October 2026, 10:00 UTC: when a [fixedEntitlement] is worked
/// out, unless a test says otherwise.
final DateTime fixedEntitlementAt = DateTime.utc(2026, 10, 9, 10);

/// An [Entitlement] in [state], confirmed by Play, worked out at [at] (by
/// default [fixedEntitlementAt]), with a free week that started [day] - 1
/// days before [at]: day 1 by default, so a trial unlocks. A state after the
/// week (`ended`, `lapsed`) gets a week that ended a day before [at]; a plan
/// state gets [product] (monthly by default). It is [confirmed] by Play unless
/// told otherwise (Play has not answered yet).
Entitlement fixedEntitlement(
  PlanState state, {
  DateTime? at,
  int day = 1,
  PlanProduct? product,
  bool confirmed = true,
}) {
  final now = at ?? fixedEntitlementAt;
  final over = state == PlanState.ended || state == PlanState.lapsed;
  final start = over
      ? now.subtract(freeWeekLength + const Duration(days: 1))
      : now.subtract(Duration(days: day - 1));
  final hasPlan =
      state == PlanState.active ||
      state == PlanState.cancelled ||
      state == PlanState.pending;
  return Entitlement(
    state: state,
    product: hasPlan ? (product ?? PlanProduct.monthly) : null,
    freeWeek: FreeWeek(start.toUtc()),
    seenAt: now.toUtc(),
    confirmed: confirmed,
  );
}

/// The entitlement controller of a test that does not run the real one
/// (F10): it builds the entitlement it is given (a day-1 trial, unlocked,
/// by default), arms no timer, never asks Play and never writes; `check`
/// and `apply` do nothing. `pumpScreen` puts one in every container unless
/// told otherwise.
class FixedEntitlement extends EntitlementController {
  FixedEntitlement([Entitlement? entitlement])
    : _entitlement = entitlement ?? fixedEntitlement(PlanState.trial);

  final Entitlement _entitlement;

  @override
  Future<Entitlement> build() async => _entitlement;

  /// What the person has from now on, as the end-of-week timer or an answer
  /// of Play would make it (a test of the week ending mid-action).
  void become(Entitlement entitlement) => state = AsyncData(entitlement);

  @override
  Future<void> check() async {}

  @override
  Future<void> apply(PlayPurchases answer) async {}

  @override
  Stream<void> get pendingCompleted => const Stream.empty();
}
