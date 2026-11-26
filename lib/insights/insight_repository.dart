import '../entries/entry.dart';

enum InsightCategory { productivity, coping, identity, general }

class InsightDraft {
  const InsightDraft({
    required this.context,
    required this.category,
    required this.advice,
    this.identity,
    this.entryId,
    this.stateLabel,
    this.periodLabel,
  });

  final String context;
  final InsightCategory category;
  final List<String> advice;
  final String? identity;
  final int? entryId;
  final StateLabel? stateLabel;
  final StateLabel? periodLabel;
}

class SavedInsight {
  const SavedInsight({
    required this.id,
    required this.draft,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final InsightDraft draft;
  final DateTime createdAt;
  final DateTime updatedAt;
}

abstract interface class InsightStore {
  Future<List<SavedInsight>> readInsights({bool trashed = false});
  Future<SavedInsight> createInsight(InsightDraft draft);
  Future<SavedInsight> updateInsight(int id, InsightDraft draft);
  Future<void> trashInsight(int id);
  Future<void> restoreInsight(int id);
}
