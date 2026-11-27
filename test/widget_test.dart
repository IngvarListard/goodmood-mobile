import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';
import 'package:goodmood_mobile/entries/state_period.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/insights/insight_dismissal.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/insights/insights_screen.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';

class FakeStore implements EntryStore {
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
    return HistorySummary([
      for (var i = days - 1; i >= 0; i--)
        SummaryDay(
          DateTime(through.year, through.month, through.day - i),
          summaryHasData && i == 0
              ? {SummaryAxis.mood: 0, SummaryAxis.energy: 8}
              : {},
        ),
    ]);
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
  Future<void> purgeExpiredTrash() async {}
  int attempts = 0;
  bool fail = false;
  bool unknown = false;
  bool failRead = false;
  int pageReads = 0;
  bool failUpdate = false;
  SavedEntry? updated;
  Completer<void>? pending;

  @override
  Future<int> create(Entry entry) async {
    attempts++;
    if (pending != null) await pending!.future;
    if (fail) throw EntryWriteRolledBack(StateError('synthetic failure'));
    entries.insert(
      0,
      SavedEntry(id: attempts, createdAt: DateTime.now(), entry: entry),
    );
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
    );
    final index = entries.indexWhere((item) => item.id == saved.id);
    if (index < 0) {
      throw EntryWriteRolledBack(StateError('missing entry ${saved.id}'));
    }
    entries[index] = fresh;
    updated = fresh;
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
  Future<List<SavedEntry>> readPage({DateTime? before}) async {
    pageReads++;
    if (failRead) throw StateError('synthetic read failure');
    return before == null ? List.of(entries) : [];
  }

  @override
  Future<void> close() async {}
}

class FakePeriodStore extends FakeStore implements PeriodStore {
  StatePeriod? period;
  bool failPeriodWrite = false;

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

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeInsightStore implements InsightStore {
  final items = <SavedInsight>[];
  @override
  Future<List<SavedInsight>> readInsights({bool trashed = false}) async =>
      trashed ? [] : List.of(items);

  @override
  Future<SavedInsight> createInsight(InsightDraft draft) =>
      throw UnimplementedError();

  @override
  Future<SavedInsight> updateInsight(int id, InsightDraft draft) =>
      throw UnimplementedError();

  @override
  Future<void> trashInsight(int id) => throw UnimplementedError();

  @override
  Future<void> restoreInsight(int id) => throw UnimplementedError();
}

class FakeInsightDismissalStore implements InsightDismissalStore {
  final days = <DateTime>{};
  bool failRead = false;
  bool failWrite = false;
  Completer<void>? pendingRead;

  @override
  Future<bool> isHidden(DateTime localDay) async {
    await pendingRead?.future;
    if (failRead) throw StateError('read failed');
    return days.contains(localDay);
  }

  @override
  Future<void> hide(DateTime localDay) async {
    if (failWrite) throw StateError('write failed');
    days.add(localDay);
  }

  @override
  Future<void> unhide(DateTime localDay) async {
    if (failWrite) throw StateError('write failed');
    days.remove(localDay);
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
    final state = tester.state<ScrollableState>(find.byWidget(element.widget));
    if (state.position.axis == Axis.horizontal) {
      expect(state.position.maxScrollExtent, state.position.minScrollExtent);
    }
  }
}

Finder badge(String label, String value) => find.text('$label  $value');

Future<void> enterCore(WidgetTester tester) async {
  for (final pair in [
    ('Mood (0–10)', '0'),
    ('Energy (0–10)', '10'),
    ('Anxiety (0–10)', '5'),
  ]) {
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

Future<void> tapSave(WidgetTester tester, [String label = 'Save entry']) async {
  await tester.scrollUntilVisible(
    find.text(label),
    250,
    scrollable: find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pump();
}

void main() {
  testWidgets(
    'period-only advice updates and stays hidden across change and undo',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final entries = FakePeriodStore()
        ..period = StatePeriod(
          id: 1,
          start: today,
          end: null,
          label: StateLabel.low,
        );
      final insights = FakeInsightStore();
      final dismissal = FakeInsightDismissalStore();
      for (final label in [StateLabel.low, StateLabel.steady]) {
        insights.items.add(
          SavedInsight(
            id: label.index,
            createdAt: today,
            updatedAt: today,
            draft: InsightDraft(
              context: 'Context ${label.name}',
              category: InsightCategory.general,
              advice: ['Advice ${label.name}'],
              periodLabel: label,
            ),
          ),
        );
      }
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () async => entries,
          insightStore: insights,
          insightDismissalStore: dismissal,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Advice low'), findsOneWidget);
      await tester.tap(find.textContaining('Current period'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<StateLabel>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Steady').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace label'));
      await tester.pumpAndSettle();
      expect(find.text('Advice steady'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Advice low'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hide for today'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Current period'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<StateLabel>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Steady').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace label'));
      await tester.pumpAndSettle();
      expect(find.text('Advice steady'), findsNothing);
      await tester.tap(find.text('Undo').last);
      await tester.pumpAndSettle();
      expect(find.text('Advice low'), findsNothing);
      expect(dismissal.days, contains(today));
    },
  );

  testWidgets('feed matches only newest today and opens most recent insight', (
    tester,
  ) async {
    final entries = FakeStore();
    final insights = FakeInsightStore();
    final today = DateTime.now();
    entries.entries.add(
      SavedEntry(
        id: 1,
        createdAt: today,
        entry: Entry(
          date: today,
          mood: 5,
          energy: 5,
          anxiety: 5,
          stateLabel: StateLabel.low,
        ),
      ),
    );
    for (final id in [1, 2]) {
      insights.items.add(
        SavedInsight(
          id: id,
          createdAt: today,
          updatedAt: today,
          draft: InsightDraft(
            context: 'Synthetic insight $id',
            category: InsightCategory.general,
            advice: ['Synthetic advice $id'],
            stateLabel: StateLabel.low,
          ),
        ),
      );
    }
    await tester.pumpWidget(
      GoodMoodApp(openStore: () async => entries, insightStore: insights),
    );
    await tester.pumpAndSettle();
    expect(find.text('Synthetic advice 2'), findsOneWidget);
    expect(find.text('Synthetic advice 1'), findsNothing);
    await tester.tap(find.text('Synthetic advice 2'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic insight 2'), findsOneWidget);
    expect(find.text('Synthetic advice 2'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    entries.entries.insert(
      0,
      SavedEntry(
        id: 2,
        createdAt: today,
        entry: Entry(date: today, mood: 5, energy: 5, anxiety: 5),
      ),
    );
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Feed'));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic advice 2'), findsNothing);
  });

  testWidgets('narrow feed hides the whole insight block and undoes it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final entries = FakeStore();
    final insights = FakeInsightStore();
    final dismissal = FakeInsightDismissalStore();
    final today = DateTime.now();
    entries.entries.add(
      SavedEntry(
        id: 1,
        createdAt: today,
        entry: Entry(
          date: today,
          mood: 5,
          energy: 5,
          anxiety: 5,
          stateLabel: StateLabel.low,
        ),
      ),
    );
    for (final id in [1, 2]) {
      insights.items.add(
        SavedInsight(
          id: id,
          createdAt: today,
          updatedAt: today,
          draft: InsightDraft(
            context: 'Context $id',
            category: InsightCategory.general,
            advice: ['Advice $id'],
            stateLabel: StateLabel.low,
          ),
        ),
      );
    }
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => entries,
        insightStore: insights,
        insightDismissalStore: dismissal,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Advice 2'), findsOneWidget);
    expect(find.text('Advice 1'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Advice 2')).dy,
      lessThan(tester.getTopLeft(find.byType(SummaryPreview)).dy),
    );
    expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide for today'));
    await tester.pump();
    expect(find.text('Advice 2'), findsNothing);
    expect(find.text('Advice 1'), findsNothing);
    expect(dismissal.days, contains(DateUtils.dateOnly(today)));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Advice 2'), findsOneWidget);
    expect(find.text('Advice 1'), findsNothing);
    expect(dismissal.days, isEmpty);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide for today'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => entries,
        insightStore: insights,
        insightDismissalStore: dismissal,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Advice 2'), findsNothing);
    expect(find.text('Advice 1'), findsNothing);
  });

  testWidgets('dismissal read waits and failures remain visible', (
    tester,
  ) async {
    final entries = FakeStore();
    final insights = FakeInsightStore();
    final dismissal = FakeInsightDismissalStore()
      ..pendingRead = Completer<void>();
    final today = DateTime.now();
    entries.entries.add(
      SavedEntry(
        id: 1,
        createdAt: today,
        entry: Entry(
          date: today,
          mood: 5,
          energy: 5,
          anxiety: 5,
          stateLabel: StateLabel.low,
        ),
      ),
    );
    insights.items.add(
      SavedInsight(
        id: 1,
        createdAt: today,
        updatedAt: today,
        draft: InsightDraft(
          context: 'Context',
          category: InsightCategory.general,
          advice: const ['Advice'],
          stateLabel: StateLabel.low,
        ),
      ),
    );
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => entries,
        insightStore: insights,
        insightDismissalStore: dismissal,
      ),
    );
    await tester.pump();
    expect(find.text('Advice'), findsNothing);
    dismissal.failRead = true;
    dismissal.pendingRead!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Advice'), findsNothing);
    expect(
      find.text('Could not update insight visibility. Please try again.'),
      findsOneWidget,
    );
    dismissal.failRead = false;
    await tester.tap(
      find.text('Could not update insight visibility. Please try again.'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Advice'), findsOneWidget);
    dismissal.failWrite = true;
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide for today'));
    await tester.pump();
    expect(find.text('Advice'), findsOneWidget);
    expect(
      find.text('Could not update insight visibility. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('root tabs retain exact feed position and hide on entry routes', (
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
          mood: 5,
          energy: 5,
          anxiety: 5,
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
    final scroll = find.descendant(
      of: find.byType(HistoryScreen),
      matching: find.byType(CustomScrollView),
    );
    await tester.drag(scroll, const Offset(0, -500));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)),
        )
        .position
        .pixels;
    expect(position, greaterThan(0));
    await tester.tap(find.text('Insights').last);
    await tester.pumpAndSettle();
    expect(find.byType(InsightsScreen), findsOneWidget);
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Feed').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .state<ScrollableState>(
            find.descendant(of: scroll, matching: find.byType(Scrollable)),
          )
          .position
          .pixels,
      position,
    );
    await tester.drag(scroll, const Offset(0, 2000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New entry'));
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
    expect(find.text('New entry'), findsOneWidget);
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
    expect(store.summaryWindows, [7]);
    await tester.tap(find.byKey(const ValueKey('summary-preview-chart')));
    await tester.pumpAndSettle();
    expect(find.byType(SummaryScreen), findsOneWidget);
    final summaryList = find.descendant(
      of: find.byType(SummaryScreen),
      matching: find.byType(ListView),
    );
    expect(tester.getSize(summaryList).width, 600);
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpAndSettle();
    expect(tester.getSize(summaryList).width, 360);
    expect(store.summaryWindows, [7, 7]);
    expect(find.byType(FilterChip), findsNWidgets(5));
    final metrics = find.byKey(const ValueKey('summary-metrics-scroll'));
    expect(find.text('Date'), findsOneWidget);
    expect(find.text('Agg.'), findsOneWidget);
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
    await tester.tap(find.text('Mood · 7 days'));
    await tester.pumpAndSettle();
    expect(find.text('Could not read the summary.'), findsOneWidget);
    store.failSummary = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No data for the selected measures.'), findsOneWidget);
    for (final name in ['Mood', 'Energy', 'Anxiety', 'Focus', 'Aggression']) {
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
    await tester.tap(find.text('New entry'));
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
    await tester.tap(find.text('Russian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Тёмная'));
    await tester.pumpAndSettle();
    expect(prefs.value.language, AppLanguage.russian);
    expect(prefs.value.theme, AppTheme.dark);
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
    await tester.tap(find.text('Системная').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('System').last);
    await tester.pumpAndSettle();
    expect(prefs.value.language, AppLanguage.system);
    expect(prefs.value.theme, AppTheme.system);
  });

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
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(prefs.value.theme, AppTheme.system);
    expect(
      find.text(
        'Could not save settings. The previous selection is still active.',
      ),
      findsOneWidget,
    );
    prefs.failWrite = false;
    await tester.ensureVisible(find.text('Retry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(prefs.value.theme, AppTheme.dark);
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
      await tester.tap(find.text('Dark'));
      await tester.pump();
      expect(prefs.value.theme, AppTheme.system);
      await tester.tap(find.text('Feed').last);
      await tester.pump();
      expect(find.text('Theme'), findsOneWidget);
      prefs.pendingWrite!.complete();
      await tester.pumpAndSettle();
      expect(prefs.value.theme, AppTheme.dark);
      await tester.tap(find.text('Feed').last);
      await tester.pumpAndSettle();
      expect(find.text('Diary'), findsOneWidget);
    },
  );
  testWidgets('trash confirmation, restoration and read errors', (
    tester,
  ) async {
    final store = FakeStore();
    await store.create(
      Entry(
        date: DateTime(2024, 2, 3),
        mood: 4,
        energy: 5,
        anxiety: 6,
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
                mood: 4,
                energy: 5,
                anxiety: 6,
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
        addTearDown(
          tester.platformDispatcher.clearPlatformBrightnessTestValue,
        );
        final ru = locale.languageCode == 'ru';
        final store = FakeStore()..summaryHasData = true;
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        expect(find.text(ru ? 'Записей пока нет.' : 'No entries yet.'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('summary-preview-chart')));
        await tester.pumpAndSettle();
        expect(find.text(ru ? 'Сводка' : 'Summary'), findsWidgets);
        expect(find.byType(SummaryScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(SummaryScreen))).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text(ru ? 'Корзина' : 'Trash'));
        await tester.pumpAndSettle();
        expect(find.text(ru ? 'Корзина пуста.' : 'Trash is empty.'), findsOneWidget);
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
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    await tapSave(tester);
    expect(store.attempts, 0);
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
    expect(store.entries.single.entry.focus, isNull);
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
    expect(find.textContaining('Added:'), findsOneWidget);
  });

  testWidgets(
    'failed save keeps input for retry and pending save cannot duplicate',
    (tester) async {
      final store = FakeStore()..fail = true;
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New entry'));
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
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not save'), findsOneWidget);
      expect(store.entries, isEmpty);
      store.fail = false;
      store.pending = Completer<void>();
      await tapSave(tester);
      await tapSave(tester);
      expect(store.attempts, 2);
      expect(store.entries, isEmpty);
      store.pending!.complete();
      await tester.pumpAndSettle();
      expect(store.entries, hasLength(1));
      expect(store.entries.single.entry.mood, 0);
      expect(store.entries.single.entry.focus, 0);
      expect(store.entries.single.entry.sleepMinutes, 422);
      expect(store.entries.single.entry.note, 'synthetic input');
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
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    expect(find.text('—'), findsNWidgets(5));
    await tapSave(tester);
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
    final save = find.widgetWithText(FilledButton, 'Save entry');
    await tester.scrollUntilVisible(save, 200, scrollable: scroll);
    await tester.pumpAndSettle();
    check(save, 'Save entry', 'Save entry');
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
    await tapSave(tester);
    await tester.pumpAndSettle();
    final row = find
        .ancestor(of: find.text('Mood  0'), matching: find.byType(InkWell))
        .first;
    check(row, 'history row', 'Mood');
    final loadMore = find.widgetWithText(TextButton, 'Load more');
    await tester.ensureVisible(loadMore);
    await tester.pumpAndSettle();
    check(loadMore, 'Load more', 'Load more');
    store.failRead = true;
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    final retryMore = find.widgetWithText(TextButton, 'Retry');
    check(retryMore, 'load more Retry', 'Retry');
    store.failRead = false;
    await tester.tap(retryMore);
    await tester.pumpAndSettle();
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    check(
      find.descendant(
        of: find.byType(BackButton),
        matching: find.byType(IconButton),
      ),
      'detail Back',
      'Back',
    );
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
    await tester.tap(find.text('New entry'));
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
    await tester.tap(find.text('New entry'));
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
    expect(entry.focus, isNull);
    expect(entry.aggression, isNull);
    expect(entry.sleepMinutes, isNull);
    expect(entry.note, isNull);
  });

  testWidgets('dirty form offers continue and discard', (tester) async {
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New entry'));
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
        await tester.tap(find.text(ru ? 'Новая запись' : 'New entry'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            locale.languageCode == 'ru'
                ? 'Настроение, энергия и тревога обязательны. Остальное — по желанию.'
                : 'Mood, energy, and anxiety are required. The rest is optional.',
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
        final save = find.text(
          locale.languageCode == 'ru' ? 'Сохранить запись' : 'Save entry',
        );
        await tester.scrollUntilVisible(save, 200, scrollable: scroll);
        expect(save.hitTestable(), findsOneWidget);
        await tester.pumpAndSettle();
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(store.entries, hasLength(1));
        expect(store.entries.single.entry.mood, 5);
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
        await tester.tap(find.text(ru ? 'Новая запись' : 'New entry'));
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
        final save = find.text(ru ? 'Сохранить запись' : 'Save entry');
        await tester.scrollUntilVisible(save, 200, scrollable: scroll);
        await tester.pumpAndSettle();
        await tester.ensureVisible(save);
        await tester.tap(save);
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
      await tester.tap(find.text('New entry'));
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
      await tapSave(tester);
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
      expect(store.entries.single.entry.aggression, isNull);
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
                mood: 0,
                energy: 10,
                anxiety: 5,
                focus: 6,
                aggression: 8,
                sleepMinutes: 437,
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
          final added = locale.languageCode == 'ru' ? 'Добавлено' : 'Added';
          final timestamp = find.text('$added: $time');
          expect(timestamp, findsOneWidget);
          await tester.tap(timestamp);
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
              mood: 1,
              energy: 2,
              anxiety: 3,
              focus: focus,
              aggression: aggression,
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
      await tester.tap(find.text('New entry'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.calendar_today));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15').last);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      await tapSave(tester);
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(
        store.entries.single.entry.date,
        DateTime(now.year, now.month - 1, 15),
      );
      expect(store.entries.single.createdAt!.day, now.day);
    },
  );
  testWidgets(
    'unknown commit outcome keeps input, blocks retry and allows checking history',
    (tester) async {
      final store = FakeStore()..unknown = true;
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New entry'));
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
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not confirm'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Save entry'),
        200,
        scrollable: scroll,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save entry'),
            )
            .onPressed,
        isNull,
      );
      expect(store.attempts, 1);
      await tester.tap(find.text('Check history'));
      await tester.pumpAndSettle();
      expect(find.text('Mood  0'), findsOneWidget);
      expect(find.text('New entry'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        entryField('Note'),
        -200,
        scrollable: scroll,
      );
      expect(
        tester.widget<TextFormField>(entryField('Note')).controller!.text,
        'preserved synthetic input',
      );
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
            mood: 4,
            energy: 6,
            anxiety: 2,
            focus: 5,
            aggression: 0,
            sleepMinutes: 437,
            note: 'synthetic note',
          ),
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
      ..entries.add(SavedEntry(
        id: 8,
        createdAt: null,
        historicalCreatedAt: raw,
        entry: Entry(
          date: DateTime(2020, 4, 5),
          mood: 4,
          energy: null,
          anxiety: null,
          sleepMinutes: 1502,
          note: 'historical note',
        ),
      ));
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(find.textContaining(raw), findsOneWidget);
    expect(badge('Energy', '—'), findsOneWidget);
    expect(badge('Anxiety', '—'), findsOneWidget);
    expect(badge('Sleep', '25 h 2 min'), findsOneWidget);
    await tester.tap(find.text('historical note'));
    await tester.pumpAndSettle();
    expect(find.textContaining(raw), findsOneWidget);
    expect(find.text('Energy: —'), findsOneWidget);
    expect(find.text('Anxiety: —'), findsOneWidget);
    expect(find.text('Sleep: 25 h 2 min'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final scroll = find.descendant(
      of: find.byType(Form), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(entryField('Note'), 200, scrollable: scroll);
    await tester.enterText(entryField('Note'), 'changed historical note');
    await tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(store.updated!.entry.energy, isNull);
    expect(store.updated!.entry.anxiety, isNull);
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
    expect(store.updated!.entry.energy, isNull);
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
    expect(saved.entry.mood, 9);
    expect(saved.entry.energy, 6);
    expect(saved.entry.focus, 5);
    expect(saved.entry.aggression, 0);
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
    expect(store.updated!.entry.aggression, isNull);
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
      store.entries.single.entry.mood,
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
}
