package app.taketray.background

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.drawable.Icon
import android.provider.MediaStore
import android.text.format.Formatter
import app.taketray.R

/**
 * TakeTray's notifications, built without a Flutter engine (D-101), with the
 * copy in `res/values/strings.xml`. Two channels: **New clips** (DEFAULT: the
 * normal sound once, when it appears, D-110) and **Reminders** (DEFAULT: the
 * evening reminder and Still shooting?, D-105). Each notification has a fixed id, so posting
 * again updates it in place.
 *
 * One new-clips notification, `setOnlyAlertOnce` (a count update of the
 * showing notification is silent; a post after a dismiss alerts again), and nothing
 * at all while notifications or its channel are off. Never a file name or a
 * folder in a notification, never a count in the log (D-10).
 *
 * The copies reminder (Phase 8, D-124) is on the Reminders channel too, one
 * notification per reel, and so is the day before the free week ends (Phase 15,
 * D-238).
 *
 * Open so a test can make a post throw (the evening reminder re-arms first).
 */
open class Notifier(
    private val context: Context,
) {
    private val manager: NotificationManager = context.getSystemService(NotificationManager::class.java)

    /**
     * Creates both channels; creating an existing one only refreshes its name
     * and description. Deletes the old LOW channel `new_clips` of earlier
     * versions: Android cannot raise a channel's importance, so New clips
     * moved to [CHANNEL_NEW_CLIPS] (D-110).
     */
    fun ensureChannels() {
        manager.deleteNotificationChannel(CHANNEL_NEW_CLIPS_OLD)
        manager.createNotificationChannels(
            listOf(
                channel(CHANNEL_NEW_CLIPS, R.string.channel_new_clips_name, R.string.channel_new_clips_description, NotificationManager.IMPORTANCE_DEFAULT),
                channel(CHANNEL_REMINDERS, R.string.channel_reminders_name, R.string.channel_reminders_description, NotificationManager.IMPORTANCE_DEFAULT),
            ),
        )
    }

    private fun channel(
        id: String,
        name: Int,
        description: Int,
        importance: Int,
    ) = NotificationChannel(id, context.getString(name), importance).apply { this.description = context.getString(description) }

    /**
     * Whether a notification on [channelId] would show: notifications are
     * enabled for the app (on Android 13+, the permission) and the user has
     * not blocked the channel.
     */
    fun canPost(channelId: String): Boolean {
        if (!manager.areNotificationsEnabled()) return false
        val channel = manager.getNotificationChannel(channelId) ?: return true
        return channel.importance != NotificationManager.IMPORTANCE_NONE
    }

    /**
     * Posts or updates the new-clips notification for [count] (at least 1)
     * clips, with [thumbnail] (the newest clip's) as its big picture and large
     * icon, or without a picture when null. Returns false, posting nothing,
     * when notifications are not allowed ([canPost]).
     */
    fun showNewClips(
        count: Int,
        thumbnail: Bitmap?,
    ): Boolean {
        require(count > 0) { "the new-clips notification needs at least one clip" }
        ensureChannels()
        if (!canPost(CHANNEL_NEW_CLIPS)) return false
        val res = context.resources
        val title = res.getQuantityString(R.plurals.new_clips_title, count, count)
        // The lock screen: the app name and the count, nothing else (D-101).
        val public =
            Notification
                .Builder(context, CHANNEL_NEW_CLIPS)
                .setSmallIcon(R.drawable.ic_stat_taketray)
                .setContentTitle(context.getString(R.string.new_clips_public_title))
                .setContentText(title)
                .build()
        val toTag = LaunchActions.intent(context, LaunchActionMsg.TO_TAG)
        val camera = Intent(MediaStore.INTENT_ACTION_VIDEO_CAMERA).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val builder =
            Notification
                .Builder(context, CHANNEL_NEW_CLIPS)
                .setSmallIcon(R.drawable.ic_stat_taketray)
                .setContentTitle(title)
                .setContentText(res.getQuantityString(R.plurals.new_clips_text, count))
                .setOnlyAlertOnce(true)
                .setAutoCancel(true)
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setPublicVersion(public)
                .setContentIntent(activity(REQUEST_NEW_CLIPS_BODY, toTag))
                .addAction(action(R.string.action_open_camera, activity(REQUEST_NEW_CLIPS_CAMERA, camera)))
                .addAction(action(R.string.action_tag_now, activity(REQUEST_NEW_CLIPS_TAG_NOW, toTag)))
        if (thumbnail != null) {
            // The picture as the large icon while collapsed; expanded, the big
            // picture alone (no second copy as the large icon).
            builder
                .setLargeIcon(thumbnail)
                .setStyle(Notification.BigPictureStyle().bigPicture(thumbnail).bigLargeIcon(null as Icon?))
        }
        manager.notify(NEW_CLIPS, builder.build())
        return true
    }

    /** Removes the new-clips notification; the reminders stay. */
    fun cancelNewClips() = manager.cancel(NEW_CLIPS)

    /**
     * The evening reminder for [count] (at least 1) clips shot today: "You
     * shot 3 clips today. Tag them?". The body and **Tag now** open To tag.
     * Returns false, posting nothing, when notifications are not allowed.
     */
    open fun showEvening(count: Int): Boolean {
        require(count > 0) { "the evening reminder needs at least one clip" }
        ensureChannels()
        if (!canPost(CHANNEL_REMINDERS)) return false
        val toTag = LaunchActions.intent(context, LaunchActionMsg.TO_TAG)
        val notification =
            Notification
                .Builder(context, CHANNEL_REMINDERS)
                .setSmallIcon(R.drawable.ic_stat_taketray)
                .setContentTitle(context.resources.getQuantityString(R.plurals.evening_title, count, count))
                .setContentText(context.getString(R.string.evening_text))
                .setCategory(Notification.CATEGORY_REMINDER)
                .setAutoCancel(true)
                .setContentIntent(activity(REQUEST_EVENING_BODY, toTag))
                .addAction(action(R.string.action_tag_now, activity(REQUEST_EVENING_TAG_NOW, toTag)))
                .build()
        manager.notify(EVENING, notification)
        return true
    }

    /**
     * "Still shooting?" for the session that started at [sinceMs]. The body
     * opens Reels (where the app asks again); **Turn off** and **Keep on**
     * are broadcasts to [ShadeActionReceiver] naming the session, and work
     * without opening the app. Returns false, posting nothing, when
     * notifications are not allowed.
     */
    open fun showStillShooting(sinceMs: Long): Boolean {
        ensureChannels()
        if (!canPost(CHANNEL_REMINDERS)) return false
        val notification =
            Notification
                .Builder(context, CHANNEL_REMINDERS)
                .setSmallIcon(R.drawable.ic_stat_taketray)
                .setContentTitle(context.getString(R.string.still_title))
                .setContentText(context.getString(R.string.still_text))
                .setCategory(Notification.CATEGORY_REMINDER)
                .setAutoCancel(true)
                .setContentIntent(activity(REQUEST_STILL_BODY, LaunchActions.intent(context, LaunchActionMsg.REELS)))
                .addAction(action(R.string.action_turn_off, shade(REQUEST_STILL_TURN_OFF, ShadeActionReceiver.ACTION_TURN_OFF, sinceMs)))
                .addAction(action(R.string.action_keep_on, shade(REQUEST_STILL_KEEP_ON, ShadeActionReceiver.ACTION_KEEP_ON, sinceMs)))
                .build()
        manager.notify(STILL_SHOOTING, notification)
        return true
    }

    fun cancelStillShooting() = manager.cancel(STILL_SHOOTING)

    /**
     * The day before the free week ends (Phase 15, D-238): "Your free week ends
     * tomorrow", "Choose a plan to keep tagging. Your reels stay safe either
     * way." The body and **See plans** open Plans. Nothing in it is the
     * person's own, so there is no lock-screen version. It takes itself out of
     * the shade after [timeoutMs] (the time left to the week's end), so it
     * never stays once the week is over. Returns false, posting nothing, when
     * notifications are not allowed.
     */
    open fun showFreeWeek(timeoutMs: Long): Boolean {
        ensureChannels()
        if (!canPost(CHANNEL_REMINDERS)) return false
        val plans = LaunchActions.intent(context, LaunchActionMsg.PLANS)
        val notification =
            Notification
                .Builder(context, CHANNEL_REMINDERS)
                .setSmallIcon(R.drawable.ic_stat_taketray)
                .setContentTitle(context.getString(R.string.free_week_title))
                .setContentText(context.getString(R.string.free_week_text))
                .setCategory(Notification.CATEGORY_REMINDER)
                .setAutoCancel(true)
                .setTimeoutAfter(timeoutMs)
                .setContentIntent(activity(REQUEST_FREE_WEEK_BODY, plans))
                .addAction(action(R.string.action_see_plans, activity(REQUEST_FREE_WEEK_PLANS, plans)))
                .build()
        manager.notify(FREE_WEEK, notification)
        return true
    }

    /**
     * Removes the free week reminder: the week is not the person's to choose a
     * plan for any more, or they opened Plans from its **See plans** (Android
     * removes only the tapped body, not an action's notification).
     */
    fun cancelFreeWeek() = manager.cancel(FREE_WEEK)

    /**
     * Removes the evening reminder (D-105). Android removes it by itself only
     * for a tap on its body (`setAutoCancel`), not for its **Tag now** button,
     * so the app does when its claim stops being true.
     */
    fun cancelEvening() = manager.cancel(EVENING)

    /** Whether the evening reminder is in the shade now. */
    fun isEveningShowing(): Boolean = manager.activeNotifications.any { it.id == EVENING }

    /**
     * The copies reminder (Phase 8, D-124) for one reel: "Wedding copies are
     * using 1.2 GB", "Done editing? Tap to clean up." and a **Done editing**
     * button; the body and the button open that reel's page. One notification
     * per reel, id [COPIES_ID_BASE] + reel id, so reels never replace each
     * other or Phase 6's ids 1 to 3. On the lock screen only "TakeTray" and a
     * general line show: the reel's name and size are private. Returns false,
     * posting nothing, when notifications are not allowed. Throws
     * [IllegalArgumentException] for a reel id that is not a valid one
     * ([BackgroundState.MAX_REEL_ID]).
     */
    open fun showCopies(reminder: BackgroundState.CopiesReminder): Boolean {
        val reelId = reminder.reelId
        require(reelId in 1..BackgroundState.MAX_REEL_ID) { "not a usable reel id" }
        ensureChannels()
        if (!canPost(CHANNEL_REMINDERS)) return false
        val doneEditing = LaunchActions.intent(context, LaunchActionMsg.DONE_EDITING, reelId)
        val public =
            Notification
                .Builder(context, CHANNEL_REMINDERS)
                .setSmallIcon(R.drawable.ic_stat_taketray)
                .setContentTitle(context.getString(R.string.copies_public_title))
                .setContentText(context.getString(R.string.copies_public_text))
                .build()
        val notification =
            Notification
                .Builder(context, CHANNEL_REMINDERS)
                .setSmallIcon(R.drawable.ic_stat_taketray)
                .setContentTitle(context.getString(R.string.copies_title, reminder.reelName, Formatter.formatShortFileSize(context, reminder.copyBytes)))
                .setContentText(context.getString(R.string.copies_text))
                .setCategory(Notification.CATEGORY_REMINDER)
                .setAutoCancel(true)
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setPublicVersion(public)
                .setContentIntent(activity(copiesRequestCode(reelId), doneEditing))
                .addAction(action(R.string.action_done_editing, activity(copiesRequestCode(reelId) + 1, doneEditing)))
                .build()
        manager.notify(copiesId(reelId), notification)
        return true
    }

    /** Removes reel [reelId]'s copies reminder; a reel id that is not a valid one removes nothing. */
    fun cancelCopies(reelId: Long) {
        if (reelId in 1..BackgroundState.MAX_REEL_ID) manager.cancel(copiesId(reelId))
    }

    /**
     * Removes every copies reminder in the shade except those of the reels in
     * [keep]: the session of a reel that is not in the mirror any more has
     * ended, or its copies changed since the reminder was shown. Phase 6's
     * notifications are never touched.
     */
    fun cancelCopiesExcept(keep: Set<Long>) {
        for (active in manager.activeNotifications) {
            val reelId = active.id - COPIES_ID_BASE.toLong()
            if (reelId in 1..BackgroundState.MAX_REEL_ID && reelId !in keep) manager.cancel(active.id)
        }
    }

    /** A shade button: an explicit broadcast to [ShadeActionReceiver], which is not exported. */
    private fun shade(
        requestCode: Int,
        action: String,
        sinceMs: Long,
    ): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            requestCode,
            ShadeActionReceiver.intent(context, action, sinceMs),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    private fun activity(
        requestCode: Int,
        intent: Intent,
    ): PendingIntent = PendingIntent.getActivity(context, requestCode, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    /** A text action: Android reads the label (accessibility). */
    private fun action(
        label: Int,
        intent: PendingIntent,
    ): Notification.Action = Notification.Action.Builder(null as Icon?, context.getString(label), intent).build()

    companion object {
        /** Notification ids, fixed: posting again updates in place. */
        const val NEW_CLIPS = 1
        const val EVENING = 2
        const val STILL_SHOOTING = 3
        const val FREE_WEEK = 4

        /** A copies reminder's id is this plus its reel id (D-124); ids 1 to 3 are the Phase 6 ones. */
        const val COPIES_ID_BASE = 1000

        /** The body tap is this plus twice the reel id, the action tap one more. */
        const val COPIES_REQUEST_BASE = 1_000_000

        private fun copiesId(reelId: Long): Int = (COPIES_ID_BASE + reelId).toInt()

        private fun copiesRequestCode(reelId: Long): Int = (COPIES_REQUEST_BASE + 2 * reelId).toInt()

        const val CHANNEL_NEW_CLIPS = "new_clips_alert"

        /** The LOW channel of versions before D-110; deleted by [ensureChannels]. */
        const val CHANNEL_NEW_CLIPS_OLD = "new_clips"
        const val CHANNEL_REMINDERS = "reminders"

        /**
         * PendingIntent request codes, one per tap target, so no two replace
         * each other (the body and Tag now carry the same intent): 1xx the
         * new-clips notification, 2xx the evening reminder, 3xx Still
         * shooting?, 5xx the free week reminder (the alarms are 200, 300, 400
         * and 500, in [ReminderScheduler]).
         */
        const val REQUEST_NEW_CLIPS_BODY = 101
        const val REQUEST_NEW_CLIPS_TAG_NOW = 102
        const val REQUEST_NEW_CLIPS_CAMERA = 103
        const val REQUEST_EVENING_BODY = 201
        const val REQUEST_EVENING_TAG_NOW = 202
        const val REQUEST_STILL_BODY = 301
        const val REQUEST_STILL_TURN_OFF = 302
        const val REQUEST_STILL_KEEP_ON = 303
        const val REQUEST_FREE_WEEK_BODY = 501
        const val REQUEST_FREE_WEEK_PLANS = 502
    }
}
