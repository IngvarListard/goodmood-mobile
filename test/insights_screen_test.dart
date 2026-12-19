// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';

import 'support/library_ui_fakes.dart';

void main() {
  testWidgets('library switches tabs by tap and horizontal swipe', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.addAll([
        syntheticInsight(
          id: 1,
          text: 'Assigned synthetic thought',
          conditions: const [InsightCondition('mood', 0, 3)],
          updatedAt: DateTime.utc(2025, 1, 2),
        ),
        syntheticInsight(
          id: 2,
          text: 'Unassigned synthetic thought',
          updatedAt: DateTime.utc(2025, 1, 1),
        ),
      ]);
    await pumpInsightsScreen(tester, store, FakeEntryStore());

    expect(find.text('Assigned synthetic thought'), findsOneWidget);
    expect(find.text('Unassigned synthetic thought'), findsNothing);
    expect(find.textContaining('0–3'), findsOneWidget);

    await tapInsightKey(tester, 'insight-tab-unassigned');
    expect(find.text('Unassigned synthetic thought'), findsOneWidget);
    expect(find.text('Assigned synthetic thought'), findsNothing);

    await tapInsightKey(tester, 'insight-tab-assigned');
    expect(find.text('Assigned synthetic thought'), findsOneWidget);

    await tester.drag(
      find.byKey(const ValueKey('insight-card-1')),
      const Offset(-260, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unassigned synthetic thought'), findsOneWidget);
    expect(find.text('Assigned synthetic thought'), findsNothing);

    await tester.drag(
      find.byKey(const ValueKey('insight-card-2')),
      const Offset(260, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('Assigned synthetic thought'), findsOneWidget);
    expect(find.text('Unassigned synthetic thought'), findsNothing);
  });

  testWidgets('search covers both tabs, excludes trash, and clear returns tab', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.addAll([
        syntheticInsight(
          id: 1,
          text: 'Morning walk helps me',
          conditions: const [InsightCondition('mood', 0, 3)],
        ),
        syntheticInsight(id: 2, text: 'Evening walk note'),
        syntheticInsight(
          id: 3,
          text: 'Deleted walk secret',
          trashedAt: DateTime.utc(2025, 1, 5),
        ),
      ]);
    await pumpInsightsScreen(tester, store, FakeEntryStore());

    await tapInsightKey(tester, 'insight-tab-unassigned');
    expect(find.text('Evening walk note'), findsOneWidget);

    await tapInsightKey(tester, 'insight-search-open');
    await tester.enterText(
      find.byKey(const ValueKey('insight-search-field')),
      '  walk   ',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-card-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-card-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-card-3')), findsNothing);
    expect(find.byKey(const ValueKey('insight-search-count')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('insight-search-field')),
      'secret',
    );
    await tester.pumpAndSettle();
    final l = localeFor(const Locale('en'));
    expect(find.text(l.insightSearchEmptyTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-search-empty-clear')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('insight-search-field')),
      'walk helps',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-card-1')), findsOneWidget);
    await tapInsightKey(tester, 'insight-search-clear');
    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-card-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-card-1')), findsNothing);
  });

  testWidgets('library trash lists deleted thoughts and restore returns to tab', (
    tester,
  ) async {
    final helped = [
      InsightHelpedEvent(
        id: 9,
        insightId: 2,
        at: DateTime.utc(2025, 1, 6, 12),
      ),
    ];
    final store = FakeInsightStore()
      ..items.addAll([
        syntheticInsight(id: 1, text: 'Active thought'),
        syntheticInsight(
          id: 2,
          text: 'Trashed assigned thought',
          conditions: const [InsightCondition('mood', 4, 6)],
          trashedAt: DateTime.utc(2025, 1, 7),
          helpedEvents: helped,
        ),
        syntheticInsight(
          id: 3,
          text: 'Trashed unassigned thought',
          trashedAt: DateTime.utc(2025, 1, 8),
        ),
      ]);
    await pumpInsightsScreen(tester, store, FakeEntryStore());

    await tapInsightKey(tester, 'insight-trash-open');
    expect(find.byKey(const ValueKey('insight-trash-screen')), findsOneWidget);
    expect(find.text('Trashed assigned thought'), findsOneWidget);
    expect(find.text('Trashed unassigned thought'), findsOneWidget);
    expect(find.text('Active thought'), findsNothing);

    await tapInsightKey(tester, 'insight-card-2');
    expect(find.byKey(const ValueKey('insight-detail-screen')), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-detail-restore')), findsOneWidget);
    await tapInsightKey(tester, 'insight-detail-restore');

    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
    expect(find.text('Trashed assigned thought'), findsOneWidget);
    final restored = store.items.firstWhere((item) => item.id == 2);
    expect(restored.trashedAt, isNull);
    expect(restored.conditions, const [InsightCondition('mood', 4, 6)]);
    expect(restored.helpedEvents, helped);

    await tapInsightKey(tester, 'insight-trash-open');
    await tapInsightKey(tester, 'insight-card-3');
    await tapInsightKey(tester, 'insight-detail-restore');
    expect(find.byKey(const ValueKey('insight-tab-unassigned')), findsOneWidget);
    expect(find.text('Trashed unassigned thought'), findsOneWidget);
    expect(find.text('Trashed assigned thought'), findsNothing);
  });

  testWidgets('empty library offers creation and empty tab offers switch', (
    tester,
  ) async {
    final emptyStore = FakeInsightStore();
    await pumpInsightsScreen(tester, emptyStore, FakeEntryStore());
    final l = localeFor(const Locale('en'));
    expect(find.text(l.libraryEmptyTitle), findsOneWidget);
    expect(find.text(l.libraryEmptyText), findsOneWidget);
    await tapInsightKey(tester, 'insight-empty-create');
    expect(find.byKey(const ValueKey('insight-form-screen')), findsOneWidget);

    final store = FakeInsightStore()
      ..items.add(syntheticInsight(id: 5, text: 'Only unassigned'));
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    expect(find.text(l.libraryEmptyAssignedTitle), findsOneWidget);
    await tapInsightKey(tester, 'insight-go-unassigned');
    expect(find.text('Only unassigned'), findsOneWidget);
  });

  testWidgets('quick conditions cancel keeps data and save moves tab', (
    tester,
  ) async {
    final store = FakeInsightStore()
      ..items.add(
        syntheticInsight(
          id: 4,
          text: null,
          context: 'Legacy context',
          advice: const ['Legacy advice'],
          category: InsightCategory.general,
          identity: 'Legacy identity',
          conditions: const [InsightCondition('mood', 4, 6)],
        ),
      );
    await pumpInsightsScreen(tester, store, FakeEntryStore());

    await tapInsightKey(tester, 'insight-card-conditions-4');
    expect(
      find.byKey(const ValueKey('conditions-editor-screen')),
      findsOneWidget,
    );
    await tapInsightKey(tester, 'condition-cancel');
    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
    expect(store.conditionsCalls, 0);

    await tapInsightKey(tester, 'insight-card-conditions-4');
    await tapInsightKey(tester, 'condition-remove-mood');
    await tapInsightKey(tester, 'condition-save');
    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
    expect(store.conditionsCalls, 1);
    final updated = store.items.single;
    expect(updated.conditions, isEmpty);
    expect(updated.text, isNull);
    expect(updated.context, 'Legacy context');
    expect(updated.advice, const ['Legacy advice']);
    expect(updated.identity, 'Legacy identity');
    expect(find.textContaining('Legacy context'), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-tab-unassigned')), findsOneWidget);
  });

  testWidgets('library read error offers retry without losing context', (
    tester,
  ) async {
    final store = FakeInsightStore()..failRead = true;
    await pumpInsightsScreen(tester, store, FakeEntryStore());
    final l = localeFor(const Locale('en'));
    expect(find.text(l.libraryReadError), findsOneWidget);

    store.failRead = false;
    store.items.add(
      syntheticInsight(
        id: 1,
        text: 'Recovered thought',
        conditions: const [InsightCondition('mood', 0, 3)],
      ),
    );
    await tester.tap(find.text(l.retry));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);
    expect(find.text('Recovered thought'), findsOneWidget);
  });

  for (final locale in const [Locale('en'), Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets('320dp library/search/detail/trash $locale $brightness', (
        tester,
      ) async {
        final longText =
            'Synthetic long thought ${'without any convenient break ' * 30}';
        final store = FakeInsightStore()
          ..items.addAll([
            syntheticInsight(
              id: 1,
              text: longText,
              conditions: const [
                InsightCondition('mood', 0, 3),
                InsightCondition('custom', 7, 10),
              ],
              helpedEvents: [
                InsightHelpedEvent(
                  id: 1,
                  insightId: 1,
                  at: DateTime.utc(2025, 1, 6, 23, 59),
                ),
              ],
            ),
            syntheticInsight(
              id: 2,
              text: 'Synthetic deleted thought ${'text ' * 30}',
              conditions: const [InsightCondition('energy', 4, 6)],
              trashedAt: DateTime.utc(2025, 1, 7),
            ),
          ]);
        var matchesOpened = 0;
        await pumpInsightsScreen(
          tester,
          store,
          FakeEntryStore(),
          locale: locale,
          brightness: brightness,
          size: const Size(320, 700),
          onOpenMatches: () => matchesOpened++,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('insight-open-matches')),
          findsOneWidget,
        );
        await tapInsightKey(tester, 'insight-open-matches');
        expect(matchesOpened, 1);
        expect(tester.takeException(), isNull);

        await tapInsightKey(tester, 'insight-card-1');
        expect(
          find.byKey(const ValueKey('insight-detail-screen')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tapInsightKey(tester, 'insight-detail-back');
        expect(find.byKey(const ValueKey('insight-library-screen')), findsOneWidget);

        await tapInsightKey(tester, 'insight-search-open');
        await tester.enterText(
          find.byKey(const ValueKey('insight-search-field')),
          'convenient',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('insight-card-1')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tapInsightKey(tester, 'insight-search-clear');

        await tapInsightKey(tester, 'insight-trash-open');
        expect(find.byKey(const ValueKey('insight-trash-screen')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tapInsightKey(tester, 'insight-trash-back');
      });
    }
  }
}
