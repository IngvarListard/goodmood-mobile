import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';

import 'support/host_sqlite.dart';

void main() {
  setUpAll(initHostSqlite);

  late EntryRepository repository;
  setUp(() async {
    final db = await HostDatabase.create();
    addTearDown(db.dispose);
    repository = await EntryRepository.open(
      databasePath: db.path,
      now: () => DateTime.utc(2024, 3, 13, 12),
    );
    addTearDown(repository.close);
  });

  Future<int> add(DateTime date, int mood) => repository.create(
    Entry(date: date, ratings: {'mood': mood, 'energy': 4, 'anxiety': 4}),
  );

  final last = DateTime(2024, 3, 12);
  final leap = DateTime(2024, 2, 29);
  for (final (days, first) in [
    (90, DateTime(2023, 12, 14)),
    (120, DateTime(2023, 11, 14)),
    (365, DateTime(2023, 3, 14)),
  ]) {
    test('$days days include both bounds and only active ratings', () async {
      await add(DateTime(first.year, first.month, first.day - 1), 10);
      await add(first, 6);
      await add(first, 8);
      await add(leap, 4);
      final trashed = await add(DateTime(2024, 3, 10), 10);
      await repository.moveToTrash(trashed);
      await add(last, 0);
      await add(DateTime(2024, 3, 13), 10);

      final summary = await repository.readSummary(
        days: days,
        through: DateTime(2024, 3, 12, 23),
      );
      expect(summary.days.length, days);
      expect(summary.days.first.date, first);
      expect(summary.days.last.date, last);
      expect(summary.days[days - 13].date, leap);
      expect(summary.days[days - 3].date, DateTime(2024, 3, 10));
      expect(summary.days[days - 3].values, isEmpty);
      expect(summary.days[days - 2].date, DateTime(2024, 3, 11));
      expect(summary.days[days - 2].values, isEmpty);
      expect(summary.recordedDays.map((day) => day.date), [first, leap, last]);
      expect(summary.recordedDays.map((day) => day.values['mood']), [7, 4, 0]);
      expect(summary.average('mood'), 11 / 3);
      expect(summary.average('focus'), isNull);
    });
  }

  test('one-day reads distinguish an observed zero from an empty day', () async {
    await add(leap, 6);
    await add(last, 0);
    final observed = await repository.readSummary(days: 1, through: last);
    expect(observed.days.single.date, last);
    expect(observed.recordedDays.single.values['mood'], 0);
    expect(observed.average('mood'), 0);

    final dayBefore = DateTime(2024, 3, 11);
    final empty = await repository.readSummary(days: 1, through: dayBefore);
    expect(empty.days.single.date, dayBefore);
    expect(empty.days.single.values, isEmpty);
    expect(empty.recordedDays, isEmpty);
    expect(empty.average('mood'), isNull);
  });

  test('sparse SQLite reads reach the first supported date without truncation', () async {
    final earliest = DateTime(1);
    final through = DateTime(2023, 12, 31);
    const days = 738885;
    await add(earliest, 8);
    await add(through, 2);
    await add(last, 10);

    final summary = await repository.readSummary(days: days, through: through);
    expect(summary.days.length, days);
    expect(summary.days.first.date, earliest);
    expect(summary.days[1].date, DateTime(1, 1, 2));
    expect(summary.days[1].values, isEmpty);
    expect(summary.recordedDays.map((day) => day.date), [earliest, through]);
    expect(summary.average('mood'), 5);
    await expectLater(
      repository.readSummary(days: days + 1, through: through),
      throwsArgumentError,
    );
  });
}
