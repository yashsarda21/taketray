package app.taketray

import android.app.Activity
import android.app.Application
import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import app.taketray.billing.PlayCode
import app.taketray.billing.PlayPurchase
import app.taketray.billing.PlayRecurrence
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf

/**
 * TakeTray Dev's fake Google Play (D-231): a [PlayPort] that lives in
 * SharedPreferences, so what a test (or a person on the phone) sets
 * survives a restart. Nothing of it may reach the release build.
 */
@RunWith(RobolectricTestRunner::class)
class FakeGooglePlayTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()
    private lateinit var fake: FakeGooglePlay
    private lateinit var activity: Activity
    private val heard = mutableListOf<Pair<PlayCode, List<PlayPurchase>>>()

    @Before
    fun setUp() {
        app.getSharedPreferences("fake_google_play", Context.MODE_PRIVATE).edit().clear().commit()
        fake = FakeGooglePlay(app)
        activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        fake.updates = { code, purchases -> heard += code to purchases }
    }

    private fun purchases() = runBlocking { fake.purchases() }

    private fun launch(
        product: String,
        token: String,
    ) = fake.launch(activity, product, token)

    private fun idle(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(ms, TimeUnit.MILLISECONDS)

    private fun launchToken(product: String): String {
        val offers = runBlocking { fake.products(listOf(product)) }.second.single().offers
        return offers.first().offerToken
    }

    @Test
    fun `the default fake - both products with launch offers, nothing owned`() {
        val (code, products) = runBlocking { fake.products(listOf("taketray_monthly", "taketray_yearly")) }

        assertEquals(PlayCode.OK, code)
        assertEquals(listOf("taketray_monthly", "taketray_yearly"), products.map { it.productId })
        for (product in products) {
            // Play lists the launch offer first, then the base plan.
            assertEquals(listOf("launch", null), product.offers.map { it.offerId })
            assertTrue(product.offers.all { offer -> offer.offerToken.isNotEmpty() })
        }
        val monthly = products[0].offers
        val yearly = products[1].offers
        // The design's prices, in micros, INR (R15-9's shape: a finite discounted phase, then the base plan).
        assertEquals(
            listOf(129_000_000L to 12, 149_000_000L to 0),
            monthly[0].phases.map { it.priceMicros to it.cycles },
        )
        assertEquals(listOf("P1M", "P1M"), monthly[0].phases.map { it.period })
        assertEquals(listOf(PlayRecurrence.FINITE, PlayRecurrence.INFINITE), monthly[0].phases.map { it.recurrence })
        assertEquals(listOf(149_000_000L to 0), monthly[1].phases.map { it.priceMicros to it.cycles })
        assertEquals(
            listOf(899_000_000L to 1, 1_199_000_000L to 0),
            yearly[0].phases.map { it.priceMicros to it.cycles },
        )
        assertEquals(listOf("P1Y", "P1Y"), yearly[0].phases.map { it.period })
        assertEquals(listOf(1_199_000_000L to 0), yearly[1].phases.map { it.priceMicros to it.cycles })
        assertTrue(products.flatMap { it.offers }.flatMap { it.phases }.all { it.currency == "INR" })
        assertEquals(PlayCode.OK to emptyList<PlayPurchase>(), purchases())
    }

    @Test
    fun `an ask for one product answers only that one`() {
        val (_, products) = runBlocking { fake.products(listOf("taketray_yearly", "other")) }
        assertEquals(listOf("taketray_yearly"), products.map { it.productId })
    }

    @Test
    fun `an offer the person is not eligible for is left out, per product`() {
        fake.monthlyOffer = false
        val (_, products) = runBlocking { fake.products(listOf("taketray_monthly", "taketray_yearly")) }
        assertEquals(listOf(null), products[0].offers.map { it.offerId })
        assertEquals(listOf("launch", null), products[1].offers.map { it.offerId })

        fake.monthlyOffer = true
        fake.yearlyOffer = false
        val (_, again) = runBlocking { fake.products(listOf("taketray_monthly", "taketray_yearly")) }
        assertEquals(listOf("launch", null), again[0].offers.map { it.offerId })
        assertEquals(listOf(null), again[1].offers.map { it.offerId })
    }

    @Test
    fun `owned yearly, renewing - purchases has one purchased, unacknowledged at first`() {
        fake.owned = FakeGooglePlay.Owned.YEARLY

        val (code, list) = purchases()

        assertEquals(PlayCode.OK, code)
        val one = list.single()
        assertEquals(listOf("taketray_yearly"), one.productIds)
        assertTrue(one.purchased)
        assertFalse(one.pending)
        assertTrue(one.autoRenewing)
        assertFalse(one.acknowledged)
        assertTrue(one.purchaseTimeMs > 0)
        assertTrue(fake.acknowledged.isEmpty())

        // Acknowledged as the bridge does: the next query says so.
        assertEquals(PlayCode.OK, runBlocking { fake.acknowledge(one.token) })
        assertEquals(listOf("taketray_yearly"), fake.acknowledged)
        assertTrue(purchases().second.single().acknowledged)
    }

    @Test
    fun `owned monthly, not renewing, is cancelled but still purchased`() {
        fake.owned = FakeGooglePlay.Owned.MONTHLY
        fake.autoRenewing = false

        val one = purchases().second.single()

        assertEquals(listOf("taketray_monthly"), one.productIds)
        assertTrue(one.purchased)
        assertFalse(one.autoRenewing)
    }

    @Test
    fun `pending - the purchase is pending, not purchased, and never acknowledged`() {
        fake.owned = FakeGooglePlay.Owned.MONTHLY
        fake.pending = true

        val one = purchases().second.single()

        assertTrue(one.pending)
        assertFalse(one.purchased)
        assertFalse(one.acknowledged)
        assertEquals(PlayCode.OK, runBlocking { fake.acknowledge(one.token) })
        assertTrue("a pending purchase is not acknowledged", fake.acknowledged.isEmpty())
        assertFalse(purchases().second.single().acknowledged)
    }

    @Test
    fun `pending with nothing owned is no purchase`() {
        fake.pending = true
        assertEquals(PlayCode.OK to emptyList<PlayPurchase>(), purchases())
    }

    @Test
    fun `a new purchase is unacknowledged again, and none owned forgets the old`() {
        fake.owned = FakeGooglePlay.Owned.MONTHLY
        runBlocking { fake.acknowledge(purchases().second.single().token) }
        assertEquals(listOf("taketray_monthly"), fake.acknowledged)

        fake.owned = FakeGooglePlay.Owned.NONE
        assertTrue(fake.acknowledged.isEmpty())
        fake.owned = FakeGooglePlay.Owned.MONTHLY
        assertFalse(purchases().second.single().acknowledged)
    }

    @Test
    fun `unreachable - every call BILLING_UNAVAILABLE`() {
        fake.owned = FakeGooglePlay.Owned.YEARLY
        fake.reachable = false

        assertEquals(PlayCode.BILLING_UNAVAILABLE to emptyList<Any>(), runBlocking { fake.products(listOf("taketray_monthly")) })
        assertEquals(PlayCode.BILLING_UNAVAILABLE to emptyList<Any>(), purchases())
        assertEquals(PlayCode.BILLING_UNAVAILABLE, runBlocking { fake.acknowledge("anything") })
        assertEquals(PlayCode.BILLING_UNAVAILABLE, launch("taketray_yearly", "anything"))
        idle(1_000)
        assertTrue("an unreachable Play opens no sheet and answers nothing later", heard.isEmpty())

        fake.reachable = true
        assertEquals(PlayCode.OK, purchases().first)
    }

    @Test
    fun `launch blocks the sheet for 400 ms, then answers through updates`() {
        val token = launchToken("taketray_yearly")

        assertEquals(PlayCode.OK, launch("taketray_yearly", token))
        assertEquals(400L, FakeGooglePlay.LAUNCH_DELAY_MS)
        idle(399)
        assertTrue("nothing before 400 ms", heard.isEmpty())
        idle(1)
        assertEquals(1, heard.size)
    }

    @Test
    fun `next buy success - the plan is owned, purchased and unacknowledged`() {
        val token = launchToken("taketray_yearly")
        launch("taketray_yearly", token)
        idle(400)

        val (code, list) = heard.single()
        assertEquals(PlayCode.OK, code)
        val one = list.single()
        assertEquals(listOf("taketray_yearly"), one.productIds)
        assertTrue(one.purchased)
        assertFalse(one.acknowledged)
        assertEquals(FakeGooglePlay.Owned.YEARLY, fake.owned)
        assertEquals(one, purchases().second.single())
    }

    @Test
    fun `next buy cancel - USER_CANCELED, nothing owned`() {
        fake.nextBuy = FakeGooglePlay.NextBuy.CANCEL
        launch("taketray_monthly", launchToken("taketray_monthly"))
        idle(400)

        assertEquals(listOf(PlayCode.USER_CANCELED to emptyList<PlayPurchase>()), heard)
        assertEquals(FakeGooglePlay.Owned.NONE, fake.owned)
    }

    @Test
    fun `next buy error - ERROR, nothing owned`() {
        fake.nextBuy = FakeGooglePlay.NextBuy.ERROR
        launch("taketray_monthly", launchToken("taketray_monthly"))
        idle(400)

        assertEquals(listOf(PlayCode.ERROR to emptyList<PlayPurchase>()), heard)
        assertEquals(FakeGooglePlay.Owned.NONE, fake.owned)
    }

    @Test
    fun `next buy already owned - ITEM_ALREADY_OWNED, ownership as it was`() {
        fake.owned = FakeGooglePlay.Owned.MONTHLY
        fake.nextBuy = FakeGooglePlay.NextBuy.ALREADY_OWNED
        launch("taketray_yearly", launchToken("taketray_yearly"))
        idle(400)

        assertEquals(listOf(PlayCode.ITEM_ALREADY_OWNED to emptyList<PlayPurchase>()), heard)
        assertEquals(FakeGooglePlay.Owned.MONTHLY, fake.owned)
    }

    @Test
    fun `next buy pending - OK with a pending purchase, owned and pending`() {
        fake.nextBuy = FakeGooglePlay.NextBuy.PENDING
        launch("taketray_monthly", launchToken("taketray_monthly"))
        idle(400)

        val (code, list) = heard.single()
        assertEquals(PlayCode.OK, code)
        assertTrue(list.single().pending)
        assertFalse(list.single().purchased)
        assertEquals(FakeGooglePlay.Owned.MONTHLY, fake.owned)
        assertTrue(fake.pending)
    }

    @Test
    fun `a next buy answers once, then the fake buys normally again`() {
        fake.nextBuy = FakeGooglePlay.NextBuy.CANCEL
        launch("taketray_monthly", launchToken("taketray_monthly"))
        idle(400)
        assertEquals(FakeGooglePlay.NextBuy.SUCCESS, fake.nextBuy)

        launch("taketray_monthly", launchToken("taketray_monthly"))
        idle(400)
        assertEquals(PlayCode.OK, heard.last().first)
        assertEquals(FakeGooglePlay.Owned.MONTHLY, fake.owned)
    }

    @Test
    fun `the base plan token buys the same product, and an unknown product is ERROR with no sheet`() {
        // The base plan's token buys the same product.
        val products = runBlocking { fake.products(listOf("taketray_yearly")) }.second.single()
        val base = products.offers.single { it.offerId == null }.offerToken
        launch("taketray_yearly", base)
        idle(400)
        assertEquals(FakeGooglePlay.Owned.YEARLY, fake.owned)

        // An unknown product is Play's DEVELOPER_ERROR: ERROR, and no sheet.
        fake.owned = FakeGooglePlay.Owned.NONE
        heard.clear()
        assertEquals(PlayCode.ERROR, launch("nonsense", "x"))
        idle(1_000)
        assertTrue(heard.isEmpty())
    }

    @Test
    fun `completePending turns the purchase into purchased and fires updates`() {
        fake.owned = FakeGooglePlay.Owned.YEARLY
        fake.pending = true

        fake.completePending()

        assertFalse(fake.pending)
        val (code, list) = heard.single()
        assertEquals(PlayCode.OK, code)
        assertTrue(list.single().purchased)
        assertFalse(list.single().pending)
        assertTrue(purchases().second.single().purchased)
    }

    @Test
    fun `completePending with nothing pending changes nothing and fires nothing`() {
        fake.completePending()
        fake.owned = FakeGooglePlay.Owned.MONTHLY
        fake.completePending()

        assertTrue(heard.isEmpty())
        assertTrue(purchases().second.single().purchased)
    }

    @Test
    fun `the state survives a new instance (SharedPreferences)`() {
        fake.owned = FakeGooglePlay.Owned.YEARLY
        runBlocking { fake.acknowledge(purchases().second.single().token) }
        fake.autoRenewing = false
        fake.monthlyOffer = false
        fake.yearlyOffer = false
        fake.reachable = false
        fake.pending = true
        fake.nextBuy = FakeGooglePlay.NextBuy.ALREADY_OWNED

        val again = FakeGooglePlay(app)

        assertEquals(FakeGooglePlay.Owned.YEARLY, again.owned)
        assertTrue(again.pending)
        assertFalse(again.autoRenewing)
        assertFalse(again.monthlyOffer)
        assertFalse(again.yearlyOffer)
        assertFalse(again.reachable)
        assertEquals(FakeGooglePlay.NextBuy.ALREADY_OWNED, again.nextBuy)
        assertEquals(listOf("taketray_yearly"), again.acknowledged)
    }

    @Test
    fun `reset puts everything back to the defaults, in memory and stored`() {
        fake.owned = FakeGooglePlay.Owned.MONTHLY
        fake.pending = true
        fake.autoRenewing = false
        fake.monthlyOffer = false
        fake.yearlyOffer = false
        fake.reachable = false
        fake.nextBuy = FakeGooglePlay.NextBuy.ERROR

        fake.reset()

        for (f in listOf(fake, FakeGooglePlay(app))) {
            assertEquals(FakeGooglePlay.Owned.NONE, f.owned)
            assertFalse(f.pending)
            assertTrue(f.autoRenewing)
            assertTrue(f.monthlyOffer)
            assertTrue(f.yearlyOffer)
            assertTrue(f.reachable)
            assertEquals(FakeGooglePlay.NextBuy.SUCCESS, f.nextBuy)
            assertTrue(f.acknowledged.isEmpty())
        }
    }

    @Test
    fun `an unreadable stored value reads as the default`() {
        app.getSharedPreferences("fake_google_play", Context.MODE_PRIVATE).edit()
            .putString("owned", "gold").putString("nextBuy", "explode").commit()

        val broken = FakeGooglePlay(app)

        assertEquals(FakeGooglePlay.Owned.NONE, broken.owned)
        assertEquals(FakeGooglePlay.NextBuy.SUCCESS, broken.nextBuy)
    }

    @Test
    fun `the process has one fake, the same for every caller`() {
        assertSame(FakeGooglePlay.shared(app), FakeGooglePlay.shared(app))
        assertSame(FakeGooglePlay.shared(app), FakeGooglePlay.shared(activity))
    }

    @Test
    fun `purchases from the fake are unsigned, and TrustingCheck trusts them`() {
        fake.owned = FakeGooglePlay.Owned.YEARLY
        val one = purchases().second.single()

        assertTrue(TrustingCheck.verify(one.originalJson, one.signature))
        assertTrue(TrustingCheck.verify("", ""))
    }

    @Test
    fun `showInAppMessages is harmless on the fake - it never reports a change`() {
        var changed = false
        fake.showInAppMessages(activity) { changed = true }
        idle(1_000)
        assertFalse(changed)
    }
}
