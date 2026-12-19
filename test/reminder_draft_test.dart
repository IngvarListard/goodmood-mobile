import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/insights/insight_detail_screen.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/main.dart';

import 'widget_test.dart' as helpers;

void main() {
  testWidgets('stale insight reminder does not replace a dirty draft', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 19, 10, 30);
    final today = DateUtils.dateOnly(now);
    final entries = helpers.FakeStore()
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
    final insights = helpers.FakeInsightStore()
      ..items.add(
        SavedInsight(
          id: 1,
          text: 'Synthetic advice',
          conditions: const [InsightCondition('mood', 4, 6)],
          createdAt: today,
          updatedAt: today,
          trashedAt: null,
          helpedEvents: const [],
          context: null,
          category: null,
          advice: const [],
          entryId: null,
          identity: null,
          stateLabel: null,
          periodLabel: null,
        ),
      );
    final dismissal = helpers.FakeInsightDismissalStore();
    final launches = StreamController<String>.broadcast();
    addTearDown(launches.close);

    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => entries,
        insightStore: insights,
        insightDismissalStore: dismissal,
        now: () => now,
        reminderLaunches: launches.stream,
      ),
    );
    await tester.pumpAndSettle();

    dismissal.pendingRead = Completer<void>();
    launches.add('insight');
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('root-new-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-entry')));
    await tester.pumpAndSettle();
    await tester.enterText(helpers.entryField('Note'), 'Synthetic draft');
    await tester.pump();

    dismissal.pendingRead!.complete();
    dismissal.pendingRead = null;
    await tester.pumpAndSettle();

    expect(find.byType(EntryForm), findsOneWidget);
    expect(find.byType(InsightDetail), findsNothing);
    expect(find.text('Synthetic draft'), findsOneWidget);
    expect(find.text('Discard this entry?'), findsNothing);
  });

  testWidgets('insight reminder tap opens fresh exact match without rotating', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 19, 10, 30);
    final today = DateUtils.dateOnly(now);
    final entries = helpers.FakeStore()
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
    final insights = helpers.FakeInsightStore()
      ..items.add(
        SavedInsight(
          id: 1,
          text: 'Synthetic tap advice',
          conditions: const [InsightCondition('mood', 4, 6)],
          createdAt: today,
          updatedAt: today,
          trashedAt: null,
          helpedEvents: const [],
          context: null,
          category: null,
          advice: const [],
          entryId: null,
          identity: null,
          stateLabel: null,
          periodLabel: null,
        ),
      );
    final dismissal = helpers.FakeInsightDismissalStore();
    final launches = StreamController<String>.broadcast();
    addTearDown(launches.close);
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => entries,
        insightStore: insights,
        insightDismissalStore: dismissal,
        now: () => now,
        reminderLaunches: launches.stream,
      ),
    );
    await tester.pumpAndSettle();
    // The feed carousel records its real first display; move away and clear
    // it so only the reminder tap could write rotation.
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    insights.rotation.clear();
    insights.lastShown.clear();
    launches.add('insight');
    await tester.pumpAndSettle();
    expect(find.byType(InsightDetail), findsOneWidget);
    expect(find.text('Synthetic tap advice'), findsOneWidget);
    expect(insights.rotation, isEmpty);
    expect(insights.lastShown, isEmpty);
  });

  testWidgets('insight reminder tap stays silent when hidden or near only', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 19, 10, 30);
    final today = DateUtils.dateOnly(now);
    final entries = helpers.FakeStore()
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
    final insights = helpers.FakeInsightStore()
      ..items.add(
        SavedInsight(
          id: 1,
          text: 'Synthetic hidden advice',
          conditions: const [InsightCondition('mood', 4, 6)],
          createdAt: today,
          updatedAt: today,
          trashedAt: null,
          helpedEvents: const [],
          context: null,
          category: null,
          advice: const [],
          entryId: null,
          identity: null,
          stateLabel: null,
          periodLabel: null,
        ),
      )
      ..items.add(
        SavedInsight(
          id: 2,
          text: 'Synthetic near advice',
          conditions: const [InsightCondition('mood', 6, 8)],
          createdAt: today,
          updatedAt: today,
          trashedAt: null,
          helpedEvents: const [],
          context: null,
          category: null,
          advice: const [],
          entryId: null,
          identity: null,
          stateLabel: null,
          periodLabel: null,
        ),
      );
    final dismissal = helpers.FakeInsightDismissalStore();
    await dismissal.hideCard(1, today);
    final launches = StreamController<String>.broadcast();
    addTearDown(launches.close);
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async => entries,
        insightStore: insights,
        insightDismissalStore: dismissal,
        now: () => now,
        reminderLaunches: launches.stream,
      ),
    );
    await tester.pumpAndSettle();
    launches.add('insight');
    await tester.pumpAndSettle();
    expect(find.byType(InsightDetail), findsNothing);
    expect(insights.rotation, isEmpty);
  });
}
