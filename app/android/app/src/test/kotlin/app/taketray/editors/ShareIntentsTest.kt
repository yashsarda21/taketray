package app.taketray.editors

import android.content.ActivityNotFoundException
import android.content.ContentUris
import android.content.Intent
import android.net.Uri
import android.provider.MediaStore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowLog

/** The intents TakeTray hands to an editor, the chooser, a launcher and the store (D-121). */
@RunWith(RobolectricTestRunner::class)
class ShareIntentsTest {
    private val capcut = "com.lemon.lvoverseas"

    private fun media(
        id: Long,
        volume: String = MediaStore.VOLUME_EXTERNAL_PRIMARY,
    ) = ShareClipMsg(volumeName = volume, mediaStoreId = id, pickerUri = null, mimeType = "video/mp4")

    private fun picked(uri: String) = ShareClipMsg(volumeName = null, mediaStoreId = null, pickerUri = uri, mimeType = "video/mp4")

    private fun photo(
        uri: String?,
        mime: String = "image/jpeg",
    ) = ShareClipMsg(volumeName = null, mediaStoreId = null, pickerUri = uri, mimeType = mime)

    private val noAddress = ShareClipMsg(null, null, null, "video/mp4")

    private fun photoUri(n: Int) = "content://media/picker/0/com.android.providers.media.photopicker/media/photo-$n"

    private fun mediaUri(
        id: Long,
        volume: String = MediaStore.VOLUME_EXTERNAL_PRIMARY,
    ) = ContentUris.withAppendedId(MediaStore.Video.Media.getContentUri(volume), id)

    private val pickerUri = "content://media/picker/0/com.android.providers.media.photopicker/media/1000000042"

    /** Records the intents it is asked to start; [failWith] is thrown instead when set. */
    private class Recorder(
        var failWith: RuntimeException? = null,
    ) : ActivityStarter {
        val started = mutableListOf<Intent>()

        override fun start(intent: Intent) {
            failWith?.let { throw it }
            started += intent
        }
    }

    @Suppress("DEPRECATION")
    private fun streams(intent: Intent): List<Uri> =
        if (intent.action == Intent.ACTION_SEND) {
            listOfNotNull(intent.getParcelableExtra(Intent.EXTRA_STREAM))
        } else {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
        }

    private fun clipUris(intent: Intent): List<Uri> {
        val clip = intent.clipData ?: return emptyList()
        return (0 until clip.itemCount).map { clip.getItemAt(it).uri }
    }

    private fun grants(intent: Intent) = intent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0

    // ---------------------------------------------------------------- URIs

    @Test
    fun `a MediaStore clip's URI is its volume's video collection and its id`() {
        assertEquals(mediaUri(42), ShareIntents.uriOf(media(42)))
        assertEquals(mediaUri(7, "1a2b-3c4d"), ShareIntents.uriOf(media(7, "1a2b-3c4d")))
        assertEquals("content://media/external_primary/video/media/42", ShareIntents.uriOf(media(42)).toString())
    }

    @Test
    fun `a picked clip uses its picker URI`() {
        assertEquals(Uri.parse(pickerUri), ShareIntents.uriOf(picked(pickerUri)))
        // The picker address wins over a stray identity (D-57).
        assertEquals(Uri.parse(pickerUri), ShareIntents.uriOf(ShareClipMsg("external_primary", 5, pickerUri, "video/mp4")))
    }

    @Test
    fun `a clip with no usable identity has no URI`() {
        assertNull(ShareIntents.uriOf(noAddress))
        assertNull(ShareIntents.uriOf(ShareClipMsg("external_primary", null, null, "video/mp4")))
        assertNull(ShareIntents.uriOf(ShareClipMsg(null, 5, null, "video/mp4")))
        assertNull(ShareIntents.uriOf(ShareClipMsg("", 5, null, "video/mp4")))
        assertNull(ShareIntents.uriOf(ShareClipMsg("external_primary", 0, null, "video/mp4")))
        assertNull(ShareIntents.uriOf(ShareClipMsg("external_primary", -3, null, "video/mp4")))
        assertNull(ShareIntents.uriOf(picked("")))
        assertNull("a file address would crash the share", ShareIntents.uriOf(picked("file:///sdcard/a.mp4")))
        assertNull(ShareIntents.uriOf(picked("not a uri")))
        assertNull("a content address with no authority", ShareIntents.uriOf(picked("content:///x")))
        assertNull("a content address with an empty authority", ShareIntents.uriOf(picked("content://")))
    }

    // ---------------------------------------------------------------- send

    @Test
    fun `one clip is ACTION_SEND with EXTRA_STREAM to the editor alone`() {
        val intent = ShareIntents.sendIntent(capcut, listOf(mediaUri(1)), ShareIntents.TYPE)

        assertEquals(Intent.ACTION_SEND, intent.action)
        assertEquals(listOf(mediaUri(1)), streams(intent))
        assertEquals("video/*", intent.type)
        assertEquals(capcut, intent.`package`)
        assertTrue(grants(intent))
        assertEquals(listOf(mediaUri(1)), clipUris(intent))
    }

    @Test
    fun `several clips are ACTION_SEND_MULTIPLE in the given order`() {
        val uris = listOf(mediaUri(30), Uri.parse(pickerUri), mediaUri(4), mediaUri(12, "1a2b-3c4d"))

        val intent = ShareIntents.sendIntent(capcut, uris, ShareIntents.TYPE)

        assertEquals(Intent.ACTION_SEND_MULTIPLE, intent.action)
        @Suppress("DEPRECATION")
        val extra = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
        assertTrue("an ArrayList<Uri>", extra is ArrayList<*>)
        assertEquals(uris, extra)
        assertEquals("video/*", intent.type)
        assertEquals(capcut, intent.`package`)
        assertTrue(grants(intent))
        assertEquals("ClipData in the same order", uris, clipUris(intent))
        assertEquals(0, intent.flags and Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
    }

    @Test
    fun `send starts the share once and says sent`() {
        val starter = Recorder()

        val result = ShareIntents.send(capcut, listOf(media(2), picked(pickerUri), media(1)), starter)

        assertEquals(SendResultMsg.SENT, result)
        val intent = starter.started.single()
        assertEquals(listOf(mediaUri(2), Uri.parse(pickerUri), mediaUri(1)), streams(intent))
        assertEquals(capcut, intent.`package`)
    }

    @Test
    fun `clips with no usable identity are left out of the share`() {
        val starter = Recorder()

        ShareIntents.send(capcut, listOf(media(2), noAddress, media(0), media(1)), starter)

        assertEquals(listOf(mediaUri(2), mediaUri(1)), streams(starter.started.single()))
        assertEquals(listOf(mediaUri(2), mediaUri(1)), clipUris(starter.started.single()))
    }

    @Test
    fun `one usable clip of several is a single send`() {
        val starter = Recorder()
        ShareIntents.send(capcut, listOf(noAddress, media(9)), starter)
        assertEquals(Intent.ACTION_SEND, starter.started.single().action)
    }

    @Test
    fun `nothing to share starts nothing and fails`() {
        val starter = Recorder()
        assertEquals(SendResultMsg.FAILED, ShareIntents.send(capcut, emptyList(), starter))
        assertEquals(SendResultMsg.FAILED, ShareIntents.send(capcut, listOf(noAddress), starter))
        assertTrue(starter.started.isEmpty())
    }

    @Test
    fun `no activity for the editor is notInstalled, anything else is failed`() {
        assertEquals(SendResultMsg.NOT_INSTALLED, ShareIntents.send(capcut, listOf(media(1)), Recorder(ActivityNotFoundException())))
        assertEquals(SendResultMsg.FAILED, ShareIntents.send(capcut, listOf(media(1)), Recorder(SecurityException("grant"))))
        assertEquals(SendResultMsg.FAILED, ShareIntents.send(capcut, listOf(media(1)), Recorder(IllegalStateException())))
    }

    // ---------------------------------------------------------------- chooser

    @Test
    fun `the chooser wraps the same send intent, with grants on both`() {
        val uris = listOf(mediaUri(3), mediaUri(1))

        val chooser = ShareIntents.chooserIntent(uris, "Share 2 clips", ShareIntents.TYPE)

        assertEquals(Intent.ACTION_CHOOSER, chooser.action)
        assertEquals("Share 2 clips", chooser.getCharSequenceExtra(Intent.EXTRA_TITLE)?.toString())
        @Suppress("DEPRECATION")
        val target = chooser.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!
        assertEquals(Intent.ACTION_SEND_MULTIPLE, target.action)
        assertNull("the chooser target names no package", target.`package`)
        assertEquals(uris, streams(target))
        assertEquals("video/*", target.type)
        assertTrue(grants(target))
        assertTrue(grants(chooser))
        assertEquals(uris, clipUris(target))
        assertEquals(uris, clipUris(chooser))
    }

    @Test
    fun `chooser starts it and says true, false when nothing can start`() {
        val starter = Recorder()
        assertTrue(ShareIntents.chooser(listOf(media(1)), "Share", starter))
        assertEquals(Intent.ACTION_CHOOSER, starter.started.single().action)
        assertFalse(ShareIntents.chooser(listOf(media(1)), "Share", Recorder(ActivityNotFoundException())))
        assertFalse(ShareIntents.chooser(listOf(media(1)), "Share", Recorder(SecurityException())))
        val none = Recorder()
        assertFalse(ShareIntents.chooser(listOf(noAddress), "Share", none))
        assertTrue(none.started.isEmpty())
    }

    // ---------------------------------------------------------------- photos (D-206)

    private fun types(intent: Intent): List<String> {
        val description = intent.clipData?.description ?: return emptyList()
        return (0 until description.mimeTypeCount).map { description.getMimeType(it) }
    }

    @Test
    fun `videos only - video star, as before (characterization)`() {
        val starter = Recorder()

        ShareIntents.send(capcut, listOf(media(2), picked(pickerUri), media(1)), starter)

        val intent = starter.started.single()
        assertEquals("video/*", intent.type)
        assertEquals(listOf("video/*"), types(intent))
        assertEquals("video/*", ShareIntents.TYPE)
        assertEquals("video/*", ShareIntents.typeOf(listOf(media(1), picked(pickerUri))))
    }

    @Test
    fun `photos only - image star`() {
        val starter = Recorder()

        ShareIntents.send(capcut, listOf(photo(photoUri(1)), photo(photoUri(2), "image/heic")), starter)

        val intent = starter.started.single()
        assertEquals(Intent.ACTION_SEND_MULTIPLE, intent.action)
        assertEquals("image/*", intent.type)
        assertEquals(listOf("image/*"), types(intent))
        assertEquals(listOf(Uri.parse(photoUri(1)), Uri.parse(photoUri(2))), streams(intent))
        assertEquals("image/*", ShareIntents.typeOf(listOf(photo(photoUri(1)))))
    }

    @Test
    fun `one photo is ACTION_SEND with image star`() {
        val starter = Recorder()
        ShareIntents.send(capcut, listOf(photo(photoUri(1))), starter)
        val intent = starter.started.single()
        assertEquals(Intent.ACTION_SEND, intent.action)
        assertEquals("image/*", intent.type)
    }

    @Test
    fun `mixed - star star, ClipData lists video star then image star, order kept`() {
        val starter = Recorder()
        // The photo comes first: the types are still video first, then image.
        val clips = listOf(photo(photoUri(1)), media(7), photo(photoUri(2)), picked(pickerUri))

        ShareIntents.send(capcut, clips, starter)

        val intent = starter.started.single()
        assertEquals("*/*", intent.type)
        assertEquals(listOf("video/*", "image/*"), types(intent))
        val expected = listOf(Uri.parse(photoUri(1)), mediaUri(7), Uri.parse(photoUri(2)), Uri.parse(pickerUri))
        assertEquals(expected, streams(intent))
        assertEquals(expected, clipUris(intent))
        assertTrue(grants(intent))
        assertEquals(0, intent.flags and Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        assertEquals("*/*", ShareIntents.typeOf(clips))
    }

    @Test
    fun `a photo with no picker address is left out, never a Video URI`() {
        // A photo with a volume and an id: reading it as a video would be wrong (R13-9).
        val stray = ShareClipMsg("external_primary", 5, null, "image/jpeg")
        assertNull(ShareIntents.uriOf(stray))
        assertNull(ShareIntents.uriOf(photo(null)))
        assertNull(ShareIntents.uriOf(photo("")))
        assertNull(ShareIntents.uriOf(photo("file:///sdcard/a.jpg")))
        assertEquals(Uri.parse(photoUri(1)), ShareIntents.uriOf(photo(photoUri(1))))

        val starter = Recorder()
        ShareIntents.send(capcut, listOf(media(2), stray, media(1)), starter)
        assertEquals(listOf(mediaUri(2), mediaUri(1)), streams(starter.started.single()))
        assertEquals("the left-out photo does not make it a mixed share", "video/*", starter.started.single().type)
        assertEquals(listOf("video/*"), types(starter.started.single()))

        val only = Recorder()
        assertEquals(SendResultMsg.FAILED, ShareIntents.send(capcut, listOf(stray, photo(null)), only))
        assertTrue(only.started.isEmpty())
        assertFalse(ShareIntents.chooser(listOf(stray), "Share", only))
        assertTrue(only.started.isEmpty())
    }

    @Test
    fun `the left-out log names the photo count only when a photo was left out`() {
        ShadowLog.clear()
        ShareIntents.send(capcut, listOf(media(2), noAddress), Recorder())
        val videoOnly = ShadowLog.getLogsForTag("TakeTrayShare").single { it.msg.contains("left out") }.msg
        assertEquals("1 of 2 clips have no address and are left out", videoOnly)

        ShadowLog.clear()
        ShareIntents.send(capcut, listOf(media(2), photo(null), noAddress, photo(null)), Recorder())
        val withPhotos = ShadowLog.getLogsForTag("TakeTrayShare").single { it.msg.contains("left out") }.msg
        assertEquals("3 of 4 clips have no address and are left out (2 photos)", withPhotos)
    }

    @Test
    fun `the type follows the clips that are shared, after the left-out ones`() {
        val starter = Recorder()
        // Videos and a photo with no address: the share is videos only.
        ShareIntents.send(capcut, listOf(media(1), photo(null)), starter)
        assertEquals("video/*", starter.started.single().type)
        // A video with no address and a photo with one: photos only.
        val other = Recorder()
        ShareIntents.send(capcut, listOf(noAddress, photo(photoUri(3))), other)
        assertEquals("image/*", other.started.single().type)
    }

    @Test
    fun `a type that is not image star is a video, whatever it says`() {
        assertEquals("video/*", ShareIntents.typeOf(listOf(ShareClipMsg(null, null, pickerUri, "application/octet-stream"))))
        assertEquals("video/*", ShareIntents.typeOf(listOf(ShareClipMsg(null, null, pickerUri, ""))))
        assertEquals("image/*", ShareIntents.typeOf(listOf(ShareClipMsg(null, null, pickerUri, "IMAGE/PNG"))))
    }

    @Test
    fun `a dotless i does not make a photo, as in Dart and the copy folder`() {
        assertEquals("video/*", ShareIntents.typeOf(listOf(ShareClipMsg(null, null, pickerUri, "\u0131mage/png"))))
        assertEquals(false, ShareIntents.isPhoto(ShareClipMsg(null, null, pickerUri, "\u0131mage/png")))
        assertEquals(true, ShareIntents.isPhoto(ShareClipMsg(null, null, pickerUri, "Image/Png")))
    }

    @Test
    fun `the chooser carries the same type and grant`() {
        val uris = listOf(Uri.parse(photoUri(1)), mediaUri(3))

        val mixed = ShareIntents.chooserIntent(uris, "Share 2 items", "*/*")
        val target = chooserTarget(mixed)
        assertEquals("*/*", target.type)
        assertEquals(listOf("video/*", "image/*"), types(target))
        assertEquals(listOf("video/*", "image/*"), types(mixed))
        assertTrue(grants(target))
        assertTrue(grants(mixed))
        assertEquals(uris, clipUris(target))
        assertEquals(uris, clipUris(mixed))

        val photos = ShareIntents.chooserIntent(listOf(Uri.parse(photoUri(1))), "Share", "image/*")
        assertEquals("image/*", chooserTarget(photos).type)
        assertEquals(listOf("image/*"), types(photos))

        val starter = Recorder()
        assertTrue(ShareIntents.chooser(listOf(photo(photoUri(1)), media(3)), "Share", starter))
        val started = starter.started.single()
        assertEquals("*/*", chooserTarget(started).type)
        assertTrue(grants(started))
        assertEquals(listOf(Uri.parse(photoUri(1)), mediaUri(3)), clipUris(started))

        val photoOnly = Recorder()
        ShareIntents.chooser(listOf(photo(photoUri(1))), "Share", photoOnly)
        assertEquals("image/*", chooserTarget(photoOnly.started.single()).type)
    }

    @Suppress("DEPRECATION")
    private fun chooserTarget(chooser: Intent): Intent = chooser.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)!!

    // ---------------------------------------------------------------- launcher and store

    @Test
    fun `openApp starts the launch intent, false when there is none`() {
        val starter = Recorder()
        val launch = Intent(Intent.ACTION_MAIN).setPackage(capcut)
        assertTrue(ShareIntents.openApp(launch, starter))
        assertTrue(starter.started.single() === launch)
        assertFalse(ShareIntents.openApp(null, Recorder()))
        assertFalse(ShareIntents.openApp(launch, Recorder(ActivityNotFoundException())))
    }

    @Test
    fun `the store listing is market details only, never a web address`() {
        val intent = ShareIntents.storeIntent(capcut)
        assertEquals(Intent.ACTION_VIEW, intent.action)
        assertEquals("market://details?id=com.lemon.lvoverseas", intent.dataString)
        assertNull(intent.`package`)
        // A package name cannot add a second query parameter.
        assertEquals("market", ShareIntents.storeIntent("a&id=b").data?.scheme)
        assertEquals("a&id=b", ShareIntents.storeIntent("a&id=b").data?.getQueryParameter("id"))
        assertEquals(listOf("id"), ShareIntents.storeIntent("a&id=b").data?.queryParameterNames?.toList())
    }

    @Test
    fun `openStoreListing is false when no store handles it`() {
        val starter = Recorder()
        assertTrue(ShareIntents.openStoreListing(capcut, starter))
        assertEquals("market://details?id=com.lemon.lvoverseas", starter.started.single().dataString)
        assertFalse(ShareIntents.openStoreListing(capcut, Recorder(ActivityNotFoundException())))
        // Only one try: no web address as a fallback.
        val tried = mutableListOf<Intent>()
        assertFalse(ShareIntents.openStoreListing(capcut) { tried += it; throw ActivityNotFoundException() })
        assertEquals(listOf("market"), tried.map { it.data?.scheme })
    }
}
