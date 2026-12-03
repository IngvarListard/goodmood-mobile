import 'dart:io';

import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

const _captureScreenshots = bool.fromEnvironment('CAPTURE_HISTORY_SCREENSHOTS');

Future<void> _capture(
  IntegrationTestWidgetsFlutterBinding binding,
  String name,
) async {
  final directory = await getDatabasesPath();
  final output = File(path.join(directory, 'history-capture-$name.png'));
  await output.writeAsBytes(await binding.takeScreenshot(name));
  // ignore: avoid_print
  print('HISTORY_CAPTURE ${output.path}');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'scrolling loads whole local-history days in order and opens details',
    (tester) async {
      final dbPath = path.join(
        await getDatabasesPath(),
        'synthetic_history_${DateTime.now().microsecondsSinceEpoch}.db',
      );
      final today = DateUtils.dateOnly(DateTime.now());
      final expectedNotes = <String>[];

      try {
        final seed = await EntryRepository.open(databasePath: dbPath);
        for (var day = 15; day >= 0; day--) {
          final date = DateTime(today.year, today.month, today.day - day);
          final count = day == 0 ? 3 : 2;
          for (var entry = 0; entry < count; entry++) {
            final note = switch ((day, entry)) {
              (0, 0) => 'capture-compact-card',
              (0, 1) => 'capture-full-card',
              (0, 2) => 'capture-historical-card',
              _ => 'history-day-$day-entry-$entry',
            };
            await seed.create(
              Entry(
                date: date,
                ratings: {
                  'mood': entry == 0 && day == 0 ? 10 : 4 + entry,
                  'energy': 6,
                  'anxiety': 2,
                  if (entry == 1 && day == 0) ...{'focus': 7, 'aggression': 3},
                },
                note: entry == 0 && day == 0 ? null : note,
                eventMinuteOfDay: entry == 1 && day == 0 ? 9 * 60 + 25 : null,
                historicalEventPeriod: entry == 2 && day == 0
                    ? 'morning'
                    : null,
              ),
              savedAt: DateTime(today.year, today.month, today.day, 12, entry),
            );
            if (entry != 0 || day != 0) expectedNotes.insert(0, note);
          }
        }
        await seed.close();

        if (_captureScreenshots) {
          await binding.convertFlutterSurfaceToImage();
        }
        await tester.pumpWidget(
          GoodMoodApp(
            openStore: () => EntryRepository.open(databasePath: dbPath),
          ),
        );
        await tester.pumpAndSettle();

        if (_captureScreenshots) {
          await _capture(binding, 'before-paging');
        }

        expect(find.byType(HistoryScreen), findsOneWidget);
        expect(find.text('Load more'), findsNothing);
        final scrollable = find
            .descendant(
              of: find.byType(HistoryScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        var previousOffset = 0.0;
        for (final note in expectedNotes) {
          await tester.scrollUntilVisible(
            find.text(note),
            250,
            scrollable: scrollable,
          );
          await tester.pumpAndSettle();
          final offset = tester
              .state<ScrollableState>(scrollable)
              .position
              .pixels;
          expect(
            offset,
            greaterThanOrEqualTo(previousOffset),
            reason: 'history remains newest-to-oldest at $note',
          );
          previousOffset = offset;
          expect(find.text(note), findsOneWidget);
        }
        if (_captureScreenshots) {
          await _capture(binding, 'after-paging');
        }

        expect(find.text('Load more'), findsNothing);
        final oldestNote = expectedNotes.last;
        await tester.tap(find.text(oldestNote));
        await tester.pumpAndSettle();
        expect(find.byType(EntryDetail), findsOneWidget);
        expect(find.text(oldestNote), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Снимки карточек делаем на обратном пути наверх: компактная карточка
        // ниже полной, порядок снизу вверх совместим с однонаправленным жестом
        // scrollUntilVisible (отрицательный шаг скроллит к началу ленты).
        if (_captureScreenshots) {
          final variants = [
            (
              'capture-compact-card',
              find.byWidgetPredicate(
                (widget) =>
                    widget is Text &&
                    widget.semanticsLabel?.endsWith(': 10') == true,
              ),
            ),
            ('capture-full-card', find.text('capture-full-card')),
            ('capture-historical-card', find.text('capture-historical-card')),
          ];
          for (final (name, finder) in variants) {
            await tester.scrollUntilVisible(
              finder,
              -250,
              scrollable: scrollable,
            );
            await tester.pumpAndSettle();
            await _capture(binding, name);
          }
          await _capture(binding, 'after-paging-return');
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await deleteDatabase(dbPath);
      }
    },
  );
}
