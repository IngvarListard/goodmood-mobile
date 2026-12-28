import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity.dart';
import 'package:goodmood_mobile/activities/activity_catalog.dart';
import 'package:goodmood_mobile/activities/activity_catalog_screen.dart';
import 'package:goodmood_mobile/activities/activity_picker.dart';
import 'package:goodmood_mobile/activities/activity_schema.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';
import 'package:goodmood_mobile/entries/state_period.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/insights/insight_carousel.dart';
import 'package:goodmood_mobile/insights/insight_detail_screen.dart';
import 'package:goodmood_mobile/insights/insight_dismissal.dart';
import 'package:goodmood_mobile/insights/insight_form_screen.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/insights/insights_screen.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';
import 'package:goodmood_mobile/scales/diary_scale_editor.dart';
import 'package:goodmood_mobile/scales/diary_scale_schema.dart';
import 'package:goodmood_mobile/scales/diary_scales_screen.dart';

class FakeActivityCatalog implements ActivityCatalog {
  static final groups = ActivitySchema.starterGroupRows
      .map(ActivityGroup.fromRow)
      .toList(growable: false);
  static final activities = ActivitySchema.starterActivityRows
      .map(Activity.fromRow)
      .toList(growable: false);

  final _groups = List.of(groups);
  final _activities = List.of(activities);
  final usedIds = <int>{};
  final deletedActivityIds = <int>[];
  final deletedGroupIds = <int>[];
  final updatedActivityIds = <int>[];
  int readFailures = 0;
  Object? readError;
  int createActivityFailures = 0;
  Object? createActivityError;
  var _nextGroupId =
      groups.fold<int>(0, (max, group) => group.id > max ? group.id : max) + 1;
  var _nextActivityId =
      activities.fold<int>(0, (max, a) => a.id > max ? a.id : max) + 1;

  List<Activity> get currentActivities => List.of(_activities);

  void markUsed(Iterable<int> ids) => usedIds.addAll(ids);

  @override
  Future<ActivityCatalogSnapshot> readCatalog() async {
    if (readFailures > 0) {
      readFailures--;
      throw readError ?? StateError('synthetic catalog read failure');
    }
    final groupList = List.of(_groups)
      ..sort((a, b) => a.position.compareTo(b.position));
    final groupPosition = {
      for (final group in groupList) group.id: group.position,
    };
    final activityList = List.of(_activities)
      ..sort((a, b) {
        final byGroup = groupPosition[a.groupId]!.compareTo(
          groupPosition[b.groupId]!,
        );
        if (byGroup != 0) return byGroup;
        final byPosition = a.position.compareTo(b.position);
        if (byPosition != 0) return byPosition;
        return a.id.compareTo(b.id);
      });
    return ActivityCatalogSnapshot(
      groups: List.unmodifiable(groupList),
      activities: List.unmodifiable(activityList),
      usedIds: Set.of(usedIds),
    );
  }

  int _groupIndex(int id) {
    final index = _groups.indexWhere((group) => group.id == id);
    if (index < 0) throw const ActivityCatalogException('group_not_found');
    return index;
  }

  int _activityIndex(int id) {
    final index = _activities.indexWhere((activity) => activity.id == id);
    if (index < 0) {
      throw const ActivityCatalogException('activity_not_found');
    }
    return index;
  }

  Activity _copy(
    Activity activity, {
    ActivityIcon? icon,
    int? groupId,
    int? position,
    bool? archived,
  }) => Activity(
    id: activity.id,
    groupId: groupId ?? activity.groupId,
    name: activity.name,
    nameKey: activity.nameKey,
    icon: icon ?? activity.icon,
    position: position ?? activity.position,
    archived: archived ?? activity.archived,
  );

  void _normalizeGroups() {
    for (var i = 0; i < _groups.length; i++) {
      final group = _groups[i];
      if (group.position != i) {
        _groups[i] = ActivityGroup(
          id: group.id,
          name: group.name,
          nameKey: group.nameKey,
          position: i,
        );
      }
    }
  }

  void _normalizeActivities() {
    final next = <int, int>{};
    for (var i = 0; i < _activities.length; i++) {
      final activity = _activities[i];
      final position = next[activity.groupId] ?? 0;
      next[activity.groupId] = position + 1;
      if (activity.position != position) {
        _activities[i] = _copy(activity, position: position);
      }
    }
  }

  @override
  Future<int> createGroup(String name) async {
    if (!isValidActivityName(name)) {
      throw const ActivityCatalogException('invalid_name');
    }
    final id = _nextGroupId++;
    _groups.add(
      ActivityGroup(
        id: id,
        name: name.trim(),
        nameKey: null,
        position: _groups.length,
      ),
    );
    return id;
  }

  @override
  Future<void> renameGroup(int id, String name) async {
    if (!isValidActivityName(name)) {
      throw const ActivityCatalogException('invalid_name');
    }
    final index = _groupIndex(id);
    final group = _groups[index];
    _groups[index] = ActivityGroup(
      id: group.id,
      name: name.trim(),
      nameKey: null,
      position: group.position,
    );
  }

  @override
  Future<void> deleteGroup(int id) async {
    _groupIndex(id);
    if (_activities.any((activity) => activity.groupId == id)) {
      throw const ActivityCatalogException('group_not_empty');
    }
    _groups.removeWhere((group) => group.id == id);
    deletedGroupIds.add(id);
    _normalizeGroups();
  }

  @override
  Future<void> moveGroup(int id, int offset) async {
    final current = _groupIndex(id);
    final target = (current + offset).clamp(0, _groups.length - 1).toInt();
    if (target == current) return;
    _groups.insert(target, _groups.removeAt(current));
    _normalizeGroups();
  }

  @override
  Future<int> createActivity({
    required int groupId,
    required String name,
    required ActivityIcon icon,
  }) async {
    if (createActivityFailures > 0) {
      createActivityFailures--;
      throw createActivityError ??
          StateError('synthetic activity write failure');
    }
    if (!isValidActivityName(name)) {
      throw const ActivityCatalogException('invalid_name');
    }
    if (!isValidActivityIcon(icon.kind, icon.value)) {
      throw const ActivityCatalogException('invalid_icon');
    }
    _groupIndex(groupId);
    final id = _nextActivityId++;
    _activities.add(
      Activity(
        id: id,
        groupId: groupId,
        name: name.trim(),
        nameKey: null,
        icon: icon,
        position: 0,
        archived: false,
      ),
    );
    _normalizeActivities();
    return id;
  }

  @override
  Future<void> updateActivity(
    int id, {
    String? name,
    ActivityIcon? icon,
    int? groupId,
  }) async {
    if (name != null && !isValidActivityName(name)) {
      throw const ActivityCatalogException('invalid_name');
    }
    if (icon != null && !isValidActivityIcon(icon.kind, icon.value)) {
      throw const ActivityCatalogException('invalid_icon');
    }
    final index = _activityIndex(id);
    var next = _activities[index];
    if (name != null) {
      next = Activity(
        id: next.id,
        groupId: next.groupId,
        name: name.trim(),
        nameKey: null,
        icon: next.icon,
        position: next.position,
        archived: next.archived,
      );
    }
    if (icon != null) {
      next = _copy(next, icon: icon);
    }
    if (groupId != null && groupId != next.groupId) {
      _groupIndex(groupId);
      _activities
        ..removeWhere((activity) => activity.id == id)
        ..add(_copy(next, groupId: groupId));
      _normalizeActivities();
    } else {
      _activities[index] = next;
    }
    updatedActivityIds.add(id);
  }

  @override
  Future<void> moveActivity(int id, int offset) async {
    final index = _activityIndex(id);
    final group = _activities[index].groupId;
    final members = [
      for (final activity in _activities)
        if (activity.groupId == group) activity,
    ];
    final current = members.indexWhere((activity) => activity.id == id);
    final target = (current + offset).clamp(0, members.length - 1).toInt();
    if (target == current) return;
    members.insert(target, members.removeAt(current));
    _activities.removeWhere((activity) => activity.groupId == group);
    _activities.addAll(members);
    _normalizeActivities();
  }

  @override
  Future<void> setArchived(int id, {required bool archived}) async {
    final index = _activityIndex(id);
    _activities[index] = _copy(_activities[index], archived: archived);
  }

  @override
  Future<void> deleteActivity(int id) async {
    _activityIndex(id);
    if (usedIds.contains(id)) {
      throw const ActivityCatalogException('activity_in_use');
    }
    _activities.removeWhere((activity) => activity.id == id);
    deletedActivityIds.add(id);
    _normalizeActivities();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeScaleCatalog implements DiaryScaleCatalog {
  final _definitions = <String, DiaryScale>{
    for (final row in DiaryScaleSchema.starterRows)
      row['id'] as String: DiaryScale(
        id: row['id'] as String,
        name: null,
        isRequired: row['is_required'] == 1,
        color: row['color'] as int,
        marker: ScaleMarker.values.byName(row['marker'] as String),
        contribution: ScaleContribution.values.byName(
          row['contribution'] as String,
        ),
        isEnabled: true,
        position: row['position'] as int,
      ),
  };
  final _hidden = <String>{};
  bool failRead = false;
  int _nextId = 1;

  @override
  Future<List<DiaryScale>> readAll() async {
    if (failRead) throw StateError('synthetic scales read failure');
    return _definitions.values.toList()
      ..sort((a, b) => a.position.compareTo(b.position));
  }

  @override
  Future<String> create(DiaryScaleDraft draft) async {
    final id = 'custom-${(_nextId++).toRadixString(16).padLeft(32, '0')}';
    _definitions[id] = DiaryScale(
      id: id,
      name: draft.name,
      isRequired: draft.isRequired,
      color: draft.color,
      marker: draft.marker,
      contribution: draft.contribution,
      isEnabled: true,
      position: _definitions.length,
    );
    return id;
  }

  void _change(
    String id, {
    DiaryScaleDraft? draft,
    bool? enabled,
    int? position,
  }) {
    final original = _definitions[id]!;
    _definitions[id] = DiaryScale(
      id: id,
      name: draft == null ? original.name : draft.name,
      isRequired: draft?.isRequired ?? original.isRequired,
      color: draft?.color ?? original.color,
      marker: draft?.marker ?? original.marker,
      contribution: draft?.contribution ?? original.contribution,
      isEnabled: enabled ?? original.isEnabled,
      position: position ?? original.position,
    );
  }

  @override
  Future<void> update(String id, DiaryScaleDraft draft) async =>
      _change(id, draft: draft);

  @override
  Future<void> setEnabled(String id, bool enabled) async =>
      _change(id, enabled: enabled);

  @override
  Future<void> reorder(List<String> enabledIds) async {
    final order = [
      ...enabledIds,
      for (final scale in _definitions.values)
        if (!scale.isEnabled) scale.id,
    ];
    for (final (index, id) in order.indexed) {
      _change(id, position: index);
    }
  }

  @override
  Future<Set<String>> readHiddenSeries() async => Set.of(_hidden);

  @override
  Future<void> setSeriesVisible(String id, bool visible) async {
    if (visible) {
      _hidden.remove(id);
    } else {
      _hidden.add(id);
    }
  }
}

class FakeStore implements EntryStore {
  @override
  final FakeActivityCatalog activityCatalog = FakeActivityCatalog();
  @override
  final FakeScaleCatalog scaleCatalog = FakeScaleCatalog();

  final entries = <SavedEntry>[];
  final trash = <SavedEntry>[];
  bool failTrashRead = false;
  bool failMutation = false;
  Completer<void>? pendingTrashMutation;
  bool failSummary = false;
  bool summaryHasData = false;
  final summaryWindows = <int>[];

  @override
  Future<HistorySummary> readSummary({
    required int days,
    required DateTime through,
  }) async {
    summaryWindows.add(days);
    if (failSummary) throw StateError('synthetic summary failure');
    final scales = await scaleCatalog.readAll();
    return HistorySummary.calculate(
      days: days,
      through: through,
      scales: scales,
      entries: [
        for (final saved in entries)
          (date: saved.entry.date, ratings: saved.entry.ratings),
        if (summaryHasData)
          (
            date: DateTime(through.year, through.month, through.day),
            ratings: {
              'mood': 0,
              'energy': 8,
              if (days == 30) ...{'anxiety': 6, 'focus': 4, 'aggression': 2},
            },
          ),
      ],
    );
  }

  @override
  Future<void> moveToTrash(int id) async {
    await pendingTrashMutation?.future;
    if (failMutation) throw StateError('synthetic mutation failure');
    final index = entries.indexWhere((entry) => entry.id == id);
    if (index < 0) throw StateError('missing entry');
    trash.add(entries.removeAt(index));
  }

  @override
  Future<List<SavedEntry>> readTrash() async {
    if (failTrashRead) throw StateError('synthetic trash failure');
    return List.of(trash);
  }

  @override
  Future<void> restoreFromTrash(int id) async {
    await pendingTrashMutation?.future;
    if (failMutation) throw StateError('synthetic mutation failure');
    final index = trash.indexWhere((entry) => entry.id == id);
    if (index < 0) throw StateError('missing entry');
    entries.add(trash.removeAt(index));
  }

  @override
  Future<void> purgeExpiredTrash() async {
    purgeCalls++;
    events.add('purge');
  }

  int attempts = 0;
  bool fail = false;
  bool unknown = false;
  bool failUpdate = false;
  SavedEntry? updated;
  Completer<void>? pending;
  final pageResults = <DateTime, List<SavedEntry>>{};
  final pendingPages = <DateTime, Completer<List<SavedEntry>>>{};
  final pendingOpenPages = <Completer<List<SavedEntry>>>[];
  bool failRead = false;
  bool failNextPage = false;
  int pageReads = 0;
  int purgeCalls = 0;
  final events = <String>[];

  @override
  Future<int> create(
    Entry entry, {
    DateTime? savedAt,
    Set<int> activityIds = const {},
  }) async {
    attempts++;
    if (pending != null) await pending!.future;
    if (fail) throw EntryWriteRolledBack(StateError('synthetic failure'));
    entries.insert(
      0,
      SavedEntry(
        id: attempts,
        createdAt: (savedAt ?? DateTime.now()).toUtc(),
        entry: entry,
        activities: [
          for (final activity in activityCatalog.currentActivities)
            if (activityIds.contains(activity.id)) activity,
        ],
      ),
    );
    activityCatalog.markUsed(activityIds);
    if (unknown) throw StateError('synthetic unknown outcome');
    return attempts;
  }

  @override
  Future<SavedEntry> update(SavedEntry saved, Entry entry) async {
    if (failUpdate) throw EntryWriteRolledBack(StateError('synthetic failure'));
    final fresh = SavedEntry(
      id: saved.id,
      createdAt: saved.createdAt,
      historicalCreatedAt: saved.historicalCreatedAt,
      entry: entry,
      activities: saved.activities,
    );
    final index = entries.indexWhere((item) => item.id == saved.id);
    if (index < 0) {
      throw EntryWriteRolledBack(StateError('missing entry ${saved.id}'));
    }
    entries[index] = fresh;
    updated = fresh;
    return fresh;
  }

  final replaceEntryIds = <int>[];
  final replacedActivityIds = <Set<int>>[];

  @override
  Future<SavedEntry> replaceActivities(
    int entryId,
    Set<int> activityIds,
  ) async {
    final index = entries.indexWhere((saved) => saved.id == entryId);
    if (index < 0) throw StateError('missing entry');
    final saved = entries[index];
    final fresh = SavedEntry(
      id: saved.id,
      createdAt: saved.createdAt,
      historicalCreatedAt: saved.historicalCreatedAt,
      entry: saved.entry,
      activities: [
        for (final activity in activityCatalog.currentActivities)
          if (activityIds.contains(activity.id)) activity,
      ],
    );
    entries[index] = fresh;
    replaceEntryIds.add(entryId);
    replacedActivityIds.add(Set.of(activityIds));
    activityCatalog.markUsed(activityIds);
    return fresh;
  }

  @override
  Future<SavedEntry?> readById(int id) async {
    for (final saved in entries) {
      if (saved.id == id) return saved;
    }
    return null;
  }

  @override
  Future<List<SavedEntry>> readDay(DateTime date) async {
    if (failRead) throw StateError('synthetic read failure');
    return entries
        .where(
          (saved) =>
              saved.entry.date.year == date.year &&
              saved.entry.date.month == date.month &&
              saved.entry.date.day == date.day,
        )
        .toList()
      ..sort((a, b) {
        final aMinute = a.entry.eventMinuteOfDay;
        final bMinute = b.entry.eventMinuteOfDay;
        if (aMinute != bMinute) {
          if (aMinute == null) return 1;
          if (bMinute == null) return -1;
          return aMinute.compareTo(bMinute);
        }
        return a.id.compareTo(b.id);
      });
  }

  List<SavedEntry> _activeByRecency() {
    final sorted = List<SavedEntry>.of(entries);
    sorted.sort((a, b) {
      final byDate = b.entry.date.compareTo(a.entry.date);
      if (byDate != 0) return byDate;
      final aMinute = a.entry.eventMinuteOfDay;
      final bMinute = b.entry.eventMinuteOfDay;
      if (aMinute != bMinute) {
        if (aMinute == null) return 1;
        if (bMinute == null) return -1;
        return bMinute.compareTo(aMinute);
      }
      final aCreated =
          a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final bCreated =
          b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final byCreated = bCreated.compareTo(aCreated);
      if (byCreated != 0) return byCreated;
      return b.id.compareTo(a.id);
    });
    return sorted;
  }

  @override
  Future<SavedEntry?> readLatest() async {
    final sorted = _activeByRecency();
    return sorted.isEmpty ? null : sorted.first;
  }

  @override
  Future<List<SavedEntry>> readPage({DateTime? before}) async {
    pageReads++;
    events.add('page');
    if (failRead || (before != null && failNextPage)) {
      failNextPage = false;
      throw StateError('synthetic read failure');
    }
    if (before == null) {
      return pendingOpenPages.isNotEmpty
          ? pendingOpenPages.removeAt(0).future
          : List.of(entries);
    }
    if (pendingPages.containsKey(before)) return pendingPages[before]!.future;
    return List.of(pageResults[before] ?? const []);
  }

  @override
  Future<void> close() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakePeriodStore extends FakeStore implements PeriodStore {
  StatePeriod? period;
  bool failPeriodWrite = false;

  @override
  Future<List<StatePeriod>> readPeriods() async =>
      period == null ? [] : [period!];
  @override
  Future<StatePeriod?> readCurrentPeriod() async => period;
  @override
  Future<DateTime?> readSuggestedPeriodStart(
    StateLabel label,
    DateTime today,
  ) async => null;
  @override
  Future<void> startPeriod(DateTime start, StateLabel label) async {
    if (failPeriodWrite) throw StateError('write failed');
    period = StatePeriod(id: 1, start: start, end: null, label: label);
  }

  @override
  Future<void> switchPeriod(
    int currentId,
    DateTime start,
    StateLabel label,
  ) async {
    if (failPeriodWrite) throw StateError('write failed');
    period = StatePeriod(id: currentId, start: start, end: null, label: label);
  }

  @override
  Future<void> deletePeriod(int id) async {
    period = null;
  }

  @override
  Future<void> restorePeriod(StatePeriod value) async {
    period = value;
  }

  @override
  Future<void> finishPeriod(int currentId, DateTime end) async {
    period = null;
  }
}

/// A [FakeStore] that satisfies the `store is EntryRepository` check the
/// settings screen uses to show the catalog and data tiles, with the period
/// and insight reads the root tabs perform on startup.
class FakeRepository extends FakePeriodStore implements EntryRepository {
  final insights = <SavedInsight>[];

  @override
  Future<List<SavedInsight>> readInsights({bool trashed = false}) async =>
      trashed ? [] : List.of(insights);

  @override
  Future<SavedInsight?> readInsightById(int id) async => null;

  @override
  Future<int?> readFirstInsightId(DateTime localDay) async => null;

  @override
  Future<Map<int, DateTime>> readLastFirstShownDays() async => const {};

  @override
  Future<void> recordInsightFirstShown(int insightId, DateTime localDay) async {}

  @override
  Future<bool> isHidden(DateTime localDay) async => false;

  @override
  Future<void> hide(DateTime localDay) async {}

  @override
  Future<void> unhide(DateTime localDay) async {}

  @override
  Future<Set<int>> readHiddenCards(DateTime localDay) async => const {};

  @override
  Future<bool> isCardHidden(int insightId, DateTime localDay) async => false;

  @override
  Future<void> hideCard(int insightId, DateTime localDay) async {}

  @override
  Future<void> unhideCard(int insightId, DateTime localDay) async {}
}

class FakeInsightStore implements InsightStore {
  final items = <SavedInsight>[];
  final rotation = <DateTime, int>{};
  final lastShown = <int, DateTime>{};
  var _nextId = 1;
  var _nextEventId = 1;

  int _id() {
    var id = _nextId++;
    while (items.any((item) => item.id == id)) {
      id = _nextId++;
    }
    return id;
  }

  void _replace(int id, SavedInsight Function(SavedInsight) update) {
    final index = items.indexWhere((item) => item.id == id);
    if (index < 0) throw StateError('missing insight $id');
    items[index] = update(items[index]);
  }

  SavedInsight _copy(
    SavedInsight source, {
    String? text,
    List<InsightCondition>? conditions,
    int? entryId,
    bool clearEntryId = false,
    DateTime? updatedAt,
    DateTime? trashedAt,
    bool clearTrashedAt = false,
    List<InsightHelpedEvent>? helpedEvents,
  }) => SavedInsight(
    id: source.id,
    text: text ?? source.text,
    conditions: List.unmodifiable(conditions ?? source.conditions),
    entryId: clearEntryId ? null : (entryId ?? source.entryId),
    createdAt: source.createdAt,
    updatedAt: updatedAt ?? source.updatedAt,
    trashedAt: clearTrashedAt ? null : (trashedAt ?? source.trashedAt),
    helpedEvents: List.unmodifiable(helpedEvents ?? source.helpedEvents),
    context: source.context,
    category: source.category,
    advice: source.advice,
    identity: source.identity,
    stateLabel: source.stateLabel,
    periodLabel: source.periodLabel,
  );

  @override
  Future<List<SavedInsight>> readInsights({bool trashed = false}) async {
    final list = items
        .where((item) => (item.trashedAt != null) == trashed)
        .toList()
      ..sort((a, b) {
        final byUpdated = b.updatedAt.compareTo(a.updatedAt);
        return byUpdated != 0 ? byUpdated : b.id.compareTo(a.id);
      });
    return list;
  }

  @override
  Future<SavedInsight?> readInsightById(int id) async {
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<SavedInsight> createInsight(InsightDraft draft) async {
    final now = DateTime.now().toUtc();
    final item = SavedInsight(
      id: _id(),
      text: draft.text,
      conditions: List.unmodifiable(draft.conditions),
      entryId: draft.entryId,
      createdAt: now,
      updatedAt: now,
      trashedAt: null,
      helpedEvents: const [],
      context: null,
      category: null,
      advice: const [],
      identity: null,
      stateLabel: null,
      periodLabel: null,
    );
    items.add(item);
    return item;
  }

  @override
  Future<SavedInsight> updateInsight(int id, InsightDraft draft) async {
    SavedInsight? result;
    _replace(id, (item) {
      result = _copy(
        item,
        text: draft.text,
        conditions: draft.conditions,
        entryId: draft.entryId,
        clearEntryId: draft.entryId == null,
        updatedAt: DateTime.now().toUtc(),
      );
      return result!;
    });
    return result!;
  }

  @override
  Future<SavedInsight> updateInsightConditions(
    int id,
    List<InsightCondition> conditions,
  ) async {
    SavedInsight? result;
    _replace(id, (item) {
      result = _copy(
        item,
        conditions: conditions,
        updatedAt: DateTime.now().toUtc(),
      );
      return result!;
    });
    return result!;
  }

  @override
  Future<void> trashInsight(int id) async {
    _replace(
      id,
      (item) => _copy(item, trashedAt: DateTime.now().toUtc()),
    );
  }

  @override
  Future<void> restoreInsight(int id) async {
    _replace(id, (item) => _copy(item, clearTrashedAt: true));
  }

  @override
  Future<InsightHelpedEvent> addHelpedEvent(int insightId) async {
    final index = items.indexWhere(
      (item) => item.id == insightId && item.trashedAt == null,
    );
    if (index < 0) throw StateError('insight unavailable');
    final event = InsightHelpedEvent(
      id: _nextEventId++,
      insightId: insightId,
      at: DateTime.now().toUtc(),
    );
    final item = items[index];
    items[index] = _copy(
      item,
      helpedEvents: [event, ...item.helpedEvents],
    );
    return event;
  }

  @override
  Future<void> removeHelpedEvent(int insightId, int eventId) async {
    _replace(insightId, (item) {
      return _copy(
        item,
        helpedEvents: [
          for (final event in item.helpedEvents)
            if (event.id != eventId) event,
        ],
      );
    });
  }

  @override
  Future<int?> readFirstInsightId(DateTime localDay) async =>
      rotation[DateUtils.dateOnly(localDay)];

  @override
  Future<Map<int, DateTime>> readLastFirstShownDays() async =>
      Map.of(lastShown);

  @override
  Future<void> recordInsightFirstShown(
    int insightId,
    DateTime localDay,
  ) async {
    final day = DateUtils.dateOnly(localDay);
    rotation.putIfAbsent(day, () => insightId);
    final previous = lastShown[insightId];
    if (previous == null || day.isAfter(previous)) lastShown[insightId] = day;
  }
}

class FakeInsightDismissalStore implements InsightDismissalStore {
  final days = <DateTime>{};
  final cards = <DateTime, Set<int>>{};
  bool failRead = false;
  bool failWrite = false;
  Completer<void>? pendingRead;

  @override
  Future<bool> isHidden(DateTime localDay) async {
    await pendingRead?.future;
    if (failRead) throw StateError('read failed');
    return days.contains(DateUtils.dateOnly(localDay));
  }

  @override
  Future<void> hide(DateTime localDay) async {
    if (failWrite) throw StateError('write failed');
    days.add(DateUtils.dateOnly(localDay));
  }

  @override
  Future<void> unhide(DateTime localDay) async {
    if (failWrite) throw StateError('write failed');
    days.remove(DateUtils.dateOnly(localDay));
  }

  @override
  Future<Set<int>> readHiddenCards(DateTime localDay) async {
    await pendingRead?.future;
    if (failRead) throw StateError('read failed');
    return Set.of(cards[DateUtils.dateOnly(localDay)] ?? const {});
  }

  @override
  Future<bool> isCardHidden(int insightId, DateTime localDay) async {
    await pendingRead?.future;
    if (failRead) throw StateError('read failed');
    return cards[DateUtils.dateOnly(localDay)]?.contains(insightId) ?? false;
  }

  @override
  Future<void> hideCard(int insightId, DateTime localDay) async {
    if (failWrite) throw StateError('write failed');
    cards.putIfAbsent(DateUtils.dateOnly(localDay), () => {}).add(insightId);
  }

  @override
  Future<void> unhideCard(int insightId, DateTime localDay) async {
    if (failWrite) throw StateError('write failed');
    cards[DateUtils.dateOnly(localDay)]?.remove(insightId);
  }
}

class FakePreferencesStore implements PreferencesStore {
  AppPreferences value = const AppPreferences();
  bool failRead = false;
  bool failWrite = false;
  Completer<void>? pendingWrite;

  @override
  Future<AppPreferences> read() async {
    if (failRead) throw StateError('read failed');
    return value;
  }

  @override
  Future<void> write(AppPreferences next) async {
    await pendingWrite?.future;
    if (failWrite) throw StateError('write failed');
    value = next;
  }
}

Finder entryField(String label) => find.byKey(ValueKey(label));

void expectNoHorizontalPageScroll(WidgetTester tester, Finder scope) {
  final scrollables = find.descendant(
    of: scope,
    matching: find.byType(Scrollable),
  );
  for (final element in scrollables.evaluate()) {
    if (element.findAncestorWidgetOfExactType<EditableText>() != null) continue;
    if (element.findAncestorWidgetOfExactType<InsightCarousel>() != null) {
      continue;
    }
    final state = tester.state<ScrollableState>(find.byWidget(element.widget));
    if (state.position.axis == Axis.horizontal) {
      expect(state.position.maxScrollExtent, state.position.minScrollExtent);
    }
  }
}

Finder badge(String label, String value) => find.text('$label  $value');

Future<void> enterCore(WidgetTester tester, {bool ru = false}) async {
  final scores = ru
      ? [
          ('Настроение (0–10)', '0'),
          ('Энергия (0–10)', '10'),
          ('Тревога (0–10)', '5'),
        ]
      : [
          ('Mood (0–10)', '0'),
          ('Energy (0–10)', '10'),
          ('Anxiety (0–10)', '5'),
        ];
  for (final pair in scores) {
    await tester.scrollUntilVisible(
      entryField(pair.$1),
      150,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(entryField(pair.$1), pair.$2);
  }
}

Finder get entryNext => find.byKey(const ValueKey('entry-next'));
Finder get activitiesSave => find.byKey(const ValueKey('activities-save'));
Finder activityButton(int id) => find.byKey(ValueKey('activity-$id'));

void expectActivitySelection(WidgetTester tester, Set<int> ids) {
  final picker = tester.widget<ActivityPicker>(find.byType(ActivityPicker));
  expect(picker.selection, unorderedEquals(ids));
}

Future<void> tapFormAction(WidgetTester tester, Finder action) async {
  await tester.scrollUntilVisible(
    action,
    250,
    scrollable: find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pump();
}

Future<void> tapNext(WidgetTester tester) => tapFormAction(tester, entryNext);

Future<void> tapActivitySave(WidgetTester tester) async {
  await tester.tap(activitiesSave);
  await tester.pump();
}

Future<void> tapSave(WidgetTester tester, [String? label]) async {
  if (label != null) {
    await tapFormAction(tester, find.text(label));
    return;
  }
  await tapNext(tester);
  await tester.pumpAndSettle();
  await tapActivitySave(tester);
}

Finder get activityAdd => find.byKey(const ValueKey('activity-add'));

Finder get catalogNewActivity =>
    find.byKey(const ValueKey('catalog-new-activity'));

Finder get editorNameField =>
    find.byKey(const ValueKey('activity-editor-name'));

Finder get editorNext => find.byKey(const ValueKey('activity-editor-next'));

Finder get editorSave => find.byKey(const ValueKey('activity-editor-save'));

Finder get editorEmojiField =>
    find.byKey(const ValueKey('activity-editor-emoji'));

Finder get newGroupTile =>
    find.byKey(const ValueKey('activity-editor-new-group'));

Finder get groupNameField => find.byKey(const ValueKey('activity-group-name'));

Finder get groupSaveButton => find.byKey(const ValueKey('activity-group-save'));

Finder editorGroupTile(int id) =>
    find.byKey(ValueKey('activity-editor-group-$id'));

Finder editorBuiltinIcon(String key) =>
    find.byKey(ValueKey('activity-editor-builtin-$key'));

void tallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> openEntryPicker(WidgetTester tester, {bool ru = false}) async {
  await tester.tap(
    find.widgetWithText(FilledButton, ru ? 'Новая запись' : 'New entry'),
  );
  await tester.pumpAndSettle();
  await enterCore(tester, ru: ru);
  await tapNext(tester);
  await tester.pumpAndSettle();
}

Future<void> openSettingsCatalog(WidgetTester tester) async {
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
  final activities = find.text('Activities');
  await tester.ensureVisible(activities);
  await tester.pumpAndSettle();
  await tester.tap(activities);
  await tester.pumpAndSettle();
  expect(find.byType(ActivityCatalogScreen), findsOneWidget);
}

Future<void> fillWizard(
  WidgetTester tester, {
  required String name,
  int? groupId,
  String? newGroupName,
  String emoji = '',
  String builtinKey = '',
}) async {
  await tester.enterText(editorNameField, name);
  await tester.tap(editorNext);
  await tester.pumpAndSettle();
  if (newGroupName != null) {
    await tester.tap(newGroupTile);
    await tester.pumpAndSettle();
    await tester.enterText(groupNameField, newGroupName);
    await tester.tap(groupSaveButton);
    await tester.pumpAndSettle();
  } else {
    final tile = editorGroupTile(groupId!);
    await tester.ensureVisible(tile);
    await tester.pump();
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }
  await tester.tap(editorNext);
  await tester.pumpAndSettle();
  if (emoji.isNotEmpty) {
    await tester.enterText(editorEmojiField, emoji);
    await tester.pump();
  } else if (builtinKey.isNotEmpty) {
    final icon = editorBuiltinIcon(builtinKey);
    await tester.ensureVisible(icon);
    await tester.pump();
    await tester.tap(icon);
    await tester.pumpAndSettle();
  }
}

SavedEntry pageEntry(int id, DateTime date) => SavedEntry(
  id: id,
  createdAt: date.toUtc(),
  entry: Entry(
    date: date,
    ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
  ),
);

Future<void> openDiaryScales(
  WidgetTester tester, {
  bool fromForm = false,
}) async {
  await tester.tap(
    fromForm
        ? find.byTooltip('Settings')
        : find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Settings'),
          ),
  );
  await tester.pumpAndSettle();
  final tile = find.byKey(const ValueKey('settings-diary-scales'));
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await tester.pumpAndSettle();
  expect(find.byType(DiaryScalesScreen), findsOneWidget);
}

Future<void> selectContribution(
  WidgetTester tester,
  ScaleContribution contribution,
) async {
  final radio = find.byKey(ValueKey('scale-contribution-${contribution.name}'));
  final scroll = find
      .descendant(
        of: find.byType(DiaryScaleEditor),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(radio, 200, scrollable: scroll);
  await tester.ensureVisible(radio);
  await tester.tap(radio);
  await tester.pumpAndSettle();
}

const staminaDraft = DiaryScaleDraft(
  name: 'Stamina',
  isRequired: true,
  color: 0xff3a7045,
  marker: ScaleMarker.diamond,
  contribution: ScaleContribution.direct,
);

void main() {
  testWidgets(
    'catalogue refresh keeps the draft on failure and applies new order and requirements',
    (tester) async {
      tallSurface(tester);
      final store = FakeStore();
      for (final id in ['energy', 'anxiety', 'aggression']) {
        await store.scaleCatalog.setEnabled(id, false);
      }
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
      await tester.pumpAndSettle();
      await tester.enterText(entryField('Mood (0–10)'), '0');
      await tester.enterText(entryField('Note'), 'synthetic retained note');
      await openDiaryScales(tester, fromForm: true);

      await tester.tap(find.text('Add scale'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('scale-name')),
        'Stamina',
      );
      await tester.tap(find.widgetWithText(SwitchListTile, 'Required scale'));
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await selectContribution(tester, ScaleContribution.direct);
      await tester.tap(find.byKey(const ValueKey('scale-save')));
      await tester.pumpAndSettle();
      final id = (await store.scaleCatalog.readAll())
          .singleWhere((scale) => scale.name == 'Stamina')
          .id;
      await tester.tap(find.byTooltip('Change scale order: Stamina'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('scale-up-$id')));
      await tester.pumpAndSettle();

      store.scaleCatalog.failRead = true;
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Could not load scales.'), findsOneWidget);
      expect(entryNext, findsNothing);
      store.scaleCatalog.failRead = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      final stamina = entryField('Stamina (0–10)');
      final focus = entryField('Focus (0–10)');
      expect(
        tester.getTopLeft(stamina).dy,
        lessThan(tester.getTopLeft(focus).dy),
      );
      expect(entryField('Energy (0–10)'), findsNothing);
      expect(
        tester
            .widget<TextFormField>(entryField('Mood (0–10)'))
            .controller!
            .text,
        '0',
      );
      expect(
        tester.widget<TextFormField>(entryField('Note')).controller!.text,
        'synthetic retained note',
      );
      await tapNext(tester);
      expect(find.text('Choose a number from 0 to 10'), findsOneWidget);
      expect(find.byType(ActivityPicker), findsNothing);
      expect(store.attempts, 0);
      await tester.ensureVisible(stamina);
      await tester.enterText(stamina, '0');
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(store.entries.single.entry.ratings, {'mood': 0, id: 0});
      expect(store.entries.single.entry.note, 'synthetic retained note');
      expect(badge('Stamina', '0'), findsOneWidget);
    },
  );

  for (final content in ['activity', 'sleep', 'note']) {
    testWidgets('an entry can contain only $content without ratings', (
      tester,
    ) async {
      final store = FakeStore();
      for (final id in builtinDiaryScaleIds) {
        await store.scaleCatalog.setEnabled(id, false);
      }
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNothing);
      switch (content) {
        case 'sleep':
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Minutes'),
            '0',
          );
        case 'note':
          await tester.enterText(entryField('Note'), 'synthetic note only');
      }
      await tapNext(tester);
      await tester.pumpAndSettle();
      expect(store.attempts, 0);
      if (content == 'activity') {
        await tapActivitySave(tester);
        await tester.pumpAndSettle();
        expect(find.byType(ActivityPicker), findsOneWidget);
        expect(find.textContaining('Add a rating'), findsOneWidget);
        expect(store.attempts, 0);
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        await tester.tap(activityButton(1));
        await tester.pumpAndSettle();
      }
      await tapActivitySave(tester);
      await tester.pumpAndSettle();
      final saved = store.entries.single;
      expect(saved.entry.ratings, isEmpty);
      expect(saved.entry.sleepMinutes, content == 'sleep' ? 0 : null);
      expect(
        saved.entry.note,
        content == 'note' ? 'synthetic note only' : null,
      );
      expect(saved.entry.stateLabel, isNull);
      expect(
        saved.activities.map((activity) => activity.id),
        content == 'activity' ? [1] : [],
      );
    });
  }

  testWidgets('legacy state labels stay hidden in active views and kept on edit', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final store = FakeStore();
    await store.create(
      Entry(
        date: today,
        ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
        note: 'Synthetic labeled note',
        stateLabel: StateLabel.low,
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(find.text('Low'), findsNothing);
    expect(find.text('State label (optional)'), findsNothing);
    await tester.tap(find.text('Synthetic labeled note'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryDetail), findsOneWidget);
    expect(find.text('Low'), findsNothing);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<StateLabel?>), findsNothing);
    expect(find.text('State label (optional)'), findsNothing);
    expect(find.text('Low'), findsNothing);
    await tester.enterText(entryField('Note'), 'Synthetic edited note');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(store.entries.single.entry.note, 'Synthetic edited note');
    expect(store.entries.single.entry.stateLabel, StateLabel.low);
    expect(find.text('Low'), findsNothing);
  });

  testWidgets('historical disabled ratings stay usable until cleared', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeStore();
    await store.scaleCatalog.create(staminaDraft);
    await store.scaleCatalog.setEnabled('focus', false);
    await store.create(
      Entry(
        date: DateTime.now(),
        ratings: const {'mood': 8, 'anxiety': 8, 'focus': 0},
        note: 'synthetic historical rating',
      ),
    );
    await store.create(
      Entry(
        date: DateTime.now(),
        ratings: const {'focus': 0},
        note: 'synthetic trashed rating',
      ),
    );
    await store.moveToTrash(store.entries.first.id);
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(badge('Focus (disabled)', '0'), findsOneWidget);
    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    expect(find.text('synthetic trashed rating'), findsOneWidget);
    expect(badge('Focus (disabled)', '0'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('synthetic historical rating'));
    await tester.pumpAndSettle();
    expect(find.text('Stamina: —'), findsOneWidget);
    expect(find.text('State: 3.3'), findsOneWidget);
    expect(
      find.text('3 scales used: Mood, Anxiety, Focus (disabled)'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Reverse scales count as 10 minus the rating.'),
      findsOneWidget,
    );
    final disabledField = entryField('Focus (disabled) (0–10)');
    for (final value in ['6', '']) {
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(disabledField, value);
      await tapSave(tester, 'Save changes');
      await tester.pumpAndSettle();
      expect(store.updated!.entry.ratings['focus'], int.tryParse(value));
      expect(store.updated!.entry.ratings, isNot(contains('energy')));
    }
    expect(find.textContaining('Focus (disabled):'), findsNothing);
    expect(find.text('Stamina: —'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(disabledField, findsNothing);
    expect(entryField('Stamina (0–10)'), findsOneWidget);
  });

  testWidgets(
    'catalogue formula changes refresh feed and bottom-tab statistics',
    (tester) async {
      tallSurface(tester);
      final store = FakeStore();
      await store.create(
        Entry(date: DateTime.now(), ratings: const {'mood': 8}),
      );
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      final preview = find.byType(SummaryPreview);
      expect(
        (await tester.widget<SummaryPreview>(preview).summary).average(
          summaryScaleId,
        ),
        8,
      );
      await openDiaryScales(tester);
      await tester.tap(find.text('Mood'));
      await tester.pumpAndSettle();
      await selectContribution(tester, ScaleContribution.reverse);
      await tester.tap(find.byKey(const ValueKey('scale-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save and recalculate'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Feed').last);
      await tester.pumpAndSettle();
      expect(
        (await tester.widget<SummaryPreview>(preview).summary).average(
          summaryScaleId,
        ),
        2,
      );
      expect(badge('Mood', '8'), findsOneWidget);
      await tester.tap(find.text('Summary').last);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('State: 2'), findsOneWidget);
    },
  );

  testWidgets('feed shows exact matches only and opens insight detail', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 19, 10, 30);
    final entries = FakeStore();
    final insights = FakeInsightStore();
    final dismissal = FakeInsightDismissalStore();
    final preferences = FakePreferencesStore();
    final today = DateUtils.dateOnly(now);
    final saved = SavedEntry(
      id: 1,
      createdAt: now.toUtc(),
      entry: Entry(
        date: today,
        eventMinuteOfDay: 10 * 60,
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      ),
    );
    entries.entries.add(saved);
    insights.items.addAll([
      SavedInsight(
        id: 1,
        text: 'Exact thought',
        conditions: const [InsightCondition('mood', 4, 6)],
        createdAt: today,
        updatedAt: today,
        helpedEvents: const [],
        context: null,
        category: null,
        advice: const [],
        entryId: null,
        identity: null,
        periodLabel: null,
        stateLabel: null,
        trashedAt: null,
      ),
      SavedInsight(
        id: 2,
        text: 'Near thought',
        conditions: const [InsightCondition('mood', 6, 8)],
        createdAt: today,
        updatedAt: today,
        helpedEvents: const [],
        context: null,
        category: null,
        advice: const [],
        entryId: null,
        identity: null,
        periodLabel: null,
        stateLabel: null,
        trashedAt: null,
      ),
      SavedInsight(
        id: 3,
        text: 'Later exact thought',
        conditions: const [InsightCondition('energy', 4, 6)],
        createdAt: today,
        updatedAt: today,
        helpedEvents: const [],
        context: null,
        category: null,
        advice: const [],
        entryId: null,
        identity: null,
        periodLabel: null,
        stateLabel: null,
        trashedAt: null,
      ),
    ]);
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => entries,
        insightStore: insights,
        insightDismissalStore: dismissal,
        preferencesStore: preferences,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-carousel')), findsOneWidget);
    expect(find.text('Exact thought'), findsOneWidget);
    expect(find.text('Later exact thought'), findsOneWidget);
    expect(find.text('Near thought'), findsNothing);
    await tester.tap(find.text('Exact thought'));
    await tester.pumpAndSettle();
    expect(find.byType(InsightDetail), findsOneWidget);
    expect(find.text('Exact thought'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-insights-enabled')));
    await tester.pumpAndSettle();
    expect(preferences.value.insightsEnabled, isFalse);
    await tester.tap(find.text('Feed').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-carousel')), findsNothing);
    expect(find.text('Exact thought'), findsNothing);
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-insights-enabled')));
    await tester.pumpAndSettle();
    expect(preferences.value.insightsEnabled, isTrue);
    await tester.tap(find.text('Feed').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-carousel')), findsOneWidget);
    expect(find.text('Exact thought'), findsOneWidget);
    entries.entries.insert(
      0,
      SavedEntry(
        id: 2,
        createdAt: now.toUtc(),
        entry: Entry(
          date: today,
          eventMinuteOfDay: 10 * 60,
          ratings: const {'mood': 1, 'energy': 1, 'anxiety': 1},
        ),
      ),
    );
    await tester.tap(find.text('Insights').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Feed').last);
    await tester.pumpAndSettle();
    expect(find.byType(InsightCarousel), findsNothing);
    expect(find.text('Exact thought'), findsNothing);
    expect(find.byKey(const ValueKey('insight-carousel')), findsNothing);
  });

  testWidgets(
    'feed hides one exact card and whole block with undo and persistence',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime(2026, 12, 19, 10, 30);
      final today = DateUtils.dateOnly(now);
      SavedInsight thought(int id, String text) => SavedInsight(
        id: id,
        text: text,
        conditions: const [InsightCondition('mood', 4, 6)],
        createdAt: today.add(Duration(minutes: id)),
        updatedAt: today,
        helpedEvents: const [],
        context: null,
        category: null,
        advice: const [],
        entryId: null,
        identity: null,
        periodLabel: null,
        stateLabel: null,
        trashedAt: null,
      );
      final entries = FakeStore()
        ..entries.add(
          SavedEntry(
            id: 1,
            createdAt: now.toUtc(),
            entry: Entry(
              date: today,
              eventMinuteOfDay: 10 * 60,
              ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
            ),
          ),
        );
      final insights = FakeInsightStore()
        ..items.addAll([
          thought(1, 'First advice'),
          thought(2, 'Second advice'),
        ]);
      final dismissal = FakeInsightDismissalStore();
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () async => entries,
          insightStore: insights,
          insightDismissalStore: dismissal,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
      // More recent createdAt sorts first; hidden card leaves the other visible.
      expect(find.text('Second advice'), findsOneWidget);
      expect(find.text('First advice'), findsOneWidget);
      expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
      await tester.tap(find.byKey(const ValueKey('insight-carousel-hide-2')));
      await tester.pumpAndSettle();
      expect(find.text('Second advice'), findsNothing);
      expect(find.text('First advice'), findsOneWidget);
      expect(dismissal.cards[today], contains(2));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Second advice'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('insight-carousel-hide-block')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(InsightCarousel), findsNothing);
      expect(find.text('First advice'), findsNothing);
      expect(dismissal.days, contains(today));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.byType(InsightCarousel), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('insight-carousel-hide-block')),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () async => entries,
          insightStore: insights,
          insightDismissalStore: dismissal,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(InsightCarousel), findsNothing);
    },
  );

  testWidgets('match read failures stay visible and can be retried', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 19, 10, 30);
    final today = DateUtils.dateOnly(now);
    final entries = FakeStore()
      ..entries.add(
        SavedEntry(
          id: 1,
          createdAt: now.toUtc(),
          entry: Entry(
            date: today,
            eventMinuteOfDay: 10 * 60,
            ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
          ),
        ),
      );
    final insights = FakeInsightStore()
      ..items.add(
        SavedInsight(
          id: 1,
          text: 'Synthetic thought',
          conditions: const [InsightCondition('mood', 4, 6)],
          createdAt: today,
          updatedAt: today,
          helpedEvents: const [],
          context: null,
          category: null,
          advice: const [],
          entryId: null,
          identity: null,
          periodLabel: null,
          stateLabel: null,
          trashedAt: null,
        ),
      );
    final dismissal = FakeInsightDismissalStore()..failRead = true;
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => entries,
        insightStore: insights,
        insightDismissalStore: dismissal,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Could not load matches. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Synthetic thought'), findsNothing);
    dismissal.failRead = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic thought'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('insight-carousel-hide-1')));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic thought'), findsNothing);
  });

  testWidgets('root tabs retain feed position and hide nav on entry routes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = FakeStore();
    for (var i = 0; i < 20; i++) {
      await store.create(
        Entry(
          date: DateTime(2026, 1, 20 - i),
          ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
          note: 'synthetic $i',
        ),
      );
    }
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => store,
        insightStore: FakeInsightStore(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    Finder slot(String label) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    );
    final scroll = find.descendant(
      of: find.byType(HistoryScreen),
      matching: find.byType(CustomScrollView),
    );
    double feedOffset() => tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)),
        )
        .position
        .pixels;
    await tester.drag(scroll, const Offset(0, -500));
    await tester.pumpAndSettle();
    final position = feedOffset();
    expect(position, greaterThan(0));

    await tester.tap(slot('Insights'));
    await tester.pumpAndSettle();
    expect(find.byType(InsightsScreen), findsOneWidget);
    await tester.tap(slot('Feed'));
    await tester.pumpAndSettle();
    expect(feedOffset(), position);

    await tester.tap(slot('Summary'));
    await tester.pumpAndSettle();
    expect(find.byType(SummaryScreen).hitTestable(), findsOneWidget);
    await tester.tap(slot('Feed'));
    await tester.pumpAndSettle();
    expect(feedOffset(), position);

    await tester.drag(scroll, const Offset(0, 2000));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    await tester.enterText(entryField('Mood (0–10)'), '5');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(entryField('Mood (0–10)')).controller!.text,
      '5',
    );
  });

  testWidgets(
    'central plus menu opens both actions and closes without creating',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FakeStore();
      final insights = FakeInsightStore();
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () async => store,
          insightStore: insights,
          insightDismissalStore: FakeInsightDismissalStore(),
        ),
      );
      await tester.pumpAndSettle();
      final plus = find.byKey(const ValueKey('root-new-entry'));
      Finder slot(String label) => find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      );
      int selected() => tester
          .widget<NavigationBar>(find.byType(NavigationBar))
          .selectedIndex;

      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('create-menu')), findsOneWidget);
      expect(find.byKey(const ValueKey('create-entry')), findsOneWidget);
      expect(find.byKey(const ValueKey('create-insight')), findsOneWidget);
      expect(find.text('What to add?'), findsOneWidget);
      expect(find.byType(Form), findsNothing);
      expect(selected(), 0);

      // A navigation-bar tap hits the modal scrim, not the underlying tab.
      await tester.tap(slot('Summary'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('create-menu')), findsNothing);
      expect(selected(), 0);

      await tester.tap(plus);
      await tester.pumpAndSettle();
      // Android/system Back closes the modal menu before leaving the root.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('create-menu')), findsNothing);
      expect(find.byType(EntryForm), findsNothing);
      expect(selected(), 0);

      // Repeated plus closes the modal route and creates nothing.
      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('create-menu')), findsOneWidget);
      await tester.tap(plus, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('create-menu')), findsNothing);

      await tester.tap(plus);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('create-menu')), findsNothing);

      await tester.tap(plus);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create-menu-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('create-menu')), findsNothing);
      expect(insights.items, isEmpty);

      await tester.tap(plus);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create-entry')));
      await tester.pumpAndSettle();
      expect(find.byType(EntryForm), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(selected(), 0);

      await tester.tap(plus);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create-insight')));
      await tester.pumpAndSettle();
      expect(find.byType(InsightFormScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(selected(), 0);
      expect(insights.items, isEmpty);

      // From another section the menu keeps that section selected after return.
      await tester.tap(slot('Summary'));
      await tester.pumpAndSettle();
      expect(selected(), 1);
      await tester.tap(plus);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create-entry')));
      await tester.pumpAndSettle();
      expect(find.byType(EntryForm), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(selected(), 1);

      for (final (label, index) in [
        ('Feed', 0),
        ('Summary', 1),
        ('Insights', 2),
        ('Settings', 3),
      ]) {
        await tester.tap(slot(label));
        await tester.pumpAndSettle();
        expect(selected(), index);
        await tester.tap(slot('Summary'));
        await tester.pumpAndSettle();
        expect(selected(), 1);
        expect(find.byType(SummaryScreen).hitTestable(), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
      }
    },
  );

  testWidgets('create menu actions keep feed scroll and dirty entry draft', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = FakeStore();
    for (var i = 0; i < 20; i++) {
      await store.create(
        Entry(
          date: DateTime(2026, 1, 20 - i),
          ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
          note: 'synthetic $i',
        ),
      );
    }
    final insights = FakeInsightStore();
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => store,
        insightStore: insights,
        insightDismissalStore: FakeInsightDismissalStore(),
      ),
    );
    await tester.pumpAndSettle();
    final scroll = find.descendant(
      of: find.byType(HistoryScreen),
      matching: find.byType(CustomScrollView),
    );
    double offset() => tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)),
        )
        .position
        .pixels;
    await tester.drag(scroll, const Offset(0, -450));
    await tester.pumpAndSettle();
    final position = offset();
    expect(position, greaterThan(0));
    final plus = find.byKey(const ValueKey('root-new-entry'));

    await tester.tap(plus);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-entry')));
    await tester.pumpAndSettle();
    await tester.enterText(entryField('Mood (0–10)'), '6');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(entryField('Mood (0–10)')).controller!.text,
      '6',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Discard'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryForm), findsNothing);
    expect(offset(), position);

    await tester.tap(plus);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-insight')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Synthetic thought',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('insight-form-save')));
    await tester.pumpAndSettle();
    expect(find.byType(InsightFormScreen), findsNothing);
    expect(insights.items.single.text, 'Synthetic thought');
    expect(offset(), position);
  });

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    testWidgets(
      'nav slots and create menu are labelled ${locale.languageCode}',
      (tester) async {
        tester.platformDispatcher.localesTestValue = [locale];
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        final ru = locale.languageCode == 'ru';
        await tester.pumpWidget(
          GoodMoodApp(
            openStore: () async => FakeStore(),
            insightStore: FakeInsightStore(),
          ),
        );
        await tester.pumpAndSettle();
        final bar = find.byType(NavigationBar);
        expect(tester.widget<NavigationBar>(bar).destinations.length, 4);
        for (final label in [
          ru ? 'Лента' : 'Feed',
          ru ? 'Сводка' : 'Summary',
          ru ? 'Инсайты' : 'Insights',
          ru ? 'Настройки' : 'Settings',
        ]) {
          expect(
            find.descendant(of: bar, matching: find.text(label)),
            findsOneWidget,
          );
        }
        final plus = find.byKey(const ValueKey('root-new-entry'));
        expect(plus, findsOneWidget);
        expect(
          tester.widget<IconButton>(plus).tooltip,
          ru ? 'Создать запись или инсайт' : 'Create entry or insight',
        );
        final buttonRect = tester.getRect(plus);
        final barRect = tester.getRect(bar);
        expect(buttonRect.size, const Size(48, 48));
        expect(buttonRect.center.dx, closeTo(barRect.center.dx, 0.1));
        final material = tester.widget<Material>(
          find.ancestor(of: plus, matching: find.byType(Material)).first,
        );
        expect(material.shape, isA<CircleBorder>());
        expect(material.color, const Color(0xff28542e));

        await tester.tap(plus);
        await tester.pumpAndSettle();
        expect(
          find.text(ru ? 'Что добавить?' : 'What to add?'),
          findsOneWidget,
        );
        expect(find.text(ru ? 'Запись' : 'Entry'), findsOneWidget);
        expect(find.text(ru ? 'Инсайт' : 'Insight'), findsOneWidget);
        expect(
          find.text(
            ru
                ? 'Отметить настроение, энергию и тревогу'
                : 'Rate mood, energy and anxiety',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            ru
                ? 'Сохранить мысль, которая поможет позже'
                : 'Save a thought that will help later',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('nav remains operable with large text ${locale.languageCode}', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = [locale];
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () async => FakeStore(),
          insightStore: FakeInsightStore(),
        ),
      );
      await tester.pumpAndSettle();
      final ru = locale.languageCode == 'ru';
      final bar = find.byType(NavigationBar);
      final settings = find.descendant(
        of: bar,
        matching: find.text(ru ? 'Настройки' : 'Settings'),
      );
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(tester.widget<NavigationBar>(bar).selectedIndex, 3);
      await tester.tap(find.byKey(const ValueKey('root-new-entry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('create-menu')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('create-entry')));
      await tester.pumpAndSettle();
      expect(find.byType(Form), findsOneWidget);
    });
  }

  testWidgets(
    'root nav lets the scrolling body reach the bar behind the raised plus',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FakeStore();
      await store.create(
        Entry(
          date: DateTime.now(),
          ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
        ),
      );
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () async => store,
          insightStore: FakeInsightStore(),
        ),
      );
      await tester.pumpAndSettle();
      final nav = find.byType(NavigationBar);
      final plus = find.byKey(const ValueKey('root-new-entry'));
      final barRect = tester.getRect(nav);
      final plusRect = tester.getRect(plus);
      // The visible NavigationBar surface stays 12 dp below the plus top.
      expect(barRect.top - plusRect.top, closeTo(12, 0.1));
      expect(plusRect.size, const Size(48, 48));
      final list = find.descendant(
        of: find.byType(HistoryScreen),
        matching: find.byType(CustomScrollView),
      );
      expect(
        tester.getRect(list).bottom,
        closeTo(barRect.top, 0.1),
      );
      final rootScaffold = tester.widget<Scaffold>(
        find.ancestor(of: nav, matching: find.byType(Scaffold)).first,
      );
      expect(rootScaffold.backgroundColor, const Color(0xfffbf4f0));

      ScaffoldMessenger.of(tester.element(find.byType(HistoryScreen)))
          .showSnackBar(const SnackBar(content: Text('Synthetic snackbar')));
      await tester.pumpAndSettle();
      final snackText = find.text('Synthetic snackbar');
      expect(tester.getRect(snackText).bottom, lessThanOrEqualTo(plusRect.top));
    },
  );

  testWidgets('settings remains available while entry store opens or fails', (
    tester,
  ) async {
    final opening = Completer<EntryStore>();
    var attempts = 0;
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () {
          attempts++;
          return attempts == 1 ? opening.future : Future.value(FakeStore());
        },
        insightStore: FakeInsightStore(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Settings').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Theme'), findsOneWidget);
    opening.completeError(StateError('synthetic open failure'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Feed').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.widgetWithText(FilledButton, 'New entry'), findsOneWidget);
  });

  testWidgets('summary routing, filters, windows, retry and pinned table', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = FakeStore()..summaryHasData = true;
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    final preview = find.byType(SummaryPreview);
    expect(tester.getSize(preview).width, 328);
    tester.view.physicalSize = const Size(600, 800);
    await tester.pumpAndSettle();
    expect(tester.getSize(preview).width, 568);
    // Лента (превью) и невидимая вкладка сводки читают по умолчанию 7 дней.
    expect(store.summaryWindows, [7, 7]);
    await tester.tap(find.byKey(const ValueKey('summary-preview-chart')));
    await tester.pumpAndSettle();
    expect(find.byType(SummaryScreen), findsOneWidget);
    final summaryList = find.descendant(
      of: find.byType(SummaryScreen),
      matching: find.byType(CustomScrollView),
    );
    expect(tester.getSize(summaryList).width, 600);
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpAndSettle();
    expect(tester.getSize(summaryList).width, 360);
    expect(store.summaryWindows, [7, 7, 7]);
    expect(find.byType(FilterChip), findsNWidgets(3));
    final metrics = find.byKey(const ValueKey('summary-metrics-scroll'));
    expect(find.text('Date'), findsOneWidget);
    expect(find.text('Aggression'), findsNothing);
    expect(metrics, findsNothing);
    expect(find.text('Mood: 0'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Mood'));
    await tester.pumpAndSettle();
    expect(find.text('Mood: 0'), findsNothing);
    expect(find.text('Energy: 8'), findsOneWidget);
    await tester.tap(find.text('3 days'));
    await tester.pumpAndSettle();
    expect(store.summaryWindows.last, 3);
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(store.summaryWindows.last, 30);
    tester.view.physicalSize = const Size(198, 800);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Date'),
      250,
      scrollable: find
          .descendant(
            of: find.byType(SummaryScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.text('Date')),
      alignment: 0.3,
    );
    await tester.pumpAndSettle();
    final datePosition = tester.getTopLeft(find.text('Date'));
    expect(datePosition.dx, lessThan(tester.getTopLeft(metrics).dx));
    final metricScroll = tester.state<ScrollableState>(
      find.descendant(of: metrics, matching: find.byType(Scrollable)),
    );
    final initialOffset = metricScroll.position.pixels;
    await tester.dragFrom(
      Offset(
        tester.getTopLeft(metrics).dx + 25,
        tester.getCenter(find.text('Date')).dy,
      ),
      const Offset(-150, 0),
    );
    await tester.pumpAndSettle();
    expect(metricScroll.position.pixels, greaterThan(initialOffset));
    expect(tester.getTopLeft(find.text('Date')).dx, datePosition.dx);
    expect(tester.takeException(), isNull);
  });

  testWidgets('summary empty, all-off and read error states', (tester) async {
    final store = FakeStore()..failSummary = true;
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('State · 7 days'));
    await tester.pumpAndSettle();
    expect(find.text('Could not read the summary.'), findsOneWidget);
    store.failSummary = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No data for the selected measures.'), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
    store.summaryHasData = true;
    await tester.tap(find.text('3 days'));
    await tester.pumpAndSettle();
    for (final name in ['State', 'Mood', 'Energy']) {
      await tester.tap(find.widgetWithText(FilterChip, name));
      await tester.pumpAndSettle();
    }
    expect(find.text('Select a measure to see your summary.'), findsOneWidget);
  });
  testWidgets('settings preserve a dirty form at 360dp and follow system', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = FakePreferencesStore();
    await tester.pumpWidget(
      GoodMoodApp(openStore: () async => FakeStore(), preferencesStore: prefs),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    await enterCore(tester);
    await tester.scrollUntilVisible(
      entryField('Note'),
      200,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(entryField('Note'), 'synthetic note');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byTooltip('Settings')).shortestSide,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-notifications')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    expect(find.text('System'), findsOneWidget);
    await tester.tap(find.text('Russian'));
    await tester.pumpAndSettle();
    expect(find.text('Язык'), findsOneWidget);
    expect(find.text('Английский'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Русский'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Тёмная'));
    await tester.pumpAndSettle();
    expect(prefs.value.language, AppLanguage.russian);
    expect(prefs.value.theme, AppTheme.dark);
    expect(find.text('Светлая'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Тёмная'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('synthetic note'), findsOneWidget);
    expect(find.text('0'), findsWidgets);
    expect(find.text('10'), findsWidgets);
    expect(find.text('5'), findsWidgets);
    expect(
      Theme.of(tester.element(find.byType(Form))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.byTooltip('Настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Системная'));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    expect(prefs.value.language, AppLanguage.system);
    expect(prefs.value.theme, AppTheme.system);
  });

  testWidgets(
    'root insight toggle persists, retries failures, and bypasses menu',
    (tester) async {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final prefs = FakePreferencesStore()
          ..value = AppPreferences(theme: theme);
        await tester.pumpWidget(
          GoodMoodApp(
            openStore: () async => FakeStore(),
            preferencesStore: prefs,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Settings').last);
        await tester.pumpAndSettle();
        final toggle = find.byKey(const ValueKey('settings-insights-enabled'));
        expect(toggle, findsOneWidget);
        expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
        expect(
          Theme.of(tester.element(toggle)).brightness,
          theme == AppTheme.dark ? Brightness.dark : Brightness.light,
        );

        prefs.failWrite = true;
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
        expect(
          find.text(
            'Could not save settings. The previous selection is still active.',
          ),
          findsOneWidget,
        );
        prefs.failWrite = false;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(prefs.value.insightsEnabled, isFalse);
        expect(tester.widget<SwitchListTile>(toggle).value, isFalse);

        await tester.tap(find.text('Feed').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('root-new-entry')));
        await tester.pumpAndSettle();
        expect(find.byType(EntryForm), findsOneWidget);
        expect(find.byKey(const ValueKey('create-menu')), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(prefs.value.insightsEnabled, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'feed back-to-top threshold follows viewport and scrolls to start',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FakeStore();
      await store.create(
        Entry(
          date: DateTime(2026, 6, 20),
          ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
          note: 'short synthetic feed',
        ),
      );
      await tester.pumpWidget(
        GoodMoodApp(
          key: const ValueKey('short-feed'),
          openStore: () async => store,
        ),
      );
      await tester.pumpAndSettle();
      final feed = find.byType(HistoryScreen);
      final scroll = find.descendant(
        of: feed,
        matching: find.byType(CustomScrollView),
      );
      expect(find.byKey(const ValueKey('feed-back-to-top')), findsNothing);
      await tester.drag(scroll, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('feed-back-to-top')), findsNothing);

      for (var i = 1; i < 36; i++) {
        await store.create(
          Entry(
            date: DateTime(2026, 6, 20 - i),
            ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
            note: 'synthetic feed $i',
          ),
        );
      }
      await tester.pumpWidget(
        GoodMoodApp(
          key: const ValueKey('long-feed'),
          openStore: () async => store,
        ),
      );
      await tester.pumpAndSettle();
      final longScroll = find.descendant(
        of: find.byType(HistoryScreen),
        matching: find.byType(CustomScrollView),
      );
      final viewport = tester.getSize(longScroll).height;
      await tester.drag(longScroll, Offset(0, -viewport * 1.6));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('feed-back-to-top')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('feed-back-to-top')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('feed-back-to-top')), findsNothing);
    },
  );

  testWidgets('settings tiles show current values and keep submenu open', (
    tester,
  ) async {
    final prefs = FakePreferencesStore()
      ..value = const AppPreferences(
        language: AppLanguage.russian,
        theme: AppTheme.dark,
      );
    await tester.pumpWidget(
      GoodMoodApp(openStore: () async => FakeStore(), preferencesStore: prefs),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки').last);
    await tester.pumpAndSettle();
    expect(find.text('Русский'), findsOneWidget);
    expect(find.text('Тёмная'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    expect(find.text('Язык'), findsOneWidget);
    expect(
      tester
          .widget<RadioGroup<AppLanguage>>(find.byType(RadioGroup<AppLanguage>))
          .groupValue,
      AppLanguage.russian,
    );
    await tester.tap(find.text('Английский'));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-theme')));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
    expect(
      tester
          .widget<RadioGroup<AppTheme>>(find.byType(RadioGroup<AppTheme>))
          .groupValue,
      AppTheme.dark,
    );
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(find.text('Theme'), findsOneWidget);
    expect(prefs.value.theme, AppTheme.light);
    expect(prefs.value.language, AppLanguage.english);
  });

  testWidgets(
    'settings notifications tile is shown only on root Android settings',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final prefs = FakePreferencesStore();
      await tester.pumpWidget(GoodMoodApp(preferencesStore: prefs));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-notifications')),
        findsOneWidget,
      );
      expect(find.text('Notifications'), findsOneWidget);
    },
  );

  testWidgets('settings read and write errors can be retried safely', (
    tester,
  ) async {
    final prefs = FakePreferencesStore()..failRead = true;
    await tester.pumpWidget(
      GoodMoodApp(openStore: () async => FakeStore(), preferencesStore: prefs),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Could not read settings.'), findsOneWidget);
    prefs.failRead = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    prefs.failWrite = true;
    await tester.tap(find.byKey(const ValueKey('settings-theme')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(prefs.value.theme, AppTheme.system);
    expect(
      find.text(
        'Could not save settings. The previous selection is still active.',
      ),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Could not save settings. The previous selection is still active.',
      ),
      findsNothing,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-theme')));
    await tester.pumpAndSettle();
    prefs.failWrite = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(prefs.value.theme, AppTheme.dark);
    expect(prefs.value.language, AppLanguage.system);
    expect(
      find.text(
        'Could not save settings. The previous selection is still active.',
      ),
      findsNothing,
    );
  });
  testWidgets(
    'pending preference save blocks navigation and applies on success',
    (tester) async {
      final prefs = FakePreferencesStore()..pendingWrite = Completer<void>();
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () async => FakeStore(),
          preferencesStore: prefs,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-theme')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pump();
      expect(prefs.value.theme, AppTheme.system);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      expect(find.text('Light'), findsOneWidget);
      prefs.pendingWrite!.complete();
      await tester.pumpAndSettle();
      expect(prefs.value.theme, AppTheme.dark);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Dark'), findsOneWidget);
      await tester.tap(find.text('Feed').last);
      await tester.pumpAndSettle();
      expect(find.text('Diary'), findsOneWidget);
    },
  );
  testWidgets('paging request response after dispose does not surface', (
    tester,
  ) async {
    final pending = Completer<List<SavedEntry>>();
    final store = FakeStore()..pendingOpenPages.add(pending);
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    pending.complete([pageEntry(9, DateTime(2026, 11, 27))]);
    await tester.pump();
    expect(find.byType(HistoryScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('history paging continues through short content', (tester) async {
    final store = FakeStore()
      ..entries.add(pageEntry(1, DateTime(2026, 11, 28)))
      ..pageResults[DateTime(2026, 11, 28)] = [
        pageEntry(2, DateTime(2026, 11, 27)),
      ];
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(store.pageReads, 3);
    expect(find.text('Mood  4'), findsNWidgets(2));
  });

  testWidgets('history paging fills short viewport and guards requests', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final next = Completer<List<SavedEntry>>();
    final store = FakeStore()
      ..entries.add(pageEntry(3, DateTime(2026, 11, 28)))
      ..pendingPages[DateTime(2026, 11, 28)] = next;
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pump();
    expect(store.pageReads, 2);
    await tester.pump();
    expect(store.pageReads, 2);
    next.complete([pageEntry(4, DateTime(2026, 11, 27))]);
    await tester.pumpAndSettle();
    expect(find.text('Mood  4'), findsNWidgets(2));
  });

  testWidgets('history paging appends a whole earlier day in order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final today = DateTime(2026, 11, 28);
    final earlier = DateTime(2026, 11, 26);
    SavedEntry dayEntry(int id, DateTime date, String note) => SavedEntry(
      id: id,
      createdAt: DateTime(date.year, date.month, date.day, 20, id),
      entry: Entry(
        date: date,
        ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
        note: note,
      ),
    );
    final store = FakeStore()
      ..entries.addAll([
        for (var id = 10; id >= 1; id--) dayEntry(id, today, 'today-note-$id'),
      ])
      ..pageResults[today] = [
        for (var id = 20; id >= 11; id--) dayEntry(id, earlier, 'old-note-$id'),
      ];
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    final scrollable = find
        .descendant(
          of: find.byType(HistoryScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('today-note-1'),
      200,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    final offset = tester.state<ScrollableState>(scrollable).position.pixels;
    expect(offset, greaterThan(0));
    // Целый предыдущий день подгружен одной порцией.
    expect(store.pageReads, 2);
    // Позиция прокрутки сохранена: содержимое добавлено вниз без скачка.
    expect(tester.state<ScrollableState>(scrollable).position.pixels, offset);
    // Порядок внутри дня и отсутствие дублей: сверху новые записи, ниже
    // старые; леничный список строит карточки только у видимой области.
    for (var id = 20; id >= 11; id--) {
      await tester.scrollUntilVisible(
        find.text('old-note-$id'),
        200,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('old-note-$id'), findsOneWidget);
    }
  });

  testWidgets('paging failure stays visible and explicit retry resumes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final store = FakeStore()
      ..entries.add(pageEntry(1, DateTime(2026, 11, 28)))
      ..failNextPage = true;
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(find.text('Mood  4'), findsOneWidget);
    expect(
      find.text('Could not open or read the diary. Your data was not deleted.'),
      findsOneWidget,
    );
    expect(store.pageReads, 2);
    // Граница после сбоя не перезапускает чтение автоматически.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(store.pageReads, 2);
    store.failRead = false;
    store.pageResults[DateTime(2026, 11, 28)] = [
      pageEntry(2, DateTime(2026, 11, 27)),
    ];
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Mood  4'), findsNWidgets(2));
    expect(store.pageReads, 4);
  });

  testWidgets('trash confirmation, restoration and read errors', (
    tester,
  ) async {
    final store = FakeStore();
    await store.create(
      Entry(
        date: DateTime(2024, 2, 3),
        ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
        sleepMinutes: 432,
        note: 'synthetic trash entry',
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('synthetic trash entry'));
    await tester.pumpAndSettle();
    final delete = find.byTooltip('Move to trash');
    expect(tester.getSize(delete).shortestSide, greaterThanOrEqualTo(48));
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.entries, hasLength(1));
    final deletion = Completer<void>();
    store.pendingTrashMutation = deletion;
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Move to trash'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('synthetic trash entry'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Edit'))
          .onPressed,
      isNull,
    );
    deletion.complete();
    store.pendingTrashMutation = null;
    await tester.pumpAndSettle();
    expect(store.entries, isEmpty);
    expect(store.trash, hasLength(1));
    expect(find.text('No entries yet.'), findsOneWidget);
    store.failTrashRead = true;
    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not read trash. Please try again.'),
      findsOneWidget,
    );
    store.failTrashRead = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('synthetic trash entry'), findsOneWidget);
    final restoration = Completer<void>();
    store.pendingTrashMutation = restoration;
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Restore'), findsOneWidget);
    restoration.complete();
    store.pendingTrashMutation = null;
    await tester.pumpAndSettle();
    expect(store.entries, hasLength(1));
    expect(store.entries.single.entry.sleepMinutes, 432);
    expect(find.text('Trash is empty.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('synthetic trash entry'), findsOneWidget);
  });

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final count in [1, 2, 5]) {
      testWidgets('trash count ${locale.languageCode} $count', (tester) async {
        tester.platformDispatcher.localesTestValue = [locale];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        final ru = locale.languageCode == 'ru';
        final store = FakeStore();
        for (var i = 1; i <= count; i++) {
          store.trash.add(
            SavedEntry(
              id: i,
              createdAt: null,
              entry: Entry(
                date: DateTime(2024, 2, i),
                ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
              ),
            ),
          );
        }
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        await tester.tap(find.text(ru ? 'Корзина' : 'Trash'));
        await tester.pumpAndSettle();
        final expected = ru
            ? (count == 1
                  ? '1 запись'
                  : count == 2
                  ? '2 записи'
                  : '5 записей')
            : (count == 1 ? '1 entry' : '$count entries');
        expect(find.text(expected), findsOneWidget);
      });
    }
  }

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets('360dp $locale $brightness renders summary and trash', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.localesTestValue = [locale];
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final ru = locale.languageCode == 'ru';
        final store = FakeStore()..summaryHasData = true;
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        expect(
          find.text(ru ? 'Записей пока нет.' : 'No entries yet.'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('summary-preview-chart')));
        await tester.pumpAndSettle();
        expect(find.text(ru ? 'Сводка' : 'Summary'), findsWidgets);
        expect(find.byType(SummaryScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(SummaryScreen))).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text(ru ? 'Корзина' : 'Trash'));
        await tester.pumpAndSettle();
        expect(
          find.text(ru ? 'Корзина пуста.' : 'Trash is empty.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('empty history, explicit core, save and full literal detail', (
    tester,
  ) async {
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(find.text('No entries yet.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    await tapNext(tester);
    expect(store.attempts, 0);
    expect(activitiesSave, findsNothing);
    await tester.scrollUntilVisible(
      entryField('Mood (0–10)'),
      -250,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await enterCore(tester);
    final note = '<b>literal</b>${'x' * 5100}';
    await tester.scrollUntilVisible(
      entryField('Note'),
      250,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(entryField('Note'), note);
    await tapSave(tester);
    await tester.pumpAndSettle();
    expect(store.entries.single.entry.note, note);
    expect(store.entries.single.entry.ratings, isNot(contains('focus')));
    await tester.tap(find.text('Mood  0'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(note),
      300,
      scrollable: find
          .descendant(
            of: find.byType(EntryDetail),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text(note), findsOneWidget);
    final detailContext = tester.element(find.byType(EntryDetail));
    final material = MaterialLocalizations.of(detailContext);
    final created = store.entries.single.createdAt!.toLocal();
    final added =
        'Added: ${material.formatFullDate(created)} ${material.formatTimeOfDay(TimeOfDay.fromDateTime(created))}';
    final detailScroll = find
        .descendant(
          of: find.byType(EntryDetail),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text(added),
      200,
      scrollable: detailScroll,
    );
    expect(find.text(added), findsOneWidget);
  });

  testWidgets('activities search and back retain a same-day entry draft', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final existing = pageEntry(99, today);
    final store = FakeStore()..entries.add(existing);
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('root-new-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-entry')));
    await tester.pumpAndSettle();
    await enterCore(tester);
    await tester.ensureVisible(entryField('Note'));
    await tester.enterText(entryField('Note'), 'synthetic activities draft');
    await tapNext(tester);
    await tester.pumpAndSettle();
    expect(store.attempts, 0);
    expect(store.entries, [existing]);

    await tester.tap(activityButton(1));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('activities-search'));
    await tester.enterText(search, 'read');
    await tester.pumpAndSettle();
    expect(activityButton(1), findsNothing);
    await tester.tap(activityButton(10));
    await tester.pumpAndSettle();
    expectActivitySelection(tester, {1, 10});
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    expect(activityButton(1), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard this entry?'), findsNothing);
    expect(find.text('synthetic activities draft'), findsOneWidget);
    final mood = entryField('Mood (0–10)');
    await tester.ensureVisible(mood);
    await tester.enterText(mood, '7');
    await tapNext(tester);
    await tester.pumpAndSettle();
    expectActivitySelection(tester, {1, 10});
    expect(store.attempts, 0);
    await tapActivitySave(tester);
    await tester.pumpAndSettle();

    expect(store.entries, hasLength(2));
    final saved = store.entries.first;
    expect(saved.entry.date, today);
    expect(saved.entry.ratings['mood'], 7);
    expect(saved.entry.note, 'synthetic activities draft');
    expect(
      saved.activities.map((activity) => activity.id),
      unorderedEquals([1, 10]),
    );
    expect(store.entries.last, same(existing));
    expect(existing.activities, isEmpty);
    expect(find.byType(EntryForm), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('activities save with no selection uses the final save time', (
    tester,
  ) async {
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    await enterCore(tester);
    await tapNext(tester);
    await tester.pumpAndSettle();
    expectActivitySelection(tester, {});
    expect(store.attempts, 0);
    final beforeSave = DateTime.now().toUtc();
    await tapActivitySave(tester);
    await tester.pumpAndSettle();

    final saved = store.entries.single;
    final createdAt = saved.createdAt!;
    expect(createdAt.isBefore(beforeSave), isFalse);
    expect(createdAt.isAfter(DateTime.now().toUtc()), isFalse);
    final eventTime = createdAt.toLocal();
    expect(saved.entry.date, DateUtils.dateOnly(eventTime));
    expect(
      saved.entry.eventMinuteOfDay,
      eventTime.hour * 60 + eventTime.minute,
    );
    expect(saved.activities, isEmpty);
  });

  testWidgets(
    'activities system back and discard leave no entry or selection',
    (tester) async {
      final store = FakeStore();
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      final newEntry = find.widgetWithText(FilledButton, 'New entry');
      await tester.tap(newEntry);
      await tester.pumpAndSettle();
      await enterCore(tester);
      await tapNext(tester);
      await tester.pumpAndSettle();
      await tester.tap(activityButton(1));
      await tester.pumpAndSettle();
      expectActivitySelection(tester, {1});

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(entryNext, findsOneWidget);
      expect(find.text('Discard this entry?'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard this entry?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('No entries yet.'), findsOneWidget);
      expect(store.attempts, 0);
      expect(store.entries, isEmpty);

      await tester.tap(newEntry);
      await tester.pumpAndSettle();
      await enterCore(tester);
      await tapNext(tester);
      await tester.pumpAndSettle();
      expectActivitySelection(tester, {});
    },
  );

  testWidgets(
    'failed save keeps input for retry and pending save cannot duplicate',
    (tester) async {
      final store = FakeStore()..fail = true;
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      final scroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        entryField('Focus (0–10)'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(entryField('Focus (0–10)'), '0');
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Hours'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Hours'), '7');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minutes'),
        '2',
      );
      await tester.scrollUntilVisible(
        entryField('Note'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(entryField('Note'), 'synthetic input');
      await tapNext(tester);
      await tester.pumpAndSettle();
      await tester.tap(activityButton(1));
      await tester.pumpAndSettle();
      await tapActivitySave(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not save'), findsOneWidget);
      expect(store.entries, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard this entry?'), findsNothing);
      expect(find.text('synthetic input'), findsOneWidget);
      await tapNext(tester);
      await tester.pumpAndSettle();
      expectActivitySelection(tester, {1});
      store.fail = false;
      store.pending = Completer<void>();
      await tester.tap(activitiesSave);
      await tester.tap(activitiesSave);
      await tester.pump();
      expect(tester.widget<FilledButton>(activitiesSave).onPressed, isNull);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(activitiesSave, findsOneWidget);
      expect(store.attempts, 2);
      expect(store.entries, isEmpty);
      store.pending!.complete();
      await tester.pumpAndSettle();
      expect(store.entries, hasLength(1));
      expect(store.entries.single.entry.ratings['mood'], 0);
      expect(store.entries.single.entry.ratings['focus'], 0);
      expect(store.entries.single.entry.sleepMinutes, 422);
      expect(store.entries.single.entry.note, 'synthetic input');
      expect(store.entries.single.activities.single.id, 1);
      expect(find.byType(EntryForm), findsNothing);
    },
  );

  testWidgets('360dp sliders and numeric input share explicit scores', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    expect(find.text('—'), findsNWidgets(5));
    await tapNext(tester);
    expect(store.attempts, 0);
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    final field = entryField('Mood (0–10)');
    await tester.scrollUntilVisible(field, -200, scrollable: scroll);
    final semantics = tester.ensureSemantics();
    expect(
      find.semantics.byPredicate((node) {
        final data = node.getSemanticsData();
        return data.label == 'Mood' && data.value == 'Not selected';
      }).evaluate(),
      hasLength(1),
    );
    expect(tester.getSize(field), const Size(48, 48));
    expect(
      tester.getTopRight(field).dx,
      tester.getTopRight(entryField('Energy (0–10)')).dx,
    );
    expect(tester.getSize(find.byType(Slider).first).height, 48);
    await tester.tapAt(tester.getCenter(find.byType(Slider).first));
    await tester.pump();
    expect(tester.widget<TextFormField>(field).controller!.text, '5');
    semantics.dispose();
    final moodSlider = find.byType(Slider).first;
    final drag = await tester.startGesture(tester.getCenter(moodSlider));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    await drag.moveBy(const Offset(55, 0));
    await tester.pump();
    expect(
      int.parse(tester.widget<TextFormField>(field).controller!.text),
      greaterThan(5),
    );
    await drag.up();
    await tester.pumpAndSettle();
    await tester.enterText(field, '8');
    await tester.pump();
    expect(tester.widget<Slider>(moodSlider).value, 8);
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(Slider).first));
    await tester.pump();
    expect(tester.widget<TextFormField>(field).controller!.text, '5');
    final focusField = entryField('Focus (0–10)');
    await tester.scrollUntilVisible(focusField, 200, scrollable: scroll);
    await tester.enterText(focusField, '4');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();
    expect(tester.widget<TextFormField>(focusField).controller!.text, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('360dp non-score controls have accessible hit targets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final semantics = tester.ensureSemantics();
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();

    void check(Finder target, String name, String label) {
      final size = tester.getSize(target);
      expect(
        size.width,
        greaterThanOrEqualTo(48),
        reason: '$name width: $size',
      );
      expect(
        size.height,
        greaterThanOrEqualTo(48),
        reason: '$name height: $size',
      );
      expect(target.hitTestable(), findsOneWidget, reason: name);
      final data = tester.getSemantics(target);
      expect('${data.label} ${data.tooltip}', contains(label), reason: name);
    }

    final newEntry = find.widgetWithText(FilledButton, 'New entry');
    check(newEntry, 'New entry', 'New entry');
    await tester.tap(newEntry);
    await tester.pumpAndSettle();
    check(
      find.descendant(
        of: find.byType(BackButton),
        matching: find.byType(IconButton),
      ),
      'form Back',
      'Back',
    );
    final date = find.widgetWithIcon(TextButton, Icons.calendar_today);
    check(date, 'date picker', 'Date:');
    await tester.tap(date);
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    for (final label in ['Hours', 'Minutes', 'Note']) {
      final field = label == 'Note'
          ? entryField(label)
          : find.widgetWithText(TextFormField, label);
      await tester.scrollUntilVisible(field, 200, scrollable: scroll);
      await tester.pumpAndSettle();
      final input = find.descendant(
        of: field,
        matching: find.byType(TextField),
      );
      check(input, label, label);
      await tester.tap(input);
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: input, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        isTrue,
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
    }
    await tester.scrollUntilVisible(entryNext, 200, scrollable: scroll);
    await tester.pumpAndSettle();
    check(entryNext, 'Next', 'Next');
    await tester.enterText(entryField('Note'), 'synthetic');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    for (final label in ['Keep editing', 'Discard']) {
      check(find.widgetWithText(TextButton, label), label, label);
    }
    await tester.tap(find.widgetWithText(TextButton, 'Keep editing'));
    await tester.pumpAndSettle();
    await enterCore(tester);
    await tapNext(tester);
    await tester.pumpAndSettle();
    check(activitiesSave, 'Save', 'Save');
    await tapActivitySave(tester);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      GoodMoodApp(openStore: () async => FakeStore()..failRead = true),
    );
    await tester.pumpAndSettle();
    check(find.widgetWithText(FilledButton, 'Retry'), 'history Retry', 'Retry');
    semantics.dispose();
  });

  testWidgets('360dp score controls have accessible 48dp hit targets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => FakeStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    for (final (index, label) in [
      'Mood',
      'Energy',
      'Anxiety',
      'Focus',
      'Aggression',
    ].indexed) {
      final field = entryField('$label (0–10)');
      await tester.scrollUntilVisible(field, 150, scrollable: scroll);
      final input = find.descendant(
        of: field,
        matching: find.byType(TextField),
      );
      final slider = find.byType(Slider).at(index);
      for (final target in [input, slider]) {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        final size = tester.getSize(target);
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
        expect(target.hitTestable(), findsOneWidget, reason: label);
      }
      await tester.ensureVisible(input);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getTopLeft(input) + const Offset(4, 4));
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: input, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        isTrue,
        reason: label,
      );
      expect(tester.getSemantics(field).label, contains('$label (0–10)'));
      expect(tester.getSemantics(slider).label, contains(label));
      await tester.enterText(field, '7');
      await tester.pump();
      expect(tester.widget<Slider>(slider).value, 7);
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      if (index >= 3) {
        final clear = find.widgetWithIcon(IconButton, Icons.clear).last;
        final size = tester.getSize(clear);
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
        expect(clear.hitTestable(), findsOneWidget, reason: label);
        expect(tester.getSemantics(clear).tooltip, 'Clear text');
        await tester.tap(clear);
        await tester.pump();
        expect(tester.widget<TextFormField>(field).controller!.text, isEmpty);
      }
    }
    semantics.dispose();
  });

  testWidgets('360dp scroll reaches inline optionals and saves them blank', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 688);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    final fields = [
      find.byIcon(Icons.calendar_today),
      for (final label in ['Mood', 'Energy', 'Anxiety', 'Focus', 'Aggression'])
        entryField('$label (0–10)'),
      find.text('Sleep'),
      entryField('Note'),
    ];
    for (var i = 1; i < fields.length; i++) {
      expect(
        tester.getTopLeft(fields[i]).dy,
        greaterThan(tester.getTopLeft(fields[i - 1]).dy),
      );
    }
    await enterCore(tester);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    final focusField = fields[4];
    final focusSlider = find.byWidgetPredicate(
      (widget) => widget is Slider && widget.label == 'Focus',
    );
    await tester.ensureVisible(focusSlider);
    await tester.pumpAndSettle();
    expect(focusSlider.hitTestable(), findsOneWidget);
    final position = tester.state<ScrollableState>(scroll).position;
    final before = position.pixels;
    final gesture = await tester.startGesture(tester.getCenter(focusSlider));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, 45));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(position.pixels, lessThan(before));
    expect(tester.widget<TextFormField>(focusField).controller!.text, isEmpty);
    expect(
      find.semantics.byPredicate((node) {
        final data = node.getSemanticsData();
        return data.label == 'Focus' && data.value == 'Not selected';
      }).evaluate(),
      hasLength(1),
    );
    semantics.dispose();
    expect(store.attempts, 0);
    for (final field in fields.skip(4)) {
      await tester.scrollUntilVisible(field, 200, scrollable: scroll);
      await tester.pumpAndSettle();
      expect(field.hitTestable(), findsOneWidget);
    }
    for (final label in ['Hours', 'Minutes']) {
      expect(
        find.widgetWithText(TextFormField, label).hitTestable(),
        findsOneWidget,
      );
    }
    await tapSave(tester);
    await tester.pumpAndSettle();
    final entry = store.entries.single.entry;
    expect(entry.ratings, isNot(contains('focus')));
    expect(entry.ratings, isNot(contains('aggression')));
    expect(entry.sleepMinutes, isNull);
    expect(entry.note, isNull);
  });

  testWidgets('dirty form offers continue and discard', (tester) async {
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    await tester.enterText(entryField('Mood (0–10)'), '7');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard this entry?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(entryField('Mood (0–10)')).controller!.text,
      '7',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('No entries yet.'), findsOneWidget);
    expect(store.entries, isEmpty);
  });

  testWidgets('open failure is not empty and retry opens history', (
    tester,
  ) async {
    final store = FakeStore();
    var attempts = 0;
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async {
          if (++attempts == 1) throw StateError('synthetic failure');
          return store;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not open'), findsOneWidget);
    expect(find.text('No entries yet.'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No entries yet.'), findsOneWidget);
  });
  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets('360dp $locale $brightness reaches form with keyboard', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.localesTestValue = [locale];
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.view.resetViewInsets();
          tester.platformDispatcher.clearLocalesTestValue();
          tester.platformDispatcher.clearPlatformBrightnessTestValue();
        });
        final store = FakeStore();
        final ru = locale.languageCode == 'ru';
        final empty = find.text(ru ? 'Записей пока нет.' : 'No entries yet.');
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        expect(empty, findsOneWidget);
        expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
        await tester.tap(
          find.widgetWithText(FilledButton, ru ? 'Новая запись' : 'New entry'),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            locale.languageCode == 'ru'
                ? 'Обязательные шкалы помечены звёздочкой.'
                : 'Required scales are marked with *.',
          ),
          findsOneWidget,
        );
        final scroll = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        final note = entryField(
          locale.languageCode == 'ru' ? 'Заметка' : 'Note',
        );
        await tester.scrollUntilVisible(note, 200, scrollable: scroll);
        expectNoHorizontalPageScroll(tester, find.byType(Form));
        await tester.showKeyboard(note);
        expect(tester.testTextInput.isVisible, isTrue);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pump();
        expectNoHorizontalPageScroll(tester, find.byType(Form));
        final labels = ru
            ? ['Настроение', 'Энергия', 'Тревога', 'Фокус', 'Агрессия']
            : ['Mood', 'Energy', 'Anxiety', 'Focus', 'Aggression'];
        for (final label in labels) {
          final field = entryField('$label (0–10)');
          await tester.scrollUntilVisible(field, -200, scrollable: scroll);
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          expect(field.hitTestable(), findsOneWidget);
          if (labels.indexOf(label) < 3) await tester.enterText(field, '5');
        }
        for (final label in [
          ru ? 'Часы' : 'Hours',
          ru ? 'Минуты' : 'Minutes',
        ]) {
          final field = find.widgetWithText(TextFormField, label);
          await tester.scrollUntilVisible(field, 200, scrollable: scroll);
          expect(field.hitTestable(), findsOneWidget);
        }
        await tester.scrollUntilVisible(note, 200, scrollable: scroll);
        expect(note.hitTestable(), findsOneWidget);
        final nextLabel = ru ? 'Далее' : 'Next';
        await tester.scrollUntilVisible(entryNext, 200, scrollable: scroll);
        expect(entryNext.hitTestable(), findsOneWidget);
        expect(find.widgetWithText(FilledButton, nextLabel), findsOneWidget);
        await tapNext(tester);
        await tester.pumpAndSettle();
        expect(store.attempts, 0);
        expect(activitiesSave.hitTestable(), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, ru ? 'Сохранить' : 'Save'),
          findsOneWidget,
        );
        await tapActivitySave(tester);
        await tester.pumpAndSettle();
        expect(store.entries, hasLength(1));
        expect(store.entries.single.entry.ratings['mood'], 5);
        expect(tester.takeException(), isNull);
      });

      testWidgets('360dp $locale $brightness error and safe discard', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.localesTestValue = [locale];
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearLocalesTestValue();
          tester.platformDispatcher.clearPlatformBrightnessTestValue();
        });
        final ru = locale.languageCode == 'ru';
        final store = FakeStore()..fail = true;
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        final empty = find.text(ru ? 'Записей пока нет.' : 'No entries yet.');
        expect(empty, findsOneWidget);
        await tester.tap(
          find.widgetWithText(FilledButton, ru ? 'Новая запись' : 'New entry'),
        );
        await tester.pumpAndSettle();
        final scroll = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        for (final label
            in ru
                ? ['Настроение', 'Энергия', 'Тревога']
                : ['Mood', 'Energy', 'Anxiety']) {
          final field = entryField('$label (0–10)');
          await tester.scrollUntilVisible(field, 150, scrollable: scroll);
          await tester.enterText(field, '5');
        }
        await tapSave(tester);
        await tester.pumpAndSettle();
        expect(
          find.text(
            ru
                ? 'Не удалось сохранить. Введённые данные остались в форме. Попробуйте снова.'
                : 'Could not save. Your input is still here. Please try again.',
          ),
          findsOneWidget,
        );
        expect(store.attempts, 1);
        expect(store.entries, isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(entryNext, findsOneWidget);
        expect(
          find.text(ru ? 'Отбросить запись?' : 'Discard this entry?'),
          findsNothing,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.text(ru ? 'Отбросить запись?' : 'Discard this entry?'),
          findsOneWidget,
        );
        await tester.tap(find.text(ru ? 'Продолжить ввод' : 'Keep editing'));
        await tester.pumpAndSettle();
        final mood = entryField('${ru ? 'Настроение' : 'Mood'} (0–10)');
        expect(tester.widget<TextFormField>(mood).controller!.text, '5');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text(ru ? 'Отбросить' : 'Discard'));
        await tester.pumpAndSettle();
        expect(empty, findsOneWidget);
        expect(store.entries, isEmpty);
      });
    }
  }

  testWidgets(
    'sleep boundary error keeps values; zero and nullable scores persist',
    (tester) async {
      final store = FakeStore();
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      final formScroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Hours'),
        200,
        scrollable: formScroll,
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Hours'), '24');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minutes'),
        '1',
      );
      await tapNext(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('up to 24 hours total'), findsWidgets);
      expect(store.attempts, 0);
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Minutes'),
        -200,
        scrollable: formScroll,
      );
      final hours = find.widgetWithText(TextFormField, 'Hours');
      final minutes = find.widgetWithText(TextFormField, 'Minutes');
      expect(tester.widget<TextFormField>(hours).controller!.text, '24');
      expect(tester.widget<TextFormField>(minutes).controller!.text, '1');
      await tester.enterText(hours, '0');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minutes'),
        '0',
      );
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(store.entries.single.entry.sleepMinutes, 0);
      expect(store.entries.single.entry.ratings, isNot(contains('aggression')));
    },
  );
  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        '360dp $locale $brightness displays literal history and full detail',
        (tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.localesTestValue = [locale];
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
            tester.platformDispatcher.clearLocalesTestValue();
            tester.platformDispatcher.clearPlatformBrightnessTestValue();
          });
          final note = '<synthetic>${'x' * 5200}';
          final created = DateTime(2026, 11, 17, 14, 37);
          final store = FakeStore();
          store.entries.add(
            SavedEntry(
              id: 1,
              createdAt: created,
              entry: Entry(
                date: created,
                ratings: const {
                  'mood': 0,
                  'energy': 10,
                  'anxiety': 5,
                  'focus': 6,
                  'aggression': 8,
                },
                sleepMinutes: 437,
                eventMinuteOfDay: 14 * 60 + 37,
                note: note,
              ),
            ),
          );
          final semantics = tester.ensureSemantics();
          await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
          await tester.pumpAndSettle();
          expect(find.text(note), findsOneWidget);
          final ru = locale.languageCode == 'ru';
          final moodBadge = badge(ru ? 'Настроение' : 'Mood', '0');
          expect(moodBadge, findsOneWidget);
          expect(badge(ru ? 'Энергия' : 'Energy', '10'), findsOneWidget);
          expect(badge(ru ? 'Тревога' : 'Anxiety', '5'), findsOneWidget);
          expect(badge(ru ? 'Фокус' : 'Focus', '6'), findsOneWidget);
          expect(badge(ru ? 'Агрессия' : 'Aggression', '8'), findsOneWidget);
          expect(
            badge(ru ? 'Сон' : 'Sleep', ru ? '7 ч 17 мин' : '7 h 17 min'),
            findsOneWidget,
          );
          expect(
            tester
                .getTopLeft(
                  badge(ru ? 'Сон' : 'Sleep', ru ? '7 ч 17 мин' : '7 h 17 min'),
                )
                .dy,
            greaterThan(tester.getTopLeft(moodBadge).dy),
          );
          expect(
            tester
                .getSemantics(
                  badge(ru ? 'Сон' : 'Sleep', ru ? '7 ч 17 мин' : '7 h 17 min'),
                )
                .label,
            contains(ru ? 'Сон: 7 ч 17 мин' : 'Sleep: 7 h 17 min'),
          );
          expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
          final context = tester.element(find.text(note));
          final time = MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(created),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          );
          expect(find.text('Added'), findsNothing);
          expect(find.text(time), findsOneWidget);
          await tester.tap(find.text(time));
          await tester.pumpAndSettle();
          final duration = ru ? '7 ч 17 мин' : '7 h 17 min';
          expect(
            find.text('${ru ? 'Сон' : 'Sleep'}: $duration'),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('${ru ? 'Сон' : 'Sleep'}: $duration'),
            findsOneWidget,
          );
          expectNoHorizontalPageScroll(tester, find.byType(EntryDetail));
          final detailScroll = find
              .descendant(
                of: find.byType(EntryDetail),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            find.text(note),
            200,
            scrollable: detailScroll,
          );
          expect(find.text(note), findsOneWidget);
          expect(tester.takeException(), isNull);
          semantics.dispose();
        },
      );
    }
  }
  testWidgets(
    'history distinguishes zero optional values from omitted values',
    (tester) async {
      final date = DateTime(2026, 11, 17);
      final store = FakeStore();
      for (final (id, note, focus, aggression, sleep) in [
        (1, 'zero values', 0, 0, 0),
        (2, 'omitted values', null, null, null),
      ]) {
        store.entries.add(
          SavedEntry(
            id: id,
            createdAt: date,
            entry: Entry(
              date: date,
              ratings: {
                'mood': 1,
                'energy': 2,
                'anxiety': 3,
                'focus': ?focus,
                'aggression': ?aggression,
              },
              sleepMinutes: sleep,
              note: note,
            ),
          ),
        );
      }
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      Finder card(String note) => find
          .ancestor(of: find.text(note), matching: find.byType(InkWell))
          .first;
      for (final (label, value) in [
        ('Focus', '0'),
        ('Aggression', '0'),
        ('Sleep', '0 h 0 min'),
      ]) {
        expect(
          find.descendant(
            of: card('zero values'),
            matching: badge(label, value),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card('omitted values'),
            matching: find.textContaining(label),
          ),
          findsNothing,
        );
      }
      await tester.tap(find.text('zero values'));
      await tester.pumpAndSettle();
      expect(find.text('Sleep: 0 h 0 min'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('omitted values'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('omitted values'));
      await tester.pumpAndSettle();
      expect(find.text('Sleep: —'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'calendar stores the selected past day separately from creation time',
    (tester) async {
      final store = FakeStore();
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.calendar_today));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15').last);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      await tapNext(tester);
      await tester.pumpAndSettle();
      expect(find.text('Choose a time for a past date.'), findsOneWidget);
      expect(activitiesSave, findsNothing);
      expect(store.attempts, 0);
      await tester.ensureVisible(find.byKey(const ValueKey('event-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('event-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tapSave(tester);
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(
        store.entries.single.entry.date,
        DateTime(now.year, now.month - 1, 15),
      );
      expect(store.entries.single.entry.eventMinuteOfDay, isNotNull);
      expect(store.entries.single.createdAt!.toLocal().day, now.day);
    },
  );
  testWidgets(
    'unknown commit outcome keeps input, blocks retry and allows checking history',
    (tester) async {
      final store = FakeStore()..unknown = true;
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      final scroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        entryField('Note'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(entryField('Note'), 'preserved synthetic input');
      await tapNext(tester);
      await tester.pumpAndSettle();
      await tester.tap(activityButton(1));
      await tester.pumpAndSettle();
      await tapActivitySave(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not confirm'), findsOneWidget);
      expect(tester.widget<FilledButton>(activitiesSave).onPressed, isNull);
      expect(store.attempts, 1);
      await tester.tap(find.text('Check history'));
      await tester.pumpAndSettle();
      expect(find.text('Mood  0'), findsOneWidget);
      expect(find.text('New entry'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(activitiesSave, findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard this entry?'), findsNothing);
      expect(
        tester.widget<TextFormField>(entryField('Note')).controller!.text,
        'preserved synthetic input',
      );
      await tapNext(tester);
      await tester.pumpAndSettle();
      expectActivitySelection(tester, {1});
      expect(tester.widget<FilledButton>(activitiesSave).onPressed, isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(store.attempts, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Mood  0'), findsOneWidget);
      expect(store.entries, hasLength(1));
    },
  );

  Future<FakeStore> openSaved(WidgetTester tester, {bool form = true}) async {
    final store = FakeStore()
      ..entries.add(
        SavedEntry(
          id: 7,
          createdAt: DateTime.utc(2026, 11, 20, 9, 30),
          entry: Entry(
            date: DateTime(2026, 11, 20),
            ratings: const {
              'mood': 4,
              'energy': 6,
              'anxiety': 2,
              'focus': 5,
              'aggression': 0,
            },
            sleepMinutes: 437,
            note: 'synthetic note',
          ),
          activities: [FakeActivityCatalog.activities.first],
        ),
      );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mood  4'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryDetail), findsOneWidget);
    if (!form) return store;
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit entry'), findsOneWidget);
    return store;
  }

  testWidgets('historical missing scores and long sleep survive note edits', (
    tester,
  ) async {
    const raw = '2020-04-05 12:30 "un-zoned"';
    final store = FakeStore()
      ..entries.add(
        SavedEntry(
          id: 8,
          createdAt: null,
          historicalCreatedAt: raw,
          entry: Entry(
            date: DateTime(2020, 4, 5),
            ratings: const {'mood': 4},
            sleepMinutes: 1502,
            note: 'historical note',
          ),
        ),
      );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(find.textContaining(raw), findsNothing);
    expect(badge('Energy', '—'), findsOneWidget);
    expect(badge('Anxiety', '—'), findsOneWidget);
    expect(badge('Sleep', '25 h 2 min'), findsOneWidget);
    await tester.tap(find.text('historical note'));
    await tester.pumpAndSettle();
    // Строки сводки удлинили детали: метка «Added» ниже вьюпорта,
    // ленивый список строит её только при прокрутке.
    final detailScroll = find.descendant(
      of: find.byType(EntryDetail),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.textContaining(raw),
      200,
      scrollable: detailScroll,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining(raw), findsOneWidget);
    expect(find.text('Energy: —'), findsOneWidget);
    expect(find.text('Anxiety: —'), findsOneWidget);
    expect(find.text('Sleep: 25 h 2 min'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      entryField('Note'),
      200,
      scrollable: scroll,
    );
    await tester.enterText(entryField('Note'), 'changed historical note');
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(store.updated!.entry.ratings, isNot(contains('energy')));
    expect(store.updated!.entry.ratings, isNot(contains('anxiety')));
    expect(store.updated!.entry.sleepMinutes, 1502);
    expect(store.updated!.historicalCreatedAt, raw);
    expect(find.text('changed historical note'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final hours = find.widgetWithText(TextFormField, 'Hours');
    final minutes = find.widgetWithText(TextFormField, 'Minutes');
    await tester.scrollUntilVisible(hours, 200, scrollable: scroll);
    await tester.enterText(hours, '26');
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(find.textContaining('24'), findsWidgets);
    expect(store.updated!.entry.sleepMinutes, 1502);
    await tester.enterText(hours, '');
    await tester.enterText(minutes, '');
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(store.updated!.entry.sleepMinutes, isNull);
    expect(store.updated!.entry.ratings, isNot(contains('energy')));
  });

  testWidgets('edit saves only changed fields, keeping id and creation time', (
    tester,
  ) async {
    final store = await openSaved(tester);
    expect(
      tester
          .widget<TextFormField>(find.widgetWithText(TextFormField, 'Minutes'))
          .controller!
          .text,
      '17',
    );
    await tester.enterText(entryField('Mood (0–10)'), '9');
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    final saved = store.updated!;
    expect(saved.id, 7);
    expect(saved.createdAt, DateTime.utc(2026, 11, 20, 9, 30));
    expect(saved.activities.single.id, 1);
    expect(saved.entry.ratings['mood'], 9);
    expect(saved.entry.ratings['energy'], 6);
    expect(saved.entry.ratings['focus'], 5);
    expect(saved.entry.ratings['aggression'], 0);
    expect(saved.entry.sleepMinutes, 437);
    expect(saved.entry.note, 'synthetic note');
    expect(find.byType(EntryDetail), findsOneWidget);
    expect(find.text('Mood: 9'), findsOneWidget);
    expect(store.entries, hasLength(1));
  });

  testWidgets('clearing an optional field stores absence, not zero', (
    tester,
  ) async {
    final store = await openSaved(tester);
    final aggression = entryField('Aggression (0–10)');
    await tester.scrollUntilVisible(
      aggression,
      200,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(aggression, '');
    for (final label in ['Hours', 'Minutes']) {
      await tester.enterText(find.widgetWithText(TextFormField, label), '');
    }
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(store.updated!.entry.ratings, isNot(contains('aggression')));
    expect(store.updated!.entry.sleepMinutes, isNull);
    expect(find.text('Aggression: —'), findsOneWidget);
    expect(find.text('Sleep: —'), findsOneWidget);
  });

  testWidgets('returning from detail does not reload the history', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final store = await openSaved(tester, form: false);
    final readsBefore = store.pageReads;
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.pageReads, readsBefore);
    await tester.tap(find.text('Mood  4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(entryField('Mood (0–10)'), '7');
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(store.pageReads, greaterThan(readsBefore));
    semantics.dispose();
  });

  testWidgets('untouched edit form leaves without a discard prompt', (
    tester,
  ) async {
    final store = await openSaved(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard this entry?'), findsNothing);
    expect(store.updated, isNull);
    expect(find.byType(EntryDetail), findsOneWidget);
  });

  testWidgets('edit action is a labelled 48 dp target', (tester) async {
    final semantics = tester.ensureSemantics();
    await openSaved(tester, form: false);
    final edit = find.widgetWithText(TextButton, 'Edit');
    final size = tester.getSize(edit);
    expect(size.width, greaterThanOrEqualTo(48), reason: '$size');
    expect(size.height, greaterThanOrEqualTo(48), reason: '$size');
    final data = tester.getSemantics(edit);
    expect('${data.label} ${data.tooltip}', contains('Edit entry'));
    semantics.dispose();
  });

  testWidgets('failed edit keeps input, does not close and does not write', (
    tester,
  ) async {
    final store = await openSaved(tester);
    store.failUpdate = true;
    await tester.enterText(entryField('Mood (0–10)'), '8');
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(store.updated, isNull);
    expect(
      store.entries.single.entry.ratings['mood'],
      4,
      reason: 'failed update must not touch stored data',
    );
    expect(find.text('Edit entry'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(entryField('Mood (0–10)')).controller!.text,
      '8',
    );
    expect(
      find.text('Could not save. Your input is still here. Please try again.'),
      findsOneWidget,
    );
  });

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    testWidgets(
      'activity picker renders starter and user items ${locale.languageCode}',
      (tester) async {
        tallSurface(tester);
        tester.platformDispatcher.localesTestValue = [locale];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        final ru = locale.languageCode == 'ru';
        final store = FakeStore();
        await store.activityCatalog.createActivity(
          groupId: 2,
          name: 'Yoga',
          icon: const ActivityIcon(activityEmojiIconKind, '🧘'),
        );
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        await openEntryPicker(tester, ru: ru);
        expect(find.text(ru ? 'Активности' : 'Activities'), findsOneWidget);
        expect(find.text(ru ? 'Движение' : 'Movement'), findsOneWidget);
        expect(find.text(ru ? 'Общение' : 'Social'), findsOneWidget);
        expect(find.text(ru ? 'Прогулка' : 'Walk'), findsOneWidget);
        expect(find.text(ru ? 'Чтение' : 'Reading'), findsOneWidget);
        expect(find.text('Yoga'), findsOneWidget);
        expectNoHorizontalPageScroll(tester, find.byType(ActivityPicker));
      },
    );
  }

  testWidgets('catalog keeps the manual order of groups and activities', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeRepository();
    final catalog = store.activityCatalog;
    final alphaId = await catalog.createActivity(
      groupId: 1,
      name: 'Alpha',
      icon: const ActivityIcon(activityBuiltinIconKind, 'games'),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await openSettingsCatalog(tester);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Movement · 4'), findsOneWidget);

    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('catalog-activity-up-$alphaId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Walk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalog-activity-down-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('catalog-group-down-1')));
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('Social · 3')).dy,
      lessThan(tester.getTopLeft(find.text('Movement · 4')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Workout')).dy,
      lessThan(tester.getTopLeft(find.text('Walk')).dy),
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activities'));
    await tester.pumpAndSettle();
    final snapshot = await catalog.readCatalog();
    expect(snapshot.groups.map((group) => group.id), [2, 1, 3, 4]);
    final movement = snapshot.activities
        .where((activity) => activity.groupId == 1)
        .toList();
    expect(movement.map((activity) => activity.id), [2, 1, alphaId, 3]);
    expect(movement.map((activity) => activity.position), [0, 1, 2, 3]);
  });

  testWidgets('wizard stores compound emoji and builtin icons across reopen', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeRepository();
    final catalog = store.activityCatalog;
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await openSettingsCatalog(tester);

    await tester.tap(catalogNewActivity);
    await tester.pumpAndSettle();
    await fillWizard(
      tester,
      name: 'Coding',
      newGroupName: 'Dev',
      emoji: '👩🏽‍💻',
    );
    await tester.tap(editorSave);
    await tester.pumpAndSettle();

    var snapshot = await catalog.readCatalog();
    final created = snapshot.activities.singleWhere(
      (activity) => activity.name == 'Coding',
    );
    expect(created.icon.kind, activityEmojiIconKind);
    expect(created.icon.value, '👩🏽‍💻');
    final dev = snapshot.groups.singleWhere((group) => group.name == 'Dev');
    expect(created.groupId, dev.id);

    await tester.tap(find.text('Coding'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Rename'));
    await tester.pumpAndSettle();
    expect(find.text('Edit activity'), findsOneWidget);

    await tester.tap(editorNext);
    await tester.pumpAndSettle();
    await tester.tap(editorNext);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(editorEmojiField).controller!.text,
      '👩🏽‍💻',
    );
    await tester.tap(editorBuiltinIcon('games'));
    await tester.pumpAndSettle();
    await tester.tap(editorSave);
    await tester.pumpAndSettle();

    snapshot = await catalog.readCatalog();
    final updated = snapshot.activities.singleWhere(
      (activity) => activity.name == 'Coding',
    );
    expect(updated.icon.kind, activityBuiltinIconKind);
    expect(updated.icon.value, 'games');
    expect(catalog.updatedActivityIds, [created.id]);
  });

  testWidgets(
    'wizard rejects duplicate names, duplicate groups and invalid emoji',
    (tester) async {
      tallSurface(tester);
      final store = FakeRepository();
      final catalog = store.activityCatalog;
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await openSettingsCatalog(tester);

      await tester.tap(catalogNewActivity);
      await tester.pumpAndSettle();
      await tester.enterText(editorNameField, 'WALK');
      await tester.tap(editorNext);
      await tester.pumpAndSettle();
      expect(
        find.text('This activity already exists (possibly in the archive).'),
        findsOneWidget,
      );
      expect(editorNameField, findsOneWidget);

      await tester.enterText(editorNameField, 'UniQuE');
      await tester.tap(editorNext);
      await tester.pumpAndSettle();

      await tester.tap(newGroupTile);
      await tester.pumpAndSettle();
      await tester.tap(groupSaveButton);
      await tester.pumpAndSettle();
      expect(find.text('Enter a name for the new group.'), findsOneWidget);
      await tester.enterText(groupNameField, 'REST');
      await tester.tap(groupSaveButton);
      await tester.pumpAndSettle();
      expect(
        find.text('This group already exists — choose it from the list.'),
        findsOneWidget,
      );
      await tester.enterText(groupNameField, 'Extra');
      await tester.tap(groupSaveButton);
      await tester.pumpAndSettle();
      expect(find.text('Extra'), findsOneWidget);

      await tester.tap(editorNext);
      await tester.pumpAndSettle();
      await tester.enterText(editorEmojiField, 'not an emoji');
      await tester.pump();
      expect(
        find.text(
          'An emoji is required here — paste one from the keyboard or clear '
          'the field.',
        ),
        findsOneWidget,
      );
      await tester.tap(editorSave);
      await tester.pumpAndSettle();
      expect(editorEmojiField, findsOneWidget);
      await tester.enterText(editorEmojiField, '');
      await tester.pump();
      await tester.tap(editorBuiltinIcon('movie'));
      await tester.pumpAndSettle();
      await tester.tap(editorSave);
      await tester.pumpAndSettle();

      final snapshot = await catalog.readCatalog();
      final activity = snapshot.activities.singleWhere(
        (activity) => activity.name == 'UniQuE',
      );
      expect(activity.icon.kind, activityBuiltinIconKind);
      expect(activity.icon.value, 'movie');
      final extra = snapshot.groups.singleWhere(
        (group) => group.name == 'Extra',
      );
      expect(activity.groupId, extra.id);
      expect(snapshot.activities, hasLength(13));
      expect(snapshot.groups, hasLength(5));
    },
  );

  testWidgets('per-group add opens the wizard with that group preselected', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeRepository();
    final catalog = store.activityCatalog;
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await openSettingsCatalog(tester);

    await tester.tap(find.byKey(const ValueKey('catalog-group-add-2')));
    await tester.pumpAndSettle();
    await tester.enterText(editorNameField, 'Pair');
    await tester.tap(editorNext);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<RadioGroup<String>>(
            find
                .ancestor(
                  of: editorGroupTile(2),
                  matching: find.byWidgetPredicate(
                    (widget) => widget is RadioGroup<String>,
                  ),
                )
                .first,
          )
          .groupValue,
      'g2',
    );
    await tester.tap(editorNext);
    await tester.pumpAndSettle();
    await tester.tap(editorBuiltinIcon('bike'));
    await tester.pumpAndSettle();
    await tester.tap(editorSave);
    await tester.pumpAndSettle();

    final snapshot = await catalog.readCatalog();
    final pair = snapshot.activities.singleWhere(
      (activity) => activity.name == 'Pair',
    );
    expect(pair.groupId, 2);
    expect(snapshot.groups, hasLength(4));
  });

  testWidgets('picker add selects the new activity and clears a hiding query', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await openEntryPicker(tester);

    final search = find.byKey(const ValueKey('activities-search'));
    await tester.enterText(search, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No matching activities.'), findsOneWidget);

    await tester.tap(activityAdd);
    await tester.pumpAndSettle();
    await fillWizard(tester, name: 'Stretch', groupId: 4, builtinKey: 'games');
    await tester.tap(editorSave);
    await tester.pumpAndSettle();
    expect(find.text('Activity added to your selection.'), findsOneWidget);
    expect(tester.widget<TextField>(search).controller!.text, '');

    final snapshot = await store.activityCatalog.readCatalog();
    final stretch = snapshot.activities.singleWhere(
      (activity) => activity.name == 'Stretch',
    );
    expectActivitySelection(tester, {stretch.id});
    expect(activityButton(stretch.id), findsOneWidget);
    expect(find.text('Stretch'), findsOneWidget);
  });

  testWidgets(
    'discarding the entry keeps catalog items created from the picker',
    (tester) async {
      tallSurface(tester);
      final store = FakeStore();
      final catalog = store.activityCatalog;
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await openEntryPicker(tester);

      await tester.tap(activityAdd);
      await tester.pumpAndSettle();
      await fillWizard(
        tester,
        name: 'Guitar',
        newGroupName: 'Hobby',
        builtinKey: 'movie',
      );
      await tester.tap(editorSave);
      await tester.pumpAndSettle();

      final snapshot = await catalog.readCatalog();
      final hobby = snapshot.groups.singleWhere(
        (group) => group.name == 'Hobby',
      );
      final guitar = snapshot.activities.singleWhere(
        (activity) => activity.name == 'Guitar',
      );
      expect(guitar.groupId, hobby.id);
      expectActivitySelection(tester, {guitar.id});

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard this entry?'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard this entry?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(store.attempts, 0);
      expect(store.entries, isEmpty);
      expect(find.text('No entries yet.'), findsOneWidget);

      final after = await catalog.readCatalog();
      expect(after.groups.map((group) => group.id), contains(hobby.id));
      expect(
        after.activities.map((activity) => activity.id),
        contains(guitar.id),
      );
    },
  );

  testWidgets('catalog archive and restore roundtrip keeps the activity', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeRepository();
    final catalog = store.activityCatalog;
    final swimId = await catalog.createActivity(
      groupId: 1,
      name: 'Swim',
      icon: const ActivityIcon(activityBuiltinIconKind, 'games'),
    );
    await store.create(
      Entry(
        date: DateUtils.dateOnly(DateTime.now()),
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      ),
      activityIds: {swimId},
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await openSettingsCatalog(tester);
    expect(find.text('Used'), findsOneWidget);

    await tester.tap(find.text('Swim'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Archive'));
    await tester.pumpAndSettle();
    expect(find.text('Archive "Swim"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
    await tester.pumpAndSettle();
    expect(find.text('Swim'), findsNothing);
    expect(find.text('Archive (1)'), findsOneWidget);

    await tester.tap(find.text('Archive (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Swim'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('catalog-restore-$swimId')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Active'));
    await tester.pumpAndSettle();
    expect(find.text('Swim'), findsOneWidget);

    final snapshot = await catalog.readCatalog();
    final swim = snapshot.activities.singleWhere(
      (activity) => activity.id == swimId,
    );
    expect(swim.archived, isFalse);
    expect(swim.name, 'Swim');
    expect(catalog.deletedActivityIds, isEmpty);
  });

  testWidgets(
    'used delete is blocked with an info dialog and unused delete removes',
    (tester) async {
      tallSurface(tester);
      final store = FakeRepository();
      final catalog = store.activityCatalog;
      final swimId = await catalog.createActivity(
        groupId: 1,
        name: 'Swim',
        icon: const ActivityIcon(activityBuiltinIconKind, 'games'),
      );
      final chessId = await catalog.createActivity(
        groupId: 2,
        name: 'Chess',
        icon: const ActivityIcon(activityBuiltinIconKind, 'movie'),
      );
      await store.create(
        Entry(
          date: DateUtils.dateOnly(DateTime.now()),
          ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
        ),
        activityIds: {swimId},
      );
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await openSettingsCatalog(tester);

      await tester.tap(find.text('Swim'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Cannot delete "Swim"'), findsOneWidget);
      expect(
        find.text(
          'This activity is used in diary entries, including entries in the '
          'trash until they are purged. Deleting it would break those '
          'entries, so only archiving is available.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      var snapshot = await catalog.readCatalog();
      expect(
        snapshot.activities.map((activity) => activity.id),
        contains(swimId),
      );
      expect(catalog.deletedActivityIds, isEmpty);

      await tester.tap(find.text('Chess'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete "Chess"?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      snapshot = await catalog.readCatalog();
      expect(
        snapshot.activities.map((activity) => activity.id),
        isNot(contains(chessId)),
      );
      expect(catalog.deletedActivityIds, [chessId]);
    },
  );

  testWidgets('group delete is blocked with items and allowed when empty', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeRepository();
    final catalog = store.activityCatalog;
    await catalog.setArchived(3, archived: true);
    final emptyId = await catalog.createGroup('Empty');
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await openSettingsCatalog(tester);

    await tester.tap(find.byKey(const ValueKey('catalog-group-delete-1')));
    await tester.pumpAndSettle();
    expect(find.text('Group "Movement" is not empty'), findsOneWidget);
    expect(
      find.text(
        'Active activities: 2, archived: 1. Move the active ones to another '
        'group and restore the archived ones first.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    var snapshot = await catalog.readCatalog();
    expect(snapshot.groups.map((group) => group.id), contains(1));
    expect(catalog.deletedGroupIds, isEmpty);

    final deleteEmpty = find.byKey(ValueKey('catalog-group-delete-$emptyId'));
    await tester.ensureVisible(deleteEmpty);
    await tester.pump();
    await tester.tap(deleteEmpty);
    await tester.pumpAndSettle();
    expect(find.text('Delete group "Empty"?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    snapshot = await catalog.readCatalog();
    expect(snapshot.groups.map((group) => group.id), isNot(contains(emptyId)));
    expect(catalog.deletedGroupIds, [emptyId]);
  });

  testWidgets(
    'settings activities opens the catalog without touching the dirty draft',
    (tester) async {
      tallSurface(tester);
      tester.platformDispatcher.localesTestValue = const [Locale('ru')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final store = FakeRepository();
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Новая запись'));
      await tester.pumpAndSettle();
      final note = entryField('Заметка');
      await tester.scrollUntilVisible(
        note,
        200,
        scrollable: find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.enterText(note, 'synthetic ru draft note');
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      final reads = store.pageReads;

      await tester.tap(find.byTooltip('Настройки'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Активности'));
      await tester.pumpAndSettle();
      expect(find.text('Управление активностями'), findsOneWidget);

      final ruBack = find.byTooltip('Назад');
      await tester.tap(ruBack);
      await tester.pumpAndSettle();
      await tester.tap(ruBack);
      await tester.pumpAndSettle();
      expect(find.text('synthetic ru draft note'), findsOneWidget);
      expect(store.attempts, 0);
      expect(store.pageReads, reads);
    },
  );

  testWidgets(
    'editing an activity persists rename icon and move and reloads history',
    (tester) async {
      tallSurface(tester);
      final store = FakeRepository();
      final catalog = store.activityCatalog;
      final jogId = await catalog.createActivity(
        groupId: 1,
        name: 'Jog',
        icon: const ActivityIcon(activityBuiltinIconKind, 'work'),
      );
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await openSettingsCatalog(tester);
      final reads = store.pageReads;

      await tester.tap(find.text('Jog'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Rename'));
      await tester.pumpAndSettle();
      expect(find.text('Edit activity'), findsOneWidget);
      expect(tester.widget<TextField>(editorNameField).controller!.text, 'Jog');
      await tester.enterText(editorNameField, 'Trail');
      await tester.tap(editorNext);
      await tester.pumpAndSettle();
      await tester.tap(editorGroupTile(2));
      await tester.pumpAndSettle();
      await tester.tap(editorNext);
      await tester.pumpAndSettle();
      await tester.tap(editorBuiltinIcon('bike'));
      await tester.pumpAndSettle();
      await tester.tap(editorSave);
      await tester.pumpAndSettle();

      final snapshot = await catalog.readCatalog();
      final trail = snapshot.activities.singleWhere(
        (activity) => activity.id == jogId,
      );
      expect(trail.name, 'Trail');
      expect(trail.groupId, 2);
      expect(trail.icon.kind, activityBuiltinIconKind);
      expect(trail.icon.value, 'bike');
      expect(catalog.updatedActivityIds, [jogId]);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(store.pageReads, greaterThan(reads));
      expect(find.text('Activities'), findsOneWidget);
    },
  );

  Activity syntheticActivity(int id, String name) => Activity(
    id: id,
    groupId: 1,
    name: name,
    nameKey: null,
    icon: const ActivityIcon(activityBuiltinIconKind, 'walk'),
    position: id - 1,
    archived: false,
  );

  SavedEntry syntheticActivityEntry({
    required int id,
    required String note,
    required List<Activity> activities,
  }) => SavedEntry(
    id: id,
    createdAt: DateTime.utc(2026, 11, 20, 9, 30),
    entry: Entry(
      date: DateTime(2026, 11, 20),
      ratings: const {
        'mood': 4,
        'energy': 6,
        'anxiety': 2,
        'focus': 5,
        'aggression': 0,
      },
      sleepMinutes: 437,
      note: note,
    ),
    activities: activities,
  );

  Finder activityRowFinder() => find.byWidgetPredicate(
    (widget) => widget.runtimeType.toString() == '_ActivityChipsRow',
  );

  testWidgets('entry activities: 320dp feed shows one accurate +N row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const names = [
      'Alphawalk',
      'Betagym',
      'Gammabike',
      'Deltawalk',
      'Epsilontrek',
      'Zetasteps',
    ];
    final store = FakeStore()
      ..entries.add(
        syntheticActivityEntry(
          id: 1,
          note: 'synthetic narrow feed note',
          activities: [
            for (var index = 0; index < names.length; index++)
              syntheticActivity(index + 1, names[index]),
          ],
        ),
      );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();

    expect(activityRowFinder(), findsOneWidget);
    final overflow = find.byKey(const ValueKey('feed-activities-overflow'));
    expect(overflow, findsOneWidget);
    expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));

    final visibleNames = [
      for (final name in names)
        if (find.text(name).evaluate().isNotEmpty) name,
    ];
    expect(visibleNames, isNotEmpty);
    final hidden = names.length - visibleNames.length;
    expect(hidden, greaterThan(0));
    final overflowLabel = tester
        .widget<Text>(
          find.descendant(of: overflow, matching: find.byType(Text)),
        )
        .data;
    final overflowCount = int.parse(overflowLabel!.substring(1));
    expect(overflowLabel, '+$overflowCount');
    expect(overflowCount, hidden);
    expect(visibleNames.length + overflowCount, names.length);
    for (final name in names) {
      expect(
        find.text(name),
        visibleNames.contains(name) ? findsOneWidget : findsNothing,
        reason: name,
      );
    }

    final rowTop = tester.getTopLeft(find.text(visibleNames.first)).dy;
    for (final name in visibleNames) {
      expect(tester.getTopLeft(find.text(name)).dy, closeTo(rowTop, 0.5));
      expect(tester.getTopRight(find.text(name)).dx, lessThanOrEqualTo(320));
    }
    expect(
      tester
          .getTopLeft(
            find.descendant(of: overflow, matching: find.byType(Text)),
          )
          .dy,
      closeTo(rowTop, 0.5),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('entry activities: feed card without activities has no row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = FakeStore()
      ..entries.add(
        syntheticActivityEntry(
          id: 1,
          note: 'synthetic empty activities note',
          activities: const [],
        ),
      );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();

    expect(find.text('synthetic empty activities note'), findsOneWidget);
    expect(activityRowFinder(), findsNothing);
    expect(
      find.byKey(const ValueKey('feed-activities-overflow')),
      findsNothing,
    );
    expect(find.text('Walk'), findsNothing);
    expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
  });

  testWidgets(
    'entry activities: detail lists the full set with archived marker and hint',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FakeStore();
      final catalog = store.activityCatalog;
      await catalog.setArchived(2, archived: true);
      final activities = {
        for (final activity in catalog.currentActivities) activity.id: activity,
      };
      store.entries.add(
        syntheticActivityEntry(
          id: 7,
          note: 'synthetic detail activities note',
          activities: [
            for (final id in [1, 2, 3, 4, 5, 6]) activities[id]!,
          ],
        ),
      );
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('synthetic detail activities note'));
      await tester.pumpAndSettle();

      expect(find.byType(EntryDetail), findsOneWidget);
      expect(find.text('Activities (6)'), findsOneWidget);
      for (final name in [
        'Walk',
        'Workout',
        'Cycling',
        'Family',
        'Friends',
        'Meetup',
      ]) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(find.text('Archived'), findsOneWidget);
      for (final icon in [
        Icons.directions_walk_outlined,
        Icons.fitness_center_outlined,
        Icons.directions_bike_outlined,
        Icons.family_restroom_outlined,
        Icons.people_outline,
        Icons.handshake_outlined,
      ]) {
        expect(
          find.descendant(
            of: find.byType(EntryDetail),
            matching: find.byIcon(icon),
          ),
          findsOneWidget,
          reason: '$icon',
        );
      }
      expect(
        find.text(
          'Archived activities stay in this entry. '
          'You can keep or remove them when editing.',
        ),
        findsOneWidget,
      );
      for (final name in [
        'Walk',
        'Workout',
        'Cycling',
        'Family',
        'Friends',
        'Meetup',
      ]) {
        expect(
          tester.getTopRight(find.text(name)).dx,
          lessThanOrEqualTo(320),
          reason: name,
        );
      }
      expectNoHorizontalPageScroll(tester, find.byType(EntryDetail));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('entry activities: editor changes links without score fields', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeStore();
    final activities = {
      for (final activity in store.activityCatalog.currentActivities)
        activity.id: activity,
    };
    store.entries.add(
      syntheticActivityEntry(
        id: 7,
        note: 'synthetic editor note',
        activities: [activities[1]!, activities[2]!],
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('synthetic editor note'));
    await tester.pumpAndSettle();

    final editActivities = find.byKey(const ValueKey('entry-edit-activities'));
    expect(editActivities, findsOneWidget);
    final editSize = tester.getSize(editActivities);
    expect(editSize.width, greaterThanOrEqualTo(48));
    expect(editSize.height, greaterThanOrEqualTo(48));
    await tester.ensureVisible(editActivities);
    await tester.pumpAndSettle();
    await tester.tap(editActivities);
    await tester.pumpAndSettle();

    expect(find.byType(ActivityPicker), findsOneWidget);
    final pickerScope = find.byType(ActivityPicker);
    expect(
      find.descendant(of: pickerScope, matching: find.byType(Form)),
      findsNothing,
    );
    expect(
      find.descendant(of: pickerScope, matching: find.byType(TextFormField)),
      findsNothing,
    );
    expect(
      find.descendant(of: pickerScope, matching: find.byType(Slider)),
      findsNothing,
    );
    expect(find.text('Mood (0–10)'), findsNothing);
    expect(
      find.descendant(of: pickerScope, matching: find.byType(FilledButton)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: pickerScope, matching: find.text('Save')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: pickerScope, matching: find.text('Save changes')),
      findsNothing,
    );
    expectActivitySelection(tester, {1, 2});

    await tester.tap(activityButton(2));
    await tester.pumpAndSettle();
    expectActivitySelection(tester, {1});
    await tester.ensureVisible(activityButton(4));
    await tester.pumpAndSettle();
    await tester.tap(activityButton(4));
    await tester.pumpAndSettle();
    expectActivitySelection(tester, {1, 4});

    await tester.tap(activitiesSave);
    await tester.pumpAndSettle();

    expect(store.replaceEntryIds, [7]);
    expect(store.replacedActivityIds, hasLength(1));
    expect(store.replacedActivityIds.single, unorderedEquals(<int>{1, 4}));
    final saved = store.entries.single;
    expect(saved.activities.map((activity) => activity.id), [1, 4]);
    expect(saved.entry.note, 'synthetic editor note');
    expect(saved.entry.ratings, {
      'mood': 4,
      'energy': 6,
      'anxiety': 2,
      'focus': 5,
      'aggression': 0,
    });
    expect(saved.entry.sleepMinutes, 437);
    expect(saved.createdAt, DateTime.utc(2026, 11, 20, 9, 30));

    expect(find.byType(ActivityPicker), findsNothing);
    expect(find.byType(EntryDetail), findsOneWidget);
    expect(find.text('Activities (2)'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Family'), findsOneWidget);
    expect(find.text('Workout'), findsNothing);
    expect(find.text('Archived'), findsNothing);
    expect(
      find.text(
        'Archived activities stay in this entry. '
        'You can keep or remove them when editing.',
      ),
      findsNothing,
    );
  });

  testWidgets('entry activities: cancel keeps the stored links', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeStore();
    final activities = {
      for (final activity in store.activityCatalog.currentActivities)
        activity.id: activity,
    };
    store.entries.add(
      syntheticActivityEntry(
        id: 7,
        note: 'synthetic cancel note',
        activities: [activities[1]!, activities[2]!],
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('synthetic cancel note'));
    await tester.pumpAndSettle();

    final editActivities = find.byKey(const ValueKey('entry-edit-activities'));
    await tester.ensureVisible(editActivities);
    await tester.pumpAndSettle();
    await tester.tap(editActivities);
    await tester.pumpAndSettle();
    expect(find.byType(ActivityPicker), findsOneWidget);

    await tester.tap(activityButton(2));
    await tester.pumpAndSettle();
    await tester.ensureVisible(activityButton(4));
    await tester.pumpAndSettle();
    await tester.tap(activityButton(4));
    await tester.pumpAndSettle();
    expectActivitySelection(tester, {1, 4});

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(ActivityPicker), findsNothing);
    expect(find.byType(EntryDetail), findsOneWidget);
    expect(store.replaceEntryIds, isEmpty);
    expect(store.entries.single.activities.map((activity) => activity.id), [
      1,
      2,
    ]);
    expect(find.text('Activities (2)'), findsOneWidget);
    expect(find.text('Workout'), findsOneWidget);
    expect(find.text('Family'), findsNothing);
  });

  testWidgets(
    'entry activities: archived link stays selected then cannot be re-added',
    (tester) async {
      tallSurface(tester);
      final store = FakeStore();
      final catalog = store.activityCatalog;
      await catalog.setArchived(2, archived: true);
      final activities = {
        for (final activity in catalog.currentActivities) activity.id: activity,
      };
      store.entries.add(
        syntheticActivityEntry(
          id: 7,
          note: 'synthetic archived note',
          activities: [activities[1]!, activities[2]!],
        ),
      );
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('synthetic archived note'));
      await tester.pumpAndSettle();

      final hint = find.text(
        'Archived activities stay in this entry. '
        'You can keep or remove them when editing.',
      );
      expect(find.text('Activities (2)'), findsOneWidget);
      expect(find.text('Archived'), findsOneWidget);
      expect(hint, findsOneWidget);

      Future<void> openEditor() async {
        final editActivities = find.byKey(
          const ValueKey('entry-edit-activities'),
        );
        await tester.ensureVisible(editActivities);
        await tester.pumpAndSettle();
        await tester.tap(editActivities);
        await tester.pumpAndSettle();
      }

      await openEditor();
      expectActivitySelection(tester, {1, 2});
      final picker = tester.widget<ActivityPicker>(find.byType(ActivityPicker));
      expect(picker.retainedArchivedIds, unorderedEquals(<int>{2}));
      expect(activityButton(2), findsOneWidget);
      expect(
        find.descendant(of: activityButton(2), matching: find.text('Archived')),
        findsOneWidget,
      );

      await tester.tap(activityButton(2));
      await tester.pumpAndSettle();
      expectActivitySelection(tester, {1});
      expect(activityButton(2), findsNothing);

      await tester.tap(activitiesSave);
      await tester.pumpAndSettle();

      expect(store.replacedActivityIds, hasLength(1));
      expect(store.replacedActivityIds.single, unorderedEquals(<int>{1}));
      expect(store.entries.single.activities.map((activity) => activity.id), [
        1,
      ]);
      expect(find.text('Activities (1)'), findsOneWidget);
      expect(find.text('Workout'), findsNothing);
      expect(find.text('Archived'), findsNothing);
      expect(hint, findsNothing);

      await openEditor();
      expect(activityButton(2), findsNothing);
      expect(activityButton(1), findsOneWidget);
      final reopened = tester.widget<ActivityPicker>(
        find.byType(ActivityPicker),
      );
      expect(reopened.retainedArchivedIds, isEmpty);
      expect(reopened.selection, unorderedEquals(<int>{1}));
      expect(
        catalog.currentActivities.where((activity) => activity.id == 2),
        hasLength(1),
        reason: 'archived catalog item remains stored',
      );
    },
  );

  testWidgets('entry activities: editing the entry form keeps links', (
    tester,
  ) async {
    tallSurface(tester);
    final store = FakeStore();
    final activities = {
      for (final activity in store.activityCatalog.currentActivities)
        activity.id: activity,
    };
    store.entries.add(
      syntheticActivityEntry(
        id: 7,
        note: 'synthetic form note',
        activities: [activities[1]!, activities[2]!],
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('synthetic form note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      entryField('Note'),
      200,
      scrollable: scroll,
    );
    await tester.enterText(entryField('Note'), 'synthetic form note updated');
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();

    expect(store.replaceEntryIds, isEmpty);
    expect(store.updated, isNotNull);
    expect(store.updated!.entry.note, 'synthetic form note updated');
    expect(store.updated!.activities.map((activity) => activity.id), [1, 2]);
    expect(find.text('synthetic form note updated'), findsOneWidget);
    expect(find.text('Activities (2)'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Workout'), findsOneWidget);
  });

  testWidgets('entry activities: ru feed renders the few +N plural', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = const [Locale('ru')];
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearLocalesTestValue();
    });
    final names = [
      for (var index = 0; index < 4; index++)
        'Ru synthetic activity ${'x' * 80} $index',
    ];
    final store = FakeStore()
      ..entries.add(
        syntheticActivityEntry(
          id: 1,
          note: 'synthetic ru few note',
          activities: [
            for (var index = 0; index < names.length; index++)
              syntheticActivity(index + 1, names[index]),
          ],
        ),
      );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();

    expect(find.text('Дневник'), findsWidgets);
    final overflow = find.byKey(const ValueKey('feed-activities-overflow'));
    expect(overflow, findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.descendant(of: overflow, matching: find.byType(Text)),
          )
          .data,
      '+4',
      reason: 'all four chips are too wide: ru few',
    );
    for (final name in names) {
      expect(find.text(name), findsNothing, reason: name);
    }
    expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
  });

  testWidgets('entry activities: ru feed renders the many +N plural', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = const [Locale('ru')];
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearLocalesTestValue();
    });
    final names = [
      for (var index = 0; index < 5; index++)
        'Ru synthetic activity ${'x' * 80} $index',
    ];
    final store = FakeStore()
      ..entries.add(
        syntheticActivityEntry(
          id: 1,
          note: 'synthetic ru many note',
          activities: [
            for (var index = 0; index < names.length; index++)
              syntheticActivity(index + 1, names[index]),
          ],
        ),
      );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();

    expect(find.text('Дневник'), findsWidgets);
    final overflow = find.byKey(const ValueKey('feed-activities-overflow'));
    expect(overflow, findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.descendant(of: overflow, matching: find.byType(Text)),
          )
          .data,
      '+5',
      reason: 'all five chips are too wide: ru many',
    );
    for (final name in names) {
      expect(find.text(name), findsNothing, reason: name);
    }
    expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
  });

  testWidgets(
    'entry activities: dark feed with large text keeps one accurate +N row',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      const names = [
        'Darkwalk',
        'Darkgym',
        'Darkbike',
        'Darkread',
        'Darkmovie',
        'Darkgames',
      ];
      final store = FakeStore()
        ..entries.add(
          syntheticActivityEntry(
            id: 1,
            note: 'synthetic dark large text note',
            activities: [
              for (var index = 0; index < names.length; index++)
                syntheticActivity(index + 1, names[index]),
            ],
          ),
        );
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();

      expect(activityRowFinder(), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(HistoryScreen))).brightness,
        Brightness.dark,
      );
      final overflow = find.byKey(const ValueKey('feed-activities-overflow'));
      expect(overflow, findsOneWidget);
      expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
      final visibleNames = [
        for (final name in names)
          if (find.text(name).evaluate().isNotEmpty) name,
      ];
      final hidden = names.length - visibleNames.length;
      expect(hidden, greaterThan(0));
      final overflowLabel = tester
          .widget<Text>(
            find.descendant(of: overflow, matching: find.byType(Text)),
          )
          .data;
      expect(overflowLabel, '+$hidden');
      expect(visibleNames.length + hidden, names.length);
      final rowTop = tester.getTopLeft(find.text(visibleNames.first)).dy;
      for (final name in visibleNames) {
        expect(tester.getTopLeft(find.text(name)).dy, closeTo(rowTop, 0.5));
      }
      expect(tester.takeException(), isNull);
    },
  );
}
