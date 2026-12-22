/// Format a [DateTime] as a local calendar date key: `yyyy-MM-dd`.
///
/// Broke Buddy stores calendar dates (not instants) as text keys so range
/// queries, period boundaries and day comparisons stay timezone-safe.
String dateKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Parse a `yyyy-MM-dd` date key into a local midnight [DateTime].
DateTime parseDateKey(String key) {
  final parts = key.split('-');
  if (parts.length != 3) {
    throw FormatException('Invalid date key: $key');
  }
  return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
}

DateTime dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);

DateTime addDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

DateTime addMonths(DateTime date, int months) =>
    DateTime(date.year, date.month + months, date.day);

/// Days in the month containing [date].
int daysInMonth(DateTime date) => DateTime(date.year, date.month + 1, 0).day;

bool isDateKeyValid(String key) {
  try {
    final parsed = parseDateKey(key);
    return dateKey(parsed) == key;
  } catch (_) {
    return false;
  }
}

/// Inclusive range check on date keys.
bool keyInRange(String key, String start, String end) =>
    key.compareTo(start) >= 0 && key.compareTo(end) <= 0;

int compareDateKeys(String a, String b) => a.compareTo(b);
