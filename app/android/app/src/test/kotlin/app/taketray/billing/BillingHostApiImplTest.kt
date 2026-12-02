package app.taketray.billing

import android.app.Activity
import app.taketray.billing.FakePlayPort.Companion.FORGED
import app.taketray.billing.FakePlayPort.Companion.MONTHLY
import app.taketray.billing.FakePlayPort.Companion.MONTHLY_BASE_TOKEN
import app.taketray.billing.FakePlayPort.Companion.MONTHLY_LAUNCH_TOKEN
import app.taketray.billing.FakePlayPort.Companion.YEARLY_BASE_TOKEN
import app.taketray.billing.FakePlayPort.Companion.YEARLY_LAUNCH_TOKEN
import app.taketray.billing.FakePlayPort.Companion.purchase
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.ProductDetails.RecurrenceMode
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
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
 * The Kotlin billing bridge (D-229) on [FakePlayPort] (R15-2): products with
 * their offers and no token (R15-3), the purchase checks (signature,
 * acknowledge, pending, product), buy by offer or base plan, the listener
 * outside a buy, in-app messages, and logs with no token, JSON, signature or
 * order id (D-10). Every test also ends with the log scan ([noSecretInLogs]).
 *
 * The bridge and the buys run on [Dispatchers.Unconfined] here, so a listener
 * call or a status update has finished its work when the call returns.
 */
@RunWith(RobolectricTestRunner::class)
class BillingHostApiImplTest {
    private lateinit var activity: Activity
    private lateinit var port: FakePlayPort
    private lateinit var impl: BillingHostApiImpl
    private val sent = mutableListOf<PurchasesMsg>()
    private val scope = CoroutineScope(Dispatchers.Unconfined)

    /** Where a test's buys wait, as Pigeon's own scope: not the bridge's, which onHostGone cancels. */
    private val caller = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)

    @Before
    fun setUp() {
        ShadowLog.clear()
        activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        port = FakePlayPort()
        impl = bridge()
    }

    private fun bridge(
        check: PurchaseCheck = TestCheck(),
        host: Activity? = activity,
    ) = BillingHostApiImpl(host, port, check, send = { sent += it }, scope = scope)

    @After
    fun noSecretInLogs() {
        val lines = ShadowLog.getLogs()
        for (line in lines) {
            for (secret in SECRETS) {
                assertFalse("a log line holds \"$secret\": ${line.tag}", secret in line.msg)
            }
            assertTrue("a log line carries an exception: ${line.tag}", line.throwable == null)
        }
    }

    private fun products() = runBlocking { impl.products() }

    private fun purchases() = runBlocking { impl.purchases() }

    private fun startBuy(
        productId: String,
        offerId: String?,
    ): Deferred<PurchasesMsg> = caller.async { impl.buy(productId, offerId) }

    private fun buyNow(
        productId: String,
        offerId: String?,
    ): PurchasesMsg {
        val buy = startBuy(productId, offerId)
        assertTrue("the buy should have answered without the listener", buy.isCompleted)
        return runBlocking { buy.await() }
    }

    private fun Deferred<PurchasesMsg>.answered(): PurchasesMsg {
        assertTrue("the buy is still waiting", isCompleted)
        return runBlocking { await() }
    }

    private fun msg(
        product: String = "taketray_monthly",
        pending: Boolean = false,
        autoRenewing: Boolean = true,
    ) = PurchaseMsg(product, pending, autoRenewing, 1_790_000_000_000)

    private fun billingLogs() = ShadowLog.getLogsForTag("TakeTrayBilling").map { it.msg }

    // ---- products ----

    @Test
    fun `products maps both products with the base plan and the launch offer, tokens absent`() {
        val answer = products()

        assertEquals(listOf(listOf("taketray_monthly", "taketray_yearly")), port.productQueries)
        assertEquals(BillingStatusMsg.OK, answer.status)
        val infinite = RecurrenceMsg.INFINITE
        assertEquals(
            listOf(
                ProductMsg(
                    "taketray_monthly",
                    listOf(
                        OfferMsg(
                            "monthly",
                            "launch",
                            listOf(PricePhaseMsg(129_000_000, "INR", "P1M", 12, RecurrenceMsg.FINITE), PricePhaseMsg(149_000_000, "INR", "P1M", 0, infinite)),
                        ),
                        OfferMsg("monthly", null, listOf(PricePhaseMsg(149_000_000, "INR", "P1M", 0, infinite))),
                    ),
                ),
                ProductMsg(
                    "taketray_yearly",
                    listOf(
                        OfferMsg(
                            "yearly",
                            "launch",
                            listOf(PricePhaseMsg(899_000_000, "INR", "P1Y", 1, RecurrenceMsg.FINITE), PricePhaseMsg(1_199_000_000, "INR", "P1Y", 0, infinite)),
                        ),
                        OfferMsg("yearly", null, listOf(PricePhaseMsg(1_199_000_000, "INR", "P1Y", 0, infinite))),
                    ),
                ),
            ),
            answer.products,
        )
        assertFalse("no offer token crosses to Dart", "OFFER-TOKEN" in answer.toString())
    }

    @Test
    fun `a product Play does not return is absent, BILLING_UNAVAILABLE is unavailable`() {
        port.productsAnswer = PlayCode.OK to listOf(MONTHLY)
        assertEquals(listOf("taketray_monthly"), products().products.map { it.productId })

        port.productsAnswer = PlayCode.OK to emptyList()
        assertEquals(ProductsMsg(BillingStatusMsg.OK, emptyList()), products())

        port.productsAnswer = PlayCode.BILLING_UNAVAILABLE to listOf(MONTHLY)
        assertEquals(ProductsMsg(BillingStatusMsg.UNAVAILABLE, emptyList()), products())

        for (code in listOf(PlayCode.USER_CANCELED, PlayCode.SERVICE_UNAVAILABLE, PlayCode.ERROR, PlayCode.ITEM_ALREADY_OWNED)) {
            port.productsAnswer = code to listOf(MONTHLY)
            assertEquals(code.name, ProductsMsg(BillingStatusMsg.ERROR, emptyList()), products())
        }
    }

    @Test
    fun `Play's response codes and recurrence modes map as the port and the bridge read them`() {
        // RealPlayPort's mapping of BillingResponseCode; anything unknown is ERROR.
        assertEquals(PlayCode.OK, playCodeOf(BillingResponseCode.OK))
        assertEquals(PlayCode.USER_CANCELED, playCodeOf(BillingResponseCode.USER_CANCELED))
        assertEquals(PlayCode.ITEM_ALREADY_OWNED, playCodeOf(BillingResponseCode.ITEM_ALREADY_OWNED))
        assertEquals(PlayCode.BILLING_UNAVAILABLE, playCodeOf(BillingResponseCode.BILLING_UNAVAILABLE))
        assertEquals(PlayCode.SERVICE_UNAVAILABLE, playCodeOf(BillingResponseCode.SERVICE_UNAVAILABLE))
        for (code in listOf(
            BillingResponseCode.ERROR,
            BillingResponseCode.DEVELOPER_ERROR,
            BillingResponseCode.NETWORK_ERROR,
            BillingResponseCode.SERVICE_DISCONNECTED,
            BillingResponseCode.FEATURE_NOT_SUPPORTED,
            BillingResponseCode.ITEM_UNAVAILABLE,
            BillingResponseCode.ITEM_NOT_OWNED,
            -3, // SERVICE_TIMEOUT, deprecated in the library
            99,
        )) {
            assertEquals("$code", PlayCode.ERROR, playCodeOf(code))
        }

        // PlayPhase.recurrence carries Play's own RecurrenceMode; anything unknown is "once".
        assertEquals(RecurrenceMode.INFINITE_RECURRING, PlayRecurrence.INFINITE)
        assertEquals(RecurrenceMode.FINITE_RECURRING, PlayRecurrence.FINITE)
        assertEquals(RecurrenceMode.NON_RECURRING, PlayRecurrence.NONE)
        val phases =
            listOf(1, 2, 3, 0, 7).map { PlayPhase(1_000_000, "INR", "P1M", 0, it) }
        port.productsAnswer = PlayCode.OK to listOf(PlayProduct("taketray_monthly", listOf(PlayOffer("monthly", null, MONTHLY_BASE_TOKEN, phases))))
        assertEquals(
            listOf(RecurrenceMsg.INFINITE, RecurrenceMsg.FINITE, RecurrenceMsg.ONCE, RecurrenceMsg.ONCE, RecurrenceMsg.ONCE),
            products().products.single().offers.single().phases.map { it.recurrence },
        )
    }

    // ---- purchases ----

    @Test
    fun `purchases acknowledges a verified purchased one once, and not when already acknowledged`() {
        port.purchasesAnswer =
            PlayCode.OK to
            listOf(
                purchase(token = "PURCHASE-TOKEN-SECRET-1"),
                purchase(product = "taketray_yearly", acknowledged = true, autoRenewing = false, token = "PURCHASE-TOKEN-SECRET-2"),
            )

        val first = purchases()

        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg(), msg("taketray_yearly", autoRenewing = false))), first)
        assertEquals(listOf("PURCHASE-TOKEN-SECRET-1"), port.acknowledgeCalls)

        val second = purchases()

        assertEquals(first, second)
        assertEquals("acknowledged once only", listOf("PURCHASE-TOKEN-SECRET-1"), port.acknowledgeCalls)
    }

    @Test
    fun `a pending purchase is reported and not acknowledged`() {
        port.purchasesAnswer = PlayCode.OK to listOf(purchase(purchased = false, pending = true))

        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg(pending = true))), purchases())
        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg(pending = true))), purchases())
        assertEquals(emptyList<String>(), port.acknowledgeCalls)
    }

    @Test
    fun `a bad signature is dropped, not acknowledged, and the log has the count only`() {
        port.purchasesAnswer =
            PlayCode.OK to
            listOf(
                purchase(signature = FORGED, token = "PURCHASE-TOKEN-SECRET-1"),
                purchase(signature = "", purchased = false, pending = true, token = "PURCHASE-TOKEN-SECRET-2"),
                purchase(product = "taketray_yearly", token = "PURCHASE-TOKEN-SECRET-3"),
            )

        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg("taketray_yearly"))), purchases())
        assertEquals(listOf("PURCHASE-TOKEN-SECRET-3"), port.acknowledgeCalls)
        assertTrue(billingLogs().toString(), billingLogs().any { "2 dropped" in it && "signature" in it })

        // A check that throws is a failed check, never a crash.
        impl = bridge(check = { _, _ -> throw IllegalStateException("broken key") })
        assertEquals(PurchasesMsg(BillingStatusMsg.OK, emptyList()), purchases())
        assertTrue(billingLogs().toString(), billingLogs().any { "3 dropped" in it && "signature" in it })
        assertEquals("nothing more acknowledged", 1, port.acknowledgeCalls.size)
    }

    @Test
    fun `a purchase neither purchased nor pending, or of another product, is dropped and counted`() {
        port.purchasesAnswer =
            PlayCode.OK to
            listOf(
                purchase(purchased = false, pending = false, token = "PURCHASE-TOKEN-SECRET-1"),
                purchase(product = "someone_elses_product", token = "PURCHASE-TOKEN-SECRET-2"),
                purchase(product = "taketray_yearly", token = "PURCHASE-TOKEN-SECRET-3"),
            )

        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg("taketray_yearly"))), purchases())
        assertEquals(listOf("PURCHASE-TOKEN-SECRET-3"), port.acknowledgeCalls)
        assertTrue(billingLogs().toString(), billingLogs().any { "1 dropped" in it && "product" in it })
        assertTrue(billingLogs().toString(), billingLogs().any { "1 dropped" in it && "state" in it })
    }

    @Test
    fun `purchases that Play cannot answer is unavailable or error, with nothing`() {
        port.purchasesAnswer = PlayCode.BILLING_UNAVAILABLE to listOf(purchase())
        assertEquals(PurchasesMsg(BillingStatusMsg.UNAVAILABLE, emptyList()), purchases())
        for (code in listOf(PlayCode.USER_CANCELED, PlayCode.SERVICE_UNAVAILABLE, PlayCode.ERROR, PlayCode.ITEM_ALREADY_OWNED)) {
            port.purchasesAnswer = code to listOf(purchase())
            assertEquals(code.name, PurchasesMsg(BillingStatusMsg.ERROR, emptyList()), purchases())
        }
        assertEquals(emptyList<String>(), port.acknowledgeCalls)
    }

    @Test
    fun `a failed acknowledge still reports the purchase and is tried at the next query`() {
        port.purchasesAnswer = PlayCode.OK to listOf(purchase(token = "PURCHASE-TOKEN-SECRET-1"))
        port.acknowledgeAnswers += PlayCode.SERVICE_UNAVAILABLE

        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg())), purchases())
        assertEquals(1, port.acknowledgeCalls.size)
        assertTrue(billingLogs().toString(), billingLogs().any { "acknowledge failed" in it && "SERVICE_UNAVAILABLE" in it })

        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg())), purchases())
        assertEquals("tried again", 2, port.acknowledgeCalls.size)

        purchases()
        assertEquals("acknowledged by then", 2, port.acknowledgeCalls.size)
    }

    // ---- buy ----

    @Test
    fun `buy with offerId launch uses that offer's token`() {
        // No products() first: the bridge asks Play for the details once itself.
        val monthly = startBuy("taketray_monthly", "launch")
        assertEquals(1, port.productQueries.size)
        assertEquals(listOf("taketray_monthly" to MONTHLY_LAUNCH_TOKEN), port.launches)
        port.answer(PlayCode.USER_CANCELED)
        monthly.answered()

        val yearly = startBuy("taketray_yearly", "launch")
        assertEquals("the details are known now", 1, port.productQueries.size)
        assertEquals("taketray_yearly" to YEARLY_LAUNCH_TOKEN, port.launches.last())
        port.answer(PlayCode.USER_CANCELED)
        yearly.answered()
    }

    @Test
    fun `buy with offerId null uses the base plan token`() {
        products()

        val monthly = startBuy("taketray_monthly", null)
        port.answer(PlayCode.USER_CANCELED)
        monthly.answered()
        val yearly = startBuy("taketray_yearly", null)
        port.answer(PlayCode.USER_CANCELED)
        yearly.answered()

        assertEquals(listOf("taketray_monthly" to MONTHLY_BASE_TOKEN, "taketray_yearly" to YEARLY_BASE_TOKEN), port.launches)
    }

    @Test
    fun `buy completes from the listener - OK purchased, USER_CANCELED, ITEM_ALREADY_OWNED, PENDING, ERROR`() {
        products()

        // OK, purchased: checked, acknowledged and answered with the list.
        var buy = startBuy("taketray_monthly", "launch")
        assertFalse(buy.isCompleted)
        port.answer(PlayCode.OK, listOf(purchase(token = "PURCHASE-TOKEN-SECRET-1")))
        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg())), buy.answered())
        assertEquals(listOf("PURCHASE-TOKEN-SECRET-1"), port.acknowledgeCalls)

        // OK, pending: answered pending, never acknowledged.
        buy = startBuy("taketray_yearly", null)
        port.answer(PlayCode.OK, listOf(purchase(product = "taketray_yearly", purchased = false, pending = true, token = "PURCHASE-TOKEN-SECRET-2")))
        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg("taketray_yearly", pending = true))), buy.answered())
        assertEquals(listOf("PURCHASE-TOKEN-SECRET-1"), port.acknowledgeCalls)

        // OK with a forged signature: the purchase is as if Play had not reported it.
        buy = startBuy("taketray_yearly", null)
        port.answer(PlayCode.OK, listOf(purchase(product = "taketray_yearly", signature = FORGED, token = "PURCHASE-TOKEN-SECRET-3")))
        assertEquals(PurchasesMsg(BillingStatusMsg.OK, emptyList()), buy.answered())
        assertEquals(listOf("PURCHASE-TOKEN-SECRET-1"), port.acknowledgeCalls)

        val others =
            listOf(
                PlayCode.USER_CANCELED to BillingStatusMsg.USER_CANCELLED,
                PlayCode.ITEM_ALREADY_OWNED to BillingStatusMsg.ALREADY_OWNED,
                PlayCode.ERROR to BillingStatusMsg.ERROR,
                PlayCode.SERVICE_UNAVAILABLE to BillingStatusMsg.ERROR,
                PlayCode.BILLING_UNAVAILABLE to BillingStatusMsg.ERROR,
            )
        for ((code, status) in others) {
            buy = startBuy("taketray_monthly", null)
            port.answer(code, listOf(purchase(token = "PURCHASE-TOKEN-SECRET-4")))
            assertEquals(code.name, PurchasesMsg(status, emptyList()), buy.answered())
        }
        assertEquals("only the OK purchased one", 1, port.acknowledgeCalls.size)
        assertEquals("a buy's own answer is not sent to Flutter", emptyList<PurchasesMsg>(), sent)
        assertEquals("a buy's answer runs no full query", 0, port.purchaseQueries)
    }

    @Test
    fun `a launch Play refuses answers at once and frees the slot`() {
        products()
        val refusals =
            listOf(
                PlayCode.ITEM_ALREADY_OWNED to BillingStatusMsg.ALREADY_OWNED,
                PlayCode.USER_CANCELED to BillingStatusMsg.USER_CANCELLED,
                PlayCode.BILLING_UNAVAILABLE to BillingStatusMsg.ERROR,
                PlayCode.ERROR to BillingStatusMsg.ERROR,
            )
        for ((code, status) in refusals) {
            port.launchAnswer = code
            assertEquals(code.name, PurchasesMsg(status, emptyList()), buyNow("taketray_monthly", null))
        }

        port.launchAnswer = PlayCode.OK
        val buy = startBuy("taketray_monthly", null)
        assertFalse("a new buy waits again", buy.isCompleted)
        port.answer(PlayCode.USER_CANCELED)
        buy.answered()
    }

    @Test
    fun `buy of an unknown offer launches nothing and answers error`() {
        val error = PurchasesMsg(BillingStatusMsg.ERROR, emptyList())

        assertEquals(error, buyNow("taketray_monthly", "winback"))
        assertEquals(error, buyNow("someone_elses_product", null))
        assertEquals("details are asked once, then known", 1, port.productQueries.size)

        // A product with no base plan in Play's answer.
        port.productsAnswer = PlayCode.OK to listOf(MONTHLY.copy(offers = MONTHLY.offers.filter { it.offerId != null }))
        impl = bridge()
        assertEquals(error, buyNow("taketray_monthly", null))

        // Play cannot give the details.
        port.productsAnswer = PlayCode.BILLING_UNAVAILABLE to emptyList()
        impl = bridge()
        assertEquals(error, buyNow("taketray_monthly", "launch"))

        assertEquals(emptyList<Pair<String, String>>(), port.launches)
    }

    @Test
    fun `a second buy while one waits answers busy and launches nothing`() {
        products()
        val first = startBuy("taketray_monthly", "launch")

        assertEquals(PurchasesMsg(BillingStatusMsg.BUSY, emptyList()), buyNow("taketray_yearly", null))
        assertEquals(PurchasesMsg(BillingStatusMsg.BUSY, emptyList()), buyNow("taketray_monthly", "launch"))
        assertEquals(1, port.launches.size)

        port.answer(PlayCode.OK, listOf(purchase()))
        assertEquals(PurchasesMsg(BillingStatusMsg.OK, listOf(msg())), first.answered())

        val next = startBuy("taketray_yearly", null)
        assertEquals("the slot is free again", 2, port.launches.size)
        port.answer(PlayCode.USER_CANCELED)
        next.answered()
    }

    @Test
    fun `the host gone fails a waiting buy with no-activity`() {
        products()
        val waiting = startBuy("taketray_monthly", null)

        impl.onHostGone()

        assertTrue(waiting.isCompleted)
        assertEquals("no-activity", runCatching { runBlocking { waiting.await() } }.billingCode())
        assertEquals("no-activity", runCatching { runBlocking { impl.buy("taketray_monthly", null) } }.billingCode())
        assertEquals(1, port.launches.size)

        // Play's late answer goes nowhere: no listener is left.
        assertEquals(null, port.updates)

        // A bridge made with no activity says the same.
        impl = bridge(host = null)
        assertEquals("no-activity", runCatching { runBlocking { impl.buy("taketray_monthly", null) } }.billingCode())
    }

    @Test
    fun `the host gone keeps another bridge's listener`() {
        val next = bridge()
        val listener = port.updates

        impl.onHostGone()

        assertTrue("the newer bridge still listens", port.updates === listener)
        next.onHostGone()
        assertEquals(null, port.updates)
    }

    // ---- outside a buy ----

    @Test
    fun `a listener call outside buy sends a full checked list to Flutter`() {
        port.purchasesAnswer =
            PlayCode.OK to
            listOf(
                purchase(token = "PURCHASE-TOKEN-SECRET-1"),
                purchase(signature = FORGED, token = "PURCHASE-TOKEN-SECRET-2"),
                purchase(product = "taketray_yearly", purchased = false, pending = true, token = "PURCHASE-TOKEN-SECRET-3"),
            )

        // Play's listener reports only what changed; the bridge asks for the whole list.
        port.answer(PlayCode.OK, listOf(purchase(product = "taketray_yearly", purchased = false, pending = true, token = "PURCHASE-TOKEN-SECRET-3")))

        assertEquals(1, port.purchaseQueries)
        assertEquals(listOf(PurchasesMsg(BillingStatusMsg.OK, listOf(msg(), msg("taketray_yearly", pending = true)))), sent)
        assertEquals(listOf("PURCHASE-TOKEN-SECRET-1"), port.acknowledgeCalls)

        // Any listener call, whatever its code.
        port.answer(PlayCode.ERROR)
        assertEquals(2, sent.size)
    }

    @Test
    fun `onHostResumed shows in-app messages, a status update sends a fresh list`() {
        impl.onHostResumed(activity)
        assertEquals(1, port.inAppMessageCalls)
        assertEquals(emptyList<PurchasesMsg>(), sent)

        port.purchasesAnswer = PlayCode.OK to listOf(purchase(autoRenewing = false))
        port.statusUpdate()

        assertEquals(listOf(PurchasesMsg(BillingStatusMsg.OK, listOf(msg(autoRenewing = false)))), sent)

        impl.onHostResumed(activity)
        assertEquals("shown again at each resume", 2, port.inAppMessageCalls)
    }

    @Test
    fun `a send that fails is logged by class name and dropped`() {
        impl = BillingHostApiImpl(activity, port, TestCheck(), send = { throw BillingError("channel-error", "no Dart side") }, scope = scope)
        port.answer(PlayCode.OK)
        assertTrue(billingLogs().toString(), billingLogs().any { "not delivered" in it && "BillingError" in it })
    }

    @Test
    fun `no log line holds a token, JSON, a signature or an order id`() {
        port.purchasesAnswer =
            PlayCode.OK to
            listOf(
                purchase(token = "PURCHASE-TOKEN-SECRET-1"),
                purchase(signature = FORGED, token = "PURCHASE-TOKEN-SECRET-2"),
                purchase(product = "taketray_yearly", purchased = false, pending = true, token = "PURCHASE-TOKEN-SECRET-3"),
                purchase(product = "someone_elses_product", token = "PURCHASE-TOKEN-SECRET-4"),
            )
        port.acknowledgeAnswers += PlayCode.ERROR

        products()
        purchases()
        purchases()
        val buy = startBuy("taketray_monthly", "launch")
        port.answer(PlayCode.OK, listOf(purchase(token = "PURCHASE-TOKEN-SECRET-5")))
        buy.answered()
        buyNow("taketray_monthly", "winback")
        port.answer(PlayCode.OK, listOf(purchase(token = "PURCHASE-TOKEN-SECRET-6")))
        impl.onHostResumed(activity)
        port.statusUpdate()
        startBuy("taketray_yearly", null)
        impl.onHostGone()

        val lines = ShadowLog.getLogsForTag("TakeTrayBilling")
        assertTrue("the paths above log something", lines.size >= 8)
        // The scan itself is noSecretInLogs, run after every test.
        noSecretInLogs()
    }

    /** The code of the [BillingError] this failed with; null when it did not fail with one. */
    private fun Result<*>.billingCode(): String? = (exceptionOrNull() as? BillingError)?.code

    private companion object {
        /** What must never be in a log line: tokens, JSON, signatures, order and account ids (D-10). */
        val SECRETS =
            listOf(
                "SECRET",
                "GPA.",
                "{",
                "\"",
                "purchaseToken",
                FakePlayPort.GOOD,
                MONTHLY_BASE_TOKEN,
                MONTHLY_LAUNCH_TOKEN,
                YEARLY_BASE_TOKEN,
                YEARLY_LAUNCH_TOKEN,
            )
    }
}
