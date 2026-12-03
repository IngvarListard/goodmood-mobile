import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/insights/insights_screen.dart';
import 'package:goodmood_mobile/main.dart';

import 'widget_test.dart' as helpers;

void main() {
  testWidgets('stale insight reminder does not replace a dirty draft', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final entries = helpers.FakeStore()
      ..entries.add(
        SavedEntry(
          id: 1,
          createdAt: DateTime.now().toUtc(),
          entry: Entry(
            date: today,
            ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
            stateLabel: StateLabel.low,
          ),
        ),
      );
    final insights = helpers.FakeInsightStore()
      ..items.add(
        SavedInsight(
          id: 1,
          createdAt: today,
          updatedAt: today,
          draft: const InsightDraft(
            context: 'Synthetic context',
            category: InsightCategory.general,
            advice: ['Synthetic advice'],
            stateLabel: StateLabel.low,
          ),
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
}
