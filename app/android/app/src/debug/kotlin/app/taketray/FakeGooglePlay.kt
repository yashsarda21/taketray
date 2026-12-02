package app.taketray

import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.util.Log
import app.taketray.billing.PlayCode
import app.taketray.billing.PlayOffer
import app.taketray.billing.PlayPhase
import app.taketray.billing.PlayPort
import app.taketray.billing.PlayProduct
import app.taketray.billing.PlayPurchase
import app.taketray.billing.PlayRecurrence
import app.taketray.billing.PurchaseCheck

/**
 * TakeTray Dev's Google Play (D-231, R15-12): a [PlayPort] with no Play behind
 * it, so the debug build (`app.taketray.dev`) can show every state of the
 * free week and the subscription on any phone, signed in or not. It lives in
 * the SharedPreferences file `fake_google_play`, so what is set survives a
 * restart of the app; `pm clear` (or [reset]) puts it back. The release and
 * profile builds have none of this, and `tool/check_release_permissions`
 * fails if the release dex holds it.
 *
 * What it holds, each switch read from the file at every use (so the
 * channel, the bridge and a new instance always agree):
 *
 * - [owned]: the plan the person has, [Owned.NONE] for none. Setting a
 *   different plan is a new purchase, unacknowledged again ([acknowledged]);
 * - [pending]: the owned purchase is a payment Google Play is still waiting
 *   for (UPI Autopay): pending, never purchased, never acknowledged;
 *   [completePending] makes it purchased and fires [updates];
 * - [autoRenewing]: false is a cancelled plan that has not run out;
 * - [monthlyOffer] and [yearlyOffer]: whether the launch offer is offered
 *   for that product (Play offers it per product, R15-10);
 * - [reachable]: false makes every call answer BILLING_UNAVAILABLE;
 * - [nextBuy]: how the next Subscribe ends, once (then [NextBuy.SUCCESS]).
 *
 * The product details carry the design's prices (monthly 149, launch 129 for
 * 12 months; yearly 1,199, launch 899 for the first year), in micros, INR,
 * in the shape R15-9 reads. [launch] answers through [updates] after
 * [LAUNCH_DELAY_MS], as Play does when the person finishes its sheet, so
 * "Opening Google Play..." can be seen. Everything runs on the main thread.
 *
 * Purchases from the fake are unsigned; [TrustingCheck] trusts them.
 */
class FakeGooglePlay(
    context: Context,
) : PlayPort {
    enum class Owned { NONE, MONTHLY, YEARLY }

    enum class NextBuy { SUCCESS, CANCEL, ERROR, PENDING, ALREADY_OWNED }

    private val prefs: SharedPreferences = context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
    private val main = Handler(Looper.getMainLooper())

    override var updates: ((PlayCode, List<PlayPurchase>) -> Unit)? = null

    var owned: Owned
        get() = enumOf(KEY_OWNED, Owned.NONE)
        set(value) {
            val editor = prefs.edit().putString(KEY_OWNED, value.name)
            // A different plan is a new purchase, unacknowledged again.
            if (value != owned) {
                editor.putLong(KEY_TIME, System.currentTimeMillis())
                editor.putStringSet(KEY_ACKNOWLEDGED, emptySet())
            }
            editor.apply()
        }

    var pending: Boolean
        get() = prefs.getBoolean(KEY_PENDING, false)
        set(value) = prefs.edit().putBoolean(KEY_PENDING, value).apply()

    var autoRenewing: Boolean
        get() = prefs.getBoolean(KEY_AUTO_RENEWING, true)
        set(value) = prefs.edit().putBoolean(KEY_AUTO_RENEWING, value).apply()

    /** Whether the launch offer is offered for the monthly plan. */
    var monthlyOffer: Boolean
        get() = prefs.getBoolean(KEY_MONTHLY_OFFER, true)
        set(value) = prefs.edit().putBoolean(KEY_MONTHLY_OFFER, value).apply()

    /** Whether the launch offer is offered for the yearly plan. */
    var yearlyOffer: Boolean
        get() = prefs.getBoolean(KEY_YEARLY_OFFER, true)
        set(value) = prefs.edit().putBoolean(KEY_YEARLY_OFFER, value).apply()

    /** False: every call answers BILLING_UNAVAILABLE and no sheet opens. */
    var reachable: Boolean
        get() = prefs.getBoolean(KEY_REACHABLE, true)
        set(value) = prefs.edit().putBoolean(KEY_REACHABLE, value).apply()

    /** How the next [launch] ends; it goes back to [NextBuy.SUCCESS] when it has. */
    var nextBuy: NextBuy
        get() = enumOf(KEY_NEXT_BUY, NextBuy.SUCCESS)
        set(value) = prefs.edit().putString(KEY_NEXT_BUY, value.name).apply()

    /** The product ids of the purchases acknowledged so far, sorted (for tests). */
    val acknowledged: List<String>
        get() = prefs.getStringSet(KEY_ACKNOWLEDGED, emptySet()).orEmpty().sorted()

    /** Everything back to its default, as `pm clear` does. Fires nothing. */
    fun reset() {
        prefs.edit().clear().apply()
    }

    /** The pending payment goes through: the purchase is purchased, and [updates] fires. */
    fun completePending() {
        if (owned == Owned.NONE || !pending) return
        pending = false
        Log.i(TAG, "completePending: ${productOf(owned)} is purchased")
        updates?.invoke(PlayCode.OK, currentPurchases())
    }

    override suspend fun products(ids: List<String>): Pair<PlayCode, List<PlayProduct>> {
        if (!reachable) return PlayCode.BILLING_UNAVAILABLE to emptyList()
        val all = listOf(product(MONTHLY, monthlyOffer), product(YEARLY, yearlyOffer))
        return PlayCode.OK to all.filter { it.productId in ids }
    }

    override suspend fun purchases(): Pair<PlayCode, List<PlayPurchase>> {
        if (!reachable) return PlayCode.BILLING_UNAVAILABLE to emptyList()
        return PlayCode.OK to currentPurchases()
    }

    override fun launch(
        activity: Activity,
        productId: String,
        offerToken: String,
    ): PlayCode {
        if (!reachable) return PlayCode.BILLING_UNAVAILABLE
        if (productId != MONTHLY && productId != YEARLY) return PlayCode.ERROR
        val ending = nextBuy
        nextBuy = NextBuy.SUCCESS
        Log.i(TAG, "launch: ${nameOf(productId)}, the sheet will end as $ending")
        main.postDelayed({ finishBuy(ending, productId) }, LAUNCH_DELAY_MS)
        return PlayCode.OK
    }

    override suspend fun acknowledge(token: String): PlayCode {
        if (!reachable) return PlayCode.BILLING_UNAVAILABLE
        val purchase = currentPurchases().firstOrNull { it.token == token } ?: return PlayCode.ERROR
        // Play refuses a pending purchase; the bridge never asks for one.
        if (purchase.purchased) {
            val now = prefs.getStringSet(KEY_ACKNOWLEDGED, emptySet()).orEmpty() + purchase.productIds
            prefs.edit().putStringSet(KEY_ACKNOWLEDGED, now).apply()
        }
        return PlayCode.OK
    }

    /** The fake has no in-app messages: nothing ever changes a subscription. */
    override fun showInAppMessages(
        activity: Activity,
        onStatusUpdated: () -> Unit,
    ) {}

    /** The person finished (or left) Play's sheet: answer as Play's listener does. */
    private fun finishBuy(
        ending: NextBuy,
        productId: String,
    ) {
        when (ending) {
            NextBuy.SUCCESS -> {
                buy(productId, pending = false)
                updates?.invoke(PlayCode.OK, currentPurchases())
            }
            NextBuy.PENDING -> {
                buy(productId, pending = true)
                updates?.invoke(PlayCode.OK, currentPurchases())
            }
            NextBuy.CANCEL -> updates?.invoke(PlayCode.USER_CANCELED, emptyList())
            NextBuy.ERROR -> updates?.invoke(PlayCode.ERROR, emptyList())
            NextBuy.ALREADY_OWNED -> updates?.invoke(PlayCode.ITEM_ALREADY_OWNED, emptyList())
        }
    }

    /** A new purchase of [productId]: unacknowledged, bought now. */
    private fun buy(
        productId: String,
        pending: Boolean,
    ) {
        prefs
            .edit()
            .putString(KEY_OWNED, if (productId == YEARLY) Owned.YEARLY.name else Owned.MONTHLY.name)
            .putBoolean(KEY_PENDING, pending)
            .putLong(KEY_TIME, System.currentTimeMillis())
            .putStringSet(KEY_ACKNOWLEDGED, emptySet())
            .apply()
    }

    private fun currentPurchases(): List<PlayPurchase> {
        val plan = owned
        if (plan == Owned.NONE) return emptyList()
        val productId = productOf(plan)
        val isPending = pending
        val time = prefs.getLong(KEY_TIME, System.currentTimeMillis())
        return listOf(
            PlayPurchase(
                productIds = listOf(productId),
                purchased = !isPending,
                pending = isPending,
                autoRenewing = autoRenewing,
                acknowledged = !isPending && productId in acknowledged,
                purchaseTimeMs = time,
                token = "fake-token-$productId",
                originalJson = """{"productId":"$productId","purchaseTime":$time}""",
                signature = "",
            ),
        )
    }

    private inline fun <reified E : Enum<E>> enumOf(
        key: String,
        default: E,
    ): E {
        val name = prefs.getString(key, null)
        return enumValues<E>().firstOrNull { it.name == name } ?: default
    }

    companion object {
        /** The SharedPreferences file (`pm clear app.taketray.dev` removes it). */
        const val FILE = "fake_google_play"

        /** How long the fake's sheet stays up before it answers (so "Opening Google Play..." is seen). */
        const val LAUNCH_DELAY_MS = 400L

        private const val TAG = "TakeTrayFakePlay"
        private const val MONTHLY = "taketray_monthly"
        private const val YEARLY = "taketray_yearly"

        private const val KEY_OWNED = "owned"
        private const val KEY_PENDING = "pending"
        private const val KEY_AUTO_RENEWING = "autoRenewing"
        private const val KEY_MONTHLY_OFFER = "monthlyOffer"
        private const val KEY_YEARLY_OFFER = "yearlyOffer"
        private const val KEY_REACHABLE = "reachable"
        private const val KEY_NEXT_BUY = "nextBuy"
        private const val KEY_ACKNOWLEDGED = "acknowledged"
        private const val KEY_TIME = "purchaseTime"

        @Volatile private var shared: FakeGooglePlay? = null

        /**
         * The process's one fake (P12): the billing bridge and the debug
         * channel must hold the same instance, as the real Play client is
         * process-wide ([app.taketray.billing.PlayBilling]).
         */
        fun shared(context: Context): FakeGooglePlay =
            shared ?: synchronized(this) {
                shared ?: FakeGooglePlay(context.applicationContext).also { shared = it }
            }

        private fun productOf(plan: Owned) = if (plan == Owned.YEARLY) YEARLY else MONTHLY

        private fun nameOf(productId: String) = if (productId == YEARLY) "yearly" else "monthly"

        // Play's `ProductDetails` for the two products, the launch offer first
        // when offered, then the base plan (R15-9's shape: a finite discounted
        // phase of the base plan's period, then the base plan's own price).
        private fun product(
            productId: String,
            launchOffer: Boolean,
        ): PlayProduct {
            val monthly = productId == MONTHLY
            val period = if (monthly) "P1M" else "P1Y"
            val regular = if (monthly) 149_000_000L else 1_199_000_000L
            val launch = if (monthly) 129_000_000L else 899_000_000L
            val launchCycles = if (monthly) 12 else 1
            val base = if (monthly) "monthly" else "yearly"
            val offers = mutableListOf<PlayOffer>()
            if (launchOffer) {
                offers +=
                    PlayOffer(
                        base,
                        "launch",
                        "fake-offer-$base-launch",
                        listOf(
                            PlayPhase(launch, "INR", period, launchCycles, PlayRecurrence.FINITE),
                            PlayPhase(regular, "INR", period, 0, PlayRecurrence.INFINITE),
                        ),
                    )
            }
            offers +=
                PlayOffer(
                    base,
                    null,
                    "fake-offer-$base-base",
                    listOf(PlayPhase(regular, "INR", period, 0, PlayRecurrence.INFINITE)),
                )
            return PlayProduct(productId, offers)
        }
    }
}

/** Purchases from the fake are unsigned: TakeTray Dev only (D-231). */
object TrustingCheck : PurchaseCheck {
    override fun verify(
        originalJson: String,
        signature: String,
    ): Boolean = true
}
