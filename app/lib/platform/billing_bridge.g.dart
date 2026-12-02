// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'billing_bridge.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(billingBridge)
final billingBridgeProvider = BillingBridgeProvider._();

final class BillingBridgeProvider
    extends $FunctionalProvider<BillingBridge, BillingBridge, BillingBridge>
    with $Provider<BillingBridge> {
  BillingBridgeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'billingBridgeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$billingBridgeHash();

  @$internal
  @override
  $ProviderElement<BillingBridge> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BillingBridge create(Ref ref) {
    return billingBridge(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BillingBridge value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BillingBridge>(value),
    );
  }
}

String _$billingBridgeHash() => r'3394b09242d6de2f72e17bb19e67b2c381e31da8';
