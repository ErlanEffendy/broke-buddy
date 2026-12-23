import 'dart:convert';

/// Ledger source recorded on entries posted by a recurring rule.
const String entrySourceRecurring = 'recurring';

/// Chat message kind for a pending recurring-review card.
const String chatKindRecurringDue = 'recurring_due';

/// Rule mode that posts due occurrences automatically.
const String recurringModeAuto = 'auto';

/// Rule mode that creates a pending review card for each due occurrence.
const String recurringModeReview = 'review';

/// Occurrence status waiting for a confirm/skip decision.
const String recurringStatusPendingReview = 'pendingReview';

/// Occurrence status once its ledger entry has been posted.
const String recurringStatusPosted = 'posted';

/// Occurrence status once the user skipped it.
const String recurringStatusSkipped = 'skipped';

/// Frozen snapshot of a rule stored on each occurrence at materialization
/// time. Later rule edits never change already-materialized occurrences.
class RecurringSnapshot {
  final String mode; // auto / review
  final String kind; // expense / income
  final int amount;
  final String? groupId;
  final String note;
  final String dueOn;
  final String frequency; // monthly / weekly

  const RecurringSnapshot({
    required this.mode,
    required this.kind,
    required this.amount,
    this.groupId,
    required this.note,
    required this.dueOn,
    required this.frequency,
  });

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'kind': kind,
    'amount': amount,
    'groupId': groupId,
    'note': note,
    'dueOn': dueOn,
    'frequency': frequency,
  };

  factory RecurringSnapshot.fromJson(Map<String, dynamic> json) {
    final rawGroupId = json['groupId'];
    final groupId = rawGroupId is String && rawGroupId.isNotEmpty
        ? rawGroupId
        : null;
    return RecurringSnapshot(
      mode: json['mode'] as String? ?? recurringModeAuto,
      kind: json['kind'] as String? ?? 'expense',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      groupId: groupId,
      note: json['note'] as String? ?? '',
      dueOn: json['dueOn'] as String? ?? '',
      frequency: json['frequency'] as String? ?? 'monthly',
    );
  }

  String encode() => jsonEncode(toJson());

  /// Tolerant decode: returns null for missing, malformed or non-map values.
  static RecurringSnapshot? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return RecurringSnapshot.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }
}

/// Payload stored on a `recurring_due` chat message. The same payload (with
/// [status] set to `skipped`) stays on the message after a skip.
class RecurringDuePayload {
  final String occurrenceId;
  final String ruleId;
  final String dueOn;
  final String kind; // expense / income
  final int amount;
  final String? groupId;
  final String note;
  final String mode;
  final String status; // pendingReview / skipped

  const RecurringDuePayload({
    required this.occurrenceId,
    required this.ruleId,
    required this.dueOn,
    required this.kind,
    required this.amount,
    this.groupId,
    required this.note,
    required this.mode,
    required this.status,
  });

  factory RecurringDuePayload.fromSnapshot({
    required String occurrenceId,
    required String ruleId,
    required RecurringSnapshot snapshot,
    String status = recurringStatusPendingReview,
  }) {
    return RecurringDuePayload(
      occurrenceId: occurrenceId,
      ruleId: ruleId,
      dueOn: snapshot.dueOn,
      kind: snapshot.kind,
      amount: snapshot.amount,
      groupId: snapshot.groupId,
      note: snapshot.note,
      mode: snapshot.mode,
      status: status,
    );
  }

  /// Convenience alias for [RecurringDuePayload.fromSnapshot].
  factory RecurringDuePayload.withSnapshot({
    required String occurrenceId,
    required String ruleId,
    required RecurringSnapshot snapshot,
    String status = recurringStatusPendingReview,
  }) {
    return RecurringDuePayload.fromSnapshot(
      occurrenceId: occurrenceId,
      ruleId: ruleId,
      snapshot: snapshot,
      status: status,
    );
  }

  RecurringDuePayload copyWith({String? status}) {
    return RecurringDuePayload(
      occurrenceId: occurrenceId,
      ruleId: ruleId,
      dueOn: dueOn,
      kind: kind,
      amount: amount,
      groupId: groupId,
      note: note,
      mode: mode,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() => {
    'occurrenceId': occurrenceId,
    'ruleId': ruleId,
    'dueOn': dueOn,
    'kind': kind,
    'amount': amount,
    'groupId': groupId,
    'note': note,
    'mode': mode,
    'status': status,
  };

  factory RecurringDuePayload.fromJson(Map<String, dynamic> json) {
    final rawGroupId = json['groupId'];
    final groupId = rawGroupId is String && rawGroupId.isNotEmpty
        ? rawGroupId
        : null;
    return RecurringDuePayload(
      occurrenceId: json['occurrenceId'] as String? ?? '',
      ruleId: json['ruleId'] as String? ?? '',
      dueOn: json['dueOn'] as String? ?? '',
      kind: json['kind'] as String? ?? 'expense',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      groupId: groupId,
      note: json['note'] as String? ?? '',
      mode: json['mode'] as String? ?? recurringModeAuto,
      status: json['status'] as String? ?? recurringStatusPendingReview,
    );
  }

  String encode() => jsonEncode(toJson());

  /// Tolerant decode: returns null for missing, malformed or non-map values.
  static RecurringDuePayload? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return RecurringDuePayload.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }
}
