// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity.dart';
import 'package:goodmood_mobile/entries/day_review_screen.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:intl/intl.dart';

import 'widget_test.dart' as helpers;

final _en = lookupAppLocalizations(const Locale('en'));

class _EntryStore extends helpers.FakeStore {
  bool failById = false;
  bool failByIdAfterUpdate = false;
  final readByIdIds = <int>[];
  final dayReadCounts = <DateTime, int>{};

  @override
  Future<SavedEntry> update(SavedEntry saved, Entry entry) async {
    final updated = await super.update(saved, entry);
    if (failByIdAfterUpdate) failById = true;
    return updated;
  }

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
  int? minute,
  required Map<String, int> ratings,
  String? note,
  int? sleepMinutes,
  DateTime? createdAt,
  String? historicalCreatedAt,
  List<Activity> activities = const [],
  String? historicalPeriod,
}) => SavedEntry(
  id: id,
  createdAt: createdAt ?? DateTime.utc(date.year, date.month, date.day, 12),
  historicalCreatedAt: historicalCreatedAt,
  entry: Entry(
    date: date,
    ratings: ratings,
    eventMinuteOfDay: minute,
    note: note,
    sleepMinutes: sleepMinutes,
    historicalEventPeriod: historicalPeriod,
  ),
  activities: activities,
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

String _dateTitleFor(DateTime date) => DateFormat.MMMMd('en').format(date);

String _summaryDate(DateTime date) => DateFormat.yMMMd('en').format(date);

String _dayDateTitle(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('day-review-date-title')))
    .data!;

Finder _dayPage(DateTime date) =>
    find.byKey(ValueKey('day-review-page-${_dateKey(date)}'));

Finder _field(String label) => find.byKey(ValueKey(label));

Finder _formScroll() => find
    .descendant(of: find.byType(EntryForm), matching: find.byType(Scrollable))
    .first;

Finder _detailScroll() => find
    .descendant(of: find.byType(EntryDetail), matching: find.byType(Scrollable))
    .first;

Finder _summaryScroll() => find
    .descendant(
      of: find.byType(SummaryScreen),
      matching: find.byType(Scrollable),
    )
    .first;

ScrollPosition _summaryPosition(WidgetTester tester) =>
    tester.state<ScrollableState>(_summaryScroll()).position;

bool _scaleSelected(WidgetTester tester, String id) => tester
    .widget<FilterChip>(
      find.descendant(
        of: find.byKey(ValueKey('day-review-scale-$id')),
        matching: find.byType(FilterChip),
      ),
    )
    .selected;

String _formatEventTime(BuildContext context, int minute) {
  final material = MaterialLocalizations.of(context);
  return material.formatTimeOfDay(
    TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

Future<void> _enterRating(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = _field(label);
  await tester.scrollUntilVisible(field, 150, scrollable: _formScroll());
  await tester.pumpAndSettle();
  await tester.enterText(field, value);
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
}

Future<void> _enterNote(WidgetTester tester, String text) async {
  final note = _field(_en.note);
  await tester.scrollUntilVisible(note, 200, scrollable: _formScroll());
  await tester.pumpAndSettle();
  await tester.enterText(note, text);
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
}

Future<void> _pickEventTime(WidgetTester tester, int hour, int minute) async {
  final timeButton = find.byKey(const ValueKey('event-time'));
  await tester.ensureVisible(timeButton);
  await tester.pumpAndSettle();
  await tester.tap(timeButton);
  await tester.pumpAndSettle();
  expect(find.byType(TimePickerDialog), findsOneWidget);
  await tester.tap(find.byTooltip('Switch to text input mode'));
  await tester.pumpAndSettle();
  final fields = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextFormField),
  );
  expect(fields, findsNWidgets(2));
  await tester.enterText(fields.at(0), hour.toString());
  await tester.enterText(fields.at(1), minute.toString().padLeft(2, '0'));
  await tester.pump();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

Future<void> _pickEntryDate(WidgetTester tester, DateTime date) async {
  final dateButton = find.byKey(const ValueKey('event-date'));
  await tester.ensureVisible(dateButton);
  await tester.pumpAndSettle();
  await tester.tap(dateButton);
  await tester.pumpAndSettle();
  expect(find.byType(DatePickerDialog), findsOneWidget);
  final day = find.descendant(
    of: find.byType(CalendarDatePicker),
    matching: find.text('${date.day}'),
  );
  expect(day, findsWidgets);
  await tester.tap(day.last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

Future<void> _saveEntryChanges(WidgetTester tester) async {
  final save = find.widgetWithText(FilledButton, _en.saveChanges);
  await tester.scrollUntilVisible(save, 250, scrollable: _formScroll());
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

Future<void> _scrollDetailTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _detailScroll());
  await tester.pumpAndSettle();
}

Future<void> _expectDetailText(WidgetTester tester, String text) async {
  final target = find.descendant(
    of: find.byType(EntryDetail),
    matching: find.text(text),
  );
  await _scrollDetailTo(tester, target);
  expect(target, findsOneWidget);
}

Future<void> _expectSummaryDay(
  WidgetTester tester, {
  required DateTime date,
  required int count,
  required String mood,
}) async {
  _summaryPosition(tester).jumpTo(0);
  await tester.pump();
  final key = _dateKey(date);
  final row = find.byKey(ValueKey('summary-day-$key'));
  await tester.scrollUntilVisible(row, 200, scrollable: _summaryScroll());
  await tester.pumpAndSettle();
  expect(
    tester.widget<Text>(find.byKey(ValueKey('summary-day-count-$key'))).data,
    '$count',
  );
  final moodCell = find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        widget.semanticsLabel == '${_summaryDate(date)}, ${_en.mood}: $mood',
  );
  expect(moodCell, findsOneWidget);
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
  testWidgets(
    'discarding editor changes keeps detail, day scroll, scale selection and data',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final now = DateTime(2026, 12, 16, 12);
      final store = _EntryStore()
        ..entries.addAll([
          _saved(
            101,
            date,
            minute: 9 * 60,
            ratings: const {'mood': 5, 'energy': 2},
            note: 'Cancel first note',
          ),
          _saved(
            102,
            date,
            minute: 11 * 60,
            ratings: const {'mood': 6, 'energy': 4},
            note: 'Cancel second note',
          ),
          _saved(
            103,
            date,
            minute: 13 * 60,
            ratings: const {'mood': 7, 'energy': 5},
            note: 'Cancel third note',
          ),
          _saved(
            104,
            date,
            minute: 16 * 60,
            ratings: const {'mood': 8, 'energy': 6},
            note: 'Cancel target note',
          ),
        ]);
      await _pumpApp(tester, store, now);
      await _openDayFromTab(tester, date);

      await tester.tap(find.byKey(const ValueKey('day-review-scale-energy')));
      await tester.pumpAndSettle();
      expect(_scaleSelected(tester, 'mood'), isTrue);
      expect(_scaleSelected(tester, 'energy'), isTrue);

      final row = find.byKey(const ValueKey('day-review-entry-104'));
      await tester.scrollUntilVisible(row, 250, scrollable: _dayPageScroll());
      await tester.pumpAndSettle();
      final dayScroll = tester.widget<SingleChildScrollView>(
        find.byKey(const ValueKey('day-review-scroll')),
      );
      final offsetBefore = dayScroll.controller!.offset;
      expect(offsetBefore, greaterThan(0));
      final readsBefore = store.dayReadCounts[date]!;

      await tester.tap(row);
      await tester.pumpAndSettle();
      await _expectChosenDetail(
        tester,
        note: 'Cancel target note',
        otherNote: 'Cancel target edited note',
        ratingLine: '${_en.mood}: 8',
      );

      await tester.tap(find.text(_en.edit));
      await tester.pumpAndSettle();
      expect(find.byType(EntryForm), findsOneWidget);
      await _enterRating(tester, 'Mood (0–10)', '3');
      await _enterNote(tester, 'Cancel target edited note');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(_en.discardTitle), findsOneWidget);
      await tester.tap(find.text(_en.discard));
      await tester.pumpAndSettle();

      expect(find.byType(EntryForm), findsNothing);
      await _expectChosenDetail(
        tester,
        note: 'Cancel target note',
        otherNote: 'Cancel target edited note',
        ratingLine: '${_en.mood}: 8',
      );
      expect(store.updated, isNull);
      final stored = store.entries.singleWhere((entry) => entry.id == 104);
      expect(stored.entry.ratings['mood'], 8);
      expect(stored.entry.note, 'Cancel target note');
      expect(stored.entry.eventMinuteOfDay, 16 * 60);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(_dayDateTitle(tester), _dateTitleFor(date));
      expect(find.text(_en.dayReviewEntryCount(4)), findsOneWidget);
      expect(_scaleSelected(tester, 'mood'), isTrue);
      expect(_scaleSelected(tester, 'energy'), isTrue);
      expect(
        tester
            .widget<SingleChildScrollView>(
              find.byKey(const ValueKey('day-review-scroll')),
            )
            .controller!
            .offset,
        offsetBefore,
      );
      expect(
        find.byKey(const ValueKey('day-review-entry-104')),
        findsOneWidget,
      );
      expect(store.dayReadCounts[date], readsBefore);
    },
  );

  testWidgets(
    'failed update keeps edited note, time and ratings for a successful retry',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final now = DateTime(2026, 12, 16, 12);
      final createdAt = DateTime.utc(2026, 12, 10, 9);
      final store = _EntryStore()
        ..entries.add(
          _saved(
            121,
            date,
            minute: 9 * 60,
            ratings: const {'mood': 5, 'energy': 3, 'anxiety': 2},
            note: 'Save failure original note',
            sleepMinutes: 450,
            createdAt: createdAt,
          ),
        );
      await _pumpApp(tester, store, now);
      await _openDayFromTab(tester, date);

      await _selectChartMinute(tester, 9 * 60);
      expect(
        find.byKey(const ValueKey('day-review-selection-entry-121')),
        findsOneWidget,
      );
      final openSelected = find.byKey(
        const ValueKey('day-review-open-selected'),
      );
      await tester.ensureVisible(openSelected);
      await tester.pumpAndSettle();
      await tester.tap(openSelected);
      await tester.pumpAndSettle();
      expect(find.byType(EntryDetail), findsOneWidget);

      await tester.tap(find.text(_en.edit));
      await tester.pumpAndSettle();
      expect(find.byType(EntryForm), findsOneWidget);
      await _enterRating(tester, 'Mood (0–10)', '8');
      await _enterRating(tester, 'Energy (0–10)', '6');
      await _pickEventTime(tester, 11, 30);
      await _enterNote(tester, 'Retry synthetic note');

      store.failUpdate = true;
      await _saveEntryChanges(tester);

      expect(find.byType(EntryForm), findsOneWidget);
      expect(find.text(_en.saveError), findsOneWidget);
      expect(store.updated, isNull);
      final unchanged = store.entries.single;
      expect(unchanged.entry.ratings['mood'], 5);
      expect(unchanged.entry.note, 'Save failure original note');
      expect(unchanged.entry.eventMinuteOfDay, 9 * 60);
      expect(
        tester.widget<TextFormField>(_field('Mood (0–10)')).controller!.text,
        '8',
      );
      expect(
        tester.widget<TextFormField>(_field('Energy (0–10)')).controller!.text,
        '6',
      );
      expect(
        tester.widget<TextFormField>(_field(_en.note)).controller!.text,
        'Retry synthetic note',
      );
      final formContext = tester.element(find.byType(EntryForm));
      final retainedTime = _formatEventTime(formContext, 11 * 60 + 30);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('event-time')),
          matching: find.text(retainedTime),
        ),
        findsOneWidget,
      );

      store.failUpdate = false;
      store.failByIdAfterUpdate = true;
      await _saveEntryChanges(tester);

      expect(find.byType(EntryForm), findsNothing);
      expect(find.byType(EntryDetail), findsOneWidget);
      expect(store.failById, isTrue);
      expect(find.text(_en.saveError), findsNothing);
      expect(find.text(_en.mutationError), findsNothing);
      final updated = store.updated!;
      expect(updated.id, 121);
      expect(updated.createdAt, createdAt);
      expect(updated.entry.ratings, {'mood': 8, 'energy': 6, 'anxiety': 2});
      expect(updated.entry.eventMinuteOfDay, 11 * 60 + 30);
      expect(updated.entry.note, 'Retry synthetic note');
      expect(updated.entry.sleepMinutes, 450);
      expect(store.entries, hasLength(1));
      final detailContext = tester.element(find.byType(EntryDetail));
      await _expectDetailText(
        tester,
        '${_en.eventTime}: ${_formatEventTime(detailContext, 11 * 60 + 30)}',
      );
      await _expectDetailText(tester, '${_en.mood}: 8');
      await _expectDetailText(tester, '${_en.energy}: 6');
      await _expectDetailText(
        tester,
        '${_en.sleep}: ${_en.sleepDuration(7, 30)}',
      );
      await _expectDetailText(tester, 'Retry synthetic note');
    },
  );

  testWidgets(
    'moving the same entry to another date refreshes both days and summary in place',
    (tester) async {
      final original = DateTime(2026, 12, 15);
      final destination = DateTime(2026, 12, 14);
      final now = DateTime(2026, 12, 16, 12);
      final createdAt = DateTime.utc(2026, 12, 10, 8, 30);
      const historicalCreatedAt = '2020-04-05 12:30 "un-zoned"';
      final activity = helpers.FakeActivityCatalog.activities.first;
      final store = _EntryStore();
      await store.scaleCatalog.setEnabled('focus', false);
      store.entries.addAll([
        _saved(
          201,
          original,
          minute: 8 * 60,
          ratings: const {'mood': 4, 'energy': 3, 'anxiety': 2, 'focus': 6},
          note: 'Move original note',
          sleepMinutes: 450,
          createdAt: createdAt,
          historicalCreatedAt: historicalCreatedAt,
          activities: [activity],
          historicalPeriod: 'morning',
        ),
        _saved(
          203,
          original,
          minute: 12 * 60,
          ratings: const {'mood': 7},
          note: 'Original day remaining',
        ),
        _saved(
          202,
          destination,
          minute: 10 * 60,
          ratings: const {'mood': 2, 'energy': 5},
          note: 'Destination old entry',
        ),
      ]);
      await _pumpApp(tester, store, now);

      await tester.tap(find.text(_en.summary).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(_en.summaryWindow(30)));
      await tester.pumpAndSettle();
      await _expectSummaryDay(tester, date: original, count: 2, mood: '5.5');
      await _expectSummaryDay(tester, date: destination, count: 1, mood: '2');

      _summaryPosition(tester).jumpTo(0);
      await tester.pump();
      final originalRow = find.byKey(
        ValueKey('summary-day-${_dateKey(original)}'),
      );
      await tester.scrollUntilVisible(
        originalRow,
        200,
        scrollable: _summaryScroll(),
      );
      await tester.pumpAndSettle();
      _summaryPosition(tester).jumpTo(80);
      await tester.pump();
      final summaryOffsetBefore = _summaryPosition(tester).pixels;
      expect(summaryOffsetBefore, greaterThan(0));
      expect(originalRow.hitTestable(), findsOneWidget);
      await tester.tap(originalRow);
      await tester.pumpAndSettle();

      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(_dayDateTitle(tester), _dateTitleFor(original));
      expect(find.text(_en.dayReviewEntryCount(2)), findsOneWidget);
      final row = find.byKey(const ValueKey('day-review-entry-201'));
      await tester.scrollUntilVisible(row, 250, scrollable: _dayPageScroll());
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      await _expectChosenDetail(
        tester,
        note: 'Move original note',
        otherNote: 'Moved updated note',
        ratingLine: '${_en.mood}: 4',
      );

      await tester.tap(find.text(_en.edit));
      await tester.pumpAndSettle();
      expect(find.byType(EntryForm), findsOneWidget);
      await _enterRating(tester, 'Mood (0–10)', '9');
      await _pickEventTime(tester, 11, 30);
      await _pickEntryDate(tester, destination);
      await _enterNote(tester, 'Moved updated note');
      await _saveEntryChanges(tester);

      expect(find.byType(EntryForm), findsNothing);
      expect(find.byType(EntryDetail), findsOneWidget);
      final updated = store.updated!;
      expect(updated.id, 201);
      expect(updated.createdAt, createdAt);
      expect(updated.historicalCreatedAt, historicalCreatedAt);
      expect(updated.activities.map((item) => item.id), [activity.id]);
      expect(updated.entry.date, destination);
      expect(updated.entry.eventMinuteOfDay, 11 * 60 + 30);
      expect(updated.entry.note, 'Moved updated note');
      expect(updated.entry.ratings, {
        'mood': 9,
        'energy': 3,
        'anxiety': 2,
        'focus': 6,
      });
      expect(updated.entry.sleepMinutes, 450);
      expect(updated.entry.historicalEventPeriod, 'morning');
      expect(store.entries, hasLength(3));
      expect(
        store.entries.map((item) => item.id),
        unorderedEquals([201, 202, 203]),
      );

      final detailContext = tester.element(find.byType(EntryDetail));
      final detailMaterial = MaterialLocalizations.of(detailContext);
      await _expectDetailText(
        tester,
        '${_en.date}: ${detailMaterial.formatFullDate(destination)}',
      );
      await _expectDetailText(
        tester,
        '${_en.eventTime}: ${_formatEventTime(detailContext, 11 * 60 + 30)}',
      );
      await _expectDetailText(tester, '${_en.mood}: 9');
      await _expectDetailText(tester, '${_en.energy}: 3');
      await _expectDetailText(tester, '${_en.anxiety}: 2');
      await _expectDetailText(
        tester,
        '${_en.entryDisabledScale(_en.focus)}: 6',
      );
      await _expectDetailText(
        tester,
        '${_en.sleep}: ${_en.sleepDuration(7, 30)}',
      );
      await _expectDetailText(tester, 'Moved updated note');
      await _expectDetailText(tester, _en.entryActivitiesTitle(1));
      await _expectDetailText(tester, 'Walk');
      final createdLocal = createdAt.toLocal();
      await _expectDetailText(
        tester,
        '${_en.added}: ${detailMaterial.formatFullDate(createdLocal)} '
        '${detailMaterial.formatTimeOfDay(TimeOfDay.fromDateTime(createdLocal))}',
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(_dayDateTitle(tester), _dateTitleFor(original));
      final originalPage = _dayPage(original);
      expect(
        find.descendant(
          of: originalPage,
          matching: find.byKey(const ValueKey('day-review-entry-201')),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: originalPage,
          matching: find.byKey(const ValueKey('day-review-entry-203')),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: originalPage,
                matching: find.byKey(const ValueKey('day-review-count')),
              ),
            )
            .data,
        _en.dayReviewEntryCount(1),
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: originalPage,
                matching: find.byKey(
                  const ValueKey('day-review-comparison-mood-mean'),
                ),
              ),
            )
            .data,
        '7',
      );

      await tester.tap(find.byKey(const ValueKey('day-review-previous')));
      await tester.pumpAndSettle();
      expect(_dayDateTitle(tester), _dateTitleFor(destination));
      final destinationPage = _dayPage(destination);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: destinationPage,
                matching: find.byKey(const ValueKey('day-review-count')),
              ),
            )
            .data,
        _en.dayReviewEntryCount(2),
      );
      final movedRow = find.descendant(
        of: destinationPage,
        matching: find.byKey(const ValueKey('day-review-entry-201')),
      );
      final existingRow = find.descendant(
        of: destinationPage,
        matching: find.byKey(const ValueKey('day-review-entry-202')),
      );
      expect(movedRow, findsOneWidget);
      expect(existingRow, findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: destinationPage,
                matching: find.byKey(
                  const ValueKey('day-review-entry-time-201'),
                ),
              ),
            )
            .data,
        '11:30',
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: destinationPage,
                matching: find.byKey(
                  const ValueKey('day-review-entry-time-202'),
                ),
              ),
            )
            .data,
        '10:00',
      );
      expect(
        tester.getTopLeft(existingRow).dy,
        lessThan(tester.getTopLeft(movedRow).dy),
      );
      expect(
        find.descendant(
          of: movedRow,
          matching: find.text('Moved updated note'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: movedRow, matching: find.text('9')),
        findsOneWidget,
      );
      String comparison(String name) => tester
          .widget<Text>(
            find.descendant(
              of: destinationPage,
              matching: find.byKey(
                ValueKey('day-review-comparison-mood-$name'),
              ),
            ),
          )
          .data!;
      expect(comparison('minimum'), '2');
      expect(comparison('mean'), '5.5');
      expect(comparison('maximum'), '9');
      expect(comparison('range'), '7');
      expect(comparison('delta'), '+7');

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(SummaryScreen), findsOneWidget);
      expect(find.byType(DayReviewScreen), findsNothing);
      expect(_summaryPosition(tester).pixels, summaryOffsetBefore);
      expect(store.summaryWindows.last, 30);
      await _expectSummaryDay(tester, date: original, count: 1, mood: '7');
      await _expectSummaryDay(tester, date: destination, count: 2, mood: '5.5');
    },
  );
}
