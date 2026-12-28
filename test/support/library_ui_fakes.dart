import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/insights/insights_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';

AppLocalizations localeFor(Locale locale) => lookupAppLocalizations(locale);

Future<void> pumpInsightsScreen(
  WidgetTester tester,
  FakeInsightStore store,
  FakeEntryStore entries, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  VoidCallback? onOpenMatches,
  void Function(SavedEntry)? openEntry,
  ValueListenable<int>? entryChanges,
  VoidCallback? onChanged,
  Size size = const Size(420, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(brightness: brightness, useMaterial3: true),
      home: InsightsScreen(
        store: store,
        entries: entries,
        openEntry: openEntry ?? (_) {},
        entryChanges: entryChanges,
        onChanged: onChanged,
        onOpenMatches: onOpenMatches,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapInsightKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

const _unset = Object();

SavedInsight copyInsight(
  SavedInsight source, {
  Object? text = _unset,
  List<InsightCondition>? conditions,
  Object? entryId = _unset,
  DateTime? updatedAt,
  Object? trashedAt = _unset,
  List<InsightHelpedEvent>? helpedEvents,
}) {
  return SavedInsight(
    id: source.id,
    text: identical(text, _unset) ? source.text : text as String?,
    conditions: conditions ?? source.conditions,
    entryId: identical(entryId, _unset) ? source.entryId : entryId as int?,
    createdAt: source.createdAt,
    updatedAt: updatedAt ?? source.updatedAt,
    trashedAt: identical(trashedAt, _unset)
        ? source.trashedAt
        : trashedAt as DateTime?,
    helpedEvents: helpedEvents ?? source.helpedEvents,
    context: source.context,
    category: source.category,
    advice: source.advice,
    identity: source.identity,
    stateLabel: source.stateLabel,
    periodLabel: source.periodLabel,
  );
}

SavedInsight syntheticInsight({
  int id = 1,
  String? text = 'Synthetic thought',
  List<InsightCondition> conditions = const [],
  int? entryId,
  DateTime? createdAt,
  DateTime? updatedAt,
  DateTime? trashedAt,
  List<InsightHelpedEvent> helpedEvents = const [],
  String? context,
  InsightCategory? category,
  List<String> advice = const [],
  String? identity,
  StateLabel? stateLabel,
  StateLabel? periodLabel,
}) {
  final created = createdAt ?? DateTime.utc(2025, 1, 1, 9);
  return SavedInsight(
    id: id,
    text: text,
    conditions: List.unmodifiable(conditions),
    entryId: entryId,
    createdAt: created,
    updatedAt: updatedAt ?? created,
    trashedAt: trashedAt,
    helpedEvents: List.unmodifiable(helpedEvents),
    context: context,
    category: category,
    advice: List.unmodifiable(advice),
    identity: identity,
    stateLabel: stateLabel,
    periodLabel: periodLabel,
  );
}

class FakeInsightStore implements InsightStore {
  final List<SavedInsight> items = [];
  int nextHelpedId = 1;
  DateTime now = DateTime.utc(2025, 1, 1, 10);

  bool failRead = false;
  bool failCreate = false;
  bool failUpdate = false;
  bool failConditions = false;
  bool failLink = false;
  bool failTrash = false;
  bool failRestore = false;
  bool failHelpedAdd = false;
  bool failHelpedRemove = false;

  int createCalls = 0;
  int updateCalls = 0;
  int conditionsCalls = 0;
  int helpedAddCalls = 0;
  int helpedRemoveCalls = 0;

  Completer<void>? createGate;
  Completer<void>? helpedAddGate;

  final Set<String> knownScales = {
    'mood',
    'energy',
    'anxiety',
    'focus',
    'aggression',
    'custom',
  };

  int get _nextId =>
      items.fold(0, (max, item) => item.id > max ? item.id : max) + 1;

  void _validateConditions(List<InsightCondition> conditions) {
    final seen = <String>{};
    for (final condition in conditions) {
      if (condition.from < 0 ||
          condition.from > 10 ||
          condition.to < 0 ||
          condition.to > 10 ||
          condition.from > condition.to) {
        throw ArgumentError.value(condition, 'condition', 'invalid range');
      }
      if (!knownScales.contains(condition.scaleId)) {
        throw ArgumentError.value(condition.scaleId, 'scaleId');
      }
      if (!seen.add(condition.scaleId)) {
        throw ArgumentError.value(condition.scaleId, 'scaleId', 'duplicate');
      }
    }
  }

  int _activeIndex(int id) {
    final index = items.indexWhere(
      (item) => item.id == id && item.trashedAt == null,
    );
    if (index < 0) throw StateError('Insight $id is not active');
    return index;
  }

  int _trashedIndex(int id) {
    final index = items.indexWhere(
      (item) => item.id == id && item.trashedAt != null,
    );
    if (index < 0) throw StateError('Insight $id is not trashed');
    return index;
  }

  @override
  Future<List<SavedInsight>> readInsights({bool trashed = false}) async {
    if (failRead) throw StateError('read insights');
    final result = items
        .where(
          (item) => trashed ? item.trashedAt != null : item.trashedAt == null,
        )
        .toList()
      ..sort((a, b) {
        final byUpdated = b.updatedAt.compareTo(a.updatedAt);
        return byUpdated != 0 ? byUpdated : b.id.compareTo(a.id);
      });
    return result;
  }

  @override
  Future<SavedInsight?> readInsightById(int id) async {
    if (failRead) throw StateError('read insight');
    for (final item in items) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<SavedInsight> createInsight(InsightDraft draft) async {
    createCalls++;
    if (failCreate) throw StateError('create insight');
    final gate = createGate;
    if (gate != null) await gate.future;
    if (draft.text.trim().isEmpty) {
      throw ArgumentError.value(draft.text, 'text', 'empty');
    }
    _validateConditions(draft.conditions);
    final saved = syntheticInsight(
      id: _nextId,
      text: draft.text,
      conditions: draft.conditions,
      entryId: draft.entryId,
      createdAt: now,
      updatedAt: now,
      helpedEvents: const [],
      advice: const [],
    );
    items.add(saved);
    return saved;
  }

  @override
  Future<SavedInsight> updateInsight(int id, InsightDraft draft) async {
    updateCalls++;
    if (failUpdate) throw StateError('update insight');
    if (draft.text.trim().isEmpty) {
      throw ArgumentError.value(draft.text, 'text', 'empty');
    }
    _validateConditions(draft.conditions);
    final index = _activeIndex(id);
    final old = items[index];
    final saved = copyInsight(
      old,
      text: draft.text,
      conditions: List.unmodifiable(draft.conditions),
      entryId: draft.entryId,
      updatedAt: now,
    );
    items[index] = saved;
    return saved;
  }

  @override
  Future<SavedInsight> updateInsightConditions(
    int id,
    List<InsightCondition> conditions,
  ) async {
    conditionsCalls++;
    if (failConditions) throw StateError('update conditions');
    _validateConditions(conditions);
    final index = _activeIndex(id);
    final old = items[index];
    final saved = copyInsight(
      old,
      conditions: List.unmodifiable(conditions),
      updatedAt: now,
    );
    items[index] = saved;
    return saved;
  }

  Future<SavedInsight> updateInsightLink(int id, int? entryId) async {
    if (failLink) throw StateError('update link');
    final index = _activeIndex(id);
    final old = items[index];
    final saved = copyInsight(old, entryId: entryId, updatedAt: now);
    items[index] = saved;
    return saved;
  }

  @override
  Future<void> trashInsight(int id) async {
    if (failTrash) throw StateError('trash insight');
    final index = _activeIndex(id);
    items[index] = copyInsight(items[index], trashedAt: now);
  }

  @override
  Future<void> restoreInsight(int id) async {
    if (failRestore) throw StateError('restore insight');
    final index = _trashedIndex(id);
    items[index] = copyInsight(items[index], trashedAt: null);
  }

  @override
  Future<InsightHelpedEvent> addHelpedEvent(int insightId) async {
    helpedAddCalls++;
    if (failHelpedAdd) throw StateError('add helped');
    final gate = helpedAddGate;
    if (gate != null) await gate.future;
    final index = _activeIndex(insightId);
    final old = items[index];
    final event = InsightHelpedEvent(
      id: nextHelpedId++,
      insightId: insightId,
      at: now,
    );
    items[index] = copyInsight(
      old,
      helpedEvents: List.unmodifiable([event, ...old.helpedEvents]),
    );
    return event;
  }

  @override
  Future<void> removeHelpedEvent(int insightId, int eventId) async {
    helpedRemoveCalls++;
    if (failHelpedRemove) throw StateError('remove helped');
    final index = items.indexWhere((item) => item.id == insightId);
    if (index < 0) throw StateError('Insight $insightId not found');
    final old = items[index];
    final remaining = old.helpedEvents
        .where((event) => event.id != eventId)
        .toList();
    if (remaining.length == old.helpedEvents.length) {
      throw StateError('Event $eventId not found');
    }
    items[index] = copyInsight(
      old,
      helpedEvents: List.unmodifiable(remaining),
    );
  }

  @override
  Future<int?> readFirstInsightId(DateTime localDay) async => null;

  @override
  Future<Map<int, DateTime>> readLastFirstShownDays() async => const {};

  @override
  Future<void> recordInsightFirstShown(
    int insightId,
    DateTime localDay,
  ) async {}
}

List<DiaryScale> fakeDiaryScales() => const [
  DiaryScale(
    id: 'mood',
    name: null,
    isRequired: true,
    color: 0xFF4F6B52,
    marker: ScaleMarker.circle,
    contribution: ScaleContribution.direct,
    isEnabled: true,
    position: 0,
  ),
  DiaryScale(
    id: 'energy',
    name: null,
    isRequired: true,
    color: 0xFFD18B47,
    marker: ScaleMarker.triangle,
    contribution: ScaleContribution.direct,
    isEnabled: true,
    position: 1,
  ),
  DiaryScale(
    id: 'anxiety',
    name: null,
    isRequired: false,
    color: 0xFF6B7FA3,
    marker: ScaleMarker.square,
    contribution: ScaleContribution.reverse,
    isEnabled: true,
    position: 2,
  ),
  DiaryScale(
    id: 'custom',
    name: 'Custom scale',
    isRequired: false,
    color: 0xFF8E6B9E,
    marker: ScaleMarker.diamond,
    contribution: ScaleContribution.none,
    isEnabled: true,
    position: 3,
  ),
];

class FakeDiaryScaleCatalog implements DiaryScaleCatalog {
  FakeDiaryScaleCatalog(this.scales);

  final List<DiaryScale> scales;
  bool fail = false;

  @override
  Future<List<DiaryScale>> readAll() async {
    if (fail) throw StateError('read scales');
    return scales;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeEntryStore implements EntryStore {
  FakeEntryStore({List<DiaryScale>? scales})
    : catalog = FakeDiaryScaleCatalog(scales ?? fakeDiaryScales());

  final Map<int, SavedEntry> items = {};
  final FakeDiaryScaleCatalog catalog;
  bool failRead = false;
  bool failById = false;
  int pageDateLimit = 0;

  @override
  DiaryScaleCatalog get scaleCatalog => catalog;

  @override
  Future<SavedEntry?> readLatest() async {
    final all = await readPage();
    return all.isEmpty ? null : all.first;
  }

  @override
  Future<SavedEntry?> readById(int id) async {
    if (failById) throw StateError('read entry');
    return items[id];
  }

  @override
  Future<List<SavedEntry>> readDay(DateTime date) async {
    if (failRead) throw StateError('read entries');
    return items.values
        .where(
          (item) =>
              item.entry.date.year == date.year &&
              item.entry.date.month == date.month &&
              item.entry.date.day == date.day,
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

  @override
  Future<List<SavedEntry>> readPage({DateTime? before}) async {
    if (failRead) throw StateError('read entries');
    final all = items.values.toList()
      ..sort((a, b) {
        final byDate = b.entry.date.compareTo(a.entry.date);
        return byDate != 0 ? byDate : b.id.compareTo(a.id);
      });
    if (pageDateLimit <= 0) {
      return all
          .where(
            (item) => before == null || item.entry.date.isBefore(before),
          )
          .toList();
    }
    final dates = <DateTime>[];
    for (final item in all) {
      final day = DateTime(
        item.entry.date.year,
        item.entry.date.month,
        item.entry.date.day,
      );
      if (before != null && !day.isBefore(before)) continue;
      if (!dates.any((d) => d == day)) {
        if (dates.length >= pageDateLimit) break;
        dates.add(day);
      }
    }
    if (dates.isEmpty) return [];
    final oldest = dates.last;
    return all
        .where((item) {
          final day = DateTime(
            item.entry.date.year,
            item.entry.date.month,
            item.entry.date.day,
          );
          return !day.isBefore(oldest) &&
              (before == null || day.isBefore(before));
        })
        .toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SavedEntry syntheticEntry({
  int id = 1,
  DateTime? date,
  String? note = 'Synthetic entry',
  Map<String, int> ratings = const {'mood': 5, 'energy': 5},
}) {
  final day = date ?? DateTime(2025, 1, 1);
  return SavedEntry(
    id: id,
    createdAt: DateTime.utc(day.year, day.month, day.day, 9),
    entry: Entry(date: day, ratings: ratings, note: note),
  );
}
