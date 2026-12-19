import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/entry_schema.dart';
import 'package:goodmood_mobile/portability/mobile_backup.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

Future<Uint8List> copyArchive(Uint8List bytes, LegacyIdentity _) async =>
    Uint8List.fromList(bytes).asUnmodifiableView();

const identity = LegacyIdentity(
  '12345678-1234-4123-8123-123456789abc',
  1,
  'entries',
  '42',
);
final document = Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'version': 1,
      'hash': '0' * 64,
      'values': {
        'id': 42,
        'user_id': 1,
        'activity': 'Synthetic historical activity',
        'effect': 'Synthetic historical effect',
        'template': null,
        'state_label': null,
        'state_period_id': null,
        'sleep_hours': 7.21,
      },
      'links': {},
    }),
  ),
);

// Колонки, которые переносятся не своей таблицей: идентичность архива
// дублируется в legacy_provenance, ciphertext — в archive[].
const _transformedColumns = <String, Set<String>>{
  'legacy_archive': {
    'source_id',
    'owner_id',
    'entity_table',
    'entity_key',
    'ciphertext',
  },
};

Future<List<String>> _columns(Database db, String table) async {
  final rows = await db.rawQuery('PRAGMA table_info("$table")');
  return [for (final row in rows) row['name'] as String];
}

Future<void> expectBackupCoverage(Database db) async {
  final rows = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'table' "
    "AND name NOT LIKE 'sqlite_%' AND name != 'android_metadata'",
  );
  final tables = {for (final row in rows) row['name'] as String};
  for (final table in tables) {
    final columns = await _columns(db, table);
    final expected = MobileBackup.tableColumns[table];
    if (expected == null) {
      final transformed = _transformedColumns[table];
      if (transformed == null) {
        throw StateError('Unclassified table $table');
      }
      for (final column in columns) {
        if (!transformed.contains(column)) {
          throw StateError('Unclassified column $table.$column');
        }
      }
      continue;
    }
    for (final column in columns) {
      if (!expected.contains(column)) {
        throw StateError('Unclassified column $table.$column');
      }
    }
    for (final column in expected) {
      if (!columns.contains(column)) {
        throw StateError('Missing column $table.$column');
      }
    }
  }
  for (final table in MobileBackup.tableColumns.keys) {
    if (!tables.contains(table)) {
      throw StateError('Backup table missing from database: $table');
    }
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late String databasePath;

  setUp(() async {
    root = Directory(
      path.join(await getDatabasesPath(), 'synthetic_backup_parity'),
    );
    await root.create(recursive: true);
    databasePath = path.join(root.path, 'entries.db');
    await deleteDatabase(databasePath);
  });

  tearDown(() async {
    await deleteDatabase(databasePath);
    if (await root.exists()) await root.delete(recursive: true);
  });

  testWidgets('backup covers every persisted table and column', (_) async {
    expect(MobileBackup.schemaVersion, EntrySchema.version);
    final repo = await EntryRepository.open(databasePath: databasePath);
    await repo.importLegacyBatch([
      LegacyImportRow(
        identity: identity,
        ciphertext: document,
        entry: Entry(date: DateTime(2020, 1, 2), ratings: {'mood': 4}),
      ),
    ]);
    await repo.scaleCatalog.setSeriesVisible(sleepSeriesId, false);
    final backup = await repo.createMobileBackup(openArchive: copyArchive);
    final encoded = backup.encode();
    final wire = jsonDecode(utf8.decode(encoded)) as Map<String, dynamic>;
    expect((wire['version'], wire['schemaVersion']), (7, 17));
    final decoded = MobileBackup.parse(encoded);
    await repo.close();

    final db = await openDatabase(databasePath, singleInstance: false);
    await expectBackupCoverage(db);
    final hidden = await db.query('hidden_series');
    expect(hidden, [
      {'scale_id': sleepSeriesId},
    ]);
    expect(decoded.tables['hidden_series'], hidden);
    final archiveRows = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM legacy_archive'),
    );
    expect(backup.archive.length, archiveRows);

    await db.execute('ALTER TABLE entries ADD COLUMN synthetic_extra TEXT');
    await expectLater(
      expectBackupCoverage(db),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('entries.synthetic_extra'),
        ),
      ),
    );
    await db.close();
  });
}
