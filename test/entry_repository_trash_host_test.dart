import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:sqflite/sqflite.dart';

import 'support/host_sqlite.dart';

void main() {
  setUpAll(initHostSqlite);

  test(
    'purgeExpiredTrash deletes an expired entry and keeps its tombstone',
    () async {
      final db = await HostDatabase.create();
      var now = DateTime.utc(2024, 1, 1, 12);
      final repo = await EntryRepository.open(
        databasePath: db.path,
        now: () => now,
      );
      addTearDown(() async {
        await repo.close();
        await db.dispose();
      });

      final id = await repo.create(
        Entry(
          date: DateTime(2024, 1, 1),
          ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        ),
      );
      await repo.moveToTrash(id);

      final before = await openDatabase(db.path, singleInstance: false);
      final stableId = (await before.query(
        'entries',
        columns: ['stable_id'],
        where: 'id = ?',
        whereArgs: [id],
      )).single['stable_id'];
      expect(
        await before.query('entries', where: 'id = ?', whereArgs: [id]),
        hasLength(1),
      );
      await before.close();

      now = now.add(const Duration(hours: 720));
      await repo.purgeExpiredTrash();

      final after = await openDatabase(db.path, singleInstance: false);
      expect(
        await after.query('entries', where: 'id = ?', whereArgs: [id]),
        isEmpty,
      );
      final marker = (await after.query(
        'entry_tombstones',
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      expect(marker['stable_id'], stableId);
      await after.close();

      expect(await repo.readById(id), isNull);
      expect(await repo.readTrash(), isEmpty);
    },
  );

  test(
    'purgeExpiredTrash keeps linked legacy archive and drops the entry archive',
    () async {
      final db = await HostDatabase.create();
      var now = DateTime.utc(2024, 1, 1, 12);
      final repo = await EntryRepository.open(
        databasePath: db.path,
        now: () => now,
      );
      addTearDown(() async {
        await repo.close();
        await db.dispose();
      });

      const diary = LegacyIdentity('synthetic-source', 1, 'entries', '42');
      const linked = LegacyIdentity('synthetic-source', 1, 'insights', '7');
      final imported = await repo.importLegacyBatch([
        LegacyImportRow(
          identity: diary,
          entry: Entry(date: DateTime(2024, 1, 1), ratings: const {'mood': 1}),
          ciphertext: Uint8List.fromList([1, 2, 3]),
        ),
        LegacyImportRow(
          identity: linked,
          relatedEntryKey: '42',
          ciphertext: Uint8List.fromList([4, 5, 6]),
        ),
      ]);
      final id = imported.first.localId!;
      await repo.moveToTrash(id);

      now = now.add(const Duration(hours: 720));
      await repo.purgeExpiredTrash();

      expect(await repo.readLegacyArchive(diary), isNull);
      expect(await repo.readLegacyArchive(linked), orderedEquals([4, 5, 6]));
      expect(
        (await repo.lookupLegacyEntry(diary)).disposition,
        LegacyDisposition.deleted,
      );
    },
  );

  test(
    'purge rollback keeps the legacy archive when the entry delete fails',
    () async {
      final db = await HostDatabase.create();
      var now = DateTime.utc(2024, 1, 1, 12);
      final repo = await EntryRepository.open(
        databasePath: db.path,
        now: () => now,
      );
      addTearDown(() async {
        await repo.close();
        await db.dispose();
      });

      const diary = LegacyIdentity('synthetic-source', 1, 'entries', '42');
      final imported = await repo.importLegacyBatch([
        LegacyImportRow(
          identity: diary,
          entry: Entry(date: DateTime(2024, 1, 1), ratings: const {'mood': 1}),
          ciphertext: Uint8List.fromList([1, 2, 3]),
        ),
      ]);
      final id = imported.single.localId!;
      await repo.moveToTrash(id);

      final raw = await openDatabase(db.path, singleInstance: false);
      await raw.execute('''
        CREATE TRIGGER fail_purge BEFORE DELETE ON entries
        WHEN OLD.id = $id
        BEGIN SELECT RAISE(ABORT, 'synthetic purge failure'); END;
      ''');
      await raw.close();

      now = now.add(const Duration(hours: 720));
      await expectLater(repo.purgeExpiredTrash(), throwsA(anything));

      final check = await openDatabase(db.path, singleInstance: false);
      expect(
        await check.query('entries', where: 'id = ?', whereArgs: [id]),
        hasLength(1),
      );
      await check.close();
      expect(await repo.readLegacyArchive(diary), orderedEquals([1, 2, 3]));

      final repair = await openDatabase(db.path, singleInstance: false);
      await repair.execute('DROP TRIGGER fail_purge');
      await repair.close();

      await repo.purgeExpiredTrash();
      expect(await repo.readById(id), isNull);
      expect(await repo.readLegacyArchive(diary), isNull);
    },
  );

  test(
    'paging after deleting the boundary day does not skip live days',
    () async {
      final db = await HostDatabase.create();
      final now = DateTime.utc(2020, 1, 20);
      final repo = await EntryRepository.open(
        databasePath: db.path,
        now: () => now,
      );
      addTearDown(() async {
        await repo.close();
        await db.dispose();
      });

      final idsByDay = <int, List<int>>{};
      for (var day = 1; day <= 16; day++) {
        final count = day == 9 || day == 10 ? 2 : 1;
        for (var index = 0; index < count; index++) {
          final id = await repo.create(
            Entry(
              date: DateTime(2020, 1, day),
              ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
            ),
            savedAt: DateTime.utc(2020, 1, 19, 12, day, index),
          );
          (idsByDay[day] ??= []).add(id);
        }
      }

      List<DateTime> datesOf(List<SavedEntry> page) => [
        for (final saved in page) saved.entry.date,
      ];

      final first = await repo.readPage();
      expect(datesOf(first), [
        for (var day = 16; day >= 10; day--) DateTime(2020, 1, day),
        DateTime(2020, 1, 10),
      ]);

      for (final day in [10, 9]) {
        for (final id in idsByDay[day]!) {
          await repo.moveToTrash(id);
        }
      }

      final second = await repo.readPage(before: first.last.entry.date);
      expect(datesOf(second), [
        for (var day = 8; day >= 2; day--) DateTime(2020, 1, day),
      ]);

      final third = await repo.readPage(before: second.last.entry.date);
      expect(datesOf(third), [DateTime(2020, 1, 1)]);

      final fourth = await repo.readPage(before: third.last.entry.date);
      expect(fourth, isEmpty);
    },
  );
}
