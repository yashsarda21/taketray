package app.taketray

import android.content.Context
import app.taketray.billing.DebugBilling
import io.flutter.embedding.engine.FlutterEngine

/** No debug hooks outside debug builds (the debug copy is in src/debug). */
object DebugHooks {
    @Suppress("UNUSED_PARAMETER")
    fun register(
        engine: FlutterEngine,
        context: Context,
    ) {}

    /** The real Google Play outside debug builds (D-229). */
    @Suppress("UNUSED_PARAMETER")
    fun billing(context: Context): DebugBilling? = null
}
