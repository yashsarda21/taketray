// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'status_offers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The one [StatusOffers] of the app (of the container: the practice guide's
/// container has its own).

@ProviderFor(statusOffers)
final statusOffersProvider = StatusOffersProvider._();

/// The one [StatusOffers] of the app (of the container: the practice guide's
/// container has its own).

final class StatusOffersProvider
    extends $FunctionalProvider<StatusOffers, StatusOffers, StatusOffers>
    with $Provider<StatusOffers> {
  /// The one [StatusOffers] of the app (of the container: the practice guide's
  /// container has its own).
  StatusOffersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'statusOffersProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$statusOffersHash();

  @$internal
  @override
  $ProviderElement<StatusOffers> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  StatusOffers create(Ref ref) {
    return statusOffers(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StatusOffers value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StatusOffers>(value),
    );
  }
}

String _$statusOffersHash() => r'72292738b71c8c09068a3083cf6a300c4d2eb5f2';
