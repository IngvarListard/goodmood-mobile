import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'historical_entry_fixture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String entries;
  late String legacy;
  setUp(() async {
    final root = await getDatabasesPath();
    entries = path.join(root, 'synthetic_settings_entries.db');
    legacy = path.join(root, 'synthetic_settings_legacy.db');
    await deleteDatabase(entries);
    await deleteDatabase(legacy);
  });
  tearDown(() async {
    await deleteDatabase(entries);
    await deleteDatabase(legacy);
  });

  Future<void> makeV7() async {
    final repository = await EntryRepository.open(databasePath: entries);
    await repository.close();
    final db = await openDatabase(entries, singleInstance: false);
    await restorePreV9Entries(db);
    await db.execute('DROP TABLE preferences');
    await db.execute('DROP TABLE reminder_settings');
    await db.setVersion(7);
    await db.close();
  }

  testWidgets('fresh database has default settings', (_) async {
    final repository = await EntryRepository.open(databasePath: entries);
    await repository.close();
    final db = await openDatabase(entries, singleInstance: false);
    expect(await db.getVersion(), 17);
    expect(await db.query('preferences'), [
      {'id': 1, 'language': 'system', 'theme': 'system'},
    ]);
    expect(await db.query('reminder_settings', orderBy: 'slot'), [
      for (var i = 0; i < 4; i++) {'slot': i, 'minute': null, 'enabled': 0},
    ]);
    await db.close();
  });

  testWidgets('v7 migration preserves settings and never reads legacy twice', (
    _,
  ) async {
    await makeV7();
    final old = await openDatabase(
      legacy,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE preferences (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        language TEXT NOT NULL CHECK (language IN ('system', 'russian', 'english')),
        theme TEXT NOT NULL CHECK (theme IN ('system', 'light', 'dark'))
      )''');
        await db.insert('preferences', {
          'id': 1,
          'language': 'russian',
          'theme': 'dark',
        });
      },
    );
    await old.close();
    final repository = await EntryRepository.open(
      databasePath: entries,
      legacyPreferencesPath: legacy,
      readLegacyReminders: () async => [
        for (var i = 0; i < 4; i++)
          {'slot': i, 'minute': i == 1 ? 480 : null, 'enabled': i == 1},
      ],
    );
    await repository.close();
    final db = await openDatabase(entries, singleInstance: false);
    expect((await db.query('preferences')).single['language'], 'russian');
    expect((await db.query('preferences')).single['theme'], 'dark');
    expect(
      (await db.query(
        'reminder_settings',
        where: 'slot = ?',
        whereArgs: [1],
      )).single,
      {'slot': 1, 'minute': 480, 'enabled': 1},
    );
    await db.close();
    final reopened = await EntryRepository.open(
      databasePath: entries,
      legacyPreferencesPath: legacy,
      readLegacyReminders: () async => throw StateError('must not read again'),
    );
    await reopened.close();
  });

  testWidgets('invalid legacy configuration rolls back and retry succeeds', (
    _,
  ) async {
    await makeV7();
    await expectLater(
      EntryRepository.open(
        databasePath: entries,
        readLegacyReminders: () async => [
          {'slot': 0, 'minute': 1440, 'enabled': true},
          for (var i = 1; i < 4; i++)
            {'slot': i, 'minute': null, 'enabled': false},
        ],
      ),
      throwsFormatException,
    );
    final db = await openDatabase(entries, singleInstance: false);
    expect(await db.getVersion(), 7);
    expect(
      await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE name IN ('preferences', 'reminder_settings')",
      ),
      isEmpty,
    );
    await db.close();
    final repository = await EntryRepository.open(databasePath: entries);
    await repository.close();
  });
}
