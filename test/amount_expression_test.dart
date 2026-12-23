import 'package:broke_buddy/domain/amount_expression.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  AmountExpressionResult parse(
    List<String> tokens, {
    int start = 0,
    int maxAmount = 999999999999,
  }) {
    return parseLeadingAmountExpression(
      tokens,
      start: start,
      maxAmount: maxAmount,
    );
  }

  List<String> tokensOf(String input) => input.trim().split(RegExp(r'\s+'));

  AmountExpressionResult parseLine(
    String input, {
    int start = 0,
    int maxAmount = 999999999999,
  }) {
    return parse(tokensOf(input), start: start, maxAmount: maxAmount);
  }

  group('single amount formats', () {
    test('preserves all chat parser amount formats', () {
      final cases = <String, int>{
        '25rb': 25000,
        '25k': 25000,
        '25 rb': 25000,
        '25 ribu': 25000,
        '25ribu': 25000,
        '25.000': 25000,
        'Rp25.000': 25000,
        'Rp 25.000': 25000,
        'Rp. 25.000': 25000,
        'Rp.25.000': 25000,
        '1,5jt': 1500000,
        '1.5jt': 1500000,
        '1.5 juta': 1500000,
        '1,5 juta': 1500000,
        '2juta': 2000000,
        '25,5rb': 25500,
        '25.5rb': 25500,
        '25,5 rb': 25500,
        '25.5 rb': 25500,
        '1,25jt': 1250000,
        '25jt': 25000000,
        '25juta': 25000000,
        '25mio': 25000000,
        '25m': 25000000,
        '25000': 25000,
        '25,000': 25000,
        '1.250.000': 1250000,
        '1,250,000': 1250000,
        'Rp 25 rb': 25000,
        'Rp25 rb': 25000,
        'Rp.25rb': 25000,
        '25rb,': 25000,
        '[25rb]': 25000,
      };

      for (final entry in cases.entries) {
        final result = parseLine(entry.key);
        expect(
          result.status,
          AmountExpressionStatus.valid,
          reason: 'format: ${entry.key}',
        );
        expect(result.amount, entry.value, reason: 'format: ${entry.key}');
        expect(result.errorCode, isNull, reason: 'format: ${entry.key}');
        expect(result.isValid, isTrue);
        expect(
          evaluateAmountExpression(entry.key),
          entry.value,
          reason: 'form format: ${entry.key}',
        );
        expect(
          validateAmountExpression(entry.key),
          isNull,
          reason: 'form format: ${entry.key}',
        );
      }
    });

    test('reports consumed token counts for multi-token amounts', () {
      expect(parseLine('25rb').consumed, 1);
      expect(parseLine('25 rb').consumed, 2);
      expect(parseLine('Rp 25.000').consumed, 2);
      expect(parseLine('Rp 25 rb').consumed, 3);
      expect(parseLine('Rp25 rb').consumed, 2);
      expect(parseLine('25.5 rb').consumed, 2);
      expect(parseLine('25.000 makan').amount, 25000);
      expect(parseLine('25.000 makan').consumed, 1);
      expect(parseLine('Rp 25 rb makan').consumed, 3);
    });

    test('supports the start offset', () {
      final tokens = ['5/12', '25rb', '+', '10rb', 'makan'];
      final result = parse(tokens, start: 1);
      expect(result.status, AmountExpressionStatus.valid);
      expect(result.amount, 35000);
      expect(result.consumed, 3);
      expect(tokens.sublist(1 + result.consumed).join(' '), 'makan');
    });

    test('returns none when no amount starts at start', () {
      for (final tokens in [
        <String>[],
        ['makan', '25rb'],
        ['Total', '2550k'],
        [''],
        ['x', '3'],
        ['+', '500rb'],
        ['-', '25rb'],
      ]) {
        final result = parse(tokens);
        expect(result.status, AmountExpressionStatus.none);
        expect(result.amount, isNull);
        expect(result.consumed, 0);
        expect(result.errorCode, isNull);
        expect(result.isValid, isFalse);
      }
      expect(parse(['25rb'], start: -1).status, AmountExpressionStatus.none);
      expect(parse(['25rb'], start: 5).status, AmountExpressionStatus.none);
      expect(parse(['25rb'], start: 1).status, AmountExpressionStatus.none);
    });
  });

  group('expressions and precedence', () {
    test('parses spaced and compact arithmetic', () {
      expect(parseLine('25rb + 10rb').amount, 35000);
      expect(parseLine('25rb + 10rb').consumed, 3);
      expect(parseLine('25rb+10rb').amount, 35000);
      expect(parseLine('25rb+10rb').consumed, 1);
      expect(parseLine('25rb - 5rb').amount, 20000);
      expect(parseLine('25rb-5rb').amount, 20000);
      expect(parseLine('25rb * 3').amount, 75000);
      expect(parseLine('25rb*3').amount, 75000);
      expect(parseLine('90rb / 3').amount, 30000);
      expect(parseLine('90rb/3').amount, 30000);
      expect(parseLine('25 rb + 10 rb').amount, 35000);
      expect(parseLine('25 rb + 10 rb').consumed, 5);
      expect(parseLine('Rp 25.000 + 5.000').amount, 30000);
      expect(parseLine('Rp 25.000 + 5.000').consumed, 4);
      expect(parseLine('25.000+5.000').amount, 30000);
      expect(parseLine('25rb+ 10rb').amount, 35000);
      expect(parseLine('25rb +10rb').amount, 35000);
    });

    test('multiplication and division bind tighter than addition', () {
      expect(parseLine('25rb + 10rb * 2').amount, 45000);
      expect(parseLine('10rb * 2 + 5rb').amount, 25000);
      expect(parseLine('100rb - 20rb / 2').amount, 90000);
      expect(parseLine('10rb + 20rb * 3 - 5rb').amount, 65000);
      expect(parseLine('25rb x 2 + 10rb').amount, 60000);
    });

    test('same-precedence operators are left associative', () {
      expect(parseLine('100rb / 10 * 2').amount, 20000);
      expect(parseLine('100rb / 2 / 5').amount, 10000);
      expect(parseLine('100rb - 30rb - 20rb').amount, 50000);
      expect(parseLine('25rb - 10rb + 5rb').amount, 20000);
    });

    test('accepts x/X as standalone multiplication operators', () {
      expect(parseLine('25rb x 3').amount, 75000);
      expect(parseLine('25rb x 3').consumed, 3);
      expect(parseLine('25rb X 3').amount, 75000);
      expect(parseLine('25rb x 3 food').consumed, 3);

      // x must be a standalone operator token.
      expect(parseLine('25rbx3').status, AmountExpressionStatus.invalid);
      expect(parseLine('25rbx 3').status, AmountExpressionStatus.invalid);
      expect(parseLine('25rb x3').amount, 25000);
      expect(parseLine('25rb x3').consumed, 1);
      expect(evaluateAmountExpression('25rb x3'), isNull);
      expect(evaluateAmountExpression('25rb x 3'), 75000);
      expect(evaluateAmountExpression('25rb X 3'), 75000);
    });

    test('accepts Unicode multiplication and division operators', () {
      expect(parseLine('25rb × 3').amount, 75000);
      expect(parseLine('25rb×3').amount, 75000);
      expect(parseLine('25rb × 3').consumed, 3);
      expect(parseLine('25rb×3').consumed, 1);
      expect(parseLine('90rb ÷ 3').amount, 30000);
      expect(parseLine('90rb÷3').amount, 30000);
      expect(evaluateAmountExpression('100rb × 2 + 5rb'), 205000);
      expect(evaluateAmountExpression('90rb ÷ 3'), 30000);
    });

    test('bare number operands are whole rupiah', () {
      expect(parseLine('3').amount, 3);
      expect(parseLine('1000').amount, 1000);
      expect(parseLine('1000 + 500').amount, 1500);
      expect(parseLine('1000/3*3').amount, 1000);
      expect(evaluateAmountExpression('50000'), 50000);
    });
  });

  group('exact rational arithmetic and rounding', () {
    test('keeps intermediate fractions exact', () {
      expect(parseLine('100rb / 3 * 3').amount, 100000);
      expect(parseLine('100rb/3*3').amount, 100000);
      expect(parseLine('100rb / 3 * 3').consumed, 5);
      expect(parseLine('100rb/3*3').consumed, 1);
      expect(parseLine('100rb / 3 * 3 food').amount, 100000);
      expect(parseLine('100rb / 3 * 3 food').consumed, 5);
      expect(evaluateAmountExpression('100rb / 3 * 3'), 100000);
    });

    test('rounds only the final result half up', () {
      expect(evaluateAmountExpression('100rb / 3'), 33333);
      expect(evaluateAmountExpression('100001 / 2'), 50001);
      expect(evaluateAmountExpression('100000 / 2'), 50000);
      expect(evaluateAmountExpression('99999 / 2'), 50000);
      expect(evaluateAmountExpression('1 / 2'), 1);
      expect(evaluateAmountExpression('100001 / 3'), 33334);
      expect(evaluateAmountExpression('100rb / 3 + 1'), 33334);
      expect(evaluateAmountExpression('99999 / 3'), 33333);
    });

    test('treats date-like slashes in standalone expressions as division', () {
      // Chat date extraction happens before amount parsing. In a standalone
      // form expression "25/12" is 25 divided by 12, which rounds to 2.
      expect(evaluateAmountExpression('25/12'), 2);
      expect(validateAmountExpression('25/12'), isNull);
    });
  });

  group('leading parse note preservation', () {
    test('leaves text after a valid expression as note tokens', () {
      final tokens = tokensOf('90rb / 3 food');
      final result = parse(tokens);
      expect(result.amount, 30000);
      expect(result.consumed, 3);
      expect(tokens.sublist(result.consumed).join(' '), 'food');

      final compact = tokensOf('25rb+10rb food');
      final compactResult = parse(compact);
      expect(compactResult.amount, 35000);
      expect(compactResult.consumed, 1);
      expect(compact.sublist(compactResult.consumed).join(' '), 'food');

      final grouped = tokensOf('25 rb + 10 rb makan');
      final groupedResult = parse(grouped);
      expect(groupedResult.amount, 35000);
      expect(groupedResult.consumed, 5);
      expect(grouped.sublist(groupedResult.consumed).join(' '), 'makan');
    });

    test('normal line with hyphens in note keeps amount and note', () {
      final tokens = tokensOf('25rb food - lunch');
      final result = parse(tokens);
      expect(result.status, AmountExpressionStatus.valid);
      expect(result.amount, 25000);
      expect(result.consumed, 1);
      expect(tokens.sublist(result.consumed).join(' '), 'food - lunch');
    });

    test('standalone + or - without an operand stays in the note', () {
      final cases = <String, String>{
        '25rb - promo': '- promo',
        '25rb + food': '+ food',
        '25rb +': '+',
        '25rb -': '-',
        '25rb -promo': '-promo',
        '25rb +10rb - promo': '- promo',
        '25rb + + promo': '+ + promo',
      };
      for (final entry in cases.entries) {
        final tokens = tokensOf(entry.key);
        final result = parse(tokens);
        expect(result.status, AmountExpressionStatus.valid, reason: entry.key);
        expect(
          result.amount,
          entry.key.startsWith('25rb +10rb') ? 35000 : 25000,
          reason: entry.key,
        );
        expect(
          tokens.sublist(result.consumed).join(' '),
          entry.value,
          reason: entry.key,
        );
      }
    });

    test('keeps +/- attached to a malformed number as invalid', () {
      expect(
        parseLine('25rb + 25.000 rb').status,
        AmountExpressionStatus.invalid,
      );
      expect(
        parseLine('25rb + 999999999999999999999').status,
        AmountExpressionStatus.invalid,
      );
      expect(parseLine('25rb + -5rb').status, AmountExpressionStatus.invalid);
    });

    test('attached +/- operators are not treated as note text', () {
      final attachedPlus = parseLine('25rb+');
      expect(attachedPlus.status, AmountExpressionStatus.invalid);
      expect(attachedPlus.errorCode, 'invalidAmount');
      expect(attachedPlus.consumed, 1);

      final attachedWord = parseLine('25rb+food');
      expect(attachedWord.status, AmountExpressionStatus.invalid);
      expect(attachedWord.errorCode, 'invalidAmount');
      expect(attachedWord.consumed, 1);

      final attachedMinus = parseLine('25rb-promo');
      expect(attachedMinus.status, AmountExpressionStatus.invalid);
      expect(attachedMinus.errorCode, 'invalidAmount');
      expect(attachedMinus.consumed, 1);
    });
  });

  group('malformed expressions', () {
    test('missing or non-numeric operands after operators are invalid', () {
      final cases = <String, int>{
        '25rb /': 2,
        '25rb *': 2,
        '25rb / food': 3,
        '25rb * food': 3,
        '25rb / 3 /': 4,
        '25rb x': 2,
        '25rb x food': 3,
        '25rb ×': 2,
        '25rb÷': 1,
        '25rb+': 1,
        '25rb+food': 1,
      };
      for (final entry in cases.entries) {
        final result = parseLine(entry.key);
        expect(
          result.status,
          AmountExpressionStatus.invalid,
          reason: entry.key,
        );
        expect(result.amount, isNull, reason: entry.key);
        expect(result.errorCode, 'invalidAmount', reason: entry.key);
        expect(result.consumed, entry.value, reason: entry.key);
      }
    });

    test('parentheses are invalid', () {
      for (final input in [
        '(25rb + 10rb)',
        '25rb + (10rb)',
        '25rb / (5)',
        '(25rb)',
      ]) {
        expect(evaluateAmountExpression(input), isNull, reason: input);
        expect(validateAmountExpression(input), 'invalidAmount', reason: input);
      }
      final leading = parse(['(25rb', '+', '10rb)']);
      expect(leading.status, AmountExpressionStatus.invalid);
      expect(leading.errorCode, 'invalidAmount');
      expect(leading.consumed, 1);
    });

    test('leading plus and minus are not unary operators', () {
      expect(evaluateAmountExpression('+500rb'), isNull);
      expect(validateAmountExpression('+500rb'), 'invalidAmount');
      expect(evaluateAmountExpression('-25rb'), isNull);
      expect(validateAmountExpression('-25rb'), 'invalidAmount');

      final plus = parse(['+500rb']);
      expect(plus.status, AmountExpressionStatus.invalid);
      expect(plus.errorCode, 'invalidAmount');
      expect(plus.consumed, 1);

      final minus = parse(['-25rb']);
      expect(minus.status, AmountExpressionStatus.invalid);
      expect(minus.errorCode, 'invalidAmount');
      expect(minus.consumed, 1);
    });

    test('malformed amount formats are invalid', () {
      for (final input in [
        '25.5',
        '1,555rb',
        '25.000 rb',
        '25rbx3',
        'abc',
        '25rb rb',
        '25rb food',
      ]) {
        expect(evaluateAmountExpression(input), isNull, reason: input);
        expect(validateAmountExpression(input), 'invalidAmount', reason: input);
      }
      final groupedSuffix = parseLine('25.000 rb');
      expect(groupedSuffix.status, AmountExpressionStatus.invalid);
      expect(groupedSuffix.errorCode, 'invalidAmount');
      expect(groupedSuffix.consumed, 2);
    });

    test('strict form helpers reject dangling operators and trailing text', () {
      for (final input in [
        '25rb +',
        '25rb -',
        '25rb - promo',
        '25rb + food',
        '25rb + -5rb',
        '25rb /',
      ]) {
        expect(evaluateAmountExpression(input), isNull, reason: input);
        expect(validateAmountExpression(input), 'invalidAmount', reason: input);
      }
    });
  });

  group('zero, negative, division by zero, and limits', () {
    test('division by zero returns divisionByZero', () {
      final spaced = parseLine('25rb / 0');
      expect(spaced.status, AmountExpressionStatus.invalid);
      expect(spaced.errorCode, 'divisionByZero');
      expect(spaced.consumed, 3);

      final compact = parseLine('25rb/0');
      expect(compact.errorCode, 'divisionByZero');
      expect(compact.consumed, 1);

      final zeroWithSuffix = parseLine('25rb / 0rb');
      expect(zeroWithSuffix.errorCode, 'divisionByZero');
      expect(zeroWithSuffix.consumed, 3);

      final chain = parseLine('25rb / 3 / 0');
      expect(chain.errorCode, 'divisionByZero');
      expect(chain.consumed, 5);

      final earlier = parseLine('25rb / 0 + 5rb');
      expect(earlier.errorCode, 'divisionByZero');
      expect(earlier.consumed, 3);

      final later = parseLine('25rb + 10rb / 0');
      expect(later.errorCode, 'divisionByZero');
      expect(later.consumed, 5);

      for (final input in [
        '25rb / 0',
        '25rb/0',
        '25rb / 0rb',
        '25rb / 3 / 0',
      ]) {
        expect(evaluateAmountExpression(input), isNull, reason: input);
        expect(
          validateAmountExpression(input),
          'divisionByZero',
          reason: input,
        );
      }
    });

    test('zero or negative final values return nonPositiveResult', () {
      for (final entry in <String, int>{
        '25rb - 25rb': 3,
        '25rb - 30rb': 3,
        '25rb * 0': 3,
        '25rb / 3 - 25rb / 3': 7,
        '0': 1,
        '0 rb': 2,
        '1 / 3': 3,
      }.entries) {
        final result = parseLine(entry.key);
        expect(
          result.status,
          AmountExpressionStatus.invalid,
          reason: entry.key,
        );
        expect(result.amount, isNull, reason: entry.key);
        expect(result.errorCode, 'nonPositiveResult', reason: entry.key);
        expect(result.consumed, entry.value, reason: entry.key);
        expect(evaluateAmountExpression(entry.key), isNull, reason: entry.key);
        expect(
          validateAmountExpression(entry.key),
          'nonPositiveResult',
          reason: entry.key,
        );
      }

      // Negative intermediate values are fine when the final result is positive.
      expect(evaluateAmountExpression('25rb - 30rb + 10rb'), 5000);
      expect(evaluateAmountExpression('125rb - 50rb + 25rb'), 100000);
    });

    test('too-large operands and results return tooLarge', () {
      expect(evaluateAmountExpression('999999999999'), 999999999999);
      expect(evaluateAmountExpression('999999999998 + 1'), 999999999999);
      expect(evaluateAmountExpression('999999999999 / 2'), 500000000000);

      final cases = <String, int>{
        '1000000000000': 1,
        '1000000000000 / 2': 1,
        '999999999999 + 1': 3,
        '999999999999 * 2': 3,
        '99999999999999999999999999999999999999999999999999': 1,
        '100000000000000000000000000000000000000000000000 rb': 2,
      };
      for (final entry in cases.entries) {
        final result = parseLine(entry.key);
        expect(
          result.status,
          AmountExpressionStatus.invalid,
          reason: entry.key,
        );
        expect(result.errorCode, 'tooLarge', reason: entry.key);
        expect(result.consumed, entry.value, reason: entry.key);
        expect(evaluateAmountExpression(entry.key), isNull, reason: entry.key);
        expect(
          validateAmountExpression(entry.key),
          'tooLarge',
          reason: entry.key,
        );
      }
    });

    test('honors custom maxAmount', () {
      expect(evaluateAmountExpression('1000', maxAmount: 1000), 1000);
      expect(evaluateAmountExpression('1001', maxAmount: 1000), isNull);
      expect(validateAmountExpression('1001', maxAmount: 1000), 'tooLarge');
      expect(evaluateAmountExpression('500 + 500', maxAmount: 1000), 1000);
      expect(evaluateAmountExpression('500 + 600', maxAmount: 1000), isNull);
      expect(
        validateAmountExpression('500 + 600', maxAmount: 1000),
        'tooLarge',
      );
      // Operand exceeds max even though the final quotient would fit.
      expect(evaluateAmountExpression('1001 / 2', maxAmount: 1000), isNull);
      expect(validateAmountExpression('1001 / 2', maxAmount: 1000), 'tooLarge');
      // Half-up rounding may reach maxAmount exactly.
      expect(evaluateAmountExpression('999 + 1 / 2', maxAmount: 1000), 1000);
      expect(evaluateAmountExpression('998 + 1 / 2', maxAmount: 1000), 999);
      expect(evaluateAmountExpression('1000 - 1 / 3', maxAmount: 1000), 1000);
      expect(evaluateAmountExpression('1000 + 1 / 3', maxAmount: 1000), isNull);
      expect(
        validateAmountExpression('1000 + 1 / 3', maxAmount: 1000),
        'tooLarge',
      );

      final result = parse(['1001', 'makan'], maxAmount: 1000);
      expect(result.status, AmountExpressionStatus.invalid);
      expect(result.errorCode, 'tooLarge');
      expect(result.consumed, 1);
    });

    test('bounds operand count to 24', () {
      final atLimit = List.filled(24, '1').join(' + ');
      final overLimit = List.filled(25, '1').join(' + ');
      expect(evaluateAmountExpression(atLimit), 24);
      expect(evaluateAmountExpression(overLimit), isNull);
      expect(validateAmountExpression(overLimit), 'invalidAmount');

      final atResult = parse(tokensOf(atLimit));
      expect(atResult.status, AmountExpressionStatus.valid);
      expect(atResult.amount, 24);
      expect(atResult.consumed, 47);

      final overResult = parse(tokensOf(overLimit));
      expect(overResult.status, AmountExpressionStatus.invalid);
      expect(overResult.errorCode, 'invalidAmount');
      expect(overResult.consumed, 49);
    });

    test('long notes do not count toward the expression limit', () {
      final tokens = ['25rb', ...List.filled(100, 'catatan')];
      final result = parse(tokens);
      expect(result.status, AmountExpressionStatus.valid);
      expect(result.amount, 25000);
      expect(result.consumed, 1);
    });
  });

  group('form helper behavior', () {
    test('empty input is null for evaluate and invalidAmount for validate', () {
      expect(evaluateAmountExpression(''), isNull);
      expect(evaluateAmountExpression('   '), isNull);
      expect(validateAmountExpression(''), 'invalidAmount');
      expect(validateAmountExpression(' \t '), 'invalidAmount');
    });

    test('trims input and accepts multi-token expressions', () {
      expect(evaluateAmountExpression('  50000  '), 50000);
      expect(evaluateAmountExpression('  25rb + 10rb  '), 35000);
      expect(evaluateAmountExpression('\t25rb\n+\t10rb'), 35000);
      expect(validateAmountExpression(' 25rb + 10rb '), isNull);
    });

    test('reports error codes for invalid form expressions', () {
      expect(validateAmountExpression('25rb / 0'), 'divisionByZero');
      expect(validateAmountExpression('25rb - 30rb'), 'nonPositiveResult');
      expect(validateAmountExpression('1000000000000'), 'tooLarge');
      expect(validateAmountExpression('(25rb + 5rb)'), 'invalidAmount');
      expect(validateAmountExpression('25rb + -5rb'), 'invalidAmount');
      expect(validateAmountExpression('25rb +'), 'invalidAmount');
      expect(validateAmountExpression('25rb + food'), 'invalidAmount');
      expect(validateAmountExpression('not a number'), 'invalidAmount');
    });
  });
}
