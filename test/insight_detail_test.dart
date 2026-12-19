import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';

import 'support/library_ui_fakes.dart';

void main() {
  testWidgets('card helped guards double tap, counts and undoes one event', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.add(
        syntheticInsight(
          id: 1,
          text: 'Synthetic helped thought',
          createdAt: DateTime.utc(2024, 12, 1),
          updatedAt: DateTime.utc(2024, 12, 2),
        ),
      );
    final originalUpdated = store.items.single.updatedAt;
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    final l = localeFor(const Locale('en'));
    await tapInsightKey(tester, 'insight-tab-unassigned');

    store.helpedAddGate = Completer<void>();
    final button = find.byKey(const ValueKey('insight-helped-1'));
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button, warnIfMissed: false);
    await tester.pump();
    expect(store.helpedAddCalls, 1);

    store.helpedAddGate!.complete();
    await tester.pumpAndSettle();
    expect(store.items.single.helpedEvents, hasLength(1));
    expect(store.items.single.updatedAt, originalUpdated);
    expect(
      find.byKey(const ValueKey('insight-helped-count-1')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('insight-helped-count-1')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(find.text(l.libraryHelpedAdded), findsOneWidget);

    await tester.tap(find.text(l.libraryUndo));
    await tester.pumpAndSettle();
    expect(store.items.single.helpedEvents, isEmpty);
    expect(store.helpedRemoveCalls, 1);
    expect(find.byKey(const ValueKey('insight-helped-count-1')), findsNothing);
    expect(store.items.single.updatedAt, originalUpdated);

    store.helpedAddGate = null;
    await tapInsightKey(tester, 'insight-helped-1');
    await tapInsightKey(tester, 'insight-helped-1');
    expect(store.items.single.helpedEvents, hasLength(2));
    expect(
      store.items.single.helpedEvents.map((event) => event.id).toSet(),
      hasLength(2),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('insight-helped-count-1')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(store.items.single.updatedAt, originalUpdated);
  });

  testWidgets('detail shows count and dates, removes one mark, and undoes', (
    tester,
  ) async {
    final firstAt = DateTime.utc(2025, 1, 2, 10, 30);
    final secondAt = DateTime.utc(2025, 1, 3, 15, 45);
    final store = FakeInsightStore()
      ..nextHelpedId = 20
      ..items.add(
        syntheticInsight(
          id: 2,
          text: 'Thought with marks',
          updatedAt: DateTime.utc(2025, 1, 1),
          helpedEvents: [
            InsightHelpedEvent(id: 12, insightId: 2, at: secondAt),
            InsightHelpedEvent(id: 11, insightId: 2, at: firstAt),
          ],
        ),
      );
    final originalUpdated = store.items.single.updatedAt;
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    final l = localeFor(const Locale('en'));
    await tapInsightKey(tester, 'insight-tab-unassigned');
    await tapInsightKey(tester, 'insight-card-2');

    expect(find.byKey(const ValueKey('insight-helped-history')), findsOneWidget);
    expect(find.text(l.libraryHelpedCount(2)), findsOneWidget);
    final format = DateFormat.yMMMd('en').add_Hm();
    expect(find.text(format.format(secondAt.toLocal())), findsOneWidget);
    expect(find.text(format.format(firstAt.toLocal())), findsOneWidget);
    expect(
      find.byKey(const ValueKey('insight-helped-event-12')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('insight-helped-event-11')),
      findsOneWidget,
    );

    await tapInsightKey(tester, 'insight-helped-remove-11');
    expect(store.items.single.helpedEvents.map((e) => e.id), [12]);
    expect(store.items.single.updatedAt, originalUpdated);
    expect(
      find.byKey(const ValueKey('insight-helped-event-11')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('insight-helped-event-12')),
      findsOneWidget,
    );
    expect(find.text(l.libraryHelpedRemoved), findsOneWidget);
    expect(find.text(l.libraryHelpedCount(1)), findsOneWidget);

    await tester.tap(find.text(l.libraryUndo));
    await tester.pumpAndSettle();
    final after = store.items.single;
    expect(after.helpedEvents, hasLength(2));
    expect(after.helpedEvents.last.id, 12);
    expect(after.helpedEvents.first.id, 20);
    expect(after.updatedAt, originalUpdated);
    expect(find.text(l.libraryHelpedCount(2)), findsOneWidget);
  });

  testWidgets('search lets apply without entry or rating and keeps order', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.addAll([
        syntheticInsight(
          id: 1,
          text: 'Walk idea older',
          updatedAt: DateTime.utc(2025, 1, 1),
        ),
        syntheticInsight(
          id: 2,
          text: 'Walk idea newer',
          updatedAt: DateTime.utc(2025, 1, 2),
        ),
      ]);
    final entries = FakeEntryStore();
    await pumpInsightsScreen(tester, store, entries);
    final l = localeFor(const Locale('en'));
    await tapInsightKey(tester, 'insight-search-open');
    await tester.enterText(
      find.byKey(const ValueKey('insight-search-field')),
      'walk',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-card-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-card-2')), findsOneWidget);
    final beforeOrder = (await store.readInsights()).map((e) => e.id).toList();

    await tapInsightKey(tester, 'insight-helped-1');
    final helped = store.items.firstWhere((item) => item.id == 1);
    expect(helped.helpedEvents, hasLength(1));
    expect(helped.entryId, isNull);
    expect(helped.conditions, isEmpty);
    expect(helped.updatedAt, DateTime.utc(2025, 1, 1));
    expect(store.items.firstWhere((item) => item.id == 2).helpedEvents, isEmpty);
    expect(entries.items, isEmpty);
    expect(
      (await store.readInsights()).map((e) => e.id).toList(),
      beforeOrder,
    );
    expect(find.byKey(const ValueKey('insight-helped-count-1')), findsOneWidget);
    expect(find.text(l.libraryHelpedAdded), findsOneWidget);
  });

  testWidgets('trashed detail keeps marks read-only and restore preserves them', (
    tester,
  ) async {
    final stored = InsightHelpedEvent(
      id: 31,
      insightId: 4,
      at: DateTime.utc(2025, 2, 2, 12),
    );
    final store = FakeInsightStore()
      ..items.add(
        syntheticInsight(
          id: 4,
          text: 'Trashed with history',
          trashedAt: DateTime.utc(2025, 2, 3),
          helpedEvents: [stored],
        ),
      );
    await pumpInsightsScreen(tester, store, FakeEntryStore());

    await tapInsightKey(tester, 'insight-trash-open');
    await tapInsightKey(tester, 'insight-card-4');
    expect(find.byKey(const ValueKey('insight-detail-helped')), findsNothing);
    expect(find.byKey(const ValueKey('insight-helped-history')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('insight-helped-remove-31')),
      findsNothing,
    );

    await tapInsightKey(tester, 'insight-detail-restore');
    await tapInsightKey(tester, 'insight-card-4');
    expect(find.byKey(const ValueKey('insight-detail-helped')), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-helped-history')), findsOneWidget);
    expect(store.items.single.helpedEvents, [stored]);
  });

  testWidgets('detail helped adds a dated event and keeps updatedAt', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.add(
        syntheticInsight(
          id: 7,
          text: 'Detail helped thought',
          updatedAt: DateTime.utc(2024, 11, 5),
        ),
      );
    final originalUpdated = store.items.single.updatedAt;
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    final l = localeFor(const Locale('en'));
    await tapInsightKey(tester, 'insight-tab-unassigned');
    await tapInsightKey(tester, 'insight-card-7');
    await tapInsightKey(tester, 'insight-detail-helped');

    final events = store.items.single.helpedEvents;
    expect(events, hasLength(1));
    expect(events.single.at, store.now);
    expect(store.items.single.updatedAt, originalUpdated);
    expect(find.text(l.libraryHelpedCount(1)), findsOneWidget);
    expect(
      find.text(
        DateFormat.yMMMd('en').add_Hm().format(store.now.toLocal()),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('insight-helped-event-1')), findsOneWidget);
  });

  testWidgets('delete confirms, keeps entry, moves to trash and undo restores', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.add(
        syntheticInsight(
          id: 8,
          text: 'Thought to trash',
          conditions: const [InsightCondition('mood', 0, 3)],
          entryId: 5,
        ),
      );
    final entries = FakeEntryStore()
      ..items[5] = syntheticEntry(id: 5, note: 'Kept entry');
    await pumpInsightsScreen(tester, store, entries);
    final l = localeFor(const Locale('en'));

    await tapInsightKey(tester, 'insight-card-8');
    await tapInsightKey(tester, 'insight-detail-delete');
    expect(find.text(l.libraryDeleteTitle), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-detail-screen')), findsOneWidget);
    expect(store.items.single.trashedAt, isNull);

    await tapInsightKey(tester, 'insight-detail-delete');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(l.moveToTrash),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
    expect(store.items.single.trashedAt, isNotNull);
    expect(store.items.single.entryId, 5);
    expect(store.items.single.conditions, const [InsightCondition('mood', 0, 3)]);
    expect(entries.items.containsKey(5), isTrue);
    expect(find.text(l.libraryTrashMoved), findsOneWidget);

    await tester.tap(find.text(l.libraryUndo));
    await tester.pumpAndSettle();
    expect(store.items.single.trashedAt, isNull);
    expect(store.items.single.entryId, 5);
    expect(find.text('Thought to trash'), findsOneWidget);
  });

  testWidgets('linked entry read error retries and later missing link stays', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.add(
        syntheticInsight(
          id: 6,
          text: 'Thought with linked entry',
          entryId: 42,
        ),
      );
    final entries = FakeEntryStore()
      ..failById = true
      ..items[42] = syntheticEntry(id: 42, note: 'Recovered entry');
    final entryChanges = ValueNotifier<int>(0);
    await pumpInsightsScreen(
      tester,
      store,
      entries,
      entryChanges: entryChanges,
    );
    final l = localeFor(const Locale('en'));

    await tapInsightKey(tester, 'insight-tab-unassigned');
    await tapInsightKey(tester, 'insight-card-6');
    expect(find.text(l.libraryLinkedEntryError), findsOneWidget);
    entries.failById = false;
    await tapInsightKey(tester, 'insight-entry-retry');
    expect(find.byKey(const ValueKey('insight-entry-link')), findsOneWidget);
    expect(find.textContaining('Recovered entry'), findsOneWidget);

    entries.items.remove(42);
    entryChanges.value++;
    await tester.pumpAndSettle();
    expect(find.text(l.libraryLinkedEntryMissingTitle), findsOneWidget);
    expect(store.items.single.entryId, 42);
  });
}
