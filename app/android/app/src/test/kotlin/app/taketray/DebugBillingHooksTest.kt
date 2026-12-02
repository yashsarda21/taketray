package app.taketray

import android.app.Application
import android.content.Context
import androidx.test.core.app.ApplicationProvider
import app.taketray.billing.PlayCode
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * The debug-only billing channel `app.taketray/test_billing` (D-231): the
 * Fake Google Play group in Settings and the Patrol tests set the fake's
 * switches through it. A wrong type or an unknown value is `bad-argument`
 * and changes nothing. The release dex check forbids this class.
 */
@RunWith(RobolectricTestRunner::class)
class DebugBillingHooksTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()
    private lateinit var fake: FakeGooglePlay
    private lateinit var handler: DebugBillingHandler

    private class Answer : MethodChannel.Result {
        var value: Any? = "unset"
        var errorCode: String? = null
        var notImplemented = false
        var replies = 0

        override fun success(result: Any?) {
            replies++
            value = result
        }

        override fun error(
            errorCode: String,
            errorMessage: String?,
            errorDetails: Any?,
        ) {
            replies++
            this.errorCode = errorCode
        }

        override fun notImplemented() {
            replies++
            notImplemented = true
        }
    }

    @Before
    fun setUp() {
        app.getSharedPreferences("fake_google_play", Context.MODE_PRIVATE).edit().clear().commit()
        fake = FakeGooglePlay(app)
        handler = DebugBillingHandler(fake)
    }

    private fun call(
        method: String,
        argument: Any? = null,
    ) = Answer().also { handler.onMethodCall(MethodCall(method, argument), it) }

    @Suppress("UNCHECKED_CAST")
    private fun state(): Map<String, Any?> = call("state").value as Map<String, Any?>

    @Test
    fun `the channel is the one Dart uses`() {
        assertEquals("app.taketray/test_billing", DebugBillingHooks.CHANNEL)
        assertEquals("app.taketray/test_billing", DebugBillingHandler.CHANNEL)
    }

    @Test
    fun `state returns the defaults of a fresh fake`() {
        val reply = call("state")

        assertEquals(1, reply.replies)
        assertEquals(
            mapOf(
                "owned" to "none",
                "pending" to false,
                "autoRenewing" to true,
                "monthlyOffer" to true,
                "yearlyOffer" to true,
                "reachable" to true,
                "nextBuy" to "success",
                "acknowledged" to emptyList<String>(),
            ),
            reply.value,
        )
    }

    @Test
    fun `set with each key changes that switch and state returns what was set`() {
        assertEquals("yearly", set("owned" to "yearly").let { state()["owned"] })
        assertEquals(FakeGooglePlay.Owned.YEARLY, fake.owned)
        assertEquals("monthly", set("owned" to "monthly").let { state()["owned"] })
        assertEquals("none", set("owned" to "none").let { state()["owned"] })
        set("owned" to "yearly")

        set("pending" to true)
        assertEquals(true, state()["pending"])
        assertTrue(fake.pending)

        set("autoRenewing" to false)
        assertEquals(false, state()["autoRenewing"])
        assertFalse(fake.autoRenewing)

        set("monthlyOffer" to false)
        assertEquals(false, state()["monthlyOffer"])
        assertFalse(fake.monthlyOffer)

        set("yearlyOffer" to false)
        assertEquals(false, state()["yearlyOffer"])
        assertFalse(fake.yearlyOffer)

        set("reachable" to false)
        assertEquals(false, state()["reachable"])
        assertFalse(fake.reachable)

        for ((wire, value) in mapOf(
            "success" to FakeGooglePlay.NextBuy.SUCCESS,
            "cancel" to FakeGooglePlay.NextBuy.CANCEL,
            "error" to FakeGooglePlay.NextBuy.ERROR,
            "pending" to FakeGooglePlay.NextBuy.PENDING,
            "already_owned" to FakeGooglePlay.NextBuy.ALREADY_OWNED,
        )) {
            set("nextBuy" to wire)
            assertEquals(wire, state()["nextBuy"])
            assertEquals(value, fake.nextBuy)
        }
    }

    @Test
    fun `several keys in one set are all applied, and a key left out is not touched`() {
        set("owned" to "monthly", "autoRenewing" to false, "yearlyOffer" to false)

        val s = state()
        assertEquals("monthly", s["owned"])
        assertEquals(false, s["autoRenewing"])
        assertEquals(false, s["yearlyOffer"])
        assertEquals(true, s["monthlyOffer"])
        assertEquals(true, s["reachable"])
    }

    @Test
    fun `set answers with the state it leaves`() {
        val reply = call("set", mapOf("owned" to "yearly"))
        @Suppress("UNCHECKED_CAST")
        assertEquals("yearly", (reply.value as Map<String, Any?>)["owned"])
    }

    @Test
    fun `a wrong type is bad-argument and nothing at all is changed`() {
        val wrong =
            listOf<Map<String, Any?>>(
                mapOf("owned" to 3),
                mapOf("owned" to true),
                mapOf("owned" to null),
                mapOf("pending" to "yes"),
                mapOf("pending" to 1),
                mapOf("autoRenewing" to "false"),
                mapOf("monthlyOffer" to 0),
                mapOf("yearlyOffer" to listOf(true)),
                mapOf("reachable" to "no"),
                mapOf("nextBuy" to 2),
                mapOf("nextBuy" to false),
            )
        for (bad in wrong) {
            val reply = call("set", bad)
            assertEquals("for $bad", "bad-argument", reply.errorCode)
            assertEquals(1, reply.replies)
        }
        // One bad key spoils the whole call: the good key beside it is not applied.
        val mixed = call("set", mapOf("owned" to "yearly", "pending" to "yes"))
        assertEquals("bad-argument", mixed.errorCode)
        assertEquals(FakeGooglePlay.Owned.NONE, fake.owned)
        assertFalse(fake.pending)
    }

    @Test
    fun `an unknown value or an unknown key is bad-argument too`() {
        for (bad in listOf(
            mapOf("owned" to "gold"),
            mapOf("owned" to "YEARLY"),
            mapOf("nextBuy" to "explode"),
            mapOf("nextBuy" to "ALREADY_OWNED"),
            mapOf("colour" to "red"),
        )) {
            assertEquals("for $bad", "bad-argument", call("set", bad).errorCode)
        }
        assertEquals("none", state()["owned"])
        assertEquals("success", state()["nextBuy"])
    }

    @Test
    fun `an argument that is not a map is bad-argument`() {
        for (bad in listOf<Any?>(null, "owned", 5, listOf("owned"))) {
            assertEquals("for $bad", "bad-argument", call("set", bad).errorCode)
        }
    }

    @Test
    fun `an empty set is allowed and changes nothing`() {
        val reply = call("set", emptyMap<String, Any?>())
        assertNull(reply.errorCode)
        assertEquals("none", state()["owned"])
    }

    @Test
    fun `completePending completes the pending payment and answers success`() {
        set("owned" to "yearly", "pending" to true)

        val reply = call("completePending")

        assertEquals(1, reply.replies)
        assertNull(reply.errorCode)
        assertEquals(false, state()["pending"])
        assertTrue(runBlocking { fake.purchases() }.second.single().purchased)
    }

    @Test
    fun `reset clears every switch and the acknowledged list`() {
        set("owned" to "monthly", "pending" to false, "autoRenewing" to false, "reachable" to false, "nextBuy" to "error")
        fake.reachable = true
        runBlocking { fake.acknowledge(fake.purchases().second.single().token) }
        assertEquals(listOf("taketray_monthly"), state()["acknowledged"])

        val reply = call("reset")

        assertEquals(1, reply.replies)
        assertNull(reply.errorCode)
        assertEquals(call("state").value, state())
        assertEquals("none", state()["owned"])
        assertEquals(true, state()["autoRenewing"])
        assertEquals(true, state()["reachable"])
        assertEquals("success", state()["nextBuy"])
        assertEquals(emptyList<String>(), state()["acknowledged"])
        assertEquals(PlayCode.OK, runBlocking { fake.purchases() }.first)
    }

    @Test
    fun `an unknown method is not implemented and changes nothing`() {
        assertTrue(call("noSuchHook").notImplemented)
        assertEquals("none", state()["owned"])
    }

    @Test
    fun `the hooks use the process's one fake`() {
        // The channel and the bridge must see the same switches (P12).
        assertTrue(FakeGooglePlay.shared(app) === DebugHooks.billing(app)!!.port)
        assertTrue(DebugHooks.billing(app)!!.check === TrustingCheck)
    }

    private fun set(vararg pairs: Pair<String, Any?>) {
        val reply = call("set", mapOf(*pairs))
        assertNull("set $pairs", reply.errorCode)
    }
}
