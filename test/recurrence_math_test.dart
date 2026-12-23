import 'package:broke_buddy/domain/recurrence_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('frequency keys', () {
    test('round-trips monthly and weekly keys', () {
      expect(
        recurrenceFrequencyFromKey('monthly'),
        RecurrenceFrequency.monthly,
      );
      expect(recurrenceFrequencyFromKey('weekly'), RecurrenceFrequency.weekly);
      expect(recurrenceFrequencyKey(RecurrenceFrequency.monthly), 'monthly');
      expect(recurrenceFrequencyKey(RecurrenceFrequency.weekly), 'weekly');
    });

    test('defaults to monthly for unknown or differently cased keys', () {
      expect(recurrenceFrequencyFromKey('WEEKLY'), RecurrenceFrequency.weekly);
      expect(
        recurrenceFrequencyFromKey(' Weekly '),
        RecurrenceFrequency.weekly,
      );
      expect(
        recurrenceFrequencyFromKey('monthly'),
        RecurrenceFrequency.monthly,
      );
      expect(recurrenceFrequencyFromKey('yearly'), RecurrenceFrequency.monthly);
      expect(recurrenceFrequencyFromKey(''), RecurrenceFrequency.monthly);
      expect(
        recurrenceFrequencyFromKey('anything-else'),
        RecurrenceFrequency.monthly,
      );
    });
  });

  group('firstRecurrenceOn', () {
    test('returns the normalized start date for both frequencies', () {
      expect(
        firstRecurrenceOn('2026-12-21', RecurrenceFrequency.monthly),
        '2026-12-21',
      );
      expect(
        firstRecurrenceOn('2026-12-21', RecurrenceFrequency.weekly),
        '2026-12-21',
      );
      expect(
        firstRecurrenceOn('2028-02-29', RecurrenceFrequency.monthly),
        '2028-02-29',
      );
      expect(
        firstRecurrenceOn('2028-02-29', RecurrenceFrequency.weekly),
        '2028-02-29',
      );
    });

    test('throws FormatException for invalid start keys', () {
      for (final bad in [
        '',
        'not-a-date',
        '2026-02-30',
        '2026-02-29',
        '2026-13-01',
        '2026-00-10',
        '2026-1-05',
        '05/12/2026',
      ]) {
        expect(
          () => firstRecurrenceOn(bad, RecurrenceFrequency.monthly),
          throwsFormatException,
          reason: bad,
        );
        expect(
          () => firstRecurrenceOn(bad, RecurrenceFrequency.weekly),
          throwsFormatException,
          reason: bad,
        );
      }
    });
  });

  group('nextRecurrenceOn monthly', () {
    test('advances one calendar month', () {
      expect(
        nextRecurrenceOn('2026-01-15', RecurrenceFrequency.monthly),
        '2026-02-15',
      );
      expect(
        nextRecurrenceOn('2026-12-15', RecurrenceFrequency.monthly),
        '2027-01-15',
      );
      expect(
        nextRecurrenceOn('2026-02-28', RecurrenceFrequency.monthly),
        '2026-03-28',
      );
    });

    test('clamps month-end dates and restores the original anchor day', () {
      expect(
        nextRecurrenceOn(
          '2026-01-31',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
        ),
        '2026-02-28',
      );
      expect(
        nextRecurrenceOn(
          '2026-02-28',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
        ),
        '2026-03-31',
      );
      expect(
        nextRecurrenceOn(
          '2026-03-31',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
        ),
        '2026-04-30',
      );
      expect(
        nextRecurrenceOn(
          '2026-04-30',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
        ),
        '2026-05-31',
      );
      expect(
        nextRecurrenceOn(
          '2026-01-30',
          RecurrenceFrequency.monthly,
          anchorDay: 30,
        ),
        '2026-02-28',
      );
      expect(
        nextRecurrenceOn(
          '2026-02-28',
          RecurrenceFrequency.monthly,
          anchorDay: 30,
        ),
        '2026-03-30',
      );
    });

    test('without anchorDay the clamped date becomes the next anchor', () {
      expect(
        nextRecurrenceOn('2026-01-31', RecurrenceFrequency.monthly),
        '2026-02-28',
      );
      expect(
        nextRecurrenceOn('2026-02-28', RecurrenceFrequency.monthly),
        '2026-03-28',
      );
      expect(
        nextRecurrenceOn(
          '2026-02-28',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
        ),
        '2026-03-31',
      );
    });

    test('handles leap years', () {
      expect(
        nextRecurrenceOn(
          '2028-01-31',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
        ),
        '2028-02-29',
      );
      expect(
        nextRecurrenceOn(
          '2028-02-29',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
        ),
        '2028-03-31',
      );
      expect(
        nextRecurrenceOn(
          '2027-01-31',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
        ),
        '2027-02-28',
      );
      expect(
        nextRecurrenceOn('2028-02-29', RecurrenceFrequency.monthly),
        '2028-03-29',
      );
      expect(
        nextRecurrenceOn(
          '2029-02-28',
          RecurrenceFrequency.monthly,
          anchorDay: 29,
        ),
        '2029-03-29',
      );
    });

    test('respects endOn inclusively', () {
      expect(
        nextRecurrenceOn(
          '2026-01-31',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
          endOn: '2026-02-28',
        ),
        '2026-02-28',
      );
      expect(
        nextRecurrenceOn(
          '2026-01-31',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
          endOn: '2026-02-27',
        ),
        isNull,
      );
      expect(
        nextRecurrenceOn(
          '2026-01-31',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
          endOn: '2026-01-31',
        ),
        isNull,
      );
      expect(
        nextRecurrenceOn(
          '2026-01-31',
          RecurrenceFrequency.monthly,
          anchorDay: 31,
          endOn: '2026-03-31',
        ),
        '2026-02-28',
      );
    });
  });

  group('nextRecurrenceOn weekly', () {
    test('adds seven days across month and year boundaries', () {
      expect(
        nextRecurrenceOn('2026-12-28', RecurrenceFrequency.weekly),
        '2027-01-04',
      );
      expect(
        nextRecurrenceOn('2026-12-31', RecurrenceFrequency.weekly),
        '2027-01-07',
      );
      expect(
        nextRecurrenceOn('2028-02-26', RecurrenceFrequency.weekly),
        '2028-03-04',
      );
      expect(
        nextRecurrenceOn('2027-02-26', RecurrenceFrequency.weekly),
        '2027-03-05',
      );
    });

    test('ignores anchorDay', () {
      expect(
        nextRecurrenceOn(
          '2026-12-28',
          RecurrenceFrequency.weekly,
          anchorDay: 31,
        ),
        '2027-01-04',
      );
    });

    test('respects endOn inclusively', () {
      expect(
        nextRecurrenceOn(
          '2026-12-28',
          RecurrenceFrequency.weekly,
          endOn: '2027-01-04',
        ),
        '2027-01-04',
      );
      expect(
        nextRecurrenceOn(
          '2026-12-28',
          RecurrenceFrequency.weekly,
          endOn: '2027-01-03',
        ),
        isNull,
      );
    });

    test('throws FormatException for invalid date keys', () {
      expect(
        () => nextRecurrenceOn('2026-02-30', RecurrenceFrequency.monthly),
        throwsFormatException,
      );
      expect(
        () => nextRecurrenceOn(
          '2026-01-31',
          RecurrenceFrequency.monthly,
          endOn: 'not-a-date',
        ),
        throwsFormatException,
      );
      expect(
        () => nextRecurrenceOn('bad', RecurrenceFrequency.weekly),
        throwsFormatException,
      );
    });
  });

  group('dueRecurrenceDates', () {
    test('lists overdue monthly dates with month-end anchors', () {
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-10-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2027-01-31',
          anchorDay: 31,
        ),
        ['2026-10-31', '2026-11-30', '2026-12-31', '2027-01-31'],
      );
    });

    test('restores anchor day after an already-clamped nextDueOn', () {
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-02-28',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-05-01',
          anchorDay: 31,
        ),
        ['2026-02-28', '2026-03-31', '2026-04-30'],
      );
      // Without the original anchorDay, Feb 28 becomes the anchor.
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-02-28',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-04-30',
        ),
        ['2026-02-28', '2026-03-28', '2026-04-28'],
      );
    });

    test('uses nextDueOn day as the default anchor', () {
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-04-30',
        ),
        ['2026-01-31', '2026-02-28', '2026-03-31', '2026-04-30'],
      );
    });

    test('handles leap year month ends', () {
      expect(
        dueRecurrenceDates(
          nextDueOn: '2028-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2028-04-30',
          anchorDay: 31,
        ),
        ['2028-01-31', '2028-02-29', '2028-03-31', '2028-04-30'],
      );
    });

    test('lists weekly due dates across a year boundary', () {
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-12-20',
          frequency: RecurrenceFrequency.weekly,
          todayKey: '2027-01-10',
        ),
        ['2026-12-20', '2026-12-27', '2027-01-03', '2027-01-10'],
      );
    });

    test('handles not-yet-due and due-today boundaries', () {
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-12-22',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-12-21',
        ),
        isEmpty,
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-12-22',
          frequency: RecurrenceFrequency.weekly,
          todayKey: '2026-12-21',
        ),
        isEmpty,
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-12-21',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-12-21',
        ),
        ['2026-12-21'],
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-12-21',
          frequency: RecurrenceFrequency.weekly,
          todayKey: '2026-12-21',
        ),
        ['2026-12-21'],
      );
    });

    test('bounds results by endOn inclusively', () {
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-06-30',
          endOn: '2026-03-31',
          anchorDay: 31,
        ),
        ['2026-01-31', '2026-02-28', '2026-03-31'],
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-06-30',
          endOn: '2026-01-31',
          anchorDay: 31,
        ),
        ['2026-01-31'],
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-02-01',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-06-30',
          endOn: '2026-01-31',
        ),
        isEmpty,
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-12-20',
          frequency: RecurrenceFrequency.weekly,
          todayKey: '2027-01-31',
          endOn: '2027-01-03',
        ),
        ['2026-12-20', '2026-12-27', '2027-01-03'],
      );
    });

    test('respects maxIterations', () {
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-12-31',
          anchorDay: 31,
          maxIterations: 3,
        ),
        ['2026-01-31', '2026-02-28', '2026-03-31'],
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-12-31',
          maxIterations: 1,
        ),
        ['2026-01-31'],
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-12-31',
          maxIterations: 0,
        ),
        isEmpty,
      );
      expect(
        dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-12-31',
          maxIterations: -5,
        ),
        isEmpty,
      );

      final capped = dueRecurrenceDates(
        nextDueOn: '1960-01-31',
        frequency: RecurrenceFrequency.monthly,
        todayKey: '2026-12-31',
        anchorDay: 31,
      );
      expect(capped, hasLength(600));
      expect(capped.first, '1960-01-31');
      expect(capped.last, '2009-12-31');
    });

    test('throws FormatException for invalid date keys', () {
      expect(
        () => dueRecurrenceDates(
          nextDueOn: '2026-02-30',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-03-01',
        ),
        throwsFormatException,
      );
      expect(
        () => dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: 'not-a-date',
        ),
        throwsFormatException,
      );
      expect(
        () => dueRecurrenceDates(
          nextDueOn: '2026-01-31',
          frequency: RecurrenceFrequency.monthly,
          todayKey: '2026-03-01',
          endOn: '2026-02-31',
        ),
        throwsFormatException,
      );
    });
  });

  group('addMonthsClamped', () {
    test('clamps to month end and preserves the input anchor day', () {
      expect(addMonthsClamped('2026-01-31', 1), '2026-02-28');
      expect(addMonthsClamped('2026-01-31', 2), '2026-03-31');
      expect(addMonthsClamped('2026-01-31', 3), '2026-04-30');
      expect(addMonthsClamped('2026-01-31', 12), '2027-01-31');
      expect(addMonthsClamped('2026-01-31', 13), '2027-02-28');
      expect(addMonthsClamped('2026-05-31', 1), '2026-06-30');
      expect(addMonthsClamped('2026-12-31', 1), '2027-01-31');
    });

    test('handles leap years', () {
      expect(addMonthsClamped('2028-01-31', 1), '2028-02-29');
      expect(addMonthsClamped('2028-01-31', 2), '2028-03-31');
      expect(addMonthsClamped('2028-02-29', 12), '2029-02-28');
      expect(addMonthsClamped('2028-02-29', 48), '2032-02-29');
      expect(addMonthsClamped('2024-02-29', 1), '2024-03-29');
    });

    test('preserves ordinary days and supports zero/negative offsets', () {
      expect(addMonthsClamped('2026-01-15', 0), '2026-01-15');
      expect(addMonthsClamped('2026-01-15', 1), '2026-02-15');
      expect(addMonthsClamped('2026-01-15', -1), '2025-12-15');
      expect(addMonthsClamped('2026-03-31', -1), '2026-02-28');
      expect(addMonthsClamped('2026-01-31', -1), '2025-12-31');
    });

    test('throws FormatException for invalid date keys', () {
      for (final bad in [
        '',
        'not-a-date',
        '2026-02-30',
        '2026-1-31',
        '31/01/2026',
      ]) {
        expect(
          () => addMonthsClamped(bad, 1),
          throwsFormatException,
          reason: bad,
        );
      }
    });
  });
}
