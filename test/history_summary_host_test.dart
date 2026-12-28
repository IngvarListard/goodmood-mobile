import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
 import 'package:goodmood_mobile/scales/diary_scale.dart';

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

   test('totals sleep once per active entry on its recorded date', () async {
     for (final scale in await repository.scaleCatalog.readAll()) {
       if (!scale.isRequired) continue;
       await repository.scaleCatalog.update(
         scale.id,
         DiaryScaleDraft(
           name: scale.name,
           isRequired: false,
           color: scale.color,
           marker: scale.marker,
           contribution: scale.contribution,
         ),
       );
     }
     final first = DateTime(2024, 3, 10);
     final middle = DateTime(2024, 3, 11);
     await repository.create(
       Entry(
         date: first,
         sleepMinutes: 540,
         ratings: const {'mood': 8, 'energy': 4, 'anxiety': 4},
       ),
     );
     Future<int> addSleep(DateTime date, int minutes) => repository.create(
       Entry(date: date, ratings: const {}, sleepMinutes: minutes),
     );
     await addSleep(first, 120);
     await repository.moveToTrash(await addSleep(first, 60));
     await addSleep(DateTime(2024, 3, 9), 70);
     await addSleep(DateTime(2024, 3, 13), 80);
     await repository.create(
       Entry(date: middle, ratings: const {}, note: 'Synthetic note'),
     );
     await addSleep(last, 1440);
     await addSleep(last, 61);
 
     final summary = await repository.readSummary(days: 3, through: last);
     expect(summary.days.map((day) => day.sleepMinutes), [660, null, 1501]);
     expect(summary.recordedDays.map((day) => day.date), [first, last]);
     expect(summary.averageSleepMinutes, 1081);
     expect(summary.days.first.values, {
       'mood': 8,
       'energy': 4,
       'anxiety': 4,
       summaryScaleId: 6,
     });
     expect(summary.days.last.values, isEmpty);
     expect(summary.average(summaryScaleId), 6);
   });
 
  test('counts every active entry once including note-only and sleep-only', () async {
    for (final scale in await repository.scaleCatalog.readAll()) {
      if (!scale.isRequired) continue;
      await repository.scaleCatalog.update(
        scale.id,
        DiaryScaleDraft(
          name: scale.name,
          isRequired: false,
          color: scale.color,
          marker: scale.marker,
          contribution: scale.contribution,
        ),
      );
    }
    final day = DateTime(2024, 3, 10);
    await repository.create(Entry(date: day, ratings: const {'mood': 6}));
    await repository.create(
      Entry(date: day, ratings: const {}, note: 'Note only'),
    );
    await repository.create(
      Entry(date: day, ratings: const {}, sleepMinutes: 0),
    );
    await repository.create(
      Entry(date: day, ratings: const {'energy': 4}, sleepMinutes: 300),
    );
    final trashed = await repository.create(
      Entry(date: day, ratings: const {'mood': 1}, note: 'Trashed'),
    );
    await repository.moveToTrash(trashed);
    final noteDay = DateTime(2024, 3, 11);
    await repository.create(
      Entry(date: noteDay, ratings: const {}, note: 'Only note'),
    );

    final summary = await repository.readSummary(days: 2, through: noteDay);
    expect(summary.days.map((day) => day.entryCount), [4, 1]);
    expect(summary.days[0].values, {
      'mood': 6,
      'energy': 4,
      summaryScaleId: 5,
    });
    expect(summary.days[0].sleepMinutes, 300);
    expect(summary.days[1].values, isEmpty);
    expect(summary.days[1].sleepMinutes, isNull);
    expect(summary.recordedDays.map((day) => day.date), [day]);
  });

  test('sleep averages include observed zero but exclude missing sleep', () async {
     await repository.create(
       Entry(
         date: DateTime(2024, 3, 10),
         sleepMinutes: 435,
         ratings: const {'mood': 6, 'energy': 4, 'anxiety': 4},
       ),
     );
     final missing = DateTime(2024, 3, 11);
     await add(missing, 6);
     await repository.create(
       Entry(
         date: last,
         sleepMinutes: 0,
         ratings: const {'mood': 6, 'energy': 4, 'anxiety': 4},
       ),
     );
 
     final summary = await repository.readSummary(days: 3, through: last);
     expect(summary.days.map((day) => day.sleepMinutes), [435, null, 0]);
     expect(summary.averageSleepMinutes, 218);
     final zeroOnly = await repository.readSummary(days: 1, through: last);
     expect(zeroOnly.averageSleepMinutes, 0);
     final noSleep = await repository.readSummary(days: 1, through: missing);
     expect(noSleep.averageSleepMinutes, isNull);
   });
 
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
