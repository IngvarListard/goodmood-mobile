import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/portability/mobile_backup.dart';
import 'package:sqflite/sqflite.dart';

import 'support/host_sqlite.dart';

Future<Uint8List> copyArchive(Uint8List bytes, LegacyIdentity _) async =>
    Uint8List.fromList(bytes).asUnmodifiableView();

const identity = LegacyIdentity(
  '12345678-1234-4123-8123-123456789abc',
  1,
  'entries',
  '42',
);
const chatIdentity = LegacyIdentity(
  '12345678-1234-4123-8123-123456789abc',
  1,
  'ai_chat_messages',
  '7',
);

Uint8List document({int userId = 1}) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'version': 1,
      'hash': '0' * 64,
      'values': {
        'id': 42,
        'user_id': userId,
        'activity': 'synthetic activity',
        'effect': 'synthetic effect',
        'template': null,
        'state_label': null,
        'state_period_id': null,
        'sleep_hours': 7.5,
      },
      'links': <String, Object?>{},
    }),
  ),
);

Uint8List chatDocument() => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'version': 1,
      'hash': '0' * 64,
      'values': {
        'id': 7,
        'user_id': 1,
        'role': 'user',
        'content': 'synthetic',
        'created_at': '2020-01-02',
        'session_id': 3,
      },
      'links': <String, Object?>{},
    }),
  ),
);

Matcher backupError(String code) =>
    isA<MobileBackupException>().having((error) => error.code, 'code', code);

Future<void> importTwoDocs(EntryRepository repo) async {
  await repo.importLegacyBatch([
    LegacyImportRow(
      identity: identity,
      entry: Entry(date: DateTime(2020, 1, 2), ratings: const {'mood': 4}),
      ciphertext: document(),
    ),
    LegacyImportRow(
      identity: chatIdentity,
      groupKey: '3',
      ciphertext: chatDocument(),
    ),
  ]);
}

void main() {
  setUpAll(initHostSqlite);

  test(
    'parse rejects truncated, non-UTF-8, nested corrupt, and bad version pairs',
    () async {
      final db = await HostDatabase.create();
      final repo = await EntryRepository.open(
        databasePath: db.path,
        now: () => DateTime.utc(2024, 1, 1),
      );
      addTearDown(() async {
        await repo.close();
        await db.dispose();
      });
      await importTwoDocs(repo);
      await repo.createInsight(
        const InsightDraft(
          context: 'synthetic',
          category: InsightCategory.general,
          advice: ['synthetic advice'],
        ),
      );
      final valid = (await repo.createMobileBackup(openArchive: copyArchive))
          .encode();

      expect(
        () => MobileBackup.parse(valid.sublist(0, valid.length - 1)),
        throwsA(backupError('invalid')),
      );
      final brokenUtf8 = Uint8List.fromList(valid)..[0] = 0xff;
      expect(
        () => MobileBackup.parse(brokenUtf8),
        throwsA(backupError('invalid')),
      );

      final nested = jsonDecode(utf8.decode(valid)) as Map<String, dynamic>;
      ((nested['tables'] as Map<String, dynamic>)['insights'] as List)
              .single['advice'] =
          '["synthetic advice"';
      final nestedBytes = Uint8List.fromList(utf8.encode(jsonEncode(nested)));
      expect(
        () => MobileBackup.parse(nestedBytes),
        throwsA(backupError('invalid')),
      );

      for (final pair in [(5, 14), (4, 15), (1, 12)]) {
        final root = jsonDecode(utf8.decode(valid)) as Map<String, dynamic>
          ..['version'] = pair.$1
          ..['schemaVersion'] = pair.$2;
        expect(
          () => MobileBackup.parse(
            Uint8List.fromList(utf8.encode(jsonEncode(root))),
          ),
          throwsA(backupError('version')),
        );
      }
    },
  );

  test('archive and provenance must match one-to-one', () async {
    final db = await HostDatabase.create();
    final repo = await EntryRepository.open(databasePath: db.path);
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    await importTwoDocs(repo);
    final valid = (await repo.createMobileBackup(openArchive: copyArchive))
        .encode();

    MobileBackup fresh() => MobileBackup.parse(valid);
    void expectInvalid(MobileBackup backup) {
      expect(
        () => MobileBackup.parse(backup.encode()),
        throwsA(backupError('invalid')),
      );
    }

    final missingDocument = fresh()..archive.removeAt(0);
    expectInvalid(missingDocument);

    final missingProvenance = fresh()..tables['legacy_provenance']!.removeAt(0);
    expectInvalid(missingProvenance);

    final duplicateArchive = fresh()
      ..archive.add(
        MobileBackupArchive(
          sourceId: identity.sourceId,
          ownerId: identity.ownerId,
          table: identity.table,
          key: identity.key,
          document: Map<String, Object?>.from(
            jsonDecode(utf8.decode(document())) as Map<String, dynamic>,
          ),
        ),
      );
    expectInvalid(duplicateArchive);

    final duplicateProvenance = fresh()
      ..tables['legacy_provenance']!.add(
        Map<String, Object?>.from(fresh().tables['legacy_provenance']!.first),
      );
    expectInvalid(duplicateProvenance);

    final wrongOwner = fresh();
    (wrongOwner.archive.first.document['values']
            as Map<String, Object?>)['user_id'] =
        2;
    expectInvalid(wrongOwner);
  });

  test('tombstone-only provenance survives a backup restore', () async {
    final sourceDb = await HostDatabase.create('source.db');
    var now = DateTime.utc(2024, 1, 1, 12);
    final source = await EntryRepository.open(
      databasePath: sourceDb.path,
      now: () => now,
    );
    final targetDb = await HostDatabase.create('target.db');
    final target = await EntryRepository.open(databasePath: targetDb.path);
    addTearDown(() async {
      await source.close();
      await target.close();
      await sourceDb.dispose();
      await targetDb.dispose();
    });

    final imported = await source.importLegacyBatch([
      LegacyImportRow(
        identity: identity,
        entry: Entry(date: DateTime(2024, 1, 1), ratings: const {'mood': 1}),
        ciphertext: document(),
      ),
    ]);
    await source.moveToTrash(imported.single.localId!);
    now = now.add(const Duration(hours: 720));
    await source.purgeExpiredTrash();

    final backup = MobileBackup.parse(
      (await source.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    expect(backup.archive, isEmpty);
    expect(
      await target.restoreMobileBackup(backup, sealArchive: copyArchive),
      isTrue,
    );
    expect(
      (await target.lookupLegacyEntry(identity)).disposition,
      LegacyDisposition.deleted,
    );
    expect(await target.readLegacyArchive(identity), isNull);
  });

  test('second seal failure leaves the target unchanged', () async {
    final sourceDb = await HostDatabase.create('source.db');
    final source = await EntryRepository.open(databasePath: sourceDb.path);
    final targetDb = await HostDatabase.create('target.db');
    final target = await EntryRepository.open(databasePath: targetDb.path);
    addTearDown(() async {
      await source.close();
      await target.close();
      await sourceDb.dispose();
      await targetDb.dispose();
    });
    await importTwoDocs(source);
    final incoming = MobileBackup.parse(
      (await source.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    final before = await target.createMobileBackup(openArchive: copyArchive);

    final failure = StateError('second seal failed');
    final seen = <LegacyIdentity>[];
    Future<Uint8List> seal(Uint8List bytes, LegacyIdentity id) async {
      seen.add(id);
      if (seen.length == 2) throw failure;
      return Uint8List.fromList(bytes);
    }

    await expectLater(
      target.restoreMobileBackup(incoming, sealArchive: seal),
      throwsA(same(failure)),
    );
    expect(seen, hasLength(2));
    final after = await target.createMobileBackup(openArchive: copyArchive);
    expect(after.tables, before.tables);
    expect(after.archive.map((item) => item.toJson()), isEmpty);
  });

  test(
    'ciphertext change after a safety copy is detected as changed',
    () async {
      final db = await HostDatabase.create();
      final target = await EntryRepository.open(databasePath: db.path);
      addTearDown(() async {
        await target.close();
        await db.dispose();
      });
      await target.importLegacyBatch([
        LegacyImportRow(
          identity: identity,
          entry: Entry(date: DateTime(2020, 1, 2), ratings: const {'mood': 4}),
          ciphertext: document(),
        ),
      ]);
      final safety = await target.createMobileBackup(openArchive: copyArchive);

      final raw = await openDatabase(db.path, singleInstance: false);
      await raw.rawUpdate(
        '''
      UPDATE legacy_archive SET ciphertext = ?
      WHERE source_id = ? AND owner_id = ? AND entity_table = ? AND entity_key = ?
      ''',
        [
          Uint8List.fromList([9, 9, 9]),
          identity.sourceId,
          identity.ownerId,
          identity.table,
          identity.key,
        ],
      );
      await raw.close();

      await expectLater(
        target.restoreMobileBackup(
          safety,
          safetyCopy: safety,
          sealArchive: copyArchive,
        ),
        throwsA(backupError('changed')),
      );
      final check = await openDatabase(db.path, singleInstance: false);
      final stored =
          (await check.query(
                'legacy_archive',
                columns: ['ciphertext'],
                where: 'source_id = ? AND owner_id = ? AND entity_table = ? AND entity_key = ?',
                whereArgs: [
                  identity.sourceId,
                  identity.ownerId,
                  identity.table,
                  identity.key,
                ],
              )).single['ciphertext']
              as Uint8List;
      await check.close();
      expect(stored, [9, 9, 9]);
      expect(await target.readLegacyArchive(identity), isNotNull);
    },
  );
}
