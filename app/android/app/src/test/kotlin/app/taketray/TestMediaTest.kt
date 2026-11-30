package app.taketray

import android.content.ContentResolver
import android.content.Context
import android.graphics.BitmapFactory
import android.provider.MediaStore.MediaColumns
import androidx.test.core.app.ApplicationProvider
import java.io.FileNotFoundException
import java.io.IOException
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * Putting test videos into MediaStore and taking them out again (D-77), on a
 * small in-memory stand-in for the media provider. What only the real provider
 * can show (that a pending row is published, that deleting an own file needs no
 * dialog, the owner column) is proven on the phone by the Patrol tests.
 */
@RunWith(RobolectricTestRunner::class)
class TestMediaTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val resolver: ContentResolver = context.contentResolver
    private val own = context.packageName
    private val folder = "Movies/TakeTray Test/"
    private val sentFolder = "Movies/TakeTray Test/WhatsApp/Sent/"
    private val photoFolder = "Pictures/TakeTray Test/"
    private lateinit var media: TestMedia

    @Before
    fun setUp() {
        FakeVideoStore.install(callerPackage = own)
        media = TestMedia(resolver, own)
    }

    private fun seed(
        path: String?,
        owner: String?,
        pending: Boolean = false,
        collection: String = FakeVideoStore.VIDEO,
    ): FakeVideoStore.Row =
        FakeVideoStore.add(
            android.content.ContentValues().apply {
                put(MediaColumns.DISPLAY_NAME, "seed.mp4")
                if (path != null) put(MediaColumns.RELATIVE_PATH, path)
                put(MediaColumns.IS_PENDING, if (pending) 1 else 0)
            },
            owner,
            collection,
        )

    // ---- insertVideo ----

    @Test
    fun `insert makes a pending row in the test folder, writes the bytes, then publishes it`() {
        val bytes = byteArrayOf(1, 2, 3, 4, 5)
        val made = media.insertVideo(bytes, "clip-a.mp4")

        assertEquals(listOf("insert", "write", "update"), FakeVideoStore.events)
        assertEquals("external_primary", made.volumeName)
        val row = FakeVideoStore.rows.getValue(made.mediaStoreId)
        assertEquals(folder, row.path)
        assertEquals("clip-a.mp4", row.values.getAsString(MediaColumns.DISPLAY_NAME))
        assertEquals("video/mp4", row.values.getAsString(MediaColumns.MIME_TYPE))
        assertEquals("published, not pending", 0, row.values.getAsInteger(MediaColumns.IS_PENDING))
        assertEquals(own, row.owner)
        assertArrayEquals(bytes, row.file.readBytes())
    }

    @Test
    fun `insert into the Sent sub-folder makes a row there, and only when asked`() {
        val plain = media.insertVideo(byteArrayOf(1), "plain.mp4")
        val sent = media.insertVideo(byteArrayOf(2), "sent.mp4", inWhatsAppSent = true)

        assertEquals(folder, FakeVideoStore.rows.getValue(plain.mediaStoreId).path)
        assertEquals(sentFolder, FakeVideoStore.rows.getValue(sent.mediaStoreId).path)
        assertEquals(own, FakeVideoStore.rows.getValue(sent.mediaStoreId).owner)
    }

    @Test
    fun `an own video in the Sent sub-folder is deleted`() {
        val sent = media.insertVideo(byteArrayOf(2), "sent.mp4", inWhatsAppSent = true)

        assertTrue(media.deleteVideo(sent.mediaStoreId))
        assertTrue(FakeVideoStore.rows.isEmpty())
    }

    @Test
    fun `a row of another app in the Sent sub-folder is refused and nothing is deleted`() {
        val row = seed(sentFolder, "com.whatsapp")

        assertThrows(TestMediaRefused::class.java) { media.deleteVideo(row.id) }
        assertTrue(FakeVideoStore.rows.containsKey(row.id))
    }

    @Test
    fun `leftovers removes this app's rows in both folders, counts the others, deletes nothing else`() {
        val a = media.insertVideo(byteArrayOf(1), "a.mp4")
        val b = media.insertVideo(byteArrayOf(2), "b.mp4", inWhatsAppSent = true)
        val foreign = seed(sentFolder, "com.whatsapp")
        val elsewhere = seed("Movies/TakeTray Test/WhatsApp/", own)

        val cleanup = media.deleteLeftovers()

        assertEquals(2, cleanup.deleted)
        assertEquals(1, cleanup.refused)
        assertFalse(FakeVideoStore.rows.containsKey(a.mediaStoreId))
        assertFalse(FakeVideoStore.rows.containsKey(b.mediaStoreId))
        assertTrue(FakeVideoStore.rows.containsKey(foreign.id))
        assertTrue("a folder that is neither is not even looked at", FakeVideoStore.rows.containsKey(elsewhere.id))
    }

    @Test
    fun `the row is still pending when the bytes are written`() {
        // The row is only published after the write: a scan must not see half a file.
        media.insertVideo(byteArrayOf(9), "clip-b.mp4")

        assertEquals(true, FakeVideoStore.pendingAtWrite)
        assertEquals(0, FakeVideoStore.rows.values.single().values.getAsInteger(MediaColumns.IS_PENDING))
    }

    @Test
    fun `a failure while writing deletes the half-made row and goes on`() {
        FakeVideoStore.writeError = FileNotFoundException("disk full")

        assertThrows(FileNotFoundException::class.java) { media.insertVideo(byteArrayOf(1), "clip-c.mp4") }

        assertTrue("the half-made row is gone", FakeVideoStore.rows.isEmpty())
        assertTrue(FakeVideoStore.events.contains("delete"))
    }

    @Test
    fun `a provider that makes no row is an error and leaves nothing`() {
        FakeVideoStore.insertReturnsNull = true

        assertThrows(IOException::class.java) { media.insertVideo(byteArrayOf(1), "clip-d.mp4") }

        assertTrue(FakeVideoStore.rows.isEmpty())
        assertEquals(listOf("insert"), FakeVideoStore.events)
    }

    @Test
    fun `empty bytes and a name with a slash are refused before anything is inserted`() {
        assertThrows(IllegalArgumentException::class.java) { media.insertVideo(ByteArray(0), "x.mp4") }
        assertThrows(IllegalArgumentException::class.java) { media.insertVideo(byteArrayOf(1), "../x.mp4") }
        assertThrows(IllegalArgumentException::class.java) { media.insertVideo(byteArrayOf(1), " ") }
        assertTrue(FakeVideoStore.events.isEmpty())
    }

    // ---- deleteVideo ----

    @Test
    fun `an own test video is deleted`() {
        val made = media.insertVideo(byteArrayOf(1), "clip-e.mp4")

        assertTrue(media.deleteVideo(made.mediaStoreId))

        assertTrue(FakeVideoStore.rows.isEmpty())
    }

    @Test
    fun `deleting a row that is gone is not an error`() {
        val made = media.insertVideo(byteArrayOf(1), "clip-f.mp4")
        assertTrue(media.deleteVideo(made.mediaStoreId))

        assertFalse(media.deleteVideo(made.mediaStoreId))
        assertFalse(media.deleteVideo(987654321L))
    }

    @Test
    fun `a pending own row in the test folder can be deleted`() {
        val row = seed(folder, own, pending = true)

        assertTrue("pending rows are included in the lookup", media.deleteVideo(row.id))

        assertTrue(FakeVideoStore.rows.isEmpty())
    }

    @Test
    fun `a row owned by another app is refused and nothing is deleted`() {
        val row = seed(folder, "com.sec.android.gallery3d")

        assertThrows(TestMediaRefused::class.java) { media.deleteVideo(row.id) }

        assertTrue(FakeVideoStore.rows.containsKey(row.id))
        assertFalse("no delete was sent", FakeVideoStore.events.contains("delete"))
    }

    @Test
    fun `a row with no owner is refused`() {
        val row = seed(folder, null)

        assertThrows(TestMediaRefused::class.java) { media.deleteVideo(row.id) }

        assertTrue(FakeVideoStore.rows.containsKey(row.id))
        assertFalse(FakeVideoStore.events.contains("delete"))
    }

    @Test
    fun `the release app's file in the test folder is refused`() {
        val row = seed(folder, "app.taketray")

        assertThrows(TestMediaRefused::class.java) { media.deleteVideo(row.id) }

        assertTrue(FakeVideoStore.rows.containsKey(row.id))
    }

    @Test
    fun `an own file outside the test folder is refused`() {
        for (path in listOf("DCIM/Camera/", "Movies/", "movies/taketray test2/", "Movies/TakeTray Test/sub/", null)) {
            val row = seed(path, own)

            assertThrows("folder '$path'", TestMediaRefused::class.java) { media.deleteVideo(row.id) }

            assertTrue("folder '$path'", FakeVideoStore.rows.containsKey(row.id))
        }
        assertFalse(FakeVideoStore.events.contains("delete"))
    }

    // ---- deleteLeftovers ----

    @Test
    fun `leftovers removes this app's rows in the test folder, pending ones too, and leaves the rest`() {
        val published = seed(folder, own)
        val pending = seed(folder, own, pending = true)
        val foreign = seed(folder, "com.sec.android.gallery3d")
        val elsewhere = seed("DCIM/Camera/", own)

        val done = media.deleteLeftovers()

        assertEquals(2, done.deleted)
        assertEquals("the foreign row in the folder is counted, not deleted", 1, done.refused)
        assertEquals(setOf(foreign.id, elsewhere.id), FakeVideoStore.rows.keys)
        assertFalse(FakeVideoStore.rows.containsKey(published.id))
        assertFalse(FakeVideoStore.rows.containsKey(pending.id))
    }

    @Test
    fun `leftovers with nothing to do deletes nothing`() {
        val done = media.deleteLeftovers()

        assertEquals(TestMedia.Cleanup(0, 0), done)
        assertFalse(FakeVideoStore.events.contains("delete"))
    }

    @Test
    fun `leftovers removes this app's rows whatever the case of the folder`() {
        val exact = seed(folder, own)
        val upper = seed("MOVIES/TAKETRAY TEST/", own)
        val mixed = seed("Movies/Taketray Test/", own)
        val lower = seed("movies/taketray test/", own)

        val done = media.deleteLeftovers()

        assertEquals(TestMedia.Cleanup(4, 0), done)
        assertTrue(FakeVideoStore.rows.isEmpty())
        assertEquals(4, listOf(exact, upper, mixed, lower).size)
    }

    @Test
    fun `leftovers counts another package's row in the folder, in any case, and never deletes it`() {
        val foreign = seed(folder, "com.sec.android.gallery3d")
        val foreignUpper = seed("MOVIES/TAKETRAY TEST/", "com.sec.android.gallery3d")
        val releaseApp = seed("Movies/Taketray Test/", "app.taketray")
        val unknown = seed("movies/taketray test/", null)
        val mine = seed("Movies/TakeTray Test/", own)

        val done = media.deleteLeftovers()

        assertEquals(1, done.deleted)
        assertEquals("four rows of others are counted", 4, done.refused)
        assertEquals(setOf(foreign.id, foreignUpper.id, releaseApp.id, unknown.id), FakeVideoStore.rows.keys)
        assertFalse(FakeVideoStore.rows.containsKey(mine.id))
    }

    @Test
    fun `leftovers deletes a pending row in a case variant`() {
        seed("MOVIES/TAKETRAY TEST/", own, pending = true)
        seed("Movies/TakeTray Test/", own, pending = true)

        val done = media.deleteLeftovers()

        assertEquals(TestMedia.Cleanup(2, 0), done)
        assertTrue(FakeVideoStore.rows.isEmpty())
    }

    @Test
    fun `leftovers leaves a folder that only starts with the same text alone, counted nowhere`() {
        val near =
            listOf("Movies/TakeTray Test2/", "Movies/TakeTray Tests/", "Movies/TakeTray Test/sub/", "Movies/TakeTray/", "movies/taketray test2/", "Movies/")
                .flatMap { listOf(seed(it, own), seed(it, "com.sec.android.gallery3d")) }

        val done = media.deleteLeftovers()

        assertEquals(TestMedia.Cleanup(0, 0), done)
        assertEquals(near.map { it.id }.toSet(), FakeVideoStore.rows.keys)
        assertFalse(FakeVideoStore.events.contains("delete"))
    }

    @Test
    fun `deleteVideo accepts an own row in a case variant of the folder, not another package's`() {
        val mine = seed("MOVIES/TAKETRAY TEST/", own)
        val theirs = seed("MOVIES/TAKETRAY TEST/", "com.sec.android.gallery3d")

        assertTrue(media.deleteVideo(mine.id))
        assertThrows(TestMediaRefused::class.java) { media.deleteVideo(theirs.id) }

        assertEquals(setOf(theirs.id), FakeVideoStore.rows.keys)
    }

    // ---- photos (D-209) ----

    @Test
    fun `insertPhoto writes a JPEG into the Images collection in PHOTO_FOLDER with DATE_TAKEN`() {
        val takenAt = 1_700_000_123_456L

        val id = media.insertPhoto(takenAt)

        assertEquals(listOf("insert", "write", "update"), FakeVideoStore.events)
        val row = FakeVideoStore.rows.getValue(id)
        assertEquals("the Images collection, not Video", FakeVideoStore.IMAGES, row.collection)
        assertEquals(photoFolder, row.path)
        assertEquals("image/jpeg", row.values.getAsString(MediaColumns.MIME_TYPE))
        assertEquals(takenAt, row.values.getAsLong(MediaColumns.DATE_TAKEN))
        assertEquals("published, not pending", 0, row.values.getAsInteger(MediaColumns.IS_PENDING))
        assertEquals(own, row.owner)
        assertTrue(row.values.getAsString(MediaColumns.DISPLAY_NAME).endsWith(".jpg"))
        val bytes = row.file.readBytes()
        assertEquals("a JPEG starts with the SOI marker", 0xFF.toByte(), bytes[0])
        assertEquals(0xD8.toByte(), bytes[1])
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        assertEquals("decoded ${bounds.outWidth}x${bounds.outHeight}", 96, bounds.outWidth)
        assertEquals("decoded ${bounds.outWidth}x${bounds.outHeight}", 128, bounds.outHeight)
    }

    @Test
    fun `insertPhoto's row is still pending when the bytes are written`() {
        media.insertPhoto(1_700_000_000_000L)

        assertEquals(true, FakeVideoStore.pendingAtWrite)
    }

    @Test
    fun `two photos get two rows and never the video collection`() {
        val a = media.insertPhoto(1_700_000_000_000L)
        val b = media.insertPhoto(1_700_000_001_000L)

        assertTrue(a != b)
        assertEquals(setOf(FakeVideoStore.IMAGES), FakeVideoStore.rows.values.map { it.collection }.toSet())
    }

    @Test
    fun `a failure while writing a photo deletes the half-made row and goes on`() {
        FakeVideoStore.writeError = FileNotFoundException("disk full")

        assertThrows(FileNotFoundException::class.java) { media.insertPhoto(1_700_000_000_000L) }

        assertTrue("the half-made row is gone", FakeVideoStore.rows.isEmpty())
        assertTrue(FakeVideoStore.events.contains("delete"))
    }

    @Test
    fun `a provider that makes no row for a photo is an error and leaves nothing`() {
        FakeVideoStore.insertReturnsNull = true

        assertThrows(IOException::class.java) { media.insertPhoto(1_700_000_000_000L) }

        assertTrue(FakeVideoStore.rows.isEmpty())
        assertEquals(listOf("insert"), FakeVideoStore.events)
    }

    @Test
    fun `photoUri is the Images collection's address of the id`() {
        assertEquals("content://media/external_primary/images/media/42", media.photoUri(42L))
    }

    @Test
    fun `an own test photo is deleted, a second delete is false`() {
        val id = media.insertPhoto(1_700_000_000_000L)

        assertTrue(media.deletePhoto(id))
        assertFalse(media.deletePhoto(id))

        assertTrue(FakeVideoStore.rows.isEmpty())
    }

    @Test
    fun `a photo of another app, in another folder or with no owner is refused and nothing is deleted`() {
        val foreign = seed(photoFolder, "com.sec.android.gallery3d", collection = FakeVideoStore.IMAGES)
        val release = seed(photoFolder, "app.taketray", collection = FakeVideoStore.IMAGES)
        val unowned = seed(photoFolder, null, collection = FakeVideoStore.IMAGES)
        val realCopies = seed("Pictures/TakeTray/Goa/", own, collection = FakeVideoStore.IMAGES)
        val camera = seed("DCIM/Camera/", own, collection = FakeVideoStore.IMAGES)

        for (row in listOf(foreign, release, unowned, realCopies, camera)) {
            assertThrows(TestMediaRefused::class.java) { media.deletePhoto(row.id) }
            assertTrue(FakeVideoStore.rows.containsKey(row.id))
        }
        assertFalse(FakeVideoStore.events.contains("delete"))
    }

    @Test
    fun `deletePhoto never reaches a video row and deleteVideo never reaches a photo row`() {
        val video = media.insertVideo(byteArrayOf(1), "v.mp4")
        val photo = media.insertPhoto(1_700_000_000_000L)

        assertFalse("a photo call does not find a video id", media.deletePhoto(video.mediaStoreId))
        assertFalse("a video call does not find a photo id", media.deleteVideo(photo))

        assertEquals(setOf(video.mediaStoreId, photo), FakeVideoStore.rows.keys)
    }

    @Test
    fun `deleteLeftovers removes own photos and videos from both test folders only`() {
        val video = media.insertVideo(byteArrayOf(1), "v.mp4")
        val sent = media.insertVideo(byteArrayOf(2), "s.mp4", inWhatsAppSent = true)
        val photo = media.insertPhoto(1_700_000_000_000L)
        val pendingPhoto = seed(photoFolder, own, pending = true, collection = FakeVideoStore.IMAGES)
        val upperPhoto = seed("PICTURES/TAKETRAY TEST/", own, collection = FakeVideoStore.IMAGES)
        val foreignPhoto = seed(photoFolder, "com.sec.android.gallery3d", collection = FakeVideoStore.IMAGES)
        val realCopy = seed("Pictures/TakeTray/Goa/", own, collection = FakeVideoStore.IMAGES)
        val realCopyVideo = seed("Pictures/TakeTray/Goa/", own)
        val moviesCopy = seed("Movies/TakeTray/Goa/", own)
        val camera = seed("DCIM/Camera/", own, collection = FakeVideoStore.IMAGES)
        val subFolder = seed("Pictures/TakeTray Test/sub/", own, collection = FakeVideoStore.IMAGES)

        val cleanup = media.deleteLeftovers()

        assertEquals("two videos and three own photos", 5, cleanup.deleted)
        assertEquals("the foreign photo is counted", 1, cleanup.refused)
        for (id in listOf(video.mediaStoreId, sent.mediaStoreId, photo, pendingPhoto.id, upperPhoto.id)) {
            assertFalse(FakeVideoStore.rows.containsKey(id))
        }
        assertEquals(
            setOf(foreignPhoto.id, realCopy.id, realCopyVideo.id, moviesCopy.id, camera.id, subFolder.id),
            FakeVideoStore.rows.keys,
        )
    }
}
