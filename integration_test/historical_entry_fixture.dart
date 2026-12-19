import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_schema.dart';
import 'package:sqflite/sqflite.dart';

// Latest-schema fixtures must remove the catalog before rebuilding entries.
Map<String, Object?> withoutFixedRatings(Map<String, Object?> row) =>
    Map.of(row)
      ..remove('mood')
      ..remove('energy')
      ..remove('anxiety')
      ..remove('focus')
      ..remove('aggression');

// Rebuild the actual fixed-column definitions when preparing old schemas.
Future<void> restoreFixedEntries(Database db, {required int version}) async {
  await removeActivityCatalog(db);
  final schema =
      (await db.rawQuery(
            "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entries'",
          )).single['sql']
          as String;
  final fixed = schema.replaceFirst('            sleep_minutes INTEGER,', '''
            mood INTEGER NOT NULL,
            energy INTEGER,
            anxiety INTEGER,
            focus INTEGER,
            aggression INTEGER,
            sleep_minutes INTEGER,''');
  final boundary = version == 9 ? ', stable_id TEXT' : ', event_minute_of_day';
  final markerTrigger =
      (await db.rawQuery(
            "SELECT sql FROM sqlite_master WHERE name = 'entry_tombstones_stable_id_insert'",
          )).single['sql']
          as String;
  final identityObjects = await db.rawQuery(
    "SELECT sql FROM sqlite_master WHERE name IN ('entries_stable_id', 'entries_stable_id_insert')",
  );
  await db.execute('DROP TRIGGER entry_tombstones_stable_id_insert');
  await db.execute('''
    CREATE TEMP TABLE fixture_ratings AS
    SELECT entry_id, scale_id, value FROM entry_ratings
  ''');
  await db.execute('DROP TABLE entry_ratings');
  await db.execute('DROP TABLE hidden_series');
  await db.execute('DROP TABLE diary_scales');
  await db.execute('ALTER TABLE entries RENAME TO normalized_fixture');
  await db.execute('${fixed.substring(0, fixed.indexOf(boundary))})');
  final stableId = version == 9 ? '' : ', stable_id';
  await db.execute('''
    INSERT INTO entries (id, date, created_at, mood, energy, anxiety, focus,
      aggression, sleep_minutes, note, deleted_at, state_label, historical_created_at$stableId)
    SELECT id, date, created_at,
      (SELECT value FROM fixture_ratings WHERE entry_id = id AND scale_id = 'mood'),
      (SELECT value FROM fixture_ratings WHERE entry_id = id AND scale_id = 'energy'),
      (SELECT value FROM fixture_ratings WHERE entry_id = id AND scale_id = 'anxiety'),
      (SELECT value FROM fixture_ratings WHERE entry_id = id AND scale_id = 'focus'),
      (SELECT value FROM fixture_ratings WHERE entry_id = id AND scale_id = 'aggression'),
      sleep_minutes, note, deleted_at, state_label, historical_created_at$stableId
    FROM normalized_fixture
  ''');
  await db.execute('DROP TABLE normalized_fixture');
  await db.execute('DROP TABLE fixture_ratings');
  if (version == 10) {
    for (final row in identityObjects) {
      await db.execute(row['sql'] as String);
    }
    await db.execute(markerTrigger);
  }
}

// Rebuild the exact v13 scale catalog (no summary row, old CHECK constraints)
// so the v13 → v14 migration can be exercised on a synthetic database.
Future<void> restoreV13ScaleCatalog(Database db) async {
  await db.execute('''
    CREATE TEMP TABLE saved_entry_ratings AS
    SELECT entry_id, scale_id, value FROM entry_ratings
  ''');
  await db.execute('DROP TABLE entry_ratings');
  await db.execute('DROP TRIGGER hidden_series_insert');
  await db.execute('ALTER TABLE diary_scales RENAME TO diary_scales_v14');
  await db.execute(DiaryScaleSchema.previousDiaryScalesTable);
  await db.execute('''
    INSERT INTO diary_scales (id, name, is_required, color, marker,
      contribution, is_enabled, position)
    SELECT id, name, is_required, color, marker, contribution,
      is_enabled, position
    FROM diary_scales_v14 WHERE id != '$summaryScaleId'
  ''');
  await db.execute('DROP TABLE diary_scales_v14');
  await db.execute(DiaryScaleSchema.entryRatingsTable);
  await db.execute(DiaryScaleSchema.entryRatingsIndex);
  await db.execute(DiaryScaleSchema.previousHiddenSeriesInsertTrigger);
  await db.execute('''
    INSERT INTO entry_ratings (entry_id, scale_id, value)
    SELECT entry_id, scale_id, value FROM saved_entry_ratings
  ''');
  await db.execute('DROP TABLE saved_entry_ratings');
  await db.setVersion(13);
}

Future<void> restoreV16HiddenSeriesTrigger(Database db) async {
  await db.execute('DROP TRIGGER hidden_series_insert');
  await db.execute(DiaryScaleSchema.previousHiddenSeriesInsertTrigger);
  await db.setVersion(16);
}

Future<void> removeActivityCatalog(Database db) async {
  await db.execute('DROP TABLE entry_activities');
  await db.execute('DROP TABLE activities');
  await db.execute('DROP TABLE activity_groups');
}

// Remove v10 identities while retaining the exact v9 table definitions.
Future<void> restoreV9Entries(Database db) async {
  await restoreFixedEntries(db, version: 9);
  await db.execute(
    'ALTER TABLE entry_tombstones RENAME TO tombstones_v10_fixture',
  );
  await db.execute('CREATE TABLE entry_tombstones (id INTEGER PRIMARY KEY)');
  await db.execute(
    'INSERT INTO entry_tombstones SELECT id FROM tombstones_v10_fixture',
  );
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
