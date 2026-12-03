package app.taketray.background

import java.time.Duration
import java.time.Instant
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * When the reminders fire (D-105), in the phone's local time. Pure
 * `java.time`: no Android, no clock of its own, so every case (a daylight
 * saving day, another zone, minute 0 and 1439) is a plain JVM test.
 */
object ReminderTimes {
    /** "Still shooting?" comes this many days after Shooting mode went on (Dart's `stillShootingAfter`). */
    const val STILL_AFTER_DAYS = 14

    /** The local hour the 14-day reminder waits for: never in the night. */
    const val STILL_HOUR = 10

    /** The copies reminder comes this many days after the last copies were made (D-124). */
    const val COPIES_AFTER_DAYS = 3

    /** The last minute of a day: the evening time is clamped to 0..[LAST_MINUTE]. */
    const val LAST_MINUTE = 24 * 60 - 1

    /**
     * How long after its evening instant a re-arm still keeps an armed,
     * unhandled evening alarm (a catch-up) instead of moving to the next
     * evening. Long enough for a late inexact delivery (a 23:30 alarm
     * re-armed at 00:05); short enough that a phone booted or an app opened
     * the next morning never rings about the evening before.
     */
    val EVENING_CATCH_UP: Duration = Duration.ofHours(3)

    /**
     * The next instant strictly after [nowMs] when the local time in [zone] is
     * [minutes] past midnight ([minutes] outside 0..[LAST_MINUTE] is clamped).
     * On a day where that time does not exist (the clocks go forward over
     * it) it is the first instant after the gap; on a day where it comes
     * twice (the clocks go back) it is the first time only, so it fires once.
     */
    fun nextEvening(
        nowMs: Long,
        minutes: Int,
        zone: ZoneId,
    ): Long {
        val time = eveningTime(minutes)
        val now = Instant.ofEpochMilli(nowMs)
        var date = now.atZone(zone).toLocalDate()
        while (true) {
            val at = instantAt(date.atTime(time), zone)
            if (at.isAfter(now)) return at.toEpochMilli()
            date = date.plusDays(1)
        }
    }

    /**
     * Today's evening: the instant on [nowMs]'s local date in [zone] when the
     * local time is [minutes] past midnight (clamped, and a gap or overlap
     * as in [nextEvening]). It may be before or after [nowMs].
     */
    fun eveningToday(
        nowMs: Long,
        minutes: Int,
        zone: ZoneId,
    ): Long = eveningDaysBefore(nowMs, 0, minutes, zone)

    /**
     * The evening an alarm armed for [armedForMs] is due for at [nowMs], or
     * null. Today's evening once its time has passed; yesterday's (a late
     * alarm still on its way after midnight) only while today's evening
     * time has not come, so it never takes today's place; nothing older,
     * and nothing armed for another time setting. The receiver names and
     * counts a delivered alarm's evening with this; a re-arm catches one up
     * only within [EVENING_CATCH_UP] of it.
     */
    fun dueEvening(
        armedForMs: Long?,
        nowMs: Long,
        minutes: Int,
        zone: ZoneId,
    ): Long? {
        if (armedForMs == null) return null
        val today = eveningToday(nowMs, minutes, zone)
        if (armedForMs == today) return if (today <= nowMs) today else null
        val yesterday = eveningDaysBefore(nowMs, 1, minutes, zone)
        return if (armedForMs == yesterday && nowMs < today) yesterday else null
    }

    /** The evening [days] local dates before [nowMs]'s. */
    private fun eveningDaysBefore(
        nowMs: Long,
        days: Long,
        minutes: Int,
        zone: ZoneId,
    ): Long {
        val date = Instant.ofEpochMilli(nowMs).atZone(zone).toLocalDate().minusDays(days)
        return instantAt(date.atTime(eveningTime(minutes)), zone).toEpochMilli()
    }

    /**
     * The local date of the instant [nowMs] in [zone] as
     * `LocalDate.toEpochDay()`. The evening reminder's "handled" mark is the
     * `localDay` of the evening the alarm stood for (not of its delivery):
     * the receiver that sets the mark and the arming that reads it both pass
     * that evening's instant, in the same zone.
     */
    fun localDay(
        nowMs: Long,
        zone: ZoneId,
    ): Long = Instant.ofEpochMilli(nowMs).atZone(zone).toLocalDate().toEpochDay()

    /**
     * When "Still shooting?" is due for a session that started at [sinceMs]:
     * the first [STILL_HOUR]:00 local at or after `since` + [STILL_AFTER_DAYS]
     * days (14 × 24 hours, as Dart counts them).
     */
    fun stillDueAt(
        sinceMs: Long,
        zone: ZoneId,
    ): Long {
        val due = Instant.ofEpochMilli(sinceMs).plus(Duration.ofDays(STILL_AFTER_DAYS.toLong()))
        val ten = LocalTime.of(STILL_HOUR, 0)
        val date = due.atZone(zone).toLocalDate()
        val sameDay = instantAt(date.atTime(ten), zone)
        val at = if (sameDay.isBefore(due)) instantAt(date.plusDays(1).atTime(ten), zone) else sameDay
        return at.toEpochMilli()
    }

    /**
     * When the copies reminder is due for copies last made at
     * [lastCopiedAtMs]: [COPIES_AFTER_DAYS] days of 24 hours later, as elapsed
     * time (Dart counts days the same way), not moved to an hour of the
     * day. Saturates at `Long.MAX_VALUE` rather than overflowing.
     */
    fun copiesDueAt(lastCopiedAtMs: Long): Long {
        val after = Duration.ofDays(COPIES_AFTER_DAYS.toLong()).toMillis()
        return if (lastCopiedAtMs > Long.MAX_VALUE - after) Long.MAX_VALUE else lastCopiedAtMs + after
    }

    /** The free week reminder comes at this local hour (Phase 15, D-238): never in the night. */
    const val FREE_WEEK_HOUR = 10

    /**
     * When the free week reminder is due for a week that ends at [endsAtMs]:
     * [FREE_WEEK_HOUR]:00 local on the local date before the end's local date
     * in [zone] (a gap, as in [nextEvening]: the first instant after it). The
     * day before, not 24 hours before: an end at 09:00 is reminded 23 hours
     * ahead, one at 00:30 only 14 and a half, one at 23:30 37 and a half.
     */
    fun freeWeekDueAt(
        endsAtMs: Long,
        zone: ZoneId,
    ): Long {
        val date = Instant.ofEpochMilli(endsAtMs).atZone(zone).toLocalDate().minusDays(1)
        return instantAt(date.atTime(FREE_WEEK_HOUR, 0), zone).toEpochMilli()
    }

    /**
     * Whether [nowMs] falls on a local date before the one [endsAtMs] falls
     * on in [zone]: only then is "ends tomorrow" true.
     */
    fun isBeforeLocalDayOf(
        nowMs: Long,
        endsAtMs: Long,
        zone: ZoneId,
    ): Boolean =
        Instant.ofEpochMilli(nowMs).atZone(zone).toLocalDate() <
            Instant.ofEpochMilli(endsAtMs).atZone(zone).toLocalDate()

    /** The first instant of [nowMs]'s local day in [zone]. */
    fun startOfToday(
        nowMs: Long,
        zone: ZoneId,
    ): Long =
        Instant
            .ofEpochMilli(nowMs)
            .atZone(zone)
            .toLocalDate()
            .atStartOfDay(zone)
            .toInstant()
            .toEpochMilli()

    /** [minutes] past midnight, clamped to 0..[LAST_MINUTE]. */
    private fun eveningTime(minutes: Int): LocalTime {
        val m = minutes.coerceIn(0, LAST_MINUTE)
        return LocalTime.of(m / 60, m % 60)
    }

    /**
     * [local] in [zone]: in a gap, the first instant after it (the
     * transition); in an overlap, the earlier of the two.
     */
    private fun instantAt(
        local: LocalDateTime,
        zone: ZoneId,
    ): Instant {
        val rules = zone.rules
        if (rules.getValidOffsets(local).isEmpty()) return rules.getTransition(local).instant
        return ZonedDateTime.ofLocal(local, zone, null).toInstant()
    }
}
