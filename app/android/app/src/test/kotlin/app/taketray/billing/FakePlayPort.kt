package app.taketray.billing

import android.app.Activity

/**
 * The Robolectric stand-in for Google Play (R15-2): answers what a test sets,
 * records what the bridge asked, and acknowledges as Play does (an
 * acknowledged purchase reads acknowledged at the next query).
 */
class FakePlayPort : PlayPort {
    var productsAnswer: Pair<PlayCode, List<PlayProduct>> = PlayCode.OK to listOf(MONTHLY, YEARLY)
    var purchasesAnswer: Pair<PlayCode, List<PlayPurchase>> = PlayCode.OK to emptyList()
    var launchAnswer: PlayCode = PlayCode.OK

    /** Answers for the next acknowledges, in order; OK once empty. */
    val acknowledgeAnswers = ArrayDeque<PlayCode>()

    val productQueries = mutableListOf<List<String>>()
    var purchaseQueries = 0

    /** (product id, offer token) of every launch, in order. */
    val launches = mutableListOf<Pair<String, String>>()

    /** The token of every acknowledge asked for, failed ones included. */
    val acknowledgeCalls = mutableListOf<String>()
    var inAppMessageCalls = 0
    private var statusUpdated: (() -> Unit)? = null

    override var updates: ((PlayCode, List<PlayPurchase>) -> Unit)? = null

    override suspend fun products(ids: List<String>): Pair<PlayCode, List<PlayProduct>> {
        productQueries += ids
        val (code, products) = productsAnswer
        return code to products.filter { it.productId in ids }
    }

    override suspend fun purchases(): Pair<PlayCode, List<PlayPurchase>> {
        purchaseQueries++
        return purchasesAnswer
    }

    override fun launch(
        activity: Activity,
        productId: String,
        offerToken: String,
    ): PlayCode {
        launches += productId to offerToken
        return launchAnswer
    }

    override suspend fun acknowledge(token: String): PlayCode {
        acknowledgeCalls += token
        val code = acknowledgeAnswers.removeFirstOrNull() ?: PlayCode.OK
        if (code == PlayCode.OK) {
            val (queryCode, list) = purchasesAnswer
            purchasesAnswer = queryCode to list.map { if (it.token == token) it.copy(acknowledged = true) else it }
        }
        return code
    }

    override fun showInAppMessages(
        activity: Activity,
        onStatusUpdated: () -> Unit,
    ) {
        inAppMessageCalls++
        statusUpdated = onStatusUpdated
    }

    /** Play's PurchasesUpdatedListener fires. */
    fun answer(
        code: PlayCode,
        purchases: List<PlayPurchase> = emptyList(),
    ) = checkNotNull(updates) { "no listener" }.invoke(code, purchases)

    /** An in-app message answers SUBSCRIPTION_STATUS_UPDATED. */
    fun statusUpdate() = checkNotNull(statusUpdated) { "in-app messages were never shown" }.invoke()

    companion object {
        const val MONTHLY_BASE_TOKEN = "OFFER-TOKEN-SECRET-monthly-base"
        const val MONTHLY_LAUNCH_TOKEN = "OFFER-TOKEN-SECRET-monthly-launch"
        const val YEARLY_BASE_TOKEN = "OFFER-TOKEN-SECRET-yearly-base"
        const val YEARLY_LAUNCH_TOKEN = "OFFER-TOKEN-SECRET-yearly-launch"

        // Play lists the launch offer before the base plan, so "the first
        // offer's token" is never the base plan's by accident.
        val MONTHLY =
            PlayProduct(
                "taketray_monthly",
                listOf(
                    PlayOffer(
                        "monthly",
                        "launch",
                        MONTHLY_LAUNCH_TOKEN,
                        listOf(PlayPhase(129_000_000, "INR", "P1M", 12, 2), PlayPhase(149_000_000, "INR", "P1M", 0, 1)),
                    ),
                    PlayOffer("monthly", null, MONTHLY_BASE_TOKEN, listOf(PlayPhase(149_000_000, "INR", "P1M", 0, 1))),
                ),
            )
        val YEARLY =
            PlayProduct(
                "taketray_yearly",
                listOf(
                    PlayOffer(
                        "yearly",
                        "launch",
                        YEARLY_LAUNCH_TOKEN,
                        listOf(PlayPhase(899_000_000, "INR", "P1Y", 1, 2), PlayPhase(1_199_000_000, "INR", "P1Y", 0, 1)),
                    ),
                    PlayOffer("yearly", null, YEARLY_BASE_TOKEN, listOf(PlayPhase(1_199_000_000, "INR", "P1Y", 0, 1))),
                ),
            )

        /**
         * A purchase as Play reports it. Its token, JSON (with an order id and
         * an account id) and the bad signatures are marked SECRET so a log
         * scan can find any of them.
         */
        fun purchase(
            product: String = "taketray_monthly",
            purchased: Boolean = true,
            pending: Boolean = false,
            autoRenewing: Boolean = true,
            acknowledged: Boolean = false,
            timeMs: Long = 1_790_000_000_000,
            token: String = "PURCHASE-TOKEN-SECRET-1",
            signature: String = GOOD,
        ) = PlayPurchase(
            productIds = listOf(product),
            purchased = purchased,
            pending = pending,
            autoRenewing = autoRenewing,
            acknowledged = acknowledged,
            purchaseTimeMs = timeMs,
            token = token,
            originalJson = """{"orderId":"GPA.3301-SECRET","productId":"$product","purchaseToken":"$token","obfuscatedAccountId":"ACCOUNT-SECRET"}""",
            signature = signature,
        )

        const val GOOD = "good"
        const val FORGED = "FORGED-SIGNATURE-SECRET"
    }
}

/** Accepts the signature "good" only. */
class TestCheck : PurchaseCheck {
    override fun verify(
        originalJson: String,
        signature: String,
    ): Boolean = signature == FakePlayPort.GOOD
}
