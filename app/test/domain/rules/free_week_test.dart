import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/rules/free_week.dart';

/// True when the test runs in Europe/London (`TZ=Europe/London`): its
/// clocks go back on 2026-10-25 and forward on 2027-03-28, both at 01:00 UTC.
bool get _inLondon {
  const hour = Duration(hours: 1);
  return DateTime(2026, 10, 24, 12).timeZoneOffset == hour &&
      DateTime(2026, 10, 26, 12).timeZoneOffset == Duration.zero &&
      DateTime(2027, 3, 27, 12).timeZoneOffset == Duration.zero &&
      DateTime(2027, 3, 29, 12).timeZoneOffset == hour;
}

/// tool/check runs this file a second time with `TZ=Europe/London` and
/// `--run-skipped` (the DST_TESTS list); there the local days around a clock
/// change are 23 or 25 hours long, which a day count built on 24-hour
/// spans gets wrong (D-227).
final Object _londonOnly = _inLondon
    ? false
    : 'needs TZ=Europe/London; tool/check runs it so';

/// The week of the prototype: it starts at noon on Fri 9 Oct 2026 and ends at
/// noon on Fri 16 Oct, in whatever zone the test runs (local wall clocks).
FreeWeek get _octWeek => FreeWeek(DateTime(2026, 10, 9, 12).toUtc());

void main() {
  test('the week is 7 days long', () {
    expect(freeWeekLength, const Duration(days: 7));
  });

  test(
    'endsAt is exactly 7 x 24 h after the start, also across a DST change',
    () {
      // Thu 22 Oct 2026 12:00 UTC to Thu 29 Oct 12:00 UTC: London's clocks go
      // back in between, so the week is 7 x 24 h but 7 days and one hour of
      // London wall clock.
      final start = DateTime.utc(2026, 10, 22, 12);
      final week = FreeWeek(start);
      expect(week.endsAt, DateTime.utc(2026, 10, 29, 12));
      expect(week.endsAt.difference(start), const Duration(hours: 168));
      expect(week.endsAt.isUtc, isTrue);
    },
  );

  test('isOn: true up to the end instant, false from it', () {
    final week = _octWeek;
    expect(week.isOn(week.startedAt), isTrue);
    expect(
      week.isOn(week.endsAt.subtract(const Duration(microseconds: 1))),
      isTrue,
    );
    expect(week.isOn(week.endsAt), isFalse);
    expect(week.isOn(week.endsAt.add(const Duration(days: 30))), isFalse);
  });

  test('dayOf: day 1 on the start date, 4 three local dates later, '
      '7 on the last, 7 after the end', () {
    final week = _octWeek;
    expect(week.dayOf(DateTime(2026, 10, 9, 12)), 1);
    expect(week.dayOf(DateTime(2026, 10, 9, 23, 59)), 1);
    expect(week.dayOf(DateTime(2026, 10, 10)), 2);
    expect(week.dayOf(DateTime(2026, 10, 12, 9)), 4);
    expect(week.dayOf(DateTime(2026, 10, 15, 23)), 7);
    // The 16th is the 8th local date: clamped to 7, also before the end.
    expect(week.dayOf(DateTime(2026, 10, 16, 11, 59)), 7);
    expect(week.dayOf(DateTime(2026, 10, 16, 12)), 7);
    expect(week.dayOf(DateTime(2026, 11, 20)), 7);
  });

  test('dayOf never goes below 1, also before the start', () {
    expect(_octWeek.dayOf(DateTime(2026, 10)), 1);
  });

  test('daysLeft: Mon 12 Oct of a week ending Fri 16 Oct is 4; Thu is 1; '
      'Fri before the end is 0; after the end 0', () {
    final week = _octWeek;
    expect(week.daysLeft(DateTime(2026, 10, 12, 9)), 4);
    expect(week.daysLeft(DateTime(2026, 10, 15, 9)), 1);
    expect(week.daysLeft(DateTime(2026, 10, 15, 23, 59)), 1);
    expect(week.daysLeft(DateTime(2026, 10, 16, 8)), 0);
    expect(week.daysLeft(DateTime(2026, 10, 16, 11, 59)), 0);
    expect(week.daysLeft(DateTime(2026, 10, 16, 12)), 0);
    expect(week.daysLeft(DateTime(2026, 10, 17)), 0);
    expect(week.daysLeft(DateTime(2027)), 0);
  });

  test(
    'daysLeft counts local dates, not 24-hour spans (Fri 08:00 is 0, not 1)',
    () {
      // 28 hours before the end is still the day before the end's date; 4 h
      // before it, on the same date, is 0 whatever the hours say.
      final week = _octWeek;
      expect(week.endsAt.difference(DateTime(2026, 10, 16, 8)).inHours, 4);
      expect(week.daysLeft(DateTime(2026, 10, 16, 8)), 0);
      expect(week.daysLeft(DateTime(2026, 10, 15, 8)), 1);
    },
  );

  test('a start at 23:30 local: day 2 begins at the next local midnight', () {
    final start = DateTime(2026, 10, 9, 23, 30).toUtc();
    final week = FreeWeek(start);
    expect(week.dayOf(DateTime(2026, 10, 9, 23, 31)), 1);
    expect(week.dayOf(DateTime(2026, 10, 9, 23, 59, 59)), 1);
    expect(week.dayOf(DateTime(2026, 10, 10)), 2);
    // Half an hour after the start, already day 2.
    expect(week.dayOf(start.add(const Duration(minutes: 30))), 2);
    // The end is 23:30 on the 16th: still 0 days left on the 16th.
    expect(week.daysLeft(DateTime(2026, 10, 16, 1)), 0);
    expect(week.daysLeft(DateTime(2026, 10, 15, 23, 59)), 1);
  });

  test('endsSoon from the local day before the end until the end '
      'instant, never after', () {
    final week = _octWeek;
    // 3 days left (Tue 13), 2 days left (Wed 14): no banner yet.
    expect(week.endsSoon(DateTime(2026, 10, 13, 9)), isFalse);
    expect(week.endsSoon(DateTime(2026, 10, 14, 23, 59)), isFalse);
    // 1 day left (Thu 15): from its local midnight.
    expect(week.endsSoon(DateTime(2026, 10, 15)), isTrue);
    expect(week.endsSoon(DateTime(2026, 10, 15, 23, 59)), isTrue);
    // 0 days left, the end's own date, until the end instant.
    expect(week.endsSoon(DateTime(2026, 10, 16, 8)), isTrue);
    expect(
      week.endsSoon(week.endsAt.subtract(const Duration(microseconds: 1))),
      isTrue,
    );
    // From the end instant: never.
    expect(week.endsSoon(week.endsAt), isFalse);
    expect(week.endsSoon(DateTime(2026, 10, 17)), isFalse);
    expect(week.endsSoon(DateTime(2027)), isFalse);
  });

  group('across London daylight saving', () {
    test('the zone is Europe/London', () {
      expect(_inLondon, isTrue, reason: 'run with TZ=Europe/London');
    }, skip: _londonOnly);

    test('dayOf across the 25-hour day of 25 Oct 2026 (clocks go back)', () {
      // 12:00 UTC on 24 Oct is 13:00 BST: day 1 is the 24th.
      final week = FreeWeek(DateTime.utc(2026, 10, 24, 12));
      expect(week.dayOf(DateTime.utc(2026, 10, 24, 22, 59)), 1); // 23:59 BST
      expect(week.dayOf(DateTime.utc(2026, 10, 24, 23)), 2); // 00:00 BST 25th
      // 00:30 UTC is 01:30 BST, the first 01:30 of the 25-hour day.
      expect(week.dayOf(DateTime.utc(2026, 10, 25, 0, 30)), 2);
      // 23:30 UTC is 23:30 GMT, still the 25th, 24 h after midnight BST.
      expect(week.dayOf(DateTime.utc(2026, 10, 25, 23, 30)), 2);
      expect(week.dayOf(DateTime.utc(2026, 10, 26)), 3); // 00:00 GMT 26th
      // 7 x 24 h later is 12:00 GMT on the 31st: the 8th local date.
      expect(week.endsAt, DateTime.utc(2026, 10, 31, 12));
      expect(week.dayOf(DateTime.utc(2026, 10, 30, 23, 59)), 7);
    }, skip: _londonOnly);

    test('dayOf across the 23-hour day of 28 Mar 2027 (clocks go forward)', () {
      final week = FreeWeek(DateTime.utc(2027, 3, 24, 12)); // the 24th, GMT
      expect(week.dayOf(DateTime.utc(2027, 3, 27, 23, 59)), 4);
      expect(week.dayOf(DateTime.utc(2027, 3, 28)), 5); // 00:00 GMT
      expect(week.dayOf(DateTime.utc(2027, 3, 28, 22, 59)), 5); // 23:59 GMT
      expect(week.dayOf(DateTime.utc(2027, 3, 28, 23)), 6); // 00:00 BST 29th
    }, skip: _londonOnly);

    test('daysLeft and endsSoon across the 25-hour day', () {
      // Starts 18 Oct 12:00 UTC (13:00 BST); ends 25 Oct 12:00 UTC (12:00 GMT).
      final week = FreeWeek(DateTime.utc(2026, 10, 18, 12));
      expect(
        week.daysLeft(DateTime.utc(2026, 10, 23, 22, 59)),
        2,
      ); // 23:59 BST 23rd
      expect(
        week.daysLeft(DateTime.utc(2026, 10, 23, 23)),
        1,
      ); // 00:00 BST 24th
      expect(
        week.daysLeft(DateTime.utc(2026, 10, 24, 22, 59)),
        1,
      ); // 23:59 BST 24th
      expect(
        week.daysLeft(DateTime.utc(2026, 10, 24, 23)),
        0,
      ); // 00:00 BST 25th
      expect(week.daysLeft(DateTime.utc(2026, 10, 25, 11)), 0); // 11:00 GMT
      expect(week.endsSoon(DateTime.utc(2026, 10, 23, 22, 59)), isFalse);
      expect(week.endsSoon(DateTime.utc(2026, 10, 23, 23)), isTrue);
      expect(week.endsSoon(DateTime.utc(2026, 10, 25, 11, 59)), isTrue);
      expect(week.endsSoon(DateTime.utc(2026, 10, 25, 12)), isFalse);
    }, skip: _londonOnly);

    test('daysLeft and endsSoon across the 23-hour day', () {
      // Starts 24 Mar 2027 12:00 UTC; ends 31 Mar 12:00 UTC (13:00 BST).
      final week = FreeWeek(DateTime.utc(2027, 3, 24, 12));
      expect(
        week.daysLeft(DateTime.utc(2027, 3, 28, 22, 59)),
        3,
      ); // 22:59 GMT 28th
      expect(week.daysLeft(DateTime.utc(2027, 3, 28, 23)), 2); // 00:00 BST 29th
      expect(week.endsSoon(DateTime.utc(2027, 3, 29, 22, 59)), isFalse); // 29th
      expect(
        week.endsSoon(DateTime.utc(2027, 3, 29, 23)),
        isTrue,
      ); // 00:00 BST 30th
      expect(week.daysLeft(DateTime.utc(2027, 3, 30, 23)), 0); // 00:00 BST 31st
    }, skip: _londonOnly);
  });
}
