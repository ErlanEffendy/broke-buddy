/// Deterministic amount literal and arithmetic expression helpers shared by the
/// chat parser and form amount fields.
///
/// Supported amount literal formats mirror the chat parser (`_parseAmountAt`):
/// `25rb`, `25k`, `25.000`, `Rp25.000`, `Rp 25.000`, `25,5rb`, `25.5rb`,
/// `1,5jt`, `1.5 juta`, `2juta`, `25 ribu`, etc.
///
/// Expressions support `+`, `-`, `*`, `/` (plus Unicode `×` and `÷`), and a
/// standalone `x`/`X` token as multiplication between operands. Standard
/// precedence applies (`*` and `/` before `+` and `-`), operators associate
/// left-to-right, and there are no parentheses or unary operators. Leading
/// signs (`+500rb`, `-25rb`) are not unary; chat income markers are handled by
/// the caller before amount parsing.
///
/// Arithmetic uses exact rational intermediates (backed by [BigInt]) so
/// expressions such as `100rb / 3 * 3` stay exact. Only the final result is
/// rounded, to the nearest whole rupiah with halves rounded up.
///
/// A final value that is zero/negative (or rounds to zero) is invalid with
/// error code `nonPositiveResult`. Dividing by zero is `divisionByZero`.
/// Amount literals larger than `maxAmount`, or a final value larger than
/// `maxAmount`, are `tooLarge` (even if a later operation would bring the
/// result back under the limit). Any other malformed expression is
/// `invalidAmount`. Expressions are bounded to 24 operands to avoid
/// pathological work; exceeding the bound is `invalidAmount`.
///
/// Note on dates: the chat parser extracts date prefixes before calling these
/// helpers. In a standalone expression a slash is division, so `25/12`
/// evaluates to `25 / 12` (rounds to 2). Form fields are expected to contain
/// amounts/expressions, not dates.
library;

const int _defaultMaxAmount = 999999999999;
const int _maxExpressionOperands = 24;
const int _digitSafetyLimit = 40;

const Set<String> _suffixWords = {'k', 'rb', 'ribu', 'jt', 'juta', 'mio', 'm'};

enum AmountExpressionStatus { none, valid, invalid }

class AmountExpressionResult {
  final AmountExpressionStatus status;

  /// Rounded final rupiah value when [status] is [AmountExpressionStatus.valid].
  final int? amount;

  /// Number of whitespace tokens consumed from `start`.
  final int consumed;

  /// Machine-readable error code when [status] is
  /// [AmountExpressionStatus.invalid]: `invalidAmount`, `divisionByZero`,
  /// `nonPositiveResult`, or `tooLarge`.
  final String? errorCode;

  const AmountExpressionResult({
    required this.status,
    this.amount,
    this.consumed = 0,
    this.errorCode,
  });

  bool get isValid => status == AmountExpressionStatus.valid;
}

/// Parses a leading amount or arithmetic expression from `tokens[start...]`.
///
/// Consumes the maximal valid leading expression and returns how many tokens
/// were consumed; any remaining tokens stay available as the group/note.
///
/// Note preservation rules for a malformed trailing operator:
/// * A whitespace-separated `+` or `-` that is not followed by a valid amount
///   literal ends the expression before the operator and leaves it in the note
///   (`25rb - promo` -> 25000 with note `- promo`; `25rb +` -> 25000 with note
///   `+`; `25rb + food` -> 25000 with note `+ food`).
/// * If that `+`/`-` is followed by something that looks like an amount but is
///   malformed/too large (`25rb + 25.000 rb`, `25rb + -5rb`), the result is
///   invalid.
/// * An attached operator (`25rb+`, `25rb+food`) or a missing/invalid operand
///   after `*`, `/`, `×`, `÷`, or `x`/`X` is invalid.
/// * `25rb / 0` is invalid with `divisionByZero`; `25rb / 3 /` and
///   `25rb * food` are invalid with `invalidAmount`.
///
/// On invalid results, `consumed` counts tokens up to and including the bad
/// token/expression. If the first token cannot start an amount, returns
/// `status: none`, `consumed: 0`.
AmountExpressionResult parseLeadingAmountExpression(
  List<String> tokens, {
  int start = 0,
  int maxAmount = _defaultMaxAmount,
}) {
  if (tokens.isEmpty || start < 0 || start >= tokens.length) {
    return const AmountExpressionResult(
      status: AmountExpressionStatus.none,
      consumed: 0,
    );
  }
  return _parseExpression(tokens, start, maxAmount, strict: false);
}

/// Evaluates a complete standalone expression string (for form fields).
///
/// The whole trimmed input must be one valid expression. Empty/whitespace-only
/// input returns null. Returns the positive rounded rupiah amount when valid,
/// otherwise null (use [validateAmountExpression] for the error code).
///
/// This helper is strict: trailing words or dangling operators are invalid
/// (e.g. `25rb - promo`, `25rb +`, `25rb + food`). Standalone slashes are
/// division (`25/12` -> 2); dates must be extracted before calling.
int? evaluateAmountExpression(
  String input, {
  int maxAmount = _defaultMaxAmount,
}) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return null;
  final tokens = trimmed.split(RegExp(r'\s+'));
  final result = _parseExpression(tokens, 0, maxAmount, strict: true);
  return result.isValid ? result.amount : null;
}

/// Form-friendly validator for a complete standalone expression.
///
/// Returns null when [input] is valid, otherwise one of `invalidAmount`,
/// `divisionByZero`, `nonPositiveResult`, or `tooLarge`. Empty/whitespace-only
/// input returns `invalidAmount` (unlike [evaluateAmountExpression], which
/// returns null for empty input) so required form fields can surface an error.
String? validateAmountExpression(
  String input, {
  int maxAmount = _defaultMaxAmount,
}) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return 'invalidAmount';
  final tokens = trimmed.split(RegExp(r'\s+'));
  final result = _parseExpression(tokens, 0, maxAmount, strict: true);
  if (result.isValid) return null;
  return result.errorCode ?? 'invalidAmount';
}

// ---------------------------------------------------------------------------
// Expression parsing
// ---------------------------------------------------------------------------

AmountExpressionResult _parseExpression(
  List<String> tokens,
  int start,
  int maxAmount, {
  required bool strict,
}) {
  final maxBig = BigInt.from(maxAmount);
  final cursor = _Cursor(start, 0)..normalize(tokens);

  final first = _parseLiteralAt(
    tokens,
    cursor.tokenIndex,
    cursor.charOffset,
    maxBig,
  );
  if (first.status == _LiteralStatus.none) {
    if (strict) {
      return const AmountExpressionResult(
        status: AmountExpressionStatus.invalid,
        consumed: 0,
        errorCode: 'invalidAmount',
      );
    }
    return const AmountExpressionResult(
      status: AmountExpressionStatus.none,
      consumed: 0,
    );
  }
  if (first.status == _LiteralStatus.invalid ||
      first.status == _LiteralStatus.tooLarge) {
    return AmountExpressionResult(
      status: AmountExpressionStatus.invalid,
      consumed: _consumedThrough(first.touchedThroughTokenIndex, start),
      errorCode: first.errorCode ?? 'invalidAmount',
    );
  }

  final elements = <_ExprElement>[
    _ExprElement.operand(
      _Rational.integer(first.value!),
      first.touchedThroughTokenIndex,
    ),
  ];
  var operandCount = 1;
  cursor.tokenIndex = first.nextTokenIndex;
  cursor.charOffset = first.nextCharOffset;
  cursor.normalize(tokens);

  while (true) {
    cursor.normalize(tokens);
    final operator = _readOperator(tokens, cursor);
    if (operator == null) {
      if (strict && cursor.tokenIndex < tokens.length) {
        return AmountExpressionResult(
          status: AmountExpressionStatus.invalid,
          consumed: _consumedThrough(elements.last.endToken, start),
          errorCode: 'invalidAmount',
        );
      }
      break;
    }

    final rhsCursor = _Cursor(operator.nextTokenIndex, operator.nextCharOffset)
      ..normalize(tokens);
    final rhs = _parseLiteralAt(
      tokens,
      rhsCursor.tokenIndex,
      rhsCursor.charOffset,
      maxBig,
    );

    if (rhs.status == _LiteralStatus.valid) {
      operandCount++;
      if (operandCount > _maxExpressionOperands) {
        return AmountExpressionResult(
          status: AmountExpressionStatus.invalid,
          consumed: _consumedThrough(rhs.touchedThroughTokenIndex, start),
          errorCode: 'invalidAmount',
        );
      }
      elements.add(_ExprElement.operator(operator.op, operator.tokenIndex));
      elements.add(
        _ExprElement.operand(
          _Rational.integer(rhs.value!),
          rhs.touchedThroughTokenIndex,
        ),
      );
      cursor.tokenIndex = rhs.nextTokenIndex;
      cursor.charOffset = rhs.nextCharOffset;
      cursor.normalize(tokens);
      continue;
    }

    if (rhs.status == _LiteralStatus.invalid ||
        rhs.status == _LiteralStatus.tooLarge) {
      final touched = _maxInt(
        operator.tokenIndex,
        rhs.touchedThroughTokenIndex,
      );
      return AmountExpressionResult(
        status: AmountExpressionStatus.invalid,
        consumed: _consumedThrough(touched, start),
        errorCode: rhs.errorCode ?? 'invalidAmount',
      );
    }

    // The operator has no operand after it. In lenient (leading) mode, a
    // whitespace-separated +/- is more likely note punctuation than arithmetic.
    if (!strict &&
        (operator.op == '+' || operator.op == '-') &&
        !operator.attachedBefore) {
      break;
    }

    final touched = _maxInt(operator.tokenIndex, rhs.touchedThroughTokenIndex);
    return AmountExpressionResult(
      status: AmountExpressionStatus.invalid,
      consumed: _consumedThrough(touched, start),
      errorCode: 'invalidAmount',
    );
  }

  final evaluated = _evaluateElements(elements);
  if (evaluated.errorCode != null) {
    final touched = evaluated.errorEndToken ?? elements.last.endToken;
    return AmountExpressionResult(
      status: AmountExpressionStatus.invalid,
      consumed: _consumedThrough(touched, start),
      errorCode: evaluated.errorCode,
    );
  }

  final value = evaluated.value!;
  final consumed = _consumedThrough(elements.last.endToken, start);

  if (value.isGreaterThan(maxBig)) {
    return AmountExpressionResult(
      status: AmountExpressionStatus.invalid,
      consumed: consumed,
      errorCode: 'tooLarge',
    );
  }
  if (value.isNonPositive) {
    return AmountExpressionResult(
      status: AmountExpressionStatus.invalid,
      consumed: consumed,
      errorCode: 'nonPositiveResult',
    );
  }

  final rounded = _roundHalfUp(value);
  if (rounded <= BigInt.zero) {
    return AmountExpressionResult(
      status: AmountExpressionStatus.invalid,
      consumed: consumed,
      errorCode: 'nonPositiveResult',
    );
  }
  if (rounded.compareTo(maxBig) > 0) {
    return AmountExpressionResult(
      status: AmountExpressionStatus.invalid,
      consumed: consumed,
      errorCode: 'tooLarge',
    );
  }

  return AmountExpressionResult(
    status: AmountExpressionStatus.valid,
    amount: rounded.toInt(),
    consumed: consumed,
  );
}

int _consumedThrough(int touchedTokenIndex, int start) {
  final count = touchedTokenIndex - start + 1;
  return count < 0 ? 0 : count;
}

int _maxInt(int a, int b) => a >= b ? a : b;

class _Cursor {
  int tokenIndex;
  int charOffset;

  _Cursor(this.tokenIndex, this.charOffset);

  void normalize(List<String> tokens) {
    while (tokenIndex < tokens.length &&
        (charOffset >= tokens[tokenIndex].length ||
            tokens[tokenIndex].isEmpty)) {
      tokenIndex++;
      charOffset = 0;
    }
  }
}

class _OperatorToken {
  final String op;
  final bool attachedBefore;
  final int tokenIndex;
  final int nextTokenIndex;
  final int nextCharOffset;

  const _OperatorToken({
    required this.op,
    required this.attachedBefore,
    required this.tokenIndex,
    required this.nextTokenIndex,
    required this.nextCharOffset,
  });
}

_OperatorToken? _readOperator(List<String> tokens, _Cursor cursor) {
  final tokenIndex = cursor.tokenIndex;
  if (tokenIndex < 0 || tokenIndex >= tokens.length) return null;
  final token = tokens[tokenIndex];
  final offset = cursor.charOffset;
  if (offset < 0 || offset >= token.length) return null;

  final ch = token[offset];
  if (ch == '+' || ch == '-' || ch == '*' || ch == '/') {
    return _OperatorToken(
      op: ch,
      attachedBefore: offset > 0,
      tokenIndex: tokenIndex,
      nextTokenIndex: tokenIndex,
      nextCharOffset: offset + 1,
    );
  }
  if (ch == '×') {
    return _OperatorToken(
      op: '*',
      attachedBefore: offset > 0,
      tokenIndex: tokenIndex,
      nextTokenIndex: tokenIndex,
      nextCharOffset: offset + 1,
    );
  }
  if (ch == '÷') {
    return _OperatorToken(
      op: '/',
      attachedBefore: offset > 0,
      tokenIndex: tokenIndex,
      nextTokenIndex: tokenIndex,
      nextCharOffset: offset + 1,
    );
  }
  if ((ch == 'x' || ch == 'X') && offset == 0 && token.length == 1) {
    return _OperatorToken(
      op: '*',
      attachedBefore: false,
      tokenIndex: tokenIndex,
      nextTokenIndex: tokenIndex + 1,
      nextCharOffset: 0,
    );
  }
  return null;
}

// ---------------------------------------------------------------------------
// Expression elements and exact rational arithmetic
// ---------------------------------------------------------------------------

class _ExprElement {
  final _Rational? value;
  final String? op;

  /// For operands, the last token index consumed by the literal. For operators,
  /// the token index containing the operator.
  final int endToken;

  const _ExprElement._({this.value, this.op, required this.endToken});

  factory _ExprElement.operand(_Rational value, int endToken) =>
      _ExprElement._(value: value, endToken: endToken);

  factory _ExprElement.operator(String op, int endToken) =>
      _ExprElement._(op: op, endToken: endToken);

  bool get isOperand => value != null;
}

class _EvalOutcome {
  final _Rational? value;
  final String? errorCode;
  final int? errorEndToken;

  const _EvalOutcome.value(this.value) : errorCode = null, errorEndToken = null;

  const _EvalOutcome.error(this.errorCode, this.errorEndToken) : value = null;
}

_EvalOutcome _evaluateElements(List<_ExprElement> elements) {
  var index = 0;

  _EvalOutcome parseTerm() {
    if (index >= elements.length || !elements[index].isOperand) {
      return const _EvalOutcome.error('invalidAmount', null);
    }
    var value = elements[index++].value!;
    while (index < elements.length) {
      final op = elements[index].op;
      if (op != '*' && op != '/') break;
      index++;
      if (index >= elements.length || !elements[index].isOperand) {
        return const _EvalOutcome.error('invalidAmount', null);
      }
      final rhsElement = elements[index++];
      final rhs = rhsElement.value!;
      if (op == '/') {
        if (rhs.isZero) {
          return _EvalOutcome.error('divisionByZero', rhsElement.endToken);
        }
        value = value / rhs;
      } else {
        value = value * rhs;
      }
    }
    return _EvalOutcome.value(value);
  }

  _EvalOutcome parseSum() {
    final first = parseTerm();
    if (first.errorCode != null) return first;
    var total = first.value!;
    while (index < elements.length) {
      final op = elements[index].op;
      if (op != '+' && op != '-') break;
      index++;
      final right = parseTerm();
      if (right.errorCode != null) return right;
      total = op == '+' ? total + right.value! : total - right.value!;
    }
    return _EvalOutcome.value(total);
  }

  final result = parseSum();
  if (result.errorCode == null && index != elements.length) {
    return const _EvalOutcome.error('invalidAmount', null);
  }
  return result;
}

class _Rational {
  final BigInt numerator;
  final BigInt denominator;

  const _Rational(this.numerator, this.denominator);

  factory _Rational.integer(BigInt value) => _Rational(value, BigInt.one);

  bool get isZero => numerator == BigInt.zero;

  bool get isNonPositive => numerator <= BigInt.zero;

  bool isGreaterThan(BigInt integer) =>
      numerator.compareTo(integer * denominator) > 0;

  _Rational operator +(_Rational other) => _Rational(
    numerator * other.denominator + other.numerator * denominator,
    denominator * other.denominator,
  );

  _Rational operator -(_Rational other) => _Rational(
    numerator * other.denominator - other.numerator * denominator,
    denominator * other.denominator,
  );

  _Rational operator *(_Rational other) =>
      _Rational(numerator * other.numerator, denominator * other.denominator);

  _Rational operator /(_Rational other) =>
      _Rational(numerator * other.denominator, denominator * other.numerator);
}

/// Rounds a positive rational to the nearest integer, halves up.
BigInt _roundHalfUp(_Rational value) {
  final quotient = value.numerator ~/ value.denominator;
  final remainder = value.numerator.remainder(value.denominator);
  if (remainder * BigInt.two >= value.denominator) {
    return quotient + BigInt.one;
  }
  return quotient;
}

// ---------------------------------------------------------------------------
// Amount literal parsing
// ---------------------------------------------------------------------------

enum _LiteralStatus { none, valid, invalid, tooLarge }

class _LiteralAttempt {
  final _LiteralStatus status;
  final BigInt? value;
  final int nextTokenIndex;
  final int nextCharOffset;

  /// Last token index examined or consumed (inclusive).
  final int touchedThroughTokenIndex;
  final String? errorCode;

  const _LiteralAttempt._({
    required this.status,
    required this.value,
    required this.nextTokenIndex,
    required this.nextCharOffset,
    required this.touchedThroughTokenIndex,
    required this.errorCode,
  });

  const _LiteralAttempt.none(int touched)
    : this._(
        status: _LiteralStatus.none,
        value: null,
        nextTokenIndex: 0,
        nextCharOffset: 0,
        touchedThroughTokenIndex: touched,
        errorCode: null,
      );

  const _LiteralAttempt.invalid(int touched, [String code = 'invalidAmount'])
    : this._(
        status: _LiteralStatus.invalid,
        value: null,
        nextTokenIndex: 0,
        nextCharOffset: 0,
        touchedThroughTokenIndex: touched,
        errorCode: code,
      );

  const _LiteralAttempt.tooLarge(int touched)
    : this._(
        status: _LiteralStatus.tooLarge,
        value: null,
        nextTokenIndex: 0,
        nextCharOffset: 0,
        touchedThroughTokenIndex: touched,
        errorCode: 'tooLarge',
      );

  const _LiteralAttempt.valid(
    BigInt value,
    int nextTokenIndex,
    int nextCharOffset,
    int touched,
  ) : this._(
        status: _LiteralStatus.valid,
        value: value,
        nextTokenIndex: nextTokenIndex,
        nextCharOffset: nextCharOffset,
        touchedThroughTokenIndex: touched,
        errorCode: null,
      );
}

bool _isOperatorChar(String ch) =>
    ch == '+' || ch == '-' || ch == '*' || ch == '/' || ch == '×' || ch == '÷';

int _nextOperatorIndex(String token, int from) {
  for (var i = from; i < token.length; i++) {
    if (_isOperatorChar(token[i])) return i;
  }
  return -1;
}

String _normWord(String token) {
  return token.toLowerCase().replaceAll(RegExp(r'^[^a-z0-9]+|[^a-z0-9]+$'), '');
}

String _cleanAmountSegment(String segment) {
  return segment.replaceAll(RegExp(r'^[\[\{]+|[\]\},;:!?]+$'), '');
}

bool _looksLikeAmountToken(String token) {
  final lower = token.toLowerCase();
  return RegExp(r'^\d').hasMatch(lower) ||
      lower.startsWith('rp') ||
      lower.startsWith('+');
}

bool _startsWithAmountish(String text) {
  if (text.isEmpty) return false;
  final first = text.codeUnitAt(0);
  if (first >= 0x30 && first <= 0x39) return true;
  return text.toLowerCase().startsWith('rp');
}

BigInt _suffixMultiplier(String suffix) {
  switch (suffix) {
    case 'rb':
    case 'ribu':
    case 'k':
      return BigInt.from(1000);
    default:
      return BigInt.from(1000000);
  }
}

String _stripLeadingZeros(String digits) {
  var start = 0;
  while (start < digits.length - 1 && digits.codeUnitAt(start) == 0x30) {
    start++;
  }
  return digits.substring(start);
}

/// Parses decimal digits into a positive-or-zero [BigInt] bounded by
/// [maxAmount]. Returns null when the number is too large.
BigInt? _parseAmountDigits(String digits, BigInt maxAmount) {
  final normalized = _stripLeadingZeros(digits);
  if (normalized.length > _digitSafetyLimit) return null;
  final value = BigInt.parse(normalized);
  if (value.compareTo(maxAmount) > 0) return null;
  return value;
}

_LiteralAttempt _parseLiteralAt(
  List<String> tokens,
  int tokenIndex,
  int charOffset,
  BigInt maxAmount,
) {
  if (tokenIndex < 0 || tokenIndex >= tokens.length) {
    return _LiteralAttempt.none(tokenIndex - 1);
  }
  final token = tokens[tokenIndex];
  if (charOffset < 0 || charOffset >= token.length) {
    return _LiteralAttempt.none(tokenIndex - 1);
  }
  final ch = token[charOffset];

  // No parentheses in expressions. A token whose parentheses wrap or touch an
  // amount-like fragment is invalid; ordinary words like "(promo)" are not
  // amount starts (so they can remain note text).
  if (token.contains('(') || token.contains(')')) {
    final stripped = token.replaceAll('(', '').replaceAll(')', '');
    if (_startsWithAmountish(stripped)) {
      return _LiteralAttempt.invalid(tokenIndex);
    }
    return _LiteralAttempt.none(tokenIndex);
  }

  // Unary signs are not supported. Attached signed numbers are invalid; a
  // bare standalone sign is simply not an amount start.
  if (ch == '+' || ch == '-') {
    final rest = token.substring(charOffset + 1);
    if (_startsWithAmountish(rest)) {
      return _LiteralAttempt.invalid(tokenIndex);
    }
    return _LiteralAttempt.none(tokenIndex);
  }

  if (_isOperatorChar(ch) || ch == 'x' || ch == 'X') {
    return _LiteralAttempt.none(tokenIndex);
  }

  final opIndex = _nextOperatorIndex(token, charOffset);
  final segmentEnd = opIndex == -1 ? token.length : opIndex;
  final rawSegment = token.substring(charOffset, segmentEnd);
  final cleaned = _cleanAmountSegment(rawSegment);
  if (cleaned.isEmpty) {
    return _LiteralAttempt.none(tokenIndex);
  }
  final lower = cleaned.toLowerCase();

  // "Rp"/"Rp." as a separate prefix token consumes the next token's core.
  if (lower == 'rp' || lower == 'rp.') {
    if (segmentEnd != token.length) {
      return _LiteralAttempt.invalid(tokenIndex);
    }
    if (tokenIndex + 1 >= tokens.length) {
      return _LiteralAttempt.invalid(tokenIndex);
    }
    final core = _parseCoreToken(tokens, tokenIndex + 1, maxAmount);
    if (core.status == _LiteralStatus.valid) {
      return _LiteralAttempt.valid(
        core.value!,
        core.nextTokenIndex,
        core.nextCharOffset,
        _maxInt(tokenIndex, core.touchedThroughTokenIndex),
      );
    }
    final touched = _maxInt(tokenIndex, core.touchedThroughTokenIndex);
    if (core.status == _LiteralStatus.tooLarge) {
      return _LiteralAttempt.tooLarge(touched);
    }
    if (core.status == _LiteralStatus.invalid) {
      return _LiteralAttempt.invalid(
        touched,
        core.errorCode ?? 'invalidAmount',
      );
    }
    // "Rp" followed by something that is not an amount.
    return _LiteralAttempt.invalid(touched);
  }

  // Attached "Rp"/"Rp." prefix inside the same token.
  if (lower.startsWith('rp')) {
    var base = cleaned.substring(2);
    if (base.startsWith('.')) base = base.substring(1);
    base = _cleanAmountSegment(base);
    if (base.isEmpty) return _LiteralAttempt.invalid(tokenIndex);
    return _parseCoreString(
      tokens: tokens,
      tokenIndex: tokenIndex,
      token: token,
      base: base,
      coreEndChar: segmentEnd,
      maxAmount: maxAmount,
    );
  }

  return _parseCoreString(
    tokens: tokens,
    tokenIndex: tokenIndex,
    token: token,
    base: cleaned,
    coreEndChar: segmentEnd,
    maxAmount: maxAmount,
  );
}

/// Parses the token immediately after a separate `Rp`/`Rp.` prefix token.
_LiteralAttempt _parseCoreToken(
  List<String> tokens,
  int tokenIndex,
  BigInt maxAmount,
) {
  if (tokenIndex < 0 || tokenIndex >= tokens.length) {
    return _LiteralAttempt.none(tokenIndex - 1);
  }
  final token = tokens[tokenIndex];
  if (token.isEmpty) return _LiteralAttempt.none(tokenIndex - 1);
  if (token.contains('(') || token.contains(')')) {
    return _LiteralAttempt.invalid(tokenIndex);
  }
  final ch = token[0];
  if (ch == '+' || ch == '-' || ch == 'x' || ch == 'X' || _isOperatorChar(ch)) {
    return _LiteralAttempt.invalid(tokenIndex);
  }

  final opIndex = _nextOperatorIndex(token, 0);
  final segmentEnd = opIndex == -1 ? token.length : opIndex;
  final rawSegment = token.substring(0, segmentEnd);
  final cleaned = _cleanAmountSegment(rawSegment);
  if (cleaned.isEmpty) return _LiteralAttempt.invalid(tokenIndex);
  final lower = cleaned.toLowerCase();
  if (lower.startsWith('rp')) {
    // "Rp Rp25.000" is rejected rather than silently double-prefixed.
    return _LiteralAttempt.invalid(tokenIndex);
  }

  return _parseCoreString(
    tokens: tokens,
    tokenIndex: tokenIndex,
    token: token,
    base: cleaned,
    coreEndChar: segmentEnd,
    maxAmount: maxAmount,
  );
}

/// Parses a core amount (no `Rp` prefix) from [base], which is a slice of
/// [token] ending at [coreEndChar] (an operator index or `token.length`).
_LiteralAttempt _parseCoreString({
  required List<String> tokens,
  required int tokenIndex,
  required String token,
  required String base,
  required int coreEndChar,
  required BigInt maxAmount,
}) {
  final baseLower = base.toLowerCase();
  final coreReachedTokenEnd = coreEndChar >= token.length;

  // Attached suffix: 25k, 25rb, 1,5jt, 1.5jt, 2juta ...
  final attached = RegExp(
    r'^(\d+)(?:([.,])(\d{1,2}))?(ribu|rb|juta|jt|mio|k|m)$',
  ).firstMatch(baseLower);
  if (attached != null) {
    final whole = _parseAmountDigits(attached.group(1)!, maxAmount);
    if (whole == null) return _LiteralAttempt.tooLarge(tokenIndex);
    final multiplier = _suffixMultiplier(attached.group(4)!);
    var value = whole * multiplier;
    final fracRaw = attached.group(3);
    if (fracRaw != null) {
      final denominator = fracRaw.length == 1 ? 10 : 100;
      value += (BigInt.parse(fracRaw) * multiplier) ~/ BigInt.from(denominator);
    }
    if (value.compareTo(maxAmount) > 0) {
      return _LiteralAttempt.tooLarge(tokenIndex);
    }
    final nextToken = coreReachedTokenEnd ? tokenIndex + 1 : tokenIndex;
    final nextOffset = coreReachedTokenEnd ? 0 : coreEndChar;
    return _LiteralAttempt.valid(value, nextToken, nextOffset, tokenIndex);
  }

  // Separated suffix word after a numeric token: "25 rb", "1,5 jt".
  String? separatedSuffix;
  if (coreReachedTokenEnd && tokenIndex + 1 < tokens.length) {
    final nextWord = _normWord(tokens[tokenIndex + 1]);
    if (_suffixWords.contains(nextWord)) {
      separatedSuffix = nextWord;
    }
  }
  final numeric = RegExp(r'^(\d+)(?:([.,])(\d{1,2}))?$').firstMatch(baseLower);
  if (separatedSuffix != null) {
    if (numeric != null) {
      final whole = _parseAmountDigits(numeric.group(1)!, maxAmount);
      if (whole == null) return _LiteralAttempt.tooLarge(tokenIndex + 1);
      final multiplier = _suffixMultiplier(separatedSuffix);
      var value = whole * multiplier;
      final fracRaw = numeric.group(3);
      if (fracRaw != null) {
        final denominator = fracRaw.length == 1 ? 10 : 100;
        value +=
            (BigInt.parse(fracRaw) * multiplier) ~/ BigInt.from(denominator);
      }
      if (value.compareTo(maxAmount) > 0) {
        return _LiteralAttempt.tooLarge(tokenIndex + 1);
      }
      return _LiteralAttempt.valid(value, tokenIndex + 2, 0, tokenIndex + 1);
    }
    // "25.000 rb" is ambiguous/invalid rather than silently wrong.
    if (_looksLikeAmountToken(baseLower)) {
      return _LiteralAttempt.invalid(tokenIndex + 1);
    }
  }

  // No suffix: plain digits.
  if (RegExp(r'^\d+$').hasMatch(baseLower)) {
    final value = _parseAmountDigits(baseLower, maxAmount);
    if (value == null) return _LiteralAttempt.tooLarge(tokenIndex);
    final nextToken = coreReachedTokenEnd ? tokenIndex + 1 : tokenIndex;
    final nextOffset = coreReachedTokenEnd ? 0 : coreEndChar;
    return _LiteralAttempt.valid(value, nextToken, nextOffset, tokenIndex);
  }

  // No suffix: complete dot/comma thousands groups.
  final grouped = RegExp(
    r'^\d{1,3}([.,])\d{3}(?:\1\d{3})*$',
  ).firstMatch(baseLower);
  if (grouped != null) {
    final digits = baseLower.replaceAll(RegExp(r'[.,]'), '');
    final value = _parseAmountDigits(digits, maxAmount);
    if (value == null) return _LiteralAttempt.tooLarge(tokenIndex);
    final nextToken = coreReachedTokenEnd ? tokenIndex + 1 : tokenIndex;
    final nextOffset = coreReachedTokenEnd ? 0 : coreEndChar;
    return _LiteralAttempt.valid(value, nextToken, nextOffset, tokenIndex);
  }

  if (_looksLikeAmountToken(baseLower) || _looksLikeAmountToken(token)) {
    return _LiteralAttempt.invalid(tokenIndex);
  }
  return _LiteralAttempt.none(tokenIndex);
}
