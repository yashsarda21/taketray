package app.taketray

import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import java.io.ByteArrayOutputStream
import java.io.IOException

/**
 * Test videos and photos for the on-device (Patrol) tests, in folders of their
 * own (D-77, D-209).
 * Debug builds only: this file lives in `src/debug`, so release and profile
 * builds do not contain it (`tool/check_release_permissions` checks the dex).
 *
 * **Safety.** The app can only be told to delete a row that [TestMediaGuard]
 * accepts: in `Movies/TakeTray Test/`, in its one sub-folder
 * `Movies/TakeTray Test/WhatsApp/Sent/` (any case; the Sent folder is for the
 * Add videos test that checks WhatsApp's Sent folder stays hidden) or, for the
 * photos, in `Pictures/TakeTray Test/`, and owned by this very app. Anything else
 * is refused with [TestMediaRefused] and nothing is deleted. The files belong
 * to this app (MediaStore records the inserting package as the owner), so
 * deleting them needs no consent dialog.
 *
 * **Privacy.** Nothing here logs or puts into an error message a display name,
 * a path, a URI or an id (D-10).
 *
 * All methods do blocking I/O: call them off the main thread.
 */
class TestMedia(
    private val resolver: ContentResolver,
    private val ownPackage: String,
    val volume: String = MediaStore.VOLUME_EXTERNAL_PRIMARY,
) {
    /** What [insertVideo] made. */
    data class Inserted(
        val volumeName: String,
        val mediaStoreId: Long,
    )

    /** What [deleteLeftovers] did: rows deleted, and rows in the folder it had to leave alone. */
    data class Cleanup(
        val deleted: Int,
        val refused: Int,
    )

    private val collection = MediaStore.Video.Media.getContentUri(volume)
    private val photoCollection = MediaStore.Images.Media.getContentUri(volume)

    /**
     * Puts [bytes] into `Movies/TakeTray Test/` (or, when [inWhatsAppSent],
     * into `Movies/TakeTray Test/WhatsApp/Sent/`: the one sub-folder there is)
     * as a video named [displayName]
     * (MediaStore renames it if the name is taken): the row is made with
     * IS_PENDING 1, the bytes are written, then IS_PENDING is set to 0, which
     * publishes it, as a camera app does. If anything fails on the way, the
     * half-made row is deleted and the failure goes on.
     */
    fun insertVideo(
        bytes: ByteArray,
        displayName: String,
        inWhatsAppSent: Boolean = false,
    ): Inserted {
        require(bytes.isNotEmpty()) { "no video bytes" }
        require(displayName.isNotBlank() && '/' !in displayName) { "bad display name" }
        val id =
            insertRow(collection, displayName, MIME_TYPE, if (inWhatsAppSent) TestMediaGuard.SENT_FOLDER else TestMediaGuard.FOLDER, System.currentTimeMillis(), bytes)
        return Inserted(volume, id)
    }

    /**
     * Makes a small JPEG photo (a plain colour, [PHOTO_WIDTH] x [PHOTO_HEIGHT]) in
     * `Pictures/TakeTray Test/`, in the Images collection, with DATE_TAKEN
     * [takenAtMs], published as [insertVideo] publishes a video. Returns the
     * row's id; [photoUri] is its address. A failure on the way deletes the
     * half-made row and goes on.
     */
    fun insertPhoto(takenAtMs: Long): Long {
        val bitmap = Bitmap.createBitmap(PHOTO_WIDTH, PHOTO_HEIGHT, Bitmap.Config.ARGB_8888)
        val bytes =
            try {
                bitmap.eraseColor(PHOTO_COLOR)
                ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, PHOTO_JPEG_QUALITY, it) }.toByteArray()
            } finally {
                bitmap.recycle()
            }
        return insertRow(photoCollection, "taketray-test-photo-$takenAtMs.jpg", PHOTO_MIME_TYPE, TestMediaGuard.PHOTO_FOLDER, takenAtMs, bytes)
    }

    /** The address of the photo [mediaStoreId] in the Images collection, as the app's picker clips hold one. */
    fun photoUri(mediaStoreId: Long): String = ContentUris.withAppendedId(photoCollection, mediaStoreId).toString()

    /**
     * Makes a pending row in [into], writes [bytes], then publishes it (IS_PENDING 0). If anything fails on the
     * way, the half-made row is deleted and the failure goes on.
     */
    private fun insertRow(
        into: Uri,
        displayName: String,
        mimeType: String,
        relativePath: String,
        takenAtMs: Long,
        bytes: ByteArray,
    ): Long {
        val uri =
            resolver.insert(
                into,
                ContentValues().apply {
                    put(MediaColumns.DISPLAY_NAME, displayName)
                    put(MediaColumns.MIME_TYPE, mimeType)
                    put(MediaColumns.RELATIVE_PATH, relativePath)
                    put(MediaColumns.DATE_TAKEN, takenAtMs)
                    put(MediaColumns.IS_PENDING, 1)
                },
            ) ?: throw IOException("MediaStore made no row")
        val id = ContentUris.parseId(uri)
        try {
            val out = resolver.openOutputStream(uri, "w") ?: throw IOException("no output stream")
            out.use { it.write(bytes) }
            val published = resolver.update(uri, ContentValues().apply { put(MediaColumns.IS_PENDING, 0) }, null, null)
            if (published != 1) throw IOException("the row was not published")
        } catch (e: Throwable) {
            // Our own half-made row: removing it is exactly what a delete does.
            try {
                deleteIn(into, id)
            } catch (ignored: Exception) {
                // The first failure is the one to report.
            }
            throw e
        }
        return id
    }

    /**
     * Deletes the video row [mediaStoreId] when [TestMediaGuard] accepts it.
     * Returns true when a row was deleted and false when no such row exists
     * (it was deleted already: deleting twice is fine). Throws
     * [TestMediaRefused], and deletes nothing, when the row is not one of this
     * app's test videos.
     */
    fun deleteVideo(mediaStoreId: Long): Boolean = deleteIn(collection, mediaStoreId)

    /** [deleteVideo] for a photo of the Images collection: only own rows of `Pictures/TakeTray Test/`. */
    fun deletePhoto(mediaStoreId: Long): Boolean = deleteIn(photoCollection, mediaStoreId)

    private fun deleteIn(
        from: Uri,
        mediaStoreId: Long,
    ): Boolean {
        val row = findRow(from, mediaStoreId) ?: return false
        if (!TestMediaGuard.allowsDelete(row.relativePath, row.ownerPackage, ownPackage)) {
            throw TestMediaRefused()
        }
        return resolver.delete(ContentUris.withAppendedId(from, mediaStoreId), null, null) > 0
    }

    /**
     * Deletes every row of both collections in the test folders (the Movies
     * folder, its WhatsApp/Sent sub-folder and the Pictures folder) that this
     * app owns (what an earlier run that crashed left behind), pending rows
     * included. Rows in those folders that someone else owns are counted in
     * [Cleanup.refused] and left alone.
     */
    fun deleteLeftovers(): Cleanup {
        var deleted = 0
        var refused = 0
        for (from in listOf(collection, photoCollection)) {
            for (folder in listOf(TestMediaGuard.FOLDER, TestMediaGuard.SENT_FOLDER, TestMediaGuard.PHOTO_FOLDER)) {
                for (row in rowsIn(from, folder)) {
                    if (TestMediaGuard.allowsDelete(row.relativePath, row.ownerPackage, ownPackage)) {
                        if (deleteIn(from, row.id)) deleted++
                    } else {
                        refused++
                    }
                }
            }
        }
        return Cleanup(deleted, refused)
    }

    private class Row(
        val id: Long,
        val relativePath: String?,
        val ownerPackage: String?,
    )

    private fun findRow(
        from: Uri,
        id: Long,
    ): Row? = query(from, "${MediaColumns._ID} = ?", arrayOf(id.toString())).firstOrNull()

    /** The folder's rows ignoring case (as the app's own folder query does). */
    private fun rowsIn(
        from: Uri,
        folder: String,
    ): List<Row> = query(from, "${MediaColumns.RELATIVE_PATH} = ? COLLATE NOCASE", arrayOf(folder))

    /** Pending and trashed rows included: a leftover is often one of those. */
    private fun query(
        from: Uri,
        selection: String,
        args: Array<String>,
    ): List<Row> {
        val queryArgs =
            Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
                putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, args)
                putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE)
                putInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_INCLUDE)
            }
        val projection = arrayOf(MediaColumns._ID, MediaColumns.RELATIVE_PATH, MediaColumns.OWNER_PACKAGE_NAME)
        val cursor = resolver.query(from, projection, queryArgs, null) ?: throw IOException("MediaStore gave no cursor")
        return cursor.use { c ->
            val idColumn = c.getColumnIndexOrThrow(MediaColumns._ID)
            val pathColumn = c.getColumnIndexOrThrow(MediaColumns.RELATIVE_PATH)
            val ownerColumn = c.getColumnIndexOrThrow(MediaColumns.OWNER_PACKAGE_NAME)
            buildList {
                while (c.moveToNext()) {
                    add(
                        Row(
                            id = c.getLong(idColumn),
                            relativePath = if (c.isNull(pathColumn)) null else c.getString(pathColumn),
                            ownerPackage = if (c.isNull(ownerColumn)) null else c.getString(ownerColumn),
                        ),
                    )
                }
            }
        }
    }

    private companion object {
        const val MIME_TYPE = "video/mp4"
        const val PHOTO_MIME_TYPE = "image/jpeg"

        /** A small portrait JPEG, in a dark plain colour (the tile's scrim text stays readable over it). */
        const val PHOTO_WIDTH = 96
        const val PHOTO_HEIGHT = 128
        const val PHOTO_JPEG_QUALITY = 90
        val PHOTO_COLOR: Int = Color.rgb(0x2E, 0x4A, 0x6B)
    }
}

/**
 * The one rule that decides whether a row may be deleted. A pure function, so
 * it is tested alone.
 */
object TestMediaGuard {
    /** The test folder as MediaStore stores RELATIVE_PATH: no leading '/', one trailing '/'. */
    const val FOLDER = "Movies/TakeTray Test/"

    /**
     * The one sub-folder of [FOLDER] a test video may be in: where the Add
     * videos test puts a video to check that WhatsApp's Sent folder is hidden.
     */
    const val SENT_FOLDER = "Movies/TakeTray Test/WhatsApp/Sent/"

    /** The photos' test folder, in the Images collection (D-209): stored like [FOLDER], under Pictures. */
    const val PHOTO_FOLDER = "Pictures/TakeTray Test/"

    /**
     * True only for a row whose folder is [FOLDER], [SENT_FOLDER] or [PHOTO_FOLDER], ignoring
     * case (no other sub-folder, the trailing '/' and every other character as
     * written: the media provider keeps the case of a folder that already
     * exists, and its own folder query ignores case too) and whose owner is exactly
     * [ownPackage]. The owner is what keeps this safe: only this app can have
     * put a row there under its own package name. An unknown folder or owner
     * (null) is a no. The release app `app.taketray` is not the debug app
     * `app.taketray.dev`: it never matches.
     */
    fun allowsDelete(
        relativePath: String?,
        ownerPackage: String?,
        ownPackage: String,
    ): Boolean =
        relativePath != null &&
            (
                relativePath.equals(FOLDER, ignoreCase = true) ||
                    relativePath.equals(SENT_FOLDER, ignoreCase = true) ||
                    relativePath.equals(PHOTO_FOLDER, ignoreCase = true)
            ) &&
            ownerPackage != null &&
            ownPackage.isNotEmpty() &&
            ownerPackage == ownPackage
}

/** [TestMedia.deleteVideo] or [TestMedia.deletePhoto] was asked for a row that is not one of this app's test media. */
class TestMediaRefused : SecurityException("not a TakeTray test video")
