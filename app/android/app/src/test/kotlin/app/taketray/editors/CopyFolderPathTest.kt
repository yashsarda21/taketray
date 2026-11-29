package app.taketray.editors

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The one folder match the guard and the copy engine share (plain JUnit). */
class CopyFolderPathTest {
    @Test
    fun `the relative path is the root, the folder and one slash`() {
        assertEquals("Movies/TakeTray/", CopyFolderPath.rootPath(CopyRoot.MOVIES))
        assertEquals("Movies/TakeTray/Goa/", CopyFolderPath.relativePath(CopyRoot.MOVIES, "Goa"))
        assertEquals("Movies/TakeTray/Goa trip (2)/", CopyFolderPath.relativePath(CopyRoot.MOVIES, "Goa trip (2)"))
    }

    @Test
    fun `the folder itself matches, in any case`() {
        assertTrue(CopyFolderPath.isInFolder("Movies/TakeTray/Goa/", CopyRoot.MOVIES, "Goa"))
        assertTrue(CopyFolderPath.isInFolder("movies/taketray/goa/", CopyRoot.MOVIES, "Goa"))
        assertTrue(CopyFolderPath.isInFolder("MOVIES/TAKETRAY/GOA/", CopyRoot.MOVIES, "goa"))
    }

    @Test
    fun `a deeper folder, a sibling, the test folder and no path never match`() {
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/Goa/sub/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray Test/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray Test/Goa/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/Goa2/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/Go/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/Goa", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("DCIM/Camera/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder(null, CopyRoot.MOVIES, "Goa"))
    }

    @Test
    fun `a Unicode lookalike never folds onto an ASCII letter`() {
        // Kelvin sign U+212A lowercases to k; dotless i U+0131 uppercases to I; long s U+017F uppercases to S.
        assertFalse(CopyFolderPath.isInFolder("Movies/Ta\u212AeTray/Goa/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/Goa tr\u0131p/", CopyRoot.MOVIES, "Goa trip"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/Goa trip/", CopyRoot.MOVIES, "Goa tr\u0131p"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/\u017Fouth/", CopyRoot.MOVIES, "south"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/\u212Aerala/", CopyRoot.MOVIES, "Kerala"))
        assertFalse(CopyFolderPath.isInFolder("MoV\u0131es/TakeTray/Goa/", CopyRoot.MOVIES, "Goa"))
        // The real thing, in any ASCII case, still matches.
        assertTrue(CopyFolderPath.isInFolder("MOVIES/TAKETRAY/KERALA/", CopyRoot.MOVIES, "Kerala"))
    }

    @Test
    fun `startsWithRoot is ASCII-case-insensitive and never folds lookalikes`() {
        assertTrue(CopyFolderPath.startsWithRoot("Movies/TakeTray/Goa/", CopyRoot.MOVIES))
        assertTrue(CopyFolderPath.startsWithRoot("movies/TAKETRAY/Goa/", CopyRoot.MOVIES))
        assertFalse(CopyFolderPath.startsWithRoot("Movies/Ta\u212AeTray/Goa/", CopyRoot.MOVIES))
        assertFalse(CopyFolderPath.startsWithRoot("Movies/TakeTray Test/", CopyRoot.MOVIES))
        assertFalse(CopyFolderPath.startsWithRoot("Movies/TakeTray", CopyRoot.MOVIES))
        assertFalse(CopyFolderPath.startsWithRoot("", CopyRoot.MOVIES))
    }

    @Test
    fun `Pictures root - exactly Pictures slash TakeTray slash folder, any ASCII case`() {
        assertEquals("Pictures/TakeTray/", CopyFolderPath.rootPath(CopyRoot.PICTURES))
        assertEquals("Pictures/TakeTray/Goa/", CopyFolderPath.relativePath(CopyRoot.PICTURES, "Goa"))
        assertEquals("Pictures/TakeTray/Goa trip (2)/", CopyFolderPath.relativePath(CopyRoot.PICTURES, "Goa trip (2)"))
        assertTrue(CopyFolderPath.isInFolder("Pictures/TakeTray/Goa/", CopyRoot.PICTURES, "Goa"))
        assertTrue(CopyFolderPath.isInFolder("pictures/taketray/goa/", CopyRoot.PICTURES, "Goa"))
        assertTrue(CopyFolderPath.isInFolder("PICTURES/TAKETRAY/GOA/", CopyRoot.PICTURES, "goa"))
        assertTrue(CopyFolderPath.startsWithRoot("Pictures/TakeTray/Goa/", CopyRoot.PICTURES))
        assertTrue(CopyFolderPath.startsWithRoot("pictures/TAKETRAY/Goa/", CopyRoot.PICTURES))
        // One root's folder is never the other root's.
        assertFalse(CopyFolderPath.isInFolder("Pictures/TakeTray/Goa/", CopyRoot.MOVIES, "Goa"))
        assertFalse(CopyFolderPath.isInFolder("Movies/TakeTray/Goa/", CopyRoot.PICTURES, "Goa"))
        assertFalse(CopyFolderPath.startsWithRoot("Pictures/TakeTray/Goa/", CopyRoot.MOVIES))
        assertFalse(CopyFolderPath.startsWithRoot("Movies/TakeTray/Goa/", CopyRoot.PICTURES))
    }

    @Test
    fun `Pictures slash TakeTray Test, DCIM slash TakeTray and a deeper folder are never a Pictures copy folder`() {
        for (path in listOf(
            "Pictures/TakeTray Test/",
            "Pictures/TakeTray Test/Goa/",
            "DCIM/TakeTray/Goa/",
            "DCIM/Camera/",
            "Pictures/TakeTray/Goa/sub/",
            "Pictures/TakeTray/Goa2/",
            "Pictures/TakeTray/",
            "Pictures/TakeTray/Goa",
            "Pictures/Screenshots/",
            "Pictures/Other/TakeTray/Goa/",
            "",
        )) {
            assertFalse(path, CopyFolderPath.isInFolder(path, CopyRoot.PICTURES, "Goa"))
        }
        assertFalse(CopyFolderPath.isInFolder(null, CopyRoot.PICTURES, "Goa"))
        assertFalse(CopyFolderPath.startsWithRoot("Pictures/TakeTray Test/", CopyRoot.PICTURES))
        assertFalse(CopyFolderPath.startsWithRoot("DCIM/TakeTray/Goa/", CopyRoot.PICTURES))
        assertFalse(CopyFolderPath.startsWithRoot("Pictures/TakeTray", CopyRoot.PICTURES))
        assertFalse(CopyFolderPath.startsWithRoot("", CopyRoot.PICTURES))
    }

    @Test
    fun `a Kelvin sign or a dotless i never matches either root`() {
        // Kelvin sign U+212A lowercases to k; dotless i U+0131 uppercases to I.
        for (root in CopyRoot.values()) {
            val dir = root.dir
            assertFalse("$root", CopyFolderPath.isInFolder("$dir/Ta\u212AeTray/Goa/", root, "Goa"))
            assertFalse("$root", CopyFolderPath.isInFolder("$dir/TakeTray/Goa tr\u0131p/", root, "Goa trip"))
            assertFalse("$root", CopyFolderPath.isInFolder("$dir/TakeTray/Goa trip/", root, "Goa tr\u0131p"))
            assertFalse("$root", CopyFolderPath.isInFolder("$dir/TakeTray/\u212Aerala/", root, "Kerala"))
            assertFalse("$root", CopyFolderPath.startsWithRoot("$dir/Ta\u212AeTray/Goa/", root))
            assertTrue("$root", CopyFolderPath.isInFolder("${dir.uppercase()}/TAKETRAY/KERALA/", root, "Kerala"))
        }
        assertFalse(CopyFolderPath.isInFolder("P\u0131ctures/TakeTray/Goa/", CopyRoot.PICTURES, "Goa"))
        assertFalse(CopyFolderPath.startsWithRoot("P\u0131ctures/TakeTray/Goa/", CopyRoot.PICTURES))
        assertFalse(CopyFolderPath.isInFolder("MoV\u0131es/TakeTray/Goa/", CopyRoot.MOVIES, "Goa"))
    }

    @Test
    fun `isOwn is exact`() {
        assertTrue(CopyFolderPath.isOwn("app.taketray", "app.taketray"))
        assertFalse(CopyFolderPath.isOwn("app.taketray.dev", "app.taketray"))
        assertFalse(CopyFolderPath.isOwn("app.taketray", "app.taketray.dev"))
        assertFalse(CopyFolderPath.isOwn("APP.TAKETRAY", "app.taketray"))
        assertFalse(CopyFolderPath.isOwn(null, "app.taketray"))
        assertFalse(CopyFolderPath.isOwn("", "app.taketray"))
    }
}
