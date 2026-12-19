import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_schema.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';
import 'package:sqflite/sqflite.dart';

import '../integration_test/historical_entry_fixture.dart';
import 'support/host_sqlite.dart';

const _draft = DiaryScaleDraft(
  name: 'Synthetic scale',
  isRequired: false,
  color: 0xff4b7657,
  marker: ScaleMarker.diamond,
  contribution: ScaleContribution.none,
);
const _ratings = {'mood': 5, 'energy': 4, 'anxiety': 3};

final _day = DateTime(2024, 1, 2);

Future<EntryRepository> _open(HostDatabase file) =>
    EntryRepository.open(databasePath: file.path, now: () => _day);

Future<T> _sql<T>(HostDatabase file, Future<T> Function(Database) run) async {
  final db = await openDatabase(
    file.path,
    singleInstance: false,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
  );
  try {
    return await run(db);
  } finally {
    await db.close();
  }
}

Future<String> _triggerSql(Database db) async {
  final rows = await db.rawQuery('''
    SELECT sql FROM sqlite_master
    WHERE type = 'trigger' AND name = 'hidden_series_insert'
  ''');
  return rows.single['sql'] as String;
}

Future<List<List<Map<String, Object?>>>> _data(Database db) async => [
  await db.query('entries', orderBy: 'id'),
  await db.query('entry_ratings', orderBy: 'entry_id, scale_id'),
  await db.query('diary_scales', orderBy: 'id'),
  await db.query('hidden_series', orderBy: 'scale_id'),
];

Future<void> _hideWithSql(Database db, String id) async {
  await db.insert('hidden_series', {'scale_id': id});
}

void main() {
  setUpAll(initHostSqlite);

  test('sleep persists only as visibility in a fresh database', () async {
    final file = await HostDatabase.create();
    addTearDown(file.dispose);
    final repo = await _open(file);
    final int entryId;
    try {
      final catalog = repo.scaleCatalog;
      expect(await catalog.readHiddenSeries(), isEmpty);
      await catalog.setSeriesVisible(sleepSeriesId, false);
      await catalog.setSeriesVisible('mood', false);
      for (final visible in [true, false]) {
        await expectLater(
          catalog.setSeriesVisible('unknown', visible),
          throwsA(
            isA<DiaryScaleCatalogException>().having(
              (error) => error.code,
              'code',
              'not_found',
            ),
          ),
        );
      }
      final custom = await catalog.create(_draft);
      expect(custom, matches(r'^custom-[0-9a-f]{32}$'));
      expect(
        (await catalog.readAll()).map((scale) => scale.id),
        isNot(contains(sleepSeriesId)),
      );
      entryId = await repo.create(
        Entry(date: _day, ratings: _ratings, sleepMinutes: 0),
      );
    } finally {
      await repo.close();
    }

    await _sql(file, (db) async {
      expect(await db.getVersion(), 17);
      await expectLater(
        _hideWithSql(db, 'unknown'),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        db.insert('entry_ratings', {
          'entry_id': entryId,
          'scale_id': sleepSeriesId,
          'value': 5,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    final reopened = await _open(file);
    try {
      final catalog = reopened.scaleCatalog;
      expect(await catalog.readHiddenSeries(), {sleepSeriesId, 'mood'});
      expect((await reopened.readById(entryId))!.entry.ratings, _ratings);
      await catalog.setSeriesVisible(sleepSeriesId, true);
      expect(await catalog.readHiddenSeries(), {'mood'});
    } finally {
      await reopened.close();
    }
  });

  test('v16 trigger replacement rolls back before commit and can retry', () async {
    final file = await HostDatabase.create();
    final fresh = await HostDatabase.create();
    addTearDown(file.dispose);
    addTearDown(fresh.dispose);

    final repo = await _open(file);
    try {
      final custom = await repo.scaleCatalog.create(_draft);
      await repo.create(
        Entry(
          date: _day,
          ratings: {..._ratings, custom: 7},
          sleepMinutes: 435,
        ),
      );
      await repo.scaleCatalog.setSeriesVisible(custom, false);
      await repo.scaleCatalog.setSeriesVisible(summaryScaleId, false);
    } finally {
      await repo.close();
    }

    final before = await _sql(file, (db) async {
      await restoreV16HiddenSeriesTrigger(db);
      // Make final schema validation fail after replacing the trigger.
      await db.execute('DROP INDEX insight_conditions_scale_id');
      return (
        data: await _data(db),
        trigger: await _triggerSql(db),
      );
    });
    await expectLater(_open(file), throwsStateError);
    await _sql(file, (db) async {
      expect(await db.getVersion(), 16);
      expect(await _data(db), before.data);
      expect(await _triggerSql(db), before.trigger);
      await expectLater(
        _hideWithSql(db, sleepSeriesId),
        throwsA(isA<DatabaseException>()),
      );
      await db.execute(InsightSchema.conditionsScaleIndex);
    });

    await (await _open(file)).close();
    await (await _open(fresh)).close();
    final freshTrigger = await _sql(fresh, _triggerSql);
    await _sql(file, (db) async {
      expect(await db.getVersion(), 17);
      expect(await _data(db), before.data);
      expect(await _triggerSql(db), freshTrigger);
      await _hideWithSql(db, sleepSeriesId);
      await expectLater(
        _hideWithSql(db, 'unknown'),
        throwsA(isA<DatabaseException>()),
      );
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    });
  });
}
