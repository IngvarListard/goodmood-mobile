import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:sqflite/sqflite.dart';

import 'support/host_sqlite.dart';

void main() {
  setUpAll(initHostSqlite);

  test(
    'legacy import rolls back on a SQL failure after partial writes',
    () async {
      final db = await HostDatabase.create();
      addTearDown(db.dispose);

      final seed = await EntryRepository.open(databasePath: db.path);
      await seed.close();

      final raw = await openDatabase(db.path, singleInstance: false);
      await raw.execute('''
      CREATE TRIGGER fail_second_legacy_archive
      BEFORE INSERT ON legacy_archive
      WHEN NEW.source_id = 'sql-rollback' AND NEW.owner_id = 1
       AND NEW.entity_table = 'entries' AND NEW.entity_key = '42'
      BEGIN
        SELECT RAISE(ABORT, 'synthetic archive failure');
      END;
    ''');
      await raw.close();

      final repo = await EntryRepository.open(databasePath: db.path);
      const first = LegacyIdentity('sql-rollback', 1, 'entries', '41');
      const second = LegacyIdentity('sql-rollback', 1, 'entries', '42');
      final rows = [
        LegacyImportRow(
          identity: first,
          entry: Entry(date: DateTime(2020, 1, 1), ratings: const {'mood': 1}),
          ciphertext: Uint8List.fromList([1, 2, 3]),
        ),
        LegacyImportRow(
          identity: second,
          entry: Entry(date: DateTime(2020, 1, 2), ratings: const {'mood': 2}),
          ciphertext: Uint8List.fromList([4, 5, 6]),
        ),
      ];

      await expectLater(
        repo.importLegacyBatch(rows),
        throwsA(
          isA<LegacyImportException>().having(
            (error) => error.code,
            'code',
            'storage',
          ),
        ),
      );
      expect(await repo.readAll(), isEmpty);
      expect(await repo.listLegacyArchive(), isEmpty);
      expect(await repo.readLegacyArchive(first), isNull);
      expect(
        (await repo.lookupLegacyEntry(first)).disposition,
        LegacyDisposition.newItem,
      );
      await repo.close();

      final check = await openDatabase(db.path, singleInstance: false);
      for (final table in [
        'entries',
        'entry_ratings',
        'legacy_provenance',
        'legacy_archive',
      ]) {
        expect(await check.query(table), isEmpty, reason: table);
      }
      await check.execute('DROP TRIGGER fail_second_legacy_archive');
      await check.close();

      final retry = await EntryRepository.open(databasePath: db.path);
      final imported = await retry.importLegacyBatch(rows);
      expect(imported, hasLength(2));
      expect(
        imported.every(
          (status) => status.disposition == LegacyDisposition.newItem,
        ),
        isTrue,
      );
      expect(imported.every((status) => status.localId != null), isTrue);
      expect(await retry.readAll(), hasLength(2));
      expect(await retry.readLegacyArchive(first), orderedEquals([1, 2, 3]));
      expect(await retry.readLegacyArchive(second), orderedEquals([4, 5, 6]));
      await retry.close();
    },
  );
}
