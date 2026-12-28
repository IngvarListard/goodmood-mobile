import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_data.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';

import 'support/host_sqlite.dart';

void main() {
  setUpAll(initHostSqlite);

  test('readDay selects one local day of active entries without scores', () async {
    final db = await HostDatabase.create();
    final repository = await EntryRepository.open(
      databasePath: db.path,
      now: () => DateTime.utc(2024, 3, 13, 12),
    );
    addTearDown(() async {
      await repository.close();
      await db.dispose();
    });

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
    final first = await repository.create(
      Entry(
        date: day,
        ratings: const {'mood': 5},
        eventMinuteOfDay: 600,
        note: 'First',
      ),
    );
    final second = await repository.create(
      Entry(
        date: day,
        ratings: const {},
        eventMinuteOfDay: 600,
        note: 'Second',
      ),
    );
    final sleepOnly = await repository.create(
      Entry(
        date: day,
        ratings: const {},
        sleepMinutes: 420,
        eventMinuteOfDay: 0,
      ),
    );
    final unknown = await repository.create(
      Entry(date: day, ratings: const {'mood': 7}),
    );
    final approximate = await repository.create(
      Entry(
        date: day,
        ratings: const {'mood': 2},
        historicalEventPeriod: 'morning',
      ),
    );
    final noteOnly = await repository.create(
      Entry(date: day, ratings: const {}, note: 'Note only'),
    );
    final trashed = await repository.create(
      Entry(
        date: day,
        ratings: const {'mood': 1},
        eventMinuteOfDay: 30,
        note: 'Trashed',
      ),
    );
    await repository.moveToTrash(trashed);
    await repository.create(
      Entry(date: DateTime(2024, 3, 11), ratings: const {}, note: 'Other day'),
    );

    final entries = await repository.readDay(day);
    expect(entries.map((entry) => entry.id), [
      sleepOnly,
      first,
      second,
      unknown,
      approximate,
      noteOnly,
    ]);
    final byId = {for (final entry in entries) entry.id: entry};
    expect(byId[sleepOnly]!.entry.sleepMinutes, 420);
    expect(byId[sleepOnly]!.entry.ratings, isEmpty);
    expect(byId[second]!.entry.note, 'Second');
    expect(byId[first]!.entry.eventMinuteOfDay, 600);
    expect(byId[unknown]!.entry.eventMinuteOfDay, isNull);
    expect(byId[unknown]!.entry.historicalEventPeriod, isNull);
    expect(byId[approximate]!.entry.eventMinuteOfDay, isNull);
    expect(byId[approximate]!.entry.historicalEventPeriod, 'morning');
    expect(byId[noteOnly]!.entry.ratings, isEmpty);
    expect(byId.containsKey(trashed), isFalse);

    final withClock = await repository.readDay(DateTime(2024, 3, 10, 23, 59));
    expect(withClock.map((entry) => entry.id), [
      sleepOnly,
      first,
      second,
      unknown,
      approximate,
      noteOnly,
    ]);
    expect(await repository.readDay(DateTime(2024, 3, 12)), isEmpty);

    final projection = await loadDayReview(
      store: repository,
      date: day,
      selectedScaleIds: const ['mood'],
    );
    expect(projection.entryCount, 6);
    expect(projection.timedEntries.map((entry) => entry.id), [
      sleepOnly,
      first,
      second,
    ]);
    expect(projection.untimedEntries.map((entry) => entry.id), [
      unknown,
      approximate,
      noteOnly,
    ]);
    final mood = projection.statsFor('mood')!;
    expect(mood.count, 3);
    expect(mood.minimum, 2);
    expect(mood.mean, closeTo(14 / 3, 1e-9));
    expect(mood.maximum, 7);
    expect(mood.range, 5);
    expect(mood.delta, isNull);
    expect(mood.deltaStatus, DayDeltaStatus.ambiguousTime);
  });
}
