import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/date_keys.dart';
import '../domain/chat_payload.dart';
import '../domain/models.dart';
import 'database.dart';
import 'ledger_service.dart';

const Uuid _uuid = Uuid();
const Object _unset = Object();

const int _maxAmount = 999999999999; // Rp999,999,999,999 sanity cap
const int _maxLabelLength = 40;
const int _maxPinned = 2;

/// Ledger source recorded for entries saved from a template in the app.
const String entrySourceTemplate = 'template';

/// Saved frequent-entry templates for one-tap quick add (app and widget) and
/// chat suggestions. All writes are validated here; templates never bypass
/// [LedgerService.saveDrafts].
class TemplateService {
  /// Maximum number of templates that may be pinned at once.
  static const int maxPinnedTemplates = _maxPinned;

  /// Maximum template label length (in Unicode code points).
  static const int maxLabelLength = _maxLabelLength;

  final AppDatabase db;
  final LedgerService ledger;
  final DateTime Function() _clock;

  /// [clock] defaults to reading [LedgerService.now] on every call so both
  /// services stay aligned when the ledger uses a fixed test clock.
  TemplateService(this.db, this.ledger, {DateTime Function()? clock})
      : _clock = clock ?? _ledgerClock(ledger);

  static DateTime Function() _ledgerClock(LedgerService ledger) {
    return () => ledger.now;
  }

  DateTime get _now => _clock();

  // -------------------------------------------------------------------------
  // Queries
  // -------------------------------------------------------------------------

  /// All templates, pinned first (newest pin first), then most recently used,
  /// then newest created, then id. Deterministic.
  Future<List<EntryTemplate>> allTemplates() async {
    final rows = await db.select(db.entryTemplates).get();
    rows.sort(_compareAll);
    return rows;
  }

  Future<EntryTemplate?> getTemplate(String id) {
    return (db.select(db.entryTemplates)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Pinned templates ordered by newest pin first, then newest created.
  Future<List<EntryTemplate>> pinnedTemplates() async {
    final rows = await (db.select(db.entryTemplates)
          ..where((t) => t.pinnedAt.isNotNull()))
        .get();
    rows.sort(_comparePinned);
    return rows;
  }

  /// Pinned templates that can currently be used for quick add, ordered by
  /// pin time (newest first) then label. Invalid entries (archived/missing
  /// group, bad kind/amount) are skipped. Capped at [maxPinnedTemplates].
  Future<List<EntryTemplate>> widgetPinnedTemplates() async {
    final rows = await pinnedTemplates();
    rows.sort(_compareWidgetPinned);
    final usable = <EntryTemplate>[];
    for (final template in rows) {
      if (usable.length >= _maxPinned) break;
      if (await _isUsableForSave(template)) usable.add(template);
    }
    return usable;
  }

  // -------------------------------------------------------------------------
  // Mutations
  // -------------------------------------------------------------------------

  Future<EntryTemplate> createTemplate({
    required String label,
    required EntryType type,
    required int amount,
    String? groupId,
    String note = '',
    bool pin = false,
  }) async {
    _validateType(type);
    final cleanLabel = _validateLabel(label);
    _validateAmount(amount);
    final id = _uuid.v4();

    await db.transaction(() async {
      final resolvedGroupId = await _validateGroupForType(type, groupId);
      if (pin) await _assertPinAvailable();
      final timestamp = _now;
      await db.into(db.entryTemplates).insert(
            EntryTemplatesCompanion.insert(
              id: id,
              label: cleanLabel,
              kind: type.key,
              amount: amount,
              groupId: Value(resolvedGroupId),
              note: Value(note.trim()),
              pinnedAt: Value(pin ? timestamp : null),
              createdAt: timestamp,
              updatedAt: timestamp,
            ),
          );
    });

    return (await getTemplate(id))!;
  }

  Future<void> updateTemplate(
    String id, {
    String? label,
    EntryType? type,
    int? amount,
    Object? groupId = _unset,
    String? note,
    bool? pin,
  }) async {
    await db.transaction(() async {
      final existing = await getTemplate(id);
      if (existing == null) throw const LedgerException('templateNotFound');

      final existingType = entryTypeFromKey(existing.kind);
      final newType = type ?? existingType;
      if (newType == null) throw const LedgerException('invalidTemplate');
      _validateType(newType);

      final newLabel = label == null ? existing.label : _validateLabel(label);
      final newAmount = amount ?? existing.amount;
      _validateAmount(newAmount);
      final newNote = note == null ? existing.note : note.trim();

      String? newGroupId;
      if (newType == EntryType.income) {
        newGroupId = null;
      } else {
        final requestedGroupId =
            identical(groupId, _unset) ? existing.groupId : groupId as String?;
        newGroupId = await _validateGroupForType(newType, requestedGroupId);
      }

      final timestamp = _now;
      DateTime? newPinnedAt;
      if (pin == null) {
        newPinnedAt = existing.pinnedAt;
      } else if (pin) {
        if (existing.pinnedAt != null) {
          newPinnedAt = existing.pinnedAt;
        } else {
          await _assertPinAvailable(excludeId: id);
          newPinnedAt = timestamp;
        }
      } else {
        newPinnedAt = null;
      }

      await (db.update(db.entryTemplates)..where((t) => t.id.equals(id)))
          .write(
        EntryTemplatesCompanion(
          label: Value(newLabel),
          kind: Value(newType.key),
          amount: Value(newAmount),
          groupId: Value(newGroupId),
          note: Value(newNote),
          pinnedAt: Value(newPinnedAt),
          updatedAt: Value(timestamp),
        ),
      );
    });
  }

  /// Deletes a template. Deleting a missing id is a no-op.
  Future<void> deleteTemplate(String id) async {
    await (db.delete(db.entryTemplates)..where((t) => t.id.equals(id))).go();
  }

  /// Pins or unpins a template, enforcing [maxPinnedTemplates].
  Future<void> setPinned(String id, bool pinned) async {
    await db.transaction(() async {
      final existing = await getTemplate(id);
      if (existing == null) throw const LedgerException('templateNotFound');
      if (pinned) {
        if (existing.pinnedAt != null) return;
        await _assertPinAvailable(excludeId: id);
      } else if (existing.pinnedAt == null) {
        return;
      }
      final timestamp = _now;
      await (db.update(db.entryTemplates)..where((t) => t.id.equals(id)))
          .write(
        EntryTemplatesCompanion(
          pinnedAt: Value(pinned ? timestamp : null),
          updatedAt: Value(timestamp),
        ),
      );
    });
  }

  /// Saves a single ledger entry from [templateId] and appends the matching
  /// receipt card to Chat. Also used by the home-screen widget by passing
  /// `source: entrySourceWidget`.
  ///
  /// Everything is validated before saving: on failure nothing is written and
  /// the template's `lastUsedAt` is left untouched.
  Future<ReceiptItem> saveFromTemplate(
    String templateId, {
    String? occurredOn,
    String source = entrySourceTemplate,
    String? noteOverride,
  }) async {
    final template = await getTemplate(templateId);
    if (template == null) throw const LedgerException('templateNotFound');

    final parsedType = entryTypeFromKey(template.kind);
    if (parsedType != EntryType.expense && parsedType != EntryType.income) {
      throw const LedgerException('invalidTemplate');
    }
    final type = parsedType!;
    _validateAmount(template.amount);

    String? groupId;
    if (type == EntryType.expense) {
      groupId = await _validateGroupForType(type, template.groupId);
    }

    final useDate = occurredOn ?? ledger.todayKey;
    if (!isDateKeyValid(useDate)) {
      throw const LedgerException('invalidDraft', detail: 'invalidDate');
    }

    final note = noteOverride ??
        (template.note.trim().isEmpty ? template.label : template.note);
    final draft = EntryDraft(
      id: _uuid.v4(),
      type: type,
      amount: template.amount,
      occurredOn: useDate,
      groupId: type == EntryType.expense ? groupId : null,
      note: note,
      source: source,
    );

    final receipts = await ledger.saveDrafts([draft]);
    final receipt = receipts.single;
    await ledger.appendBuddyMessage(
      kind: chatKindReceipt,
      payload: ChatReceiptPayload(items: [receipt]).encode(),
    );
    await touchTemplate(templateId);
    return receipt;
  }

  /// Marks a template as just used (`lastUsedAt` and `updatedAt` = now).
  Future<void> touchTemplate(String id) async {
    final timestamp = _now;
    final updated =
        await (db.update(db.entryTemplates)..where((t) => t.id.equals(id)))
            .write(
      EntryTemplatesCompanion(
        lastUsedAt: Value(timestamp),
        updatedAt: Value(timestamp),
      ),
    );
    if (updated == 0) throw const LedgerException('templateNotFound');
  }

  // -------------------------------------------------------------------------
  // Validation
  // -------------------------------------------------------------------------

  void _validateType(EntryType type) {
    if (type != EntryType.expense && type != EntryType.income) {
      throw const LedgerException('invalidTemplate');
    }
  }

  String _validateLabel(String raw) {
    final label = raw.trim();
    if (label.isEmpty) throw const LedgerException('templateLabelRequired');
    if (label.runes.length > _maxLabelLength) {
      throw const LedgerException('templateLabelTooLong');
    }
    return label;
  }

  void _validateAmount(int amount) {
    if (amount <= 0 || amount > _maxAmount) {
      throw const LedgerException('templateInvalidAmount');
    }
  }

  Future<String?> _validateGroupForType(
    EntryType type,
    String? groupId,
  ) async {
    // Income is always global, regardless of what was passed in.
    if (type == EntryType.income) return null;
    if (groupId == null || groupId.trim().isEmpty) {
      throw const LedgerException('groupNotFound');
    }
    final group = await ledger.getGroup(groupId);
    if (group == null) throw const LedgerException('groupNotFound');
    if (group.archivedAt != null) {
      throw const LedgerException('groupArchived');
    }
    return groupId;
  }

  Future<void> _assertPinAvailable({String? excludeId}) async {
    final pinned = await (db.select(db.entryTemplates)
          ..where((t) => t.pinnedAt.isNotNull()))
        .get();
    final others = pinned.where((t) => t.id != excludeId).length;
    if (others >= _maxPinned) {
      throw const LedgerException('templatePinLimit');
    }
  }

  Future<bool> _isUsableForSave(EntryTemplate template) async {
    final type = entryTypeFromKey(template.kind);
    if (type != EntryType.expense && type != EntryType.income) return false;
    if (template.amount <= 0 || template.amount > _maxAmount) return false;
    if (type == EntryType.income) return true;
    final groupId = template.groupId;
    if (groupId == null || groupId.trim().isEmpty) return false;
    final group = await ledger.getGroup(groupId);
    return group != null && group.archivedAt == null;
  }

  // -------------------------------------------------------------------------
  // Ordering
  // -------------------------------------------------------------------------

  static int _compareNullableDesc(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return b.compareTo(a);
  }

  int _comparePinned(EntryTemplate a, EntryTemplate b) {
    final byPinned = _compareNullableDesc(a.pinnedAt, b.pinnedAt);
    if (byPinned != 0) return byPinned;
    final byCreated = b.createdAt.compareTo(a.createdAt);
    if (byCreated != 0) return byCreated;
    return a.id.compareTo(b.id);
  }

  int _compareWidgetPinned(EntryTemplate a, EntryTemplate b) {
    final byPinned = _compareNullableDesc(a.pinnedAt, b.pinnedAt);
    if (byPinned != 0) return byPinned;
    final byLabel = a.label.toLowerCase().compareTo(b.label.toLowerCase());
    if (byLabel != 0) return byLabel;
    final byRawLabel = a.label.compareTo(b.label);
    if (byRawLabel != 0) return byRawLabel;
    return a.id.compareTo(b.id);
  }

  int _compareAll(EntryTemplate a, EntryTemplate b) {
    // Pinned first, newest pin first, unpinned last.
    final byPinned = _compareNullableDesc(a.pinnedAt, b.pinnedAt);
    if (byPinned != 0) return byPinned;
    // Most recently used first, never-used last.
    final byUsed = _compareNullableDesc(a.lastUsedAt, b.lastUsedAt);
    if (byUsed != 0) return byUsed;
    // Newest created first.
    final byCreated = b.createdAt.compareTo(a.createdAt);
    if (byCreated != 0) return byCreated;
    return a.id.compareTo(b.id);
  }
}
