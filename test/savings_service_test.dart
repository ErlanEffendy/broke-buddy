import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/savings_service.dart';
import 'package:broke_buddy/domain/models.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SavingsService service;
  late DateTime clock;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() async {
    clock = DateTime(2026, 12, 21, 10);
    db = AppDatabase(NativeDatabase.memory());
    service = SavingsService(db, clock: () => clock);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> expectLedgerError(
    Future<dynamic> Function() action,
    String code, {
    String? detail,
  }) {
    return expectLater(
      action(),
      throwsA(
        isA<LedgerException>()
            .having((e) => e.code, 'code', code)
            .having((e) => e.detail, 'detail', detail),
      ),
    );
  }

  test('createGoal stores defaults and trims fields', () async {
    final goal = await service.createGoal(
      name: '  Dana Darurat  ',
      targetAmount: 5000000,
      targetDate: '2027-06-30',
      iconKey: '  shield  ',
      colorValue: 0xFF123456,
      note: '  6 bulan pengeluaran  ',
    );
    expect(goal.id, isNotEmpty);
    expect(goal.name, 'Dana Darurat');
    expect(goal.targetAmount, 5000000);
    expect(goal.targetDate, '2027-06-30');
    expect(goal.iconKey, 'shield');
    expect(goal.colorValue, 0xFF123456);
    expect(goal.note, '6 bulan pengeluaran');
    expect(goal.sortOrder, 0);
    expect(goal.archivedAt, isNull);
    expect(goal.createdAt, clock);
    expect(goal.updatedAt, clock);
    expect((await service.getGoal(goal.id))?.name, 'Dana Darurat');
    expect(await service.getGoal('missing'), isNull);

    final defaulted = await service.createGoal(
      name: 'Liburan',
      targetAmount: 1000000,
      iconKey: '   ',
      note: '  ',
    );
    expect(defaulted.targetDate, isNull);
    expect(defaulted.iconKey, isNull);
    expect(defaulted.colorValue, 0xFF2F6B4F);
    expect(defaulted.note, '');
    expect(defaulted.sortOrder, 1);
  });

  test('createGoal validates name, target amount and target date', () async {
    await expectLedgerError(
      () => service.createGoal(name: '   ', targetAmount: 1000),
      'nameRequired',
    );
    await expectLedgerError(
      () => service.createGoal(name: 'x' * 81, targetAmount: 1000),
      'nameTooLong',
    );
    await expectLedgerError(
      () => service.createGoal(name: 'Kopi', targetAmount: 0),
      'invalidTargetAmount',
    );
    await expectLedgerError(
      () => service.createGoal(name: 'Kopi', targetAmount: -5),
      'invalidTargetAmount',
    );
    await expectLedgerError(
      () => service.createGoal(name: 'Kopi', targetAmount: 1000000000000),
      'invalidTargetAmount',
    );
    await expectLedgerError(
      () => service.createGoal(
        name: 'Kopi',
        targetAmount: 1000,
        targetDate: '2027-02-30',
      ),
      'invalidDate',
    );
    await expectLedgerError(
      () => service.createGoal(
        name: 'Kopi',
        targetAmount: 1000,
        targetDate: '',
      ),
      'invalidDate',
    );

    // Boundary values are accepted and failed attempts stored nothing.
    final maxed = await service.createGoal(
      name: 'x' * 80,
      targetAmount: 999999999999,
      targetDate: '2028-02-29',
    );
    expect(maxed.name.length, 80);
    expect(maxed.targetAmount, 999999999999);
    expect(await service.allGoals(), hasLength(1));
  });

  test('updateGoal updates only provided fields and clears explicit nulls',
      () async {
    final goal = await service.createGoal(
      name: 'Dana Darurat',
      targetAmount: 5000000,
      targetDate: '2027-06-30',
      iconKey: 'shield',
      colorValue: 0xFF123456,
      note: 'awal',
    );

    clock = DateTime(2026, 12, 22, 9);
    await service.updateGoal(goal.id, name: '  Dana Darurat 6x ', note: '  baru  ');
    var updated = (await service.getGoal(goal.id))!;
    expect(updated.name, 'Dana Darurat 6x');
    expect(updated.note, 'baru');
    expect(updated.targetAmount, 5000000);
    expect(updated.targetDate, '2027-06-30');
    expect(updated.iconKey, 'shield');
    expect(updated.colorValue, 0xFF123456);
    expect(updated.createdAt, goal.createdAt);
    expect(updated.updatedAt, clock);

    clock = DateTime(2026, 12, 23, 9);
    await service.updateGoal(
      goal.id,
      targetAmount: 7500000,
      colorValue: 0xFFABCDEF,
    );
    updated = (await service.getGoal(goal.id))!;
    expect(updated.targetAmount, 7500000);
    expect(updated.colorValue, 0xFFABCDEF);
    expect(updated.targetDate, '2027-06-30');
    expect(updated.iconKey, 'shield');
    expect(updated.updatedAt, clock);

    clock = DateTime(2026, 12, 24, 9);
    await service.updateGoal(goal.id, targetDate: null, iconKey: null);
    updated = (await service.getGoal(goal.id))!;
    expect(updated.targetDate, isNull);
    expect(updated.iconKey, isNull);
    expect(updated.name, 'Dana Darurat 6x');
    expect(updated.updatedAt, clock);

    await service.updateGoal(
      goal.id,
      iconKey: '  ',
      targetDate: '2028-01-15',
    );
    updated = (await service.getGoal(goal.id))!;
    expect(updated.iconKey, isNull);
    expect(updated.targetDate, '2028-01-15');
  });

  test('updateGoal validates fields and rejects missing goals', () async {
    final goal = await service.createGoal(
      name: 'Dana Darurat',
      targetAmount: 5000000,
      targetDate: '2027-06-30',
    );

    await expectLedgerError(
      () => service.updateGoal('missing', name: 'X'),
      'goalNotFound',
    );
    await expectLedgerError(
      () => service.updateGoal(goal.id, name: '  '),
      'nameRequired',
    );
    await expectLedgerError(
      () => service.updateGoal(goal.id, name: 'x' * 81),
      'nameTooLong',
    );
    await expectLedgerError(
      () => service.updateGoal(goal.id, targetAmount: 0),
      'invalidTargetAmount',
    );
    await expectLedgerError(
      () => service.updateGoal(goal.id, targetAmount: 1000000000000),
      'invalidTargetAmount',
    );
    await expectLedgerError(
      () => service.updateGoal(goal.id, targetDate: '2027-13-01'),
      'invalidDate',
    );

    final stored = (await service.getGoal(goal.id))!;
    expect(stored.name, 'Dana Darurat');
    expect(stored.targetAmount, 5000000);
    expect(stored.targetDate, '2027-06-30');
    expect(stored.updatedAt, goal.updatedAt);
  });

  test('contributions update balance and list newest first', () async {
    final goal = await service.createGoal(
      name: 'Dana Darurat',
      targetAmount: 1000000,
    );
    final first = await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 100000,
      occurredOn: '2026-12-01',
      note: '  awal  ',
    );
    expect(first.id, isNotEmpty);
    expect(first.goalId, goal.id);
    expect(first.kind, 'deposit');
    expect(first.amount, 100000);
    expect(first.occurredOn, '2026-12-01');
    expect(first.note, 'awal');
    expect(first.createdAt, clock);
    expect(first.updatedAt, clock);

    clock = DateTime(2026, 12, 22, 9);
    final second = await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 50000,
    );
    expect(second.occurredOn, '2026-12-22');
    expect(second.note, '');
    expect(second.kind, 'deposit');

    clock = DateTime(2026, 12, 23, 9);
    final third = await service.addContribution(
      goalId: goal.id,
      deposit: false,
      amount: 30000,
      occurredOn: '2026-12-22',
      note: 'tarik',
    );
    expect(third.kind, 'withdraw');
    expect(third.note, 'tarik');

    expect(await service.balanceFor(goal.id), 120000);
    expect(await service.balanceFor('missing'), 0);

    // Same occurredOn breaks ties by createdAt descending.
    final rows = await service.contributionsFor(goal.id);
    expect(rows.map((r) => r.id), [third.id, second.id, first.id]);
    expect(rows.every((r) => r.goalId == goal.id), isTrue);
    expect(await service.contributionsFor('missing'), isEmpty);

    // Adding a contribution touches the goal.
    final touched = (await service.getGoal(goal.id))!;
    expect(touched.updatedAt, clock);
    expect(touched.createdAt, DateTime(2026, 12, 21, 10));
  });

  test('addContribution validates goal, amount, date and balance', () async {
    final goal = await service.createGoal(
      name: 'Dana Darurat',
      targetAmount: 1000000,
    );

    await expectLedgerError(
      () => service.addContribution(
        goalId: 'missing',
        deposit: true,
        amount: 1000,
      ),
      'goalNotFound',
    );
    await expectLedgerError(
      () => service.addContribution(
        goalId: goal.id,
        deposit: true,
        amount: 0,
      ),
      'invalidDraft',
      detail: 'amountInvalid',
    );
    await expectLedgerError(
      () => service.addContribution(
        goalId: goal.id,
        deposit: true,
        amount: -5,
      ),
      'invalidDraft',
      detail: 'amountInvalid',
    );
    await expectLedgerError(
      () => service.addContribution(
        goalId: goal.id,
        deposit: true,
        amount: 1000000000000,
      ),
      'invalidDraft',
      detail: 'amountInvalid',
    );
    await expectLedgerError(
      () => service.addContribution(
        goalId: goal.id,
        deposit: true,
        amount: 1000,
        occurredOn: '2026-02-30',
      ),
      'invalidDraft',
      detail: 'invalidDate',
    );
    await expectLedgerError(
      () => service.addContribution(
        goalId: goal.id,
        deposit: false,
        amount: 1000,
      ),
      'insufficientGoalBalance',
    );
    expect(await service.balanceFor(goal.id), 0);
    expect(await service.contributionsFor(goal.id), isEmpty);

    await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 100000,
      occurredOn: '2026-12-01',
    );
    await expectLedgerError(
      () => service.addContribution(
        goalId: goal.id,
        deposit: false,
        amount: 100001,
        occurredOn: '2026-12-02',
      ),
      'insufficientGoalBalance',
    );
    expect(await service.balanceFor(goal.id), 100000);

    // Withdrawing the exact balance is allowed.
    final withdraw = await service.addContribution(
      goalId: goal.id,
      deposit: false,
      amount: 100000,
      occurredOn: '2026-12-02',
    );
    expect(withdraw.kind, 'withdraw');
    expect(await service.balanceFor(goal.id), 0);

    // The maximum amount is accepted.
    final big = await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 999999999999,
      occurredOn: '2026-12-03',
    );
    expect(big.amount, 999999999999);
    expect(await service.balanceFor(goal.id), 999999999999);
  });

  test('archiving hides goals and blocks new contributions idempotently',
      () async {
    final goal = await service.createGoal(
      name: 'Dana Darurat',
      targetAmount: 1000000,
    );
    final other = await service.createGoal(
      name: 'Liburan',
      targetAmount: 500000,
    );
    await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 200000,
      occurredOn: '2026-12-01',
    );

    clock = DateTime(2026, 12, 22, 9);
    await service.setGoalArchived(goal.id, true);
    final archived = (await service.getGoal(goal.id))!;
    expect(archived.archivedAt, clock);
    expect(archived.updatedAt, clock);

    // Idempotent: archiving again preserves the original timestamps.
    clock = DateTime(2026, 12, 23, 9);
    await service.setGoalArchived(goal.id, true);
    final archivedAgain = (await service.getGoal(goal.id))!;
    expect(archivedAgain.archivedAt, archived.archivedAt);
    expect(archivedAgain.updatedAt, archived.updatedAt);

    expect((await service.allGoals()).map((g) => g.id), [other.id]);
    expect(
      (await service.allGoals(includeArchived: true)).map((g) => g.id),
      [goal.id, other.id],
    );

    await expectLedgerError(
      () => service.addContribution(
        goalId: goal.id,
        deposit: true,
        amount: 1000,
      ),
      'goalArchived',
    );
    await expectLedgerError(
      () => service.addContribution(
        goalId: goal.id,
        deposit: false,
        amount: 1000,
      ),
      'goalArchived',
    );
    expect(await service.balanceFor(goal.id), 200000);

    clock = DateTime(2026, 12, 24, 9);
    await service.setGoalArchived(goal.id, false);
    final restored = (await service.getGoal(goal.id))!;
    expect(restored.archivedAt, isNull);
    expect(restored.updatedAt, clock);
    expect((await service.allGoals()).map((g) => g.id), [goal.id, other.id]);

    // Unarchiving again is a no-op.
    clock = DateTime(2026, 12, 25, 9);
    await service.setGoalArchived(goal.id, false);
    final stillRestored = (await service.getGoal(goal.id))!;
    expect(stillRestored.updatedAt, restored.updatedAt);

    // Restored goals accept contributions again.
    final added = await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 50000,
      occurredOn: '2026-12-05',
    );
    expect(added.amount, 50000);
    expect(await service.balanceFor(goal.id), 250000);

    await expectLedgerError(
      () => service.setGoalArchived('missing', true),
      'goalNotFound',
    );
  });

  test('deleting a deposit needed by later withdrawals is rejected', () async {
    final goal = await service.createGoal(
      name: 'Dana Darurat',
      targetAmount: 1000000,
    );
    final deposit = await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 100000,
      occurredOn: '2026-12-01',
    );
    clock = DateTime(2026, 12, 22, 9);
    final withdraw = await service.addContribution(
      goalId: goal.id,
      deposit: false,
      amount: 80000,
      occurredOn: '2026-12-02',
    );

    // Deleting the deposit would leave -80,000.
    clock = DateTime(2026, 12, 23, 9);
    await expectLedgerError(
      () => service.deleteContribution(deposit.id),
      'insufficientGoalBalance',
    );
    final unchanged = (await service.getGoal(goal.id))!;
    expect(unchanged.updatedAt, DateTime(2026, 12, 22, 9));
    expect(await service.balanceFor(goal.id), 20000);
    expect(await service.contributionsFor(goal.id), hasLength(2));

    // Deleting the withdrawal raises the balance and touches the goal.
    await service.deleteContribution(withdraw.id);
    expect(await service.balanceFor(goal.id), 100000);
    expect((await service.getGoal(goal.id))!.updatedAt, clock);

    // Now the deposit can be removed.
    clock = DateTime(2026, 12, 24, 9);
    await service.deleteContribution(deposit.id);
    expect(await service.balanceFor(goal.id), 0);
    expect(await service.contributionsFor(goal.id), isEmpty);
    expect((await service.getGoal(goal.id))!.updatedAt, clock);

    await expectLedgerError(
      () => service.deleteContribution('missing'),
      'contributionNotFound',
    );
  });

  test('deleting a deposit is allowed when balance stays non-negative',
      () async {
    final goal = await service.createGoal(
      name: 'Dana Darurat',
      targetAmount: 1000000,
    );
    final first = await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 100000,
      occurredOn: '2026-12-01',
    );
    final second = await service.addContribution(
      goalId: goal.id,
      deposit: true,
      amount: 50000,
      occurredOn: '2026-12-02',
    );
    clock = DateTime(2026, 12, 22, 9);
    await service.addContribution(
      goalId: goal.id,
      deposit: false,
      amount: 80000,
      occurredOn: '2026-12-03',
    );

    // 100,000 - 80,000 = 20,000 remains after removing the 50,000 deposit.
    await service.deleteContribution(second.id);
    expect(await service.balanceFor(goal.id), 20000);
    final remaining = await service.contributionsFor(goal.id);
    expect(remaining.map((c) => c.id), contains(first.id));
    expect(remaining, hasLength(2));
  });

  test('allGoals sorts by sortOrder then createdAt and filters archived',
      () async {
    final a = await service.createGoal(name: 'A', targetAmount: 1000);
    clock = DateTime(2026, 12, 21, 11);
    final b = await service.createGoal(name: 'B', targetAmount: 1000);
    clock = DateTime(2026, 12, 21, 12);
    final c = await service.createGoal(name: 'C', targetAmount: 1000);
    expect((await service.allGoals()).map((g) => g.id), [a.id, b.id, c.id]);

    // Reorder manually: C first, then A and B share sortOrder 5 so createdAt
    // (A at 10:00, B at 11:00) decides their order.
    await (db.update(db.savingsGoals)..where((t) => t.id.equals(c.id)))
        .write(const SavingsGoalsCompanion(sortOrder: Value(-1)));
    await (db.update(db.savingsGoals)..where((t) => t.id.equals(a.id)))
        .write(const SavingsGoalsCompanion(sortOrder: Value(5)));
    await (db.update(db.savingsGoals)..where((t) => t.id.equals(b.id)))
        .write(const SavingsGoalsCompanion(sortOrder: Value(5)));
    expect(
      (await service.allGoals()).map((g) => g.id),
      [c.id, a.id, b.id],
    );

    await service.setGoalArchived(b.id, true);
    expect((await service.allGoals()).map((g) => g.id), [c.id, a.id]);
    expect(
      (await service.allGoals(includeArchived: true)).map((g) => g.id),
      [c.id, a.id, b.id],
    );

    // New goals continue after the highest existing sortOrder, archived
    // goals included.
    final d = await service.createGoal(name: 'D', targetAmount: 1000);
    expect(d.sortOrder, 6);
  });
}
