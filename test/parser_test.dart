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
}
