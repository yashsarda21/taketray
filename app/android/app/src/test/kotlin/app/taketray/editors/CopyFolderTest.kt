package app.taketray.editors

import android.app.Application
import android.content.ContentResolver
import android.content.ContentUris
import android.provider.MediaStore
import androidx.test.core.app.ApplicationProvider
import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * The copy folder guard (D-121) on a real SQLite table through a strict query
 * builder: a row is deleted only when it is exactly in
 * `Movies/TakeTray/<folder>/` (any case), has the recorded name and is owned
 * by TakeTray. Everything else is refused and left untouched.
 */
@RunWith(RobolectricTestRunner::class)
class CopyFolderTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()
    private val ours get() = app.packageName
    private val other = "com.other.app"
    private lateinit var folder: CopyFolder

    @Before
    fun setUp() {
        CopyFolderProvider.install()
        folder = CopyFolder(app.contentResolver, ours)
    }

    private fun ref(
        id: Long,
        folderName: String = "Goa",
        name: String = "2026-10-12_14-32-05.mp4",
        root: EditorsRootMsg = EditorsRootMsg.MOVIES,
    ) = CopyFileRefMsg(id, folderName, name, root)

    private fun own(
        id: Long,
        path: String? = "Movies/TakeTray/Goa/",
        name: String? = "2026-10-12_14-32-05.mp4",
        owner: String? = null,
        size: Long? = 1_000_000,
        pending: Boolean = false,
        trashed: Boolean = false,
    ) = CopyFolderProvider.add(id, path, name, owner ?: ours, size, pending, trashed)

    private fun itemUri(id: Long) = ContentUris.withAppendedId(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), id)

    private fun imageUri(id: Long) = ContentUris.withAppendedId(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), id)

    private val photoName = "2026-10-12_14-32-05.jpg"

    /** A ref under the Pictures root. */
    private fun pictures(
        id: Long,
        folderName: String = "Goa",
        name: String = photoName,
    ) = ref(id, folderName, name, EditorsRootMsg.PICTURES)

    /** A row of the Images collection; the defaults make a finished photo copy of ours in `Pictures/TakeTray/Goa/`. */
    private fun photo(
        id: Long,
        path: String? = "Pictures/TakeTray/Goa/",
        name: String? = photoName,
        owner: String? = null,
        size: Long? = 1_000_000,
        pending: Boolean = false,
        trashed: Boolean = false,
    ) = CopyFolderProvider.add(id, path, name, owner ?: ours, size, pending, trashed, collection = CopyFolderProvider.IMAGES)

    // ------------------------------------------------------------ the guard

    @Test
    fun `the guard needs the folder, the exact name and TakeTray as owner`() {
        val r = ref(1)
        fun allows(
            path: String?,
            name: String?,
            owner: String?,
            ref: CopyFileRefMsg = r,
        ) = CopyFolder.allowsDelete(path, name, owner, ref, "app.taketray")
        assertTrue(allows("Movies/TakeTray/Goa/", "2026-10-12_14-32-05.mp4", "app.taketray"))
        assertTrue(allows("movies/taketray/GOA/", "2026-10-12_14-32-05.mp4", "app.taketray"))
        assertFalse(allows("Movies/TakeTray Test/", "2026-10-12_14-32-05.mp4", "app.taketray"))
        assertFalse(allows("Movies/TakeTray/Goa/sub/", "2026-10-12_14-32-05.mp4", "app.taketray"))
        assertFalse(allows("DCIM/Camera/", "2026-10-12_14-32-05.mp4", "app.taketray"))
        assertFalse(allows(null, "2026-10-12_14-32-05.mp4", "app.taketray"))
        assertFalse(allows("Movies/TakeTray/Goa/", "2026-10-12_14-32-06.mp4", "app.taketray"))
        assertFalse("the name is compared exactly", allows("Movies/TakeTray/Goa/", "2026-10-12_14-32-05.MP4", "app.taketray"))
        assertFalse(allows("Movies/TakeTray/Goa/", null, "app.taketray"))
        assertFalse(allows("Movies/TakeTray/Goa/", "2026-10-12_14-32-05.mp4", "app.taketray.dev"))
        assertFalse(allows("Movies/TakeTray/Goa/", "2026-10-12_14-32-05.mp4", null))
        assertFalse(allows("Movies/TakeTray/Goa/", "2026-10-12_14-32-05.mp4", "com.other.app"))
    }

    @Test
    fun `a folder name that is not one plain segment is refused`() {
        for (bad in listOf("", ".", "..", "Goa/sub", "../DCIM", "Goa/", "/Goa", "Go\u0000a")) {
            val path = CopyFolderPath.relativePath(CopyRoot.MOVIES, bad)
            assertFalse(
                "folder '$bad'",
                CopyFolder.allowsDelete(path, "a.mp4", "app.taketray", CopyFileRefMsg(1, bad, "a.mp4", EditorsRootMsg.MOVIES), "app.taketray"),
            )
        }
    }

    // ------------------------------------------------------------ deleteCopies

    @Test
    fun `deleteCopies deletes TakeTray's own copy`() {
        own(1)
        own(2, path = "movies/taketray/goa/")

        val report = folder.deleteCopies(listOf(ref(1), ref(2)))

        assertEquals(listOf(1L, 2L), report.deleted)
        assertEquals(emptyList<Long>(), report.gone + report.refused + report.failed)
        assertEquals(emptyList<Long>(), CopyFolderProvider.ids())
    }

    @Test
    fun `deleteCopies refuses and leaves every other row untouched`() {
        own(10, path = "Movies/TakeTray Test/")
        own(11, path = "DCIM/Camera/")
        own(12, path = "Movies/TakeTray/Goa/sub/")
        own(13, path = "Movies/TakeTray/Goa2/")
        own(14, name = "other.mp4")
        own(15, owner = other)
        CopyFolderProvider.add(16, "Movies/TakeTray/Goa/", "2026-10-12_14-32-05.mp4", owner = null)
        own(17, name = "2026-10-12_14-32-05.MP4")
        own(18, path = null)
        own(19, path = "Movies/TakeTray/Goa/sub/")

        val report =
            folder.deleteCopies(
                listOf(ref(10), ref(11), ref(12), ref(13), ref(14), ref(15), ref(16), ref(17), ref(18), ref(19, folderName = "Goa/sub")),
            )

        assertEquals((10L..19L).toList(), report.refused)
        assertEquals(emptyList<Long>(), report.deleted + report.gone + report.failed)
        assertEquals((10L..19L).toList(), CopyFolderProvider.ids())
        assertTrue("nothing was even tried", CopyFolderProvider.deletes.isEmpty())
    }

    @Test
    fun `an id with no row is gone, and the rest go on`() {
        own(1)
        own(3)

        val report = folder.deleteCopies(listOf(ref(1), ref(2), ref(3)))

        assertEquals(listOf(1L, 3L), report.deleted)
        assertEquals(listOf(2L), report.gone)
    }

    @Test
    fun `a delete that throws is failed and the rest continue`() {
        own(1)
        own(2)
        own(3)
        CopyFolderProvider.deleteFailure[2] = SecurityException("no")
        CopyFolderProvider.deleteFailure[3] = IllegalStateException("broken")

        val report = folder.deleteCopies(listOf(ref(1), ref(2), ref(3)))

        assertEquals(listOf(1L), report.deleted)
        assertEquals(listOf(2L, 3L), report.failed)
        assertEquals(listOf(2L, 3L), CopyFolderProvider.ids())
    }

    @Test
    fun `own pending and trashed copies are deleted too`() {
        own(1, pending = true)
        own(2, trashed = true)

        val report = folder.deleteCopies(listOf(ref(1), ref(2)))

        assertEquals(listOf(1L, 2L), report.deleted)
        assertEquals(emptyList<Long>(), CopyFolderProvider.ids())
    }

    @Test
    fun `a row that changes between the check and the delete is not deleted`() {
        own(1)
        own(2)
        CopyFolderProvider.beforeDelete = { id -> if (id == 1L) CopyFolderProvider.rename(1, "someone-else.mp4") }

        val report = folder.deleteCopies(listOf(ref(1), ref(2)))

        assertEquals(listOf(2L), report.deleted)
        assertEquals(listOf(1L), report.gone)
        assertEquals(listOf(1L), CopyFolderProvider.ids())
    }

    @Test
    fun `a row that moves to another folder between the check and the delete is not deleted`() {
        own(1)
        own(2)
        CopyFolderProvider.beforeDelete = { id -> if (id == 1L) CopyFolderProvider.move(1, "DCIM/Camera/") }

        val report = folder.deleteCopies(listOf(ref(1), ref(2)))

        assertEquals(listOf(2L), report.deleted)
        assertEquals(listOf(1L), report.gone)
        assertTrue(report.refused.isEmpty() && report.failed.isEmpty())
        assertEquals(listOf(1L), CopyFolderProvider.ids())
    }

    @Test
    fun `a row whose owner changes between the check and the delete is not deleted`() {
        own(1)
        own(2)
        CopyFolderProvider.beforeDelete = { id -> if (id == 1L) CopyFolderProvider.setOwner(1, other) }

        val report = folder.deleteCopies(listOf(ref(1), ref(2)))

        assertEquals(listOf(2L), report.deleted)
        assertEquals(listOf(1L), report.gone)
        assertTrue(report.refused.isEmpty() && report.failed.isEmpty())
        assertEquals(listOf(1L), CopyFolderProvider.ids())
    }

    @Test
    fun `the same id twice is reported once, as deleted (T4-M2)`() {
        own(1)
        own(2)

        val report = folder.deleteCopies(listOf(ref(1), ref(2), ref(1)))

        assertEquals(listOf(1L, 2L), report.deleted)
        assertEquals(emptyList<Long>(), report.gone + report.refused + report.failed)
        assertEquals(1, CopyFolderProvider.deletes.count { it.uri == itemUri(1) })
    }

    @Test
    fun `two refs for one id with different names give one outcome, the first ref wins (T4-M2)`() {
        own(1)
        // Wrong name first: refused, and the second ref does not delete it.
        val refused = folder.deleteCopies(listOf(ref(1, name = "other.mp4"), ref(1)))
        assertEquals(listOf(1L), refused.refused)
        assertEquals(emptyList<Long>(), refused.deleted + refused.gone + refused.failed)
        assertEquals(listOf(1L), CopyFolderProvider.ids())

        // Right name first: deleted, and the wrong second ref adds no "refused".
        val deleted = folder.deleteCopies(listOf(ref(1), ref(1, name = "other.mp4")))
        assertEquals(listOf(1L), deleted.deleted)
        assertEquals(emptyList<Long>(), deleted.gone + deleted.refused + deleted.failed)
        assertEquals(emptyList<Long>(), CopyFolderProvider.ids())
    }

    @Test
    fun `a row whose id is reused by another app's video in another folder is not deleted`() {
        own(1)
        CopyFolderProvider.beforeDelete = { id ->
            CopyFolderProvider.remove(id)
            CopyFolderProvider.add(id, "DCIM/Camera/", "2026-10-12_14-32-05.mp4", other)
        }

        val report = folder.deleteCopies(listOf(ref(1)))

        assertTrue(report.deleted.isEmpty())
        assertEquals(listOf(1L), report.gone)
        assertEquals(listOf(1L), CopyFolderProvider.ids())
    }

    @Test
    fun `a lookalike folder row is refused and untouched`() {
        own(1, path = "Movies/Ta\u212AeTray/Goa/") // Kelvin sign for the k
        own(2, path = "Movies/TakeTray/Goa tr\u0131p/", name = "a.mp4") // dotless i
        val report = folder.deleteCopies(listOf(ref(1), ref(2, folderName = "Goa trip", name = "a.mp4")))
        assertEquals(listOf(1L, 2L), report.refused)
        assertTrue(report.deleted.isEmpty())
        assertTrue(CopyFolderProvider.deletes.isEmpty())
        assertEquals(listOf(1L, 2L), CopyFolderProvider.ids())
    }

    @Test
    fun `the delete names the row by its item URI on the primary volume`() {
        own(7)
        folder.deleteCopies(listOf(ref(7)))
        assertEquals(itemUri(7), CopyFolderProvider.deletes.single().uri)
    }

    @Test
    fun `a failing read fails deleteCopies and deletes nothing`() {
        own(1)
        CopyFolderProvider.queryFailure = IllegalStateException("provider died")
        assertThrows(IllegalStateException::class.java) { folder.deleteCopies(listOf(ref(1))) }
        CopyFolderProvider.queryFailure = null
        CopyFolderProvider.noCursor = true
        assertThrows(IOException::class.java) { folder.deleteCopies(listOf(ref(1))) }
        assertEquals(listOf(1L), CopyFolderProvider.ids())
    }

    @Test
    fun `many refs are read in chunks and all are handled`() {
        for (id in 1L..1200L) own(id)
        val report = folder.deleteCopies((1L..1200L).map { ref(it) })
        assertEquals(1200, report.deleted.size)
        assertTrue(CopyFolderProvider.queries.size >= 3)
    }

    @Test
    fun `no refs is an empty report with no query`() {
        val report = folder.deleteCopies(emptyList())
        assertEquals(emptyList<Long>(), report.deleted + report.gone + report.refused + report.failed)
        assertTrue(CopyFolderProvider.queries.isEmpty())
    }

    // ------------------------------------------------------------ existingCopies

    @Test
    fun `existingCopies uses the same match`() {
        own(1)
        own(2, name = "reused.mp4")
        own(3, owner = other)
        own(4, path = "Movies/TakeTray/Goa/sub/")
        own(5, path = "Movies/TakeTray Test/")
        own(6, path = "MOVIES/TAKETRAY/goa/")

        assertEquals(setOf(1L, 6L), folder.existingCopies((1L..7L).map { ref(it) }))
    }

    @Test
    fun `pending and trashed copies are not present`() {
        own(1, pending = true)
        own(2, trashed = true)
        assertEquals(emptySet<Long>(), folder.existingCopies(listOf(ref(1), ref(2))))
    }

    @Test
    fun `a failing query throws, never reads as gone`() {
        own(1)
        CopyFolderProvider.queryFailure = IllegalStateException("provider died")
        assertThrows(IllegalStateException::class.java) { folder.existingCopies(listOf(ref(1))) }
        CopyFolderProvider.queryFailure = null
        CopyFolderProvider.noCursor = true
        assertThrows(IOException::class.java) { folder.existingCopies(listOf(ref(1))) }
    }

    @Test
    fun `existingCopies with no refs asks nothing`() {
        assertEquals(emptySet<Long>(), folder.existingCopies(emptyList()))
        assertTrue(CopyFolderProvider.queries.isEmpty())
    }

    // ------------------------------------------------------------ copyFolderNames

    @Test
    fun `copyFolderNames lists distinct first segments under the root`() {
        own(1, path = "Movies/TakeTray/Goa/")
        own(2, path = "Movies/TakeTray/Goa/")
        own(3, path = "Movies/TakeTray/Goa (2)/sub/")
        own(4, path = "movies/taketray/Kerala/", owner = other)
        own(5, path = "Movies/TakeTray Test/")
        own(6, path = "Movies/TakeTray Test 123/")
        own(7, path = "DCIM/Camera/")
        own(8, path = "Movies/TakeTray/")
        own(9, path = "Movies/TakeTray/Delhi/", pending = true)
        own(10, path = "Movies/Other/TakeTray/Paris/")
        own(11, path = null)

        assertEquals(listOf("Delhi", "Goa", "Goa (2)", "Kerala"), folder.copyFolderNames())
    }

    @Test
    fun `copyFolderNames with a failing query throws`() {
        CopyFolderProvider.noCursor = true
        assertThrows(IOException::class.java) { folder.copyFolderNames() }
    }

    // ------------------------------------------------------------ filesInCopyFolders

    @Test
    fun `filesInCopyFolders lists one level deep with size and owner`() {
        own(1, path = "Movies/TakeTray/Goa/", name = "a.mp4", size = 5)
        own(2, path = "movies/taketray/Kerala/", name = "b.mp4", size = null, owner = other)
        own(3, path = "Movies/TakeTray/Goa/sub/", name = "c.mp4")
        own(4, path = "Movies/TakeTray/", name = "d.mp4")
        own(5, path = "Movies/TakeTray Test/", name = "e.mp4")
        own(6, path = "Movies/TakeTray/Goa/", name = "f.mp4", pending = true)
        own(7, path = "DCIM/Camera/", name = "g.mp4")
        own(8, path = "Movies/TakeTray/Goa/", name = null, size = 9)

        assertEquals(
            listOf(
                CopyFolderFileMsg(1, "Goa", "a.mp4", 5, true, EditorsRootMsg.MOVIES),
                CopyFolderFileMsg(2, "Kerala", "b.mp4", 0, false, EditorsRootMsg.MOVIES),
                CopyFolderFileMsg(8, "Goa", "", 9, true, EditorsRootMsg.MOVIES),
            ),
            folder.filesInCopyFolders(),
        )
    }

    // ------------------------------------------------------------ deletableUris

    @Test
    fun `deletableUris are the rows in their folder with their name, any owner`() {
        own(1)
        own(2, owner = other)
        CopyFolderProvider.add(3, "Movies/TakeTray/Goa/", "2026-10-12_14-32-05.mp4", owner = null)
        own(4, path = "Movies/TakeTray Test/")
        own(5, path = "DCIM/Camera/", owner = other)
        own(6, path = "Movies/TakeTray/Goa/sub/")
        own(7, name = "other.mp4")
        own(9, path = "Movies/TakeTray/Goa/sub/")

        val uris = folder.deletableUris((1L..9L).map { ref(it) } + ref(9, folderName = "Goa/sub"))

        assertEquals(listOf(itemUri(1), itemUri(2), itemUri(3)), uris)
    }

    // ------------------------------------------------------------ the Pictures root (D-203)

    @Test
    fun `an own photo copy in Pictures slash TakeTray slash Goa passes the guard and is deleted through the Images collection`() {
        photo(1)
        photo(2, path = "pictures/taketray/GOA/", pending = true)
        photo(3, trashed = true)

        val report = folder.deleteCopies(listOf(pictures(1), pictures(2), pictures(3)))

        assertEquals(listOf(1L, 2L, 3L), report.deleted)
        assertEquals(emptyList<Long>(), report.gone + report.refused + report.failed)
        assertEquals(emptyList<Long>(), CopyFolderProvider.ids())
        assertEquals(listOf(imageUri(1), imageUri(2), imageUri(3)), CopyFolderProvider.deletes.map { it.uri })
        // The delete repeats the path, the name and the owner the guard saw.
        val first = CopyFolderProvider.deletes.first().args!!
        assertEquals(
            listOf("Pictures/TakeTray/Goa/", photoName, ours),
            first.getStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS)!!.toList(),
        )
    }

    @Test
    fun `an own video copy in Pictures slash TakeTray slash Goa passes the guard`() {
        own(1, path = "Pictures/TakeTray/Goa/")

        assertEquals(setOf(1L), folder.existingCopies(listOf(pictures(1, name = "2026-10-12_14-32-05.mp4"))))
        val report = folder.deleteCopies(listOf(pictures(1, name = "2026-10-12_14-32-05.mp4")))

        assertEquals(listOf(1L), report.deleted)
        assertEquals(itemUri(1), CopyFolderProvider.deletes.single().uri)
        assertEquals(emptyList<Long>(), CopyFolderProvider.ids())
    }

    @Test
    fun `a Movies ref never deletes a Pictures row with the same id path or name, and the other way round`() {
        val video = "2026-10-12_14-32-05.mp4"
        own(1, path = "Pictures/TakeTray/Goa/", name = video)
        photo(2, name = video)
        own(3, path = "Movies/TakeTray/Goa/", name = video)
        val movies = listOf(ref(1, name = video), ref(2, name = video))
        val picturesRefs = listOf(pictures(3, name = video))

        assertEquals(emptySet<Long>(), folder.existingCopies(movies + picturesRefs))
        assertEquals(emptyList<android.net.Uri>(), folder.deletableUris(movies + picturesRefs))
        val report = folder.deleteCopies(movies + picturesRefs)

        assertTrue(report.deleted.isEmpty())
        assertTrue(report.failed.isEmpty())
        assertEquals(listOf(1L, 3L), report.refused)
        assertTrue("a Movies ref never finds an Images row", 2L in report.gone)
        assertEquals(listOf(1L, 2L, 3L), CopyFolderProvider.ids())
        assertTrue("nothing was even tried", CopyFolderProvider.deletes.isEmpty())
    }

    @Test
    fun `a photo row in Pictures slash TakeTray Test is refused and untouched`() {
        photo(1, path = "Pictures/TakeTray Test/")
        photo(2, path = "Pictures/TakeTray Test/Goa/")
        photo(3, path = "Pictures/TakeTray/Goa/sub/")
        photo(4, path = "DCIM/TakeTray/Goa/")
        photo(5, path = "Pictures/Ta\u212AeTray/Goa/")
        photo(6, owner = other)
        CopyFolderProvider.add(7, "Pictures/TakeTray/Goa/", photoName, owner = null, collection = CopyFolderProvider.IMAGES)
        photo(8, name = "2026-10-12_14-32-05.JPG")
        photo(9, path = null)

        val refs = (1L..9L).map { pictures(it) } + pictures(3, folderName = "Goa/sub") + pictures(1, folderName = "TakeTray Test")
        val report = folder.deleteCopies(refs)

        assertEquals((1L..9L).toList(), report.refused)
        assertEquals(emptyList<Long>(), report.deleted + report.gone + report.failed)
        assertEquals((1L..9L).toList(), CopyFolderProvider.ids())
        assertTrue("nothing was even tried", CopyFolderProvider.deletes.isEmpty())
        assertEquals(emptySet<Long>(), folder.existingCopies(refs))
    }

    @Test
    fun `a video row in the Video collection under Pictures slash TakeTray Test is refused and untouched`() {
        // Patrol's own folder for photos (global constraints): a video row there
        // is not a copy folder either, whichever collection holds it.
        own(1, path = "Pictures/TakeTray Test/", name = "2026-10-12_14-32-05.mp4")
        own(2, path = "Pictures/TakeTray Test/Goa/", name = "2026-10-12_14-32-05.mp4")
        own(3, path = "Pictures/TakeTray/Goa/sub/", name = "2026-10-12_14-32-05.mp4")
        own(4, path = "Pictures/TakeTray/Goa/", name = "2026-10-12_14-32-05.mp4", owner = other)

        val refs = (1L..4L).map { pictures(it, name = "2026-10-12_14-32-05.mp4") } + pictures(1, folderName = "TakeTray Test", name = "2026-10-12_14-32-05.mp4")
        val report = folder.deleteCopies(refs)

        assertEquals((1L..4L).toList(), report.refused)
        assertEquals(emptyList<Long>(), report.deleted + report.gone + report.failed)
        assertEquals((1L..4L).toList(), CopyFolderProvider.ids())
        assertTrue("nothing was even tried", CopyFolderProvider.deletes.isEmpty())
        assertEquals(emptySet<Long>(), folder.existingCopies(refs))
        // Only the copy-folder row (someone else's, listed as it is) shows; the Test and sub folders never do.
        assertEquals(listOf("Goa"), folder.filesInCopyFolders().map { it.folderName })
    }

    @Test
    fun `existingCopies finds a photo copy and a video copy in Pictures`() {
        photo(1)
        own(2, path = "Pictures/TakeTray/Goa/", name = "b.mp4")
        photo(3, pending = true)
        photo(4, owner = other)
        own(5)
        photo(6, trashed = true)

        val refs = listOf(pictures(1), pictures(2, name = "b.mp4"), pictures(3), pictures(4), ref(5), pictures(6), pictures(7))
        assertEquals(setOf(1L, 2L, 5L), folder.existingCopies(refs))
    }

    @Test
    fun `filesInCopyFolders lists both roots and both collections, each file with its root`() {
        own(1, path = "Movies/TakeTray/Goa/", name = "a.mp4", size = 5)
        own(2, path = "Pictures/TakeTray/Goa/", name = "b.mp4", size = 6)
        photo(3, path = "Pictures/TakeTray/Kerala/", name = "c.jpg", size = 7, owner = other)
        photo(4, path = "Pictures/TakeTray Test/", name = "d.jpg")
        photo(5, path = "Pictures/TakeTray/Goa/sub/", name = "e.jpg")
        photo(6, path = "Pictures/TakeTray/Goa/", name = "f.jpg", pending = true)
        photo(7, path = "Pictures/TakeTray/", name = "g.jpg")
        photo(8, path = "DCIM/TakeTray/Goa/", name = "h.jpg")
        photo(9, path = "pictures/taketray/Goa/", name = "i.heic", size = null)

        assertEquals(
            listOf(
                CopyFolderFileMsg(1, "Goa", "a.mp4", 5, true, EditorsRootMsg.MOVIES),
                CopyFolderFileMsg(2, "Goa", "b.mp4", 6, true, EditorsRootMsg.PICTURES),
                CopyFolderFileMsg(3, "Kerala", "c.jpg", 7, false, EditorsRootMsg.PICTURES),
                CopyFolderFileMsg(9, "Goa", "i.heic", 0, true, EditorsRootMsg.PICTURES),
            ),
            folder.filesInCopyFolders(),
        )
    }

    @Test
    fun `copyFolderNames is the union of both roots, sorted`() {
        own(1, path = "Movies/TakeTray/Goa/")
        own(2, path = "Pictures/TakeTray/Kerala/")
        photo(3, path = "Pictures/TakeTray/Delhi/", owner = other)
        photo(4, path = "pictures/taketray/Goa/")
        photo(5, path = "Pictures/TakeTray/Agra/sub/", pending = true)
        photo(6, path = "Pictures/TakeTray Test/")
        photo(7, path = "DCIM/TakeTray/Paris/")
        photo(8, path = "Pictures/TakeTray/")
        own(9, path = "Movies/TakeTray/Bali/", trashed = true)

        assertEquals(listOf("Agra", "Bali", "Delhi", "Goa", "Kerala"), folder.copyFolderNames())
    }

    @Test
    fun `deletableUris gives an Images item URI for a photo row and a Video one for a video`() {
        photo(1)
        own(2, path = "Pictures/TakeTray/Goa/", name = "b.mp4")
        own(3)
        photo(4, owner = other)
        photo(5, path = "Pictures/TakeTray Test/")

        val uris = folder.deletableUris(listOf(pictures(1), pictures(2, name = "b.mp4"), ref(3), pictures(4), pictures(5)))

        assertEquals(listOf(imageUri(1), itemUri(2), itemUri(3), imageUri(4)), uris)
    }

    @Test
    fun `queries use a Bundle with an id selection on the primary volume`() {
        own(1)
        folder.existingCopies(listOf(ref(1)))
        val q = CopyFolderProvider.queries.single()
        assertEquals(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), q.uri)
        assertTrue(q.args!!.getString(ContentResolver.QUERY_ARG_SQL_SELECTION)!!.contains("_id IN"))
    }
}
