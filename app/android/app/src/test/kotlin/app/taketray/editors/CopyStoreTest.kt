package app.taketray.editors

import android.content.Context
import android.os.Environment
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import androidx.test.core.app.ApplicationProvider
import java.io.FileNotFoundException
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.ShadowStatFs

/**
 * The MediaStore side of copying (D-122) over [FakeCopyProvider]: the
 * pending row in exactly `Movies/TakeTray/<folder>/` on the primary volume,
 * the original opened read-only on any volume, the name read back after
 * publishing, and deletes that only ever hit TakeTray's own rows in that
 * folder.
 */
@RunWith(RobolectricTestRunner::class)
class CopyStoreTest {
    private val app = ApplicationProvider.getApplicationContext<Context>()
    private val own = "app.taketray.dev"
    private lateinit var store: MediaStoreCopyStore

    @Before
    fun setUp() {
        FakeCopyProvider.install(own)
        store = MediaStoreCopyStore(app.contentResolver, own)
    }

    private val rows get() = FakeCopyProvider.rows
    private val events get() = FakeCopyProvider.events

    private fun detected(
        volume: String,
        id: Long,
    ) = CopySource(volume, id, null, "video/mp4")

    @Test
    fun `insertPending makes a pending row in exactly the folder on the primary volume`() {
        val id = store.insertPending(CopyRoot.MOVIES, "Goa 🌴", "2026-10-12_14-32-05.mp4", "video/mp4")
        val row = rows[id]!!
        assertEquals(MediaStore.VOLUME_EXTERNAL_PRIMARY, row.volume)
        assertEquals("Movies/TakeTray/Goa 🌴/", row.path)
        assertEquals("2026-10-12_14-32-05.mp4", row.name)
        assertTrue(row.pending)
        assertEquals(own, row.owner)
        assertEquals(listOf("insert external_primary"), events)
    }

    @Test
    fun `an original on an SD card is read there and copied to the primary volume`() {
        val bytes = ByteArray(5000) { it.toByte() }
        val original = FakeCopyProvider.add("DCIM/Camera/", "VID_1.mp4", pending = false, owner = "com.camera", volume = "1a2b-3c4d", bytes = bytes)
        val source = store.openSource(detected("1a2b-3c4d", original.id))
        assertEquals(5000L, source.length)
        val read = source.use { it.input.readBytes() }
        assertTrue(read.contentEquals(bytes))
        assertTrue(events.contains("open content://media/1a2b-3c4d/video/media/${original.id} r"))

        val id = store.insertPending(CopyRoot.MOVIES, "Goa", "a.mp4", "video/mp4")
        store.openTarget(id).use { it.write(read) }
        assertEquals(MediaStore.VOLUME_EXTERNAL_PRIMARY, rows[id]!!.volume)
        assertTrue(rows[id]!!.file.readBytes().contentEquals(bytes))
        assertTrue(events.contains("open content://media/external_primary/video/media/$id w"))
        // The original is untouched.
        assertTrue(original.file.readBytes().contentEquals(bytes))
        assertFalse(original.pending)
    }

    @Test
    fun `a picked clip is read through its picker address`() {
        val picked = FakeCopyProvider.add("", "p.mp4", pending = false, owner = null, volume = "picker", bytes = ByteArray(10))
        val uri = "content://media/picker/0/com.android.providers.media.photopicker/media/${picked.id}"
        val source = store.openSource(CopySource(null, null, uri, "video/mp4"))
        source.close()
        assertTrue(events.contains("open $uri r"))
    }

    @Test
    fun `a source with no identity or a non-content address is refused, a missing one throws`() {
        for (bad in listOf(
            CopySource(null, null, null, "video/mp4"),
            CopySource("external_primary", null, null, "video/mp4"),
            CopySource(null, 5, null, "video/mp4"),
            CopySource(null, null, "file:///sdcard/DCIM/a.mp4", "video/mp4"),
        )) {
            try {
                store.openSource(bad)
                fail("expected a refusal")
            } catch (e: IllegalArgumentException) {
                // expected
            }
        }
        try {
            store.openSource(detected("external_primary", 999))
            fail("expected a failure")
        } catch (e: FileNotFoundException) {
            // expected
        }
        assertTrue(events.none { it.startsWith("open file") })
    }

    @Test
    fun `publish clears IS_PENDING and reads back the name MediaStore gave`() {
        val id = store.insertPending(CopyRoot.MOVIES, "Goa", "x.mp4", "video/mp4")
        FakeCopyProvider.renameOnPublish = "x (1).mp4"
        assertEquals(Published(id, "x (1).mp4"), store.publish(id))
        assertFalse(rows[id]!!.pending)
    }

    @Test
    fun `publish fails when the row was not updated or is gone`() {
        val id = store.insertPending(CopyRoot.MOVIES, "Goa", "x.mp4", "video/mp4")
        FakeCopyProvider.updateReturnsZero = true
        try {
            store.publish(id)
            fail("expected a failure")
        } catch (e: IOException) {
            // expected
        }
        FakeCopyProvider.updateReturnsZero = false
        rows.remove(id)
        try {
            store.publish(id)
            fail("expected a failure")
        } catch (e: IOException) {
            // expected
        }
    }

    @Test
    fun `deleteOwn deletes only TakeTray's own row in exactly the folder with that name`() {
        val mine = FakeCopyProvider.add("Movies/TakeTray/Goa/", "a.mp4", pending = false)
        val pendingMine = FakeCopyProvider.add("movies/taketray/goa/", "b.mp4", pending = true)
        val other = FakeCopyProvider.add("Movies/TakeTray/Goa/", "c.mp4", pending = false, owner = "com.other")
        val test = FakeCopyProvider.add("Movies/TakeTray Test/", "d.mp4", pending = false)
        val deeper = FakeCopyProvider.add("Movies/TakeTray/Goa/sub/", "e.mp4", pending = false)
        val goa2 = FakeCopyProvider.add("Movies/TakeTray/Goa2/", "f.mp4", pending = false)
        val camera = FakeCopyProvider.add("DCIM/Camera/", "a.mp4", pending = false)

        // Refused: someone else's, another folder, another name.
        assertFalse(store.deleteOwn(other.id, CopyRoot.MOVIES, "Goa", "c.mp4"))
        assertFalse(store.deleteOwn(test.id, CopyRoot.MOVIES, "Goa", "d.mp4"))
        assertFalse(store.deleteOwn(deeper.id, CopyRoot.MOVIES, "Goa", "e.mp4"))
        assertFalse(store.deleteOwn(goa2.id, CopyRoot.MOVIES, "Goa", "f.mp4"))
        assertFalse(store.deleteOwn(camera.id, CopyRoot.MOVIES, "Goa", "a.mp4"))
        assertFalse(store.deleteOwn(mine.id, CopyRoot.MOVIES, "Goa", "other.mp4"))
        assertEquals(7, rows.size)

        assertTrue(store.deleteOwn(mine.id, CopyRoot.MOVIES, "Goa", "a.mp4"))
        // A pending row of ours, with any name (MediaStore may have renamed it).
        assertTrue(store.deleteOwn(pendingMine.id, CopyRoot.MOVIES, "Goa", null))
        assertNull(rows[mine.id])
        assertNull(rows[pendingMine.id])
        assertEquals(setOf(other.id, test.id, deeper.id, goa2.id, camera.id), rows.keys)
        // The row lookup and the delete both see pending rows.
        assertTrue(events.filter { it.startsWith("query") || it.startsWith("delete") }.all { it.endsWith("true") })
    }

    @Test
    fun `deleteOwn of a row that is already gone is true, a delete that removes nothing is false`() {
        assertTrue(store.deleteOwn(12345, CopyRoot.MOVIES, "Goa", "a.mp4"))
        val mine = FakeCopyProvider.add("Movies/TakeTray/Goa/", "a.mp4", pending = false)
        FakeCopyProvider.deleteError = SecurityException("no")
        try {
            store.deleteOwn(mine.id, CopyRoot.MOVIES, "Goa", "a.mp4")
            fail("expected the failure to pass")
        } catch (e: SecurityException) {
            // expected
        }
        assertNotNull(rows[mine.id])
    }

    @Test
    fun `ownRowsIn lists only TakeTray's own rows in exactly the folder, pending ones included`() {
        val a = FakeCopyProvider.add("Movies/TakeTray/Goa/", "a.mp4", pending = false, bytes = ByteArray(7))
        val b = FakeCopyProvider.add("movies/taketray/GOA/", "b.mp4", pending = true)
        FakeCopyProvider.add("Movies/TakeTray/Goa/", "c.mp4", pending = false, owner = "com.other")
        FakeCopyProvider.add("Movies/TakeTray/Goa/", "n.mp4", pending = false, owner = null)
        FakeCopyProvider.add("Movies/TakeTray Test/", "d.mp4", pending = false)
        FakeCopyProvider.add("Movies/TakeTray/Goa/sub/", "e.mp4", pending = false)
        FakeCopyProvider.add("Movies/TakeTray/Goa2/", "f.mp4", pending = false)
        // The same folder on another volume is not a copy folder.
        FakeCopyProvider.add("Movies/TakeTray/Goa/", "g.mp4", pending = false, volume = "1a2b-3c4d")

        assertEquals(
            listOf(FolderRow(a.id, "a.mp4", 7, false), FolderRow(b.id, "b.mp4", 0, true)),
            store.ownRowsIn(CopyRoot.MOVIES, "Goa"),
        )
        assertEquals(listOf("query ${MediaColumns.RELATIVE_PATH} = ? COLLATE NOCASE true"), events)
    }

    @Test
    fun `ownRowsIn and deletePendingIn check folder and owner themselves even when the provider returns more`() {
        // A provider whose folder query returns every row: the store's own checks still apply.
        FakeCopyProvider.queryIgnoresFolder = true
        val a = FakeCopyProvider.add("Movies/TakeTray/Goa/", "a.mp4", pending = true)
        val test = FakeCopyProvider.add("Movies/TakeTray Test/", "d.mp4", pending = true)
        val deeper = FakeCopyProvider.add("Movies/TakeTray/Goa/sub/", "e.mp4", pending = true)
        val other = FakeCopyProvider.add("Movies/TakeTray/Goa/", "c.mp4", pending = true, owner = "com.other")
        val camera = FakeCopyProvider.add("DCIM/Camera/", "v.mp4", pending = true, owner = null)
        assertEquals(listOf(a.id), store.ownRowsIn(CopyRoot.MOVIES, "Goa").map { it.mediaStoreId })
        assertEquals(1, store.deletePendingIn(CopyRoot.MOVIES, "Goa"))
        assertEquals(setOf(test.id, deeper.id, other.id, camera.id), rows.keys)
    }

    @Test
    fun `a null size is 0 and a failed query throws`() {
        FakeCopyProvider.add("Movies/TakeTray/Goa/", "a.mp4", pending = false)
        FakeCopyProvider.sizeNull = true
        assertEquals(0L, store.ownRowsIn(CopyRoot.MOVIES, "Goa").single().sizeBytes)
        FakeCopyProvider.queryReturnsNull = true
        try {
            store.ownRowsIn(CopyRoot.MOVIES, "Goa")
            fail("expected a failure")
        } catch (e: IOException) {
            // expected
        }
    }

    @Test
    fun `deletePendingIn deletes only TakeTray's own pending rows in exactly the folder`() {
        // What a process that died mid-copy leaves: a pending row next to finished copies.
        val left = FakeCopyProvider.add("Movies/TakeTray/Goa/", "a.mp4", pending = true)
        val left2 = FakeCopyProvider.add("movies/taketray/goa/", "b.mp4", pending = true)
        val finished = FakeCopyProvider.add("Movies/TakeTray/Goa/", "c.mp4", pending = false)
        val otherFolder = FakeCopyProvider.add("Movies/TakeTray/Paris/", "d.mp4", pending = true)
        val test = FakeCopyProvider.add("Movies/TakeTray Test/", "e.mp4", pending = true)
        val deeper = FakeCopyProvider.add("Movies/TakeTray/Goa/sub/", "f.mp4", pending = true)
        val otherOwner = FakeCopyProvider.add("Movies/TakeTray/Goa/", "g.mp4", pending = true, owner = "com.other")

        assertEquals(2, store.deletePendingIn(CopyRoot.MOVIES, "Goa"))
        assertNull(rows[left.id])
        assertNull(rows[left2.id])
        assertEquals(setOf(finished.id, otherFolder.id, test.id, deeper.id, otherOwner.id), rows.keys)
        // Each delete itself only matches a pending row.
        val deletes = events.filter { it.startsWith("delete") }
        assertEquals(2, deletes.size)
        assertTrue(deletes.all { it.endsWith("${MediaColumns.IS_PENDING} = 1 true") })
    }

    @Test
    fun `a row published between the listing and its delete stays`() {
        val row = FakeCopyProvider.add("Movies/TakeTray/Goa/", "a.mp4", pending = true)
        // Published after deletePendingIn listed it and before its delete arrives.
        FakeCopyProvider.beforeDelete = { row.values.put(MediaColumns.IS_PENDING, 0) }
        assertEquals(0, store.deletePendingIn(CopyRoot.MOVIES, "Goa"))
        assertNotNull(rows[row.id])
    }

    // ------------------------------------------------------------ the Pictures root (D-203)

    private fun photo(
        path: String,
        name: String,
        pending: Boolean = false,
        owner: String? = own,
        volume: String = MediaStore.VOLUME_EXTERNAL_PRIMARY,
        bytes: ByteArray = ByteArray(0),
    ) = FakeCopyProvider.add(path, name, pending, owner, volume, bytes, collection = FakeCopyProvider.IMAGES)

    @Test
    fun `a photo is inserted pending into the Images collection under its root - a video into Video`() {
        val jpeg = store.insertPending(CopyRoot.PICTURES, "Goa", "2026-10-12_14-32-05.jpg", "image/jpeg")
        val heic = store.insertPending(CopyRoot.PICTURES, "Goa", "2026-10-12_14-32-06.heic", "IMAGE/HEIC")
        val video = store.insertPending(CopyRoot.PICTURES, "Goa", "2026-10-12_14-32-07.mp4", "video/mp4")
        val lookalike = store.insertPending(CopyRoot.PICTURES, "Goa", "2026-10-12_14-32-08.mp4", "\u0131mage/jpeg")
        val movies = store.insertPending(CopyRoot.MOVIES, "Goa", "2026-10-12_14-32-09.mp4", "video/quicktime")

        for (id in listOf(jpeg, heic, video, lookalike, movies)) {
            assertEquals(MediaStore.VOLUME_EXTERNAL_PRIMARY, rows[id]!!.volume)
            assertTrue(rows[id]!!.pending)
            assertEquals(own, rows[id]!!.owner)
        }
        assertEquals(FakeCopyProvider.IMAGES, rows[jpeg]!!.collection)
        assertEquals(FakeCopyProvider.IMAGES, rows[heic]!!.collection)
        assertEquals(FakeCopyProvider.VIDEO, rows[video]!!.collection)
        assertEquals("a dotless i is not an image type", FakeCopyProvider.VIDEO, rows[lookalike]!!.collection)
        assertEquals(FakeCopyProvider.VIDEO, rows[movies]!!.collection)
        assertEquals("Pictures/TakeTray/Goa/", rows[jpeg]!!.path)
        assertEquals("Pictures/TakeTray/Goa/", rows[video]!!.path)
        assertEquals("Movies/TakeTray/Goa/", rows[movies]!!.path)
        // No MIME type is given: MediaStore takes it from the name.
        assertNull(rows[jpeg]!!.values.getAsString(MediaColumns.MIME_TYPE))

        // The photo's bytes go into its own row, and it is published there.
        val bytes = ByteArray(3000) { (it * 7).toByte() }
        store.openTarget(jpeg).use { it.write(bytes) }
        assertTrue(rows[jpeg]!!.file.readBytes().contentEquals(bytes))
        assertTrue(events.contains("open content://media/external_primary/images/media/$jpeg w"))
        assertEquals(Published(jpeg, "2026-10-12_14-32-05.jpg"), store.publish(jpeg))
        assertFalse(rows[jpeg]!!.pending)
        store.openTarget(video).close()
        assertTrue(events.contains("open content://media/external_primary/video/media/$video w"))
        assertEquals(Published(video, "2026-10-12_14-32-07.mp4"), store.publish(video))

        // deleteOwn finds each in its own collection, under its root only.
        assertFalse(store.deleteOwn(video, CopyRoot.MOVIES, "Goa", "2026-10-12_14-32-07.mp4"))
        assertTrue(store.deleteOwn(heic, CopyRoot.PICTURES, "Goa", null))
        assertTrue(store.deleteOwn(jpeg, CopyRoot.PICTURES, "Goa", "2026-10-12_14-32-05.jpg"))
        assertTrue(store.deleteOwn(video, CopyRoot.PICTURES, "Goa", "2026-10-12_14-32-07.mp4"))
        assertEquals(setOf(lookalike, movies), rows.keys)
    }

    @Test
    fun `a pending row's collection is forgotten on every exit - a publish that fails, a row already gone, a refused or failed delete, a delete`() {
        assertEquals(0, store.pendingCollectionCount())

        // Published: forgotten (characterization).
        val published = store.insertPending(CopyRoot.PICTURES, "Goa", "a.jpg", "image/jpeg")
        assertEquals(1, store.pendingCollectionCount())
        store.publish(published)
        assertEquals(0, store.pendingCollectionCount())

        // A publish that throws, whichever way: forgotten.
        val notUpdated = store.insertPending(CopyRoot.PICTURES, "Goa", "b.jpg", "image/jpeg")
        FakeCopyProvider.updateReturnsZero = true
        try {
            store.publish(notUpdated)
            fail("expected a failure")
        } catch (e: IOException) {
            // expected
        }
        FakeCopyProvider.updateReturnsZero = false
        assertEquals(0, store.pendingCollectionCount())

        // A row already gone when deleteOwn looks for it (true): forgotten.
        val gone = store.insertPending(CopyRoot.PICTURES, "Goa", "c.jpg", "image/jpeg")
        rows.remove(gone)
        assertTrue(store.deleteOwn(gone, CopyRoot.PICTURES, "Goa", "c.jpg"))
        assertEquals(0, store.pendingCollectionCount())

        // A delete that is refused (not ours to delete, false): forgotten.
        val refused = store.insertPending(CopyRoot.PICTURES, "Goa", "d.jpg", "image/jpeg")
        assertFalse(store.deleteOwn(refused, CopyRoot.PICTURES, "Goa", "other.jpg"))
        assertEquals(0, store.pendingCollectionCount())

        // A delete that fails: forgotten.
        val failing = store.insertPending(CopyRoot.PICTURES, "Goa", "e.jpg", "image/jpeg")
        FakeCopyProvider.deleteError = SecurityException("no")
        try {
            store.deleteOwn(failing, CopyRoot.PICTURES, "Goa", "e.jpg")
            fail("expected the failure to pass")
        } catch (e: SecurityException) {
            // expected
        }
        FakeCopyProvider.deleteError = null
        assertEquals(0, store.pendingCollectionCount())

        // A delete that works: forgotten (characterization).
        val deleted = store.insertPending(CopyRoot.PICTURES, "Goa", "f.jpg", "image/jpeg")
        assertTrue(store.deleteOwn(deleted, CopyRoot.PICTURES, "Goa", "f.jpg"))
        assertEquals(0, store.pendingCollectionCount())
    }

    @Test
    fun `ownRowsIn Pictures Goa reads both collections, own rows only`() {
        val p = photo("Pictures/TakeTray/Goa/", "a.jpg", bytes = ByteArray(7))
        val v = FakeCopyProvider.add("pictures/taketray/GOA/", "b.mp4", pending = true)
        val pending = photo("Pictures/TakeTray/Goa/", "c.heic", pending = true)
        photo("Pictures/TakeTray/Goa/", "d.jpg", owner = "com.other")
        photo("Pictures/TakeTray/Goa/", "e.jpg", owner = null)
        photo("Pictures/TakeTray Test/", "f.jpg")
        photo("Pictures/TakeTray Test/Goa/", "g.jpg")
        photo("Pictures/TakeTray/Goa/sub/", "h.jpg")
        photo("DCIM/TakeTray/Goa/", "i.jpg")
        photo("Pictures/TakeTray/Goa/", "j.jpg", volume = "1a2b-3c4d")
        val m = FakeCopyProvider.add("Movies/TakeTray/Goa/", "k.mp4", pending = false)

        assertEquals(
            listOf(FolderRow(p.id, "a.jpg", 7, false), FolderRow(v.id, "b.mp4", 0, true), FolderRow(pending.id, "c.heic", 0, true)),
            store.ownRowsIn(CopyRoot.PICTURES, "Goa"),
        )
        assertEquals(listOf(FolderRow(m.id, "k.mp4", 0, false)), store.ownRowsIn(CopyRoot.MOVIES, "Goa"))

        // A provider whose folder query returns every row: the store's own checks still apply.
        FakeCopyProvider.queryIgnoresFolder = true
        assertEquals(listOf(p.id, v.id, pending.id), store.ownRowsIn(CopyRoot.PICTURES, "Goa").map { it.mediaStoreId })
        assertEquals(listOf(m.id), store.ownRowsIn(CopyRoot.MOVIES, "Goa").map { it.mediaStoreId })
    }

    @Test
    fun `deletePendingIn deletes own pending rows of both collections and nothing else`() {
        val leftPhoto = photo("Pictures/TakeTray/Goa/", "a.jpg", pending = true)
        val leftVideo = FakeCopyProvider.add("pictures/taketray/goa/", "b.mp4", pending = true)
        val finished = photo("Pictures/TakeTray/Goa/", "c.jpg")
        val otherOwner = photo("Pictures/TakeTray/Goa/", "d.jpg", pending = true, owner = "com.other")
        val test = photo("Pictures/TakeTray Test/", "e.jpg", pending = true)
        val deeper = photo("Pictures/TakeTray/Goa/sub/", "f.jpg", pending = true)
        val movies = FakeCopyProvider.add("Movies/TakeTray/Goa/", "g.mp4", pending = true)
        val paris = photo("Pictures/TakeTray/Paris/", "h.jpg", pending = true)

        assertEquals(2, store.deletePendingIn(CopyRoot.PICTURES, "Goa"))
        assertNull(rows[leftPhoto.id])
        assertNull(rows[leftVideo.id])
        assertEquals(setOf(finished.id, otherOwner.id, test.id, deeper.id, movies.id, paris.id), rows.keys)
        val deletes = events.filter { it.startsWith("delete") }
        assertEquals(2, deletes.size)
        assertTrue(deletes.all { it.endsWith("${MediaColumns.IS_PENDING} = 1 true") })

        // The Movies folder of the same name is another folder.
        assertEquals(1, store.deletePendingIn(CopyRoot.MOVIES, "Goa"))
        assertEquals(setOf(finished.id, otherOwner.id, test.id, deeper.id, paris.id), rows.keys)
    }

    @Test
    fun `availableBytes reads the primary volume`() {
        val primary = Environment.getExternalStorageDirectory()
        ShadowStatFs.registerStats(primary, 1000, 300, 200)
        val real = MediaStoreCopyStore(app.contentResolver, own)
        assertEquals(200L * ShadowStatFs.BLOCK_SIZE, real.availableBytes())
        assertEquals(42L, MediaStoreCopyStore(app.contentResolver, own) { 42L }.availableBytes())
    }
}
