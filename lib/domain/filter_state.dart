import '../core/date_keys.dart';

enum DateRangePreset { today, last7, last30, thisMonth, lastMonth, allTime, custom }

enum DebtDirectionFilter { all, owe, receivable }

enum DebtStatusFilter { active, paid, all }

enum DebtSort { largest, smallest, newestActivity, oldestActivity, name }

enum SummarySort { newest, oldest, largest }

T _enumByName<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is! String) return fallback;
  for (final value in values) {
    if (value.name == raw) return value;
  }
  return fallback;
}

class SummaryFilterState {
  final DateRangePreset preset;
  final String? startKey;
  final String? endKey;
  final SummarySort sort;

  const SummaryFilterState({
    required this.preset,
    this.startKey,
    this.endKey,
    required this.sort,
  });

  const SummaryFilterState.defaults()
      : preset = DateRangePreset.thisMonth,
        startKey = null,
        endKey = null,
        sort = SummarySort.newest;

  SummaryFilterState copyWith({
    DateRangePreset? preset,
    String? startKey,
    String? endKey,
    SummarySort? sort,
  }) {
    return SummaryFilterState(
      preset: preset ?? this.preset,
      startKey: startKey ?? this.startKey,
      endKey: endKey ?? this.endKey,
      sort: sort ?? this.sort,
    );
  }

  Map<String, dynamic> toJson() => {
        'preset': preset.name,
        'startKey': startKey,
        'endKey': endKey,
        'sort': sort.name,
      };

  factory SummaryFilterState.fromJson(Map<String, dynamic> json) {
    final preset = _enumByName(
      DateRangePreset.values,
      json['preset'],
      DateRangePreset.thisMonth,
    );
    var startKey = json['startKey'] as String?;
    var endKey = json['endKey'] as String?;
    if (preset == DateRangePreset.custom &&
        (startKey == null ||
            endKey == null ||
            !isDateKeyValid(startKey) ||
            !isDateKeyValid(endKey) ||
            startKey.compareTo(endKey) > 0)) {
      return const SummaryFilterState.defaults();
    }
    if (preset != DateRangePreset.custom) {
      startKey = null;
      endKey = null;
    }
    return SummaryFilterState(
      preset: preset,
      startKey: startKey,
      endKey: endKey,
      sort: _enumByName(
        SummarySort.values,
        json['sort'],
        SummarySort.newest,
      ),
    );
  }
}

class DebtsFilterState {
  final DateRangePreset datePreset;
  final String? startKey;
  final String? endKey;
  final DebtDirectionFilter direction;
  final DebtStatusFilter status;
  final DebtSort sort;

  const DebtsFilterState({
    required this.datePreset,
    this.startKey,
    this.endKey,
    required this.direction,
    required this.status,
    required this.sort,
  });

  const DebtsFilterState.defaults()
      : datePreset = DateRangePreset.allTime,
        startKey = null,
        endKey = null,
        direction = DebtDirectionFilter.all,
        status = DebtStatusFilter.active,
        sort = DebtSort.largest;

  Map<String, dynamic> toJson() => {
        'datePreset': datePreset.name,
        'startKey': startKey,
        'endKey': endKey,
        'direction': direction.name,
        'status': status.name,
        'sort': sort.name,
      };

  factory DebtsFilterState.fromJson(Map<String, dynamic> json) {
    final datePreset = _enumByName(
      DateRangePreset.values,
      json['datePreset'],
      DateRangePreset.allTime,
    );
    var startKey = json['startKey'] as String?;
    var endKey = json['endKey'] as String?;
    if (datePreset == DateRangePreset.custom &&
        (startKey == null ||
            endKey == null ||
            !isDateKeyValid(startKey) ||
            !isDateKeyValid(endKey) ||
            startKey.compareTo(endKey) > 0)) {
      return const DebtsFilterState.defaults();
    }
    if (datePreset != DateRangePreset.custom) {
      startKey = null;
      endKey = null;
    }
    return DebtsFilterState(
      datePreset: datePreset,
      startKey: startKey,
      endKey: endKey,
      direction: _enumByName(
        DebtDirectionFilter.values,
        json['direction'],
        DebtDirectionFilter.all,
      ),
      status: _enumByName(
        DebtStatusFilter.values,
        json['status'],
        DebtStatusFilter.active,
      ),
      sort: _enumByName(DebtSort.values, json['sort'], DebtSort.largest),
    );
  }
}
