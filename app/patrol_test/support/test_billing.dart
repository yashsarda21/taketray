import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:taketray/app.dart';
import 'package:taketray/core/clock.dart';
import 'package:taketray/data/repositories/phone_state_repository.dart';
import 'package:taketray/features/subscription/view_models/entitlement_controller.dart';
import 'package:taketray/features/subscription/view_models/free_week_moments.dart';

/// How far back the free week's start is moved so the week is over: exactly
/// seven days is the end (R15-7), and a minute more is past it.
const Duration freeWeekOver = Duration(days: 7, minutes: 1);

/// How far back the start is moved so the week ends tomorrow, on its sixth
/// day: the day before it ends (D-238).
const Duration freeWeekEndsTomorrow = Duration(days: 6);

/// The debug-only channel `app.taketray/test_billing`
/// (`DebugBillingHooks.kt`, Phase 15, D-231): TakeTray Dev's fake Google
/// Play. Dev cannot buy (it is no Play listing), so the subscription flows
/// set what the fake holds and let the app ask it, as it asks the real Play.
///
/// Nothing here carries a purchase token, an order id or an account: the
/// fake has none. Errors are `PlatformException`s with the code
/// `bad-argument` (a switch the handler does not know, a wrong type) or
/// `native-error`, or a missing plugin in a build without the hook; this
/// wrapper never swallows one.
class TestBilling {
  TestBilling([this._channel = const MethodChannel(channelName)]);

  /// The name of the debug-only channel.
  static const String channelName = 'app.taketray/test_billing';

  /// The values `owned` takes (`FakeGooglePlay.Owned`, lower case).
  static const List<String> ownedValues = ['none', 'monthly', 'yearly'];

  /// The values `nextBuy` takes (`FakeGooglePlay.NextBuy`, lower case).
  static const List<String> nextBuyValues = [
    'success',
    'cancel',
    'error',
    'pending',
    'already_owned',
  ];

  final MethodChannel _channel;

  /// Every switch as the fake holds it: `owned`, `pending`, `autoRenewing`,
  /// `monthlyOffer`, `yearlyOffer`, `reachable`, `nextBuy` and `acknowledged`
  /// (the product ids acknowledged so far). Empty when the handler answers
  /// nothing.
  Future<Map<String, Object?>> state() async =>
      await _channel.invokeMapMethod<String, Object?>('state') ?? const {};

  /// Sets the switches named (all or none: the handler checks them first).
  /// A value the handler would refuse (`owned`, `nextBuy`) is an
  /// [ArgumentError] here, before anything is sent.
  Future<void> set({
    String? owned,
    bool? pending,
    bool? autoRenewing,
    bool? monthlyOffer,
    bool? yearlyOffer,
    bool? reachable,
    String? nextBuy,
  }) async {
    if (owned != null && !ownedValues.contains(owned)) {
      throw ArgumentError.value(owned, 'owned', 'one of $ownedValues');
    }
    if (nextBuy != null && !nextBuyValues.contains(nextBuy)) {
      throw ArgumentError.value(nextBuy, 'nextBuy', 'one of $nextBuyValues');
    }
    await _channel.invokeMethod<Object?>('set', <String, Object?>{
      'owned': ?owned,
      'pending': ?pending,
      'autoRenewing': ?autoRenewing,
      'monthlyOffer': ?monthlyOffer,
      'yearlyOffer': ?yearlyOffer,
      'reachable': ?reachable,
      'nextBuy': ?nextBuy,
    });
  }

  /// The pending payment goes through: the purchase is purchased and the
  /// fake fires Play's purchase update.
  Future<void> completePending() =>
      _channel.invokeMethod<void>('completePending');

  /// Every switch back to its default, as a cleared app has them.
  Future<void> reset() => _channel.invokeMethod<void>('reset');
}

/// The app's own container (the person's), found through the app widget.
ProviderContainer _containerOf(PatrolIntegrationTester $) =>
    ProviderScope.containerOf($.tester.element(find.byType(TakeTrayApp)));

/// Asks Google Play (the fake) again, as the app does on a resume: nothing
/// sets the fake's state without the app asking after it (F20). The check
/// never throws.
Future<void> _askPlay(PatrolIntegrationTester $) =>
    _containerOf($).read(entitlementControllerProvider.notifier).check();

/// Sets the switches of the fake Google Play named, then (unless [askPlay]
/// is false) makes the app ask it again, so the entitlement shows the new
/// state without a resume. [askPlay] false is for a flow that wants the app
/// to find out for itself (Restore purchase).
Future<void> setFakePlay(
  PatrolIntegrationTester $, {
  String? owned,
  bool? pending,
  bool? autoRenewing,
  bool? monthlyOffer,
  bool? yearlyOffer,
  bool? reachable,
  String? nextBuy,
  bool askPlay = true,
}) async {
  await TestBilling().set(
    owned: owned,
    pending: pending,
    autoRenewing: autoRenewing,
    monthlyOffer: monthlyOffer,
    yearlyOffer: yearlyOffer,
    reachable: reachable,
    nextBuy: nextBuy,
  );
  if (askPlay) await _askPlay($);
}

/// The pending payment goes through, and the app asks the fake again (the
/// fake's own update reaches it as well; one more check is harmless).
Future<void> completePendingPayment(PatrolIntegrationTester $) async {
  await TestBilling().completePending();
  await _askPlay($);
}

/// Puts the fake back to its defaults. The app is asked again only if it is
/// still there: this runs in the clean-up of a flow that may have failed with
/// the app gone, and it must never hide that failure.
Future<void> resetFakePlay(PatrolIntegrationTester $) async {
  await TestBilling().reset();
  try {
    await _askPlay($);
  } on Object catch (error) {
    // The app is closed or the container is gone: nothing to tell.
    debugPrint('Not asking Play after the reset: ${error.runtimeType}');
  }
}

/// Moves the free week's start in the running app's phone state (debug only:
/// the same write as the Settings group's **Free week** row, through the
/// app's own container) to [ago] before now, and asks Play again so the
/// entitlement works the new week out (F20). `Duration.zero` is a week that
/// starts now (day 1); [freeWeekEndsTomorrow] is its sixth day; [freeWeekOver]
/// is a week that has ended.
Future<void> moveFreeWeek(
  PatrolIntegrationTester $, {
  required Duration ago,
}) async {
  final container = _containerOf($);
  final now = container.read(clockProvider).now();
  await container
      .read(phoneStateRepositoryProvider)
      .debugSetFreeWeek(now.subtract(ago), now: now);
  await container.read(entitlementControllerProvider.notifier).check();
}

/// The app forgets its plan, as on a phone that never had one (T15 M2): the
/// last known plan and "a purchase was seen" are removed from the phone state
/// (debug only), and the entitlement controller, which holds them in memory,
/// is built again from that. The week and the moments are not touched: they
/// have [moveFreeWeek] and [clearFreeWeekMoments]. Without it a flow that ended
/// with a plan would read the next "ended" week as "lapsed" (no Plans once).
Future<void> clearKnownPlan(PatrolIntegrationTester $) async {
  final container = _containerOf($);
  await container.read(phoneStateRepositoryProvider).debugClearPlan();
  container.invalidate(entitlementControllerProvider);
  await container.read(entitlementControllerProvider.future);
}

/// Both once-only moments (the free-week sheet and Plans at the end) read
/// "not shown yet" again, in the stored flags and in the app's memory (the
/// same as the Settings group's row of that name).
Future<void> clearFreeWeekMoments(PatrolIntegrationTester $) async {
  final container = _containerOf($);
  await container.read(phoneStateRepositoryProvider).debugClearMoments();
  container.invalidate(freeWeekMomentsProvider);
}
