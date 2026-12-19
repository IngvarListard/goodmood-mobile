import '../entries/entry.dart';

enum InsightCategory { productivity, coping, identity, general }

/// Включительный диапазон оценки шкалы для условия подсказки.
class InsightCondition {
  const InsightCondition(this.scaleId, this.from, this.to);

  final String scaleId;
  final int from;
  final int to;

  @override
  bool operator ==(Object other) =>
      other is InsightCondition &&
      other.scaleId == scaleId &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(scaleId, from, to);
}

class InsightDraft {
  const InsightDraft({
    required this.text,
    this.conditions = const [],
    this.entryId,
  });

  final String text;
  final List<InsightCondition> conditions;
  final int? entryId;
}

/// Отдельное добровольное свидетельство «Мне помогло».
class InsightHelpedEvent {
  const InsightHelpedEvent({
    required this.id,
    required this.insightId,
    required this.at,
  });

  final int id;
  final int insightId;
  final DateTime at;

  @override
  bool operator ==(Object other) =>
      other is InsightHelpedEvent &&
      other.id == id &&
      other.insightId == insightId &&
      other.at == at;

  @override
  int get hashCode => Object.hash(id, insightId, at);
}

class SavedInsight {
  const SavedInsight({
    required this.id,
    required this.text,
    required this.conditions,
    required this.entryId,
    required this.createdAt,
    required this.updatedAt,
    required this.trashedAt,
    required this.helpedEvents,
    required this.context,
    required this.category,
    required this.advice,
    required this.identity,
    required this.stateLabel,
    required this.periodLabel,
  });

  final int id;

  /// Свободный авторский текст; null у нетронутой прежней мысли.
  final String? text;
  final List<InsightCondition> conditions;
  final int? entryId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? trashedAt;
  final List<InsightHelpedEvent> helpedEvents;

  /// Прежние поля сохраняются независимо и не перезаписываются API.
  final String? context;
  final InsightCategory? category;
  final List<String> advice;
  final String? identity;
  final StateLabel? stateLabel;
  final StateLabel? periodLabel;
}

abstract interface class InsightStore {
  Future<List<SavedInsight>> readInsights({bool trashed = false});
  Future<SavedInsight?> readInsightById(int id);
  Future<SavedInsight> createInsight(InsightDraft draft);
  Future<SavedInsight> updateInsight(int id, InsightDraft draft);
  Future<SavedInsight> updateInsightConditions(
    int id,
    List<InsightCondition> conditions,
  );
  Future<void> trashInsight(int id);
  Future<void> restoreInsight(int id);
  Future<InsightHelpedEvent> addHelpedEvent(int insightId);
  Future<void> removeHelpedEvent(int insightId, int eventId);
  Future<int?> readFirstInsightId(DateTime localDay);
  Future<Map<int, DateTime>> readLastFirstShownDays();
  Future<void> recordInsightFirstShown(int insightId, DateTime localDay);
}
