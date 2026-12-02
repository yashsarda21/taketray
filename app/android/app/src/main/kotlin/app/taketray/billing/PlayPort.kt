package app.taketray.billing

import android.app.Activity

// The seam between TakeTray's billing logic and Google Play (R15-2, D-229).
// `ProductDetails` cannot be built in a test and `BillingClient` has dozens of
// methods, so [BillingHostApiImpl] talks to [PlayPort] in TakeTray's own data
// classes. [RealPlayPort] is the only file that touches the Play Billing
// Library; the Robolectric tests use `FakePlayPort`, and TakeTray Dev's fake
// Google Play (Task 6) is a second [PlayPort].

/** Play's response codes as TakeTray reads them; any code not named here is [ERROR]. */
enum class PlayCode { OK, USER_CANCELED, ITEM_ALREADY_OWNED, BILLING_UNAVAILABLE, SERVICE_UNAVAILABLE, ERROR }

/**
 * One price phase: millionths of [currency], the ISO 8601 [period], the
 * number of [cycles], and Play's own `RecurrenceMode` in [recurrence]
 * ([PlayRecurrence]).
 */
data class PlayPhase(
    val priceMicros: Long,
    val currency: String,
    val period: String,
    val cycles: Int,
    val recurrence: Int,
)

/** One offer of a subscription; [offerId] null is the base plan. [offerToken] never leaves Kotlin (R15-3). */
data class PlayOffer(
    val basePlanId: String,
    val offerId: String?,
    val offerToken: String,
    val phases: List<PlayPhase>,
)

data class PlayProduct(
    val productId: String,
    val offers: List<PlayOffer>,
)

/**
 * A purchase as Play reports it, before any check. [token], [originalJson]
 * and [signature] never leave Kotlin and are never logged (D-10).
 */
data class PlayPurchase(
    val productIds: List<String>,
    val purchased: Boolean,
    val pending: Boolean,
    val autoRenewing: Boolean,
    val acknowledged: Boolean,
    val purchaseTimeMs: Long,
    val token: String,
    val originalJson: String,
    val signature: String,
)

/** Play's `ProductDetails.RecurrenceMode` values, which [PlayPhase.recurrence] carries (a test pins them to the library's). */
object PlayRecurrence {
    const val INFINITE = 1
    const val FINITE = 2
    const val NONE = 3
}

/** Google Play, as TakeTray's billing bridge needs it. */
interface PlayPort {
    /** The subscription details of [ids]; a product Play does not know is absent. */
    suspend fun products(ids: List<String>): Pair<PlayCode, List<PlayProduct>>

    /** The subscriptions the person owns, as Play reports them. */
    suspend fun purchases(): Pair<PlayCode, List<PlayPurchase>>

    /** Starts Play's purchase sheet; the result arrives on [updates]. */
    fun launch(
        activity: Activity,
        productId: String,
        offerToken: String,
    ): PlayCode

    suspend fun acknowledge(token: String): PlayCode

    /** Google Play's transactional in-app messages; [onStatusUpdated] runs when one changed a subscription. */
    fun showInAppMessages(
        activity: Activity,
        onStatusUpdated: () -> Unit,
    )

    /** Play's PurchasesUpdatedListener, as (code, purchases). */
    var updates: ((PlayCode, List<PlayPurchase>) -> Unit)?
}

/** What a debug build swaps in (Task 6); null in release and profile. */
class DebugBilling(
    val port: PlayPort,
    val check: PurchaseCheck,
)
