package app.taketray.billing

import android.app.Activity
import android.content.Context
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.InAppMessageParams
import com.android.billingclient.api.InAppMessageResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.android.billingclient.api.acknowledgePurchase
import com.android.billingclient.api.queryProductDetails
import com.android.billingclient.api.queryPurchasesAsync
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch

/**
 * Google Play through the Play Billing Library (D-226, D-229): the only file
 * that touches `BillingClient`, `ProductDetails` and `Purchase` (R15-2).
 *
 * One per process ([PlayBilling]): the client has one PurchasesUpdatedListener,
 * which forwards to [updates]. Pending purchases are enabled as Play Billing
 * Library 8 requires, and the client reconnects by itself
 * (`enableAutoServiceReconnection`). Every suspend call connects first
 * ([connected]); [showInAppMessages] does too, on its own main-thread scope.
 * [launch] is not a suspend call: the details it needs come from [products],
 * which connected, and the client's own reconnection covers a drop since.
 *
 * Play calls its listeners on the main thread, and the bridge calls this
 * port there too.
 */
class RealPlayPort(
    context: Context,
) : PlayPort {
    override var updates: ((PlayCode, List<PlayPurchase>) -> Unit)? = null

    private val client: BillingClient =
        BillingClient
            .newBuilder(context.applicationContext)
            .setListener { result, purchases ->
                updates?.invoke(playCodeOf(result.responseCode), purchases.orEmpty().map { it.toPlay() })
            }.enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
            .enableAutoServiceReconnection()
            .build()

    /** The last product details Play returned, by product id, for [launch]. */
    private var details: Map<String, ProductDetails> = emptyMap()

    /** A connection being made; callers in the meantime wait for the same one. */
    private var connecting: CompletableDeferred<PlayCode>? = null

    /** Process-wide, like the client: in-app messages wait for the connection here. */
    private val scope = MainScope()

    private suspend fun connected(): PlayCode {
        if (client.isReady) return PlayCode.OK
        val waiting =
            connecting ?: CompletableDeferred<PlayCode>().also { attempt ->
                connecting = attempt
                client.startConnection(
                    object : BillingClientStateListener {
                        override fun onBillingSetupFinished(result: BillingResult) {
                            if (connecting === attempt) connecting = null
                            attempt.complete(playCodeOf(result.responseCode))
                        }

                        override fun onBillingServiceDisconnected() {
                            // Before set-up finished: answer instead of waiting for ever.
                            if (connecting === attempt) connecting = null
                            attempt.complete(PlayCode.SERVICE_UNAVAILABLE)
                        }
                    },
                )
            }
        return waiting.await()
    }

    override suspend fun products(ids: List<String>): Pair<PlayCode, List<PlayProduct>> {
        val connection = connected()
        if (connection != PlayCode.OK) return connection to emptyList()
        val params =
            QueryProductDetailsParams
                .newBuilder()
                .setProductList(
                    ids.map {
                        QueryProductDetailsParams.Product
                            .newBuilder()
                            .setProductId(it)
                            .setProductType(BillingClient.ProductType.SUBS)
                            .build()
                    },
                ).build()
        val result = client.queryProductDetails(params)
        val code = playCodeOf(result.billingResult.responseCode)
        if (code != PlayCode.OK) return code to emptyList()
        val list = result.productDetailsList.orEmpty()
        details = list.associateBy { it.productId }
        return PlayCode.OK to list.map { it.toPlay() }
    }

    override suspend fun purchases(): Pair<PlayCode, List<PlayPurchase>> {
        val connection = connected()
        if (connection != PlayCode.OK) return connection to emptyList()
        val params = QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build()
        val result = client.queryPurchasesAsync(params)
        val code = playCodeOf(result.billingResult.responseCode)
        if (code != PlayCode.OK) return code to emptyList()
        return PlayCode.OK to result.purchasesList.map { it.toPlay() }
    }

    override fun launch(
        activity: Activity,
        productId: String,
        offerToken: String,
    ): PlayCode {
        val product = details[productId] ?: return PlayCode.ERROR
        val params =
            BillingFlowParams
                .newBuilder()
                .setProductDetailsParamsList(
                    listOf(
                        BillingFlowParams.ProductDetailsParams
                            .newBuilder()
                            .setProductDetails(product)
                            .setOfferToken(offerToken)
                            .build(),
                    ),
                ).build()
        return playCodeOf(client.launchBillingFlow(activity, params).responseCode)
    }

    override suspend fun acknowledge(token: String): PlayCode {
        val connection = connected()
        if (connection != PlayCode.OK) return connection
        val params = AcknowledgePurchaseParams.newBuilder().setPurchaseToken(token).build()
        return playCodeOf(client.acknowledgePurchase(params).responseCode)
    }

    override fun showInAppMessages(
        activity: Activity,
        onStatusUpdated: () -> Unit,
    ) {
        scope.launch {
            if (connected() != PlayCode.OK) return@launch
            val params =
                InAppMessageParams
                    .newBuilder()
                    .addInAppMessageCategoryToShow(InAppMessageParams.InAppMessageCategoryId.TRANSACTIONAL)
                    .build()
            client.showInAppMessages(activity, params) { result ->
                if (result.responseCode == InAppMessageResult.InAppMessageResponseCode.SUBSCRIPTION_STATUS_UPDATED) onStatusUpdated()
            }
        }
    }
}

/** Play's response code as TakeTray reads it; anything unknown is [PlayCode.ERROR]. */
internal fun playCodeOf(code: Int): PlayCode =
    when (code) {
        BillingResponseCode.OK -> PlayCode.OK
        BillingResponseCode.USER_CANCELED -> PlayCode.USER_CANCELED
        BillingResponseCode.ITEM_ALREADY_OWNED -> PlayCode.ITEM_ALREADY_OWNED
        BillingResponseCode.BILLING_UNAVAILABLE -> PlayCode.BILLING_UNAVAILABLE
        BillingResponseCode.SERVICE_UNAVAILABLE -> PlayCode.SERVICE_UNAVAILABLE
        else -> PlayCode.ERROR
    }

private fun ProductDetails.toPlay() =
    PlayProduct(
        productId = productId,
        offers =
            subscriptionOfferDetails.orEmpty().map { offer ->
                PlayOffer(
                    basePlanId = offer.basePlanId,
                    offerId = offer.offerId,
                    offerToken = offer.offerToken,
                    phases =
                        offer.pricingPhases.pricingPhaseList.map {
                            PlayPhase(it.priceAmountMicros, it.priceCurrencyCode, it.billingPeriod, it.billingCycleCount, it.recurrenceMode)
                        },
                )
            },
    )

/** Play's purchase as TakeTray reads it, before any check; internal so a test can pin the state mapping (R15-5). */
internal fun Purchase.toPlay() =
    PlayPurchase(
        productIds = products,
        purchased = purchaseState == Purchase.PurchaseState.PURCHASED,
        pending = purchaseState == Purchase.PurchaseState.PENDING,
        autoRenewing = isAutoRenewing,
        acknowledged = isAcknowledged,
        purchaseTimeMs = purchaseTime,
        token = purchaseToken,
        originalJson = originalJson,
        signature = signature,
    )
