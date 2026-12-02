package app.taketray

import android.content.Intent
import android.os.Bundle
import app.taketray.background.Arming
import app.taketray.background.BackgroundFlutterApi
import app.taketray.background.BackgroundHostApi
import app.taketray.background.BackgroundHostApiImpl
import app.taketray.background.LaunchActionRelay
import app.taketray.billing.BillingFlutterApi
import app.taketray.billing.BillingHostApi
import app.taketray.billing.BillingHostApiImpl
import app.taketray.billing.PlayBilling
import app.taketray.billing.PlayLicenceKey
import app.taketray.billing.SignatureCheck
import app.taketray.editors.EditorsHostApi
import app.taketray.editors.EditorsHostApiImpl
import app.taketray.editors.CopyEngine
import app.taketray.editors.CopyFlutterApi
import app.taketray.editors.CopyHostApi
import app.taketray.editors.CopyHostApiImpl
import app.taketray.files.FilesHostApi
import app.taketray.files.FilesHostApiImpl
import app.taketray.links.LinksHostApi
import app.taketray.links.LinksHostApiImpl
import app.taketray.media.MediaHostApi
import app.taketray.media.MediaHostApiImpl
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    /** The media bridge of the current engine; null before configure and after clean-up. */
    private var media: MediaHostApiImpl? = null

    /** The background bridge of the current engine (D-103); null before configure and after clean-up. */
    private var background: BackgroundHostApiImpl? = null

    /** The editors bridge of the current engine (D-121); null before configure and after clean-up. */
    private var editors: EditorsHostApiImpl? = null
    /** The copy bridge of the current engine (D-122); the job itself lives in the process-wide [CopyEngine]. */
    private var copy: CopyHostApiImpl? = null

    /** The files bridge of the current engine (D-147); null before configure and after clean-up. */
    private var files: FilesHostApiImpl? = null

    /** The links bridge of the current engine (D-155); null before configure and after clean-up. */
    private var links: LinksHostApiImpl? = null

    /** The billing bridge of the current engine (D-229); Google Play itself is the process-wide [PlayBilling]. */
    private var billing: BillingHostApiImpl? = null

    /**
     * True when Android re-created this activity from saved state (after the
     * process died): its intent is the first one, already handled, so its
     * launch action is dropped.
     */
    private var restored = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // First of all, before super: the compat splash swaps the launch theme
        // for NormalTheme and attaches the 200 ms exit fade (D-137).
        LaunchSplash.install(this)
        // Before super: super.onCreate runs configureFlutterEngine.
        restored = savedInstanceState != null
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val impl = MediaHostApiImpl(this)
        media = impl
        MediaHostApi.setUp(messenger, impl)

        // Arming.background(): the channels, the new-clips job (D-104) and the reminder alarms (D-105).
        // From the app's own writes an overdue Still shooting? is left to the in-app dialog.
        val flutterApi = BackgroundFlutterApi(messenger)
        val bg = BackgroundHostApiImpl(this, Arming.background(armOverdueStill = false),LaunchActionRelay.forActivity(this, send = flutterApi::onLaunchAction))
        background = bg
        BackgroundHostApi.setUp(messenger, bg)
        bg.launches.onIntent(intent, restored)

        // The editors bridge (D-121): shares, the store listing and the copy folders behind their guard.
        val ed = EditorsHostApiImpl(this)
        editors = ed
        EditorsHostApi.setUp(messenger, ed)

        // Copying (D-122): the job belongs to the process; this activity gives the bridge its window for the screen-on flag.
        val copyFlutterApi = CopyFlutterApi(messenger)
        val copyApi = CopyHostApiImpl(this, CopyEngine.shared(applicationContext), send = copyFlutterApi::onCopyChanged)
        copy = copyApi
        CopyHostApi.setUp(messenger, copyApi)

        // Files (D-147): the share sheet, the document and folder pickers, the app's version.
        val filesApi = FilesHostApiImpl(this)
        files = filesApi
        FilesHostApi.setUp(messenger, filesApi)

        // Links (D-155): a reference link opens in the app or browser the phone picks.
        val linksApi = LinksHostApiImpl(this)
        links = linksApi
        LinksHostApi.setUp(messenger, linksApi)

        // Billing (D-229): a debug build may swap in its fake Google Play (Task 6); otherwise the
        // process-wide Play client, with purchases checked against the Play licence key.
        val debugBilling = DebugHooks.billing(this)
        val billingFlutterApi = BillingFlutterApi(messenger)
        val billingApi =
            BillingHostApiImpl(
                this,
                debugBilling?.port ?: PlayBilling.shared(this).port,
                debugBilling?.check ?: SignatureCheck(PlayLicenceKey.BASE64),
                send = billingFlutterApi::onPurchasesChanged,
            )
        billing = billingApi
        BillingHostApi.setUp(messenger, billingApi)

        // The activity itself: the debug copy hooks read its window (the others use the application context).
        DebugHooks.register(flutterEngine, this)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MediaHostApi.setUp(messenger, null)
        BackgroundHostApi.setUp(messenger, null)
        EditorsHostApi.setUp(messenger, null)
        editors?.onHostGone()
        editors = null
        media?.onHostGone()
        media = null
        background?.let {
            it.onHostGone()
            it.launches.close()
        }
        background = null
        CopyHostApi.setUp(messenger, null)
        copy?.onHostGone()
        copy = null
        FilesHostApi.setUp(messenger, null)
        files?.onHostGone()
        files = null
        LinksHostApi.setUp(messenger, null)
        links?.onHostGone()
        links = null
        BillingHostApi.setUp(messenger, null)
        billing?.onHostGone()
        billing = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Start and every resume: Google Play's in-app messages (D-229), for example a declined payment. */
    override fun onResume() {
        super.onResume()
        billing?.onHostResumed(this)
    }

    /** A notification tapped while the activity runs (singleTop): its launch action, if any. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        background?.launches?.onIntent(intent)
    }

    /**
     * Never a route from the launching intent. FlutterActivity reads a `route`
     * extra from any intent, with deep linking on or off, and MainActivity is
     * exported: any app could open any screen. Notifications use launch actions
     * instead (D-103).
     */
    override fun getInitialRoute(): String? = null

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        // Each bridge answers only its own request code.
        media?.onPermissionResult(requestCode)
        background?.onPermissionResult(requestCode)
    }

    /**
     * The photo picker's answer (D-112), the copies' delete consent (D-121)
     * and the files pickers' answers (D-147): each bridge takes only its own
     * request code, or drops it when no call waits (the process died).
     */
    @Deprecated("Deprecated in Java")
    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ) {
        super.onActivityResult(requestCode, resultCode, data)
        media?.onActivityResult(requestCode, resultCode, data)
        editors?.onActivityResult(requestCode, resultCode, data)
        files?.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        // A permission request still waiting (for example, the activity is
        // recreated while the dialog is up) fails instead of hanging. The engine
        // these bridges belong to is destroyed with the activity.
        media?.onHostGone()
        background?.onHostGone()
        editors?.onHostGone()
        copy?.onHostGone()
        files?.onHostGone()
        links?.onHostGone()
        billing?.onHostGone()
        super.onDestroy()
    }
}
