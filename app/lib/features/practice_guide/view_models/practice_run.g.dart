// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_run.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Starts and ends the practice run, in the real container (D-219). Its state
/// is the run, or null when none is on.
///
/// **Start** copies the five samples to `<cache>/practice/`, opens a memory
/// database with "My first reel" (Collecting) and nothing else, builds the
/// run's container and router and marks the guide offered, from either origin
/// (D-222), so the start card never shows later. It answers false, leaving
/// nothing behind (no folder, no container, no state, no mark) and logging
/// the error's type, when it cannot; and false when a run is on or starting.
///
/// **End** runs once, however many callers ask:
/// - finish: Home's tip is marked seen and the real router goes to Reels,
///   both before the swap, so the real Home shows at once, with no tip and
///   no snack; but when something moved the real router during the guide (a
///   finished copy's result screen, a notification tap), that screen is left
///   where it is and shows instead, as after Skip (R14-2); a failure of
///   either step is logged by type and the swap happens all the same, so the
///   person is never kept in the guide;
/// - then the state is null, so the app shows the real router in the next
///   frame;
/// - after that frame, when no practice widget is mounted any more: skip
///   shows "Guide closed. Replay it any time from Settings." on the real
///   root messenger (where the person was: Home from setup, Settings from
///   Settings), and the container (its router with it), the coach targets
///   and the memory database are disposed and the sample folder deleted.
///
/// Disposing before that frame would leave the practice widgets, which are
/// still mounted until it is drawn, on a dead container.

@ProviderFor(PracticeRunner)
final practiceRunnerProvider = PracticeRunnerProvider._();

/// Starts and ends the practice run, in the real container (D-219). Its state
/// is the run, or null when none is on.
///
/// **Start** copies the five samples to `<cache>/practice/`, opens a memory
/// database with "My first reel" (Collecting) and nothing else, builds the
/// run's container and router and marks the guide offered, from either origin
/// (D-222), so the start card never shows later. It answers false, leaving
/// nothing behind (no folder, no container, no state, no mark) and logging
/// the error's type, when it cannot; and false when a run is on or starting.
///
/// **End** runs once, however many callers ask:
/// - finish: Home's tip is marked seen and the real router goes to Reels,
///   both before the swap, so the real Home shows at once, with no tip and
///   no snack; but when something moved the real router during the guide (a
///   finished copy's result screen, a notification tap), that screen is left
///   where it is and shows instead, as after Skip (R14-2); a failure of
///   either step is logged by type and the swap happens all the same, so the
///   person is never kept in the guide;
/// - then the state is null, so the app shows the real router in the next
///   frame;
/// - after that frame, when no practice widget is mounted any more: skip
///   shows "Guide closed. Replay it any time from Settings." on the real
///   root messenger (where the person was: Home from setup, Settings from
///   Settings), and the container (its router with it), the coach targets
///   and the memory database are disposed and the sample folder deleted.
///
/// Disposing before that frame would leave the practice widgets, which are
/// still mounted until it is drawn, on a dead container.
final class PracticeRunnerProvider
    extends $NotifierProvider<PracticeRunner, PracticeRun?> {
  /// Starts and ends the practice run, in the real container (D-219). Its state
  /// is the run, or null when none is on.
  ///
  /// **Start** copies the five samples to `<cache>/practice/`, opens a memory
  /// database with "My first reel" (Collecting) and nothing else, builds the
  /// run's container and router and marks the guide offered, from either origin
  /// (D-222), so the start card never shows later. It answers false, leaving
  /// nothing behind (no folder, no container, no state, no mark) and logging
  /// the error's type, when it cannot; and false when a run is on or starting.
  ///
  /// **End** runs once, however many callers ask:
  /// - finish: Home's tip is marked seen and the real router goes to Reels,
  ///   both before the swap, so the real Home shows at once, with no tip and
  ///   no snack; but when something moved the real router during the guide (a
  ///   finished copy's result screen, a notification tap), that screen is left
  ///   where it is and shows instead, as after Skip (R14-2); a failure of
  ///   either step is logged by type and the swap happens all the same, so the
  ///   person is never kept in the guide;
  /// - then the state is null, so the app shows the real router in the next
  ///   frame;
  /// - after that frame, when no practice widget is mounted any more: skip
  ///   shows "Guide closed. Replay it any time from Settings." on the real
  ///   root messenger (where the person was: Home from setup, Settings from
  ///   Settings), and the container (its router with it), the coach targets
  ///   and the memory database are disposed and the sample folder deleted.
  ///
  /// Disposing before that frame would leave the practice widgets, which are
  /// still mounted until it is drawn, on a dead container.
  PracticeRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceRunnerHash();

  @$internal
  @override
  PracticeRunner create() => PracticeRunner();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PracticeRun? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PracticeRun?>(value),
    );
  }
}

String _$practiceRunnerHash() => r'd33072204885fca4a48d25a75a091d139c0660c7';

/// Starts and ends the practice run, in the real container (D-219). Its state
/// is the run, or null when none is on.
///
/// **Start** copies the five samples to `<cache>/practice/`, opens a memory
/// database with "My first reel" (Collecting) and nothing else, builds the
/// run's container and router and marks the guide offered, from either origin
/// (D-222), so the start card never shows later. It answers false, leaving
/// nothing behind (no folder, no container, no state, no mark) and logging
/// the error's type, when it cannot; and false when a run is on or starting.
///
/// **End** runs once, however many callers ask:
/// - finish: Home's tip is marked seen and the real router goes to Reels,
///   both before the swap, so the real Home shows at once, with no tip and
///   no snack; but when something moved the real router during the guide (a
///   finished copy's result screen, a notification tap), that screen is left
///   where it is and shows instead, as after Skip (R14-2); a failure of
///   either step is logged by type and the swap happens all the same, so the
///   person is never kept in the guide;
/// - then the state is null, so the app shows the real router in the next
///   frame;
/// - after that frame, when no practice widget is mounted any more: skip
///   shows "Guide closed. Replay it any time from Settings." on the real
///   root messenger (where the person was: Home from setup, Settings from
///   Settings), and the container (its router with it), the coach targets
///   and the memory database are disposed and the sample folder deleted.
///
/// Disposing before that frame would leave the practice widgets, which are
/// still mounted until it is drawn, on a dead container.

abstract class _$PracticeRunner extends $Notifier<PracticeRun?> {
  PracticeRun? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<PracticeRun?, PracticeRun?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PracticeRun?, PracticeRun?>,
              PracticeRun?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Whether the Leave dialog is open, in the practice container (R14-10).
/// Back reads it to close the dialog instead of opening a second one.

@ProviderFor(PracticeLeaving)
final practiceLeavingProvider = PracticeLeavingProvider._();

/// Whether the Leave dialog is open, in the practice container (R14-10).
/// Back reads it to close the dialog instead of opening a second one.
final class PracticeLeavingProvider
    extends $NotifierProvider<PracticeLeaving, bool> {
  /// Whether the Leave dialog is open, in the practice container (R14-10).
  /// Back reads it to close the dialog instead of opening a second one.
  PracticeLeavingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'practiceLeavingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$practiceLeavingHash();

  @$internal
  @override
  PracticeLeaving create() => PracticeLeaving();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$practiceLeavingHash() => r'b275f64fb7f8d5af38c61aea67885487afc18b21';

/// Whether the Leave dialog is open, in the practice container (R14-10).
/// Back reads it to close the dialog instead of opening a second one.

abstract class _$PracticeLeaving extends $Notifier<bool> {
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
