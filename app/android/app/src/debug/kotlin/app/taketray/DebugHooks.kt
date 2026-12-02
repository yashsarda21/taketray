package app.taketray

import android.content.Context
import app.taketray.billing.DebugBilling
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Debug-only hooks for on-device tests. Registers the `app.taketray/test_media`
 * channel, with which the Patrol tests put test videos into the phone's media
 * library and remove them again (D-77), and `app.taketray/test_background`
 * ([DebugBackgroundHooks], Phase 6), `app.taketray/test_editors`
 * ([DebugEditorHooks], Phase 8), `app.taketray/test_copy`
 * ([DebugCopyHooks], Phase 8) and `app.taketray/test_share`
 * ([DebugShareHooks], Phase 9B). The release and profile copies of this
 * object register nothing, and `tool/check_release_permissions` fails if the
 * release build holds any of this.
 */
object DebugHooks {
    fun register(
        engine: FlutterEngine,
        context: Context,
    ) {
        val app = context.applicationContext
        val media = TestMedia(app.contentResolver, app.packageName)
        MethodChannel(engine.dartExecutor.binaryMessenger, TestMediaHandler.CHANNEL)
            .setMethodCallHandler(TestMediaHandler(media))
        DebugBackgroundHooks.register(engine, app)
        DebugEditorHooks.register(engine, app)
        // MainActivity passes itself: the copy hooks read its window's screen-on flag.
        DebugCopyHooks.register(engine, context)
        DebugShareHooks.register(engine, context)
    }

    /**
     * The billing stand-in TakeTray Dev uses instead of Google Play (D-229).
     * Null until Task 6 adds the debug-only fake Google Play; until then
     * TakeTray Dev talks to the real Play client too.
     */
    @Suppress("UNUSED_PARAMETER")
    fun billing(context: Context): DebugBilling? = null
}
