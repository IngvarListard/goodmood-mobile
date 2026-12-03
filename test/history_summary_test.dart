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

  test('accepts only 3, 7 and 30 day windows', () {
    HistorySummary calculate(int days) => HistorySummary.calculate(
      days: days,
      through: date,
      entries: const [],
      scales: [mood],
    );
    expect(calculate(3).days, hasLength(3));
    expect(calculate(7).days, hasLength(7));
    expect(calculate(30).days, hasLength(30));
    expect(() => calculate(14), throwsArgumentError);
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
