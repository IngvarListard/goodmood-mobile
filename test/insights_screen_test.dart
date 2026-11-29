// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/insights/insights_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';

class _Entries implements EntryStore {
  final Map<int, SavedEntry> items = {};
  @override
  Future<SavedEntry?> readById(int id) async => items[id];
  @override
  Future<List<SavedEntry>> readPage({DateTime? before}) async =>
      before == null ? items.values.toList() : [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Insights implements InsightStore {
  final List<SavedInsight> active = [];
  final List<SavedInsight> trash = [];
  bool failSave = false;
  bool failRead = false;
  int nextId = 1;
  int createCalls = 0;
  @override
  Future<List<SavedInsight>> readInsights({bool trashed = false}) async {
    if (failRead) throw StateError('read');
    return List.of(trashed ? trash : active);
  }

  @override
  Future<SavedInsight> createInsight(InsightDraft draft) async {
    createCalls++;
    if (failSave) throw StateError('save');
    final now = DateTime(2025);
    final item = SavedInsight(
      id: nextId++,
      draft: draft,
      createdAt: now,
      updatedAt: now,
    );
    active.add(item);
    return item;
  }

  @override
  Future<SavedInsight> updateInsight(int id, InsightDraft draft) async {
    if (failSave) throw StateError('save');
    final index = active.indexWhere((item) => item.id == id);
    final old = active[index];
    return active[index] = SavedInsight(
      id: id,
      draft: draft,
      createdAt: old.createdAt,
      updatedAt: DateTime(2026),
    );
  }

  @override
  Future<void> trashInsight(int id) async =>
      trash.add(active.removeAt(active.indexWhere((item) => item.id == id)));
  @override
  Future<void> restoreInsight(int id) async =>
      active.add(trash.removeAt(trash.indexWhere((item) => item.id == id)));
}

Future<void> _pump(
  WidgetTester tester,
  _Insights store,
  _Entries entries, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  void Function(SavedEntry)? openEntry,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(brightness: brightness, useMaterial3: true),
      home: InsightsScreen(
        store: store,
        entries: entries,
        openEntry: openEntry ?? (_) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('new insight accepts a period label independently', (
    tester,
  ) async {
    final store = _Insights();
    await _pump(tester, store, _Entries());
    await _tap(tester, find.text('New insight'));
    await tester.enterText(find.byType(TextFormField).at(0), 'Period context');
    await tester.enterText(find.byType(TextFormField).at(1), 'Period advice');
    await _tap(tester, find.text('No label').last);
    await _tap(tester, find.text('Low').last);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(store.active.single.draft.periodLabel, StateLabel.low);
    expect(store.active.single.draft.stateLabel, isNull);
  });

  testWidgets('period label restores and clears independently of entry state', (
    tester,
  ) async {
    final store = _Insights();
    await store.createInsight(
      const InsightDraft(
        context: 'Both labels',
        category: InsightCategory.general,
        advice: ['Advice'],
        stateLabel: StateLabel.steady,
        periodLabel: StateLabel.low,
      ),
    );
    await _pump(tester, store, _Entries());
    await _tap(tester, find.text('Both labels'));
    await _tap(tester, find.byTooltip('Edit'));
    expect(find.text('Entry state label (optional)'), findsOneWidget);
    expect(find.text('Period label (optional)'), findsOneWidget);
    await _tap(tester, find.text('Low'));
    await _tap(tester, find.text('No label').last);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save changes'));
    expect(store.active.single.draft.periodLabel, isNull);
    expect(store.active.single.draft.stateLabel, StateLabel.steady);
    await _tap(tester, find.byTooltip('Edit'));
    expect(find.text('Steady'), findsOneWidget);
    expect(find.text('No label'), findsOneWidget);
  });

  testWidgets('manual label survives edit and can be cleared', (tester) async {
    final store = _Insights();
    await store.createInsight(
      const InsightDraft(
        context: 'Synthetic label',
        category: InsightCategory.general,
        advice: ['Advice'],
        stateLabel: StateLabel.steady,
      ),
    );
    await _pump(tester, store, _Entries());
    await _tap(tester, find.text('Synthetic label'));
    await _tap(tester, find.byTooltip('Edit'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Save changes'));
    expect(store.active.single.draft.stateLabel, StateLabel.steady);
    await _tap(tester, find.byTooltip('Edit'));
    await _tap(tester, find.text('Steady'));
    await _tap(tester, find.text('No label').last);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save changes'));
    expect(store.active.single.draft.stateLabel, isNull);
  });

  testWidgets('save failure preserves advice and dirty exit can be cancelled', (
    tester,
  ) async {
    final store = _Insights()..failSave = true;
    await _pump(tester, store, _Entries());
    await _tap(tester, find.text('New insight'));
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Synthetic context',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'First advice');
    await _tap(tester, find.text('Add advice'));
    await tester.enterText(find.byType(TextFormField).at(2), 'Second advice');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.textContaining('Could not save'), findsOneWidget);
    expect(find.text('First advice'), findsOneWidget);
    expect(find.text('Second advice'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));
    store.failSave = false;
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(store.active.single.draft.advice, ['First advice', 'Second advice']);
  });

  testWidgets('offscreen required fields prevent saving long form', (
    tester,
  ) async {
    final store = _Insights();
    await _pump(tester, store, _Entries());
    await _tap(tester, find.text('New insight'));
    for (var i = 0; i < 8; i++) {
      await _tap(tester, find.text('Add advice'));
    }
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(store.createCalls, 0);
    expect(find.text('Please enter some text.'), findsWidgets);
    expect(find.textContaining('Could not save'), findsNothing);
  });

  testWidgets('dangling entry, trash and restore preserve insight', (
    tester,
  ) async {
    final store = _Insights();
    await store.createInsight(
      const InsightDraft(
        context: 'Synthetic context',
        category: InsightCategory.coping,
        advice: ['Advice one', 'Advice two'],
        entryId: 999,
      ),
    );
    await _pump(tester, store, _Entries());
    await _tap(tester, find.text('Synthetic context'));
    expect(find.text('Linked entry is unavailable.'), findsOneWidget);
    expect(find.text('Advice two'), findsOneWidget);
    await _tap(tester, find.byTooltip('Move to trash'));
    await _tap(tester, find.text('Move to trash').last);
    expect(store.active, isEmpty);
    await _tap(tester, find.byTooltip('Trash'));
    await _tap(tester, find.text('Synthetic context'));
    await _tap(tester, find.byTooltip('Restore'));
    expect(store.active.single.draft.entryId, 999);
    expect(store.active.single.draft.advice, ['Advice one', 'Advice two']);
    expect(store.trash, isEmpty);
  });

  testWidgets('read error can be retried and filters select categories', (
    tester,
  ) async {
    final store = _Insights()..failRead = true;
    await _pump(tester, store, _Entries());
    expect(find.textContaining('Could not read insights'), findsOneWidget);
    store.failRead = false;
    await store.createInsight(
      const InsightDraft(
        context: 'First context',
        category: InsightCategory.productivity,
        advice: ['First'],
      ),
    );
    await store.createInsight(
      const InsightDraft(
        context: 'Second context',
        category: InsightCategory.coping,
        advice: ['Second'],
      ),
    );
    await _tap(tester, find.text('Retry'));
    await _tap(tester, find.text('Productivity'));
    expect(find.text('First context'), findsOneWidget);
    expect(find.text('Second context'), findsNothing);
  });

  testWidgets('active entry can be selected and opened', (tester) async {
    final store = _Insights();
    final entries = _Entries();
    final entry = SavedEntry(
      id: 7,
      createdAt: DateTime(2025),
      entry: Entry(
        date: DateTime(2025),
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
        note: 'Synthetic entry',
      ),
    );
    entries.items[entry.id] = entry;
    SavedEntry? opened;
    await _pump(tester, store, entries, openEntry: (value) => opened = value);
    await _tap(tester, find.text('New insight'));
    await tester.enterText(find.byType(TextFormField).at(0), 'Context');
    await tester.enterText(find.byType(TextFormField).at(1), 'Advice');
    await _tap(tester, find.text('Choose an entry'));
    await _tap(tester, find.textContaining('Synthetic entry'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    await _tap(tester, find.text('Context'));
    await _tap(tester, find.textContaining('Synthetic entry'));
    expect(opened?.id, 7);
  });

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets('320dp $locale $brightness', (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await _pump(
          tester,
          _Insights(),
          _Entries(),
          locale: locale,
          brightness: brightness,
        );
        await _tap(
          tester,
          find.text(
            locale.languageCode == 'ru' ? 'Новый инсайт' : 'New insight',
          ),
        );
        await tester.drag(
          find.byType(SingleChildScrollView).last,
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
