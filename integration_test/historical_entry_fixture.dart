import 'package:sqflite/sqflite.dart';

// Latest-schema fixtures must remove the catalog before rebuilding entries.
Future<void> removeActivityCatalog(Database db) async {
  await db.execute('DROP TABLE entry_activities');
  await db.execute('DROP TABLE activities');
  await db.execute('DROP TABLE activity_groups');
}

// Remove v10 identities while retaining the exact v9 table definitions.
Future<void> restoreV9Entries(Database db) async {
  await removeActivityCatalog(db);
  final schema = (await db.rawQuery(
    "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entries'",
  )).single['sql'] as String;
  await db.execute('ALTER TABLE entries RENAME TO entries_v10_fixture');
  await db.execute('${schema.substring(0, schema.indexOf(', stable_id TEXT'))})');
  await db.execute('''
    INSERT INTO entries (id, date, created_at, mood, energy, anxiety, focus,
      aggression, sleep_minutes, note, deleted_at, state_label, historical_created_at)
    SELECT id, date, created_at, mood, energy, anxiety, focus,
      aggression, sleep_minutes, note, deleted_at, state_label, historical_created_at
    FROM entries_v10_fixture
  ''');
  await db.execute('DROP TABLE entries_v10_fixture');
  await db.execute('ALTER TABLE entry_tombstones RENAME TO tombstones_v10_fixture');
  await db.execute('CREATE TABLE entry_tombstones (id INTEGER PRIMARY KEY)');
  await db.execute('INSERT INTO entry_tombstones SELECT id FROM tombstones_v10_fixture');
  await db.execute('DROP TABLE tombstones_v10_fixture');
}

// Reconstruct the exact pre-v9 entries schema, not just its user_version.
Future<void> restorePreV9Entries(Database db) async {
  await restoreV9Entries(db);
  await db.execute('ALTER TABLE entries RENAME TO entries_v9_fixture');
  await db.execute('''
          CREATE TABLE entries (
            id INTEGER PRIMARY KEY,
            date TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            mood INTEGER NOT NULL,
            energy INTEGER NOT NULL,
            anxiety INTEGER NOT NULL,
            focus INTEGER,
            aggression INTEGER,
            sleep_minutes INTEGER,
            note TEXT
          )
        ''');
  await db.execute('ALTER TABLE entries ADD COLUMN deleted_at INTEGER');
  await db.execute('ALTER TABLE entries ADD COLUMN state_label TEXT');
  await db.execute('''
    INSERT INTO entries (id, date, created_at, mood, energy, anxiety, focus,
      aggression, sleep_minutes, note, deleted_at, state_label)
    SELECT id, date, created_at, mood, energy, anxiety, focus,
      aggression, sleep_minutes, note, deleted_at, state_label FROM entries_v9_fixture
  ''');
  await db.execute('DROP TABLE entries_v9_fixture');
  await db.execute('DROP TABLE legacy_archive');
  await db.execute('DROP TABLE legacy_provenance');
}
