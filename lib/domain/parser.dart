import 'package:uuid/uuid.dart';

import '../core/date_keys.dart';
import 'models.dart';

const Uuid _uuid = Uuid();

/// Normalize a group name/alias for matching: lowercase, punctuation to spaces,
/// single spaces, trimmed.
String normalizeAlias(String raw) {
  return raw
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

List<String> aliasTokens(String normalized) =>
    normalized.isEmpty ? const [] : normalized.split(' ');

/// A group as the parser sees it. Terms are normalized names + aliases.
class ParserGroup {
  final String id;
  final List<String> terms;

  const ParserGroup({required this.id, required this.terms});

  factory ParserGroup.fromParts({
    required String id,
    required String name,
    List<String> aliases = const [],
  }) {
    final set = <String>{};
    for (final raw in [name, ...aliases]) {
      final normalized = normalizeAlias(raw);
      if (normalized.isNotEmpty) set.add(normalized);
    }
    return ParserGroup(id: id, terms: set.toList(growable: false));
  }
}

sealed class LineOutcome {
  final String raw;
  const LineOutcome({required this.raw});
}

class ParsedLine extends LineOutcome {
  final EntryDraft draft;
  const ParsedLine(this.draft, {required super.raw});
}

class FailedLine extends LineOutcome {
  final ParseFailure failure;
  const FailedLine(this.failure, {required super.raw});
}

/// Parse a whole chat message. Blank lines are ignored; every other line is
/// parsed independently so one bad line never discards the good ones.
List<LineOutcome> parseChatMessage(
  String text, {
  required DateTime today,
  required List<ParserGroup> groups,
}) {
  final todayDate = dateOnly(today);
  final outcomes = <LineOutcome>[];
  for (final rawLine in text.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    outcomes.add(parseChatLine(line, today: todayDate, groups: groups));
  }
  return outcomes;
}

/// Parse one line.
///
/// Canonical formats:
///
/// ```text
/// [tanggal] <jumlah> <grup/alias> [deskripsi]
/// [tanggal] +<jumlah> [deskripsi]                  (pemasukan)
/// [tanggal] pinjam <orang> <jumlah> [deskripsi]    (utang)
/// [tanggal] bayar utang <orang> <jumlah> [deskripsi]
/// [tanggal] utang <orang> <jumlah> <grup> [deskripsi]
/// [tanggal] piutang <orang> <jumlah> <grup> [deskripsi]
/// [tanggal] terima <orang> <jumlah> [deskripsi]
/// ```
LineOutcome parseChatLine(
  String rawLine, {
  required DateTime today,
  required List<ParserGroup> groups,
}) {
  final raw = rawLine.trim();
  if (raw.isEmpty) {
    return FailedLine(
      ParseFailure(raw: raw, code: ParseErrorCode.emptyLine),
      raw: raw,
    );
  }

  final todayDate = dateOnly(today);
  final tokens = raw.split(RegExp(r'\s+'));
  final dateResult = _extractDatePrefix(tokens, todayDate);
  if (dateResult.invalid) {
    return FailedLine(
      ParseFailure(raw: raw, code: ParseErrorCode.invalidDate),
      raw: raw,
    );
  }
  final occurredOn = dateKey(dateResult.date ?? todayDate);
  final rest = dateResult.remaining;
  if (rest.isEmpty) {
    return FailedLine(
      ParseFailure(raw: raw, code: ParseErrorCode.missingAmount),
      raw: raw,
    );
  }

  final first = rest.first;
  final firstWord = _normWord(first);

  // Income: +500rb note / + 500rb note
  if (first.startsWith('+')) {
    final incomeTokens = List<String>.of(rest);
    if (first == '+') {
      incomeTokens.removeAt(0);
    } else {
      incomeTokens[0] = first.substring(1);
    }
    if (incomeTokens.isEmpty) {
      return FailedLine(
        ParseFailure(raw: raw, code: ParseErrorCode.missingAmount),
        raw: raw,
      );
    }
    final attempt = _parseAmountAt(incomeTokens, 0);
    if (!attempt.isValid) {
      return FailedLine(
        ParseFailure(
          raw: raw,
          code: attempt.status == _AmountStatus.invalid
              ? ParseErrorCode.invalidAmount
              : ParseErrorCode.missingAmount,
          detail: incomeTokens.first,
        ),
        raw: raw,
      );
    }
    final note = incomeTokens.sublist(attempt.consumed).join(' ').trim();
    return ParsedLine(
      EntryDraft(
        id: _uuid.v4(),
        type: EntryType.income,
        amount: attempt.amount!,
        occurredOn: occurredOn,
        note: note,
        source: 'chat',
      ),
      raw: raw,
    );
  }

  // Borrow command: pinjam/minjem/borrow <orang> <jumlah> [catatan]
  if (firstWord == 'pinjam' ||
      firstWord == 'minjem' ||
      firstWord == 'borrow') {
    return _parseDebtLine(
      raw: raw,
      rest: rest.sublist(1),
      type: EntryType.debtBorrow,
      occurredOn: occurredOn,
    );
  }

  // Repay command: bayar utang/hutang <orang> <jumlah> [catatan] / repay ...
  var repayPrefix = 0;
  if (firstWord == 'repay') {
    repayPrefix = 1;
  } else if ((firstWord == 'bayar') &&
      rest.length >= 2 &&
      (_normWord(rest[1]) == 'utang' || _normWord(rest[1]) == 'hutang')) {
    repayPrefix = 2;
  }
  if (repayPrefix > 0) {
    return _parseDebtLine(
      raw: raw,
      rest: rest.sublist(repayPrefix),
      type: EntryType.debtRepay,
      occurredOn: occurredOn,
    );
  }

  // Collect command: terima/collect <orang> <jumlah> [catatan]
  if (firstWord == 'terima' || firstWord == 'collect') {
    return _parseDebtLine(
      raw: raw,
      rest: rest.sublist(1),
      type: EntryType.debtCollect,
      occurredOn: occurredOn,
    );
  }

  // Linked debt expense: utang/owe <orang> <jumlah> <grup> [catatan]
  if (firstWord == 'utang' || firstWord == 'owe') {
    return _parseLinkedExpenseLine(
      raw: raw,
      rest: rest.sublist(1),
      direction: DebtKeys.iOwe,
      groups: groups,
      occurredOn: occurredOn,
    );
  }

  // Linked debt expense: piutang/owed <orang> <jumlah> <grup> [catatan]
  if (firstWord == 'piutang' || firstWord == 'owed') {
    return _parseLinkedExpenseLine(
      raw: raw,
      rest: rest.sublist(1),
      direction: DebtKeys.owedToMe,
      groups: groups,
      occurredOn: occurredOn,
    );
  }

  // Default: expense. Amount must be the first token(s) after the date.
  final amountAttempt = _parseAmountAt(rest, 0);
  if (!amountAttempt.isValid) {
    return FailedLine(
      ParseFailure(
        raw: raw,
        code: amountAttempt.status == _AmountStatus.invalid
            ? ParseErrorCode.invalidAmount
            : ParseErrorCode.missingAmount,
        detail: rest.first,
      ),
      raw: raw,
    );
  }

  final afterAmount = rest.sublist(amountAttempt.consumed);
  final match = _matchGroupAtStart(afterAmount, groups);
  String? groupId;
  var noteTokens = afterAmount;
  if (match != null) {
    groupId = match.groupId;
    noteTokens = afterAmount.sublist(match.consumed);
  }
  final note = noteTokens.join(' ').trim();

  return ParsedLine(
    EntryDraft(
      id: _uuid.v4(),
      type: EntryType.expense,
      amount: amountAttempt.amount!,
      occurredOn: occurredOn,
      groupId: groupId,
      note: note,
      source: 'chat',
    ),
    raw: raw,
  );
}

LineOutcome _parseDebtLine({
  required String raw,
  required List<String> rest,
  required EntryType type,
  required String occurredOn,
}) {
  if (rest.isEmpty) {
    return FailedLine(
      ParseFailure(raw: raw, code: ParseErrorCode.missingAmount),
      raw: raw,
    );
  }

  _AmountAttempt? valid;
  var amountIndex = -1;
  var sawInvalid = false;
  for (var i = 0; i < rest.length; i++) {
    final attempt = _parseAmountAt(rest, i);
    if (attempt.isValid) {
      valid = attempt;
      amountIndex = i;
      break;
    }
    if (attempt.status == _AmountStatus.invalid) sawInvalid = true;
  }

  if (valid == null || amountIndex < 0) {
    return FailedLine(
      ParseFailure(
        raw: raw,
        code: sawInvalid
            ? ParseErrorCode.invalidAmount
            : ParseErrorCode.missingAmount,
      ),
      raw: raw,
    );
  }

  final personName = rest.sublist(0, amountIndex).join(' ').trim();
  if (personName.isEmpty) {
    return FailedLine(
      ParseFailure(raw: raw, code: ParseErrorCode.missingPerson),
      raw: raw,
    );
  }
  final note =
      rest.sublist(amountIndex + valid.consumed).join(' ').trim();
  return ParsedLine(
    EntryDraft(
      id: _uuid.v4(),
      type: type,
      amount: valid.amount!,
      occurredOn: occurredOn,
      note: note,
      personName: personName,
      source: 'chat',
    ),
    raw: raw,
  );
}

LineOutcome _parseLinkedExpenseLine({
  required String raw,
  required List<String> rest,
  required String direction,
  required List<ParserGroup> groups,
  required String occurredOn,
}) {
  if (rest.isEmpty) {
    return FailedLine(
      ParseFailure(raw: raw, code: ParseErrorCode.missingAmount),
      raw: raw,
    );
  }

  _AmountAttempt? valid;
  var amountIndex = -1;
  var sawInvalid = false;
  for (var i = 0; i < rest.length; i++) {
    final attempt = _parseAmountAt(rest, i);
    if (attempt.isValid) {
      valid = attempt;
      amountIndex = i;
      break;
    }
    if (attempt.status == _AmountStatus.invalid) sawInvalid = true;
  }

  if (valid == null || amountIndex < 0) {
    return FailedLine(
      ParseFailure(
        raw: raw,
        code: sawInvalid
            ? ParseErrorCode.invalidAmount
            : ParseErrorCode.missingAmount,
      ),
      raw: raw,
    );
  }

  final personName = rest.sublist(0, amountIndex).join(' ').trim();
  if (personName.isEmpty) {
    return FailedLine(
      ParseFailure(raw: raw, code: ParseErrorCode.missingPerson),
      raw: raw,
    );
  }

  final afterAmount = rest.sublist(amountIndex + valid.consumed);
  final match = _matchGroupAtStart(afterAmount, groups);
  String? groupId;
  var noteTokens = afterAmount;
  if (match != null) {
    groupId = match.groupId;
    noteTokens = afterAmount.sublist(match.consumed);
  }
  final note = noteTokens.join(' ').trim();

  return ParsedLine(
    EntryDraft(
      id: _uuid.v4(),
      type: EntryType.expense,
      amount: valid.amount!,
      occurredOn: occurredOn,
      groupId: groupId,
      note: note,
      personName: personName,
      debtDirection: direction,
      source: 'chat',
    ),
    raw: raw,
  );
}

// ---------------------------------------------------------------------------
// Group matching
// ---------------------------------------------------------------------------

class _GroupMatch {
  final String groupId;
  final int consumed;
  const _GroupMatch(this.groupId, this.consumed);
}

_GroupMatch? _matchGroupAtStart(
  List<String> tokens,
  List<ParserGroup> groups,
) {
  if (tokens.isEmpty) return null;
  final normalized = tokens.map(_normWord).toList(growable: false);

  // Flatten to (groupId, termTokens), longest terms first so "makan nasi"
  // wins over "makan".
  final candidates = <_TermCandidate>[];
  for (final group in groups) {
    for (final term in group.terms) {
      final parts = aliasTokens(term);
      if (parts.isEmpty) continue;
      candidates.add(_TermCandidate(group.id, parts));
    }
  }
  candidates.sort((a, b) => b.tokens.length.compareTo(a.tokens.length));

  for (final candidate in candidates) {
    final length = candidate.tokens.length;
    if (length > normalized.length) continue;
    var matches = true;
    for (var i = 0; i < length; i++) {
      if (normalized[i] != candidate.tokens[i]) {
        matches = false;
        break;
      }
    }
    if (matches) return _GroupMatch(candidate.groupId, length);
  }
  return null;
}

class _TermCandidate {
  final String groupId;
  final List<String> tokens;
  const _TermCandidate(this.groupId, this.tokens);
}

String _normWord(String token) {
  return token
      .toLowerCase()
      .replaceAll(RegExp(r'^[^a-z0-9]+|[^a-z0-9]+$'), '');
}

// ---------------------------------------------------------------------------
// Date prefix parsing
// ---------------------------------------------------------------------------

class _DateResult {
  final DateTime? date;
  final List<String> remaining;
  final bool invalid;

  const _DateResult({
    this.date,
    required this.remaining,
    this.invalid = false,
  });
}

const Map<String, int> _months = {
  // Indonesian
  'jan': 1, 'januari': 1,
  'feb': 2, 'februari': 2,
  'mar': 3, 'maret': 3,
  'apr': 4, 'april': 4,
  'mei': 5,
  'jun': 6, 'juni': 6,
  'jul': 7, 'juli': 7,
  'agu': 8, 'agt': 8, 'agustus': 8,
  'sep': 9, 'sept': 9, 'september': 9,
  'okt': 10, 'oktober': 10,
  'nov': 11, 'nop': 11, 'nopember': 11, 'november': 11,
  'des': 12, 'desember': 12,
  // English
  'january': 1, 'february': 2, 'march': 3, 'may': 5, 'june': 6,
  'july': 7, 'aug': 8, 'august': 8, 'oct': 10, 'october': 10,
  'dec': 12, 'december': 12,
};

_DateResult _extractDatePrefix(List<String> tokens, DateTime today) {
  if (tokens.isEmpty) {
    return _DateResult(remaining: tokens);
  }

  final firstNorm = _normWord(tokens[0]);

  // Two-word relative dates first: "hari ini".
  if (tokens.length >= 2 && firstNorm == 'hari' && _normWord(tokens[1]) == 'ini') {
    return _DateResult(date: today, remaining: tokens.sublist(2));
  }

  switch (firstNorm) {
    case 'today':
      return _DateResult(date: today, remaining: tokens.sublist(1));
    case 'kemarin':
    case 'yesterday':
      return _DateResult(
        date: addDays(today, -1),
        remaining: tokens.sublist(1),
      );
    case 'besok':
    case 'tomorrow':
      return _DateResult(
        date: addDays(today, 1),
        remaining: tokens.sublist(1),
      );
  }

  final token = _stripDatePunctuation(tokens[0]);

  // ISO: yyyy-mm-dd
  var match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(token);
  if (match != null) {
    final built = _buildDate(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
    if (built == null) {
      return _DateResult(remaining: tokens, invalid: true);
    }
    return _DateResult(date: built, remaining: tokens.sublist(1));
  }

  // DD/MM or DD/MM/YYYY or DD/MM/YY
  match = RegExp(r'^(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?$').firstMatch(token);
  if (match != null) {
    var year = today.year;
    final yearRaw = match.group(3);
    if (yearRaw != null) {
      year = int.parse(yearRaw);
      if (year < 100) year += 2000;
    }
    final built =
        _buildDate(year, int.parse(match.group(2)!), int.parse(match.group(1)!));
    if (built == null) {
      return _DateResult(remaining: tokens, invalid: true);
    }
    return _DateResult(date: built, remaining: tokens.sublist(1));
  }

  // DD-MM-YYYY
  match = RegExp(r'^(\d{1,2})-(\d{1,2})-(\d{4})$').firstMatch(token);
  if (match != null) {
    final built = _buildDate(
      int.parse(match.group(3)!),
      int.parse(match.group(2)!),
      int.parse(match.group(1)!),
    );
    if (built == null) {
      return _DateResult(remaining: tokens, invalid: true);
    }
    return _DateResult(date: built, remaining: tokens.sublist(1));
  }

  // DD <month name> [YYYY]
  if (RegExp(r'^\d{1,2}$').hasMatch(firstNorm) && tokens.length >= 2) {
    final month = _months[_stripDatePunctuation(tokens[1]).toLowerCase()];
    if (month != null) {
      var year = today.year;
      var consumed = 2;
      if (tokens.length >= 3 &&
          RegExp(r'^\d{4}$').hasMatch(_stripDatePunctuation(tokens[2]))) {
        year = int.parse(_stripDatePunctuation(tokens[2]));
        consumed = 3;
      }
      final built = _buildDate(year, month, int.parse(firstNorm));
      if (built == null) {
        return _DateResult(remaining: tokens, invalid: true);
      }
      return _DateResult(date: built, remaining: tokens.sublist(consumed));
    }
  }

  return _DateResult(remaining: tokens);
}

String _stripDatePunctuation(String token) {
  return token.replaceAll(RegExp(r'^[^0-9a-zA-Z]+|[^0-9a-zA-Z]+$'), '');
}

DateTime? _buildDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  if (year < 1900 || year > 2200) return null;
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

// ---------------------------------------------------------------------------
// Amount parsing
// ---------------------------------------------------------------------------

enum _AmountStatus { none, invalid, valid }

class _AmountAttempt {
  final _AmountStatus status;
  final int? amount;
  final int consumed;

  const _AmountAttempt._(this.status, this.amount, this.consumed);

  const _AmountAttempt.valid(int amount, int consumed)
      : this._(_AmountStatus.valid, amount, consumed);

  const _AmountAttempt.invalid() : this._(_AmountStatus.invalid, null, 0);

  const _AmountAttempt.none() : this._(_AmountStatus.none, null, 0);

  bool get isValid => status == _AmountStatus.valid;
}

const Set<String> _suffixWords = {'k', 'rb', 'ribu', 'jt', 'juta', 'mio', 'm'};

int _suffixMultiplier(String suffix) {
  return switch (suffix) {
    'rb' || 'ribu' || 'k' => 1000,
    _ => 1000000,
  };
}

_AmountAttempt _parseAmountAt(List<String> tokens, int index) {
  if (index < 0 || index >= tokens.length) return const _AmountAttempt.none();

  var rawToken = _cleanAmountToken(tokens[index]);
  if (rawToken.isEmpty) return const _AmountAttempt.none();

  var lower = rawToken.toLowerCase();
  var consumed = 1;
  String base;

  if (lower == 'rp' || lower == 'rp.') {
    if (index + 1 >= tokens.length) return const _AmountAttempt.invalid();
    base = _cleanAmountToken(tokens[index + 1]);
    consumed = 2;
    if (base.toLowerCase().startsWith('rp')) {
      return const _AmountAttempt.invalid();
    }
  } else if (lower.startsWith('rp')) {
    base = rawToken.substring(2);
    if (base.startsWith('.')) base = base.substring(1);
    base = _cleanAmountToken(base);
  } else {
    base = rawToken;
  }

  if (base.isEmpty) {
    return _looksLikeAmountToken(rawToken)
        ? const _AmountAttempt.invalid()
        : const _AmountAttempt.none();
  }

  final baseLower = base.toLowerCase();

  // Attached suffix: 25k, 25rb, 1,5jt, 1.5jt, 2juta
  final attached = RegExp(
    r'^(\d+)(?:([.,])(\d{1,2}))?(ribu|rb|juta|jt|mio|k|m)$',
  ).firstMatch(baseLower);
  if (attached != null) {
    final whole = int.parse(attached.group(1)!);
    final fracRaw = attached.group(3);
    final multiplier = _suffixMultiplier(attached.group(4)!);
    var value = whole * multiplier;
    if (fracRaw != null) {
      final denominator = fracRaw.length == 1 ? 10 : 100;
      value += (int.parse(fracRaw) * multiplier) ~/ denominator;
    }
    if (value <= 0) return const _AmountAttempt.invalid();
    return _AmountAttempt.valid(value, consumed);
  }

  // A separated suffix word after the numeric token: "25 rb", "1,5 jt".
  if (index + consumed < tokens.length) {
    final nextWord = _normWord(tokens[index + consumed]);
    if (_suffixWords.contains(nextWord)) {
      final numeric = RegExp(r'^(\d+)(?:([.,])(\d{1,2}))?$').firstMatch(baseLower);
      if (numeric != null) {
        final whole = int.parse(numeric.group(1)!);
        final fracRaw = numeric.group(3);
        final multiplier = _suffixMultiplier(nextWord);
        var value = whole * multiplier;
        if (fracRaw != null) {
          final denominator = fracRaw.length == 1 ? 10 : 100;
          value += (int.parse(fracRaw) * multiplier) ~/ denominator;
        }
        if (value <= 0) return const _AmountAttempt.invalid();
        return _AmountAttempt.valid(value, consumed + 1);
      }
      // "25.000 rb" is ambiguous/invalid rather than silently wrong.
      if (_looksLikeAmountToken(baseLower)) {
        return const _AmountAttempt.invalid();
      }
    }
  }

  // No suffix: plain digits or complete dot/comma thousands groups.
  if (RegExp(r'^\d+$').hasMatch(baseLower)) {
    final value = int.tryParse(baseLower);
    if (value == null || value <= 0) return const _AmountAttempt.invalid();
    return _AmountAttempt.valid(value, consumed);
  }

  final grouped = RegExp(r'^\d{1,3}([.,])\d{3}(?:\1\d{3})*$').firstMatch(baseLower);
  if (grouped != null) {
    final value = int.tryParse(baseLower.replaceAll(RegExp(r'[.,]'), ''));
    if (value == null || value <= 0) return const _AmountAttempt.invalid();
    return _AmountAttempt.valid(value, consumed);
  }

  return _looksLikeAmountToken(rawToken)
      ? const _AmountAttempt.invalid()
      : const _AmountAttempt.none();
}

String _cleanAmountToken(String token) {
  return token.replaceAll(RegExp(r'^[\(\[\{]+|[\)\]\},;:!?]+$'), '');
}

bool _looksLikeAmountToken(String token) {
  final lower = token.toLowerCase();
  return RegExp(r'^\d').hasMatch(lower) ||
      lower.startsWith('rp') ||
      lower.startsWith('+');
}
