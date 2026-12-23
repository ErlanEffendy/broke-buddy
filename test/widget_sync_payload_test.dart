import 'package:broke_buddy/data/database.dart';
import 'package:broke_buddy/data/widget_bridge.dart';
import 'package:broke_buddy/l10n/strings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _createdAt = DateTime(2026, 12, 1, 8);

ExpenseGroup _group(
  String id,
  String name, {
  int sortOrder = 0,
  DateTime? archivedAt,
}) {
  return ExpenseGroup(
    id: id,
    name: name,
    emoji: '',
    colorValue: 0xFF2F6B4F,
    scheduleType: 'monthly',
    cycleStartDate: '2026-12-01',
    iconKey: null,
    sortOrder: sortOrder,
    archivedAt: archivedAt,
    createdAt: _createdAt,
    updatedAt: _createdAt,
  );
}

GroupPeriod _period(
  String id,
  String groupId, {
  String start = '2026-12-01',
  String end = '2026-12-31',
  int? budget,
}) {
  return GroupPeriod(
    id: id,
    groupId: groupId,
    startDate: start,
    endDate: end,
    budgetAmount: budget,
    isTransition: false,
    createdAt: _createdAt,
    updatedAt: _createdAt,
  );
}

LedgerEntry _entry(
  String id,
  String kind,
  int amount, {
  String? groupId,
  String occurredOn = '2026-12-21',
  DateTime? deletedAt,
}) {
  return LedgerEntry(
    id: id,
    kind: kind,
    amount: amount,
    groupId: groupId,
    periodId: null,
    occurredOn: occurredOn,
    note: '',
    source: 'form',
    sourceChatId: null,
    createdAt: _createdAt,
    updatedAt: _createdAt,
    deletedAt: deletedAt,
  );
}

EntryTemplate _template(
  String id,
  String label, {
  String kind = 'expense',
  int amount = 10000,
  String? groupId,
  String note = '',
  DateTime? pinnedAt,
}) {
  return EntryTemplate(
    id: id,
    label: label,
    kind: kind,
    amount: amount,
    groupId: groupId,
    note: note,
    pinnedAt: pinnedAt,
    lastUsedAt: null,
    createdAt: _createdAt,
    updatedAt: _createdAt,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const id = IdStrings();
  const en = EnStrings();
  final today = DateTime(2026, 12, 21, 15, 30);

  test('computes safeToday, active groups and widget labels', () {
    final payload = buildWidgetSyncPayload(
      groups: [
        _group('g-food', 'Makan', sortOrder: 1),
        _group('g-transport', 'Transport', sortOrder: 3),
        _group(
          'g-archived',
          'Arsip',
          sortOrder: 9,
          archivedAt: DateTime(2026, 12, 2),
        ),
        _group('g-misc', 'Lainnya', sortOrder: 0),
      ],
      periods: [
        _period('p-food', 'g-food', budget: 220000),
        _period('p-transport', 'g-transport', budget: 110000),
        _period('p-archived', 'g-archived', budget: 999000),
      ],
      entries: [
        // 220000 - 55000 = 165000 over 11 days left = 15000/day.
        _entry(
          'e1',
          'expense',
          55000,
          groupId: 'g-food',
          occurredOn: '2026-12-20',
        ),
        // 110000 - 33000 = 77000 over 11 days left = 7000/day.
        _entry('e2', 'expense', 33000, groupId: 'g-transport'),
        _entry('e3', 'income', 500000),
        _entry(
          'e4',
          'expense',
          999000,
          groupId: 'g-food',
          deletedAt: _createdAt,
        ),
      ],
      templates: const [],
      today: today,
      s: id,
    );

    expect(payload.safeToday, 22000);
    expect(payload.safeDateKey, '2026-12-21');
    expect(
      payload.groups.map((g) => g.id).toList(),
      ['g-transport', 'g-food', 'g-misc'],
    );
    expect(payload.templates, isEmpty);
    expect(payload.labels['safeToday'], 'Sisa hari ini');
    expect(payload.labels['safeStale'], 'Buka aplikasi untuk update');
    expect(payload.labels['templateReady'], 'Template siap. Tekan Catat.');
    expect(payload.labels['templateMissing'], 'Template tidak tersedia');
    expect(payload.labels['expense'], 'Pengeluaran');

    final map = payload.toChannelMap();
    expect(map['safeToday'], 22000);
    expect(map['safeDateKey'], '2026-12-21');
    expect(map['groups'], [
      {'id': 'g-transport', 'name': 'Transport'},
      {'id': 'g-food', 'name': 'Makan'},
      {'id': 'g-misc', 'name': 'Lainnya'},
    ]);
    expect((map['labels'] as Map)['safeToday'], 'Sisa hari ini');
    expect(map['templates'], isEmpty);
  });

  test('safeToday is null when no active group has a budget', () {
    final payload = buildWidgetSyncPayload(
      groups: [
        _group('g1', 'Makan'),
        _group('g2', 'Arsip', archivedAt: _createdAt),
      ],
      periods: [
        _period('p1', 'g1'),
        _period('p2', 'g2', budget: 500000),
      ],
      entries: [_entry('e1', 'expense', 10000, groupId: 'g1')],
      templates: const [],
      today: today,
      s: en,
    );

    expect(payload.safeToday, isNull);
    expect(payload.safeDateKey, '2026-12-21');
    expect(payload.labels['safeToday'], 'Safe today');
    expect(payload.labels['safeStale'], 'Open app to refresh');
    expect(payload.labels['templateReady'], 'Template ready. Tap Save.');
    expect(payload.labels['templateMissing'], 'Template unavailable');
    expect(payload.toChannelMap()['safeToday'], isNull);
  });

  test('filters and orders pinned templates, capped at two', () {
    final payload = buildWidgetSyncPayload(
      groups: [
        _group('g-food', 'Makan', sortOrder: 1),
        _group('g-other', 'Transport', sortOrder: 2),
        _group('g-archived', 'Arsip', sortOrder: 3, archivedAt: _createdAt),
      ],
      periods: const [],
      entries: const [],
      templates: [
        _template(
          't1',
          'Kopi',
          amount: 18000,
          groupId: 'g-food',
          note: 'kopi susu',
          pinnedAt: DateTime(2026, 12, 10, 9),
        ),
        _template(
          't2',
          'Gojek',
          amount: 15000,
          groupId: 'g-other',
          note: 'ojek',
          pinnedAt: DateTime(2026, 12, 12, 9),
        ),
        _template(
          't3',
          'Makan siang',
          amount: 25000,
          groupId: 'g-food',
          note: 'nasi padang',
          pinnedAt: DateTime(2026, 12, 11, 9),
        ),
        // Unpinned, archived group, missing group, zero amount and bad kind
        // must all be excluded.
        _template('t4', 'Unpinned', amount: 10000, groupId: 'g-food'),
        _template(
          't5',
          'Archived group',
          amount: 5000,
          groupId: 'g-archived',
          pinnedAt: DateTime(2026, 12, 20, 9),
        ),
        _template(
          't6',
          'Zero',
          amount: 0,
          groupId: 'g-food',
          pinnedAt: DateTime(2026, 12, 20, 9),
        ),
        _template(
          't7',
          'Bad kind',
          kind: 'debt',
          amount: 5000,
          groupId: 'g-food',
          pinnedAt: DateTime(2026, 12, 20, 9),
        ),
        _template(
          't8',
          'No group',
          amount: 5000,
          pinnedAt: DateTime(2026, 12, 21, 9),
        ),
      ],
      today: today,
      s: en,
    );

    expect(payload.templates, const [
      WidgetTemplateInfo(
        id: 't2',
        label: 'Gojek',
        kind: 'expense',
        amount: 15000,
        groupId: 'g-other',
        note: 'ojek',
      ),
      WidgetTemplateInfo(
        id: 't3',
        label: 'Makan siang',
        kind: 'expense',
        amount: 25000,
        groupId: 'g-food',
        note: 'nasi padang',
      ),
    ]);
    expect((payload.toChannelMap()['templates'] as List).first, {
      'id': 't2',
      'label': 'Gojek',
      'kind': 'expense',
      'amount': 15000,
      'groupId': 'g-other',
      'note': 'ojek',
    });
  });

  test('breaks pin ties by lower-case label then id and keeps income', () {
    final samePin = DateTime(2026, 12, 10, 9);
    final payload = buildWidgetSyncPayload(
      groups: [_group('g-food', 'Makan')],
      periods: const [],
      entries: const [],
      templates: [
        _template(
          'b',
          'beta',
          amount: 1000,
          groupId: 'g-food',
          pinnedAt: samePin,
        ),
        _template(
          'a',
          'Alpha',
          amount: 2000,
          groupId: 'g-food',
          pinnedAt: samePin,
        ),
        _template(
          'c',
          'alpha',
          amount: 3000,
          groupId: 'g-food',
          pinnedAt: samePin,
        ),
        _template(
          'gaji',
          'Gaji',
          kind: 'income',
          amount: 500000,
          pinnedAt: DateTime(2026, 12, 11, 9),
        ),
      ],
      today: today,
      s: en,
    );

    expect(payload.templates.map((t) => t.id).toList(), ['gaji', 'a']);
    expect(payload.templates.first.kind, 'income');
    expect(payload.templates.first.groupId, isNull);
    expect(payload.templates[1].label, 'Alpha');
  });

  test('WidgetBridge.syncWidgetData sends the extended payload', () async {
    const channel = MethodChannel('broke_buddy/widget');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    await WidgetBridge.syncWidgetData(
      groups: [_group('g-food', 'Makan', sortOrder: 1)],
      s: id,
      safeToday: 22000,
      safeDateKey: '2026-12-21',
      templates: const [
        WidgetTemplateInfo(
          id: 't1',
          label: 'Kopi',
          kind: 'expense',
          amount: 18000,
          groupId: 'g-food',
          note: 'kopi susu',
        ),
      ],
    );

    expect(calls, hasLength(1));
    expect(calls.single.method, 'syncWidgetData');
    final args = Map<String, Object?>.from(calls.single.arguments as Map);
    expect(args['safeToday'], 22000);
    expect(args['safeDateKey'], '2026-12-21');
    final groups = (args['groups'] as List)
        .map((item) => Map<String, Object?>.from(item as Map))
        .toList();
    expect(groups, [
      {'id': 'g-food', 'name': 'Makan'},
    ]);
    final labels = Map<String, Object?>.from(args['labels'] as Map);
    expect(labels['safeToday'], 'Sisa hari ini');
    expect(labels['safeStale'], 'Buka aplikasi untuk update');
    expect(labels['templateReady'], 'Template siap. Tekan Catat.');
    expect(labels['templateMissing'], 'Template tidak tersedia');
    expect(labels['save'], 'Catat');
    expect(labels['expense'], 'Pengeluaran');
    final templates = (args['templates'] as List)
        .map((item) => Map<String, Object?>.from(item as Map))
        .toList();
    expect(templates, [
      {
        'id': 't1',
        'label': 'Kopi',
        'kind': 'expense',
        'amount': 18000,
        'groupId': 'g-food',
        'note': 'kopi susu',
      },
    ]);
  });
}
