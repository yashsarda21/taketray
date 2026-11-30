package app.taketray.editors

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentResolver
import android.content.ContentUris
import android.content.Intent
import android.net.Uri
import android.provider.MediaStore
import android.util.Log

/**
 * The intents that hand clips to an editor (D-121), and starting them.
 *
 * A share names the editor's package, carries the clips **in the order
 * given** (EXTRA_STREAM and ClipData alike), has the type [typeOf] gives for
 * the clips that go (video, image for photos alone, and "all types" for both) and
 * grants read access to each clip, never write. A clip with no usable address
 * is left out; nothing left means nothing is started. A video's address is
 * its picker address, or its volume's video collection and id above 0. A
 * photo's address is its picker address only: a photo with none is left out
 * and never read as a video (R13-9, D-206).
 *
 * Building is pure; starting goes through an [ActivityStarter], on the main
 * thread. Logs say counts and exception classes only (D-10).
 */
object ShareIntents {
    /** The type of a share of videos only. */
    const val TYPE = "video/*"

    /** The type of a share of photos only. */
    const val PHOTO_TYPE = "image/*"

    /** The type of a share of videos and photos together. */
    const val MIXED_TYPE = "*/*"

    private const val TAG = "TakeTrayShare"

    /** True when [clip] is a photo: its type is an image type (ASCII case, the same rule as Dart's `isPhotoMimeType` and the copy folder). Anything else is a video. */
    fun isPhoto(clip: ShareClipMsg): Boolean = CopyFolderPath.isImageType(clip.mimeType)

    /**
     * The type of a share of [clips]: [TYPE] when none is a photo, [PHOTO_TYPE]
     * when all are, and [MIXED_TYPE] when both kinds are there.
     */
    fun typeOf(clips: List<ShareClipMsg>): String {
        val photos = clips.count(::isPhoto)
        return when (photos) {
            0 -> TYPE
            clips.size -> PHOTO_TYPE
            else -> MIXED_TYPE
        }
    }

    /**
     * The address a clip is read from: its picker address (a content URI) when
     * it has one, else (a video only) its volume's video collection with its
     * id. Null when neither is usable. A photo has its picker address or
     * nothing: its volume and id are never read as a video (R13-9).
     */
    fun uriOf(clip: ShareClipMsg): Uri? {
        clip.pickerUri?.let { picked ->
            val uri = Uri.parse(picked)
            return if (uri.scheme == ContentResolver.SCHEME_CONTENT && !uri.authority.isNullOrEmpty()) uri else null
        }
        if (isPhoto(clip)) return null
        val volume = clip.volumeName
        val id = clip.mediaStoreId
        if (volume.isNullOrEmpty() || id == null || id <= 0) return null
        return ContentUris.withAppendedId(MediaStore.Video.Media.getContentUri(volume), id)
    }

    /**
     * ACTION_SEND for one address, ACTION_SEND_MULTIPLE for several, to
     * [packageName] (none for the chooser), of [type] (what [typeOf] said; there
     * is no default, so a caller cannot forget it and send photos with the video type).
     */
    fun sendIntent(
        packageName: String?,
        uris: List<Uri>,
        type: String,
    ): Intent {
        require(uris.isNotEmpty()) { "nothing to share" }
        val intent =
            if (uris.size == 1) {
                Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris[0])
            } else {
                Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
            }
        intent.type = type
        if (packageName != null) intent.setPackage(packageName)
        intent.clipData = clipDataOf(uris, type)
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return intent
    }

    /**
     * Android's chooser around the same send intent (no package). The read
     * grant and the ClipData end up on both intents: `Intent.createChooser`
     * copies them from the target onto the chooser (a test checks both on
     * every SDK level TakeTray supports).
     */
    fun chooserIntent(
        uris: List<Uri>,
        title: String,
        type: String,
    ): Intent = Intent.createChooser(sendIntent(null, uris, type), title)

    /** Shares [clips] with [packageName] alone. */
    fun send(
        packageName: String,
        clips: List<ShareClipMsg>,
        starter: ActivityStarter,
    ): SendResultMsg {
        val (sharable, uris) = usable(clips)
        if (uris.isEmpty()) return SendResultMsg.FAILED
        val result =
            try {
                starter.start(sendIntent(packageName, uris, typeOf(sharable)))
                SendResultMsg.SENT
            } catch (e: ActivityNotFoundException) {
                SendResultMsg.NOT_INSTALLED
            } catch (e: Exception) {
                Log.w(TAG, "send failed: ${e.javaClass.simpleName}")
                SendResultMsg.FAILED
            }
        Log.i(TAG, "send: ${uris.size} clips, $result")
        return result
    }

    /** Shares [clips] through the chooser; false when nothing could be started. */
    fun chooser(
        clips: List<ShareClipMsg>,
        title: String,
        starter: ActivityStarter,
    ): Boolean {
        val (sharable, uris) = usable(clips)
        if (uris.isEmpty()) return false
        return start(starter, chooserIntent(uris, title, typeOf(sharable)), "chooser")
    }

    /** Starts an editor's launcher intent; false when it has none or it cannot start. */
    fun openApp(
        launch: Intent?,
        starter: ActivityStarter,
    ): Boolean = launch != null && start(starter, launch, "openApp")

    /** `market://details?id=<packageName>`; the name is a query value, so it cannot add another parameter. */
    fun storeIntent(packageName: String): Intent =
        Intent(
            Intent.ACTION_VIEW,
            Uri
                .Builder()
                .scheme("market")
                .authority("details")
                .appendQueryParameter("id", packageName)
                .build(),
        )

    /** Opens the store listing; false when no store handles `market://` (there is no web fallback). */
    fun openStoreListing(
        packageName: String,
        starter: ActivityStarter,
    ): Boolean = start(starter, storeIntent(packageName), "openStoreListing")

    private fun start(
        starter: ActivityStarter,
        intent: Intent,
        what: String,
    ): Boolean =
        try {
            starter.start(intent)
            true
        } catch (e: Exception) {
            Log.w(TAG, "$what could not start: ${e.javaClass.simpleName}")
            false
        }

    /** The clips that have an address, with their addresses, in the order given; logs how many were left out. */
    private fun usable(clips: List<ShareClipMsg>): Pair<List<ShareClipMsg>, List<Uri>> {
        val sharable = mutableListOf<ShareClipMsg>()
        val uris = mutableListOf<Uri>()
        var photosLeftOut = 0
        for (clip in clips) {
            val uri = uriOf(clip)
            if (uri == null) {
                if (isPhoto(clip)) photosLeftOut++
                continue
            }
            sharable += clip
            uris += uri
        }
        logLeftOut(clips.size, uris.size, photosLeftOut)
        return sharable to uris
    }

    private fun clipDataOf(
        uris: List<Uri>,
        type: String,
    ): ClipData {
        // `video/*` and/or `image/*` for the kinds present, videos first.
        val kinds =
            when (type) {
                MIXED_TYPE -> arrayOf(TYPE, PHOTO_TYPE)
                else -> arrayOf(type)
            }
        // The constructor, not ClipData.newUri: that asks the provider for each type (a binder call).
        val clip = ClipData(null, kinds, ClipData.Item(uris[0]))
        for (uri in uris.drop(1)) clip.addItem(ClipData.Item(uri))
        return clip
    }

    private fun logLeftOut(
        asked: Int,
        usable: Int,
        photos: Int,
    ) {
        if (usable >= asked) return
        val photoPart = if (photos > 0) " ($photos photos)" else ""
        Log.w(TAG, "${asked - usable} of $asked clips have no address and are left out$photoPart")
    }
}
