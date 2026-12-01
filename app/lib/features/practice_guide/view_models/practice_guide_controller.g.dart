// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_guide_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The practice guide's own state, in the practice container (D-221): step
/// 2's sample clips, the nudges and which clip is the bad take.

@ProviderFor(PracticeGuideController)
final practiceGuideControllerProvider = PracticeGuideControllerProvider._();

/// The practice guide's own state, in the practice container (D-221): step
/// 2's sample clips, the nudges and which clip is the bad take.
final class PracticeGuideControllerProvider
    extends $NotifierProvider<PracticeGuideController, PracticeGuideState> {
  /// The practice guide's own state, in the practice container (D-221): step
  /// 2's sample clips, the nudges and which clip is the bad take.
  PracticeGuideControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceGuideControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceGuideControllerHash();

  @$internal
  @override
  PracticeGuideController create() => PracticeGuideController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PracticeGuideState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PracticeGuideState>(value),
    );
  }
}

String _$practiceGuideControllerHash() =>
    r'48c39001c5bc366b19c825e1b7185c8a8b5829e9';

/// The practice guide's own state, in the practice container (D-221): step
/// 2's sample clips, the nudges and which clip is the bad take.

abstract class _$PracticeGuideController extends $Notifier<PracticeGuideState> {
  PracticeGuideState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PracticeGuideState, PracticeGuideState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PracticeGuideState, PracticeGuideState>,
              PracticeGuideState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The practice router's location: the top page's (`GoRouter.state`), so a
/// pushed page (the tag player, the hand-off page) counts, which the match
/// list's own location does not. Read through a listener on the router's
/// delegate.

@ProviderFor(PracticeLocation)
final practiceLocationProvider = PracticeLocationProvider._();

/// The practice router's location: the top page's (`GoRouter.state`), so a
/// pushed page (the tag player, the hand-off page) counts, which the match
/// list's own location does not. Read through a listener on the router's
/// delegate.
final class PracticeLocationProvider
    extends $NotifierProvider<PracticeLocation, Uri> {
  /// The practice router's location: the top page's (`GoRouter.state`), so a
  /// pushed page (the tag player, the hand-off page) counts, which the match
  /// list's own location does not. Read through a listener on the router's
  /// delegate.
  PracticeLocationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceLocationProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceLocationHash();

  @$internal
  @override
  PracticeLocation create() => PracticeLocation();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Uri value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Uri>(value),
    );
  }
}

String _$practiceLocationHash() => r'0f574e43c9a229642435ab69c62d2da50be604ac';

/// The practice router's location: the top page's (`GoRouter.state`), so a
/// pushed page (the tag player, the hand-off page) counts, which the match
/// list's own location does not. Read through a listener on the router's
/// delegate.

abstract class _$PracticeLocation extends $Notifier<Uri> {
  Uri build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Uri, Uri>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Uri, Uri>,
              Uri,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Whether a popup route is open on the practice router
/// (`PopupRouteTracker.isOpen`).

@ProviderFor(PracticePopupOpen)
final practicePopupOpenProvider = PracticePopupOpenProvider._();

/// Whether a popup route is open on the practice router
/// (`PopupRouteTracker.isOpen`).
final class PracticePopupOpenProvider
    extends $NotifierProvider<PracticePopupOpen, bool> {
  /// Whether a popup route is open on the practice router
  /// (`PopupRouteTracker.isOpen`).
  PracticePopupOpenProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practicePopupOpenProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practicePopupOpenHash();

  @$internal
  @override
  PracticePopupOpen create() => PracticePopupOpen();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$practicePopupOpenHash() => r'9d35dea510d439479587cf27e2012a36334d4a49';

/// Whether a popup route is open on the practice router
/// (`PopupRouteTracker.isOpen`).

abstract class _$PracticePopupOpen extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The facts the beat is worked out from (D-217), read from the practice
/// container and its router (D-221).
///
/// - `path` is the router's location without its query;
/// - `sheetOpen`: a popup is open and it is not the Leave dialog, so only
///   the editor sheet (nothing else the guide lights opens one) makes the
///   beat `editor`;
/// - `tag` is read only on the tag player, from the session the player
///   shows (its `?from=` clip): the clip showing is the bad take by its
///   sample's flag, and `done` is the session's;
/// - `recorded` is how many sample clips landed, `pending` the practice To
///   tag, `kept` the practice reel's clips and `skipped` the practice
///   Skipped.

@ProviderFor(practiceFacts)
final practiceFactsProvider = PracticeFactsProvider._();

/// The facts the beat is worked out from (D-217), read from the practice
/// container and its router (D-221).
///
/// - `path` is the router's location without its query;
/// - `sheetOpen`: a popup is open and it is not the Leave dialog, so only
///   the editor sheet (nothing else the guide lights opens one) makes the
///   beat `editor`;
/// - `tag` is read only on the tag player, from the session the player
///   shows (its `?from=` clip): the clip showing is the bad take by its
///   sample's flag, and `done` is the session's;
/// - `recorded` is how many sample clips landed, `pending` the practice To
///   tag, `kept` the practice reel's clips and `skipped` the practice
///   Skipped.

final class PracticeFactsProvider
    extends $FunctionalProvider<PracticeFacts, PracticeFacts, PracticeFacts>
    with $Provider<PracticeFacts> {
  /// The facts the beat is worked out from (D-217), read from the practice
  /// container and its router (D-221).
  ///
  /// - `path` is the router's location without its query;
  /// - `sheetOpen`: a popup is open and it is not the Leave dialog, so only
  ///   the editor sheet (nothing else the guide lights opens one) makes the
  ///   beat `editor`;
  /// - `tag` is read only on the tag player, from the session the player
  ///   shows (its `?from=` clip): the clip showing is the bad take by its
  ///   sample's flag, and `done` is the session's;
  /// - `recorded` is how many sample clips landed, `pending` the practice To
  ///   tag, `kept` the practice reel's clips and `skipped` the practice
  ///   Skipped.
  PracticeFactsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceFactsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceFactsHash();

  @$internal
  @override
  $ProviderElement<PracticeFacts> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PracticeFacts create(Ref ref) {
    return practiceFacts(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PracticeFacts value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PracticeFacts>(value),
    );
  }
}

String _$practiceFactsHash() => r'4d2db33c919ced5ea3c954bd37920ac85b59e9e8';

/// The beat the practice state is at (`beatOf`).

@ProviderFor(practiceBeat)
final practiceBeatProvider = PracticeBeatProvider._();

/// The beat the practice state is at (`beatOf`).

final class PracticeBeatProvider
    extends $FunctionalProvider<PracticeBeat, PracticeBeat, PracticeBeat>
    with $Provider<PracticeBeat> {
  /// The beat the practice state is at (`beatOf`).
  PracticeBeatProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceBeatProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceBeatHash();

  @$internal
  @override
  $ProviderElement<PracticeBeat> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PracticeBeat create(Ref ref) {
    return practiceBeat(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PracticeBeat value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PracticeBeat>(value),
    );
  }
}

String _$practiceBeatHash() => r'3c59dc0d90778334cd6667258653daddf9fd2d1e';
