// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'plans_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Google Play's prices for this person (R15-8 to R15-10): one [PlanPrice]
/// for each product with a usable base plan. Plans reads it, and so do the
/// free-week sheet and the Reels banner (Task 12). It throws
/// [PricesUnavailable] when Play does not answer ok, or answers with no
/// usable product. It is not retried by itself: Plans has Try again.

@ProviderFor(planPrices)
final planPricesProvider = PlanPricesProvider._();

/// Google Play's prices for this person (R15-8 to R15-10): one [PlanPrice]
/// for each product with a usable base plan. Plans reads it, and so do the
/// free-week sheet and the Reels banner (Task 12). It throws
/// [PricesUnavailable] when Play does not answer ok, or answers with no
/// usable product. It is not retried by itself: Plans has Try again.

final class PlanPricesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<PlanProduct, PlanPrice>>,
          Map<PlanProduct, PlanPrice>,
          FutureOr<Map<PlanProduct, PlanPrice>>
        >
    with
        $FutureModifier<Map<PlanProduct, PlanPrice>>,
        $FutureProvider<Map<PlanProduct, PlanPrice>> {
  /// Google Play's prices for this person (R15-8 to R15-10): one [PlanPrice]
  /// for each product with a usable base plan. Plans reads it, and so do the
  /// free-week sheet and the Reels banner (Task 12). It throws
  /// [PricesUnavailable] when Play does not answer ok, or answers with no
  /// usable product. It is not retried by itself: Plans has Try again.
  PlanPricesProvider._()
    : super(
        from: null,
        argument: null,
        retry: noRetry,
        name: r'planPricesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$planPricesHash();

  @$internal
  @override
  $FutureProviderElement<Map<PlanProduct, PlanPrice>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<PlanProduct, PlanPrice>> create(Ref ref) {
    return planPrices(ref);
  }
}

String _$planPricesHash() => r'543f7862707eab535d26a06e293c3c92881590c9';

/// Plans' prices, pick and buying (D-234, hub 41).
///
/// - **Prices** come from [planPricesProvider]: loading, then ready, or the
///   error phase. [retry] asks Play again.
/// - **The pick** is yearly, or monthly when Play has only monthly; [pick]
///   changes it only while ready.
/// - **One buy at a time:** [subscribe] starts only from ready, and moves to
///   buying before it waits, so a second tap does nothing.
/// - **The answer goes to the entitlement, not the screen** (R15-11, Review
///   Focus 5): [subscribe] hands Play's answer to the keep-alive
///   [EntitlementController] before it returns. Plans may be closed while
///   Play's sheet is open; this controller is then gone, but the purchase
///   still unlocks.

@ProviderFor(PlansController)
final plansControllerProvider = PlansControllerProvider._();

/// Plans' prices, pick and buying (D-234, hub 41).
///
/// - **Prices** come from [planPricesProvider]: loading, then ready, or the
///   error phase. [retry] asks Play again.
/// - **The pick** is yearly, or monthly when Play has only monthly; [pick]
///   changes it only while ready.
/// - **One buy at a time:** [subscribe] starts only from ready, and moves to
///   buying before it waits, so a second tap does nothing.
/// - **The answer goes to the entitlement, not the screen** (R15-11, Review
///   Focus 5): [subscribe] hands Play's answer to the keep-alive
///   [EntitlementController] before it returns. Plans may be closed while
///   Play's sheet is open; this controller is then gone, but the purchase
///   still unlocks.
final class PlansControllerProvider
    extends $NotifierProvider<PlansController, PlansState> {
  /// Plans' prices, pick and buying (D-234, hub 41).
  ///
  /// - **Prices** come from [planPricesProvider]: loading, then ready, or the
  ///   error phase. [retry] asks Play again.
  /// - **The pick** is yearly, or monthly when Play has only monthly; [pick]
  ///   changes it only while ready.
  /// - **One buy at a time:** [subscribe] starts only from ready, and moves to
  ///   buying before it waits, so a second tap does nothing.
  /// - **The answer goes to the entitlement, not the screen** (R15-11, Review
  ///   Focus 5): [subscribe] hands Play's answer to the keep-alive
  ///   [EntitlementController] before it returns. Plans may be closed while
  ///   Play's sheet is open; this controller is then gone, but the purchase
  ///   still unlocks.
  PlansControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'plansControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$plansControllerHash();

  @$internal
  @override
  PlansController create() => PlansController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PlansState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PlansState>(value),
    );
  }
}

String _$plansControllerHash() => r'c84eeac85517169491bb5cd8df476af4f0f1d7a5';

/// Plans' prices, pick and buying (D-234, hub 41).
///
/// - **Prices** come from [planPricesProvider]: loading, then ready, or the
///   error phase. [retry] asks Play again.
/// - **The pick** is yearly, or monthly when Play has only monthly; [pick]
///   changes it only while ready.
/// - **One buy at a time:** [subscribe] starts only from ready, and moves to
///   buying before it waits, so a second tap does nothing.
/// - **The answer goes to the entitlement, not the screen** (R15-11, Review
///   Focus 5): [subscribe] hands Play's answer to the keep-alive
///   [EntitlementController] before it returns. Plans may be closed while
///   Play's sheet is open; this controller is then gone, but the purchase
///   still unlocks.

abstract class _$PlansController extends $Notifier<PlansState> {
  PlansState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PlansState, PlansState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PlansState, PlansState>,
              PlansState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
