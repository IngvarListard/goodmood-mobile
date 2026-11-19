import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter_test/flutter_test.dart';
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
      await tester.tap(find.text('New entry'));
      await tester.pumpAndSettle();
      final scroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      for (final pair in [
        ('Mood (0–10)', '0'),
        ('Energy (0–10)', '10'),
        ('Anxiety (0–10)', '5'),
      ]) {
        final field = find.widgetWithText(TextFormField, pair.$1);
        await tester.scrollUntilVisible(field, 150, scrollable: scroll);
        await tester.enterText(field, pair.$2);
      }
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Note'),
        250,
        scrollable: scroll,
      );
      const note = '<synthetic> offline literal text';
      await tester.enterText(find.widgetWithText(TextFormField, 'Note'), note);
      await tester.scrollUntilVisible(
        find.text('Save'),
        250,
        scrollable: scroll,
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Mood: 0'));
      await tester.pumpAndSettle();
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
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final repository = await EntryRepository.open(databasePath: dbPath);
      final rows = await repository.readAll();
      expect(rows, hasLength(1));
      expect(rows.single.entry.note, note);
      await repository.close();
      await deleteDatabase(dbPath);
    },
  );
}
