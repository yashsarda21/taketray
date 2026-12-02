import 'package:meta/meta.dart';

/// The free week is exactly 7 x 24 hours from its start (R15-7, D-227).
const Duration freeWeekLength = Duration(days: 7);

/// How long ago TakeTray Dev's "Free week › Ends tomorrow" switch says the
/// week started: 6 days (a day short of [freeWeekLength]), so the week ends
/// 24 hours from now (D-231). Debug
/// use only; it lives here and not beside the switch because the style rules
/// forbid a raw duration under `features/`.
const Duration debugEndsTomorrowAgo = Duration(days: 6);

/// How long ago TakeTray Dev's "Free week › Ended" switch says the week
/// started: 7 days and 1 minute (a minute over [freeWeekLength]), so the
/// week ended a minute ago (D-231).
/// Debug use only (see [debugEndsTomorrowAgo]).
const Duration debugEndedAgo = Duration(days: 7, minutes: 1);

/// The days of the free week: the start, the end, and the local dates the
/// handoff counts ("Day 4 of 7", "Ends tomorrow") (D-227, D-170 decision 1).
///
/// Pure: `now` is always an argument, and the caller passes the effective now
/// (`entitlementOf`'s `seenAt`). The week itself is [freeWeekLength] of
/// elapsed time, so [endsAt] and [isOn] work on instants. The day numbers
/// count **local calendar dates** (R15-7), as the Shooting days do (D-83):
/// they are not 24-hour spans, so a 25-hour or 23-hour day around a clock
/// change is still one day.
@immutable
class FreeWeek {
  const FreeWeek(this.startedAt);

  /// When the week began (a UTC instant).
  final DateTime startedAt;

  /// [startedAt] + [freeWeekLength], a UTC instant.
  DateTime get endsAt => startedAt.toUtc().add(freeWeekLength);

  /// Whether the week is still running at [now]: until the end instant.
  bool isOn(DateTime now) => now.isBefore(endsAt);

  /// "Day n of 7", 1 to 7: the start's local date is day 1 (R15-7). Before
  /// the start it is 1, and after the seventh date it stays 7.
  int dayOf(DateTime now) {
    final day = _dates(startedAt, now) + 1;
    return day < 1 ? 1 : (day > 7 ? 7 : day);
  }

  /// Local dates from [now]'s to [endsAt]'s, never negative: 1 is "ends
  /// tomorrow" and 0 is "ends today" (R15-7), also on the morning of the end
  /// day and after the end.
  int daysLeft(DateTime now) {
    final left = _dates(now, endsAt);
    return left < 0 ? 0 : left;
  }

  /// The Reels banner's window (D-170): the week is on, and it ends today or
  /// tomorrow (local dates). From the local midnight before the end day until
  /// the end instant, never after.
  bool endsSoon(DateTime now) => isOn(now) && daysLeft(now) <= 1;

  @override
  bool operator ==(Object other) =>
      other is FreeWeek && other.startedAt == startedAt;

  @override
  int get hashCode => startedAt.hashCode;

  @override
  String toString() => 'FreeWeek($startedAt)';
}

/// How many local calendar dates lie from [from] to [to] (negative when [to]
/// is earlier). Both are read in the phone's zone; the dates are then
/// compared as UTC midnights, which are always exactly 24 hours apart.
int _dates(DateTime from, DateTime to) {
  final a = from.toLocal();
  final b = to.toLocal();
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
