package app.taketray.billing

import android.app.Activity
import app.taketray.billing.FakePlayPort.Companion.FORGED
import app.taketray.billing.FakePlayPort.Companion.GOOD
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.Purchase.PurchaseState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowLog

/**
 * `Purchase.toPlay()` (T4 M1), the one place where Play's purchase state
 * becomes `purchased` or `pending`, which R15-5 rests on ("a purchase was
 * ever seen" means a verified PURCHASED one). Real library `Purchase`
 * objects, built from their JSON as Play sends them, go through the same
 * checks the bridge runs on `RealPlayPort`'s answers.
 */
@RunWith(RobolectricTestRunner::class)
class PurchaseMappingTest {
    private lateinit var port: FakePlayPort
    private lateinit var impl: BillingHostApiImpl

    @Before
    fun setUp() {
        ShadowLog.clear()
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        port = FakePlayPort()
        impl = BillingHostApiImpl(activity, port, TestCheck(), send = {}, scope = CoroutineScope(Dispatchers.Unconfined))
    }

    @After
    fun noSecretInLogs() {
        for (line in ShadowLog.getLogs()) {
            assertFalse("a log line holds a token: ${line.msg}", "TOKEN-SECRET" in line.msg || "GPA." in line.msg)
        }
    }

    private companion object {
        // Play's JSON "purchaseState": 0 purchased, 1 cancelled, 4 pending (the library's own
        // PurchaseState.PENDING is 2, which is not what Play writes).
        const val PURCHASED_JSON = 0
        const val PENDING_JSON = 4
    }

    private fun play(
        state: Int?,
        product: String = "taketray_monthly",
        signature: String = GOOD,
        token: String = "PURCHASE-TOKEN-SECRET-1",
    ): Purchase {
        val stateJson = if (state == null) "" else ""","purchaseState":$state"""
        val json =
            """{"orderId":"GPA.3301-SECRET","packageName":"app.taketray","productId":"$product",""" +
                """"purchaseTime":1790000000000$stateJson,"purchaseToken":"$token","autoRenewing":true,"acknowledged":false}"""
        return Purchase(json, signature)
    }

    @Test
    fun `a PURCHASED purchase maps to purchased and not pending`() {
        val mapped = play(PURCHASED_JSON).toPlay()

        assertEquals(PurchaseState.PURCHASED, play(PURCHASED_JSON).purchaseState)
        assertTrue(mapped.purchased)
        assertFalse(mapped.pending)
        assertEquals(listOf("taketray_monthly"), mapped.productIds)
        assertEquals(1_790_000_000_000, mapped.purchaseTimeMs)
        assertTrue(mapped.autoRenewing)
        assertFalse(mapped.acknowledged)
    }

    @Test
    fun `a PENDING purchase maps to pending and not purchased`() {
        val mapped = play(PENDING_JSON).toPlay()

        assertEquals(PurchaseState.PENDING, play(PENDING_JSON).purchaseState)
        assertTrue(mapped.pending)
        assertFalse("a pending payment is never a purchase (R15-5)", mapped.purchased)
    }

    @Test
    fun `the state follows the library for every value Play can send`() {
        // The library reads "purchaseState" 4 as PENDING and every other value, or none, as PURCHASED.
        for ((state, pending) in listOf(null to false, 0 to false, 1 to false, 2 to false, 3 to false, 4 to true)) {
            val mapped = play(state).toPlay()
            assertEquals("state $state", pending, mapped.pending)
            assertEquals("state $state", !pending, mapped.purchased)
        }
    }

    @Test
    fun `a mapped list is checked as the bridge checks it - pending kept, other product and bad signature dropped and counted`() {
        port.purchasesAnswer =
            PlayCode.OK to
            listOf(
                play(PURCHASED_JSON, token = "PURCHASE-TOKEN-SECRET-1").toPlay(),
                play(PENDING_JSON, product = "taketray_yearly", token = "PURCHASE-TOKEN-SECRET-2").toPlay(),
                play(PURCHASED_JSON, product = "someone_elses_product", token = "PURCHASE-TOKEN-SECRET-3").toPlay(),
                play(PURCHASED_JSON, signature = FORGED, token = "PURCHASE-TOKEN-SECRET-4").toPlay(),
                // A state that is neither (it cannot come from the library) is dropped too.
                play(PURCHASED_JSON, token = "PURCHASE-TOKEN-SECRET-5").toPlay().copy(purchased = false, pending = false),
            )

        val answer = runBlocking { impl.purchases() }

        assertEquals(
            PurchasesMsg(
                BillingStatusMsg.OK,
                listOf(
                    PurchaseMsg("taketray_monthly", false, true, 1_790_000_000_000),
                    PurchaseMsg("taketray_yearly", true, true, 1_790_000_000_000),
                ),
            ),
            answer,
        )
        assertEquals("only the verified purchased one is acknowledged", listOf("PURCHASE-TOKEN-SECRET-1"), port.acknowledgeCalls)
        val logs = ShadowLog.getLogsForTag("TakeTrayBilling").map { it.msg }
        assertTrue(logs.toString(), logs.any { "1 dropped" in it && "signature" in it })
        assertTrue(logs.toString(), logs.any { "1 dropped" in it && "product" in it })
        assertTrue(logs.toString(), logs.any { "1 dropped" in it && "state" in it })
    }
}
