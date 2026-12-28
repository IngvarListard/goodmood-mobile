import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_data.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';

DiaryScale _scale(String id, ScaleContribution contribution) => DiaryScale(
  id: id,
  name: null,
  isRequired: false,
  color: 0xff315c39,
  marker: ScaleMarker.circle,
  contribution: contribution,
  isEnabled: true,
  position: 0,
);

SavedEntry _saved(
  int id, {
  int? minute,
  String? period,
  Map<String, int> ratings = const {},
  String? note,
  DateTime? createdAt,
}) => SavedEntry(
  id: id,
  createdAt: createdAt ?? DateTime.utc(2024, 3, 10, 12),
  entry: Entry(
    date: DateTime(2024, 3, 10),
    ratings: ratings,
    eventMinuteOfDay: minute,
    historicalEventPeriod: period,
    note: note,
  ),
);

void main() {
  final day = DateTime(2024, 3, 10);

  test('sorts exact minutes with ID ties and keeps untimed separate by ID', () {
    final entries = [
      _saved(7, period: 'morning', createdAt: DateTime.utc(2024, 3, 10, 0, 1)),
      _saved(4, minute: 600),
      _saved(9, minute: 0),
      _saved(2, minute: 600),
      _saved(5),
      _saved(3, period: 'evening', createdAt: DateTime.utc(2024, 3, 10, 23)),
      _saved(1, minute: 1439, period: 'evening'),
      _saved(8, minute: 30),
    ];
    final projection = DayReviewProjection.fromEntries(
      date: day,
      entries: entries,
      selectedScaleIds: const [],
    );

    expect(projection.date, day);
    expect(projection.entryCount, 8);
    expect(projection.isEmpty, isFalse);
    expect(projection.timedEntries.map((entry) => entry.id), [9, 8, 2, 4, 1]);
    expect(projection.untimedEntries.map((entry) => entry.id), [3, 5, 7]);

    final exactWithPeriod = projection.timedEntries.last;
    expect(exactWithPeriod.hasExactTime, isTrue);
    expect(exactWithPeriod.hasApproximatePeriod, isFalse);
    expect(exactWithPeriod.eventMinuteOfDay, 1439);
    expect(exactWithPeriod.historicalEventPeriod, 'evening');

    final approximate = projection.untimedEntries.first;
    expect(approximate.eventMinuteOfDay, isNull);
    expect(approximate.hasApproximatePeriod, isTrue);
    expect(approximate.hasUnknownTime, isFalse);
    expect(approximate.historicalEventPeriod, 'evening');

    final unknown = projection.untimedEntries[1];
    expect(unknown.eventMinuteOfDay, isNull);
    expect(unknown.hasApproximatePeriod, isFalse);
    expect(unknown.hasUnknownTime, isTrue);
  });

  test('keeps all entries and computes per-scale statistics with zeros', () {
    final entries = [
      _saved(
        5,
        minute: 300,
        ratings: const {'mood': 7},
      ),
      _saved(
        2,
        minute: 120,
        ratings: const {'mood': 5, 'focus': 10, 'flat': 5},
      ),
      _saved(
        1,
        minute: 60,
        ratings: const {'mood': 3, 'energy': 0, 'focus': 0, 'flat': 5},
      ),
      _saved(
        4,
        minute: 240,
        ratings: const {'mood': 4},
      ),
      _saved(
        3,
        minute: 180,
        ratings: const {'mood': 8, 'flat': 5},
      ),
      _saved(6, minute: 360, note: 'No scores'),
    ];
    final projection = DayReviewProjection.fromEntries(
      date: day,
      entries: entries,
      selectedScaleIds: const ['mood', 'energy', 'anxiety', 'focus', 'flat'],
    );

    expect(projection.entryCount, 6);
    expect(projection.timedEntries.map((entry) => entry.id), [1, 2, 3, 4, 5, 6]);
    expect(projection.timedEntries.last.rating('mood'), isNull);
    expect(projection.scaleStats.keys, [
      'mood',
      'energy',
      'anxiety',
      'focus',
      'flat',
    ]);

    final mood = projection.statsFor('mood')!;
    expect(mood.count, 5);
    expect(mood.minimum, 3);
    expect(mood.mean, closeTo(5.4, 1e-9));
    expect(mood.maximum, 8);
    expect(mood.range, 5);
    expect(mood.delta, 4);
    expect(mood.deltaStatus, DayDeltaStatus.exactOrder);

    final energy = projection.statsFor('energy')!;
    expect(energy.count, 1);
    expect(energy.minimum, 0);
    expect(energy.mean, 0);
    expect(energy.maximum, 0);
    expect(energy.range, isNull);
    expect(energy.delta, isNull);
    expect(energy.deltaStatus, DayDeltaStatus.singleRating);

    final anxiety = projection.statsFor('anxiety')!;
    expect(anxiety.count, 0);
    expect(anxiety.hasValues, isFalse);
    expect(anxiety.minimum, isNull);
    expect(anxiety.mean, isNull);
    expect(anxiety.maximum, isNull);
    expect(anxiety.range, isNull);
    expect(anxiety.delta, isNull);
    expect(anxiety.deltaStatus, DayDeltaStatus.noRatings);

    final focus = projection.statsFor('focus')!;
    expect(focus.count, 2);
    expect(focus.minimum, 0);
    expect(focus.mean, 5);
    expect(focus.maximum, 10);
    expect(focus.range, 10);
    expect(focus.delta, 10);
    expect(focus.deltaStatus, DayDeltaStatus.exactOrder);

    final flat = projection.statsFor('flat')!;
    expect(flat.count, 3);
    expect(flat.minimum, 5);
    expect(flat.mean, 5);
    expect(flat.maximum, 5);
    expect(flat.range, 0);
    expect(flat.delta, 0);
    expect(flat.deltaStatus, DayDeltaStatus.exactOrder);
  });

  test('marks delta ambiguous when a rated entry lacks an exact minute', () {
    final entries = [
      _saved(1, minute: 60, ratings: const {'mood': 3, 'energy': 2}),
      _saved(2, minute: 120, ratings: const {'mood': 8, 'energy': 4}),
      _saved(3, period: 'morning', ratings: const {'mood': 5}),
      _saved(4, ratings: const {'mood': 9}),
    ];
    final projection = DayReviewProjection.fromEntries(
      date: day,
      entries: entries,
      selectedScaleIds: const ['mood', 'energy'],
    );

    final mood = projection.statsFor('mood')!;
    expect(mood.count, 4);
    expect(mood.minimum, 3);
    expect(mood.mean, 6.25);
    expect(mood.maximum, 9);
    expect(mood.range, 6);
    expect(mood.delta, isNull);
    expect(mood.deltaStatus, DayDeltaStatus.ambiguousTime);

    final energy = projection.statsFor('energy')!;
    expect(energy.count, 2);
    expect(energy.minimum, 2);
    expect(energy.mean, 3);
    expect(energy.maximum, 4);
    expect(energy.range, 2);
    expect(energy.delta, 2);
    expect(energy.deltaStatus, DayDeltaStatus.exactOrder);

    final allUntimed = DayReviewProjection.fromEntries(
      date: day,
      entries: [
        _saved(7, period: 'evening', ratings: const {'mood': 1}),
        _saved(6, ratings: const {'mood': 4}),
      ],
      selectedScaleIds: const ['mood'],
    );
    expect(allUntimed.timedEntries, isEmpty);
    expect(allUntimed.untimedEntries.map((entry) => entry.id), [6, 7]);
    final untimedStats = allUntimed.statsFor('mood')!;
    expect(untimedStats.count, 2);
    expect(untimedStats.range, 3);
    expect(untimedStats.delta, isNull);
    expect(untimedStats.deltaStatus, DayDeltaStatus.ambiguousTime);

    final singleUntimed = DayReviewProjection.fromEntries(
      date: day,
      entries: [_saved(8, ratings: const {'mood': 0})],
      selectedScaleIds: const ['mood'],
    );
    final single = singleUntimed.statsFor('mood')!;
    expect(single.count, 1);
    expect(single.minimum, 0);
    expect(single.mean, 0);
    expect(single.maximum, 0);
    expect(single.range, isNull);
    expect(single.delta, isNull);
    expect(single.deltaStatus, DayDeltaStatus.singleRating);
  });

  test('projects State with the existing formula and excludes missing scores', () {
    final definitions = [
      _scale('mood', ScaleContribution.direct),
      _scale('anxiety', ScaleContribution.reverse),
      _scale('focus', ScaleContribution.none),
    ];
    final entries = [
      _saved(1, minute: 60, ratings: const {'mood': 8, 'anxiety': 8}),
      _saved(2, minute: 120, ratings: const {'mood': 8, 'focus': 0}),
      _saved(3, minute: 180, ratings: const {'focus': 0}),
    ];
    final projection = DayReviewProjection.fromEntries(
      date: day,
      entries: entries,
      selectedScaleIds: const [summaryScaleId],
      scales: definitions,
    );

    expect(projection.entryCount, 3);
    final state = projection.statsFor(summaryScaleId)!;
    expect(state.count, 2);
    expect(state.minimum, 5);
    expect(state.mean, 6.5);
    expect(state.maximum, 8);
    expect(state.range, 3);
    expect(state.delta, 3);
    expect(state.deltaStatus, DayDeltaStatus.exactOrder);

    final withUntimed = DayReviewProjection.fromEntries(
      date: day,
      entries: [
        ...entries,
        _saved(4, ratings: const {'mood': 6}),
      ],
      selectedScaleIds: const [summaryScaleId],
      scales: definitions,
    );
    final ambiguous = withUntimed.statsFor(summaryScaleId)!;
    expect(ambiguous.count, 3);
    expect(ambiguous.minimum, 5);
    expect(ambiguous.mean, closeTo(19 / 3, 1e-9));
    expect(ambiguous.maximum, 8);
    expect(ambiguous.range, 3);
    expect(ambiguous.delta, isNull);
    expect(ambiguous.deltaStatus, DayDeltaStatus.ambiguousTime);
  });

  test('empty day has no entries and selected scales report no ratings', () {
    final projection = DayReviewProjection.fromEntries(
      date: DateTime(2024, 3, 10, 23, 59),
      entries: const [],
      selectedScaleIds: const ['mood'],
    );
    expect(projection.date, day);
    expect(projection.isEmpty, isTrue);
    expect(projection.entryCount, 0);
    expect(projection.timedEntries, isEmpty);
    expect(projection.untimedEntries, isEmpty);
    final mood = projection.statsFor('mood')!;
    expect(mood.count, 0);
    expect(mood.deltaStatus, DayDeltaStatus.noRatings);
  });
}
