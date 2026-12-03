package app.taketray

import android.app.Application
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import androidx.test.core.app.ApplicationProvider
import app.taketray.background.BootReceiver
import app.taketray.background.ReminderReceiver
import app.taketray.background.ReminderScheduler
import app.taketray.background.ShadeActionReceiver
import app.taketray.files.FilesHostApiImpl
import app.taketray.media.TimeZoneChangedReceiver
import app.taketray.share.ShareActivity
import java.io.File
import java.util.Properties
import javax.xml.parsers.DocumentBuilderFactory
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.w3c.dom.Document
import org.w3c.dom.Element
import org.xmlpull.v1.XmlPullParser

/**
 * The manifest's background parts (D-105), as Android reads the merged
 * manifest: no other app can send TakeTray's receivers anything, the
 * reminder and shade receivers take explicit broadcasts only, and no
 * exact-alarm or foreground-service permission is asked for. The files
 * provider (D-147) is not exported and hands out `cache/shared/` only. The
 * share screen (D-163) is the one other exported activity and takes
 * `text/plain` shares only. Play Billing Library (D-226) adds the one
 * permission `com.android.vending.BILLING` (no `maxSdkVersion`), two queried
 * intent actions, and six components, none exported; each is pinned below.
 */
@RunWith(RobolectricTestRunner::class)
class ManifestTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()
    private val pm = app.packageManager

    private fun receivers(action: String): List<String> =
        pm.queryBroadcastReceivers(Intent(action).setPackage(app.packageName), 0).map { it.activityInfo.name }

    @Test
    fun `receivers are not exported`() {
        for (receiver in listOf(BootReceiver::class.java, ReminderReceiver::class.java, ShadeActionReceiver::class.java, TimeZoneChangedReceiver::class.java)) {
            val info = pm.getReceiverInfo(ComponentName(app, receiver), 0)
            assertFalse("${receiver.simpleName} is exported", info.exported)
        }
        // The system broadcasts reach the re-arming receivers through their filters.
        for (action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED)) {
            assertEquals(action, listOf(BootReceiver::class.java.name), receivers(action))
        }
        assertEquals(listOf(TimeZoneChangedReceiver::class.java.name), receivers(Intent.ACTION_TIMEZONE_CHANGED))
        // The reminder and shade receivers have no filter: their actions match nothing implicitly.
        for (action in listOf(
            ReminderScheduler.ACTION_EVENING,
            ReminderScheduler.ACTION_STILL,
            ShadeActionReceiver.ACTION_TURN_OFF,
            ShadeActionReceiver.ACTION_KEEP_ON,
        )) {
            assertEquals(action, emptyList<String>(), receivers(action))
        }
    }

    @Test
    fun `no exact alarm permission`() {
        val requested = pm.getPackageInfo(app.packageName, PackageManager.GET_PERMISSIONS).requestedPermissions.orEmpty().toSet()
        for (forbidden in listOf(
            "android.permission.SCHEDULE_EXACT_ALARM",
            "android.permission.USE_EXACT_ALARM",
            "android.permission.FOREGROUND_SERVICE",
        )) {
            assertFalse("$forbidden is requested", forbidden in requested)
        }
        // The two permissions Phase 6 adds (D-101).
        assertTrue("android.permission.RECEIVE_BOOT_COMPLETED" in requested)
        assertTrue("android.permission.POST_NOTIFICATIONS" in requested)
    }

    /** The merged manifest as AGP hands it to Robolectric (`test_config.properties`), read as XML. */
    private fun mergedManifest(): Document {
        val props = Properties()
        javaClass.classLoader!!.getResourceAsStream("com/android/tools/test_config.properties")!!.use { props.load(it) }
        val manifest = File(props.getProperty("android_merged_manifest"))
        assertTrue("merged manifest at $manifest", manifest.isFile)
        val factory = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
        return factory.newDocumentBuilder().parse(manifest)
    }

    /**
     * The merged manifest's `<queries>` package names: Android has no API that
     * lists an app's own `<queries>`.
     */
    private fun queriedPackages(): List<String> {
        val doc = mergedManifest()
        val queries = doc.getElementsByTagName("queries")
        return buildList {
            for (q in 0 until queries.length) {
                val packages = (queries.item(q) as Element).getElementsByTagName("package")
                for (i in 0 until packages.length) {
                    add((packages.item(i) as Element).getAttributeNS("http://schemas.android.com/apk/res/android", "name"))
                }
            }
        }
    }

    @Test
    fun `the three editors and the source apps are queried by package, and nothing else is`() {
        // The package names live in Dart (EditorApp.packageName, D-119, and
        // sourceAppPackages, D-155); a Dart test checks exactly these seven
        // against the source manifest. The unit-test manifest also merges
        // androidx.test's own queries (test builds only), so only those may
        // stand beside the seven.
        val editors = listOf("com.frontrow.vlog", "com.instagram.basel", "com.lemon.lvoverseas")
        val sources =
            listOf(
                "com.google.android.youtube",
                "com.instagram.android",
                "com.ss.android.ugc.trill",
                "com.zhiliaoapp.musically",
            )
        val expected = (editors + sources).sorted()
        val queried = queriedPackages()
        assertEquals(expected, queried.filter { it in expected }.sorted())
        val testTooling = listOf("androidx.test.", "com.google.android.apps.common.testing.")
        val others = queried.filter { it !in expected }
        assertTrue("unexpected package queries: $others", others.all { p -> testTooling.any { p.startsWith(it) } })
    }

    /** The merged manifest's `<queries><intent><action>` names (the `<package>` ones are `queriedPackages`). */
    private fun queriedIntentActions(): List<String> {
        val queries = mergedManifest().getElementsByTagName("queries")
        return buildList {
            for (q in 0 until queries.length) {
                for (intent in (queries.item(q) as Element).children("intent")) {
                    for (action in intent.children("action")) add(action.android("name").orEmpty())
                }
            }
        }
    }

    @Test
    fun `the queries billing adds are the ones D-226 names, and no package query`() {
        // D-226: Play Billing Library queries the Play Store's billing service and
        // Google's billing test companion by intent action (they are how it finds
        // them), and adds no <package> query: the editors and sources stay the seven.
        val queried = queriedIntentActions()
        val named =
            listOf(
                "android.intent.action.PROCESS_TEXT",
                "com.android.vending.billing.InAppBillingService.BIND",
                "com.google.android.apps.play.billingtestcompanion.BillingOverrideService.BIND",
            )
        assertEquals(named.sorted(), queried.filter { it in named }.sorted())
        // The unit-test manifest also merges androidx.test's own queries (test builds only).
        val others = queried.filter { it !in named }
        assertTrue("unexpected intent queries: $others", others.all { it.startsWith("androidx.test.") })
        assertEquals(queried.size, queried.toSet().size)
    }

    /** The merged manifest's `<activity>`, `<receiver>` and `<service>` elements, as (tag, name, exported). */
    private fun components(): List<Triple<String, String, String?>> {
        val doc = mergedManifest()
        return buildList {
            for (tag in listOf("activity", "receiver", "service")) {
                val nodes = doc.getElementsByTagName(tag)
                for (i in 0 until nodes.length) {
                    val element = nodes.item(i) as Element
                    add(Triple(tag, element.android("name").orEmpty(), element.android("exported")))
                }
            }
        }
    }

    @Test
    fun `the activities, services and receiver the libraries add are exactly the ones D-226 names, and none is exported`() {
        // D-226: Play Billing Library (and Google Play services under it) merge three
        // activities, two services and one receiver; none is exported. Any other
        // component from these libraries, or an exported one, fails here, so a library
        // bump cannot quietly open a door. (androidx.test's and the profile installer's
        // own components are not billing's and are not asked about.)
        val libraryPrefixes = listOf("com.android.billingclient.", "com.google.android.gms.", "com.google.android.datatransport.")
        val library = components().filter { (_, name, _) -> libraryPrefixes.any { name.startsWith(it) } }
        assertEquals(
            setOf(
                "activity" to "com.android.billingclient.api.ProxyBillingActivity",
                "activity" to "com.android.billingclient.api.ProxyBillingActivityV2",
                "activity" to "com.google.android.gms.common.api.GoogleApiActivity",
                "service" to "com.google.android.datatransport.runtime.backends.TransportBackendDiscovery",
                "service" to "com.google.android.datatransport.runtime.scheduling.jobscheduling.JobInfoSchedulerService",
                "receiver" to "com.google.android.datatransport.runtime.scheduling.jobscheduling.AlarmManagerSchedulerBroadcastReceiver",
            ),
            library.map { it.first to it.second }.toSet(),
        )
        assertEquals(6, library.size)
        for ((tag, name, exported) in library) {
            assertEquals("$tag $name must say exported=\"false\"", "false", exported)
        }
    }

    @Test
    fun `copying adds no service, no foreground service and no wake lock`() {
        // Copying runs in the app's own process (D-122): TakeTray's own services
        // are Phase 6's three JobServices and nothing else. Play Billing Library
        // (D-226) brings Google's logging uploader, two more services, neither
        // exported and neither a foreground service; they cannot send anything,
        // because INTERNET is removed (tool/check_release_permissions proves it on the
        // release build; the debug manifest Flutter adds does request it). Any other service fails this test.
        val info = pm.getPackageInfo(app.packageName, PackageManager.GET_SERVICES)
        val services = info.services.orEmpty()
        val own = services.filter { it.name.startsWith("app.taketray.") }
        assertEquals(
            setOf(
                "app.taketray.background.NewClipsJobService",
                "app.taketray.background.NewClipsSettleJobService",
                "app.taketray.background.EveningDeferJobService",
            ),
            own.map { it.name }.toSet(),
        )
        assertEquals(3, own.size)
        val library = services.filter { !it.name.startsWith("app.taketray.") }
        assertEquals(
            setOf(
                "com.google.android.datatransport.runtime.backends.TransportBackendDiscovery",
                "com.google.android.datatransport.runtime.scheduling.jobscheduling.JobInfoSchedulerService",
            ),
            library.map { it.name }.toSet(),
        )
        assertEquals(2, library.size)
        for (service in library) {
            assertFalse("${service.name} is exported", service.exported)
        }
        for (service in services) {
            assertEquals("${service.name} has a foregroundServiceType", 0, service.foregroundServiceType)
        }
        val requested = pm.getPackageInfo(app.packageName, PackageManager.GET_PERMISSIONS).requestedPermissions.orEmpty()
        for (permission in requested) {
            assertFalse("$permission is requested", permission.startsWith("android.permission.FOREGROUND_SERVICE"))
        }
        assertFalse("WAKE_LOCK is requested", "android.permission.WAKE_LOCK" in requested)
    }

    @Test
    fun `the files provider is not exported, grants addresses one by one, and is named after the build`() {
        // D-147: the share sheet reads TakeTray's file through this provider only.
        val providers = pm.getPackageInfo(app.packageName, PackageManager.GET_PROVIDERS).providers.orEmpty()
        val files = providers.filter { it.authority.orEmpty().endsWith(".files") }
        assertEquals(1, files.size)
        val provider = files.single()
        assertEquals("androidx.core.content.FileProvider", provider.name)
        assertFalse("the files provider is exported", provider.exported)
        assertTrue("the files provider grants no URI permissions", provider.grantUriPermissions)
        // ${applicationId}.files: the dev and the release build never share an authority.
        assertEquals("${app.packageName}.files", provider.authority)
        assertEquals(FilesHostApiImpl.authorityOf(app), provider.authority)
    }

    @Test
    fun `the files provider covers cache shared and nothing else`() {
        val paths = mutableListOf<Triple<String, String?, String?>>()
        app.resources.getXml(R.xml.file_paths).use { xml ->
            while (xml.next() != XmlPullParser.END_DOCUMENT) {
                if (xml.eventType == XmlPullParser.START_TAG && xml.name != "paths") {
                    paths += Triple(xml.name, xml.getAttributeValue(null, "name"), xml.getAttributeValue(null, "path"))
                }
            }
        }
        assertEquals(listOf(Triple("cache-path", "shared", "shared/")), paths)
    }

    // ------------------------------------------------------------ no photo permission (D-199)

    /**
     * Every `<uses-permission>` and `<uses-permission-sdk-23>` of a manifest:
     * each entry's name with its `maxSdkVersion` (null when it has none), in
     * document order. A list of pairs, not a map by name: a merged library's
     * second, unbounded entry of the same permission must be seen. Read from
     * the XML because `PackageInfo` does not give `maxSdkVersion`.
     */
    private fun declaredPermissions(doc: Document = mergedManifest()): List<Pair<String, String?>> =
        buildList {
            for (tag in listOf("uses-permission", "uses-permission-sdk-23")) {
                val nodes = doc.getElementsByTagName(tag)
                for (i in 0 until nodes.length) {
                    val permission = nodes.item(i) as Element
                    add(permission.android("name").orEmpty() to permission.android("maxSdkVersion"))
                }
            }
        }

    /** A permission that reads or manages shared media or storage. */
    private fun isMediaPermission(name: String): Boolean =
        name.startsWith("android.permission.") &&
            ("READ_MEDIA_" in name || "EXTERNAL_STORAGE" in name || name.endsWith(".ACCESS_MEDIA_LOCATION"))

    @Test
    fun `no photo permission - the media permissions are exactly READ_EXTERNAL_STORAGE max 32, READ_MEDIA_VIDEO and READ_MEDIA_VISUAL_USER_SELECTED`() {
        // Photos come in through Android's photo picker only, which needs no
        // permission (Phase 13 anti-goal): the media list is the video flow's
        // (D-68), and tool/check_release_permissions checks the same list on
        // the release APK.
        val media = declaredPermissions().filter { isMediaPermission(it.first) }.sortedBy { it.first }
        assertEquals(
            listOf(
                "android.permission.READ_EXTERNAL_STORAGE" to "32",
                "android.permission.READ_MEDIA_VIDEO" to null,
                "android.permission.READ_MEDIA_VISUAL_USER_SELECTED" to null,
            ),
            media,
        )
    }

    @Test
    fun `declared permissions keep every entry, also two of one name`() {
        val xml =
            """<manifest xmlns:android="$ANDROID">
                 <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>
                 <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"/>
                 <uses-permission-sdk-23 android:name="android.permission.POST_NOTIFICATIONS"/>
               </manifest>"""
        val doc = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
            .newDocumentBuilder().parse(xml.byteInputStream())
        assertEquals(
            listOf(
                "android.permission.READ_EXTERNAL_STORAGE" to "32",
                "android.permission.READ_EXTERNAL_STORAGE" to null,
                "android.permission.POST_NOTIFICATIONS" to null,
            ),
            declaredPermissions(doc),
        )
    }

    @Test
    fun `billing is requested, granted at install`() {
        // D-226: Play Billing Library asks for com.android.vending.BILLING. It is a
        // normal permission: granted at install, no prompt.
        val billing = "com.android.vending.BILLING"
        val requested = pm.getPackageInfo(app.packageName, PackageManager.GET_PERMISSIONS).requestedPermissions.orEmpty().toSet()
        assertTrue("$billing is not requested", billing in requested)
        assertTrue("$billing is not in the merged manifest", billing in declaredPermissions().map { it.first })
        // No maxSdkVersion on any entry: a bound would stop billing working on newer Android.
        val entries = declaredPermissions().filter { it.first == billing }
        assertTrue("$billing has a maxSdkVersion: $entries", entries.isNotEmpty() && entries.all { it.second == null })
        assertTrue(billing to null in declaredPermissions())
    }

    @Test
    fun `READ_MEDIA_IMAGES is never declared`() {
        val images = "android.permission.READ_MEDIA_IMAGES"
        assertFalse("$images is in the merged manifest", images in declaredPermissions().map { it.first })
        val requested = pm.getPackageInfo(app.packageName, PackageManager.GET_PERMISSIONS).requestedPermissions.orEmpty()
        assertFalse("$images is requested", images in requested)
    }

    // ------------------------------------------------------------ the share screen (D-163)

    private fun Element.android(name: String): String? =
        if (hasAttributeNS(ANDROID, name)) getAttributeNS(ANDROID, name) else null

    private fun Element.children(tag: String): List<Element> =
        buildList {
            val nodes = childNodes
            for (i in 0 until nodes.length) {
                val node = nodes.item(i)
                if (node is Element && node.tagName == tag) add(node)
            }
        }

    /** TakeTray's own `<activity>` elements in the merged manifest (test tooling adds its own). */
    private fun ownActivities(): List<Element> {
        val nodes = mergedManifest().getElementsByTagName("activity")
        return buildList {
            for (i in 0 until nodes.length) {
                val activity = nodes.item(i) as Element
                if (activity.android("name").orEmpty().startsWith("app.taketray.")) add(activity)
            }
        }
    }

    @Test
    fun `TakeTray exports exactly two activities, the launcher and the share screen`() {
        val exported = ownActivities().filter { it.android("exported") == "true" }.mapNotNull { it.android("name") }
        assertEquals(listOf("app.taketray.MainActivity", "app.taketray.share.ShareActivity"), exported.sorted())
    }

    @Test
    fun `the share screen has exactly one filter, for a text plain SEND`() {
        val shares = ownActivities().filter { it.android("name") == ShareActivity::class.java.name }
        assertEquals(1, shares.size)
        val filters = shares.single().children("intent-filter")
        assertEquals(1, filters.size)
        val filter = filters.single()
        assertEquals(listOf("android.intent.action.SEND"), filter.children("action").map { it.android("name") })
        assertEquals(listOf("android.intent.category.DEFAULT"), filter.children("category").map { it.android("name") })
        val data = filter.children("data")
        assertEquals(1, data.size)
        val attributes = data.single().attributes
        assertEquals("the data element has only mimeType", 1, attributes.length)
        assertEquals("text/plain", data.single().android("mimeType"))
    }

    @Test
    fun `the share screen leaves no trace in Recents and joins the sharing app's task`() {
        val share = ownActivities().single { it.android("name") == ShareActivity::class.java.name }
        assertEquals("true", share.android("exported"))
        assertEquals("true", share.android("excludeFromRecents"))
        assertNull("taskAffinity is set", share.android("taskAffinity"))
        // Absent or "standard" (0): a new instance in the task of whoever started it.
        assertTrue(share.android("launchMode") in listOf(null, "standard", "0"))
        assertNull("documentLaunchMode is set", share.android("documentLaunchMode"))
        assertNull("no permission is needed to share", share.android("permission"))
        assertEquals("adjustResize", share.android("windowSoftInputMode")?.let(::softInputName))
        // Flutter's own deep linking stays off, as on MainActivity.
        val meta = share.children("meta-data").associate { it.android("name") to it.android("value") }
        assertEquals("false", meta["flutter_deeplinking_enabled"])

        val info = pm.getActivityInfo(ComponentName(app, ShareActivity::class.java), 0)
        assertTrue(info.exported)
        assertTrue("excludeFromRecents", info.flags and android.content.pm.ActivityInfo.FLAG_EXCLUDE_FROM_RECENTS != 0)
        assertEquals(android.content.pm.ActivityInfo.LAUNCH_MULTIPLE, info.launchMode)
        // Its name in Android's share list is the app's.
        assertEquals(app.applicationInfo.loadLabel(pm).toString(), info.loadLabel(pm).toString())
    }

    /** `adjustResize` whether the merged manifest keeps the name or its number (0x10). */
    private fun softInputName(value: String): String =
        when (value) {
            "adjustResize", "0x10", "16" -> "adjustResize"
            else -> value
        }

    @Test
    fun `a text plain share reaches the share screen and nothing else does`() {
        fun handlers(intent: Intent): List<String> =
            pm.queryIntentActivities(intent.setPackage(app.packageName), 0).map { it.activityInfo.name }

        assertEquals(
            listOf(ShareActivity::class.java.name),
            handlers(Intent(Intent.ACTION_SEND).setType("text/plain")),
        )
        for (type in listOf("image/jpeg", "video/mp4", "text/html", "application/pdf")) {
            assertEquals(type, emptyList<String>(), handlers(Intent(Intent.ACTION_SEND).setType(type)))
        }
        assertEquals(emptyList<String>(), handlers(Intent(Intent.ACTION_SEND_MULTIPLE).setType("text/plain")))
        assertEquals(emptyList<String>(), handlers(Intent(Intent.ACTION_VIEW).setType("text/plain")))
        assertEquals(emptyList<String>(), handlers(Intent(Intent.ACTION_PROCESS_TEXT).setType("text/plain")))
    }

    private companion object {
        const val ANDROID = "http://schemas.android.com/apk/res/android"
    }
}
