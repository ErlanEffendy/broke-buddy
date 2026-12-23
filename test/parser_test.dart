import 'package:broke_buddy/domain/models.dart';
import 'package:broke_buddy/domain/parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 21);
  final groups = [
    ParserGroup.fromParts(id: 'food', name: 'Makan', aliases: const ['food']),
    ParserGroup.fromParts(id: 'rent', name: 'Kos', aliases: const ['rent']),
    ParserGroup.fromParts(
      id: 'trip',
      name: 'Liburan Bali',
      aliases: const ['liburan'],
    ),
  ];

  LineOutcome parse(String line) =>
      parseChatLine(line, today: today, groups: groups);

  test('parses canonical expense format', () {
    final outcome = parse('25rb makan nasi padang');
    expect(outcome, isA<ParsedLine>());
    final draft = (outcome as ParsedLine).draft;
    expect(draft.type, EntryType.expense);
    expect(draft.amount, 25000);
    expect(draft.groupId, 'food');
    expect(draft.note, 'nasi padang');
    expect(draft.occurredOn, '2026-12-21');
  });

  test('parses date prefix and English alias', () {
    final outcome = parse('kemarin 500rb rent');
    final draft = (outcome as ParsedLine).draft;
    expect(draft.amount, 500000);
    expect(draft.groupId, 'rent');
    expect(draft.occurredOn, '2026-12-20');
    expect(draft.note, '');
  });

  test('longest group alias wins', () {
    final draft = (parse('1,5jt liburan bali tiket') as ParsedLine).draft;
    expect(draft.amount, 1500000);
    expect(draft.groupId, 'trip');
    expect(draft.note, 'tiket');
  });

  test('missing group still parses and leaves note intact', () {
    final draft = (parse('75rb paketan') as ParsedLine).draft;
    expect(draft.amount, 75000);
    expect(draft.groupId, isNull);
    expect(draft.note, 'paketan');
  });

  test('parses explicit date tokens', () {
    expect(
      (parse('5/12 25rb makan') as ParsedLine).draft.occurredOn,
      '2026-12-05',
    );
    expect(
      (parse('5 des 25rb makan') as ParsedLine).draft.occurredOn,
      '2026-12-05',
    );
    expect(
      (parse('2026-11-03 25rb makan') as ParsedLine).draft.occurredOn,
      '2026-11-03',
    );
    expect(
      (parse('5 december 2025 25rb makan') as ParsedLine).draft.occurredOn,
      '2025-12-05',
    );
  });

  test('invalid date is rejected', () {
    final outcome = parse('31/02 25rb makan');
    expect(outcome, isA<FailedLine>());
    expect((outcome as FailedLine).failure.code, ParseErrorCode.invalidDate);
  });

  test('amount formats', () {
    expect((parse('25k makan') as ParsedLine).draft.amount, 25000);
    expect((parse('25 rb makan') as ParsedLine).draft.amount, 25000);
    expect((parse('25.000 makan') as ParsedLine).draft.amount, 25000);
    expect((parse('Rp25.000 makan') as ParsedLine).draft.amount, 25000);
    expect((parse('Rp 25.000 makan') as ParsedLine).draft.amount, 25000);
    expect((parse('1,5jt makan') as ParsedLine).draft.amount, 1500000);
    expect((parse('1.5 juta makan') as ParsedLine).draft.amount, 1500000);
    expect((parse('2juta makan') as ParsedLine).draft.amount, 2000000);
  });

  test('income command', () {
    final draft = (parse('+500rb uang bulanan bokap') as ParsedLine).draft;
    expect(draft.type, EntryType.income);
    expect(draft.amount, 500000);
    expect(draft.groupId, isNull);
    expect(draft.note, 'uang bulanan bokap');
  });

  test('borrow and repay commands', () {
    final borrow = (parse('pinjam cici 200rb buat makan') as ParsedLine).draft;
    expect(borrow.type, EntryType.debtBorrow);
    expect(borrow.personName, 'cici');
    expect(borrow.amount, 200000);
    expect(borrow.note, 'buat makan');

    final repay =
        (parse('kemarin bayar utang cici 100rb') as ParsedLine).draft;
    expect(repay.type, EntryType.debtRepay);
    expect(repay.personName, 'cici');
    expect(repay.amount, 100000);
    expect(repay.occurredOn, '2026-12-20');
  });

  test('English keywords work regardless of the UI language', () {
    final borrow = (parse('yesterday borrow cici 200k') as ParsedLine).draft;
    expect(borrow.type, EntryType.debtBorrow);
    expect(borrow.personName, 'cici');
    expect(borrow.occurredOn, '2026-12-20');
    final repay = (parse('repay cici 50rb') as ParsedLine).draft;
    expect(repay.type, EntryType.debtRepay);
    expect(repay.amount, 50000);
  });

  test('linked debt expense commands (utang / piutang)', () {
    final owe = (parse('utang cici 25rb makan nasi padang') as ParsedLine).draft;
    expect(owe.type, EntryType.expense);
    expect(owe.amount, 25000);
    expect(owe.groupId, 'food');
    expect(owe.note, 'nasi padang');
    expect(owe.personName, 'cici');
    expect(owe.debtDirection, DebtKeys.iOwe);

    final owed =
        (parse('kemarin piutang cici 25rb makan') as ParsedLine).draft;
    expect(owed.type, EntryType.expense);
    expect(owed.groupId, 'food');
    expect(owed.personName, 'cici');
    expect(owed.debtDirection, DebtKeys.owedToMe);
    expect(owed.occurredOn, '2026-12-20');

    final missingPerson = parse('utang 25rb makan');
    expect(
      (missingPerson as FailedLine).failure.code,
      ParseErrorCode.missingPerson,
    );
  });

  test('collect and English linked-debt keywords', () {
    final collect = (parse('terima cici 50rb') as ParsedLine).draft;
    expect(collect.type, EntryType.debtCollect);
    expect(collect.personName, 'cici');
    expect(collect.amount, 50000);

    final collectEn =
        (parse('2026-12-20 collect cici 40rb cicilan') as ParsedLine).draft;
    expect(collectEn.type, EntryType.debtCollect);
    expect(collectEn.personName, 'cici');
    expect(collectEn.note, 'cicilan');
    expect(collectEn.occurredOn, '2026-12-20');

    final owe = (parse('owe budi 10rb makan') as ParsedLine).draft;
    expect(owe.type, EntryType.expense);
    expect(owe.personName, 'budi');
    expect(owe.debtDirection, DebtKeys.iOwe);

    final owed = (parse('owed budi 15rb rent') as ParsedLine).draft;
    expect(owed.type, EntryType.expense);
    expect(owed.groupId, 'rent');
    expect(owed.debtDirection, DebtKeys.owedToMe);
  });

  test('borrow without person is rejected', () {
    final outcome = parse('pinjam 200rb');
    expect((outcome as FailedLine).failure.code, ParseErrorCode.missingPerson);
  });

  test('total-like line is rejected, not parsed as expense', () {
    final outcome = parse('Total 2550k');
    expect(outcome, isA<FailedLine>());
    expect((outcome as FailedLine).failure.code, ParseErrorCode.missingAmount);
  });

  test('two amounts without group order is not guessed', () {
    // Amount must be first; a prose line is a clear error, never a silent guess.
    final outcome = parse('makan 25rb');
    expect(outcome, isA<FailedLine>());
  });

  test('multi-line message keeps good lines and reports bad ones', () {
    final outcomes = parseChatMessage(
      '25rb makan nasi padang\n\ntotal 100rb\n+500rb gaji',
      today: today,
      groups: groups,
    );
    expect(outcomes.length, 3);
    expect(outcomes[0], isA<ParsedLine>());
    expect(outcomes[1], isA<FailedLine>());
    expect((outcomes[2] as ParsedLine).draft.type, EntryType.income);
  });

  test('expense amount expressions support all operators and precedence', () {
    expect((parse('25rb + 10rb food') as ParsedLine).draft.amount, 35000);
    expect((parse('25rb - 5rb food') as ParsedLine).draft.amount, 20000);
    expect((parse('25rb * 2 food') as ParsedLine).draft.amount, 50000);
    expect((parse('25rb x 2 food') as ParsedLine).draft.amount, 50000);
    expect((parse('25rb × 2 food') as ParsedLine).draft.amount, 50000);
    expect((parse('25rb / 2 food') as ParsedLine).draft.amount, 12500);
    expect((parse('25rb ÷ 2 food') as ParsedLine).draft.amount, 12500);
    expect((parse('25rb + 10rb * 2 food') as ParsedLine).draft.amount, 45000);
    expect((parse('100rb - 20rb / 2 food') as ParsedLine).draft.amount, 90000);
  });

  test('expense expression split rounds to nearest rupiah', () {
    final draft = (parse('100rb / 3 food') as ParsedLine).draft;
    expect(draft.amount, 33333);
    expect(draft.groupId, 'food');
    expect(draft.note, '');
  });

  test('compact expense expression without spaces', () {
    final draft = (parse('25rb+10rb food') as ParsedLine).draft;
    expect(draft.amount, 35000);
    expect(draft.groupId, 'food');
  });

  test('income amount expressions', () {
    final draft = (parse('+50rb + 25rb bonus') as ParsedLine).draft;
    expect(draft.type, EntryType.income);
    expect(draft.amount, 75000);
    expect(draft.note, 'bonus');

    final spaced = (parse('+ 90rb / 3 gaji') as ParsedLine).draft;
    expect(spaced.type, EntryType.income);
    expect(spaced.amount, 30000);
    expect(spaced.note, 'gaji');

    final plain = (parse('+50rb uang bulanan') as ParsedLine).draft;
    expect(plain.type, EntryType.income);
    expect(plain.amount, 50000);
    expect(plain.note, 'uang bulanan');
  });

  test('double plus income marker is invalid', () {
    final outcome = parse('++50rb bonus');
    expect(outcome, isA<FailedLine>());
    expect((outcome as FailedLine).failure.code, ParseErrorCode.invalidAmount);
  });

  test('debt commands accept amount expressions', () {
    final borrow = (parse('pinjam budi 25rb + 5rb') as ParsedLine).draft;
    expect(borrow.type, EntryType.debtBorrow);
    expect(borrow.personName, 'budi');
    expect(borrow.amount, 30000);
    expect(borrow.note, '');

    final repay = (parse('bayar utang budi 50rb / 2') as ParsedLine).draft;
    expect(repay.type, EntryType.debtRepay);
    expect(repay.personName, 'budi');
    expect(repay.amount, 25000);

    final collect = (parse('terima budi 25rb + 5rb cicilan') as ParsedLine).draft;
    expect(collect.type, EntryType.debtCollect);
    expect(collect.personName, 'budi');
    expect(collect.amount, 30000);
    expect(collect.note, 'cicilan');
  });

  test('linked debt expense accepts amount expressions', () {
    final owe =
        (parse('utang budi 90rb / 3 food lunch') as ParsedLine).draft;
    expect(owe.type, EntryType.expense);
    expect(owe.amount, 30000);
    expect(owe.personName, 'budi');
    expect(owe.groupId, 'food');
    expect(owe.note, 'lunch');
    expect(owe.debtDirection, DebtKeys.iOwe);

    final owed =
        (parse('piutang budi 20rb + 5rb makan nasi') as ParsedLine).draft;
    expect(owed.type, EntryType.expense);
    expect(owed.amount, 25000);
    expect(owed.personName, 'budi');
    expect(owed.groupId, 'food');
    expect(owed.note, 'nasi');
    expect(owed.debtDirection, DebtKeys.owedToMe);
  });

  test('date prefix works with amount expression', () {
    final draft = (parse('25/12 25rb + 10rb food') as ParsedLine).draft;
    expect(draft.occurredOn, '2026-12-25');
    expect(draft.amount, 35000);
    expect(draft.groupId, 'food');
  });

  test('division by zero is invalidAmount', () {
    final outcome = parse('25rb / 0 food');
    expect(outcome, isA<FailedLine>());
    expect((outcome as FailedLine).failure.code, ParseErrorCode.invalidAmount);

    final income = parse('+50rb / 0 bonus');
    expect(income, isA<FailedLine>());
    expect((income as FailedLine).failure.code, ParseErrorCode.invalidAmount);

    final debt = parse('pinjam budi 25rb / 0');
    expect(debt, isA<FailedLine>());
    expect((debt as FailedLine).failure.code, ParseErrorCode.invalidAmount);
  });

  test('non-positive expression result is invalidAmount', () {
    for (final line in ['25rb - 25rb food', '25rb - 30rb food']) {
      final outcome = parse(line);
      expect(outcome, isA<FailedLine>(), reason: line);
      expect(
        (outcome as FailedLine).failure.code,
        ParseErrorCode.invalidAmount,
        reason: line,
      );
    }
  });

  test('hyphen in note is preserved', () {
    final draft = (parse('25rb food - lunch') as ParsedLine).draft;
    expect(draft.amount, 25000);
    expect(draft.groupId, 'food');
    expect(draft.note, '- lunch');
  });

  test('malformed standalone operator stays in note', () {
    final plus = (parse('25rb + promo') as ParsedLine).draft;
    expect(plus.amount, 25000);
    expect(plus.groupId, isNull);
    expect(plus.note, '+ promo');

    final minus = (parse('25rb - promo') as ParsedLine).draft;
    expect(minus.amount, 25000);
    expect(minus.groupId, isNull);
    expect(minus.note, '- promo');

    final trailing = (parse('25rb + 10rb - promo') as ParsedLine).draft;
    expect(trailing.amount, 35000);
    expect(trailing.groupId, isNull);
    expect(trailing.note, '- promo');
  });
}
