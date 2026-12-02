import 'package:flutter/services.dart';

/// The Dart end of TakeTray Dev's debug channel `app.taketray/test_billing`
/// (`DebugBillingHooks.kt`, D-231): the switches of the fake Google Play.
///
/// **Debug builds only.** The channel exists only in `app.taketray.dev`; the
/// only caller is `DebugBillingGroup`, which is built under `kDebugMode`,
/// and `tool/check_release_permissions` fails if `test_billing` is in the
/// release `libapp.so`. Reaching it in a build without the channel throws
/// `MissingPluginException`.
class DebugBillingSwitches {
  const DebugBillingSwitches();

  static const MethodChannel _channel = MethodChannel(
    'app.taketray/test_billing',
  );

  /// Every switch as the fake holds it: `owned` (`none`, `monthly`,
  /// `yearly`), `pending`, `autoRenewing`, `monthlyOffer`, `yearlyOffer`,
  /// `reachable`, `nextBuy` (`success`, `cancel`, `error`, `pending`,
  /// `already_owned`) and `acknowledged` (product ids).
  Future<Map<String, Object?>> state() async {
    final state = await _channel.invokeMapMethod<String, Object?>('state');
    return state ?? const {};
  }

  /// Sets the switches given (all or none: a wrong value is a
  /// `PlatformException` and nothing changes).
  Future<void> set({
    String? owned,
    bool? pending,
    bool? autoRenewing,
    bool? monthlyOffer,
    bool? yearlyOffer,
    bool? reachable,
    String? nextBuy,
  }) async {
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

  /// Every switch back to its default, as a cleared app would have them.
  Future<void> reset() => _channel.invokeMethod<void>('reset');
}
