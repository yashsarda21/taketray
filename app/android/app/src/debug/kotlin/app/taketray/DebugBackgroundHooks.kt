package app.taketray

import android.app.NotificationManager
import android.app.job.JobScheduler
import android.content.Context
import android.os.PowerManager
import android.util.Log
import app.taketray.R
import app.taketray.background.NewClipsJobService
import app.taketray.background.Notifier
import app.taketray.background.ReminderScheduler
import app.taketray.background.Receivers
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Debug-only hooks for the on-device background tests (Phase 6, Task 9):
 * registers the `app.taketray/test_background` channel. The release and
 * profile builds have none of this (`DebugHooks` there registers nothing),
 * and `tool/check_release_permissions` fails if the release dex holds it.
 */
object DebugBackgroundHooks {
    fun register(
        engine: FlutterEngine,
        context: Context,
    ) {
        MethodChannel(engine.dartExecutor.binaryMessenger, DebugBackgroundHandler.CHANNEL)
            .setMethodCallHandler(DebugBackgroundHandler(context.applicationContext))
    }
}

/**
 * The method channel [CHANNEL]. Each hook goes through the code Android
 * itself reaches, never a copy of it:
 *
 * - `fireEvening`: sends the broadcast the evening alarm carries
 *   ([ReminderScheduler.eveningIntent]) to `ReminderReceiver`, so the manifest
 *   entry, the receiver, its thread and its rules (the reminder on, one a
 *   day, only clips shot today) all run. Answers success once the broadcast is
 *   sent, not when the notification is posted: the receiver works on its own
 *   thread.
 * - `fireStill`: the same for Still shooting?, with the stored session
 *   ([ReminderScheduler.stillIntent]); `no-session` when Shooting mode is off
 *   (the real alarm is not armed then either).
 * - `fireFreeWeek`: the same for the day before the free week ends (Phase 15,
 *   D-238), with the week end the mirror names ([ReminderScheduler.freeWeekIntent]);
 *   `no-free-week` when the mirror names none (the real alarm is not armed
 *   then either). It posts only if the end is still ahead, and once.
 * - `runNewClipsJob`: the job's work, built by the service's own factory
 *   ([NewClipsJobService.newJob]) and run on the service's thread, so it never
 *   overlaps a real run. `JobScheduler` cannot be forced to run a job by an
 *   app. It ignores the 5 minute quiet wait (D-110): it posts for clips that
 *   are seconds old, so a flow need not wait. Answers success when the run
 *   (and its re-arming) is over.
 * - `activeNotifications`: the ids of this app's own notifications now in the
 *   shade (`NotificationManager.activeNotifications` only ever returns the
 *   calling app's), sorted. Another app's notification is never seen. The
 *   tests use it where opening the shade would move the app (focus loss and
 *   a resume run the scan, which clears the new-clips notification).
 * - `pendingJobs`: the ids of this app's pending jobs (`JobScheduler` only
 *   lists the calling app's), sorted: exactly one new-clips job must be there.
 * - `pressStillTurnOff`: fires the **Turn off** button of this app's own
 *   Still shooting? notification (id 3) without opening the shade: it finds
 *   the action whose label is exactly this app's own "Turn off" string and
 *   sends its `PendingIntent`, the very one the shade button carries, so the
 *   real `ShadeActionReceiver` runs. `no-notification` when id 3 is not
 *   posted, `no-action` when it has no such action (Keep on is never pressed
 *   instead). Only this app's own notifications are ever looked at.
 * - `showCopiesReminderNow(reelId)`: posts the copies reminder of that reel from
 *   the stored mirror through the real [Notifier] (Phase 8, D-124), without
 *   waiting the three days and without marking it shown, so the real one still
 *   comes. `no-reminder` when the reel is not in the mirror, `bad-argument`
 *   without a whole-number reel id, `not-posted` when notifications are off.
 * - `thermalStatus`: `PowerManager.getCurrentThermalStatus()` now, one int
 *   (0 none, 1 light, 2 moderate, 3 severe, 4 critical, 5 emergency, 6
 *   shutdown). The system holds the new-clips job while the phone is hot
 *   (the job's `Restricted due to: thermal`), so a flow reads it before it
 *   waits for the job and says "too hot" instead of a bare timeout.
 *
 * Errors reach Dart as `native-error` with the method and the exception's
 * class name only, never a message, a name or a path (D-10).
 */
class DebugBackgroundHandler(
    private val context: Context,
    private val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main),
    private val io: CoroutineDispatcher = NewClipsJobService.executor.asCoroutineDispatcher(),
    private val thermalStatus: () -> Int = {
        context.getSystemService(PowerManager::class.java).currentThermalStatus
    },
) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        val method = call.method
        scope.launch {
            try {
                when (method) {
                    "fireEvening" -> {
                        context.sendBroadcast(ReminderScheduler.eveningIntent(context))
                        result.success(null)
                    }
                    "fireStill" -> {
                        val state = Receivers.store(context).state()
                        val since = state.sinceMs
                        if (!state.shootingOn || since == null) {
                            Log.w(TAG, "$method: no session")
                            result.error("no-session", "Shooting mode is off", null)
                        } else {
                            context.sendBroadcast(ReminderScheduler.stillIntent(context, since))
                            result.success(null)
                        }
                    }
                    "fireFreeWeek" -> {
                        val end = Receivers.store(context).state().freeWeekEndsAtMs
                        if (end == null) {
                            Log.w(TAG, "$method: no free week")
                            result.error("no-free-week", "the free week has no end to remind of", null)
                        } else {
                            context.sendBroadcast(ReminderScheduler.freeWeekIntent(context, end))
                            result.success(null)
                        }
                    }
                    "runNewClipsJob" -> {
                        withContext(io) { NewClipsJobService.newJob(context).run(ignoreQuiet = true) }
                        result.success(null)
                    }
                    "activeNotifications" ->
                        result.success(context.getSystemService(NotificationManager::class.java).activeNotifications.map { it.id }.sorted())
                    "pendingJobs" ->
                        result.success(context.getSystemService(JobScheduler::class.java).allPendingJobs.map { it.id }.sorted())
                    "pressStillTurnOff" -> {
                        val manager = context.getSystemService(NotificationManager::class.java)
                        val still = manager.activeNotifications.firstOrNull { it.id == Notifier.STILL_SHOOTING }
                        if (still == null) {
                            Log.w(TAG, "$method: no notification")
                            result.error("no-notification", "Still shooting? is not showing", null)
                        } else {
                            val label = context.getString(R.string.action_turn_off)
                            val turnOff = still.notification.actions.orEmpty().firstOrNull { it.title?.toString() == label }
                            val intent = turnOff?.actionIntent
                            if (intent == null) {
                                Log.w(TAG, "$method: no action")
                                result.error("no-action", "Still shooting? has no Turn off button", null)
                            } else {
                                intent.send()
                                result.success(null)
                            }
                        }
                    }
                    "showCopiesReminderNow" -> {
                        // Dart sends a small id as an Int and a large one as a Long.
                        val reelId = (call.arguments as? Number)?.takeIf { it is Int || it is Long }?.toLong()
                        val reminder =
                            reelId?.let { id -> Receivers.store(context).state().usableCopiesReminders().firstOrNull { it.reelId == id } }
                        if (reelId == null) {
                            result.error("bad-argument", "$method needs the reel id", null)
                        } else if (reminder == null) {
                            Log.w(TAG, "$method: no reminder")
                            result.error("no-reminder", "no copies reminder in the mirror for that reel", null)
                        } else if (!Notifier(context).showCopies(reminder)) {
                            Log.w(TAG, "$method: not posted")
                            result.error("not-posted", "notifications are off", null)
                        } else {
                            result.success(null)
                        }
                    }
                    "thermalStatus" -> result.success(thermalStatus())
                    else -> result.notImplemented()
                }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                Log.w(TAG, "$method failed: ${e.javaClass.simpleName}")
                result.error("native-error", "$method failed: ${e.javaClass.simpleName}", null)
            }
        }
    }

    companion object {
        /** The channel name Dart uses (`patrol_test/support/test_background.dart`). */
        const val CHANNEL = "app.taketray/test_background"

        private const val TAG = "TakeTrayTestBackground"
    }
}
