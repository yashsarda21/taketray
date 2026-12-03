package app.taketray.editors

import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.os.StatFs
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.ConcurrentHashMap

/** An original opened read-only: its bytes and its own length (-1 when the provider does not know it). */
class SourceFile(
    val input: InputStream,
    val length: Long,
) : AutoCloseable {
    override fun close() = input.close()
}

/** A row after IS_PENDING 0: its id and the name MediaStore really gave it. */
data class Published(
    val id: Long,
    val displayName: String,
)

/** A TakeTray-owned row in one copy folder. */
data class FolderRow(
    val mediaStoreId: Long,
    val fileName: String,
    val sizeBytes: Long,
    val pending: Boolean,
)

/**
 * Everything the copy loop does to storage, behind one interface so the loop
 * is tested without MediaStore. Every method does blocking I/O.
 */
interface CopyStore {
    fun availableBytes(): Long

    fun insertPending(
        root: CopyRoot,
        folder: String,
        fileName: String,
        mimeType: String,
    ): Long

    fun openSource(source: CopySource): SourceFile

    fun openTarget(rowId: Long): OutputStream

    fun publish(rowId: Long): Published

    fun deleteOwn(
        rowId: Long,
        root: CopyRoot,
        folder: String,
        fileName: String?,
    ): Boolean

    fun ownRowsIn(
        root: CopyRoot,
        folder: String,
    ): List<FolderRow>

    fun deletePendingIn(
        root: CopyRoot,
        folder: String,
    ): Int
}

/**
 * The real [CopyStore] over MediaStore (D-122, D-203). Copies go to the
 * primary volume, into `<root>/TakeTray/<folder>/`: a photo (an `image/`
 * type) into the Images collection, anything else into the Video
 * collection; an original is read from wherever it is (an SD card too),
 * read-only, and its bytes are copied as they are. Every delete checks the
 * row first: only a row TakeTray owns in exactly `<root>/TakeTray/<folder>/`
 * ([CopyFolderPath]) is ever deleted, looked for only in that root's
 * collections ([CopyCollections.of]).
 */
class MediaStoreCopyStore(
    private val resolver: ContentResolver,
    private val ownPackage: String,
    /** Free bytes on the primary volume, where every copy goes. */
    private val freeBytes: () -> Long = { StatFs(Environment.getExternalStorageDirectory().path).availableBytes },
) : CopyStore {
    private val primary = MediaStore.VOLUME_EXTERNAL_PRIMARY

    /**
     * The collection of each row this store made and has not published yet,
     * by id, so [openTarget] and [publish] reach the row in its own
     * collection. Only the copy loop calls them, right after [insertPending]
     * in this process; any other id is taken as a video row, as before
     * photos.
     */
    private val pendingCollections = ConcurrentHashMap<Long, Uri>()

    private fun collectionOf(id: Long): Uri = pendingCollections[id] ?: CopyCollections.video(primary)

    private fun rowUri(id: Long): Uri = ContentUris.withAppendedId(collectionOf(id), id)

    override fun availableBytes(): Long = freeBytes()

    /**
     * A pending row named [fileName] in `<root>/TakeTray/<folder>/`, in the
     * Images collection for an `image/` [mimeType] and in Video for anything
     * else ([CopyCollections.forType]). No MIME type is given: MediaStore
     * takes it from the name's extension, so it never adds a second
     * extension to a `.mov` whose clip said `video/mp4`.
     */
    override fun insertPending(
        root: CopyRoot,
        folder: String,
        fileName: String,
        mimeType: String,
    ): Long {
        val values =
            ContentValues().apply {
                put(MediaColumns.DISPLAY_NAME, fileName)
                put(MediaColumns.RELATIVE_PATH, CopyFolderPath.relativePath(root, folder))
                put(MediaColumns.IS_PENDING, 1)
            }
        val collection = CopyCollections.forType(mimeType, primary)
        val uri = resolver.insert(collection, values) ?: throw IOException("MediaStore made no row")
        return ContentUris.parseId(uri).also { pendingCollections[it] = collection }
    }

    /** Read-only, on the original's own volume or through its picker address (content addresses only). */
    override fun openSource(source: CopySource): SourceFile {
        val uri = sourceUri(source)
        val pfd = resolver.openFileDescriptor(uri, "r") ?: throw FileNotFoundException("no descriptor")
        return SourceFile(ParcelFileDescriptor.AutoCloseInputStream(pfd), pfd.statSize)
    }

    private fun sourceUri(source: CopySource): Uri {
        val picker = source.pickerUri
        if (picker != null) {
            val uri = Uri.parse(picker)
            require(uri.scheme == ContentResolver.SCHEME_CONTENT) { "not a content address" }
            return uri
        }
        val volume = source.volumeName
        val id = source.mediaStoreId
        require(!volume.isNullOrEmpty() && id != null) { "no identity" }
        return ContentUris.withAppendedId(MediaStore.Video.Media.getContentUri(volume), id)
    }

    override fun openTarget(rowId: Long): OutputStream {
        val pfd = resolver.openFileDescriptor(rowUri(rowId), "w") ?: throw FileNotFoundException("no descriptor")
        return ParcelFileDescriptor.AutoCloseOutputStream(pfd)
    }

    /** IS_PENDING 0, then the name MediaStore really gave the file. */
    override fun publish(rowId: Long): Published {
        try {
            val collection = collectionOf(rowId)
            val updated = resolver.update(rowUri(rowId), ContentValues().apply { put(MediaColumns.IS_PENDING, 0) }, null, null)
            if (updated != 1) throw IOException("the row was not published")
            val row = query(collection, "${MediaColumns._ID} = ?", rowId.toString()).firstOrNull() ?: throw IOException("the row is gone")
            return Published(row.id, row.name ?: throw IOException("the row has no name"))
        } finally {
            // Whatever came of it, the copy loop is done with this row.
            pendingCollections.remove(rowId)
        }
    }

    /**
     * Deletes [rowId] only when it is TakeTray's own row in exactly
     * `<root>/TakeTray/<folder>/` and, when [fileName] is given, has that
     * name. The row is looked for in [root]'s collections only, and deleted
     * through the one it is in. True when the row is gone afterwards (also
     * when it already was); false when it is not ours to delete or the
     * delete removed nothing.
     */
    override fun deleteOwn(
        rowId: Long,
        root: CopyRoot,
        folder: String,
        fileName: String?,
    ): Boolean {
        try {
            val row =
                CopyCollections.of(root, primary).firstNotNullOfOrNull { collection ->
                    query(collection, "${MediaColumns._ID} = ?", rowId.toString()).firstOrNull()
                } ?: return true
            if (!isOurs(row, root, folder)) return false
            if (fileName != null && row.name != fileName) return false
            return resolver.delete(row.uri, pendingIncluded()) > 0
        } finally {
            // On every way out: a row that is gone, refused or failed is not
            // one the copy loop will use again.
            pendingCollections.remove(rowId)
        }
    }

    /** How many rows are remembered as pending; for tests. */
    internal fun pendingCollectionCount(): Int = pendingCollections.size

    /** Of the Video and, under Pictures, the Images collection, in id order. */
    override fun ownRowsIn(
        root: CopyRoot,
        folder: String,
    ): List<FolderRow> = ownRows(root, folder).map { FolderRow(it.id, it.name.orEmpty(), it.size, it.pending) }

    private fun ownRows(
        root: CopyRoot,
        folder: String,
    ): List<Row> =
        CopyCollections
            .of(root, primary)
            .flatMap { query(it, "${MediaColumns.RELATIVE_PATH} = ? COLLATE NOCASE", CopyFolderPath.relativePath(root, folder)) }
            .filter { isOurs(it, root, folder) }
            .sortedBy { it.id }

    /**
     * Each delete goes through the row's own collection and itself also asks
     * for IS_PENDING = 1, so a row published between the listing and the
     * delete stays.
     */
    override fun deletePendingIn(
        root: CopyRoot,
        folder: String,
    ): Int {
        var deleted = 0
        for (row in ownRows(root, folder)) {
            if (!row.pending) continue
            val args =
                pendingIncluded().apply {
                    putString(ContentResolver.QUERY_ARG_SQL_SELECTION, "${MediaColumns.IS_PENDING} = 1")
                }
            deleted += resolver.delete(row.uri, args)
        }
        return deleted
    }

    private fun isOurs(
        row: Row,
        root: CopyRoot,
        folder: String,
    ): Boolean = CopyFolderPath.isInFolder(row.relativePath, root, folder) && CopyFolderPath.isOwn(row.owner, ownPackage)

    private fun pendingIncluded() = Bundle().apply { putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE) }

    private class Row(
        val id: Long,
        val name: String?,
        val relativePath: String?,
        val owner: String?,
        val size: Long,
        val pending: Boolean,
        /** The item URI, in the collection the row was read from. */
        val uri: Uri,
    )

    /** Rows of one of the primary volume's collections, pending ones included. A null cursor is a failed read. */
    private fun query(
        collection: Uri,
        selection: String,
        arg: String,
    ): List<Row> {
        val args =
            pendingIncluded().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
                putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, arrayOf(arg))
            }
        val projection =
            arrayOf(
                MediaColumns._ID,
                MediaColumns.DISPLAY_NAME,
                MediaColumns.RELATIVE_PATH,
                MediaColumns.OWNER_PACKAGE_NAME,
                MediaColumns.SIZE,
                MediaColumns.IS_PENDING,
            )
        val cursor = resolver.query(collection, projection, args, null) ?: throw IOException("MediaStore gave no cursor")
        return cursor.use { c ->
            val id = c.getColumnIndexOrThrow(MediaColumns._ID)
            val name = c.getColumnIndexOrThrow(MediaColumns.DISPLAY_NAME)
            val path = c.getColumnIndexOrThrow(MediaColumns.RELATIVE_PATH)
            val owner = c.getColumnIndexOrThrow(MediaColumns.OWNER_PACKAGE_NAME)
            val size = c.getColumnIndexOrThrow(MediaColumns.SIZE)
            val pending = c.getColumnIndexOrThrow(MediaColumns.IS_PENDING)
            buildList {
                while (c.moveToNext()) {
                    add(
                        Row(
                            id = c.getLong(id),
                            name = if (c.isNull(name)) null else c.getString(name),
                            relativePath = if (c.isNull(path)) null else c.getString(path),
                            owner = if (c.isNull(owner)) null else c.getString(owner),
                            size = if (c.isNull(size)) 0 else c.getLong(size),
                            pending = !c.isNull(pending) && c.getInt(pending) == 1,
                            uri = ContentUris.withAppendedId(collection, c.getLong(id)),
                        ),
                    )
                }
            }
        }
    }
}
