import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity_schema.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_schema.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'historical_entry_fixture.dart' show withoutFixedRatings;

const _groupKeys = ['movement', 'social', 'tasks', 'rest'];
const _activityKeys = [
  'walk',
  'gym',
  'bike',
  'family',
  'friends',
  'meet',
  'work',
  'study',
  'home',
  'read',
  'movie',
  'games',
];
const _activeId = 41;
const _trashId = 42;
const _purgedId = 43;
const _historicalActivity = 'synthetic historical walk';
const _historicalEffect = 'synthetic historical effect';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String testPath;

  setUp(() async {
    testPath = path.join(
      await getDatabasesPath(),
      'synthetic_activity_migration_test.db',
    );
    await deleteDatabase(testPath);
  });
  tearDown(() => deleteDatabase(testPath));

  testWidgets('fresh database seeds once and enforces activity references', (
    _,
  ) async {
    var now = DateTime.utc(2024);
    final repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    addTearDown(repository.close);
    final entry = Entry(
      date: DateTime(2020),
      ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
    );
    final firstId = await repository.create(entry);
    final otherId = await repository.create(entry);

    await _withSql(testPath, (db) async {
      await _expectStarterCatalog(db);
      final activity = {
        'name': 'Synthetic custom activity',
        'name_key': null,
        'icon_kind': 'emoji',
        'icon_value': '👩🏽‍🚀',
        'position': 3,
        'archived': 0,
      };
      for (final groupId in [null, 999]) {
        await expectLater(
          db.insert('activities', {...activity, 'group_id': groupId}),
          throwsA(isA<DatabaseException>()),
        );
      }
      final customId = await db.insert('activities', {
        ...activity,
        'group_id': 1,
      });
      expect(customId, greaterThan(12));

      Future<int> link(int entryId, int activityId) => db.insert(
        'entry_activities',
        {'entry_id': entryId, 'activity_id': activityId},
      );
      await link(firstId, 1);
      await link(firstId, customId);
      await link(otherId, 1);
      await expectLater(link(firstId, 1), throwsA(isA<DatabaseException>()));
      await expectLater(link(firstId, 999), throwsA(isA<DatabaseException>()));
      await expectLater(link(999, 1), throwsA(isA<DatabaseException>()));
      expect(await db.query('entry_activities'), hasLength(3));
      await expectLater(
        db.delete('activity_groups', where: 'id = ?', whereArgs: [1]),
        throwsA(isA<DatabaseException>()),
      );
    });

    await repository.moveToTrash(firstId);
    await _withSql(testPath, (db) async {
      expect(await db.query('entry_activities'), hasLength(3));
      await expectLater(
        db.delete(
          'activities',
          where: 'name = ?',
          whereArgs: ['Synthetic custom activity'],
        ),
        throwsA(isA<DatabaseException>()),
      );
    });

    // Purge from the repository connection to check it enforces the cascade.
    now = now.add(const Duration(days: 31));
    await repository.purgeExpiredTrash();
    await _withSql(testPath, (db) async {
      expect(await db.query('entry_activities'), [
        {'entry_id': otherId, 'activity_id': 1},
      ]);
      expect(await db.query('activities'), hasLength(13));
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    });
  });

  testWidgets(
    'v11 to v13 preserves entries, trash, markers and legacy fields',
    (_) async {
      final now = DateTime.utc(2024, 1, 2);
      await _createV11Fixture(testPath, now.subtract(const Duration(days: 1)));
      final before = await _withSql(testPath, (db) async {
        expect(await db.getVersion(), 11);
        return _readPriorRows(db);
      });

      final repository = await EntryRepository.open(
        databasePath: testPath,
        now: () => now,
      );
      try {
        expect((await repository.readAll()).map((entry) => entry.id), [
          _activeId,
        ]);
        expect((await repository.readTrash()).map((entry) => entry.id), [
          _trashId,
        ]);
      } finally {
        await repository.close();
      }
      await _withSql(testPath, (db) async {
        await _expectStarterCatalog(db);
        final after = await _readPriorRows(db);
        expect(after, {
          ...before,
          'entries': before['entries']!.map(withoutFixedRatings).toList(),
        });
        final bytes =
            after['legacy_archive']!.single['ciphertext'] as Uint8List;
        final document = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        expect(
          document['values'],
          containsPair('activity', _historicalActivity),
        );
        expect(document['values'], containsPair('effect', _historicalEffect));
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      });
    },
  );

  testWidgets(
    'reopen does not duplicate or recreate customized activity seeds',
    (_) async {
      await _openAndCloseRepository(testPath);
      final (groups, activities) = await _withSql(testPath, (db) async {
        expect(
          await db.update(
            'activity_groups',
            {'name': 'Synthetic renamed group', 'name_key': null},
            where: 'id = ?',
            whereArgs: [1],
          ),
          1,
        );
        await db.transaction((txn) async {
          for (final (id, position) in [(1, 3), (2, 0), (1, 1)]) {
            expect(
              await txn.update(
                'activities',
                {'position': position},
                where: 'id = ?',
                whereArgs: [id],
              ),
              1,
            );
          }
          expect(
            await txn.delete('activities', where: 'id = ?', whereArgs: [12]),
            1,
          );
        });
        return (
          await db.query('activity_groups', orderBy: 'id'),
          await db.query('activities', orderBy: 'id'),
        );
      });

      await _openAndCloseRepository(testPath);
      await _withSql(testPath, (db) async {
        expect(await db.query('activity_groups', orderBy: 'id'), groups);
        expect(await db.query('activities', orderBy: 'id'), activities);
        expect(await db.delete('activities'), 11);
        expect(await db.delete('activity_groups'), 4);
      });

      await _openAndCloseRepository(testPath);
      await _withSql(testPath, (db) async {
        expect(await db.query('activity_groups'), isEmpty);
        expect(await db.query('activities'), isEmpty);
        expect(await db.query('entry_activities'), isEmpty);
      });
    },
  );

  testWidgets(
    'v12 normalizes ratings and preserves activity links after reopen',
    (_) async {
      final now = DateTime.utc(2024, 1, 2);
      await _createFixedFixture(testPath, now, version: 12);
      for (var attempt = 0; attempt < 2; attempt++) {
        final repo = await EntryRepository.open(
          databasePath: testPath,
          now: () => now,
        );
        try {
          final active = (await repo.readAll()).single;
          final trashed = (await repo.readTrash()).single;
          expect(active.entry.ratings, {'mood': 4, 'energy': 5, 'anxiety': 6});
          expect(trashed.entry.ratings, {'mood': 5, 'focus': 0});
          expect(trashed.entry.sleepMinutes, 433);
          expect(active.activities.single.id, 1);
          expect(trashed.activities.single.id, 2);
          expect((await repo.scaleCatalog.readAll()).map((scale) => scale.id), [
            summaryScaleId,
            ...builtinDiaryScaleIds,
          ]);
        } finally {
          await repo.close();
        }
      }
      await _withSql(testPath, (db) async {
        final columns = (await db.rawQuery('PRAGMA table_info(entries)'))
            .map((column) => column['name']);
        expect(
          columns.toSet().intersection(builtinDiaryScaleIds.toSet()),
          isEmpty,
        );
        expect(
          await db.query('diary_scales', orderBy: 'position'),
          DiaryScaleSchema.starterRows,
        );
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      });
    },
  );

  testWidgets('failed v12 rating backfill rolls back schema, links and rows', (
    _,
  ) async {
    final now = DateTime.utc(2024, 1, 2);
    await _createFixedFixture(testPath, now, version: 12);
    final before = await _withSql(testPath, (db) async {
      await db.update(
        'entries',
        {'focus': 11},
        where: 'id = ?',
        whereArgs: [_trashId],
      );
      return (
        schema: await db.query('sqlite_master', orderBy: 'name'),
        rows: await _readPriorRows(db),
        links: await db.query('entry_activities', orderBy: 'entry_id'),
      );
    });
    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsA(isA<DatabaseException>()),
    );
    await _withSql(testPath, (db) async {
      expect(await db.getVersion(), 12);
      expect(await db.query('sqlite_master', orderBy: 'name'), before.schema);
      expect(await _readPriorRows(db), before.rows);
      expect(
        await db.query('entry_activities', orderBy: 'entry_id'),
        before.links,
      );
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await db.update(
        'entries',
        {'focus': 0},
        where: 'id = ?',
        whereArgs: [_trashId],
      );
    });
    await _openAndCloseRepository(testPath);
  });

  testWidgets('catalog edits preserve sparse values and persisted visibility', (
    _,
  ) async {
    final date = DateTime(2020);
    const core = {'mood': 0, 'energy': 1, 'anxiety': 2};
    var repo = await EntryRepository.open(databasePath: testPath);
    final withoutFocusId = await repo.create(Entry(date: date, ratings: core));
    final withFocusId = await repo.create(
      Entry(date: date, ratings: {...core, 'focus': 0}),
    );
    final custom = await repo.scaleCatalog.create(
      const DiaryScaleDraft(
        name: 'Synthetic scale',
        isRequired: true,
        color: 0xff4b7657,
        marker: ScaleMarker.diamond,
        contribution: ScaleContribution.none,
      ),
    );
    final second = await repo.scaleCatalog.create(
      const DiaryScaleDraft(
        name: 'Synthetic scale',
        isRequired: false,
        color: 0xff4b7657,
        marker: ScaleMarker.diamond,
        contribution: ScaleContribution.direct,
      ),
    );
    expect(custom, isNot(second));
    await repo.scaleCatalog.setEnabled('focus', false);
    await repo.scaleCatalog.setSeriesVisible('focus', false);
    await repo.scaleCatalog.setSeriesVisible(summaryScaleId, false);
    final active = [custom, second, 'mood', 'energy', 'anxiety', 'aggression'];
    await repo.scaleCatalog.reorder(active);
    await expectLater(
      repo.create(Entry(date: date, ratings: core)),
      throwsA(isA<EntryWriteRolledBack>()),
    );
    final withFocus = (await repo.readById(withFocusId))!;
    await repo.update(
      withFocus,
      Entry(date: date, ratings: {...core, 'focus': 4}),
    );
    final withoutFocus = (await repo.readById(withoutFocusId))!;
    await expectLater(
      repo.update(
        withoutFocus,
        Entry(date: date, ratings: {...core, 'focus': 4}),
      ),
      throwsA(isA<EntryWriteRolledBack>()),
    );
    await repo.close();

    repo = await EntryRepository.open(databasePath: testPath);
    try {
      final catalog = repo.scaleCatalog;
      expect(
        (await catalog.readAll())
            .where((scale) => scale.isEnabled)
            .map((scale) => scale.id),
        [summaryScaleId, ...active],
      );
      expect(await catalog.readHiddenSeries(), {'focus', summaryScaleId});
      final saved = (await repo.readById(withFocusId))!;
      expect(saved.entry.ratings, {...core, 'focus': 4});
      await repo.update(saved, Entry(date: date, ratings: core));
      await catalog.setEnabled('focus', true);
      expect(await catalog.readHiddenSeries(), {'focus', summaryScaleId});
      expect((await repo.readById(withFocusId))!.entry.ratings, core);
      for (final scale in await catalog.readAll()) {
        // Производный ряд нельзя отключить (D49).
        if (scale.id != summaryScaleId) {
          await catalog.setEnabled(scale.id, false);
        }
      }
      await expectLater(
        repo.create(Entry(date: date, ratings: const {}, eventMinuteOfDay: 0)),
        throwsArgumentError,
      );
      final activityOnly = await repo.create(
        Entry(date: date, ratings: const {}),
        activityIds: {1},
      );
      final diary = (await repo.readById(activityOnly))!;
      expect(diary.entry.ratings, isEmpty);
      expect(diary.activities.single.id, 1);
    } finally {
      await repo.close();
    }
  });
}

Future<T> _withSql<T>(String dbPath, Future<T> Function(Database) run) async {
  final db = await openDatabase(
    dbPath,
    singleInstance: false,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
  );
  try {
    return await run(db);
  } finally {
    await db.close();
  }
}

Future<void> _openAndCloseRepository(String dbPath) async {
  final repository = await EntryRepository.open(databasePath: dbPath);
  await repository.close();
}

Future<void> _expectStarterCatalog(Database db) async {
  expect(await db.getVersion(), 16);
  expect(await db.query('activity_groups', orderBy: 'id'), [
    for (final (index, key) in _groupKeys.indexed)
      {'id': index + 1, 'name': null, 'name_key': key, 'position': index},
  ]);
  expect(await db.query('activities', orderBy: 'id'), [
    for (final (index, key) in _activityKeys.indexed)
      {
        'id': index + 1,
        'group_id': index ~/ 3 + 1,
        'name': null,
        'name_key': key,
        'icon_kind': 'builtin',
        'icon_value': key,
        'position': index % 3,
        'archived': 0,
      },
  ]);
  expect(await db.query('entry_activities'), isEmpty);
}

Future<Map<String, List<Map<String, Object?>>>> _readPriorRows(
  Database db,
) async => {
  for (final table in [
    'entries',
    'entry_tombstones',
    'legacy_provenance',
    'legacy_archive',
  ])
    table: await db.query(table, orderBy: 'rowid'),
};

Future<void> _createV11Fixture(String dbPath, DateTime deletedAt) =>
    _createFixedFixture(dbPath, deletedAt, version: 11);

Future<void> _createFixedFixture(
  String dbPath,
  DateTime deletedAt, {
  required int version,
}) async {
  final db = await openDatabase(
    dbPath,
    version: version,
    singleInstance: false,
    onCreate: (db, _) async {
      for (final statement in _v11Schema) {
        await db.execute(statement);
      }
      await db.insert('preferences', {
        'id': 1,
        'language': 'system',
        'theme': 'system',
      });
      for (var slot = 0; slot < 4; slot++) {
        await db.insert('reminder_settings', {'slot': slot, 'enabled': 0});
      }
      await db.insert('entries', {
        'id': _activeId,
        'date': '2020-01-02',
        'created_at': 123456,
        'stable_id': '11111111-1111-4111-8111-111111111111',
        'mood': 4,
        'energy': 5,
        'anxiety': 6,
        'note': 'synthetic active',
        'event_minute_of_day': 600,
      });
      await db.insert('entries', {
        'id': _trashId,
        'date': '2020-01-03',
        'mood': 5,
        'note': 'synthetic imported trash',
        'sleep_minutes': 433,
        'historical_created_at': '2020-01-03 evening',
        'focus': 0,
        'historical_event_period': 'evening',
        'deleted_at': deletedAt.microsecondsSinceEpoch,
        'stable_id': '22222222-2222-4222-8222-222222222222',
      });
      // The v11 trigger copies a trashed entry's identity into its marker.
      await db.insert('entry_tombstones', {'id': _trashId});
      await db.insert('entry_tombstones', {
        'id': _purgedId,
        'stable_id': '33333333-3333-4333-8333-333333333333',
      });
      const identity = {
        'source_id': '12345678-1234-4123-8123-123456789abc',
        'owner_id': 1,
        'entity_table': 'entries',
        'entity_key': '42',
      };
      await db.insert('legacy_provenance', {...identity, 'local_id': _trashId});
      // v11 stores these fields in a legacy document, not the entries table.
      // As in mobile_backup_test.dart, synthetic document bytes serve as the BLOB.
      final document = Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'version': 1,
            'hash': '0' * 64,
            'values': {
              'id': 42,
              'user_id': 1,
              'activity': _historicalActivity,
              'effect': _historicalEffect,
              'sleep_hours': 7.21,
              'template': null,
              'state_label': null,
              'state_period_id': null,
            },
            'links': {},
          }),
        ),
      );
      await db.insert('legacy_archive', {...identity, 'ciphertext': document});
      if (version == 12) {
        for (final statement in ActivitySchema.statements) {
          await db.execute(statement);
        }
        await ActivitySchema.seedStarterCatalog(db);
        await db.insert('entry_activities', {
          'entry_id': _activeId,
          'activity_id': 1,
        });
        await db.insert('entry_activities', {
          'entry_id': _trashId,
          'activity_id': 2,
        });
      }
    },
  );
  await db.close();
}

// Snapshot of EntryRepository.open's v11 onCreate SQL, including stable-ID
// indexes/triggers. Keep the whitespace in entries/insights/state_periods:
// the production repository validates those sqlite_master definitions exactly.
const _v11Uuid =
    "lower(hex(randomblob(4))) || '-' || lower(hex(randomblob(2))) || '-4' || substr(lower(hex(randomblob(2))), 2) || '-' || substr('89ab', (random() & 3) + 1, 1) || substr(lower(hex(randomblob(2))), 2) || '-' || lower(hex(randomblob(6)))";
const _v11Schema = [
  '''CREATE TABLE entries (
            id INTEGER PRIMARY KEY,
            date TEXT NOT NULL,
            created_at INTEGER,
            mood INTEGER NOT NULL,
            energy INTEGER,
            anxiety INTEGER,
            focus INTEGER,
            aggression INTEGER,
            sleep_minutes INTEGER,
            note TEXT
          , deleted_at INTEGER, state_label TEXT, historical_created_at TEXT, stable_id TEXT, event_minute_of_day INTEGER CHECK (event_minute_of_day IS NULL OR (typeof(event_minute_of_day) = 'integer' AND event_minute_of_day BETWEEN 0 AND 1439)), historical_event_period TEXT CHECK (historical_event_period IS NULL OR historical_event_period IN ('morning', 'day', 'evening')))''',
  'CREATE TABLE entry_tombstones (id INTEGER PRIMARY KEY, stable_id TEXT)',
  '''CREATE TABLE insights (
            id INTEGER PRIMARY KEY,
            context TEXT NOT NULL,
            category TEXT NOT NULL,
            advice TEXT NOT NULL,
            identity TEXT,
            entry_id INTEGER,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER
          , state_label TEXT, period_label TEXT)''',
  '''CREATE TABLE state_periods (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            start_date TEXT NOT NULL,
            end_date TEXT,
            state_label TEXT NOT NULL,
            CHECK (end_date IS NULL OR start_date <= end_date)
          )''',
  'CREATE UNIQUE INDEX state_periods_one_open ON state_periods ((1)) WHERE end_date IS NULL',
  '''CREATE TABLE preferences (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            language TEXT NOT NULL CHECK (language IN ('system', 'russian', 'english')),
            theme TEXT NOT NULL CHECK (theme IN ('system', 'light', 'dark'))
          )''',
  'CREATE TABLE reminder_settings (slot INTEGER PRIMARY KEY NOT NULL, minute INTEGER NULL, enabled INTEGER NOT NULL)',
  '''CREATE TABLE legacy_provenance (
          source_id TEXT NOT NULL, owner_id INTEGER NOT NULL,
          entity_table TEXT NOT NULL, entity_key TEXT NOT NULL,
          local_id INTEGER, related_entry_key TEXT, group_key TEXT,
          PRIMARY KEY (source_id, owner_id, entity_table, entity_key)
        )''',
  '''CREATE TABLE legacy_archive (
          source_id TEXT NOT NULL, owner_id INTEGER NOT NULL,
          entity_table TEXT NOT NULL, entity_key TEXT NOT NULL,
          ciphertext BLOB NOT NULL,
          PRIMARY KEY (source_id, owner_id, entity_table, entity_key)
        )''',
  'CREATE UNIQUE INDEX entries_stable_id ON entries(stable_id)',
  'CREATE UNIQUE INDEX entry_tombstones_stable_id ON entry_tombstones(stable_id)',
  '''CREATE TRIGGER entries_stable_id_insert AFTER INSERT ON entries
        WHEN NEW.stable_id IS NULL BEGIN
          UPDATE entries SET stable_id = $_v11Uuid WHERE id = NEW.id;
        END''',
  '''CREATE TRIGGER entry_tombstones_stable_id_insert AFTER INSERT ON entry_tombstones
        WHEN NEW.stable_id IS NULL BEGIN
          UPDATE entry_tombstones SET stable_id = COALESCE(
            (SELECT stable_id FROM entries WHERE id = NEW.id), $_v11Uuid) WHERE id = NEW.id;
        END''',
];
