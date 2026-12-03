// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_seams.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether this container is a practice run. False in the real app.

@ProviderFor(practiceMode)
final practiceModeProvider = PracticeModeProvider._();

/// Whether this container is a practice run. False in the real app.

final class PracticeModeProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether this container is a practice run. False in the real app.
  PracticeModeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceModeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceModeHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return practiceMode(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$practiceModeHash() => r'5772ec85be8ab531eb871bde66badcc793b4270c';

/// The practice reel's id ("My first reel"). Only a practice container has
/// one; asking in the real app is a mistake.

@ProviderFor(practiceReelId)
final practiceReelIdProvider = PracticeReelIdProvider._();

/// The practice reel's id ("My first reel"). Only a practice container has
/// one; asking in the real app is a mistake.

final class PracticeReelIdProvider extends $FunctionalProvider<int, int, int>
    with $Provider<int> {
  /// The practice reel's id ("My first reel"). Only a practice container has
  /// one; asking in the real app is a mistake.
  PracticeReelIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceReelIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceReelIdHash();

  @$internal
  @override
  $ProviderElement<int> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int create(Ref ref) {
    return practiceReelId(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$practiceReelIdHash() => r'6ce6d539996652a7b5ed22c7c065e9dae6016379';

/// Ends the practice run. Only a practice container has one.

@ProviderFor(practiceExit)
final practiceExitProvider = PracticeExitProvider._();

/// Ends the practice run. Only a practice container has one.

final class PracticeExitProvider
    extends $FunctionalProvider<PracticeExit, PracticeExit, PracticeExit>
    with $Provider<PracticeExit> {
  /// Ends the practice run. Only a practice container has one.
  PracticeExitProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceExitProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceExitHash();

  @$internal
  @override
  $ProviderElement<PracticeExit> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PracticeExit create(Ref ref) {
    return practiceExit(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PracticeExit value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PracticeExit>(value),
    );
  }
}

String _$practiceExitHash() => r'f71f8018327ee084c875c71a5e04c88c00bf2f84';

/// The editor sheet's seam: non-null only in a practice run, where a row goes
/// to the hand-off page instead of sending, sharing or copying (R14-5).

@ProviderFor(practiceHandOff)
final practiceHandOffProvider = PracticeHandOffProvider._();

/// The editor sheet's seam: non-null only in a practice run, where a row goes
/// to the hand-off page instead of sending, sharing or copying (R14-5).

final class PracticeHandOffProvider
    extends
        $FunctionalProvider<
          PracticeHandOff?,
          PracticeHandOff?,
          PracticeHandOff?
        >
    with $Provider<PracticeHandOff?> {
  /// The editor sheet's seam: non-null only in a practice run, where a row goes
  /// to the hand-off page instead of sending, sharing or copying (R14-5).
  PracticeHandOffProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceHandOffProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceHandOffHash();

  @$internal
  @override
  $ProviderElement<PracticeHandOff?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PracticeHandOff? create(Ref ref) {
    return practiceHandOff(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PracticeHandOff? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PracticeHandOff?>(value),
    );
  }
}

String _$practiceHandOffHash() => r'35aace66c51765245853c529561860f1f3f327bb';

/// The one [PracticeEnder] of a practice container.

@ProviderFor(practiceEnder)
final practiceEnderProvider = PracticeEnderProvider._();

/// The one [PracticeEnder] of a practice container.

final class PracticeEnderProvider
    extends $FunctionalProvider<PracticeEnder, PracticeEnder, PracticeEnder>
    with $Provider<PracticeEnder> {
  /// The one [PracticeEnder] of a practice container.
  PracticeEnderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceEnderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceEnderHash();

  @$internal
  @override
  $ProviderElement<PracticeEnder> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PracticeEnder create(Ref ref) {
    return practiceEnder(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PracticeEnder value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PracticeEnder>(value),
    );
  }
}

String _$practiceEnderHash() => r'bfe50a61f850cea504bd37eebcfbae5239b9cb75';
