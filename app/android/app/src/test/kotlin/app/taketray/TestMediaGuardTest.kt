package app.taketray

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The delete rule (D-77) as a pure function: a row may be deleted only when it
 * is in exactly `Movies/TakeTray Test/`, its one sub-folder `WhatsApp/Sent/`
 * (Phase 7's hidden-folder test) or the photos' own `Pictures/TakeTray Test/`
 * (D-209), and owned by this very app.
 */
class TestMediaGuardTest {
    private val own = "app.taketray.dev"
    private val folder = "Movies/TakeTray Test/"

    @Test
    fun `the test folder and this app as owner is allowed`() {
        assertTrue(TestMediaGuard.allowsDelete(folder, own, own))
    }

    private val sent = "Movies/TakeTray Test/WhatsApp/Sent/"

    @Test
    fun `the Sent sub-folder and this app as owner is allowed, in any case`() {
        assertTrue(TestMediaGuard.allowsDelete(sent, own, own))
        assertTrue(TestMediaGuard.allowsDelete("movies/taketray test/whatsapp/sent/", own, own))
        assertTrue(TestMediaGuard.allowsDelete("MOVIES/TAKETRAY TEST/WHATSAPP/SENT/", own, own))
    }

    @Test
    fun `the Sent sub-folder is refused for another owner or none`() {
        assertFalse(TestMediaGuard.allowsDelete(sent, "com.whatsapp", own))
        assertFalse(TestMediaGuard.allowsDelete(sent, "app.taketray", own))
        assertFalse(TestMediaGuard.allowsDelete(sent, null, own))
        assertFalse(TestMediaGuard.allowsDelete(sent, "", ""))
    }

    @Test
    fun `no other sub-folder of the test folder is allowed, and not the real WhatsApp Sent`() {
        for (other in listOf(
            "Movies/TakeTray Test/WhatsApp/",
            "Movies/TakeTray Test/WhatsApp/Sent",
            "Movies/TakeTray Test/WhatsApp/Sent/deeper/",
            "Movies/TakeTray Test/WhatsApp/Sent//",
            "Movies/TakeTray Test/Sent/",
            "Movies/TakeTray Test/WhatsApp/Received/",
            "Movies/TakeTray Test/WhatsApp Video/Sent/",
            "Movies/TakeTray Test2/WhatsApp/Sent/",
            "Movies/WhatsApp/Sent/",
            "WhatsApp/Sent/",
            "/Movies/TakeTray Test/WhatsApp/Sent/",
            "Movies/TakeTray Test/../WhatsApp/Sent/",
        )) {
            assertFalse("folder '$other'", TestMediaGuard.allowsDelete(other, own, own))
        }
    }

    @Test
    fun `the Sent folder constant is the one MediaStore stores`() {
        assertTrue(TestMediaGuard.SENT_FOLDER == "Movies/TakeTray Test/WhatsApp/Sent/")
    }

    @Test
    fun `another owner in the test folder is refused`() {
        assertFalse(TestMediaGuard.allowsDelete(folder, "com.sec.android.gallery3d", own))
        assertFalse(TestMediaGuard.allowsDelete(folder, "com.android.providers.media", own))
    }

    @Test
    fun `the release app is not the debug app`() {
        // The real TakeTray's files are never the debug app's to delete, and
        // the other way round.
        assertFalse(TestMediaGuard.allowsDelete(folder, "app.taketray", own))
        assertFalse(TestMediaGuard.allowsDelete(folder, "app.taketray.dev", "app.taketray"))
        assertFalse(TestMediaGuard.allowsDelete(folder, "app.taketray.dev.test", own))
    }

    @Test
    fun `no known owner is refused`() {
        assertFalse(TestMediaGuard.allowsDelete(folder, null, own))
        assertFalse(TestMediaGuard.allowsDelete(folder, "", own))
        assertFalse(TestMediaGuard.allowsDelete(folder, "", ""))
    }

    @Test
    fun `this app's files in any other folder are refused`() {
        for (other in listOf(
            "DCIM/Camera/",
            "Movies/",
            "Movies/TakeTray/",
            "Download/",
            "Movies/TakeTray Test2/",
            "Movies/TakeTray Test/sub/",
            "Pictures/Movies/TakeTray Test/",
            "/Movies/TakeTray Test/",
            "",
        )) {
            assertFalse("folder '$other'", TestMediaGuard.allowsDelete(other, own, own))
        }
    }

    @Test
    fun `the folder matches ignoring case (the media provider keeps the case of a folder that exists)`() {
        assertTrue(TestMediaGuard.allowsDelete("movies/taketray test/", own, own))
        assertTrue(TestMediaGuard.allowsDelete("MOVIES/TAKETRAY TEST/", own, own))
        assertTrue(TestMediaGuard.allowsDelete("Movies/Taketray Test/", own, own))
        assertTrue(TestMediaGuard.allowsDelete("moViEs/TakeTRAY tEST/", own, own))
    }

    @Test
    fun `a case variant is still refused for another owner`() {
        assertFalse(TestMediaGuard.allowsDelete("movies/taketray test/", "com.sec.android.gallery3d", own))
        assertFalse(TestMediaGuard.allowsDelete("MOVIES/TAKETRAY TEST/", "app.taketray", own))
        assertFalse(TestMediaGuard.allowsDelete("Movies/Taketray Test/", null, own))
    }

    @Test
    fun `the trailing slash, spaces and sub-folders still decide, whatever the case`() {
        assertFalse(TestMediaGuard.allowsDelete("Movies/TakeTray Test", own, own))
        assertFalse(TestMediaGuard.allowsDelete("Movies/TakeTray Test//", own, own))
        assertFalse(TestMediaGuard.allowsDelete(" Movies/TakeTray Test/", own, own))
        assertFalse(TestMediaGuard.allowsDelete("movies/taketray test", own, own))
        assertFalse(TestMediaGuard.allowsDelete("MOVIES/TAKETRAY TEST/SUB/", own, own))
        assertFalse(TestMediaGuard.allowsDelete("movies/taketray test2/", own, own))
        assertFalse(TestMediaGuard.allowsDelete("Movies/TakeTray Tests/", own, own))
    }

    @Test
    fun `an unknown folder is refused`() {
        assertFalse(TestMediaGuard.allowsDelete(null, own, own))
    }

    @Test
    fun `the folder constant is the one MediaStore stores`() {
        // No leading slash, one trailing slash: how RELATIVE_PATH is stored and
        // how the Dart tests name it (Movies/TakeTray Test).
        assertTrue(TestMediaGuard.FOLDER == "Movies/TakeTray Test/")
    }

    // ---- the photos' folder (D-209) ----

    private val photoFolder = "Pictures/TakeTray Test/"

    @Test
    fun `PHOTO_FOLDER accepts Pictures slash TakeTray Test in any case and nothing else`() {
        assertTrue(TestMediaGuard.allowsDelete(photoFolder, own, own))
        assertTrue(TestMediaGuard.allowsDelete("pictures/taketray test/", own, own))
        assertTrue(TestMediaGuard.allowsDelete("PICTURES/TAKETRAY TEST/", own, own))
        assertTrue(TestMediaGuard.allowsDelete("Pictures/Taketray Test/", own, own))
        for (other in listOf(
            "Pictures/TakeTray Test",
            "Pictures/TakeTray Test//",
            " Pictures/TakeTray Test/",
            "/Pictures/TakeTray Test/",
            "Pictures/TakeTray Test/sub/",
            "Pictures/TakeTray Test/WhatsApp/Sent/",
            "Pictures/TakeTray Test2/",
            "Pictures/TakeTray Tests/",
            "Pictures/",
            "Pictures/Movies/TakeTray Test/",
            "DCIM/TakeTray Test/",
            "Pictures/TakeTray Test/../Camera/",
        )) {
            assertFalse("folder '$other'", TestMediaGuard.allowsDelete(other, own, own))
        }
    }

    @Test
    fun `Pictures slash TakeTray is refused (it is TakeTray Dev's real copy folder, not the test folder)`() {
        assertFalse(TestMediaGuard.allowsDelete("Pictures/TakeTray/", own, own))
        assertFalse(TestMediaGuard.allowsDelete("pictures/taketray/", own, own))
        assertFalse(TestMediaGuard.allowsDelete("Pictures/TakeTray/Goa/", own, own))
        assertFalse(TestMediaGuard.allowsDelete("Movies/TakeTray/", own, own))
    }

    @Test
    fun `the photos' folder is refused for another owner, the release app or none`() {
        assertFalse(TestMediaGuard.allowsDelete(photoFolder, "com.sec.android.gallery3d", own))
        assertFalse(TestMediaGuard.allowsDelete(photoFolder, "app.taketray", own))
        assertFalse(TestMediaGuard.allowsDelete(photoFolder, null, own))
        assertFalse(TestMediaGuard.allowsDelete("PICTURES/TAKETRAY TEST/", "app.taketray", own))
        assertFalse(TestMediaGuard.allowsDelete(photoFolder, "", ""))
    }

    @Test
    fun `the photo folder constant is the one MediaStore stores`() {
        assertTrue(TestMediaGuard.PHOTO_FOLDER == "Pictures/TakeTray Test/")
    }
}
