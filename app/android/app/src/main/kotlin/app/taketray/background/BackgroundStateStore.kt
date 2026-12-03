package app.taketray.background

import android.content.SharedPreferences
import android.util.Log
import app.taketray.media.ZoneChangeStore
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * The background mirror (D-103) in the `taketray_native` preferences, under
 * these keys: [KEY_STATE] (the [BackgroundState] as JSON), [KEY_SHADE_ACTION]
 * (the one waiting shade action as JSON), [KEY_POSTED_NEW_CLIPS] (the count
 * the new-clips notification shows, 0 when none is posted), the two
 * "handled once" marks of the reminders (D-105), [KEY_STILL_POSTED_SINCE]
 * and [KEY_EVENING_HANDLED_DAY], the evening the evening alarm stands
 * for ([KEY_EVENING_ARMED_FOR]), and the free week end whose day-before
 * reminder was handled ([KEY_FREE_WEEK_POSTED_FOR], Phase 15, D-238).
 *
 * - Every write uses `commit()`, not `apply()`: a receiver or the job may run
 *   in a process that ends right after it returns, and a queued `apply()`
 *   would be lost.
 * - One lock for every instance: the bridge, the job and each receiver make
 *   their own store.
 * - A missing or corrupt value reads as "off, nothing" ([BackgroundState.OFF],
 *   no shade action, 0) and is replaced by the next write. Nothing read here
 *   is logged (D-10).
 */
class BackgroundStateStore(
    private val prefs: SharedPreferences,
) {
    fun state(): BackgroundState =
        synchronized(LOCK) {
            val text = string(KEY_STATE) ?: return@synchronized BackgroundState.OFF
            try {
                BackgroundState.fromJson(text)
            } catch (e: JSONException) {
                Log.w(LOG_TAG, "background state unreadable; treated as off")
                BackgroundState.OFF
            }
        }

    fun write(state: BackgroundState) =
        synchronized(LOCK) {
            prefs.edit().putString(KEY_STATE, state.toJson()).commit()
            Unit
        }

    /**
     * The app's write of the mirror (`writeState`). Under the same lock as the
     * shade's Turn off: when a Turn off for this very session is waiting for
     * Dart, an "on" write that was already on its way must not undo it, so
     * the state stored (and returned, for arming) is off, with no session and
     * no baselines, as Dart writes it (D-103, D-106). A Turn off for another
     * session, a Keep on and an off state change nothing.
     */
    fun writeFromApp(state: BackgroundState): BackgroundState =
        synchronized(LOCK) {
            val action = shadeAction()
            val turnedOff =
                state.shootingOn &&
                    state.sinceMs != null &&
                    action?.kind == ShadeActionKindMsg.TURN_OFF &&
                    action.sinceMs == state.sinceMs
            val stored = if (turnedOff) state.copy(shootingOn = false, sinceMs = null, baselines = emptyList()) else state
            write(stored)
            stored
        }

    /** The shade action waiting for Dart, or null. */
    fun shadeAction(): ShadeActionMsg? =
        synchronized(LOCK) {
            val text = string(KEY_SHADE_ACTION) ?: return@synchronized null
            try {
                shadeActionFromJson(text)
            } catch (e: JSONException) {
                Log.w(LOG_TAG, "shade action unreadable; treated as none")
                null
            }
        }

    /** Stores [action], replacing any earlier one (the newest tap wins). */
    fun putShadeAction(action: ShadeActionMsg) =
        synchronized(LOCK) {
            prefs.edit().putString(KEY_SHADE_ACTION, shadeActionToJson(action)).commit()
            Unit
        }

    /** Removes the stored action only if its atMs is [atMs]: a newer tap stays for Dart. */
    fun clearShadeAction(atMs: Long) =
        synchronized(LOCK) {
            if (shadeAction()?.atMs == atMs) prefs.edit().remove(KEY_SHADE_ACTION).commit()
            Unit
        }

    fun postedNewClips(): Int =
        synchronized(LOCK) {
            try {
                prefs.getInt(KEY_POSTED_NEW_CLIPS, 0)
            } catch (e: ClassCastException) {
                0
            }
        }

    fun setPostedNewClips(count: Int) =
        synchronized(LOCK) {
            prefs.edit().putInt(KEY_POSTED_NEW_CLIPS, count).commit()
            Unit
        }

    /**
     * The session (`sinceMs`) whose Still shooting? the reminder receiver has
     * handled, or null. One per session: re-arming skips a handled session.
     */
    fun stillPostedSince(): Long? = synchronized(LOCK) { long(KEY_STILL_POSTED_SINCE) }

    fun setStillPostedSince(sinceMs: Long) =
        synchronized(LOCK) {
            prefs.edit().putLong(KEY_STILL_POSTED_SINCE, sinceMs).commit()
            Unit
        }

    /**
     * The local day ([ReminderTimes.localDay]) whose evening reminder the
     * receiver last handled (posted, or found nothing to post), or null.
     */
    fun eveningHandledDay(): Long? = synchronized(LOCK) { long(KEY_EVENING_HANDLED_DAY) }

    fun setEveningHandledDay(epochDay: Long) =
        synchronized(LOCK) {
            prefs.edit().putLong(KEY_EVENING_HANDLED_DAY, epochDay).commit()
            Unit
        }

    /**
     * The evening instant (UTC ms) whose reminder is deferred to the one-off
     * job until 5 quiet minutes (D-110), or null. Not handled until it posts
     * or is skipped.
     */
    fun eveningDeferredFor(): Long? = synchronized(LOCK) { long(KEY_EVENING_DEFERRED_FOR) }

    fun setEveningDeferredFor(atMs: Long?) =
        synchronized(LOCK) {
            if (long(KEY_EVENING_DEFERRED_FOR) != atMs) {
                val edit = prefs.edit()
                if (atMs == null) edit.remove(KEY_EVENING_DEFERRED_FOR) else edit.putLong(KEY_EVENING_DEFERRED_FOR, atMs)
                edit.commit()
            }
            Unit
        }

    /**
     * The evening instant (UTC ms) the evening alarm stands for: the time it
     * was armed for, even when a catch-up made it fire later. Null when off.
     */
    fun eveningArmedFor(): Long? = synchronized(LOCK) { long(KEY_EVENING_ARMED_FOR) }

    /** Written only when it changes (every arming calls it). */
    fun setEveningArmedFor(atMs: Long?) =
        synchronized(LOCK) {
            if (long(KEY_EVENING_ARMED_FOR) != atMs) {
                val edit = prefs.edit()
                if (atMs == null) edit.remove(KEY_EVENING_ARMED_FOR) else edit.putLong(KEY_EVENING_ARMED_FOR, atMs)
                edit.commit()
            }
            Unit
        }

    /**
     * The free week end ([BackgroundState.freeWeekEndsAtMs]) whose day-before
     * reminder the receiver has handled (posted, or found notifications off),
     * or null (Phase 15, D-238). One per week end: re-arming skips a handled
     * one. It is kept when the mirror later names no week (a refund within the
     * week names the same end again), and replaced by the next week's.
     */
    fun freeWeekPostedFor(): Long? = synchronized(LOCK) { long(KEY_FREE_WEEK_POSTED_FOR) }

    fun setFreeWeekPostedFor(endsAtMs: Long?) =
        synchronized(LOCK) {
            if (long(KEY_FREE_WEEK_POSTED_FOR) != endsAtMs) {
                val edit = prefs.edit()
                if (endsAtMs == null) edit.remove(KEY_FREE_WEEK_POSTED_FOR) else edit.putLong(KEY_FREE_WEEK_POSTED_FOR, endsAtMs)
                edit.commit()
            }
            Unit
        }

    /**
     * The copy batch ([BackgroundState.CopiesReminder.lastCopiedAtMs]) whose
     * copies reminder the receiver has handled for reel [reelId], or null:
     * shown once per `(reelId, lastCopiedAtMs)`, so a new batch has a new
     * time and is reminded again, and a reboot or a re-arm never repeats one.
     */
    fun copiesShown(reelId: Long): Long? = synchronized(LOCK) { copiesShownMarks()[reelId] }

    fun setCopiesShown(
        reelId: Long,
        lastCopiedAtMs: Long,
    ) = synchronized(LOCK) {
        writeCopiesShown(copiesShownMarks() + (reelId to lastCopiedAtMs))
    }

    /**
     * Forgets the marks of every reel not in [keep] (a session that ended and
     * a reel that was deleted): the marks do not pile up, and a later session
     * of the same reel is reminded afresh. Written only when something goes.
     */
    fun pruneCopiesShown(keep: Set<Long>) =
        synchronized(LOCK) {
            val marks = copiesShownMarks()
            val kept = marks.filterKeys { it in keep }
            if (kept.size != marks.size) writeCopiesShown(kept)
        }

    /** reel id to batch time; empty when missing or unreadable (the next write replaces it). */
    private fun copiesShownMarks(): Map<Long, Long> {
        val text = string(KEY_COPIES_SHOWN) ?: return emptyMap()
        return try {
            val o = JSONObject(text)
            buildMap { for (key in o.keys()) put(key.toLong(), o.getLong(key)) }
        } catch (e: JSONException) {
            Log.w(LOG_TAG, "copies marks unreadable; treated as none")
            emptyMap()
        } catch (e: NumberFormatException) {
            Log.w(LOG_TAG, "copies marks unreadable; treated as none")
            emptyMap()
        }
    }

    private fun writeCopiesShown(marks: Map<Long, Long>) {
        val o = JSONObject()
        for ((reel, at) in marks) o.put(reel.toString(), at)
        prefs.edit().putString(KEY_COPIES_SHOWN, o.toString()).commit()
    }

    /** The Long under [key]; null when missing or of another type (corrupt). */
    private fun long(key: String): Long? =
        try {
            if (prefs.contains(key)) prefs.getLong(key, 0) else null
        } catch (e: ClassCastException) {
            Log.w(LOG_TAG, "background value of the wrong type; treated as missing")
            null
        }

    /** The string under [key]; null when missing or of another type (corrupt). */
    private fun string(key: String): String? =
        try {
            prefs.getString(key, null)
        } catch (e: ClassCastException) {
            Log.w(LOG_TAG, "background value of the wrong type; treated as missing")
            null
        }

    companion object {
        const val PREFS_NAME = ZoneChangeStore.PREFS_NAME
        const val KEY_STATE = "background_state"
        const val KEY_SHADE_ACTION = "shade_action"
        const val KEY_POSTED_NEW_CLIPS = "posted_new_clips"
        const val KEY_STILL_POSTED_SINCE = "still_posted_since"
        const val KEY_EVENING_HANDLED_DAY = "evening_handled_day"
        const val KEY_EVENING_ARMED_FOR = "evening_armed_for"
        const val KEY_EVENING_DEFERRED_FOR = "evening_deferred_for"
        const val KEY_COPIES_SHOWN = "copies_shown"
        const val KEY_FREE_WEEK_POSTED_FOR = "free_week_posted_for"

        /** One lock for every store instance (as ZoneChangeStore has). */
        private val LOCK = Any()

        private val KINDS = mapOf("turnOff" to ShadeActionKindMsg.TURN_OFF, "keepOn" to ShadeActionKindMsg.KEEP_ON)

        private fun shadeActionToJson(action: ShadeActionMsg): String =
            JSONObject()
                .put("kind", KINDS.entries.first { it.value == action.kind }.key)
                .put("sinceMs", action.sinceMs)
                .put("atMs", action.atMs)
                .put(
                    "generations",
                    JSONArray().apply {
                        for (g in action.generations) put(JSONObject().put("volumeName", g.volumeName).put("generation", g.generation))
                    },
                ).toString()

        private fun shadeActionFromJson(text: String): ShadeActionMsg {
            val o = JSONObject(text)
            val kind = KINDS[o.getString("kind")] ?: throw JSONException("unknown kind")
            val generations = o.getJSONArray("generations")
            return ShadeActionMsg(
                kind = kind,
                sinceMs = o.getLong("sinceMs"),
                atMs = o.getLong("atMs"),
                generations =
                    List(generations.length()) { i ->
                        val g = generations.getJSONObject(i)
                        VolumeGenerationMsg(g.getString("volumeName"), g.getLong("generation"))
                    },
            )
        }
    }
}
