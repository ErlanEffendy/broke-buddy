import 'package:flutter/foundation.dart';

const Object _unset = Object();

/// The kinds of records a chat line or form can produce.
enum EntryType {
  expense,
  income,
  debtBorrow,
  debtRepay,
  debtLend,
  debtCollect,
}

extension EntryTypeX on EntryType {
  String get key => switch (this) {
        EntryType.expense => 'expense',
        EntryType.income => 'income',
        EntryType.debtBorrow => 'debt_borrow',
        EntryType.debtRepay => 'debt_repay',
        EntryType.debtLend => 'debt_lend',
        EntryType.debtCollect => 'debt_collect',
      };

  bool get isExpense => this == EntryType.expense;
  bool get isIncome => this == EntryType.income;
  bool get isDebt => !isExpense && !isIncome;
  bool get isDebtIncrease =>
      this == EntryType.debtBorrow || this == EntryType.debtLend;
}

EntryType? entryTypeFromKey(String? key) {
  for (final type in EntryType.values) {
    if (type.key == key) return type;
  }
  return null;
}

/// Date-only storage keys for debt directions and ledger actions.
class DebtKeys {
  static const String iOwe = 'i_owe';
  static const String owedToMe = 'owed_to_me';

  static const String borrow = 'borrow';
  static const String repay = 'repay';
  static const String lend = 'lend';
  static const String collect = 'collect';
}

/// A mutable-in-UI entry draft shared by the chat parser, form and editor.
@immutable
class EntryDraft {
  final String id;
  final EntryType type;
  final int amount;
  final String occurredOn;
  final String? groupId;
  final String note;
  final String? personName;
  final String source;

  const EntryDraft({
    required this.id,
    required this.type,
    required this.amount,
    required this.occurredOn,
    this.groupId,
    this.note = '',
    this.personName,
    this.source = 'form',
  });

  EntryDraft copyWith({
    String? id,
    EntryType? type,
    int? amount,
    String? occurredOn,
    Object? groupId = _unset,
    String? note,
    Object? personName = _unset,
    String? source,
  }) {
    return EntryDraft(
      id: id ?? this.id,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      occurredOn: occurredOn ?? this.occurredOn,
      groupId: identical(groupId, _unset) ? this.groupId : groupId as String?,
      note: note ?? this.note,
      personName:
          identical(personName, _unset) ? this.personName : personName as String?,
      source: source ?? this.source,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.key,
        'amount': amount,
        'occurredOn': occurredOn,
        'groupId': groupId,
        'note': note,
        'personName': personName,
        'source': source,
      };

  factory EntryDraft.fromJson(Map<String, dynamic> json) {
    return EntryDraft(
      id: json['id'] as String? ?? '',
      type: entryTypeFromKey(json['type'] as String?) ?? EntryType.expense,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      occurredOn: json['occurredOn'] as String? ?? '',
      groupId: json['groupId'] as String?,
      note: json['note'] as String? ?? '',
      personName: json['personName'] as String?,
      source: json['source'] as String? ?? 'chat',
    );
  }
}

enum ParseErrorCode {
  emptyLine,
  missingAmount,
  invalidAmount,
  invalidDate,
  missingPerson,
}

class ParseFailure {
  final String raw;
  final ParseErrorCode code;
  final String? detail;

  const ParseFailure({required this.raw, required this.code, this.detail});

  Map<String, dynamic> toJson() => {
        'raw': raw,
        'code': code.name,
        'detail': detail,
      };

  factory ParseFailure.fromJson(Map<String, dynamic> json) {
    final codeName = json['code'] as String?;
    return ParseFailure(
      raw: json['raw'] as String? ?? '',
      code: ParseErrorCode.values.firstWhere(
        (value) => value.name == codeName,
        orElse: () => ParseErrorCode.missingAmount,
      ),
      detail: json['detail'] as String?,
    );
  }
}

enum DraftIssueCode {
  invalidDate,
  amountInvalid,
  groupMissing,
  groupNotFound,
  periodMissing,
  personMissing,
  debtNotFound,
  overpay,
}

class DraftIssue {
  final DraftIssueCode code;
  final String? detail;

  const DraftIssue(this.code, {this.detail});
}

/// A draft after resolving its group and period against the current database.
class ValidatedDraft {
  final EntryDraft draft;
  final String? groupName;
  final String? groupEmoji;
  final int? groupColorValue;
  final String? periodId;
  final String? periodStart;
  final String? periodEnd;
  final List<DraftIssue> issues;

  const ValidatedDraft({
    required this.draft,
    this.groupName,
    this.groupEmoji,
    this.groupColorValue,
    this.periodId,
    this.periodStart,
    this.periodEnd,
    this.issues = const [],
  });

  bool get isValid => issues.isEmpty;
}

/// A saved record as shown on its chat receipt card.
@immutable
class ReceiptItem {
  final EntryType type;
  final int amount;
  final String occurredOn;
  final String note;
  final String? groupName;
  final String? groupEmoji;
  final String? personName;

  /// Budget snapshot at save time. `budgetAmount == null` means no budget.
  final int? budgetAmount;
  final int? periodSpent;
  final String? periodStart;
  final String? periodEnd;

  /// Debt balance for this person + direction after saving, when relevant.
  final int? balanceAfter;

  const ReceiptItem({
    required this.type,
    required this.amount,
    required this.occurredOn,
    required this.note,
    this.groupName,
    this.groupEmoji,
    this.personName,
    this.budgetAmount,
    this.periodSpent,
    this.periodStart,
    this.periodEnd,
    this.balanceAfter,
  });

  Map<String, dynamic> toJson() => {
        'type': type.key,
        'amount': amount,
        'occurredOn': occurredOn,
        'note': note,
        'groupName': groupName,
        'groupEmoji': groupEmoji,
        'personName': personName,
        'budgetAmount': budgetAmount,
        'periodSpent': periodSpent,
        'periodStart': periodStart,
        'periodEnd': periodEnd,
        'balanceAfter': balanceAfter,
      };

  factory ReceiptItem.fromJson(Map<String, dynamic> json) {
    return ReceiptItem(
      type: entryTypeFromKey(json['type'] as String?) ?? EntryType.expense,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      occurredOn: json['occurredOn'] as String? ?? '',
      note: json['note'] as String? ?? '',
      groupName: json['groupName'] as String?,
      groupEmoji: json['groupEmoji'] as String?,
      personName: json['personName'] as String?,
      budgetAmount: (json['budgetAmount'] as num?)?.toInt(),
      periodSpent: (json['periodSpent'] as num?)?.toInt(),
      periodStart: json['periodStart'] as String?,
      periodEnd: json['periodEnd'] as String?,
      balanceAfter: (json['balanceAfter'] as num?)?.toInt(),
    );
  }
}

/// Exception carrying a stable code that the UI maps to localized copy.
class LedgerException implements Exception {
  final String code;
  final String? detail;

  const LedgerException(this.code, {this.detail});

  @override
  String toString() => 'LedgerException($code, $detail)';
}
