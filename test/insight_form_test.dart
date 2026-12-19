import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';

import 'support/library_ui_fakes.dart';

void main() {
  testWidgets('new thought needs only text and lands in without-cue tab', (
    tester,
  ) async {
    final store = FakeInsightStore();
    final entries = FakeEntryStore();
    await pumpInsightsScreen(tester, store, entries);

    await tapInsightKey(tester, 'insight-new');
    expect(find.byKey(const ValueKey('insight-form-screen')), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Category'), findsNothing);
    expect(find.text('Advice to myself'), findsNothing);
    expect(find.text('Entry state label (optional)'), findsNothing);
    expect(find.text('Period label (optional)'), findsNothing);

    const text = 'First synthetic line\n\nSecond synthetic line';
    await tester.enterText(find.byKey(const ValueKey('insight-text-field')), text);
    await tester.pump();
    await tapInsightKey(tester, 'insight-form-save');

    expect(store.items, hasLength(1));
    final saved = store.items.single;
    expect(saved.text, text);
    expect(saved.conditions, isEmpty);
    expect(saved.entryId, isNull);
    expect(saved.context, isNull);
    expect(saved.advice, isEmpty);
    expect(saved.category, isNull);
    expect(saved.stateLabel, isNull);
    expect(saved.periodLabel, isNull);

    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
    expect(find.text(text), findsOneWidget);
    await tapInsightKey(tester, 'insight-tab-assigned');
    expect(find.text(text), findsNothing);
    await tapInsightKey(tester, 'insight-tab-unassigned');
    expect(find.text(text), findsOneWidget);
  });

  testWidgets('whitespace-only text is rejected with explanation and can retry', (
    tester,
  ) async {
    final store = FakeInsightStore();
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    final l = localeFor(const Locale('en'));

    await tapInsightKey(tester, 'insight-new');
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      '   \n\t  ',
    );
    await tapInsightKey(tester, 'insight-form-save');
    expect(store.createCalls, 0);
    expect(store.items, isEmpty);
    expect(find.text(l.libraryTextRequired), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-form-screen')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Valid synthetic thought',
    );
    await tester.pump();
    expect(find.text(l.libraryTextRequired), findsNothing);
    await tapInsightKey(tester, 'insight-form-save');
    expect(store.items.single.text, 'Valid synthetic thought');
  });

  testWidgets('save failure keeps text, conditions and link for retry', (
    tester,
  ) async {
    final store = FakeInsightStore()..failCreate = true;
    final entries = FakeEntryStore()
      ..items[7] = syntheticEntry(id: 7, note: 'Synthetic linked entry');
    await pumpInsightsScreen(tester, store, entries);

    await tapInsightKey(tester, 'insight-new');
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Draft text kept after failure',
    );
    await tapInsightKey(tester, 'insight-link-choose');
    await tapInsightKey(tester, 'insight-entry-7');
    await tapInsightKey(tester, 'insight-conditions-open');
    await tapInsightKey(tester, 'condition-add');
    await tapInsightKey(tester, 'condition-scale-mood');
    await tapInsightKey(tester, 'condition-save');

    await tapInsightKey(tester, 'insight-form-save');
    final l = localeFor(const Locale('en'));
    expect(store.createCalls, 1);
    expect(store.items, isEmpty);
    expect(find.text(l.saveError), findsOneWidget);
    expect(find.text('Draft text kept after failure'), findsOneWidget);
    expect(find.textContaining('Synthetic linked entry'), findsOneWidget);
    expect(find.textContaining('Mood'), findsWidgets);
    expect(find.byKey(const ValueKey('insight-form-screen')), findsOneWidget);

    store.failCreate = false;
    await tapInsightKey(tester, 'insight-form-save');
    expect(store.items, hasLength(1));
    final saved = store.items.single;
    expect(saved.text, 'Draft text kept after failure');
    expect(saved.entryId, 7);
    expect(saved.conditions, const [InsightCondition('mood', 4, 6)]);
    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
  });

  testWidgets('long input at 320dp RU/EN displays and saves verbatim', (
    tester,
  ) async {
    for (final locale in const [Locale('en'), Locale('ru')]) {
      final store = FakeInsightStore();
      await pumpInsightsScreen(
        tester,
        store,
        FakeEntryStore(),
        locale: locale,
        size: const Size(320, 800),
      );
      final longText = List.generate(
        80,
        (i) => 'Synthetic thought sentence number $i with words',
      ).join('\n');
      await tapInsightKey(tester, 'insight-new');
      await tester.enterText(
        find.byKey(const ValueKey('insight-text-field')),
        longText,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tapInsightKey(tester, 'insight-form-save');
      expect(store.items.single.text, longText);
      expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('dirty form protects unsaved input and discard leaves nothing', (
    tester,
  ) async {
    final store = FakeInsightStore();
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    final l = localeFor(const Locale('en'));

    await tapInsightKey(tester, 'insight-new');
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Unsaved synthetic input',
    );
    await tester.pump();

    final navigator = tester.state<NavigatorState>(find.byType(Navigator).last);
    await navigator.maybePop();
    await tester.pumpAndSettle();
    expect(find.text(l.libraryDiscardNewTitle), findsOneWidget);
    await tester.tap(find.text(l.keepEditing));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-form-screen')), findsOneWidget);
    expect(find.text('Unsaved synthetic input'), findsOneWidget);

    await tapInsightKey(tester, 'insight-back');
    expect(find.text(l.libraryDiscardNewTitle), findsOneWidget);
    await tester.tap(find.text(l.discard));
    await tester.pumpAndSettle();
    expect(store.items, isEmpty);
    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
  });

  testWidgets('soft link picker retries read error and missing entry is safe', (
    tester,
  ) async {
    final store = FakeInsightStore();
    final entries = FakeEntryStore()
      ..items[7] = syntheticEntry(id: 7, note: 'Synthetic linked entry')
      ..failRead = true;
    final entryChanges = ValueNotifier<int>(0);
    SavedEntry? opened;
    await pumpInsightsScreen(
      tester,
      store,
      entries,
      entryChanges: entryChanges,
      openEntry: (entry) => opened = entry,
    );
    final l = localeFor(const Locale('en'));

    await tapInsightKey(tester, 'insight-new');
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Thought with soft link',
    );
    await tapInsightKey(tester, 'insight-link-choose');
    expect(find.text(l.libraryEntriesError), findsOneWidget);
    entries.failRead = false;
    await tester.tap(find.text(l.retry));
    await tester.pumpAndSettle();
    await tapInsightKey(tester, 'insight-entry-7');
    expect(find.textContaining('Synthetic linked entry'), findsOneWidget);

    await tapInsightKey(tester, 'insight-link-clear');
    expect(find.textContaining('Synthetic linked entry'), findsNothing);
    await tapInsightKey(tester, 'insight-link-choose');
    await tapInsightKey(tester, 'insight-entry-7');
    await tapInsightKey(tester, 'insight-form-save');

    final saved = store.items.single;
    expect(saved.entryId, 7);
    expect(find.text('Thought with soft link'), findsOneWidget);

    await tapInsightKey(tester, 'insight-card-${saved.id}');
    expect(find.byKey(const ValueKey('insight-entry-link')), findsOneWidget);
    await tapInsightKey(tester, 'insight-entry-link');
    expect(opened?.id, 7);

    entries.items.remove(7);
    entryChanges.value++;
    await tester.pumpAndSettle();
    expect(find.text(l.libraryLinkedEntryMissingTitle), findsOneWidget);
    expect(store.items.single.entryId, 7);
  });

  testWidgets('double tap on save does not create twice', (tester) async {
    final store = FakeInsightStore();
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    await tapInsightKey(tester, 'insight-new');
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Double tap synthetic text',
    );
    store.createGate = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('insight-form-save')));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('insight-form-save')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(store.createCalls, 1);
    store.createGate!.complete();
    await tester.pumpAndSettle();
    expect(store.items, hasLength(1));
    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
  });

  testWidgets('entry picker reaches entries older than first page', (
    tester,
  ) async {
    final entries = FakeEntryStore()..pageDateLimit = 7;
    for (var i = 1; i <= 10; i++) {
      entries.items[i] = syntheticEntry(
        id: i,
        date: DateTime(2025, 1, i),
        note: 'Entry number $i',
      );
    }
    final store = FakeInsightStore();
    await pumpInsightsScreen(tester, store, entries);
    await tapInsightKey(tester, 'insight-new');
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Thought linked to old entry',
    );
    await tapInsightKey(tester, 'insight-link-choose');
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('insight-entry-1')),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tapInsightKey(tester, 'insight-entry-1');
    expect(find.textContaining('Entry number 1'), findsOneWidget);
    await tapInsightKey(tester, 'insight-form-save');
    expect(store.items.single.entryId, 1);
  });

  testWidgets('first edit of legacy thought maps old paragraphs and keeps fields', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.add(
        syntheticInsight(
          id: 3,
          text: null,
          context: 'Legacy context paragraph',
          category: InsightCategory.coping,
          advice: const ['Legacy advice one', 'Legacy advice two'],
          identity: 'Legacy identity',
          stateLabel: StateLabel.low,
          periodLabel: StateLabel.steady,
          createdAt: DateTime.utc(2024, 5, 1, 8),
        ),
      );
    await pumpInsightsScreen(tester, store, FakeEntryStore());

    await tapInsightKey(tester, 'insight-tab-unassigned');
    await tapInsightKey(tester, 'insight-card-3');
    final l = localeFor(const Locale('en'));
    final contextFinder = find.text('Legacy context paragraph');
    final adviceOne = find.text('Legacy advice one');
    final adviceTwo = find.text('Legacy advice two');
    expect(contextFinder, findsOneWidget);
    expect(adviceOne, findsOneWidget);
    expect(adviceTwo, findsOneWidget);
    expect(
      tester.getTopLeft(contextFinder).dy,
      lessThan(tester.getTopLeft(adviceOne).dy),
    );
    expect(
      tester.getTopLeft(adviceOne).dy,
      lessThan(tester.getTopLeft(adviceTwo).dy),
    );
    expect(find.text('Legacy identity'), findsOneWidget);

    await tapInsightKey(tester, 'insight-detail-edit');
    final field = find.byKey(const ValueKey('insight-text-field'));
    final editable = tester.widget<TextFormField>(field);
    expect(
      editable.controller?.text,
      'Legacy context paragraph\n\nLegacy advice one\n\nLegacy advice two',
    );
    await tester.enterText(field, 'New authored text');
    await tapInsightKey(tester, 'insight-form-save');

    final updated = store.items.single;
    expect(updated.text, 'New authored text');
    expect(updated.context, 'Legacy context paragraph');
    expect(updated.category, InsightCategory.coping);
    expect(updated.advice, const ['Legacy advice one', 'Legacy advice two']);
    expect(updated.identity, 'Legacy identity');
    expect(updated.stateLabel, StateLabel.low);
    expect(updated.periodLabel, StateLabel.steady);
    expect(updated.createdAt, DateTime.utc(2024, 5, 1, 8));
    expect(updated.updatedAt, store.now);
    expect(find.text('New authored text'), findsOneWidget);
    expect(find.text(l.libraryConditions), findsOneWidget);
  });

  testWidgets('edit save failure stays in form and retry updates only selected data', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.add(
        syntheticInsight(
          id: 2,
          text: 'Original synthetic text',
          conditions: const [InsightCondition('energy', 0, 3)],
          entryId: 99,
          createdAt: DateTime.utc(2024, 2, 2),
          updatedAt: DateTime.utc(2024, 2, 3),
        ),
      );
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    final l = localeFor(const Locale('en'));

    await tapInsightKey(tester, 'insight-card-2');
    await tapInsightKey(tester, 'insight-detail-edit');
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Edited synthetic text',
    );
    store.failUpdate = true;
    await tapInsightKey(tester, 'insight-form-save');
    expect(find.text(l.saveError), findsOneWidget);
    expect(find.text('Edited synthetic text'), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-form-screen')), findsOneWidget);

    store.failUpdate = false;
    await tapInsightKey(tester, 'insight-form-save');
    final updated = store.items.single;
    expect(updated.text, 'Edited synthetic text');
    expect(updated.conditions, const [InsightCondition('energy', 0, 3)]);
    expect(updated.entryId, 99);
    expect(updated.createdAt, DateTime.utc(2024, 2, 2));
    expect(updated.updatedAt, store.now);
  });

  testWidgets('dirty edit can be kept and discarded without saving', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.add(syntheticInsight(id: 5, text: 'Stable text'));
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    final l = localeFor(const Locale('en'));

    await tapInsightKey(tester, 'insight-tab-unassigned');
    await tapInsightKey(tester, 'insight-card-5');
    await tapInsightKey(tester, 'insight-detail-edit');
    await tester.enterText(
      find.byKey(const ValueKey('insight-text-field')),
      'Unsaved edit',
    );
    await tester.pump();
    await tapInsightKey(tester, 'insight-back');
    expect(find.text(l.libraryDiscardEditTitle), findsOneWidget);
    await tester.tap(find.text(l.keepEditing));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved edit'), findsOneWidget);

    await tapInsightKey(tester, 'insight-back');
    await tester.tap(find.text(l.libraryExitWithoutSaving));
    await tester.pumpAndSettle();
    expect(store.updateCalls, 0);
    expect(store.items.single.text, 'Stable text');
    expect(find.byKey(const ValueKey('insight-detail-screen')), findsOneWidget);
    expect(find.text('Stable text'), findsOneWidget);
  });
}
