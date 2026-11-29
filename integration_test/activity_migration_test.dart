import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

const _groupKeys = ['movement', 'social', 'tasks', 'rest'];
const _activityKeys = [
  'walk', 'gym', 'bike',
  'family', 'friends', 'meet',
  'work', 'study', 'home',
  'read', 'movie', 'games',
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

  testWidgets('fresh v12 seeds once and enforces activity references', (_) async {
    var now = DateTime.utc(2024);
    final repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    addTearDown(repository.close);
    final entry = Entry(date: DateTime(2020), mood: 4, energy: 5, anxiety: 6);
    final firstId = await repository.create(entry);
    final otherId = await repository.create(entry);

    await _withSql(testPath, (db) async {
      await _expectStarterCatalog(db);
      final activity = {
        'name': 'Synthetic custom activity', 'name_key': null,
        'icon_kind': 'emoji', 'icon_value': '👩🏽‍🚀',
        'position': 3, 'archived': 0,
      };
      for (final groupId in [null, 999]) {
        await expectLater(
          db.insert('activities', {...activity, 'group_id': groupId}),
          throwsA(isA<DatabaseException>()),
        );
      }
      final customId = await db.insert('activities', {...activity, 'group_id': 1});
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
        db.delete('activities', where: 'name = ?', whereArgs: ['Synthetic custom activity']),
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

  testWidgets('v11 to v12 preserves entries, trash, markers and legacy fields', (
    _,
  ) async {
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
      expect((await repository.readAll()).map((entry) => entry.id), [_activeId]);
      expect((await repository.readTrash()).map((entry) => entry.id), [_trashId]);
    } finally {
      await repository.close();
    }
    await _withSql(testPath, (db) async {
      await _expectStarterCatalog(db);
      final after = await _readPriorRows(db);
      expect(after, before);
      final bytes = after['legacy_archive']!.single['ciphertext'] as Uint8List;
      final document = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      expect(document['values'], containsPair('activity', _historicalActivity));
      expect(document['values'], containsPair('effect', _historicalEffect));
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    });
  });

  testWidgets('v12 reopen does not duplicate or recreate customized seeds', (_) async {
    await _openAndCloseRepository(testPath);
    final (groups, activities) = await _withSql(testPath, (db) async {
      expect(await db.update(
        'activity_groups',
        {'name': 'Synthetic renamed group', 'name_key': null},
        where: 'id = ?', whereArgs: [1],
      ), 1);
      await db.transaction((txn) async {
        for (final (id, position) in [(1, 3), (2, 0), (1, 1)]) {
          expect(await txn.update(
            'activities', {'position': position}, where: 'id = ?', whereArgs: [id],
          ), 1);
        }
        expect(await txn.delete('activities', where: 'id = ?', whereArgs: [12]), 1);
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
  expect(await db.getVersion(), 12);
  expect(await db.query('activity_groups', orderBy: 'id'), [
    for (final (index, key) in _groupKeys.indexed)
      {'id': index + 1, 'name': null, 'name_key': key, 'position': index},
  ]);
  expect(await db.query('activities', orderBy: 'id'), [
    for (final (index, key) in _activityKeys.indexed)
      {
        'id': index + 1, 'group_id': index ~/ 3 + 1,
        'name': null, 'name_key': key, 'icon_kind': 'builtin', 'icon_value': key,
        'position': index % 3, 'archived': 0,
      },
  ]);
  expect(await db.query('entry_activities'), isEmpty);
}

Future<Map<String, List<Map<String, Object?>>>> _readPriorRows(Database db) async => {
  for (final table in ['entries', 'entry_tombstones', 'legacy_provenance', 'legacy_archive'])
    table: await db.query(table, orderBy: 'rowid'),
};

Future<void> _createV11Fixture(String dbPath, DateTime deletedAt) async {
  final db = await openDatabase(
    dbPath,
    version: 11,
    singleInstance: false,
    onCreate: (db, _) async {
      for (final statement in _v11Schema) {
        await db.execute(statement);
      }
      await db.insert('preferences', {'id': 1, 'language': 'system', 'theme': 'system'});
      for (var slot = 0; slot < 4; slot++) {
        await db.insert('reminder_settings', {'slot': slot, 'enabled': 0});
      }
      await db.insert('entries', {
        'id': _activeId, 'date': '2020-01-02', 'created_at': 123456,
        'stable_id': '11111111-1111-4111-8111-111111111111',
        'mood': 4, 'energy': 5, 'anxiety': 6, 'note': 'synthetic active',
        'event_minute_of_day': 600,
      });
      await db.insert('entries', {
        'id': _trashId, 'date': '2020-01-03',
        'mood': 5, 'note': 'synthetic imported trash', 'sleep_minutes': 433,
        'historical_created_at': '2020-01-03 evening',
        'historical_event_period': 'evening',
        'deleted_at': deletedAt.microsecondsSinceEpoch,
        'stable_id': '22222222-2222-4222-8222-222222222222',
      });
      // The v11 trigger copies a trashed entry's identity into its marker.
      await db.insert('entry_tombstones', {'id': _trashId});
      await db.insert('entry_tombstones', {
        'id': _purgedId, 'stable_id': '33333333-3333-4333-8333-333333333333',
      });
      const identity = {
        'source_id': '12345678-1234-4123-8123-123456789abc',
        'owner_id': 1, 'entity_table': 'entries', 'entity_key': '42',
      };
      await db.insert('legacy_provenance', {...identity, 'local_id': _trashId});
      // v11 stores these fields in a legacy document, not the entries table.
      // As in mobile_backup_test.dart, synthetic document bytes serve as the BLOB.
      final document = Uint8List.fromList(utf8.encode(jsonEncode({
        'version': 1,
        'hash': '0' * 64,
        'values': {
          'id': 42, 'user_id': 1, 'activity': _historicalActivity,
          'effect': _historicalEffect, 'sleep_hours': 7.21,
          'template': null, 'state_label': null, 'state_period_id': null,
        },
        'links': {},
      })));
      await db.insert('legacy_archive', {...identity, 'ciphertext': document});
    },
  );
  await db.close();
}

// Snapshot of EntryRepository.open's v11 onCreate SQL, including stable-ID
// indexes/triggers. Keep the whitespace in entries/insights/state_periods:
// the production repository validates those sqlite_master definitions exactly.
const _v11Uuid = "lower(hex(randomblob(4))) || '-' || lower(hex(randomblob(2))) || '-4' || substr(lower(hex(randomblob(2))), 2) || '-' || substr('89ab', (random() & 3) + 1, 1) || substr(lower(hex(randomblob(2))), 2) || '-' || lower(hex(randomblob(6)))";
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
