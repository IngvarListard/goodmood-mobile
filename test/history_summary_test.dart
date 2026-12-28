import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';

DiaryScale _scale(
  String id,
  ScaleContribution contribution, {
  bool enabled = true,
}) => DiaryScale(
  id: id,
  name: null,
  isRequired: false,
  color: 0xff315c39,
  marker: ScaleMarker.circle,
  contribution: contribution,
  isEnabled: enabled,
  position: 0,
);

void main() {
  final mood = _scale('mood', ScaleContribution.direct);
  final anxiety = _scale('anxiety', ScaleContribution.reverse, enabled: false);
  final focus = _scale('focus', ScaleContribution.none);
  final date = DateTime(2024, 3, 1);

  test(
    'scores zero and inversions without scoring missing or excluded inputs',
    () {
      final scales = [mood, anxiety, focus];
      expect(HistorySummary.scoreEntry({'mood': 8, 'anxiety': 8}, scales), 5);
      expect(HistorySummary.scoreEntry({'mood': 8}, scales), 8);
      expect(HistorySummary.scoreEntry({'anxiety': 10}, scales), 0);
      expect(HistorySummary.scoreEntry({'focus': 0}, scales), isNull);
      expect(HistorySummary.scoreEntry({}, scales), isNull);
    },
  );

  test('weights by entry within a day, then equally by present days', () {
    final summary = HistorySummary.calculate(
      days: 3,
      through: date,
      scales: [mood, anxiety, focus],
      entries: [
        (date: DateTime(2024, 2, 28), ratings: {'mood': 8, 'anxiety': 8}),
        (date: DateTime(2024, 2, 28), ratings: {'mood': 8, 'focus': 0}),
        (date: date, ratings: {'mood': 0}),
        (date: DateTime(2024, 2, 27), ratings: {'mood': 9}),
        (date: DateTime(2024, 3, 2), ratings: {'mood': 9}),
      ],
    );
    expect(summary.days[0].values, {
      'mood': 8,
      'anxiety': 8,
      'focus': 0,
      summaryScaleId: 6.5,
    });
    expect(summary.days[1].date, DateTime(2024, 2, 29));
    expect(summary.days[1].values, isEmpty);
    expect(summary.days[2].values[summaryScaleId], 0);
    expect(summary.average(summaryScaleId), 3.25);
    expect(summary.average('mood'), 4);
    expect(summary.average('focus'), 0);
    expect(summary.average('energy'), isNull);
  });

  test('days without entries report zero counts', () {
    final summary = HistorySummary.calculate(
      days: 3,
      through: date,
      entries: const [],
      scales: [mood],
    );
    expect(summary.days.map((day) => day.entryCount), [0, 0, 0]);
    expect(summary.days.map((day) => day.date), [
      DateTime(2024, 2, 28),
      DateTime(2024, 2, 29),
      date,
    ]);
    expect(summary.recordedDays, isEmpty);
  });

  test(
    'counts active entries per floating local date independently of ratings',
    () {
      final summary = HistorySummary.calculate(
        days: 3,
        through: date,
        scales: [mood, anxiety, focus],
        entries: [
          (date: DateTime(2024, 2, 29, 23, 59), ratings: const {}),
          (date: DateTime(2024, 2, 29, 8), ratings: const {'unknown': 7}),
          (date: DateTime(2024, 3, 1, 0, 15), ratings: const {'focus': 5}),
          (date: DateTime.utc(2024, 3, 1, 23, 30), ratings: const {}),
          (date: DateTime(2024, 2, 27, 23, 59), ratings: const {'mood': 6}),
          (date: DateTime(2024, 3, 2, 0, 1), ratings: const {'mood': 6}),
        ],
      );
      expect(summary.days.map((day) => day.entryCount), [0, 2, 2]);
      expect(summary.days[1].values, isEmpty);
      expect(summary.days[1].sleepMinutes, isNull);
      expect(summary.days[2].values['focus'], 5);
      // Count-only days stay out of the existing ratings/sleep day collection.
      expect(summary.recordedDays.map((day) => day.date), [date]);
    },
  );

  test('entry counts ignore scale selection and sleep entries', () {
    final entries = <({DateTime date, Map<String, int> ratings})>[
      (date: date, ratings: const {}),
      (date: date, ratings: const {'focus': 0}),
      (date: date, ratings: const {'mood': 8}),
    ];
    for (final scales in [
      [mood],
      [anxiety],
      [mood, anxiety, focus],
      const <DiaryScale>[],
    ]) {
      final summary = HistorySummary.calculate(
        days: 1,
        through: date,
        entries: entries,
        scales: scales,
        sleepEntries: [
          (date: date, sleepMinutes: 420),
          (date: date, sleepMinutes: 60),
        ],
      );
      expect(summary.days.single.entryCount, 3);
      expect(summary.days.single.sleepMinutes, 480);
      expect(summary.averageSleepMinutes, 480);
    }
    final changed = HistorySummary.calculate(
      days: 1,
      through: date,
      entries: entries,
      scales: [
        mood,
        _scale('focus', ScaleContribution.none, enabled: false),
      ],
    );
    expect(changed.days.single.entryCount, 3);
  });

  test(
    'changing a disabled scale formula recomputes without rewriting ratings',
    () {
      final entries = [
        (date: date, ratings: {'mood': 4, 'anxiety': 10}),
      ];
      HistorySummary calculate(DiaryScale scale) => HistorySummary.calculate(
        days: 7,
        through: date,
        entries: entries,
        scales: [mood, scale],
      );
      expect(calculate(anxiety).average(summaryScaleId), 2);
      final changed = calculate(
        _scale('anxiety', ScaleContribution.direct, enabled: false),
      );
      expect(changed.average(summaryScaleId), 7);
      expect(changed.average('anxiety'), 10);
      expect(entries.single.ratings, {'mood': 4, 'anxiety': 10});
    },
  );

  test('window includes both dates for preset and custom durations', () {
    final end = DateTime(2026, 2, 20, 23);
    for (final (days, start) in [
      (1, DateTime(2026, 2, 20)),
      (7, DateTime(2026, 2, 14)),
      (90, DateTime(2025, 11, 23)),
      (120, DateTime(2025, 10, 24)),
      (365, DateTime(2025, 2, 21)),
    ]) {
      final window = SummaryWindow(days: days, through: end);
      expect(window.start, start);
      expect(window.through, DateTime(2026, 2, 20));
      expect(window.dateAt(0), start);
      expect(window.dateAt(days - 1), window.through);
      expect(window.indexOf(end), days - 1);
      expect(window.indexOf(start), 0);
      expect(window.indexOf(DateTime(2026, 2, 21)), -1);
    }
  });

  test('calendar indices cross leap day and the spring offset change', () {
    // Run in America/New_York to exercise the March 10 DST transition.
    final window = SummaryWindow(days: 14, through: DateTime(2024, 3, 12));
    expect(window.start, DateTime(2024, 2, 28));
    expect(window.dateAt(1), DateTime(2024, 2, 29));
    expect(window.dateAt(11), DateTime(2024, 3, 10));
    expect(window.dateAt(12), DateTime(2024, 3, 11));
    expect(window.indexOf(DateTime(2024, 3, 11, 23)), 12);
  });

  test('only civil dates within the four-digit calendar are supported', () {
    final earliest = SummaryWindow.earliestDate;
    expect(earliest, DateTime(1));
    expect(SummaryWindow.supports(1, earliest), isTrue);
    for (final (days, end) in [
      (-1, earliest),
      (0, earliest),
      (2, earliest),
      (1, DateTime(0, 12, 31)),
      (1, DateTime(10000)),
    ]) {
      expect(SummaryWindow.supports(days, end), isFalse);
      expect(() => SummaryWindow(days: days, through: end), throwsArgumentError);
    }
  });

  test('large sparse windows retain empty indexed days and real zeros', () {
    final end = DateTime(2024, 12, 31);
    const days = 739251;
    final summary = HistorySummary.calculate(
      days: days,
      through: end,
      entries: [
        (date: end, ratings: {'mood': 0}),
        (date: DateTime(2024, 2, 29), ratings: {'unknown': 8}),
        (date: DateTime.utc(1, 1, 1, 23), ratings: {'mood': 6}),
        (date: DateTime(0, 12, 31), ratings: {'mood': 8}),
        (date: DateTime(2025), ratings: {'mood': 10}),
      ],
      scales: [mood],
    );
    expect(summary.days.length, days);
    expect(summary.days.first.date, DateTime(1));
    expect(summary.days[1].date, DateTime(1, 1, 2));
    expect(summary.days[1].values, isEmpty);
    expect(summary.days.last.values['mood'], 0);
    expect(summary.recordedDays.map((day) => day.date), [DateTime(1), end]);
    expect(summary.average('mood'), 3);
    expect(summary.average('unknown'), isNull);
    expect(() => summary.days[days], throwsRangeError);
    expect(() => summary.days[-1], throwsRangeError);
    expect(() => summary.days[1] = summary.days.first, throwsUnsupportedError);
    expect(() => summary.days[1].values['mood'] = 7, throwsUnsupportedError);
  });

  test('each window keeps its own average instead of reusing one number', () {
    final entries = [
      (date: DateTime(2024, 2, 20), ratings: {'mood': 10}),
      (date: DateTime(2024, 2, 29), ratings: {'mood': 2}),
      (date: date, ratings: {'mood': 8}),
    ];
    double over(int days) => HistorySummary.calculate(
      days: days,
      through: date,
      entries: entries,
      scales: [mood],
    ).average('mood')!;
    expect(over(3), 5);
    expect(over(7), 5);
    expect(over(30), closeTo(20 / 3, 1e-10));
  });
}
