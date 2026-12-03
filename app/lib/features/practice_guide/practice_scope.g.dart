// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_scope.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The app's cache folder, `getApplicationCacheDirectory()`: a run's sample
/// copies and its thumbnails go to `<cache>/practice/` in it, and the app's
/// start sweeps a leftover one (R14-18). Tests point it at a temp folder
/// through the path provider's channel. A failed read is not retried (it is
/// the phone's fixed folder): the sweep logs it, and a run does not start.

@ProviderFor(practiceCacheDir)
final practiceCacheDirProvider = PracticeCacheDirProvider._();

/// The app's cache folder, `getApplicationCacheDirectory()`: a run's sample
/// copies and its thumbnails go to `<cache>/practice/` in it, and the app's
/// start sweeps a leftover one (R14-18). Tests point it at a temp folder
/// through the path provider's channel. A failed read is not retried (it is
/// the phone's fixed folder): the sweep logs it, and a run does not start.

final class PracticeCacheDirProvider
    extends
        $FunctionalProvider<
          AsyncValue<Directory>,
          Directory,
          FutureOr<Directory>
        >
    with $FutureModifier<Directory>, $FutureProvider<Directory> {
  /// The app's cache folder, `getApplicationCacheDirectory()`: a run's sample
  /// copies and its thumbnails go to `<cache>/practice/` in it, and the app's
  /// start sweeps a leftover one (R14-18). Tests point it at a temp folder
  /// through the path provider's channel. A failed read is not retried (it is
  /// the phone's fixed folder): the sweep logs it, and a run does not start.
  PracticeCacheDirProvider._()
    : super(
        from: null,
        argument: null,
        retry: noRetry,
        name: r'practiceCacheDirProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceCacheDirHash();

  @$internal
  @override
  $FutureProviderElement<Directory> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Directory> create(Ref ref) {
    return practiceCacheDir(ref);
  }
}

String _$practiceCacheDirHash() => r'56f75aaf0dc2c40803c35e977c193a4d0c2fb7a5';

/// Where the sample clips and posters are read from: the app's own assets.
/// A test gives a bundle that fails, to see a run that cannot start.

@ProviderFor(practiceAssetBundle)
final practiceAssetBundleProvider = PracticeAssetBundleProvider._();

/// Where the sample clips and posters are read from: the app's own assets.
/// A test gives a bundle that fails, to see a run that cannot start.

final class PracticeAssetBundleProvider
    extends $FunctionalProvider<AssetBundle, AssetBundle, AssetBundle>
    with $Provider<AssetBundle> {
  /// Where the sample clips and posters are read from: the app's own assets.
  /// A test gives a bundle that fails, to see a run that cannot start.
  PracticeAssetBundleProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceAssetBundleProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceAssetBundleHash();

  @$internal
  @override
  $ProviderElement<AssetBundle> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AssetBundle create(Ref ref) {
    return practiceAssetBundle(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AssetBundle value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AssetBundle>(value),
    );
  }
}

String _$practiceAssetBundleHash() =>
    r'a4d94ad09d2d192cae3d02124043948843552b0d';

/// The run's copies of the sample clips. Only a practice container has them.

@ProviderFor(practiceSampleFiles)
final practiceSampleFilesProvider = PracticeSampleFilesProvider._();

/// The run's copies of the sample clips. Only a practice container has them.

final class PracticeSampleFilesProvider
    extends
        $FunctionalProvider<
          PracticeSampleFiles,
          PracticeSampleFiles,
          PracticeSampleFiles
        >
    with $Provider<PracticeSampleFiles> {
  /// The run's copies of the sample clips. Only a practice container has them.
  PracticeSampleFilesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceSampleFilesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceSampleFilesHash();

  @$internal
  @override
  $ProviderElement<PracticeSampleFiles> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PracticeSampleFiles create(Ref ref) {
    return practiceSampleFiles(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PracticeSampleFiles value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PracticeSampleFiles>(value),
    );
  }
}

String _$practiceSampleFilesHash() =>
    r'67a17bf16cd7ae7ced59aa403c58f55ea18704f7';
