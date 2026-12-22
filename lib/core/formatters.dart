import 'package:intl/intl.dart';

import 'date_keys.dart';

final NumberFormat _rupiah = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
);

/// `Rp25.000` — IDR grouping is used in both UI languages.
String formatRupiah(int amount) {
  final negative = amount < 0;
  final text = _rupiah.format(amount.abs()).replaceAll('\u00a0', ' ');
  return negative ? '-$text' : text;
}

/// Compact Indonesian-style formatting for tight spaces: `Rp25rb`, `Rp1,5jt`.
String formatRupiahCompact(int amount) {
  final negative = amount < 0;
  final abs = amount.abs();
  String body;
  if (abs >= 1000000000) {
    body = 'Rp${_trimDecimal(abs / 1000000000)}M';
  } else if (abs >= 1000000) {
    body = 'Rp${_trimDecimal(abs / 1000000)}jt';
  } else if (abs >= 1000) {
    if (abs % 1000 == 0) {
      body = 'Rp${abs ~/ 1000}rb';
    } else if (abs % 100 == 0) {
      body = 'Rp${_trimDecimal(abs / 1000)}rb';
    } else {
      body = formatRupiah(abs);
    }
  } else {
    body = 'Rp$abs';
  }
  return negative ? '-$body' : body;
}

String _trimDecimal(double value) {
  final fixed = value.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '').replaceAll('.', ',');
}

/// Parse lenient user input from a plain amount form field.
///
/// Accepts `25000`, `25.000`, `25rb`, `25k`, `1,5jt`, `Rp 75.000`.
/// Returns null if the input is empty or not a valid positive amount.
int? parseAmountInput(String raw) {
  var text = raw.trim().toLowerCase();
  if (text.isEmpty) return null;
  text = text.replaceAll(RegExp(r'\s+'), ' ');
  text = text.replaceFirst(RegExp(r'^rp\.?\s*'), '');

  // Trailing suffix separated by a space: "25 rb".
  final spaced = RegExp(r'^(.+?)\s+(rb|ribu|k|jt|juta|mio|m)$').firstMatch(text);
  if (spaced != null) {
    return parseAmountInput('${spaced.group(1)}${spaced.group(2)}');
  }

  final suffix = RegExp(r'^(\d+)(?:[.,](\d{1,2}))?(rb|ribu|k|jt|juta|mio|m)$')
      .firstMatch(text);
  if (suffix != null) {
    final whole = int.parse(suffix.group(1)!);
    final fracRaw = suffix.group(2);
    final unit = suffix.group(3)!;
    final multiplier = switch (unit) {
      'rb' || 'ribu' || 'k' => 1000,
      _ => 1000000,
    };
    var frac = 0;
    if (fracRaw != null) {
      final denominator = fracRaw.length == 1 ? 10 : 100;
      frac = (int.parse(fracRaw) * multiplier) ~/ denominator;
    }
    final value = whole * multiplier + frac;
    return value > 0 ? value : null;
  }

  // Plain digits.
  if (RegExp(r'^\d+$').hasMatch(text)) {
    final value = int.tryParse(text);
    return (value != null && value > 0) ? value : null;
  }

  // Indonesian/English grouping: only complete groups of three digits.
  final grouped = RegExp(r'^\d{1,3}([.,])\d{3}(?:\1\d{3})*$').firstMatch(text);
  if (grouped != null) {
    final value = int.tryParse(text.replaceAll(RegExp(r'[.,]'), ''));
    return (value != null && value > 0) ? value : null;
  }
  return null;
}

final DateFormat _shortDateId = DateFormat('d MMM yyyy', 'id_ID');
final DateFormat _shortDateEn = DateFormat('d MMM yyyy', 'en_US');
final DateFormat _monthYearId = DateFormat('MMMM yyyy', 'id_ID');
final DateFormat _monthYearEn = DateFormat('MMMM yyyy', 'en_US');
final DateFormat _dayMonthId = DateFormat('d MMM', 'id_ID');
final DateFormat _dayMonthEn = DateFormat('d MMM', 'en_US');
final DateFormat _monthShortId = DateFormat('MMM', 'id_ID');
final DateFormat _monthShortEn = DateFormat('MMM', 'en_US');
final DateFormat _longDateId = DateFormat('d MMMM yyyy', 'id_ID');
final DateFormat _longDateEn = DateFormat('d MMMM yyyy', 'en_US');

String formatDate(String dateKeyValue, String locale) {
  final date = parseDateKey(dateKeyValue);
  return locale == 'id' ? _shortDateId.format(date) : _shortDateEn.format(date);
}

/// Long localized date: `21 December 2026` / `21 Desember 2026`.
String formatDateLong(String dateKeyValue, String locale) {
  final date = parseDateKey(dateKeyValue);
  return locale == 'id'
      ? _longDateId.format(date)
      : _longDateEn.format(date);
}

/// Compact file size for attachment chips.
String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) {
    return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
  }
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1)} MB';
}

String formatMonthYear(DateTime date, String locale) =>
    locale == 'id' ? _monthYearId.format(date) : _monthYearEn.format(date);

/// Human-friendly period label: `1–31 Des 2026`, `25 Nov – 24 Des 2026`.
String formatPeriodLabel(String startKey, String endKey, String locale) {
  final start = parseDateKey(startKey);
  final end = parseDateKey(endKey);
  final shortStart = locale == 'id'
      ? _dayMonthId.format(start)
      : _dayMonthEn.format(start);
  if (start.year == end.year && start.month == end.month) {
    final month = locale == 'id'
        ? _monthShortId.format(end)
        : _monthShortEn.format(end);
    return '${start.day}–${end.day} $month ${end.year}';
  }
  final endText = formatDate(endKey, locale);
  return '$shortStart – $endText';
}

String formatPeriodLabelFromDates(
  DateTime start,
  DateTime end,
  String locale,
) =>
    formatPeriodLabel(dateKey(start), dateKey(end), locale);
