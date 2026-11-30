package app.taketray.media

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.ext.SdkExtensions
import android.provider.MediaStore
import android.provider.MediaStore.MediaColumns
import android.provider.Settings
import android.util.Log
import android.util.Size
import app.taketray.bridge.PendingPermission
import app.taketray.bridge.failureMessage
import app.taketray.bridge.guardedOnIo
import app.taketray.bridge.guardedWith
import java.util.TimeZone

/**
 * The Kotlin side of the media bridge (D-66): a thin pipe that reads
 * permissions, volumes, MediaStore rows, thumbnails and the zone-change list
 * and reports them. It decides nothing about which video is which.
 *
 * Threading: Pigeon runs every handler on the main thread; the `suspend`
 * (@async) ones that read MediaStore (volumes, the row queries, folders,
 * thumbnails, a photo's still) and the zone offsets batch switch to Dispatchers.IO, and
 * Pigeon replies on the main thread when they return. [requestAccess] stays on the main thread, where Android
 * delivers the permission result; the quick synchronous ones (permission
 * state, zone list, intents) run on the main thread.
 *
 * Errors: an unexpected exception reaches Dart as FlutterError
 * "native-error" with the method and the exception's class name only, never
 * its message, which can hold a URI or a file path (D-10).
 */
class MediaHostApiImpl(
    activity: Activity,
    private val volumeSource: Volumes = MediaStoreVolumes(activity.applicationContext),
    private val offsetsOf: (List<String>, List<Long>) -> List<Long?> = ZoneOffsets::offsetsMs,
    private val extensionLevelOf: () -> Int = ::readExtensionLevel,
    private val pickLimitOf: () -> Int = PickedVideos::systemLimit,
    stillDecoderOf: (ContentResolver) -> (Uri, (Size) -> Size) -> Bitmap = PhotoStills::imageDecoder,
    private val askPermissions: (Activity, Array<String>, Int) -> Unit = { host, permissions, code ->
        host.requestPermissions(permissions, code)
    },
) : MediaHostApi {
    private val context: Context = activity.applicationContext
    private val resolver: ContentResolver = context.contentResolver
    private val prefs = context.getSharedPreferences(ZoneChangeStore.PREFS_NAME, Context.MODE_PRIVATE)
    private val zones = ZoneChangeStore(prefs)

    /** Null once the activity is gone ([onHostGone]). */
    private var activity: Activity? = activity

    /** The one permission request in flight; touched on the main thread only. */
    private val permission = PendingPermission(PERMISSION_REQUEST_CODE)

    /** The one photo-picker request in flight, for videos or photos; touched on the main thread only. */
    private val picks = PickedVideos()

    private val grants: UriGrants = ResolverGrants(resolver)

    /** Decodes a photo's still (D-201); tests pass a recording one. */
    private val stillDecoder = stillDecoderOf(resolver)

    private val sdkInt get() = Build.VERSION.SDK_INT

    // ---- Access ----

    override fun accessReport(): AccessReportMsg =
        guarded("accessReport") {
            val level = currentLevel()
            // Full access (granted in Settings, say) ends any earlier block.
            if (level == MediaAccessLevelMsg.FULL && blocked()) setBlocked(false)
            val canAskAgain = MediaAccessChecker.canAskAgain(level, rationale(), blocked())
            AccessReportMsg(level, canAskAgain, sdkInt.toLong())
        }

    /**
     * Shows Android's permission dialog and reports the result. A second call
     * while one is waiting fails with "busy". If the activity goes away first,
     * the waiting call fails with "host-gone" rather than hang.
     */
    override suspend fun requestAccess(): AccessReportMsg {
        val host = activity ?: throw FlutterError("no-activity", "requestAccess needs the activity")
        if (permission.isWaiting) throw FlutterError("busy", "a permission request is already showing")
        val rationaleBefore = guarded("requestAccess") { rationale() }
        permission.await {
            guarded("requestAccess") {
                askPermissions(host, MediaAccessChecker.permissionsToRequest(sdkInt), PERMISSION_REQUEST_CODE)
            }
        }
        return guarded("requestAccess") {
            val level = currentLevel()
            val rationaleAfter = rationale()
            val blocked = MediaAccessChecker.blockedAfterRequest(level, rationaleBefore, rationaleAfter, blocked())
            setBlocked(blocked)
            val canAskAgain = MediaAccessChecker.canAskAgain(level, rationaleAfter, blocked)
            Log.i(LOG_TAG, "access request answered: $level, canAskAgain $canAskAgain")
            AccessReportMsg(level, canAskAgain, sdkInt.toLong())
        }
    }

    /**
     * Called by MainActivity.onRequestPermissionsResult. True when it was this
     * bridge's request; the level is read again rather than from the result
     * arrays, which are empty when Android cancels a request.
     */
    fun onPermissionResult(requestCode: Int): Boolean = permission.onResult(requestCode)

    /** The activity is being destroyed: a waiting request fails instead of hanging. */
    fun onHostGone() {
        activity = null
        permission.fail(FlutterError("host-gone", "the activity closed before the permission result"))
        picks.fail(FlutterError("host-gone", "the activity closed before the picker answered"))
    }

    override fun openAppSettings() =
        guarded("openAppSettings") {
            val host = activity ?: throw FlutterError("no-activity", "openAppSettings needs the activity")
            host.startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", host.packageName, null)),
            )
        }

    private fun blocked(): Boolean = prefs.getBoolean(KEY_BLOCKED, false)

    private fun setBlocked(blocked: Boolean) = prefs.edit().putBoolean(KEY_BLOCKED, blocked).apply()

    private fun currentLevel(): MediaAccessLevelMsg =
        MediaAccessChecker.level(sdkInt) { context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }

    /** Whether Android would explain before asking again (needs the activity; false without one). */
    private fun rationale(): Boolean =
        activity?.shouldShowRequestPermissionRationale(MediaAccessChecker.permissionsToRequest(sdkInt).first()) ?: false

    // ---- Volumes and rows ----

    override suspend fun volumes(): List<VolumeMsg> = io("volumes") { readVolumes(volumeSource) }

    override suspend fun videosAddedAfter(
        volumeName: String,
        afterGeneration: Long,
        folders: List<String>,
        limit: Long,
    ): List<VideoRowMsg> =
        io("videosAddedAfter") {
            if (folders.isEmpty() || limit <= 0) {
                emptyList()
            } else {
                rows(volumeName, VideoQueries.addedAfterArgs(afterGeneration, folders, limit))
            }
        }

    override suspend fun videosByIds(
        volumeName: String,
        ids: List<Long>,
    ): List<VideoRowMsg> =
        io("videosByIds") {
            ids.distinct().chunked(VideoQueries.MAX_IDS).flatMap { chunk -> rows(volumeName, VideoQueries.idsArgs(chunk)) }
        }

    override suspend fun allVideos(volumeName: String): List<VideoRowMsg> =
        io("allVideos") { rows(volumeName, VideoQueries.allVideosArgs()) }

    override suspend fun videosShotSince(
        volumeName: String,
        folders: List<String>,
        sinceMs: Long,
    ): List<VideoRowMsg> =
        io("videosShotSince") {
            if (folders.isEmpty()) emptyList() else rows(volumeName, VideoQueries.shotSinceArgs(folders, sinceMs))
        }

    /** Every folder that holds finished videos, per mounted volume, with how many. */
    override suspend fun videoFolders(): List<VideoFolderMsg> =
        io("videoFolders") {
            volumeSource.names().sorted().flatMap { volume ->
                val counts = sortedMapOf<String, Long>()
                query(volume, arrayOf(MediaColumns.RELATIVE_PATH), VideoQueries.allVideosArgs()).use { c ->
                    val i = c.getColumnIndexOrThrow(MediaColumns.RELATIVE_PATH)
                    while (c.moveToNext()) {
                        val path = if (c.isNull(i)) "" else c.getString(i)
                        counts[path] = (counts[path] ?: 0) + 1
                    }
                }
                counts.map { (path, count) -> VideoFolderMsg(volume, path, count) }
            }
        }

    private fun rows(
        volumeName: String,
        args: Bundle,
    ): List<VideoRowMsg> =
        query(volumeName, VideoQueries.PROJECTION, args).use { c ->
            val out = ArrayList<VideoRowMsg>(c.count.coerceAtLeast(0))
            while (c.moveToNext()) out += VideoQueries.rowFrom(c, volumeName)
            out
        }

    /**
     * A null cursor (the provider is unavailable) is an error, never an empty
     * answer: no rows from videosByIds would mean "every clip is gone".
     */
    private fun query(
        volumeName: String,
        projection: Array<String>,
        args: Bundle,
    ) = resolver.query(MediaStore.Video.Media.getContentUri(volumeName), projection, args, null)
        ?: throw FlutterError("no-cursor", "MediaStore returned no cursor for volume $volumeName")

    // ---- Thumbnails ----

    override suspend fun thumbnail(
        volumeName: String,
        mediaStoreId: Long,
        widthPx: Long,
        heightPx: Long,
    ): ByteArray? =
        io("thumbnail") {
            val uri = ContentUris.withAppendedId(MediaStore.Video.Media.getContentUri(volumeName), mediaStoreId)
            Thumbnails.load(resolver, uri, widthPx.toPixels(), heightPx.toPixels())
        }

    private fun Long.toPixels(): Int = coerceIn(0, MAX_THUMBNAIL_PX.toLong()).toInt()

    /**
     * One page of one folder. A volume that is gone (not in the volume list, or
     * removed while the query ran) is an empty page, never an error: the folder
     * is simply not there. Any other failure is an error, not an empty page.
     */
    override suspend fun videosInFolder(
        volumeName: String,
        relativePath: String,
        limit: Long,
        offset: Long,
    ): List<VideoRowMsg> =
        io("videosInFolder") {
            if (limit <= 0 || volumeName !in volumeSource.names()) {
                emptyList()
            } else {
                try {
                    rows(volumeName, VideoQueries.inFolderArgs(relativePath, limit, offset))
                } catch (e: IllegalArgumentException) {
                    // MediaProvider says "Volume ... not found" this way.
                    if (volumeName in volumeSource.names()) throw e else emptyList()
                }
            }
        }

    // ---- The photo picker and saved addresses (D-112) ----

    override suspend fun pickVideos(): List<PickedVideoMsg> = pick("pickVideos", photos = false)

    /** Add photos (D-199): [pickVideos] for photos, in the same slot, so either one while the other is open is "busy". */
    override suspend fun pickPhotos(): List<PickedVideoMsg> = pick("pickPhotos", photos = true)

    /**
     * Opens the picker for videos or [photos] in the one slot ([picks]) and
     * describes what was picked off the main thread. Logs counts only (D-10).
     */
    private suspend fun pick(
        method: String,
        photos: Boolean,
    ): List<PickedVideoMsg> {
        val kind = if (photos) "photos" else "videos"
        val host = activity ?: throw FlutterError("no-activity", "$method needs the activity")
        if (picks.isWaiting) throw FlutterError("busy", "a picker is already open")
        val type = if (photos) PickedVideos.PHOTO_TYPE else PickedVideos.VIDEO_TYPE
        val uris =
            guarded(method) {
                picks.await {
                    try {
                        host.startActivityForResult(
                            PickedVideos.intent(sdkInt, extensionLevelOf(), pickLimitOf, type),
                            PickedVideos.REQUEST_CODE,
                        )
                    } catch (e: ActivityNotFoundException) {
                        throw FlutterError("no-picker", "no app can pick $kind")
                    }
                }
            }
        if (uris.isEmpty()) return emptyList()
        val picked = io(method) { PickedVideos.describe(resolver, grants, uris, photos) }
        Log.i(LOG_TAG, "picked ${picked.size} $kind, ${picked.count { it.persisted }} kept")
        return picked
    }

    /**
     * Called by MainActivity.onActivityResult. True when it answered a waiting
     * pick; a result with nobody waiting (the process died while the picker was
     * open) is dropped.
     */
    fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ): Boolean = picks.onResult(requestCode, resultCode, data)

    override suspend fun thumbnailOfUri(
        uri: String,
        widthPx: Long,
        heightPx: Long,
    ): ByteArray? = io("thumbnailOfUri") { Thumbnails.loadFromUri(resolver, uri, widthPx.toPixels(), heightPx.toPixels()) }

    /**
     * The viewer's still of a photo (D-201), off the main thread. A size
     * above Int's range is capped; 0 or less is native-error. Nothing is
     * logged here but the failure's class (D-10).
     */
    override suspend fun photoStill(
        uri: String,
        maxSidePx: Long,
    ): ByteArray? =
        io("photoStill") {
            PhotoStills.decode(resolver, uri, maxSidePx.coerceIn(0, Int.MAX_VALUE.toLong()).toInt(), decodeBitmap = stillDecoder)
        }

    override suspend fun readableUris(uris: List<String>): List<String> = io("readableUris") { PickedVideos.readable(resolver, uris) }

    override suspend fun persistedUris(): List<String> = io("persistedUris") { PickedVideos.persisted(grants) }

    override suspend fun releaseUris(uris: List<String>) =
        io("releaseUris") {
            val failed = PickedVideos.release(grants, uris)
            if (failed > 0) Log.w(LOG_TAG, "releaseUris: $failed of ${uris.size} could not be released")
        }

    // ---- Time zones ----
    //
    // zoneOffsetsMs is async and runs on Dispatchers.IO like the MediaStore
    // reads: a batch holds one entry per clip of a reel (hundreds), and the
    // first ZoneId.of of a zone loads its rules from the system's tz data.

    override fun currentZoneId(): String = guarded("currentZoneId") { TimeZone.getDefault().id }

    override suspend fun zoneOffsetsMs(
        zoneIds: List<String>,
        instantsMs: List<Long>,
    ): List<Long?> = io("zoneOffsetsMs") { offsetsOf(zoneIds, instantsMs) }

    override fun pendingZoneChanges(): List<ZoneChangeMsg> = guarded("pendingZoneChanges") { zones.pending() }

    override fun clearZoneChangesUpTo(atMs: Long) = guarded("clearZoneChangesUpTo") { zones.clearUpTo(atMs) }

    // ---- Camera ----

    /** Opens the camera in video mode; false when no app handles it. */
    override fun openVideoCamera(): Boolean =
        guarded("openVideoCamera") {
            val host = activity ?: throw FlutterError("no-activity", "openVideoCamera needs the activity")
            try {
                host.startActivity(Intent(MediaStore.INTENT_ACTION_VIDEO_CAMERA))
                true
            } catch (e: ActivityNotFoundException) {
                false
            }
        }

    private suspend fun <T> io(
        method: String,
        block: () -> T,
    ): T = guardedOnIo(method, ::nativeError, block)

    companion object {
        /** The request code of the media permission request (16 bits, unlike any plugin's). */
        const val PERMISSION_REQUEST_CODE = 0x7A71

        /** Remembers that the last request ended blocked (MediaAccessChecker.blockedAfterRequest); cleared by full access. */
        private const val KEY_BLOCKED = "media_request_blocked"

        /** No thumbnail is asked bigger than this; a larger request is capped. */
        private const val MAX_THUMBNAIL_PX = 4096
    }
}

/** The R extension level (2 or more ships the photo picker on API 30 to 32); 0 when it cannot be read. */
internal fun readExtensionLevel(): Int =
    try {
        SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R)
    } catch (e: Exception) {
        0
    }

/** Runs [block]; an unexpected exception becomes [nativeError] (`bridge/BridgeSupport.kt`). */
private inline fun <T> guarded(
    method: String,
    block: () -> T,
): T = guardedWith(method, ::nativeError, block)

/**
 * What Dart gets for [e]: a FlutterError the bridge threw on purpose as it is;
 * anything else as "native-error" with the method and the class name, without
 * the message or cause, which can hold a URI or a file path (D-10).
 */
internal fun nativeError(
    method: String,
    e: Throwable,
): FlutterError {
    if (e is FlutterError) return e
    return FlutterError("native-error", failureMessage(LOG_TAG, method, e), null)
}
