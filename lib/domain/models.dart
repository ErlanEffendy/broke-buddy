import 'package:flutter/foundation.dart';

import 'period_math.dart';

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

/// Metadata for an attachment stored locally under the app support folder.
@immutable
class AttachmentInfo {
  final String id;
  final String fileName;
  final String relativePath;
  final String? mimeType;
  final int sizeBytes;
  final int? width;
  final int? height;

  const AttachmentInfo({
    required this.id,
    required this.fileName,
    required this.relativePath,
    this.mimeType,
    required this.sizeBytes,
    this.width,
    this.height,
  });

  bool get isImage => (mimeType ?? '').startsWith('image/');

  Map<String, dynamic> toJson() => {
        'id': id,
        'fileName': fileName,
        'relativePath': relativePath,
        'mimeType': mimeType,
        'sizeBytes': sizeBytes,
        'width': width,
        'height': height,
      };

  factory AttachmentInfo.fromJson(Map<String, dynamic> json) {
    return AttachmentInfo(
      id: json['id'] as String? ?? '',
      fileName: json['fileName'] as String? ?? 'file',
      relativePath: json['relativePath'] as String? ?? '',
      mimeType: json['mimeType'] as String?,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
    );
  }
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

  /// For expenses only: `i_owe` or `owed_to_me` links the expense to a debt
  /// ledger entry. Null means a normal expense.
  final String? debtDirection;
  final List<AttachmentInfo> attachments;
  final String source;

  const EntryDraft({
    required this.id,
    required this.type,
    required this.amount,
    required this.occurredOn,
    this.groupId,
    this.note = '',
    this.personName,
    this.debtDirection,
    this.attachments = const [],
    this.source = 'form',
  });

  bool get hasDebtLink =>
      type == EntryType.expense &&
      (debtDirection == DebtKeys.iOwe || debtDirection == DebtKeys.owedToMe);

  EntryDraft copyWith({
    String? id,
    EntryType? type,
    int? amount,
    String? occurredOn,
    Object? groupId = _unset,
    String? note,
    Object? personName = _unset,
    Object? debtDirection = _unset,
    List<AttachmentInfo>? attachments,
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
      debtDirection: identical(debtDirection, _unset)
          ? this.debtDirection
          : debtDirection as String?,
      attachments: attachments ?? this.attachments,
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
        'debtDirection': debtDirection,
        'attachments': [for (final a in attachments) a.toJson()],
        'source': source,
      };

  factory EntryDraft.fromJson(Map<String, dynamic> json) {
    final rawAttachments = json['attachments'];
    return EntryDraft(
      id: json['id'] as String? ?? '',
      type: entryTypeFromKey(json['type'] as String?) ?? EntryType.expense,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      occurredOn: json['occurredOn'] as String? ?? '',
      groupId: json['groupId'] as String?,
      note: json['note'] as String? ?? '',
      personName: json['personName'] as String?,
      debtDirection: json['debtDirection'] as String?,
      attachments: rawAttachments is List
          ? [
              for (final item in rawAttachments)
                if (item is Map)
                  AttachmentInfo.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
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
  debtLinkInvalid,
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
  final String? groupIconKey;
  final int? groupColorValue;
  final String? periodId;
  final String? periodStart;
  final String? periodEnd;
  final List<DraftIssue> issues;

  const ValidatedDraft({
    required this.draft,
    this.groupName,
    this.groupEmoji,
    this.groupIconKey,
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
  final String? groupIconKey;
  final String? personName;

  /// Ledger entry id for expenses/income, used by receipt cards to resolve
  /// live expense-linked debt status.
  final String? entryId;

  /// For expenses linked to a debt, the debt direction.
  final String? debtDirection;

  /// UTC ISO timestamp set when the linked ledger entry is permanently
  /// deleted, so the receipt keeps showing a Deleted status.
  final String? deletedAt;

  /// Where the entry came from (`chat`, `form`, `widget`). Null on old
  /// receipts saved before this field existed.
  final String? source;

  /// Attachments saved with the entry.
  final List<AttachmentInfo> attachments;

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
    this.groupIconKey,
    this.personName,
    this.entryId,
    this.debtDirection,
    this.deletedAt,
    this.source,
    this.attachments = const [],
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
        'groupIconKey': groupIconKey,
        'personName': personName,
        'entryId': entryId,
        'debtDirection': debtDirection,
        'deletedAt': deletedAt,
        'source': source,
        'attachments': [for (final a in attachments) a.toJson()],
        'budgetAmount': budgetAmount,
        'periodSpent': periodSpent,
        'periodStart': periodStart,
        'periodEnd': periodEnd,
        'balanceAfter': balanceAfter,
      };

  factory ReceiptItem.fromJson(Map<String, dynamic> json) {
    final rawAttachments = json['attachments'];
    return ReceiptItem(
      type: entryTypeFromKey(json['type'] as String?) ?? EntryType.expense,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      occurredOn: json['occurredOn'] as String? ?? '',
      note: json['note'] as String? ?? '',
      groupName: json['groupName'] as String?,
      groupEmoji: json['groupEmoji'] as String?,
      groupIconKey: json['groupIconKey'] as String?,
      personName: json['personName'] as String?,
      entryId: json['entryId'] as String?,
      debtDirection: json['debtDirection'] as String?,
      deletedAt: json['deletedAt'] as String?,
      source: json['source'] as String?,
      attachments: rawAttachments is List
          ? [
              for (final item in rawAttachments)
                if (item is Map)
                  AttachmentInfo.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      budgetAmount: (json['budgetAmount'] as num?)?.toInt(),
      periodSpent: (json['periodSpent'] as num?)?.toInt(),
      periodStart: json['periodStart'] as String?,
      periodEnd: json['periodEnd'] as String?,
      balanceAfter: (json['balanceAfter'] as num?)?.toInt(),
    );
  }
}

enum ExpenseDebtState { unpaid, partial, paid }

/// Live status of an expense that is linked to a debt ledger entry.
class ExpenseDebtStatus {
  final String expenseId;
  final String debtId;
  final String personName;
  final String direction;
  final int total;
  final int paid;

  const ExpenseDebtStatus({
    required this.expenseId,
    required this.debtId,
    required this.personName,
    required this.direction,
    required this.total,
    required this.paid,
  });

  int get remaining => total - paid;

  ExpenseDebtState get state {
    if (paid <= 0) return ExpenseDebtState.unpaid;
    if (paid >= total) return ExpenseDebtState.paid;
    return ExpenseDebtState.partial;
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

/// Preview of changing a monthly group's cycle start date.
///
/// In [immediate] mode the group only has its first period with no entries,
/// so that period can be re-dated. Otherwise existing periods stay untouched:
/// [latestExisting] is the last one, [transition] is the optional bridge to
/// the first new cycle, and [newPeriods] are the upcoming regular cycles.
class CycleChangePreview {
  final bool immediate;
  final String cycleStartDate;
  final PeriodRange? latestExisting;
  final PeriodRange? transition;
  final List<PeriodRange> newPeriods;
  final int? copiedBudget;

  const CycleChangePreview({
    required this.immediate,
    required this.cycleStartDate,
    required this.latestExisting,
    required this.transition,
    required this.newPeriods,
    required this.copiedBudget,
  });
}
