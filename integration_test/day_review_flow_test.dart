// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_screen.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/intl.dart';

import 'day_review_fixture.dart';

// Three separate app processes on a dedicated offline emulator:
//   flutter test --no-uninstall -d "$device" \
//     --dart-define=dayReviewPhase=seed integration_test/day_review_flow_test.dart
//   adb -s "$device" shell am force-stop dev.goodmood.app
//   flutter test --no-uninstall -d "$device" \
//     --dart-define=dayReviewPhase=edit integration_test/day_review_flow_test.dart
//   adb -s "$device" shell am force-stop dev.goodmood.app
//   flutter test --no-uninstall -d "$device" \
//     --dart-define=dayReviewPhase=verify integration_test/day_review_flow_test.dart
// Add --dart-define=CAPTURE_DAY_REVIEW=true to write app-private synthetic PNGs;
// each capture prints DAY_REVIEW_CAPTURE <path>.
const _phase = String.fromEnvironment('dayReviewPhase');
final _en = lookupAppLocalizations(const Locale('en'));

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _dateTitle(DateTime date) => DateFormat.MMMMd('en').format(date);

Future<void> _waitFor(
  WidgetTester tester,
  bool Function() condition, {
  String? reason,
}) async {
  for (var attempt = 0; attempt < 240; attempt++) {
    if (condition()) {
      await tester.pump();
      return;
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('Timed out waiting for ${reason ?? 'condition'}');
}

Finder _dayPage(DateTime date) =>
    find.byKey(ValueKey('day-review-page-${_dateKey(date)}'));

Finder _dayScroll(DateTime date) => find
    .descendant(
      of: _dayPage(date),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

Finder _summaryScroll() => find
    .descendant(
      of: find.byType(SummaryScreen),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

ScrollPosition _summaryPosition(WidgetTester tester) =>
    tester.state<ScrollableState>(_summaryScroll()).position;

Finder _detailScroll() => find
    .descendant(
      of: find.byType(EntryDetail),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

Finder _formScroll() => find
    .descendant(
      of: find.byType(EntryForm),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

Finder _field(String label) => find.byKey(ValueKey(label));

bool _scaleSelected(WidgetTester tester, String id) => tester
    .widget<FilterChip>(
      find.descendant(
        of: find.byKey(ValueKey('day-review-scale-$id')),
        matching: find.byType(FilterChip),
      ),
    )
    .selected;

bool _summarySeriesSelected(WidgetTester tester, String id) => tester
    .widget<FilterChip>(
      find.descendant(
        of: find.byKey(ValueKey('summary-series-$id')),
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

String _ratingName(String id) => switch (id) {
  'mood' => _en.mood,
  'energy' => _en.energy,
  'anxiety' => _en.anxiety,
  'focus' => _en.focus,
  'aggression' => _en.aggression,
  _ => id,
};

Future<void> _pumpApp(WidgetTester tester, DayReviewFixture fixture) async {
  await tester.pumpWidget(
    GoodMoodApp(
      now: () => dayReviewNow,
      openStore: () async => fixture.repository,
      preferencesStore: fixture.preferences,
      dayReviewScalePreferenceStore: fixture.preferences,
    ),
  );
  await _waitFor(
    tester,
    () => find
        .byType(SummaryScreen, skipOffstage: false)
        .evaluate()
        .isNotEmpty,
    reason: 'app store to open',
  );
  await tester.pumpAndSettle();
}

Future<void> _waitForSummary(WidgetTester tester) async {
  await _waitFor(tester, () {
    final summary = find.byType(SummaryScreen);
    if (summary.evaluate().isEmpty) return false;
    return find
        .descendant(
          of: summary,
          matching: find.byType(CircularProgressIndicator),
        )
        .evaluate()
        .isEmpty;
  }, reason: 'summary to load');
  await tester.pumpAndSettle();
}

Future<void> _openSummaryTab(WidgetTester tester) async {
  final tab = find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(_en.summary),
  );
  await _waitFor(tester, () => tab.evaluate().isNotEmpty, reason: 'summary tab');
  await tester.tap(tab);
  await _waitFor(
    tester,
    () => find.byType(SummaryScreen).evaluate().isNotEmpty,
    reason: 'summary screen',
  );
  await _waitForSummary(tester);
}

Future<void> _ensureInSummary(WidgetTester tester, Finder target) async {
  final scroll = _summaryScroll();
  if (target.evaluate().isEmpty) {
    final position = _summaryPosition(tester);
    if (position.pixels > 0) {
      position.jumpTo(0);
      await tester.pump();
    }
    await tester.scrollUntilVisible(target, 120, scrollable: scroll);
  } else {
    await tester.ensureVisible(target);
  }
  await _waitFor(
    tester,
    () => target.hitTestable().evaluate().isNotEmpty,
    reason: 'summary target to be visible',
  );
  await tester.pumpAndSettle();
}

Future<void> _revealSummaryDay(WidgetTester tester, DateTime date) async {
  await _waitForSummary(tester);
  final row = find.byKey(ValueKey('summary-day-${_dateKey(date)}'));
  await _ensureInSummary(tester, row);
}

Future<void> _openDayFromSummary(WidgetTester tester, DateTime date) async {
  await _revealSummaryDay(tester, date);
  await tester.tap(find.byKey(ValueKey('summary-day-${_dateKey(date)}')));
  await _waitFor(
    tester,
    () => find.byType(DayReviewScreen).evaluate().isNotEmpty,
    reason: 'day review route',
  );
  await _waitForDay(tester, date);
}

Future<void> _waitForDay(WidgetTester tester, DateTime date) async {
  await _waitFor(tester, () {
    final title = find.byKey(const ValueKey('day-review-date-title'));
    if (title.evaluate().isEmpty) return false;
    if (tester.widget<Text>(title).data != _dateTitle(date)) return false;
    final page = _dayPage(date);
    if (page.evaluate().isEmpty) return false;
    final loading = find.descendant(
      of: page,
      matching: find.byKey(const ValueKey('day-review-loading')),
    );
    if (loading.evaluate().isNotEmpty) return false;
    for (final key in [
      'day-review-content',
      'day-review-empty',
      'day-review-error',
    ]) {
      if (find
          .descendant(of: page, matching: find.byKey(ValueKey(key)))
          .evaluate()
          .isNotEmpty) {
        return true;
      }
    }
    return false;
  }, reason: 'day ${_dateKey(date)} to load');
  await tester.pumpAndSettle();
}

Future<void> _expectDay(
  WidgetTester tester,
  DateTime date,
  int count,
) async {
  await _waitForDay(tester, date);
  await _waitFor(tester, () {
    final page = _dayPage(date);
    if (count == 0) {
      return find
          .descendant(
            of: page,
            matching: find.byKey(const ValueKey('day-review-empty')),
          )
          .evaluate()
          .isNotEmpty;
    }
    final countFinder = find.descendant(
      of: page,
      matching: find.byKey(const ValueKey('day-review-count')),
    );
    if (countFinder.evaluate().isEmpty) return false;
    return tester.widget<Text>(countFinder).data ==
        _en.dayReviewEntryCount(count);
  }, reason: '${_dateKey(date)} to show $count entries');
  final page = _dayPage(date);
  if (count == 0) {
    expect(
      find.descendant(
        of: page,
        matching: find.byKey(const ValueKey('day-review-empty')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: page,
        matching: find.byKey(const ValueKey('day-review-count')),
      ),
      findsNothing,
    );
  } else {
    final countFinder = find.descendant(
      of: page,
      matching: find.byKey(const ValueKey('day-review-count')),
    );
    expect(countFinder, findsOneWidget);
    expect(
      tester.widget<Text>(countFinder).data,
      _en.dayReviewEntryCount(count),
    );
  }
}

Future<void> _expectSummaryCount(
  WidgetTester tester,
  DateTime date,
  int count,
) async {
  await _revealSummaryDay(tester, date);
  final key = _dateKey(date);
  final countFinder = find.byKey(ValueKey('summary-day-count-$key'));
  await _waitFor(tester, () {
    if (countFinder.evaluate().isEmpty) return false;
    return tester.widget<Text>(countFinder).data == '$count';
  }, reason: 'summary count $count for $key');
  expect(tester.widget<Text>(countFinder).data, '$count');
}

Future<void> _setDayScale(
  WidgetTester tester,
  String id, {
  required bool selected,
}) async {
  final chip = find.byKey(ValueKey('day-review-scale-$id'));
  await _waitFor(tester, () => chip.evaluate().isNotEmpty, reason: 'scale $id');
  if (_scaleSelected(tester, id) != selected) {
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await _waitFor(
      tester,
      () => _scaleSelected(tester, id) == selected,
      reason: 'scale $id to become $selected',
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _waitForStoredScales(
  WidgetTester tester,
  DayReviewFixture fixture,
) async {
  Set<String>? stored;
  for (var attempt = 0; attempt < 120; attempt++) {
    stored = await fixture.preferences.readSelectedScaleIds();
    if (stored != null &&
        stored.length == 2 &&
        stored.containsAll(const {'mood', 'energy'})) {
      return;
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
  fail('Scale selection was not persisted: $stored');
}

Future<void> _selectChartMinute(
  WidgetTester tester,
  DateTime date,
  int minute,
) async {
  final target = find.descendant(
    of: _dayPage(date),
    matching: find.byKey(const ValueKey('day-review-chart-target')),
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  final rect = tester.getRect(target);
  final x = 9 + (rect.width - 18) * minute / 1440;
  await tester.tapAt(Offset(rect.left + x, rect.center.dy));
  await tester.pumpAndSettle();
}

Future<void> _openSelectedFromChart(
  WidgetTester tester,
  DateTime date,
  int entryId, {
  required bool expectChooser,
  List<int> chooserIds = const [],
}) async {
  final open = find.descendant(
    of: _dayPage(date),
    matching: find.byKey(const ValueKey('day-review-open-selected')),
  );
  await tester.ensureVisible(open);
  await tester.pumpAndSettle();
  await tester.tap(open);
  if (expectChooser) {
    await _waitFor(
      tester,
      () => find
          .byKey(const ValueKey('day-review-entry-chooser'))
          .evaluate()
          .isNotEmpty,
      reason: 'entry chooser',
    );
    expect(
      find.byKey(const ValueKey('day-review-entry-chooser')),
      findsOneWidget,
    );
    for (final id in chooserIds) {
      expect(
        find.byKey(ValueKey('day-review-choose-entry-$id')),
        findsOneWidget,
      );
    }
    await tester.tap(find.byKey(ValueKey('day-review-choose-entry-$entryId')));
  }
  await _waitForDetail(tester);
}

Future<void> _waitForDetail(
  WidgetTester tester, {
  String? ratingLine,
}) async {
  await _waitFor(
    tester,
    () => find.byType(EntryDetail).evaluate().isNotEmpty,
    reason: 'entry detail',
  );
  if (ratingLine == null) {
    await tester.pump();
    return;
  }
  await _waitFor(
    tester,
    () => find
        .descendant(
          of: find.byType(EntryDetail),
          matching: find.text(ratingLine),
        )
        .evaluate()
        .isNotEmpty,
    reason: 'entry detail ratings',
  );
  await tester.pumpAndSettle();
}

Future<void> _tapTimelineEntry(
  WidgetTester tester,
  DateTime date,
  int id,
) async {
  final row = find.descendant(
    of: _dayPage(date),
    matching: find.byKey(ValueKey('day-review-entry-$id')),
  );
  await tester.scrollUntilVisible(row, 220, scrollable: _dayScroll(date));
  await _waitFor(
    tester,
    () => row.hitTestable().evaluate().isNotEmpty,
    reason: 'timeline row $id',
  );
  await tester.pumpAndSettle();
  await tester.tap(row);
  await _waitForDetail(tester);
}

Future<void> _expectDetailText(WidgetTester tester, String text) async {
  final target = find.descendant(
    of: find.byType(EntryDetail),
    matching: find.text(text),
  );
  await tester.scrollUntilVisible(target, 200, scrollable: _detailScroll());
  await tester.pumpAndSettle();
  expect(target, findsOneWidget);
}

Future<void> _scrollDetailToTop(WidgetTester tester) async {
  final state = tester.state<ScrollableState>(_detailScroll());
  state.position.jumpTo(0);
  await tester.pump();
}

Future<void> _expectDetailFields(
  WidgetTester tester, {
  required DateTime date,
  required int minute,
  required Map<String, int> ratings,
  required int? sleepMinutes,
  required String note,
  required List<String> absentNotes,
  DateTime? createdAt,
}) async {
  expect(find.byType(EntryDetail), findsOneWidget);
  expect(find.byType(EntryForm), findsNothing);
  final context = tester.element(find.byType(EntryDetail));
  final material = MaterialLocalizations.of(context);
  await _expectDetailText(
    tester,
    '${_en.date}: ${material.formatFullDate(date)}',
  );
  await _expectDetailText(
    tester,
    '${_en.eventTime}: ${_formatEventTime(context, minute)}',
  );
  for (final entry in ratings.entries) {
    await _expectDetailText(
      tester,
      '${_ratingName(entry.key)}: ${entry.value}',
    );
  }
  final sleepLine = sleepMinutes == null
      ? '${_en.sleep}: —'
      : '${_en.sleep}: ${_en.sleepDuration(sleepMinutes ~/ 60, sleepMinutes % 60)}';
  await _expectDetailText(tester, sleepLine);
  await _expectDetailText(tester, note);
  for (final absent in absentNotes) {
    expect(
      find.descendant(
        of: find.byType(EntryDetail),
        matching: find.text(absent),
      ),
      findsNothing,
    );
  }
  if (createdAt != null) {
    final created = createdAt.toLocal();
    await _expectDetailText(
      tester,
      '${_en.added}: ${material.formatFullDate(created)} '
      '${material.formatTimeOfDay(TimeOfDay.fromDateTime(created))}',
    );
  }
}

Future<void> _tapEdit(WidgetTester tester) async {
  final edit = find.descendant(
    of: find.byType(EntryDetail),
    matching: find.text(_en.edit),
  );
  await tester.tap(edit);
  await _waitFor(
    tester,
    () =>
        find.byType(EntryForm).evaluate().isNotEmpty &&
        _field('Mood (0–10)').evaluate().isNotEmpty,
    reason: 'entry form',
  );
  await tester.pumpAndSettle();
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
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _enterNote(WidgetTester tester, String text) async {
  final note = _field(_en.note);
  await tester.scrollUntilVisible(note, 200, scrollable: _formScroll());
  await tester.pumpAndSettle();
  await tester.enterText(note, text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _pickEntryDate(WidgetTester tester, DateTime date) async {
  final dateButton = find.byKey(const ValueKey('event-date'));
  await tester.ensureVisible(dateButton);
  await tester.pumpAndSettle();
  await tester.tap(dateButton);
  await _waitFor(
    tester,
    () => find.byType(DatePickerDialog).evaluate().isNotEmpty,
    reason: 'date picker',
  );
  await tester.pumpAndSettle();
  final day = find.descendant(
    of: find.byType(CalendarDatePicker),
    matching: find.text('${date.day}'),
  );
  expect(day, findsWidgets);
  await tester.tap(day.last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await _waitFor(
    tester,
    () => find.byType(DatePickerDialog).evaluate().isEmpty,
    reason: 'date picker to close',
  );
  await tester.pumpAndSettle();
}

Future<void> _saveEntryChanges(WidgetTester tester) async {
  final save = find.widgetWithText(FilledButton, _en.saveChanges);
  await tester.scrollUntilVisible(save, 250, scrollable: _formScroll());
  await tester.pumpAndSettle();
  await tester.tap(save);
}

Future<void> _waitForDetailAfterSave(WidgetTester tester) async {
  await _waitFor(
    tester,
    () =>
        find.byType(EntryForm).evaluate().isEmpty &&
        find.byType(EntryDetail).evaluate().isNotEmpty,
    reason: 'saved detail',
  );
  await tester.pump();
}

Future<void> _returnToDay(WidgetTester tester, DateTime date) async {
  await tester.pageBack();
  await _waitFor(
    tester,
    () =>
        find.byType(DayReviewScreen).evaluate().isNotEmpty &&
        find.byType(EntryDetail).evaluate().isEmpty,
    reason: 'day review after detail',
  );
  await _waitForDay(tester, date);
}

Future<void> _goPreviousDay(WidgetTester tester, DateTime target) async {
  await tester.tap(find.byKey(const ValueKey('day-review-previous')));
  await _waitForDay(tester, target);
}

Future<void> _seedPhase(
  WidgetTester tester,
  DayReviewFixture fixture,
  IntegrationTestWidgetsFlutterBinding binding,
) async {
  await _pumpApp(tester, fixture);
  await _openSummaryTab(tester);
  final day1 = reviewDay(1);
  await _openDayFromSummary(tester, day1);
  await _expectDay(tester, day1, 1);

  // Default selection is Mood only; selecting Energy must be saved locally.
  await _setDayScale(tester, 'mood', selected: true);
  await _setDayScale(tester, 'energy', selected: true);
  await _waitForStoredScales(tester, fixture);
  expect(_scaleSelected(tester, 'mood'), isTrue);
  expect(_scaleSelected(tester, 'energy'), isTrue);
  await fixture.capture(binding, tester, 'day-1');

  await tester.tap(find.byKey(const ValueKey('day-review-next')));
  await _waitForDay(tester, reviewDay(0));
  await _expectDay(tester, reviewDay(0), 0);
  await fixture.capture(binding, tester, 'day-0');

  await _goPreviousDay(tester, day1);
  await _expectDay(tester, day1, 1);

  await _goPreviousDay(tester, reviewDay(2));
  await _expectDay(tester, reviewDay(2), 5);
  await fixture.capture(binding, tester, 'day-5');

  await _goPreviousDay(tester, reviewDay(3));
  await _expectDay(tester, reviewDay(3), 12);
  await fixture.capture(binding, tester, 'day-12');
}

Future<void> _editPhase(
  WidgetTester tester,
  DayReviewFixture fixture,
  IntegrationTestWidgetsFlutterBinding binding,
) async {
  final day2 = reviewDay(2);
  final day1 = reviewDay(1);
  final source = await fixture.repository.readDay(day2);
  expect(source, hasLength(5));
  final movingBefore = source.singleWhere(
    (saved) => saved.entry.note == movingNote,
  );
  final siblingBefore = source.singleWhere(
    (saved) => saved.entry.note == sameMinuteNote,
  );
  final destination = await fixture.repository.readDay(day1);
  expect(destination, hasLength(1));
  final existingDay1 = destination.single;
  final movingId = movingBefore.id;
  final siblingId = siblingBefore.id;
  expect(movingId, isNot(siblingId));
  expect(movingBefore.entry.eventMinuteOfDay, namedEntryMinute);
  expect(siblingBefore.entry.eventMinuteOfDay, namedEntryMinute);

  await _pumpApp(tester, fixture);
  await _openSummaryTab(tester);

  // Summary visibility and day-review scale selection are independent.
  final energyChip = find.byKey(const ValueKey('summary-series-energy'));
  await _ensureInSummary(tester, energyChip);
  expect(_summarySeriesSelected(tester, 'mood'), isTrue);
  expect(_summarySeriesSelected(tester, 'energy'), isTrue);
  await tester.tap(energyChip);
  await _waitFor(
    tester,
    () => _summarySeriesSelected(tester, 'energy') == false,
    reason: 'summary energy hidden',
  );
  await tester.pumpAndSettle();

  await _openDayFromSummary(tester, day2);
  await _expectDay(tester, day2, 5);
  expect(_scaleSelected(tester, 'mood'), isTrue);
  expect(_scaleSelected(tester, 'energy'), isTrue);

  // Return to summary and restore its own visibility chip.
  await tester.pageBack();
  await _waitFor(
    tester,
    () => find.byType(SummaryScreen).evaluate().isNotEmpty,
    reason: 'summary after day review',
  );
  await _waitForSummary(tester);
  final restoreChip = find.byKey(const ValueKey('summary-series-energy'));
  await _ensureInSummary(tester, restoreChip);
  await tester.tap(restoreChip);
  await _waitFor(
    tester,
    () => _summarySeriesSelected(tester, 'energy') == true,
    reason: 'summary energy restored',
  );
  await tester.pumpAndSettle();

  await _revealSummaryDay(tester, day2);
  final summaryRow = find.byKey(ValueKey('summary-day-${_dateKey(day2)}'));
  final summaryOffset = _summaryPosition(tester).pixels;
  await tester.tap(summaryRow);
  await _waitFor(
    tester,
    () => find.byType(DayReviewScreen).evaluate().isNotEmpty,
    reason: 'day review route',
  );
  await _expectDay(tester, day2, 5);

  // Graph explicit Open entry path picks the moving row from the 09:00 chooser.
  await _selectChartMinute(tester, day2, namedEntryMinute);
  expect(
    find.descendant(
      of: _dayPage(day2),
      matching: find.byKey(ValueKey('day-review-selection-entry-$movingId')),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: _dayPage(day2),
      matching: find.byKey(ValueKey('day-review-selection-entry-$siblingId')),
    ),
    findsOneWidget,
  );
  await _openSelectedFromChart(
    tester,
    day2,
    movingId,
    expectChooser: true,
    chooserIds: [movingId, siblingId],
  );
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${movingRatings['mood']}',
  );
  await fixture.capture(binding, tester, 'entry-chart');
  await _expectDetailFields(
    tester,
    date: day2,
    minute: namedEntryMinute,
    ratings: movingRatings,
    sleepMinutes: movingSleepMinutes,
    note: movingNote,
    absentNotes: const [sameMinuteNote],
    createdAt: movingCreatedAt,
  );

  // Edit then cancel leaves detail and stored row unchanged.
  await _tapEdit(tester);
  await _enterRating(tester, 'Mood (0–10)', '3');
  await _enterNote(tester, 'Synthetic cancelled edit');
  await tester.tap(find.byType(BackButton));
  await _waitFor(
    tester,
    () => find.text(_en.discardTitle).evaluate().isNotEmpty,
    reason: 'discard dialog',
  );
  await tester.tap(find.text(_en.discard));
  await _waitFor(
    tester,
    () =>
        find.byType(EntryForm).evaluate().isEmpty &&
        find.byType(EntryDetail).evaluate().isNotEmpty,
    reason: 'detail after discard',
  );
  await tester.pump();
  await _scrollDetailToTop(tester);
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${movingRatings['mood']}',
  );
  final afterCancel = await fixture.repository.readById(movingId);
  expect(afterCancel, isNotNull);
  expect(afterCancel!.entry.note, movingNote);
  expect(afterCancel.entry.ratings, movingRatings);
  expect(afterCancel.entry.date, day2);
  expect(afterCancel.entry.eventMinuteOfDay, namedEntryMinute);
  expect(afterCancel.entry.sleepMinutes, movingSleepMinutes);
  expect(afterCancel.createdAt, movingCreatedAt);
  await fixture.capture(binding, tester, 'entry-cancelled');
  await _expectDetailFields(
    tester,
    date: day2,
    minute: namedEntryMinute,
    ratings: movingRatings,
    sleepMinutes: movingSleepMinutes,
    note: movingNote,
    absentNotes: const [sameMinuteNote],
    createdAt: movingCreatedAt,
  );
  await _returnToDay(tester, day2);
  await _expectDay(tester, day2, 5);

  // Timeline path opens the exact sibling ID with its own note and ratings.
  await _tapTimelineEntry(tester, day2, siblingId);
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${sameMinuteRatings['mood']}',
  );
  await fixture.capture(binding, tester, 'entry-timeline');
  await _expectDetailFields(
    tester,
    date: day2,
    minute: namedEntryMinute,
    ratings: sameMinuteRatings,
    sleepMinutes: null,
    note: sameMinuteNote,
    absentNotes: const [movingNote, movedNote],
    createdAt: siblingBefore.createdAt,
  );
  await _returnToDay(tester, day2);
  await _expectDay(tester, day2, 5);

  // Edit the same moving ID, move it to age 1 and change only its note.
  await _tapTimelineEntry(tester, day2, movingId);
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${movingRatings['mood']}',
  );
  await _tapEdit(tester);
  await _enterNote(tester, movedNote);
  await _pickEntryDate(tester, day1);
  await _saveEntryChanges(tester);
  await _waitForDetailAfterSave(tester);
  await _scrollDetailToTop(tester);
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${movingRatings['mood']}',
  );
  await fixture.capture(binding, tester, 'entry-moved');
  await _expectDetailFields(
    tester,
    date: day1,
    minute: namedEntryMinute,
    ratings: movingRatings,
    sleepMinutes: movingSleepMinutes,
    note: movedNote,
    absentNotes: const [movingNote, sameMinuteNote],
    createdAt: movingCreatedAt,
  );

  final moved = await fixture.repository.readById(movingId);
  expect(moved, isNotNull);
  expect(moved!.id, movingId);
  expect(moved.entry.date, day1);
  expect(moved.entry.eventMinuteOfDay, namedEntryMinute);
  expect(moved.entry.note, movedNote);
  expect(moved.entry.ratings, movingRatings);
  expect(moved.entry.sleepMinutes, movingSleepMinutes);
  expect(moved.createdAt, movingCreatedAt);
  expect(moved.entry.stateLabel, movingBefore.entry.stateLabel);
  expect(
    moved.entry.historicalEventPeriod,
    movingBefore.entry.historicalEventPeriod,
  );

  await _returnToDay(tester, day2);
  await _expectDay(tester, day2, 4);
  final originalPage = _dayPage(day2);
  expect(
    find.descendant(
      of: originalPage,
      matching: find.byKey(ValueKey('day-review-entry-$movingId')),
    ),
    findsNothing,
  );
  expect(
    find.descendant(
      of: originalPage,
      matching: find.byKey(ValueKey('day-review-entry-$siblingId')),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: originalPage,
      matching: find.text(sameMinuteNote),
    ),
    findsOneWidget,
  );

  await tester.tap(find.byKey(const ValueKey('day-review-next')));
  await _expectDay(tester, day1, 2);
  final destinationPage = _dayPage(day1);
  final movedRow = find.descendant(
    of: destinationPage,
    matching: find.byKey(ValueKey('day-review-entry-$movingId')),
  );
  final existingRow = find.descendant(
    of: destinationPage,
    matching: find.byKey(ValueKey('day-review-entry-${existingDay1.id}')),
  );
  expect(movedRow, findsOneWidget);
  expect(existingRow, findsOneWidget);
  expect(
    tester
        .widget<Text>(
          find.descendant(
            of: destinationPage,
            matching: find.byKey(ValueKey('day-review-entry-time-$movingId')),
          ),
        )
        .data,
    '09:00',
  );
  expect(
    find.descendant(of: movedRow, matching: find.text(movedNote)),
    findsOneWidget,
  );

  await tester.pageBack();
  await _waitFor(
    tester,
    () => find.byType(SummaryScreen).evaluate().isNotEmpty,
    reason: 'summary after move',
  );
  await _waitForSummary(tester);
  await _waitFor(tester, () {
    final count = find.byKey(
      ValueKey('summary-day-count-${_dateKey(day2)}'),
    );
    return count.evaluate().isNotEmpty &&
        tester.widget<Text>(count).data == '4';
  }, reason: 'summary age 2 count 4');
  final updatedPosition = _summaryPosition(tester);
  expect(
    updatedPosition.pixels,
    closeTo(
      summaryOffset.clamp(
        updatedPosition.minScrollExtent,
        updatedPosition.maxScrollExtent,
      ),
      1.0,
    ),
    reason: 'Preserve the scroll position within the updated content bounds.',
  );
  await _expectSummaryCount(tester, day2, 4);
  await _expectSummaryCount(tester, day1, 2);
  await fixture.capture(binding, tester, 'summary-updated');
}

Future<void> _verifyPhase(
  WidgetTester tester,
  DayReviewFixture fixture,
) async {
  final storedScales = await fixture.preferences.readSelectedScaleIds();
  expect(storedScales, {'mood', 'energy'});

  final day2 = reviewDay(2);
  final day1 = reviewDay(1);
  final source = await fixture.repository.readDay(day2);
  expect(source, hasLength(4));
  expect(source.where((saved) => saved.entry.note == movingNote), isEmpty);
  final sibling = source.singleWhere(
    (saved) => saved.entry.note == sameMinuteNote,
  );
  final destination = await fixture.repository.readDay(day1);
  expect(destination, hasLength(2));
  final moved = destination.singleWhere(
    (saved) => saved.entry.note == movedNote,
  );
  final existingDay1 = destination.singleWhere(
    (saved) => saved.id != moved.id,
  );
  expect(moved.id, isNot(sibling.id));
  expect(moved.entry.date, day1);
  expect(moved.entry.eventMinuteOfDay, namedEntryMinute);
  expect(moved.entry.sleepMinutes, movingSleepMinutes);
  expect(moved.entry.ratings, movingRatings);
  expect(moved.createdAt, movingCreatedAt);
  expect(sibling.entry.date, day2);
  expect(sibling.entry.eventMinuteOfDay, namedEntryMinute);
  expect(sibling.entry.ratings, sameMinuteRatings);

  await _pumpApp(tester, fixture);
  await _openSummaryTab(tester);
  await _openDayFromSummary(tester, day2);
  await _expectDay(tester, day2, 4);
  expect(_scaleSelected(tester, 'mood'), isTrue);
  expect(_scaleSelected(tester, 'energy'), isTrue);

  // Timeline path opens the surviving sibling on the original day.
  await _tapTimelineEntry(tester, day2, sibling.id);
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${sameMinuteRatings['mood']}',
  );
  expect(
    find.byKey(ValueKey('day-review-entry-${moved.id}')),
    findsNothing,
  );
  await _expectDetailFields(
    tester,
    date: day2,
    minute: namedEntryMinute,
    ratings: sameMinuteRatings,
    sleepMinutes: null,
    note: sameMinuteNote,
    absentNotes: const [movingNote, movedNote],
    createdAt: sibling.createdAt,
  );
  await _returnToDay(tester, day2);
  await _expectDay(tester, day2, 4);

  // Graph path on the original day opens the only entry at the shared minute.
  await _selectChartMinute(tester, day2, namedEntryMinute);
  expect(
    find.descendant(
      of: _dayPage(day2),
      matching: find.byKey(ValueKey('day-review-selection-entry-${sibling.id}')),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: _dayPage(day2),
      matching: find.byKey(ValueKey('day-review-selection-entry-${moved.id}')),
    ),
    findsNothing,
  );
  await _openSelectedFromChart(tester, day2, sibling.id, expectChooser: false);
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${sameMinuteRatings['mood']}',
  );
  await _expectDetailFields(
    tester,
    date: day2,
    minute: namedEntryMinute,
    ratings: sameMinuteRatings,
    sleepMinutes: null,
    note: sameMinuteNote,
    absentNotes: const [movingNote, movedNote],
    createdAt: sibling.createdAt,
  );
  await _returnToDay(tester, day2);
  await _expectDay(tester, day2, 4);

  await tester.tap(find.byKey(const ValueKey('day-review-next')));
  await _expectDay(tester, day1, 2);
  expect(_scaleSelected(tester, 'mood'), isTrue);
  expect(_scaleSelected(tester, 'energy'), isTrue);
  final destinationPage = _dayPage(day1);
  expect(
    find.descendant(
      of: destinationPage,
      matching: find.byKey(ValueKey('day-review-entry-${moved.id}')),
    ),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: destinationPage,
      matching: find.byKey(ValueKey('day-review-entry-${existingDay1.id}')),
    ),
    findsOneWidget,
  );
  expect(
    tester
        .widget<Text>(
          find.descendant(
            of: destinationPage,
            matching: find.byKey(ValueKey('day-review-entry-time-${moved.id}')),
          ),
        )
        .data,
    '09:00',
  );

  // Timeline path opens the moved entry with preserved fields after restart.
  await _tapTimelineEntry(tester, day1, moved.id);
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${movingRatings['mood']}',
  );
  await _expectDetailFields(
    tester,
    date: day1,
    minute: namedEntryMinute,
    ratings: movingRatings,
    sleepMinutes: movingSleepMinutes,
    note: movedNote,
    absentNotes: const [movingNote, sameMinuteNote],
    createdAt: movingCreatedAt,
  );
  await _returnToDay(tester, day1);
  await _expectDay(tester, day1, 2);

  // Graph path opens the moved entry directly at its preserved 09:00 time.
  await _selectChartMinute(tester, day1, namedEntryMinute);
  expect(
    find.descendant(
      of: _dayPage(day1),
      matching: find.byKey(ValueKey('day-review-selection-entry-${moved.id}')),
    ),
    findsOneWidget,
  );
  await _openSelectedFromChart(tester, day1, moved.id, expectChooser: false);
  await _waitForDetail(
    tester,
    ratingLine: '${_en.mood}: ${movingRatings['mood']}',
  );
  await _expectDetailFields(
    tester,
    date: day1,
    minute: namedEntryMinute,
    ratings: movingRatings,
    sleepMinutes: movingSleepMinutes,
    note: movedNote,
    absentNotes: const [movingNote, sameMinuteNote],
    createdAt: movingCreatedAt,
  );
  await _returnToDay(tester, day1);
  await _expectDay(tester, day1, 2);

  await tester.pageBack();
  await _waitFor(
    tester,
    () => find.byType(SummaryScreen).evaluate().isNotEmpty,
    reason: 'summary in verify',
  );
  await _waitForSummary(tester);
  await _expectSummaryCount(tester, day2, 4);
  await _expectSummaryCount(tester, day1, 2);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('day review three-process flow ($_phase)', (tester) async {
    if (_phase != 'seed' && _phase != 'edit' && _phase != 'verify') {
      markTestSkipped(
        'Run dayReviewPhase=seed, force-stop, dayReviewPhase=edit, '
        'force-stop, then dayReviewPhase=verify.',
      );
      return;
    }
    final fixture = await DayReviewFixture.open();
    if (_phase == 'seed') {
      await fixture.seed();
      await _seedPhase(tester, fixture, binding);
    } else if (_phase == 'edit') {
      await _editPhase(tester, fixture, binding);
    } else {
      await _verifyPhase(tester, fixture);
    }
  });
}
