package app.taketray.billing

import android.content.Context

/**
 * The process-wide owner of Google Play billing (D-229): one [port], so one
 * `BillingClient` with one PurchasesUpdatedListener. The client outlives an
 * activity, as `CopyEngine.shared` does; each activity's
 * [BillingHostApiImpl] listens to it while it lives.
 */
class PlayBilling private constructor(
    val port: PlayPort,
) {
    companion object {
        @Volatile private var shared: PlayBilling? = null

        fun shared(context: Context): PlayBilling =
            shared ?: synchronized(this) {
                shared ?: PlayBilling(RealPlayPort(context.applicationContext)).also { shared = it }
            }
    }
}
