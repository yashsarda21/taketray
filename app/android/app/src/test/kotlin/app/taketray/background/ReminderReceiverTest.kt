package app.taketray.background

import android.app.Application
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.test.core.app.ApplicationProvider
import app.taketray.MainActivity
import app.taketray.background.ReminderTestSupport.LONDON
import app.taketray.background.ReminderTestSupport.MAIN
import app.taketray.background.ReminderTestSupport.NINE_PM
import app.taketray.background.ReminderTestSupport.action
import app.taketray.background.ReminderTestSupport.alarm
import app.taketray.background.ReminderTestSupport.alarmAt
import app.taketray.background.ReminderTestSupport.fire
import app.taketray.background.ReminderTestSupport.ms
import app.taketray.background.ReminderTestSupport.notification
import app.taketray.background.ReminderTestSupport.text
import app.taketray.background.ReminderTestSupport.title
import java.time.ZoneId
import java.util.concurrent.Executor
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.shadows.ShadowLog

/**
 * The reminders as they fire (D-105): the real receiver, store, alarm and
 * notification managers, and a real SQLite video table for the clips the app
 * has not scanned yet. The clock is 21:00:30 on 5 November in London.
 */
@RunWith(RobolectricTestRunner::class)
class ReminderReceiverTest {
    private val app = ApplicationProvider.getApplicationContext<Application>()
    private val prefs = app.getSharedPreferences(BackgroundStateStore.PREFS_NAME, Context.MODE_PRIVATE)
    private val store = BackgroundStateStore(prefs)
    private val manager = app.getSystemService(NotificationManager::class.java)

    private var now = ms("2026-11-05T21:00:30Z")
    private val since = ms("2026-10-01T09:00:00Z")

    private val on =
        BackgroundState.OFF.copy(
            shootingOn = true,
            sinceMs = since,
            baselines = listOf(BackgroundState.Baseline(MAIN, "v1", 100)),
            watchedFolders = listOf("DCIM/Camera/"),
            eveningEnabled = true,
            eveningMinutes = NINE_PM,
            stillReminderEnabled = true,
        )

    @Before
    fun setUp() {
        prefs.edit().clear().commit()
        shadowOf(manager).setNotificationsEnabled(true)
        SqlVideoProvider.install()
        Receivers.executor = Executor { it.run() }
        Receivers.nowMs = { now }
        Receivers.zone = { LONDON }
        Receivers.counter = { NewClipsCounter(it.contentResolver, { volume -> if (volume == MAIN) "v1" else null }, { true }, { now }) }
    }

    @After
    fun tearDown() = Receivers.reset()

    private fun evening() = ReminderReceiver().onReceive(app, Intent(app, ReminderReceiver::class.java).setAction(ReminderScheduler.ACTION_EVENING))

    private fun still(sinceMs: Long) =
        ReminderReceiver().onReceive(
            app,
            Intent(app, ReminderReceiver::class.java).setAction(ReminderScheduler.ACTION_STILL).putExtra(ReminderScheduler.EXTRA_SINCE_MS, sinceMs),
        )

    private fun eveningTitle() = notification(app, Notifier.EVENING)?.title()

    @Test
    fun `evening counts only today's waiting clips`() {
        // Scanned and waiting (Dart's list): one from last night, two from today.
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-04T23:59:59.999Z"), ms("2026-11-05T00:00:00Z"), ms("2026-11-05T09:00:00Z"))))
        // Not scanned yet: today (DATE_TAKEN), today (no DATE_TAKEN: DATE_ADDED), yesterday, and one the app has (below the baseline).
        SqlVideoProvider.add(id = 1, generation = 101, taken = ms("2026-11-05T10:00:00Z"))
        SqlVideoProvider.add(id = 2, generation = 102, taken = null, added = ms("2026-11-05T11:00:00Z") / 1000)
        SqlVideoProvider.add(id = 3, generation = 103, taken = ms("2026-11-04T18:00:00Z"))
        SqlVideoProvider.add(id = 4, generation = 99, taken = ms("2026-11-05T08:00:00Z"))
        evening()
        assertEquals("You shot 4 clips today. Tag them?", eveningTitle())
    }

    @Test
    fun `evening with none today posts nothing`() {
        // Older clips wait, but none was shot today: quiet.
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-01T10:00:00Z"), ms("2026-11-04T23:59:59Z"))))
        SqlVideoProvider.add(id = 1, generation = 101, taken = ms("2026-11-04T20:00:00Z"))
        evening()
        assertNull(notification(app, Notifier.EVENING))
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `a failing reminder never reaches Android and only its class is logged`() {
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        // Building the work fails inside the receiver's background block.
        Receivers.zone = { throw IllegalStateException("zone-secret") }
        for (run in listOf({ evening() }, { still(since) })) {
            ShadowLog.clear()
            run()
            val logs = ShadowLog.getLogsForTag(LOG_TAG)
            assertEquals(listOf("reminder failed: IllegalStateException"), logs.map { it.msg })
            assertEquals(Log.WARN, logs.single().type)
            // D-10: no message, no stack trace.
            assertTrue(ShadowLog.getLogs().none { "zone-secret" in it.msg || it.throwable != null })
        }
        assertNull(notification(app, Notifier.EVENING))
    }

    @Test
    fun `evening re-arms before posting`() {
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        val failing =
            object : Notifier(app) {
                override fun showEvening(count: Int): Boolean = throw IllegalStateException("post failed")
            }
        val reminders = Reminders(store, ReminderScheduler(app, LONDON), Receivers.counter(app), failing, now, LONDON)
        try {
            reminders.evening()
            fail("the post throws")
        } catch (e: IllegalStateException) {
            assertEquals("post failed", e.message)
        }
        // Tomorrow's evening was armed before the post failed.
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `evening posts the copy and opens To tag`() {
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        // Armed by the scheduler and fired as Android would.
        ReminderScheduler(app, LONDON).armEvening(store.state(), ms("2026-11-05T20:00:00Z"))
        fire(app, ReminderScheduler.ACTION_EVENING)
        val n = notification(app, Notifier.EVENING) ?: throw AssertionError("no evening reminder")
        assertEquals("You shot 1 clip today. Tag it?", n.title())
        assertEquals("Takes a few minutes, one tap per clip.", n.text())
        assertEquals(Notifier.CHANNEL_REMINDERS, n.channelId)
        assertEquals(NotificationManager.IMPORTANCE_DEFAULT, manager.getNotificationChannel(n.channelId).importance)
        assertTrue("auto-cancel", n.flags and android.app.Notification.FLAG_AUTO_CANCEL != 0)
        assertEquals(listOf("Tag now"), n.actions.map { it.title.toString() })
        val body = shadowOf(n.contentIntent)
        val tagNow = shadowOf(n.action("Tag now").actionIntent)
        for (pending in listOf(body, tagNow)) {
            assertTrue(pending.isActivity)
            assertTrue(pending.isImmutable)
            assertTrue(pending.flags and PendingIntent.FLAG_UPDATE_CURRENT != 0)
            val intent = Intent(pending.savedIntent)
            assertEquals(ComponentName(app, MainActivity::class.java), intent.component)
            assertEquals(LaunchMsg(LaunchActionMsg.TO_TAG), LaunchActions.read(intent))
        }
        assertEquals(setOf(Notifier.REQUEST_EVENING_BODY, Notifier.REQUEST_EVENING_TAG_NOW), setOf(body.requestCode, tagNow.requestCode))
        // Re-armed for tomorrow.
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // More than one: the plural.
        store.write(store.state().copy(waitingShotMs = listOf(ms("2026-11-06T09:00:00Z"), ms("2026-11-06T10:00:00Z"))))
        now = ms("2026-11-06T21:00:10Z")
        evening()
        assertEquals("You shot 2 clips today. Tag them?", eveningTitle())
    }

    @Test
    fun `evening posts at most once a local day`() {
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        evening()
        assertNotNull(notification(app, Notifier.EVENING))
        manager.cancel(Notifier.EVENING) // swiped away

        // The clock is set back to 20:59 and the alarm fires again at 21:00.
        now = ms("2026-11-05T21:00:05Z")
        evening()
        assertNull("one evening reminder a day", notification(app, Notifier.EVENING))

        // The next day it posts again.
        store.write(store.state().copy(waitingShotMs = listOf(ms("2026-11-06T09:00:00Z"))))
        now = ms("2026-11-06T21:00:30Z")
        evening()
        assertEquals("You shot 1 clip today. Tag it?", eveningTitle())
    }

    @Test
    fun `a re-arm after the time passed and before it fired still fires today`() {
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        ReminderScheduler(app, LONDON).armEvening(store.state(), ms("2026-11-05T12:00:00Z"))
        assertEquals("2026-11-05T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))

        // 21:00 has passed and Android has not delivered the inexact alarm
        // yet. The app opens at 21:01 and writes the state, which re-arms.
        now = ms("2026-11-05T21:01:00Z")
        Arming.background(nowMs = { now }, zone = { LONDON }).apply(app, store.state())
        assertEquals("today's, at once", "2026-11-05T21:01:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // A clock correction re-arms the same way.
        BootReceiver().onReceive(app, Intent(Intent.ACTION_TIME_CHANGED))
        assertEquals("2026-11-05T21:01:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))

        fire(app, ReminderScheduler.ACTION_EVENING)
        assertEquals("You shot 1 clip today. Tag it?", eveningTitle())
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `turning the reminder on after the time passed waits for tomorrow`() {
        val arming = Arming.background(nowMs = { now }, zone = { LONDON })
        val clipsToday = on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z")))
        // On at noon (armed for 21:00), off at 20:00, on again at 21:30.
        now = ms("2026-11-05T12:00:00Z")
        arming.apply(app, clipsToday)
        assertEquals("2026-11-05T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        now = ms("2026-11-05T20:00:00Z")
        arming.apply(app, clipsToday.copy(eveningEnabled = false))
        assertNull(alarm(app, ReminderScheduler.ACTION_EVENING))
        now = ms("2026-11-05T21:30:00Z")
        arming.apply(app, clipsToday)
        // Nothing was armed for tonight when it was switched on: no reminder at once.
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `the first state write after the time passed with nothing armed waits for tomorrow`() {
        // A fresh install (or the first write since the reminder existed), opened at 21:30.
        val clipsToday = on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z")))
        store.write(clipsToday)
        now = ms("2026-11-05T21:30:00Z")
        Arming.background(nowMs = { now }, zone = { LONDON }).apply(app, clipsToday)
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // A reboot at 22:00 with nothing armed for tonight: the same.
        now = ms("2026-11-05T22:00:00Z")
        BootReceiver().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        assertNull(notification(app, Notifier.EVENING))
    }

    @Test
    fun `a later evening time set after the old one passed fires at the new time`() {
        val arming = Arming.background(nowMs = { now }, zone = { LONDON })
        val clipsToday = on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z")))
        now = ms("2026-11-05T12:00:00Z")
        arming.apply(app, clipsToday)
        // 21:00 passed, its alarm not delivered yet; the time is moved to 22:00 at 21:30.
        now = ms("2026-11-05T21:30:00Z")
        arming.apply(app, clipsToday.copy(eveningMinutes = 22 * 60))
        assertEquals("2026-11-05T22:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `a clock set back and forward after today ran arms tomorrow`() {
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        evening()
        assertNotNull(notification(app, Notifier.EVENING))
        // Set back to 20:59: 21:00 is ahead again, so it is armed for tonight.
        now = ms("2026-11-05T20:59:00Z")
        BootReceiver().onReceive(app, Intent(Intent.ACTION_TIME_CHANGED))
        assertEquals("2026-11-05T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // Forward to 21:30: armed for tonight, but tonight has run. Tomorrow's, not a catch-up.
        now = ms("2026-11-05T21:30:00Z")
        BootReceiver().onReceive(app, Intent(Intent.ACTION_TIME_CHANGED))
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `an evening alarm delivered after midnight counts its own day and tomorrow still fires`() {
        val late = on.copy(eveningMinutes = 23 * 60 + 30, waitingShotMs = listOf(ms("2026-11-05T10:00:00Z")))
        store.write(late)
        ReminderScheduler(app, LONDON).armEvening(late, ms("2026-11-05T12:00:00Z"))
        assertEquals("2026-11-05T23:30:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))

        // Android delivers the 5th's alarm at 00:15 on the 6th: it is the 5th's evening.
        now = ms("2026-11-06T00:15:00Z")
        fire(app, ReminderScheduler.ACTION_EVENING)
        assertEquals("You shot 1 clip today. Tag it?", eveningTitle())
        assertEquals(ReminderTimes.localDay(ms("2026-11-05T12:00:00Z"), LONDON), store.eveningHandledDay())
        assertEquals("2026-11-06T23:30:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        manager.cancel(Notifier.EVENING)

        // The 6th's own evening still runs, counting the 6th.
        store.write(late.copy(waitingShotMs = listOf(ms("2026-11-05T10:00:00Z"), ms("2026-11-06T12:00:00Z"), ms("2026-11-06T13:00:00Z"))))
        now = ms("2026-11-06T23:30:20Z")
        fire(app, ReminderScheduler.ACTION_EVENING)
        assertEquals("You shot 2 clips today. Tag them?", eveningTitle())
        assertEquals("2026-11-07T23:30:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `a re-arm just after midnight keeps last night's pending alarm`() {
        val arming = Arming.background(nowMs = { now }, zone = { LONDON })
        val late = on.copy(eveningMinutes = 23 * 60 + 30, waitingShotMs = listOf(ms("2026-11-05T10:00:00Z")))
        store.write(late)
        now = ms("2026-11-05T12:00:00Z")
        arming.apply(app, late)
        // 23:30 passed, not delivered yet; the app opens at 00:05 and a clock correction follows.
        now = ms("2026-11-06T00:05:00Z")
        arming.apply(app, late)
        assertEquals("2026-11-06T00:05:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        now = ms("2026-11-06T00:06:00Z")
        BootReceiver().onReceive(app, Intent(Intent.ACTION_TIME_CHANGED))
        assertEquals("2026-11-06T00:06:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        fire(app, ReminderScheduler.ACTION_EVENING)
        assertEquals("You shot 1 clip today. Tag it?", eveningTitle())
        assertEquals("2026-11-06T23:30:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // Handled: a later re-arm that night keeps tomorrow's.
        now = ms("2026-11-06T00:30:00Z")
        arming.apply(app, late)
        assertEquals("2026-11-06T23:30:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `a boot the next morning does not post yesterday's evening`() {
        val arming = Arming.background(nowMs = { now }, zone = { LONDON })
        val clipsToday = on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z")))
        store.write(clipsToday)
        now = ms("2026-11-05T12:00:00Z")
        arming.apply(app, clipsToday)
        assertEquals("2026-11-05T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // The battery died at 20:00; the phone boots at 08:00 on the 6th.
        now = ms("2026-11-06T08:00:00Z")
        BootReceiver().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // Nor the first app open that morning (after a force-stop, say).
        arming.apply(app, clipsToday)
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // Nothing fires by itself under Robolectric, so the assertNull below holds trivially.
        // What guards "not at once" is the alarm: tomorrow's evening, well after now.
        val armed = alarm(app, ReminderScheduler.ACTION_EVENING) ?: throw AssertionError("no evening alarm")
        assertTrue("not due at once", armed.triggerAtMs - now > 12 * 60 * 60 * 1000L)
        assertNull(notification(app, Notifier.EVENING))
    }

    @Test
    fun `a re-arm 3 hours after the evening still catches up, 3 hours and 1 minute later does not`() {
        val arming = Arming.background(nowMs = { now }, zone = { LONDON })
        val clipsToday = on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z")))
        store.write(clipsToday)
        now = ms("2026-11-05T12:00:00Z")
        arming.apply(app, clipsToday)
        // 21:00 not delivered yet. At 00:00, exactly 3 hours after it: still caught up.
        now = ms("2026-11-06T00:00:00Z")
        arming.apply(app, clipsToday)
        assertEquals("2026-11-06T00:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // At 00:01, 3 hours and 1 minute after it: the 6th's evening instead.
        now = ms("2026-11-06T00:01:00Z")
        arming.apply(app, clipsToday)
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `an evening armed two nights ago never fires`() {
        val arming = Arming.background(nowMs = { now }, zone = { LONDON })
        val late = on.copy(eveningMinutes = 23 * 60 + 30, waitingShotMs = listOf(ms("2026-11-04T10:00:00Z")))
        store.write(late)
        now = ms("2026-11-04T12:00:00Z")
        arming.apply(app, late)
        // The phone was off from the 4th's evening to just after midnight on the 6th.
        now = ms("2026-11-06T00:05:00Z")
        arming.apply(app, late)
        assertEquals("2026-11-06T23:30:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `a re-arm after today fired arms tomorrow`() {
        // A quiet evening: nothing shot today, so nothing is posted, but today is handled.
        store.write(on)
        evening()
        assertNull(notification(app, Notifier.EVENING))
        assertEquals(ReminderTimes.localDay(now, LONDON), store.eveningHandledDay())

        // The app opens at 21:05: tomorrow's, not a second run tonight.
        now = ms("2026-11-05T21:05:00Z")
        Arming.background(nowMs = { now }, zone = { LONDON }).apply(app, store.state())
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        BootReceiver().onReceive(app, Intent(Intent.ACTION_TIME_CHANGED))
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))

        // In India at 16:00 UTC it is 21:30 on the same local date: handled, so tomorrow's 21:00 IST.
        val kolkata = java.time.ZoneId.of("Asia/Kolkata")
        now = ms("2026-11-05T16:00:00Z")
        Arming.background(nowMs = { now }, zone = { kolkata }).apply(app, store.state())
        assertEquals("2026-11-06T15:30:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `evening disabled posts nothing and arms nothing`() {
        store.write(on.copy(eveningEnabled = false, waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        evening()
        assertNull(notification(app, Notifier.EVENING))
        assertNull(alarm(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `evening not allowed posts nothing and does not throw`() {
        shadowOf(manager).setNotificationsEnabled(false)
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        evening()
        assertEquals(0, shadowOf(manager).size())
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `a failed count posts nothing and still re-arms`() {
        // "You shot 1 clip today" would be wrong if MediaStore could not say how many more there are.
        store.write(on.copy(waitingShotMs = listOf(ms("2026-11-05T09:00:00Z"))))
        SqlVideoProvider.noCursor = true
        evening()
        assertNull(notification(app, Notifier.EVENING))
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
    }

    @Test
    fun `still posts the copy with Turn off and Keep on`() {
        store.write(on)
        // The session is older than 14 days: the alarm is due at once.
        ReminderScheduler(app, LONDON).armStill(store.state(), now)
        fire(app, ReminderScheduler.ACTION_STILL)
        val n = notification(app, Notifier.STILL_SHOOTING) ?: throw AssertionError("no Still shooting?")
        assertEquals("Still shooting?", n.title())
        assertEquals("Shooting mode has been on for 14 days. Turn it off?", n.text())
        assertEquals(Notifier.CHANNEL_REMINDERS, n.channelId)
        assertEquals(listOf("Turn off", "Keep on"), n.actions.map { it.title.toString() })
        // The body opens Reels, where the app asks again.
        val body = shadowOf(n.contentIntent)
        assertTrue(body.isActivity)
        assertTrue(body.isImmutable)
        assertEquals(LaunchMsg(LaunchActionMsg.REELS), LaunchActions.read(Intent(body.savedIntent)))
        // The buttons are broadcasts to the shade receiver that name the session.
        val turnOff = shadowOf(n.action("Turn off").actionIntent)
        val keepOn = shadowOf(n.action("Keep on").actionIntent)
        for ((pending, action) in listOf(turnOff to ShadeActionReceiver.ACTION_TURN_OFF, keepOn to ShadeActionReceiver.ACTION_KEEP_ON)) {
            assertTrue(pending.isBroadcast)
            assertTrue(pending.isImmutable)
            assertEquals(ComponentName(app, ShadeActionReceiver::class.java), pending.savedIntent.component)
            assertEquals(action, pending.savedIntent.action)
            assertEquals(since, pending.savedIntent.getLongExtra(ReminderScheduler.EXTRA_SINCE_MS, 0))
        }
        assertEquals(
            setOf(Notifier.REQUEST_STILL_BODY, Notifier.REQUEST_STILL_TURN_OFF, Notifier.REQUEST_STILL_KEEP_ON),
            setOf(body.requestCode, turnOff.requestCode, keepOn.requestCode),
        )
        assertEquals(since, store.stillPostedSince())
    }

    @Test
    fun `still for an older session posts nothing`() {
        val newer = ms("2026-10-20T09:00:00Z")
        store.write(on.copy(sinceMs = newer))
        still(since)
        assertNull(notification(app, Notifier.STILL_SHOOTING))
        assertNull(store.stillPostedSince())
        // Its own session does post.
        still(newer)
        assertNotNull(notification(app, Notifier.STILL_SHOOTING))
    }

    @Test
    fun `still answered posts nothing`() {
        store.write(on.copy(stillAnswered = true))
        still(since)
        assertNull(notification(app, Notifier.STILL_SHOOTING))
    }

    @Test
    fun `still while off or with the reminder off posts nothing`() {
        store.write(on.copy(shootingOn = false, sinceMs = null))
        still(since)
        store.write(on.copy(stillReminderEnabled = false))
        still(since)
        assertNull(notification(app, Notifier.STILL_SHOOTING))
        // An alarm without its session posts nothing either.
        store.write(on)
        ReminderReceiver().onReceive(app, Intent(app, ReminderReceiver::class.java).setAction(ReminderScheduler.ACTION_STILL))
        assertNull(notification(app, Notifier.STILL_SHOOTING))
    }

    @Test
    fun `still posts once per session, even after a reboot`() {
        store.write(on)
        still(since)
        assertNotNull(notification(app, Notifier.STILL_SHOOTING))
        manager.cancel(Notifier.STILL_SHOOTING) // swiped away

        // A reboot re-arms everything: no second Still shooting? for this session.
        BootReceiver().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertNull(alarm(app, ReminderScheduler.ACTION_STILL))
        // Nothing was armed for tonight in this test: tomorrow's.
        assertEquals("2026-11-06T21:00:00Z", alarmAt(app, ReminderScheduler.ACTION_EVENING))
        // Even if an old alarm fires.
        still(since)
        assertNull(notification(app, Notifier.STILL_SHOOTING))

        // A new session has its own.
        val next = ms("2026-11-05T08:00:00Z")
        store.write(on.copy(sinceMs = next))
        BootReceiver().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals("2026-11-19T10:00:00Z", alarmAt(app, ReminderScheduler.ACTION_STILL))
        assertFalse(store.stillPostedSince() == next)
    }

    // ---- The day before the free week ends (Phase 15, D-238) ----

    private val weekEnd = ms("2026-11-07T15:00:00Z")
    private val trial = BackgroundState.OFF.copy(freeWeekEndsAtMs = weekEnd)

    private fun freeWeekAlarm(endsAtMs: Long?) =
        ReminderReceiver().onReceive(
            app,
            ReminderScheduler.freeWeekIntent(app, endsAtMs),
        )

    @Test
    fun `the alarm posts once, marking first - a second delivery posts nothing`() {
        store.write(trial)
        ReminderScheduler(app, LONDON).armFreeWeek(store.state(), ms("2026-11-05T12:00:00Z"))
        now = ms("2026-11-06T10:00:30Z")
        fire(app, ReminderScheduler.ACTION_FREE_WEEK)
        val n = notification(app, Notifier.FREE_WEEK) ?: throw AssertionError("no free week reminder")
        assertEquals("Your free week ends tomorrow", n.title())
        assertEquals(Notifier.CHANNEL_REMINDERS, n.channelId)
        assertEquals(weekEnd, store.freeWeekPostedFor())
        manager.cancel(Notifier.FREE_WEEK) // swiped away

        // The alarm again (a late duplicate, a clock set back): once only.
        freeWeekAlarm(weekEnd)
        assertNull(notification(app, Notifier.FREE_WEEK))

        // Marked before the post: a post that throws still counts, so the next delivery stays quiet.
        store.write(trial)
        store.setFreeWeekPostedFor(null)
        val failing =
            object : Notifier(app) {
                override fun showFreeWeek(timeoutMs: Long): Boolean = throw IllegalStateException("post failed")
            }
        val reminders = Reminders(store, ReminderScheduler(app, LONDON), Receivers.counter(app), failing, now, LONDON)
        try {
            reminders.freeWeek(weekEnd)
            fail("the post throws")
        } catch (e: IllegalStateException) {
            assertEquals("post failed", e.message)
        }
        assertEquals(weekEnd, store.freeWeekPostedFor())
        freeWeekAlarm(weekEnd)
        assertNull(notification(app, Notifier.FREE_WEEK))
    }

    @Test
    fun `after the end, or with the mirror naming another end or none - nothing`() {
        now = ms("2026-11-06T10:00:30Z")
        // The mirror names another week.
        store.write(trial)
        freeWeekAlarm(weekEnd + 86_400_000)
        assertNull(notification(app, Notifier.FREE_WEEK))
        // The mirror names none (a plan, a pending payment, the week over).
        store.write(BackgroundState.OFF)
        freeWeekAlarm(weekEnd)
        assertNull(notification(app, Notifier.FREE_WEEK))
        // An alarm that names no week.
        store.write(trial)
        ReminderReceiver().onReceive(app, Intent(app, ReminderReceiver::class.java).setAction(ReminderScheduler.ACTION_FREE_WEEK))
        assertNull(notification(app, Notifier.FREE_WEEK))
        // After the end, and exactly at it.
        for (late in listOf(weekEnd, weekEnd + 1, weekEnd + 3_600_000)) {
            now = late
            freeWeekAlarm(weekEnd)
            assertNull(notification(app, Notifier.FREE_WEEK))
        }
        assertNull("nothing was marked", store.freeWeekPostedFor())

        // The same alarm, in time (the day before, to the last second), posts.
        now = ms("2026-11-06T23:59:59Z")
        freeWeekAlarm(weekEnd)
        assertNotNull(notification(app, Notifier.FREE_WEEK))
    }

    @Test
    fun `on the last day itself it never says tomorrow - handled, nothing posted (D-241)`() {
        store.write(trial)
        // A phone that was off through 10:00 and wakes after midnight, in London.
        for (late in listOf(ms("2026-11-07T00:00:00Z"), ms("2026-11-07T00:30:00Z"), weekEnd - 1)) {
            store.setFreeWeekPostedFor(null)
            now = late
            freeWeekAlarm(weekEnd)
            assertNull(notification(app, Notifier.FREE_WEEK))
            assertEquals("handled, so no later arming asks again", weekEnd, store.freeWeekPostedFor())
        }
        // The day is the local one: 19:00Z on the 6th is already the 7th in Kolkata, not in London.
        Receivers.zone = { ZoneId.of("Asia/Kolkata") }
        store.setFreeWeekPostedFor(null)
        now = ms("2026-11-06T19:00:00Z")
        freeWeekAlarm(weekEnd)
        assertNull(notification(app, Notifier.FREE_WEEK))
        assertEquals(weekEnd, store.freeWeekPostedFor())
        Receivers.zone = { LONDON }
        store.setFreeWeekPostedFor(null)
        freeWeekAlarm(weekEnd)
        assertNotNull(notification(app, Notifier.FREE_WEEK))
    }

    @Test
    fun `a boot on the last day arms an alarm that then posts nothing`() {
        store.write(trial)
        now = ms("2026-11-07T08:00:00Z")
        BootReceiver().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        fire(app, ReminderScheduler.ACTION_FREE_WEEK)
        assertNull(notification(app, Notifier.FREE_WEEK))
        assertEquals(weekEnd, store.freeWeekPostedFor())
    }

    @Test
    fun `the reminder leaves the shade when the week ends (D-241)`() {
        store.write(trial)
        now = ms("2026-11-06T10:00:30Z")
        freeWeekAlarm(weekEnd)
        val n = notification(app, Notifier.FREE_WEEK) ?: throw AssertionError("no free week reminder")
        assertEquals(weekEnd - now, n.timeoutAfter)
        // Late the same day: the timeout is what is left, never more.
        manager.cancel(Notifier.FREE_WEEK)
        store.setFreeWeekPostedFor(null)
        now = ms("2026-11-06T23:00:00Z")
        freeWeekAlarm(weekEnd)
        assertEquals(weekEnd - now, notification(app, Notifier.FREE_WEEK)!!.timeoutAfter)
    }

    @Test
    fun `without notification permission it is marked and posts nothing`() {
        shadowOf(manager).setNotificationsEnabled(false)
        store.write(trial)
        now = ms("2026-11-06T10:00:30Z")
        freeWeekAlarm(weekEnd)
        assertNull(notification(app, Notifier.FREE_WEEK))
        assertEquals("once per week end, even when it could not post", weekEnd, store.freeWeekPostedFor())
    }
}
