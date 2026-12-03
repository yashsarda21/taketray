package app.taketray.background

import android.app.AlarmManager
import android.app.Application
import android.app.Notification
import android.app.PendingIntent
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.test.core.app.ApplicationProvider
import app.taketray.R
import app.taketray.background.ReminderTestSupport.LONDON
import app.taketray.background.ReminderTestSupport.NINE_PM
import app.taketray.background.ReminderTestSupport.alarm
import app.taketray.background.ReminderTestSupport.alarmAt
import app.taketray.background.ReminderTestSupport.ms
import app.taketray.background.ReminderTestSupport.notification
import app.taketray.background.ReminderTestSupport.operation
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowAlarmManager
import org.robolectric.shadows.ShadowLog

/**
 * The reminder alarms (D-105): inexact, allowed while idle, explicit
 * broadcasts to ReminderReceiver, at the times ReminderTimes gives.
 */
@RunWith(RobolectricTestRunner::class)
class ReminderSchedulerTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()
    private val manager = app.getSystemService(NotificationManager::class.java)
    private val prefs = app.getSharedPreferences(BackgroundStateStore.PREFS_NAME, Context.MODE_PRIVATE)
    private val store = BackgroundStateStore(prefs)
    private val scheduler = ReminderScheduler(app, LONDON)
    private val now = ms("2026-11-05T12:00:00Z")
    private val since = ms("2026-11-01T03:00:00Z")

    private val on =
        BackgroundState.OFF.copy(
            shootingOn = true,
            sinceMs = since,
            eveningEnabled = true,
            eveningMinutes = NINE_PM,
            stillReminderEnabled = true,
        )

    @Before
    fun setUp() {
        prefs.edit().clear().commit()
        shadowOf(manager).setNotificationsEnabled(true)
        ShadowLog.clear()
    }

    private fun postStill() {
        val n = Notification.Builder(app, Notifier.CHANNEL_REMINDERS).setSmallIcon(R.drawable.ic_stat_taketray).build()
        Notifier(app).ensureChannels()
        manager.notify(Notifier.STILL_SHOOTING, n)
    }

    @Test
    fun `evening armed inexact while idle at the next evening`() {
        scheduler.armEvening(on, now)
        val alarm = alarm(app, ReminderScheduler.ACTION_EVENING) ?: throw AssertionError("no evening alarm")
        assertEquals(AlarmManager.RTC_WAKEUP, alarm.getType())
        assertEquals(ms("2026-11-05T21:00:00Z"), alarm.triggerAtMs)
        assertTrue("allowed while idle (Doze)", alarm.isAllowWhileIdle)
        assertEquals("inexact: no exact-alarm permission", ShadowAlarmManager.WINDOW_HEURISTIC, alarm.windowLengthMs)
        val pending = shadowOf(operation(alarm))
        assertTrue(pending.isBroadcast)
        assertTrue(pending.isImmutable)
        assertEquals(ComponentName(app, ReminderReceiver::class.java), pending.savedIntent.component)
        assertEquals(ReminderScheduler.REQUEST_EVENING_ALARM, pending.requestCode)

        // Arming again replaces it: one evening alarm. (Today's is handled, so tomorrow's.)
        store.setEveningHandledDay(ReminderTimes.localDay(now, LONDON))
        scheduler.armEvening(on, ms("2026-11-05T22:00:00Z"))
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        assertEquals(1, shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms.size)
    }

    /** The alarm's PendingIntent if one exists, without making one. */
    private fun existing(
        request: Int,
        intent: Intent,
    ): PendingIntent? = PendingIntent.getBroadcast(app, request, intent, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)

    @Test
    fun `cancelling an alarm that was never armed creates no PendingIntent`() {
        // Switched off from the start: the cancels run, and must not make what they cancel.
        scheduler.armEvening(on.copy(eveningEnabled = false), now)
        scheduler.armStill(on.copy(shootingOn = false, sinceMs = null), now)
        scheduler.cancelStill()
        assertNull(existing(ReminderScheduler.REQUEST_EVENING_ALARM, ReminderScheduler.eveningIntent(app)))
        assertNull(existing(ReminderScheduler.REQUEST_STILL_ALARM, ReminderScheduler.stillIntent(app, null)))
    }

    @Test
    fun `cancelling an armed alarm removes the alarm and its PendingIntent`() {
        scheduler.armEvening(on, now)
        scheduler.armStill(on, now)
        assertNotNull(existing(ReminderScheduler.REQUEST_EVENING_ALARM, ReminderScheduler.eveningIntent(app)))
        assertNotNull(existing(ReminderScheduler.REQUEST_STILL_ALARM, ReminderScheduler.stillIntent(app, null)))

        scheduler.armEvening(on.copy(eveningEnabled = false), now)
        scheduler.cancelStill()
        assertNull(alarm(app, ReminderScheduler.ACTION_EVENING))
        assertNull(alarm(app, ReminderScheduler.ACTION_STILL))
        assertNull(existing(ReminderScheduler.REQUEST_EVENING_ALARM, ReminderScheduler.eveningIntent(app)))
        assertNull(existing(ReminderScheduler.REQUEST_STILL_ALARM, ReminderScheduler.stillIntent(app, null)))

        // Arming again after a cancel works as the first time.
        scheduler.armEvening(on, now)
        scheduler.armStill(on, now)
        assertEquals("2026-11-05T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        assertEquals("2026-11-15T10:00:00Z", alarmAt(app, ReminderScheduler.ACTION_STILL))
    }

    @Test
    fun `evening disabled cancels`() {
        scheduler.armEvening(on, now)
        assertNotNull(alarm(app, ReminderScheduler.ACTION_EVENING))
        scheduler.armEvening(on.copy(eveningEnabled = false), now)
        assertNull(alarm(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `evening minutes out of range are clamped and only that is logged`() {
        scheduler.armEvening(on.copy(eveningMinutes = 5000), now)
        assertEquals("2026-11-05T23:59:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // Clamped to midnight, which has passed today; the 23:59 armed above is not due yet,
        // so there is no catch-up and the next midnight is armed.
        scheduler.armEvening(on.copy(eveningMinutes = -7), now)
        assertEquals("2026-11-06T00:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        val logs = ShadowLog.getLogsForTag(LOG_TAG)
        assertEquals(listOf("evening minutes out of range; clamped", "evening minutes out of range; clamped"), logs.map { it.msg })
        assertEquals(Log.WARN, logs.first().type)
        // A value in range logs nothing.
        ShadowLog.clear()
        scheduler.armEvening(on, now)
        assertTrue(ShadowLog.getLogsForTag(LOG_TAG).isEmpty())
    }

    @Test
    fun `still armed at 10 o'clock after 14 days with its session`() {
        scheduler.armStill(on, now)
        val alarm = alarm(app, ReminderScheduler.ACTION_STILL) ?: throw AssertionError("no still alarm")
        // On at 03:00 on 1 November: 14 days later it waits for 10:00.
        assertEquals(ms("2026-11-15T10:00:00Z"), alarm.triggerAtMs)
        assertEquals(AlarmManager.RTC_WAKEUP, alarm.getType())
        assertTrue(alarm.isAllowWhileIdle)
        assertEquals(ShadowAlarmManager.WINDOW_HEURISTIC, alarm.windowLengthMs)
        val pending = shadowOf(operation(alarm))
        assertTrue(pending.isBroadcast)
        assertTrue(pending.isImmutable)
        assertEquals(ComponentName(app, ReminderReceiver::class.java), pending.savedIntent.component)
        assertEquals(since, pending.savedIntent.getLongExtra(ReminderScheduler.EXTRA_SINCE_MS, 0))
        assertEquals(ReminderScheduler.REQUEST_STILL_ALARM, pending.requestCode)
    }

    @Test
    fun `still due in the past arms at once`() {
        val old = on.copy(sinceMs = ms("2026-09-01T08:00:00Z"))
        scheduler.armStill(old, now)
        assertEquals(now, alarm(app, ReminderScheduler.ACTION_STILL)?.triggerAtMs)
    }

    @Test
    fun `still off, disabled or answered cancels the alarm and the notification`() {
        for (state in listOf(on.copy(shootingOn = false, sinceMs = null), on.copy(stillReminderEnabled = false), on.copy(stillAnswered = true))) {
            scheduler.armStill(on, now)
            postStill()
            scheduler.armStill(state, now)
            assertNull(alarm(app, ReminderScheduler.ACTION_STILL))
            assertNull(notification(app, Notifier.STILL_SHOOTING))
        }
    }

    @Test
    fun `still handled for this session is not armed again`() {
        store.setStillPostedSince(since)
        postStill()
        scheduler.armStill(on, now)
        assertNull(alarm(app, ReminderScheduler.ACTION_STILL))
        assertNotNull("the posted notification stays for the user to answer", notification(app, Notifier.STILL_SHOOTING))

        // A new session gets its own.
        val next = on.copy(sinceMs = ms("2026-11-04T09:00:00Z"))
        scheduler.armStill(next, now)
        assertEquals("2026-11-18T10:00:00Z", alarmAt(app, ReminderScheduler.ACTION_STILL))
        assertFalse(store.stillPostedSince() == next.sinceMs)
    }

    // ---- The day before the free week ends (Phase 15, D-238, R15-15) ----

    /** Ends Sat 7 Nov 15:00 UTC; the reminder is due Fri 6 Nov 10:00 (London is on winter time). */
    private val weekEnd = ms("2026-11-07T15:00:00Z")
    private val weekDue = ms("2026-11-06T10:00:00Z")
    private val trial = BackgroundState.OFF.copy(freeWeekEndsAtMs = weekEnd)

    private fun postFreeWeek() {
        Notifier(app).ensureChannels()
        val n = Notification.Builder(app, Notifier.CHANNEL_REMINDERS).setSmallIcon(R.drawable.ic_stat_taketray).build()
        manager.notify(Notifier.FREE_WEEK, n)
    }

    @Test
    fun `trial in the mirror - an alarm at the due time`() {
        scheduler.armFreeWeek(trial, now)
        val alarm = alarm(app, ReminderScheduler.ACTION_FREE_WEEK) ?: throw AssertionError("no free week alarm")
        assertEquals(weekDue, alarm.triggerAtMs)
        assertEquals(AlarmManager.RTC_WAKEUP, alarm.getType())
        assertTrue("allowed while idle (Doze)", alarm.isAllowWhileIdle)
        assertEquals("inexact: no exact-alarm permission", ShadowAlarmManager.WINDOW_HEURISTIC, alarm.windowLengthMs)
        val pending = shadowOf(operation(alarm))
        assertTrue(pending.isBroadcast)
        assertTrue(pending.isImmutable)
        assertEquals(ComponentName(app, ReminderReceiver::class.java), pending.savedIntent.component)
        assertEquals("the week it stands for", weekEnd, pending.savedIntent.getLongExtra(ReminderScheduler.EXTRA_ENDS_AT_MS, 0))
        assertEquals(ReminderScheduler.REQUEST_FREE_WEEK_ALARM, pending.requestCode)
        assertEquals(500, ReminderScheduler.REQUEST_FREE_WEEK_ALARM)

        // Arming again replaces it: one alarm. The due time follows the zone it is armed in.
        ReminderScheduler(app, ZoneId.of("Asia/Kolkata")).armFreeWeek(trial, now)
        assertEquals("2026-11-06T04:30:00Z", alarmAt(app, ReminderScheduler.ACTION_FREE_WEEK))
        assertEquals(1, shadowOf(app.getSystemService(AlarmManager::class.java)).scheduledAlarms.size)
    }

    @Test
    fun `null in the mirror - no alarm, and the posted notification is cancelled`() {
        scheduler.armFreeWeek(trial, now)
        postFreeWeek()
        assertNotNull(alarm(app, ReminderScheduler.ACTION_FREE_WEEK))
        assertNotNull(notification(app, Notifier.FREE_WEEK))

        // A plan, a payment pending or the week over: the mirror stops naming the week.
        scheduler.armFreeWeek(BackgroundState.OFF, now)

        assertNull(alarm(app, ReminderScheduler.ACTION_FREE_WEEK))
        assertNull(notification(app, Notifier.FREE_WEEK))
    }

    @Test
    fun `null in the mirror cancels an alarm that was never armed without making a PendingIntent`() {
        scheduler.armFreeWeek(BackgroundState.OFF, now)
        assertNull(alarm(app, ReminderScheduler.ACTION_FREE_WEEK))
        assertNull(
            PendingIntent.getBroadcast(
                app,
                ReminderScheduler.REQUEST_FREE_WEEK_ALARM,
                ReminderScheduler.freeWeekIntent(app, null),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_NO_CREATE,
            ),
        )
    }

    @Test
    fun `already posted for this end - no alarm`() {
        scheduler.armFreeWeek(trial, now)
        store.setFreeWeekPostedFor(weekEnd)
        postFreeWeek()

        scheduler.armFreeWeek(trial, now)

        assertNull(alarm(app, ReminderScheduler.ACTION_FREE_WEEK))
        assertNotNull("the posted notification stays for the person to tap", notification(app, Notifier.FREE_WEEK))

        // A refund within the week names the same end again after a null: still once.
        scheduler.armFreeWeek(BackgroundState.OFF, now)
        assertEquals("the mark outlives the null mirror", weekEnd, store.freeWeekPostedFor())
        scheduler.armFreeWeek(trial, now)
        assertNull(alarm(app, ReminderScheduler.ACTION_FREE_WEEK))

        // Another end (a new week) gets its own.
        scheduler.armFreeWeek(BackgroundState.OFF.copy(freeWeekEndsAtMs = weekEnd + 86_400_000), now)
        assertEquals("2026-11-07T10:00:00Z", alarmAt(app, ReminderScheduler.ACTION_FREE_WEEK))
    }

    @Test
    fun `the app's own write after the due time - nothing, a boot re-arm before the end - at now`() {
        val afterDue = weekDue + 3_600_000

        // The app's own write (armOverdue false) arms nothing for a due time that has passed: the Reels banner says it.
        scheduler.armFreeWeek(trial, afterDue, armOverdue = false)
        assertNull(alarm(app, ReminderScheduler.ACTION_FREE_WEEK))
        // Exactly at the due time counts as passed; a moment before arms it.
        scheduler.armFreeWeek(trial, weekDue, armOverdue = false)
        assertNull(alarm(app, ReminderScheduler.ACTION_FREE_WEEK))
        scheduler.armFreeWeek(trial, weekDue - 1, armOverdue = false)
        assertEquals(weekDue, alarm(app, ReminderScheduler.ACTION_FREE_WEEK)?.triggerAtMs)

        // An alarm already armed is neither replaced "at once" nor cancelled by the app's write after.
        scheduler.armFreeWeek(trial, afterDue, armOverdue = false)
        assertEquals(weekDue, alarm(app, ReminderScheduler.ACTION_FREE_WEEK)?.triggerAtMs)

        // A re-arm by the phone (boot, update, clock, zone) with the week still on: at now.
        scheduler.armFreeWeek(trial, afterDue)
        assertEquals(afterDue, alarm(app, ReminderScheduler.ACTION_FREE_WEEK)?.triggerAtMs)
        // The last moment of the week still posts the missed one; the end itself does not.
        scheduler.armFreeWeek(trial, weekEnd - 1)
        assertEquals(weekEnd - 1, alarm(app, ReminderScheduler.ACTION_FREE_WEEK)?.triggerAtMs)
        scheduler.armFreeWeek(trial, weekEnd)
        assertNull("the week is over, a stale mirror notwithstanding", alarm(app, ReminderScheduler.ACTION_FREE_WEEK))
    }
}
