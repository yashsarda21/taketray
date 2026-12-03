// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'entitlement_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The events of a pending payment that completed (R15-11), kept apart from
/// the controller so a rebuild of the controller (a debug invalidate, a retry
/// policy, a later `ref.watch` in its `build`) never closes the stream the
/// moments host listens to for good (D-241). The controller adds to it; the
/// provider owns and closes it.

@ProviderFor(pendingCompletedEvents)
final pendingCompletedEventsProvider = PendingCompletedEventsProvider._();

/// The events of a pending payment that completed (R15-11), kept apart from
/// the controller so a rebuild of the controller (a debug invalidate, a retry
/// policy, a later `ref.watch` in its `build`) never closes the stream the
/// moments host listens to for good (D-241). The controller adds to it; the
/// provider owns and closes it.

final class PendingCompletedEventsProvider
    extends
        $FunctionalProvider<
          StreamController<void>,
          StreamController<void>,
          StreamController<void>
        >
    with $Provider<StreamController<void>> {
  /// The events of a pending payment that completed (R15-11), kept apart from
  /// the controller so a rebuild of the controller (a debug invalidate, a retry
  /// policy, a later `ref.watch` in its `build`) never closes the stream the
  /// moments host listens to for good (D-241). The controller adds to it; the
  /// provider owns and closes it.
  PendingCompletedEventsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pendingCompletedEventsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pendingCompletedEventsHash();

  @$internal
  @override
  $ProviderElement<StreamController<void>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  StreamController<void> create(Ref ref) {
    return pendingCompletedEvents(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StreamController<void> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StreamController<void>>(value),
    );
  }
}

String _$pendingCompletedEventsHash() =>
    r'd92c3b21df73c150553c79efbe797ec9e18e3f4a';

/// What the person has, for the whole app (D-230, building D-170 decisions 1
/// and 5): the one place that asks Google Play and the one entitlement every
/// lock reads.
///
/// - **Start:** [build] touches the free week's clock (the first launch of
///   this build starts the week, R15-6), reads the last known plan and
///   whether a purchase was ever seen, and answers at once with the
///   provisional entitlement (`entitlementOf` with no answer from Play: a
///   last known plan of any age stands in for a payer). Then it checks in
///   the background.
/// - **When Play is asked:** at start, on every resume (an
///   [AppLifecycleListener]), on every change Play reports
///   (`BillingBridge.changes`) and after [apply]. One check at a time: a
///   check asked for while one runs costs one more after it, never two (as
///   `BackgroundSync`).
/// - **A check** touches the clock again (so a debug switch's new week is
///   seen, F20), asks Play for the purchases and, on an ok answer, works the
///   entitlement out with it, emits it, records it (`recordPlanCheck`) and
///   marks a purchase seen when the answer holds a purchased one (never a
///   pending one, R15-5). Any other answer keeps what it has: the last
///   answer of this session, else the last known plan, else the clock.
/// - **Without Play:** a timer at the end of the free week works the
///   entitlement out again from what it has, so the lock arrives at the end
///   instant without a restart; it writes nothing.
/// - **A pending payment that completes later** (found by a check or a
///   change) fires [pendingCompleted] once (R15-11). A purchase from the
///   Plans flow ([apply]) does not: Plans shows its own dialog.
/// - **Practice (F16):** while a practice run is on, nothing is written to
///   the person's database: resumes, changes and checks wait, and the run's
///   end does one check. The end-of-week timer still works it out again.

@ProviderFor(EntitlementController)
final entitlementControllerProvider = EntitlementControllerProvider._();

/// What the person has, for the whole app (D-230, building D-170 decisions 1
/// and 5): the one place that asks Google Play and the one entitlement every
/// lock reads.
///
/// - **Start:** [build] touches the free week's clock (the first launch of
///   this build starts the week, R15-6), reads the last known plan and
///   whether a purchase was ever seen, and answers at once with the
///   provisional entitlement (`entitlementOf` with no answer from Play: a
///   last known plan of any age stands in for a payer). Then it checks in
///   the background.
/// - **When Play is asked:** at start, on every resume (an
///   [AppLifecycleListener]), on every change Play reports
///   (`BillingBridge.changes`) and after [apply]. One check at a time: a
///   check asked for while one runs costs one more after it, never two (as
///   `BackgroundSync`).
/// - **A check** touches the clock again (so a debug switch's new week is
///   seen, F20), asks Play for the purchases and, on an ok answer, works the
///   entitlement out with it, emits it, records it (`recordPlanCheck`) and
///   marks a purchase seen when the answer holds a purchased one (never a
///   pending one, R15-5). Any other answer keeps what it has: the last
///   answer of this session, else the last known plan, else the clock.
/// - **Without Play:** a timer at the end of the free week works the
///   entitlement out again from what it has, so the lock arrives at the end
///   instant without a restart; it writes nothing.
/// - **A pending payment that completes later** (found by a check or a
///   change) fires [pendingCompleted] once (R15-11). A purchase from the
///   Plans flow ([apply]) does not: Plans shows its own dialog.
/// - **Practice (F16):** while a practice run is on, nothing is written to
///   the person's database: resumes, changes and checks wait, and the run's
///   end does one check. The end-of-week timer still works it out again.
final class EntitlementControllerProvider
    extends $AsyncNotifierProvider<EntitlementController, Entitlement> {
  /// What the person has, for the whole app (D-230, building D-170 decisions 1
  /// and 5): the one place that asks Google Play and the one entitlement every
  /// lock reads.
  ///
  /// - **Start:** [build] touches the free week's clock (the first launch of
  ///   this build starts the week, R15-6), reads the last known plan and
  ///   whether a purchase was ever seen, and answers at once with the
  ///   provisional entitlement (`entitlementOf` with no answer from Play: a
  ///   last known plan of any age stands in for a payer). Then it checks in
  ///   the background.
  /// - **When Play is asked:** at start, on every resume (an
  ///   [AppLifecycleListener]), on every change Play reports
  ///   (`BillingBridge.changes`) and after [apply]. One check at a time: a
  ///   check asked for while one runs costs one more after it, never two (as
  ///   `BackgroundSync`).
  /// - **A check** touches the clock again (so a debug switch's new week is
  ///   seen, F20), asks Play for the purchases and, on an ok answer, works the
  ///   entitlement out with it, emits it, records it (`recordPlanCheck`) and
  ///   marks a purchase seen when the answer holds a purchased one (never a
  ///   pending one, R15-5). Any other answer keeps what it has: the last
  ///   answer of this session, else the last known plan, else the clock.
  /// - **Without Play:** a timer at the end of the free week works the
  ///   entitlement out again from what it has, so the lock arrives at the end
  ///   instant without a restart; it writes nothing.
  /// - **A pending payment that completes later** (found by a check or a
  ///   change) fires [pendingCompleted] once (R15-11). A purchase from the
  ///   Plans flow ([apply]) does not: Plans shows its own dialog.
  /// - **Practice (F16):** while a practice run is on, nothing is written to
  ///   the person's database: resumes, changes and checks wait, and the run's
  ///   end does one check. The end-of-week timer still works it out again.
  EntitlementControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: noRetry,
        name: r'entitlementControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$entitlementControllerHash();

  @$internal
  @override
  EntitlementController create() => EntitlementController();
}

String _$entitlementControllerHash() =>
    r'efc6b3b5702cb0bbaf5cf57c6796c876d66babb9';

/// What the person has, for the whole app (D-230, building D-170 decisions 1
/// and 5): the one place that asks Google Play and the one entitlement every
/// lock reads.
///
/// - **Start:** [build] touches the free week's clock (the first launch of
///   this build starts the week, R15-6), reads the last known plan and
///   whether a purchase was ever seen, and answers at once with the
///   provisional entitlement (`entitlementOf` with no answer from Play: a
///   last known plan of any age stands in for a payer). Then it checks in
///   the background.
/// - **When Play is asked:** at start, on every resume (an
///   [AppLifecycleListener]), on every change Play reports
///   (`BillingBridge.changes`) and after [apply]. One check at a time: a
///   check asked for while one runs costs one more after it, never two (as
///   `BackgroundSync`).
/// - **A check** touches the clock again (so a debug switch's new week is
///   seen, F20), asks Play for the purchases and, on an ok answer, works the
///   entitlement out with it, emits it, records it (`recordPlanCheck`) and
///   marks a purchase seen when the answer holds a purchased one (never a
///   pending one, R15-5). Any other answer keeps what it has: the last
///   answer of this session, else the last known plan, else the clock.
/// - **Without Play:** a timer at the end of the free week works the
///   entitlement out again from what it has, so the lock arrives at the end
///   instant without a restart; it writes nothing.
/// - **A pending payment that completes later** (found by a check or a
///   change) fires [pendingCompleted] once (R15-11). A purchase from the
///   Plans flow ([apply]) does not: Plans shows its own dialog.
/// - **Practice (F16):** while a practice run is on, nothing is written to
///   the person's database: resumes, changes and checks wait, and the run's
///   end does one check. The end-of-week timer still works it out again.

abstract class _$EntitlementController extends $AsyncNotifier<Entitlement> {
  FutureOr<Entitlement> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<Entitlement>, Entitlement>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<Entitlement>, Entitlement>,
              AsyncValue<Entitlement>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
