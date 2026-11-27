import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/portability/mobile_backup.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

Future<Uint8List> copyArchive(Uint8List bytes, LegacyIdentity _) async =>
    Uint8List.fromList(bytes).asUnmodifiableView();

const identity = LegacyIdentity('12345678-1234-4123-8123-123456789abc', 1, 'entries', '42');
final document = Uint8List.fromList(utf8.encode(jsonEncode({
  'version': 1,
  'hash': '0' * 64,
  'values': {
    'id': 42, 'user_id': 1, 'activity': 'synthetic', 'effect': 'synthetic',
    'template': null, 'state_label': null, 'state_period_id': null,
    'sleep_hours': 7.21,
  },
  'links': {},
})));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String sourcePath;
  late String targetPath;
  late EntryRepository source;
  late EntryRepository target;
  setUp(() async {
    final directory = await getDatabasesPath();
    sourcePath = path.join(directory, 'synthetic_backup_source.db');
    targetPath = path.join(directory, 'synthetic_backup_target.db');
    await deleteDatabase(sourcePath);
    await deleteDatabase(targetPath);
    source = await EntryRepository.open(databasePath: sourcePath);
    target = await EntryRepository.open(databasePath: targetPath);
  });
  tearDown(() async {
    await source.close();
    await target.close();
    await deleteDatabase(sourcePath);
    await deleteDatabase(targetPath);
  });

  testWidgets('roundtrip, safety CAS and SQL rollback', (_) async {
    await source.importLegacyBatch([
      LegacyImportRow(identity: identity, ciphertext: document,
          entry: Entry(date: DateTime(2020, 1, 2), mood: 4, energy: null,
              anxiety: null, sleepMinutes: 433, note: 'synthetic')),
      LegacyImportRow(
        identity: LegacyIdentity(identity.sourceId, 1, 'ai_chat_messages', '7'),
        groupKey: '3',
        ciphertext: Uint8List.fromList(utf8.encode(jsonEncode({
          'version': 1, 'hash': '0' * 64, 'links': {},
          'values': {'id': 7, 'user_id': 1, 'role': 'user', 'content': 'Synthetic',
            'created_at': '2020-01-02', 'session_id': 3},
        }))),
      ),
    ]);
    final db = await openDatabase(sourcePath, singleInstance: false);
    await db.insert('insights', {
      'id': 1, 'context': 'synthetic', 'category': 'general',
      'advice': '["synthetic"]', 'created_at': 1, 'updated_at': 1, 'entry_id': 1,
    });
    await db.insert('state_periods', {
      'id': 1, 'start_date': '2020-01-02', 'state_label': 'neutral',
    });
    await db.update('preferences', {'theme': 'dark', 'language': 'russian'});
    await db.update('reminder_settings', {'minute': 600, 'enabled': 1},
        where: 'slot = ?', whereArgs: [0]);
    await db.close();
    final backup = await source.createMobileBackup(openArchive: copyArchive);
    final decoded = MobileBackup.parse(backup.encode());
    expect(await target.restoreMobileBackup(decoded, sealArchive: copyArchive), isTrue);
    final restored = await target.createMobileBackup(openArchive: copyArchive);
    expect(restored.tables, {
      ...backup.tables,
      'reminder_settings': [
        for (final slot in backup.tables['reminder_settings']!) {...slot, 'enabled': 0},
      ],
    });
    expect(restored.archive.map((item) => item.toJson()),
        backup.archive.map((item) => item.toJson()));

    await expectLater(target.restoreMobileBackup(decoded, sealArchive: copyArchive),
        throwsA(isA<MobileBackupException>().having((e) => e.code, 'code', 'changed')));
    final stale = MobileBackup.parse(restored.encode());
    await target.create(Entry(date: DateTime(2021), mood: 5, energy: 5, anxiety: 5));
    await expectLater(target.restoreMobileBackup(decoded, safetyCopy: stale, sealArchive: copyArchive),
        throwsA(isA<MobileBackupException>().having((e) => e.code, 'code', 'changed')));
    final safety = MobileBackup.parse((await target.createMobileBackup(openArchive: copyArchive)).encode());
    final triggerDb = await openDatabase(targetPath, singleInstance: false);
    await triggerDb.execute("CREATE TRIGGER synthetic_failure BEFORE INSERT ON insights BEGIN SELECT RAISE(ABORT, 'synthetic'); END");
    await triggerDb.close();
    await expectLater(target.restoreMobileBackup(decoded, safetyCopy: safety, sealArchive: copyArchive), throwsA(anything));
    final after = await target.createMobileBackup(openArchive: copyArchive);
    expect(after.tables, safety.tables);
    expect(after.archive.map((item) => item.toJson()),
        safety.archive.map((item) => item.toJson()));
  });

  testWidgets('D28 uses stable and legacy identities, not colliding local ids', (_) async {
    await target.importLegacyBatch([
      LegacyImportRow(identity: identity, ciphertext: document,
          entry: Entry(date: DateTime(2020, 1, 2), mood: 4, energy: null, anxiety: null)),
    ]);
    final before = await target.createMobileBackup(openArchive: copyArchive);
    final raw = jsonDecode(utf8.decode(before.encode())) as Map<String, dynamic>;
    final tables = raw['tables'] as Map<String, dynamic>;
    (tables['entries'] as List).single['stable_id'] = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    (tables['entries'] as List).single['id'] = 55;
    (tables['legacy_provenance'] as List).single['local_id'] = 55;
    final older = MobileBackup.parse(Uint8List.fromList(utf8.encode(jsonEncode(raw))));
    await target.moveToTrash(1);
    await expectLater(target.previewMobileRestore(older),
        throwsA(isA<MobileBackupException>().having((e) => e.code, 'code', 'deleted')));
    await source.create(Entry(date: DateTime(2022), mood: 6, energy: 6, anxiety: 6));
    final unrelated = await source.createMobileBackup(openArchive: copyArchive);
    final safety = MobileBackup.parse((await target.createMobileBackup(openArchive: copyArchive)).encode());
    await target.restoreMobileBackup(unrelated, safetyCopy: safety, sealArchive: copyArchive);
    expect((await target.readById(1))!.entry.mood, 6);
    expect((await target.lookupLegacyEntry(identity)).disposition, LegacyDisposition.deleted);
    final replaced = await target.createMobileBackup(openArchive: copyArchive);
    expect(replaced.tables['entry_tombstones']!.single['id'], isNot(1));
  });

  testWidgets('same trash can be retained but purged trash cannot return', (_) async {
    await source.create(Entry(date: DateTime(2020), mood: 4, energy: 4, anxiety: 4));
    final active = await source.createMobileBackup(openArchive: copyArchive);
    await target.restoreMobileBackup(active, sealArchive: copyArchive);
    await target.moveToTrash(1);
    final trash = MobileBackup.parse((await target.createMobileBackup(openArchive: copyArchive)).encode());
    await target.restoreMobileBackup(trash, safetyCopy: trash, sealArchive: copyArchive);
    final db = await openDatabase(targetPath, singleInstance: false);
    await db.delete('entries', where: 'id = ?', whereArgs: [1]);
    await db.close();
    await expectLater(target.previewMobileRestore(trash),
        throwsA(isA<MobileBackupException>().having((e) => e.code, 'code', 'deleted')));
  });

  testWidgets('rejects unknown tables, types and duplicate keys', (_) async {
    final backup = await source.createMobileBackup(openArchive: copyArchive);
    final raw = jsonDecode(utf8.decode(backup.encode())) as Map<String, dynamic>;
    (raw['tables'] as Map<String, dynamic>)['unknown'] = [];
    expect(() => MobileBackup.parse(Uint8List.fromList(utf8.encode(jsonEncode(raw)))), throwsA(isA<MobileBackupException>()));
    (raw['tables'] as Map<String, dynamic>).remove('unknown');
    ((raw['tables'] as Map<String, dynamic>)['preferences'] as List).single['id'] = '1';
    expect(() => MobileBackup.parse(Uint8List.fromList(utf8.encode(jsonEncode(raw)))), throwsA(isA<MobileBackupException>()));
    final duplicate = utf8.decode(backup.encode()).replaceFirst('"version":1', '"version":1,"version":1');
    expect(() => MobileBackup.parse(Uint8List.fromList(utf8.encode(duplicate))), throwsA(isA<MobileBackupException>()));
  });
}
