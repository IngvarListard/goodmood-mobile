import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_dismissal.dart';
import 'package:goodmood_mobile/insights/insight_matching.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';

SavedInsight makeInsight({
  required int id,
  List<InsightCondition> conditions = const [],
  String? text,
  DateTime? createdAt,
  DateTime? updatedAt,
  DateTime? trashedAt,
  List<InsightHelpedEvent> helpedEvents = const [],
  int? entryId,
  String? legacyContext,
  List<String> legacyAdvice = const [],
}) => SavedInsight(
  id: id,
  text: text ?? 'Thought $id',
  conditions: conditions,
  entryId: entryId,
  createdAt: createdAt ?? DateTime.utc(2024, 1, 1, 12),
  updatedAt: updatedAt ?? createdAt ?? DateTime.utc(2024, 1, 1, 12),
  trashedAt: trashedAt,
  helpedEvents: helpedEvents,
  context: legacyContext,
  category: legacyContext == null ? null : InsightCategory.general,
  advice: legacyAdvice,
  identity: null,
  stateLabel: null,
  periodLabel: null,
);

SavedEntry makeEntry({
  required int id,
  required DateTime date,
  required Map<String, int> ratings,
  int? minute,
  DateTime? createdAt,
}) => SavedEntry(
  id: id,
  createdAt: createdAt ?? DateTime.utc(date.year, date.month, date.day, 9),
  entry: Entry(date: date, ratings: ratings, eventMinuteOfDay: minute),
);

class FakeEntryStore implements EntryStore {
  SavedEntry? latest;
  bool failLatest = false;

  @override
  Future<SavedEntry?> readLatest() async {
    if (failLatest) throw StateError('entries failed');
    return latest;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeInsightStore implements InsightStore {
  FakeInsightStore([List<SavedInsight> initial = const []])
    : items = List.of(initial);

  final List<SavedInsight> items;
  final Map<String, int> rotation = {};
  bool failRead = false;
  bool failRotation = false;
  int recordCalls = 0;
  int nextHelpedId = 1;

  @override
  Future<List<SavedInsight>> readInsights({bool trashed = false}) async {
    if (failRead) throw StateError('insights failed');
    return [
      for (final item in items)
        if ((item.trashedAt != null) == trashed) item,
    ];
  }

  @override
  Future<SavedInsight?> readInsightById(int id) async {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<InsightHelpedEvent> addHelpedEvent(int insightId) async {
    final index = items.indexWhere((item) => item.id == insightId);
    final old = items[index];
    final event = InsightHelpedEvent(
      id: nextHelpedId++,
      insightId: insightId,
      at: DateTime.utc(2024, 4, 1, 10, 5),
    );
    items[index] = _withHelped(old, [event, ...old.helpedEvents]);
    return event;
  }

  @override
  Future<void> removeHelpedEvent(int insightId, int eventId) async {
    final index = items.indexWhere((item) => item.id == insightId);
    final old = items[index];
    items[index] = _withHelped(
      old,
      old.helpedEvents.where((event) => event.id != eventId).toList(),
    );
  }

  @override
  Future<int?> readFirstInsightId(DateTime localDay) async {
    if (failRotation) throw StateError('rotation failed');
    return rotation[dayKey(localDay)];
  }

  @override
  Future<Map<int, DateTime>> readLastFirstShownDays() async {
    if (failRotation) throw StateError('rotation failed');
    final result = <int, DateTime>{};
    for (final entry in rotation.entries) {
      final parsed = DateTime.parse(entry.key);
      final existing = result[entry.value];
      if (existing == null || parsed.isAfter(existing)) {
        result[entry.value] = parsed;
      }
    }
    return result;
  }

  @override
  Future<void> recordInsightFirstShown(int insightId, DateTime localDay) async {
    if (failRotation) throw StateError('rotation failed');
    recordCalls++;
    rotation.putIfAbsent(dayKey(localDay), () => insightId);
  }

  SavedInsight _withHelped(SavedInsight old, List<InsightHelpedEvent> helped) =>
      SavedInsight(
        id: old.id,
        text: old.text,
        conditions: old.conditions,
        entryId: old.entryId,
        createdAt: old.createdAt,
        updatedAt: old.updatedAt,
        trashedAt: old.trashedAt,
        helpedEvents: helped,
        context: old.context,
        category: old.category,
        advice: old.advice,
        identity: old.identity,
        stateLabel: old.stateLabel,
        periodLabel: old.periodLabel,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeDismissalStore implements InsightDismissalStore {
  final Set<String> hiddenDays = {};
  final Map<String, Set<int>> hiddenCards = {};
  bool failRead = false;

  @override
  Future<bool> isHidden(DateTime localDay) async {
    if (failRead) throw StateError('visibility failed');
    return hiddenDays.contains(dayKey(localDay));
  }

  @override
  Future<void> hide(DateTime localDay) async {
    hiddenDays.add(dayKey(localDay));
  }

  @override
  Future<void> unhide(DateTime localDay) async {
    hiddenDays.remove(dayKey(localDay));
  }

  @override
  Future<Set<int>> readHiddenCards(DateTime localDay) async {
    if (failRead) throw StateError('visibility failed');
    return Set.of(hiddenCards[dayKey(localDay)] ?? const {});
  }

  @override
  Future<bool> isCardHidden(int insightId, DateTime localDay) async {
    if (failRead) throw StateError('visibility failed');
    return hiddenCards[dayKey(localDay)]?.contains(insightId) ?? false;
  }

  @override
  Future<void> hideCard(int insightId, DateTime localDay) async {
    hiddenCards.putIfAbsent(dayKey(localDay), () => {}).add(insightId);
  }

  @override
  Future<void> unhideCard(int insightId, DateTime localDay) async {
    hiddenCards[dayKey(localDay)]?.remove(insightId);
  }
}

String dayKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

InsightMatchService makeService({
  required FakeEntryStore entries,
  required FakeInsightStore insights,
  required FakeDismissalStore dismissals,
  DateTime Function()? clock,
}) => InsightMatchService(
  entries: entries,
  insights: insights,
  dismissals: dismissals,
  clock: clock,
);
