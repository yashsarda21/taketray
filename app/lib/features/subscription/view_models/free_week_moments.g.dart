// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'free_week_moments.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The free-week moments' memory (D-237, hub 42): which of the two once-only
/// moments were shown, and whether a session that tagged has ended.
///
/// - **The sheet** is due after a tagging session that tagged at least one
///   clip, once, while the person is in the free week ([sheetDue]). The flag
///   is marked when the sheet **closes** ([markSheetShown], by any way): a
///   kill while it is open shows it again after the next session that tags.
/// - **Plans once** is marked when the route is pushed
///   ([markPlansAtEndShown]).
/// - **Nothing in practice:** the practice container has a stand-in that
///   never counts a session.
///
/// Kept alive: the flags are read once. The debug row "Show the free-week
/// sheet and Plans-once again" clears the stored flags and invalidates this
/// provider (F20).

@ProviderFor(FreeWeekMoments)
final freeWeekMomentsProvider = FreeWeekMomentsProvider._();

/// The free-week moments' memory (D-237, hub 42): which of the two once-only
/// moments were shown, and whether a session that tagged has ended.
///
/// - **The sheet** is due after a tagging session that tagged at least one
///   clip, once, while the person is in the free week ([sheetDue]). The flag
///   is marked when the sheet **closes** ([markSheetShown], by any way): a
///   kill while it is open shows it again after the next session that tags.
/// - **Plans once** is marked when the route is pushed
///   ([markPlansAtEndShown]).
/// - **Nothing in practice:** the practice container has a stand-in that
///   never counts a session.
///
/// Kept alive: the flags are read once. The debug row "Show the free-week
/// sheet and Plans-once again" clears the stored flags and invalidates this
/// provider (F20).
final class FreeWeekMomentsProvider
    extends $AsyncNotifierProvider<FreeWeekMoments, MomentFlags> {
  /// The free-week moments' memory (D-237, hub 42): which of the two once-only
  /// moments were shown, and whether a session that tagged has ended.
  ///
  /// - **The sheet** is due after a tagging session that tagged at least one
  ///   clip, once, while the person is in the free week ([sheetDue]). The flag
  ///   is marked when the sheet **closes** ([markSheetShown], by any way): a
  ///   kill while it is open shows it again after the next session that tags.
  /// - **Plans once** is marked when the route is pushed
  ///   ([markPlansAtEndShown]).
  /// - **Nothing in practice:** the practice container has a stand-in that
  ///   never counts a session.
  ///
  /// Kept alive: the flags are read once. The debug row "Show the free-week
  /// sheet and Plans-once again" clears the stored flags and invalidates this
  /// provider (F20).
  FreeWeekMomentsProvider._()
    : super(
        from: null,
        argument: null,
        retry: noRetry,
        name: r'freeWeekMomentsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$freeWeekMomentsHash();

  @$internal
  @override
  FreeWeekMoments create() => FreeWeekMoments();
}

String _$freeWeekMomentsHash() => r'3b5c677219b3e21fa9e6a4ab1bbe0be93854f289';

/// The free-week moments' memory (D-237, hub 42): which of the two once-only
/// moments were shown, and whether a session that tagged has ended.
///
/// - **The sheet** is due after a tagging session that tagged at least one
///   clip, once, while the person is in the free week ([sheetDue]). The flag
///   is marked when the sheet **closes** ([markSheetShown], by any way): a
///   kill while it is open shows it again after the next session that tags.
/// - **Plans once** is marked when the route is pushed
///   ([markPlansAtEndShown]).
/// - **Nothing in practice:** the practice container has a stand-in that
///   never counts a session.
///
/// Kept alive: the flags are read once. The debug row "Show the free-week
/// sheet and Plans-once again" clears the stored flags and invalidates this
/// provider (F20).

abstract class _$FreeWeekMoments extends $AsyncNotifier<MomentFlags> {
  FutureOr<MomentFlags> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<MomentFlags>, MomentFlags>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<MomentFlags>, MomentFlags>,
              AsyncValue<MomentFlags>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
