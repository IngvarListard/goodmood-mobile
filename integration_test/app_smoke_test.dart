import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity_picker.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'synthetic entry is committed to SQLite and opened from history',
    (tester) async {
      final dbPath = path.join(
        await getDatabasesPath(),
        'synthetic_ui_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () => EntryRepository.open(databasePath: dbPath),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No entries yet.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('root-new-entry')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create-entry')));
      await tester.pumpAndSettle();
      final scroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      for (final pair in [
        ('Mood (0–10)', '0'),
        ('Energy (0–10)', '10'),
        ('Anxiety (0–10)', '5'),
      ]) {
        final field = find.byKey(ValueKey(pair.$1));
        await tester.scrollUntilVisible(field, 150, scrollable: scroll);
        await tester.enterText(field, pair.$2);
      }
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('Note')),
        250,
        scrollable: scroll,
      );
      const note = '<synthetic> offline literal text';
      final noteField = find.byKey(const ValueKey('Note'));
      await tester.enterText(noteField, note);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final next = find.byKey(const ValueKey('entry-next'));
      await tester.scrollUntilVisible(next, 250, scrollable: scroll);
      expect(next.hitTestable(), findsOneWidget);
      await tester.tap(next);
      await tester.pumpAndSettle();
      final walk = find.byKey(const ValueKey('activity-1'));
      final pickerScroll = find.descendant(
        of: find.byType(ActivityPicker),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      await tester.tap(walk);
      await tester.pumpAndSettle();
      final read = find.byKey(const ValueKey('activity-10'));
      await tester.scrollUntilVisible(read, 200, scrollable: pickerScroll);
      await tester.tap(read);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('activities-save')));
      await tester.pumpAndSettle();
      expect(find.byType(HistoryScreen), findsOneWidget);
      final historyNote = find.text(note);
      await tester.scrollUntilVisible(
        historyNote,
        250,
        scrollable: find.descendant(
          of: find.byType(HistoryScreen),
          matching: find.byType(Scrollable),
        ),
      );
      expect(historyNote.hitTestable(), findsOneWidget);
      await tester.tap(historyNote);
      await tester.pumpAndSettle();
      expect(find.byType(EntryDetail), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(note),
        250,
        scrollable: find
            .descendant(
              of: find.byType(EntryDetail),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text(note), findsOneWidget);
      expect(find.textContaining('Added:'), findsOneWidget);
      final addedBefore = tester
          .widget<Text>(find.textContaining('Added:'))
          .data;
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit entry'), findsOneWidget);
      final editScroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      final moodField = find.byKey(const ValueKey('Mood (0–10)'));
      await tester.scrollUntilVisible(moodField, -250, scrollable: editScroll);
      await tester.enterText(moodField, '9');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final saveChanges = find.widgetWithText(FilledButton, 'Save changes');
      await tester.scrollUntilVisible(saveChanges, 250, scrollable: editScroll);
      await tester.pumpAndSettle();
      await tester.tap(saveChanges);
      await tester.pumpAndSettle();
      expect(find.byType(EntryDetail), findsOneWidget);
      expect(find.text('Mood: 9'), findsOneWidget);
      expect(
        tester.widget<Text>(find.textContaining('Added:')).data,
        addedBefore,
        reason: 'editing must keep the creation time',
      );
      expect(find.text(note), findsOneWidget);
      await tester.tap(find.byTooltip('Move to trash'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Move to trash'));
      await tester.pumpAndSettle();
      expect(find.text('No entries yet.'), findsOneWidget);
      await tester.tap(find.text('Trash'));
      await tester.pumpAndSettle();
      expect(find.text(note), findsOneWidget);
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('Trash is empty.'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(note), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final repository = await EntryRepository.open(databasePath: dbPath);
      final rows = await repository.readAll();
      expect(rows, hasLength(1));
      expect(rows.single.entry.note, note);
      expect(rows.single.entry.ratings['mood'], 9);
      expect(
        rows.single.activities.map(
          (activity) => (activity.id, activity.groupId),
        ),
        unorderedEquals([(1, 1), (10, 4)]),
        reason: 'SQLite must retain both links through edit and trash restore',
      );
      await repository.close();
      await deleteDatabase(dbPath);
    },
  );
}
