// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_screen.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/main.dart';

import 'widget_test.dart' as helpers;

final _en = lookupAppLocalizations(const Locale('en'));

class _EntryStore extends helpers.FakeStore {
  bool failById = false;
  final readByIdIds = <int>[];
  final dayReadCounts = <DateTime, int>{};

  @override
  Future<SavedEntry?> readById(int id) async {
    readByIdIds.add(id);
    if (failById) throw StateError('synthetic readById failure');
    return super.readById(id);
  }

  @override
  Future<List<SavedEntry>> readDay(DateTime date) {
    final key = DateTime(date.year, date.month, date.day);
    dayReadCounts[key] = (dayReadCounts[key] ?? 0) + 1;
    return super.readDay(date);
  }
}

SavedEntry _saved(
  int id,
  DateTime date, {
  required int minute,
  required Map<String, int> ratings,
  String? note,
  int? sleepMinutes,
}) => SavedEntry(
  id: id,
  createdAt: DateTime.utc(date.year, date.month, date.day, 12),
  entry: Entry(
    date: date,
    ratings: ratings,
    eventMinuteOfDay: minute,
    note: note,
    sleepMinutes: sleepMinutes,
  ),
);

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

Future<void> _pumpApp(
  WidgetTester tester,
  _EntryStore store,
  DateTime now,
) async {
  tester.view.physicalSize = const Size(480, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.platformDispatcher.localesTestValue = const [Locale('en')];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  await tester.pumpWidget(
    GoodMoodApp(openStore: () async => store, now: () => now),
  );
  await tester.pumpAndSettle();
}

Future<void> _openDayFromScreen(WidgetTester tester, DateTime date) async {
  final summary = find.byType(SummaryScreen);
  expect(summary, findsOneWidget);
  final scroll = find
      .descendant(of: summary, matching: find.byType(Scrollable))
      .first;
  final row = find.byKey(ValueKey('summary-day-${_dateKey(date)}'));
  await tester.scrollUntilVisible(row, 200, scrollable: scroll);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  expect(find.byType(DayReviewScreen), findsOneWidget);
  expect(find.byType(SummaryScreen), findsNothing);
}

Future<void> _openDayFromTab(WidgetTester tester, DateTime date) async {
  await tester.tap(find.text(_en.summary).last);
  await tester.pumpAndSettle();
  await _openDayFromScreen(tester, date);
}

Future<void> _openDayFromPreview(WidgetTester tester, DateTime date) async {
  final preview = find.byKey(const ValueKey('summary-preview-chart'));
  expect(preview, findsOneWidget);
  await tester.tap(preview);
  await tester.pumpAndSettle();
  await _openDayFromScreen(tester, date);
}

Future<void> _selectChartMinute(WidgetTester tester, int minute) async {
  final target = find.byKey(const ValueKey('day-review-chart-target'));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  final rect = tester.getRect(target);
  final x = 9 + (rect.width - 18) * minute / 1440;
  await tester.tapAt(Offset(rect.left + x, rect.center.dy));
  await tester.pumpAndSettle();
}

Finder _dayPageScroll() => find
    .descendant(
      of: find.byType(DayReviewScreen),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

Future<void> _tapTimelineEntry(WidgetTester tester, int id) async {
  final row = find.byKey(ValueKey('day-review-entry-$id'));
  await tester.scrollUntilVisible(row, 250, scrollable: _dayPageScroll());
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

Future<void> _expectChosenDetail(
  WidgetTester tester, {
  required String note,
  required String otherNote,
  required String ratingLine,
  String? sleepLine,
}) async {
  expect(find.byType(EntryDetail), findsOneWidget);
  expect(find.byType(EntryForm), findsNothing);
  expect(
    find.descendant(
      of: find.byType(EntryDetail),
      matching: find.text(_en.edit),
    ),
    findsOneWidget,
  );
  final scroll = find
      .descendant(
        of: find.byType(EntryDetail),
        matching: find.byType(Scrollable),
      )
      .first;
  final noteFinder = find.descendant(
    of: find.byType(EntryDetail),
    matching: find.text(note),
  );
  await tester.scrollUntilVisible(noteFinder, 200, scrollable: scroll);
  await tester.pumpAndSettle();
  expect(noteFinder, findsOneWidget);
  expect(
    find.descendant(
      of: find.byType(EntryDetail),
      matching: find.text(otherNote),
    ),
    findsNothing,
  );
  expect(
    find.descendant(
      of: find.byType(EntryDetail),
      matching: find.text(ratingLine),
    ),
    findsOneWidget,
  );
  if (sleepLine != null) {
    expect(
      find.descendant(
        of: find.byType(EntryDetail),
        matching: find.text(sleepLine),
      ),
      findsOneWidget,
    );
  }
  expect(find.byType(EntryForm), findsNothing);
}

void main() {
  testWidgets(
    'summary preview chart path opens the chosen duplicate-minute entry by ID with fresh full detail',
    (tester) async {
      // SummaryPreview opens SummaryScreen with the system clock, so this route
      // uses the current civil day while all other tests keep a fixed clock.
      final date = DateUtils.dateOnly(DateTime.now());
      final now = DateTime(date.year, date.month, date.day, 12);
      final store = _EntryStore()
        ..entries.addAll([
          _saved(
            1,
            date,
            minute: 600,
            ratings: const {'mood': 9, 'energy': 1},
            note: 'First same-minute entry note',
          ),
          _saved(
            2,
            date,
            minute: 600,
            ratings: const {'mood': 3, 'energy': 8},
            note: 'Second same-minute entry old note',
            sleepMinutes: 450,
          ),
        ]);
      await _pumpApp(tester, store, now);
      await _openDayFromPreview(tester, date);

      // The day page still holds the row snapshot; the detail must read the
      // chosen ID fresh instead of substituting that snapshot or another row.
      final freshNote =
          'Fresh full note for the chosen second entry, long enough to show '
          'completely in detail rather than only as a timeline snippet.';
      final index = store.entries.indexWhere((entry) => entry.id == 2);
      store.entries[index] = _saved(
        2,
        date,
        minute: 600,
        ratings: const {'mood': 4, 'energy': 9},
        note: freshNote,
        sleepMinutes: 450,
      );
      final readsBefore = store.dayReadCounts[date]!;

      await _selectChartMinute(tester, 600);
      expect(
        find.byKey(const ValueKey('day-review-selection-entry-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('day-review-selection-entry-2')),
        findsOneWidget,
      );
      final openSelected = find.byKey(
        const ValueKey('day-review-open-selected'),
      );
      await tester.ensureVisible(openSelected);
      await tester.pumpAndSettle();
      await tester.tap(openSelected);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('day-review-entry-chooser')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('day-review-choose-entry-2')));
      await tester.pumpAndSettle();

      final sleepLine = '${_en.sleep}: ${_en.sleepDuration(7, 30)}';
      await _expectChosenDetail(
        tester,
        note: freshNote,
        otherNote: 'First same-minute entry note',
        ratingLine: '${_en.energy}: 9',
        sleepLine: sleepLine,
      );
      expect(store.readByIdIds.last, 2);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(store.dayReadCounts[date], readsBefore);
    },
  );

  testWidgets(
    'summary tab timeline path opens the matching duplicate-minute entry without editing',
    (tester) async {
      final date = DateTime(2026, 12, 16);
      final now = DateTime(2026, 12, 16, 12);
      final store = _EntryStore()
        ..entries.addAll([
          _saved(
            1,
            date,
            minute: 600,
            ratings: const {'mood': 7, 'energy': 5},
            note: 'Timeline chosen first note',
          ),
          _saved(
            2,
            date,
            minute: 600,
            ratings: const {'mood': 2, 'energy': 9},
            note: 'Timeline other second note',
          ),
        ]);
      await _pumpApp(tester, store, now);
      await _openDayFromTab(tester, date);
      final readsBefore = store.dayReadCounts[date]!;

      await _tapTimelineEntry(tester, 1);

      await _expectChosenDetail(
        tester,
        note: 'Timeline chosen first note',
        otherNote: 'Timeline other second note',
        ratingLine: '${_en.mood}: 7',
      );
      expect(store.readByIdIds.last, 1);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(store.dayReadCounts[date], readsBefore);
    },
  );

  for (final trashed in [false, true]) {
    testWidgets(
      '${trashed ? 'trashed' : 'missing'} entry shows unavailable without edit and refreshes the day',
      (tester) async {
        final date = DateTime(2026, 12, 16);
        final now = DateTime(2026, 12, 16, 12);
        final store = _EntryStore()
          ..entries.addAll([
            _saved(
              10,
              date,
              minute: 600,
              ratings: const {'mood': 6, 'energy': 4},
              note: 'Stale entry that disappears',
            ),
            _saved(
              11,
              date,
              minute: 600,
              ratings: const {'mood': 5, 'energy': 6},
              note: 'Still active entry',
            ),
          ]);
        await _pumpApp(tester, store, now);
        await _openDayFromTab(tester, date);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('day-review-entry-10')),
          250,
          scrollable: _dayPageScroll(),
        );
        await tester.pumpAndSettle();

        if (trashed) {
          await store.moveToTrash(10);
        } else {
          store.entries.removeWhere((entry) => entry.id == 10);
        }

        await tester.tap(find.byKey(const ValueKey('day-review-entry-10')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('day-review-entry-unavailable')),
          findsOneWidget,
        );
        expect(find.text(_en.dayReviewEntryMissingTitle), findsOneWidget);
        expect(find.text(_en.dayReviewEntryMissingText), findsOneWidget);
        expect(find.byType(EntryDetail), findsNothing);
        expect(find.byType(EntryForm), findsNothing);
        expect(find.text(_en.edit), findsNothing);
        expect(store.readByIdIds.last, 10);

        await tester.pageBack();
        await tester.pumpAndSettle();

        expect(find.byType(DayReviewScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('day-review-entry-10')), findsNothing);
        expect(
          find.byKey(const ValueKey('day-review-entry-11')),
          findsOneWidget,
        );
        expect(find.text(_en.dayReviewEntryCount(1)), findsOneWidget);
      },
    );
  }

  testWidgets(
    'read failure shows a distinct retry instead of missing and then opens the same ID',
    (tester) async {
      final date = DateTime(2026, 12, 16);
      final now = DateTime(2026, 12, 16, 12);
      final store = _EntryStore()
        ..entries.add(
          _saved(
            21,
            date,
            minute: 720,
            ratings: const {'mood': 8, 'energy': 2},
            note: 'Retry load full note',
          ),
        );
      await _pumpApp(tester, store, now);
      await _openDayFromTab(tester, date);
      final readsBefore = store.dayReadCounts[date]!;

      store.failById = true;
      await _tapTimelineEntry(tester, 21);

      expect(
        find.byKey(const ValueKey('day-review-entry-error')),
        findsOneWidget,
      );
      expect(find.text(_en.historyError), findsOneWidget);
      expect(find.text(_en.dayReviewEntryMissingTitle), findsNothing);
      expect(
        find.byKey(const ValueKey('day-review-entry-retry')),
        findsOneWidget,
      );
      expect(find.byType(EntryDetail), findsNothing);

      store.failById = false;
      await tester.tap(find.byKey(const ValueKey('day-review-entry-retry')));
      await tester.pumpAndSettle();

      await _expectChosenDetail(
        tester,
        note: 'Retry load full note',
        otherNote: 'unrelated note',
        ratingLine: '${_en.mood}: 8',
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('day-review-entry-21')), findsOneWidget);
      expect(store.dayReadCounts[date], readsBefore);
    },
  );
}
