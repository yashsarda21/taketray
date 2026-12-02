package app.taketray.billing

import android.app.Activity
import android.util.Log
import app.taketray.bridge.failureMessage
import app.taketray.bridge.guardedWith
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * The Kotlin side of the billing bridge (D-229): Google Play through
 * [PlayPort] (R15-2), checked before anything reaches Dart. One is made per
 * Flutter engine (per activity); the port is process-wide ([PlayBilling]).
 *
 * - **Products:** `taketray_monthly` and `taketray_yearly` with every offer
 *   Play returned. The offer tokens stay here for [buy] (R15-3).
 * - **The checks** ([checked]), for [purchases] and a buy's answer: a
 *   purchase whose signature fails is dropped (only the count is logged); one
 *   of another product, or neither purchased nor pending, is dropped too; a
 *   purchased one not yet acknowledged is acknowledged (Play refunds it after
 *   3 days otherwise), and a failed acknowledge is logged by code and tried
 *   again at the next query; a pending one is reported and never
 *   acknowledged. So every [PurchaseMsg] is verified, and `pending` false
 *   means a verified PURCHASED one (R15-5).
 * - **Buy:** one at a time; it answers when Play's listener does. A listener
 *   call outside a buy, or an in-app message that updated a subscription,
 *   sends a full checked list through [send] (`BillingFlutterApi`).
 *
 * Errors: `no-activity` once the activity is gone; anything unexpected is
 * `native-error` with the method and the class name only. Logs (tag
 * `TakeTrayBilling`) say the method, the status, product names and counts,
 * never a token, purchase JSON, a signature, an order id or an account (D-10).
 *
 * Everything runs on the main thread: Pigeon's handlers, Play's listeners and
 * [scope] (a test passes its own).
 */
class BillingHostApiImpl(
    activity: Activity?,
    private val port: PlayPort,
    private val check: PurchaseCheck,
    private val send: suspend (PurchasesMsg) -> Unit,
    private val scope: CoroutineScope = MainScope(),
) : BillingHostApi {
    /** Null once the activity is gone ([onHostGone]). */
    private var activity: Activity? = activity

    /** The products Play last returned, with their offer tokens; null until Play first answered. */
    private var known: List<PlayProduct>? = null

    /** The buy waiting for Play's listener, if any. */
    private var waiting: CompletableDeferred<PurchasesMsg>? = null

    private val listener: (PlayCode, List<PlayPurchase>) -> Unit = { code, purchases -> onPlayUpdate(code, purchases) }

    init {
        port.updates = listener
    }

    override suspend fun products(): ProductsMsg =
        guardedWith("products", ::billingFailure) {
            val (code, products) = port.products(PRODUCT_IDS)
            if (code != PlayCode.OK) {
                Log.i(TAG, "products: ${statusOf(code)}, Play answered $code")
                return@guardedWith ProductsMsg(statusOf(code), emptyList())
            }
            val ours = products.filter { it.productId in PRODUCT_IDS }
            known = ours
            Log.i(TAG, "products: ok, ${ours.map { nameOf(it.productId) }}, ${ours.sumOf { it.offers.size }} offers")
            ProductsMsg(BillingStatusMsg.OK, ours.map { it.toMsg() })
        }

    override suspend fun purchases(): PurchasesMsg = guardedWith("purchases", ::billingFailure) { query("purchases") }

    override suspend fun buy(
        productId: String,
        offerId: String?,
    ): PurchasesMsg =
        guardedWith("buy", ::billingFailure) {
            val name = nameOf(productId)
            if (waiting != null) {
                Log.i(TAG, "buy: $name, busy; nothing launched")
                return@guardedWith PurchasesMsg(BillingStatusMsg.BUSY, emptyList())
            }
            if (activity == null) throw noActivity()
            // The slot is taken before Play is asked for the details, so a
            // second buy in the meantime is busy too.
            val answer = CompletableDeferred<PurchasesMsg>()
            waiting = answer
            try {
                val offer = offerFor(productId, offerId)
                // The activity went while Play was asked: onHostGone failed the answer.
                if (answer.isCompleted) return@guardedWith answer.await()
                if (offer == null) {
                    Log.w(TAG, "buy: $name, no such product or offer; nothing launched")
                    return@guardedWith PurchasesMsg(BillingStatusMsg.ERROR, emptyList())
                }
                val host = activity ?: throw noActivity()
                val launched = port.launch(host, productId, offer.offerToken)
                if (launched != PlayCode.OK) {
                    Log.i(TAG, "buy: $name, Play refused the sheet: $launched")
                    return@guardedWith PurchasesMsg(buyStatusOf(launched), emptyList())
                }
                Log.i(TAG, "buy: $name, ${if (offerId == null) "the base plan" else "an offer"}, sheet open")
                answer.await()
            } finally {
                if (waiting === answer) waiting = null
            }
        }

    /** The activity came to the front (start or resume): Google Play's in-app messages (TRANSACTIONAL). */
    fun onHostResumed(activity: Activity) {
        this.activity = activity
        port.showInAppMessages(activity) {
            Log.i(TAG, "an in-app message updated a subscription")
            sendFullList("in-app message")
        }
    }

    /** The activity is going away: a waiting buy fails with `no-activity`, and this bridge stops listening. */
    fun onHostGone() {
        activity = null
        waiting?.let {
            waiting = null
            it.completeExceptionally(noActivity())
        }
        if (port.updates === listener) port.updates = null
        scope.cancel()
    }

    /** Play's PurchasesUpdatedListener: the waiting buy's answer, or else a change to send to Dart. */
    private fun onPlayUpdate(
        code: PlayCode,
        purchases: List<PlayPurchase>,
    ) {
        val answer = waiting
        if (answer == null) {
            Log.i(TAG, "update: Play answered $code outside a buy; asking for the full list")
            sendFullList("update")
            return
        }
        waiting = null
        scope.launch(start = CoroutineStart.UNDISPATCHED) {
            try {
                val msg =
                    if (code == PlayCode.OK) {
                        PurchasesMsg(BillingStatusMsg.OK, checked("buy", purchases))
                    } else {
                        PurchasesMsg(buyStatusOf(code), emptyList())
                    }
                Log.i(TAG, "buy: Play answered $code, ${msg.purchases.size} reported")
                answer.complete(msg)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                answer.completeExceptionally(billingFailure("buy", e))
            } finally {
                // Cancelled with the scope (the host went): never leave the buy hanging.
                if (!answer.isCompleted) answer.completeExceptionally(noActivity())
            }
        }
    }

    private fun sendFullList(reason: String) {
        scope.launch(start = CoroutineStart.UNDISPATCHED) {
            try {
                send(query(reason))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                // No Dart side listening (yet): the next query tells it.
                Log.w(TAG, "$reason: purchases not delivered: ${e.javaClass.simpleName}")
            }
        }
    }

    private suspend fun query(method: String): PurchasesMsg {
        val (code, purchases) = port.purchases()
        if (code != PlayCode.OK) {
            Log.i(TAG, "$method: ${statusOf(code)}, Play answered $code")
            return PurchasesMsg(statusOf(code), emptyList())
        }
        val reported = checked(method, purchases)
        Log.i(TAG, "$method: ok, ${reported.size} reported")
        return PurchasesMsg(BillingStatusMsg.OK, reported)
    }

    /** The checks every purchase passes before Dart sees it (see the class comment). */
    private suspend fun checked(
        method: String,
        purchases: List<PlayPurchase>,
    ): List<PurchaseMsg> {
        val verified = purchases.filter { verifies(it) }
        dropped(method, purchases.size - verified.size, "signature check failed")
        val ours = verified.filter { productOf(it) != null }
        dropped(method, verified.size - ours.size, "another product")
        val live = ours.filter { it.purchased || it.pending }
        dropped(method, ours.size - live.size, "state neither purchased nor pending")
        for (purchase in live) {
            if (!purchase.purchased || purchase.acknowledged) continue
            val code = port.acknowledge(purchase.token)
            if (code == PlayCode.OK) {
                Log.i(TAG, "$method: acknowledged one ${nameOf(productOf(purchase))}")
            } else {
                Log.w(TAG, "$method: acknowledge failed: $code; tried again at the next query")
            }
        }
        return live.map {
            // Purchased wins: pending false is only ever a verified PURCHASED one (R15-5).
            PurchaseMsg(productOf(it)!!, pending = !it.purchased, autoRenewing = it.autoRenewing, purchaseTimeMs = it.purchaseTimeMs)
        }
    }

    /** A check that throws is a failed check. */
    private fun verifies(purchase: PlayPurchase): Boolean =
        try {
            check.verify(purchase.originalJson, purchase.signature)
        } catch (e: Exception) {
            false
        }

    private fun dropped(
        method: String,
        count: Int,
        why: String,
    ) {
        if (count > 0) Log.w(TAG, "$method: $count dropped, $why")
    }

    /** The offer to launch: [offerId]'s, or the base plan's when it is null (R15-3). Play is asked for the details once, the first time. */
    private suspend fun offerFor(
        productId: String,
        offerId: String?,
    ): PlayOffer? {
        if (known == null) products()
        val product = known?.firstOrNull { it.productId == productId } ?: return null
        return product.offers.firstOrNull { it.offerId == offerId }
    }

    private fun noActivity() = BillingError("no-activity", "buy needs the activity")

    private companion object {
        const val TAG = "TakeTrayBilling"
        const val MONTHLY = "taketray_monthly"
        const val YEARLY = "taketray_yearly"
        val PRODUCT_IDS = listOf(MONTHLY, YEARLY)

        /** The first of TakeTray's products a purchase names; null for none. */
        fun productOf(purchase: PlayPurchase): String? = purchase.productIds.firstOrNull { it in PRODUCT_IDS }

        /** A product's name for a log line: `monthly`, `yearly`, or "another product". */
        fun nameOf(productId: String?): String =
            when (productId) {
                MONTHLY -> "monthly"
                YEARLY -> "yearly"
                else -> "another product"
            }

        /** For products and purchases: only BILLING_UNAVAILABLE is `unavailable`. */
        fun statusOf(code: PlayCode): BillingStatusMsg =
            when (code) {
                PlayCode.OK -> BillingStatusMsg.OK
                PlayCode.BILLING_UNAVAILABLE -> BillingStatusMsg.UNAVAILABLE
                else -> BillingStatusMsg.ERROR
            }

        fun buyStatusOf(code: PlayCode): BillingStatusMsg =
            when (code) {
                PlayCode.OK -> BillingStatusMsg.OK
                PlayCode.USER_CANCELED -> BillingStatusMsg.USER_CANCELLED
                PlayCode.ITEM_ALREADY_OWNED -> BillingStatusMsg.ALREADY_OWNED
                else -> BillingStatusMsg.ERROR
            }

        fun PlayProduct.toMsg() =
            ProductMsg(
                productId,
                offers.map { offer ->
                    OfferMsg(offer.basePlanId, offer.offerId, offer.phases.map { it.toMsg() })
                },
            )

        fun PlayPhase.toMsg() =
            PricePhaseMsg(
                priceMicros,
                currency,
                period,
                cycles.toLong(),
                when (recurrence) {
                    PlayRecurrence.INFINITE -> RecurrenceMsg.INFINITE
                    PlayRecurrence.FINITE -> RecurrenceMsg.FINITE
                    else -> RecurrenceMsg.ONCE
                },
            )
    }
}

/**
 * [BillingError] stays as it is; anything else becomes `native-error` with the
 * method and the class name only (D-10).
 */
private fun billingFailure(
    method: String,
    e: Throwable,
): BillingError = e as? BillingError ?: BillingError("native-error", failureMessage("TakeTrayBilling", method, e), null)
