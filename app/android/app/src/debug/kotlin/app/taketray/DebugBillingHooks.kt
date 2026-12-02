package app.taketray

import android.content.Context
import android.util.Log
import app.taketray.billing.DebugBilling
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Debug-only hook for TakeTray Dev's fake Google Play (D-231, R15-12):
 * registers the `app.taketray/test_billing` channel on the app's engine, with
 * which the Fake Google Play group in Settings and the Patrol tests set the
 * [FakeGooglePlay]'s switches. The release and profile builds have none of
 * this (`DebugHooks` there registers nothing), and
 * `tool/check_release_permissions` fails if the release dex holds it.
 */
object DebugBillingHooks {
    const val CHANNEL = DebugBillingHandler.CHANNEL

    fun register(
        engine: FlutterEngine,
        fake: FakeGooglePlay,
    ) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler(DebugBillingHandler(fake))
    }

    /** What a debug build swaps in for Google Play and its signature check (P12: the same fake as the channel's). */
    fun billing(context: Context): DebugBilling = DebugBilling(FakeGooglePlay.shared(context), TrustingCheck)
}

/**
 * The method channel [CHANNEL]. Switches are named as [FakeGooglePlay]'s
 * properties; an enum goes by its lower-case name (`owned`: `none`,
 * `monthly`, `yearly`; `nextBuy`: `success`, `cancel`, `error`, `pending`,
 * `already_owned`).
 *
 * - `state()`: a map of every switch and `acknowledged` (the product ids);
 * - `set(map)`: sets the switches named, all or none (a wrong type, an
 *   unknown value or an unknown key is `bad-argument` and nothing changes),
 *   and answers the state it leaves;
 * - `completePending()`: [FakeGooglePlay.completePending];
 * - `reset()`: [FakeGooglePlay.reset].
 *
 * Nothing sets the state without the app asking Play after it: the Dart
 * caller checks the entitlement again (F20). Errors name the key, never a value.
 */
class DebugBillingHandler(
    private val fake: FakeGooglePlay,
) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        try {
            when (call.method) {
                "state" -> result.success(state())
                "set" -> set(call.arguments, result)
                "completePending" -> {
                    fake.completePending()
                    result.success(null)
                }
                "reset" -> {
                    fake.reset()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            Log.w(TAG, "${call.method} failed: ${e.javaClass.simpleName}")
            result.error("native-error", "${call.method} failed: ${e.javaClass.simpleName}", null)
        }
    }

    private fun state(): Map<String, Any?> =
        mapOf(
            KEY_OWNED to fake.owned.wire(),
            KEY_PENDING to fake.pending,
            KEY_AUTO_RENEWING to fake.autoRenewing,
            KEY_MONTHLY_OFFER to fake.monthlyOffer,
            KEY_YEARLY_OFFER to fake.yearlyOffer,
            KEY_REACHABLE to fake.reachable,
            KEY_NEXT_BUY to fake.nextBuy.wire(),
            KEY_ACKNOWLEDGED to fake.acknowledged,
        )

    /** Checks every key first, then applies them all, so a bad one changes nothing. */
    private fun set(
        arguments: Any?,
        result: MethodChannel.Result,
    ) {
        val map = arguments as? Map<*, *> ?: return bad(result, "a map of switches")
        val changes = mutableListOf<() -> Unit>()
        for ((key, value) in map) {
            when (key) {
                KEY_OWNED -> {
                    val owned = FakeGooglePlay.Owned.entries.firstOrNull { it.wire() == value } ?: return bad(result, KEY_OWNED)
                    changes += { fake.owned = owned }
                }
                KEY_NEXT_BUY -> {
                    val next = FakeGooglePlay.NextBuy.entries.firstOrNull { it.wire() == value } ?: return bad(result, KEY_NEXT_BUY)
                    changes += { fake.nextBuy = next }
                }
                KEY_PENDING -> {
                    val on = value as? Boolean ?: return bad(result, KEY_PENDING)
                    changes += { fake.pending = on }
                }
                KEY_AUTO_RENEWING -> {
                    val on = value as? Boolean ?: return bad(result, KEY_AUTO_RENEWING)
                    changes += { fake.autoRenewing = on }
                }
                KEY_MONTHLY_OFFER -> {
                    val on = value as? Boolean ?: return bad(result, KEY_MONTHLY_OFFER)
                    changes += { fake.monthlyOffer = on }
                }
                KEY_YEARLY_OFFER -> {
                    val on = value as? Boolean ?: return bad(result, KEY_YEARLY_OFFER)
                    changes += { fake.yearlyOffer = on }
                }
                KEY_REACHABLE -> {
                    val on = value as? Boolean ?: return bad(result, KEY_REACHABLE)
                    changes += { fake.reachable = on }
                }
                else -> return bad(result, "a known switch")
            }
        }
        changes.forEach { it() }
        result.success(state())
    }

    private fun bad(
        result: MethodChannel.Result,
        what: String,
    ) = result.error("bad-argument", "expected $what", null)

    companion object {
        /** The channel name Dart uses (`debug_billing_switches.dart`, and Patrol). */
        const val CHANNEL = "app.taketray/test_billing"

        private const val TAG = "TakeTrayTestBilling"
        private const val KEY_OWNED = "owned"
        private const val KEY_PENDING = "pending"
        private const val KEY_AUTO_RENEWING = "autoRenewing"
        private const val KEY_MONTHLY_OFFER = "monthlyOffer"
        private const val KEY_YEARLY_OFFER = "yearlyOffer"
        private const val KEY_REACHABLE = "reachable"
        private const val KEY_NEXT_BUY = "nextBuy"
        private const val KEY_ACKNOWLEDGED = "acknowledged"

        private fun Enum<*>.wire() = name.lowercase()
    }
}
