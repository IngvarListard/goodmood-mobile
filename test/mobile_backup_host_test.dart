import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/portability/mobile_backup.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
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
      await repo.createInsight(const InsightDraft(text: 'synthetic advice'));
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

      for (final pair in [
        (8, 17),
        (7, 16),
        (6, 17),
        (6, 15),
        (5, 16),
        (4, 15),
        (1, 12),
      ]) {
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

  test(
    'v7 roundtrips sleep visibility, insights and related data',
    () async {
      final sourceDb = await HostDatabase.create('source.db');
      final targetDb = await HostDatabase.create('target.db');
      final now = DateTime.utc(2024, 3, 31, 12);
      final source = await EntryRepository.open(
        databasePath: sourceDb.path,
        now: () => now,
      );
      final target = await EntryRepository.open(
        databasePath: targetDb.path,
        now: () => now,
      );
      addTearDown(() async {
        await source.close();
        await target.close();
        await sourceDb.dispose();
        await targetDb.dispose();
      });
      final entryId = await source.create(
        Entry(
          date: DateTime(2024, 3, 31),
          ratings: {'mood': 2, 'energy': 7, 'anxiety': 4},
        ),
      );
      final insight = await source.createInsight(
        InsightDraft(
          text: 'Synthetic first line\nSecond line',
          conditions: const [
            InsightCondition('mood', 0, 3),
            InsightCondition('energy', 6, 10),
          ],
          entryId: entryId,
        ),
      );
      await source.addHelpedEvent(insight.id);
      await source.addHelpedEvent(insight.id);
      await source.hide(DateTime(2024, 3, 31));
      await source.hideCard(insight.id, DateTime(2024, 3, 31));
      await source.recordInsightFirstShown(insight.id, DateTime(2024, 3, 31));
      await source.scaleCatalog.setSeriesVisible(sleepSeriesId, false);
      final raw = await openDatabase(sourceDb.path, singleInstance: false);
      await raw.insert('insights', {
        'id': 100,
        'context': 'legacy context',
        'category': 'general',
        'advice': jsonEncode(['first advice', 'second advice']),
        'identity': 'legacy identity',
        'entry_id': 999,
        'created_at': 1,
        'updated_at': 2,
        'deleted_at': null,
        'state_label': 'neutral',
        'period_label': 'low',
        'text': null,
      });
      await raw.close();

      final backup = await source.createMobileBackup(openArchive: copyArchive);
      final decoded = MobileBackup.parse(backup.encode());
      expect(decoded.tables['insight_conditions'], [
        {
          'insight_id': insight.id,
          'scale_id': 'mood',
          'min_value': 0,
          'max_value': 3,
          'position': 0,
        },
        {
          'insight_id': insight.id,
          'scale_id': 'energy',
          'min_value': 6,
          'max_value': 10,
          'position': 1,
        },
      ]);
      expect(
        decoded.tables['insight_helped_events']!.map(
          (row) => row['insight_id'],
        ),
        [insight.id, insight.id],
      );
      expect(decoded.tables['insight_card_dismissals'], [
        {'insight_id': insight.id, 'day': '2024-03-31'},
      ]);
      expect(decoded.tables['insight_rotation'], [
        {'day': '2024-03-31', 'insight_id': insight.id},
      ]);
      expect(decoded.tables['dismissals'], [
        {'day': '2024-03-31'},
      ]);
      final legacyRow = decoded.tables['insights']!.singleWhere(
        (row) => row['id'] == 100,
      );
      expect(legacyRow['text'], isNull);
      expect(legacyRow['entry_id'], 999);

      expect(
        await target.restoreMobileBackup(decoded, sealArchive: copyArchive),
        isTrue,
      );
      expect(await target.scaleCatalog.readHiddenSeries(), {sleepSeriesId});
      final restored = (await target.readInsightById(insight.id))!;
      expect(restored.text, 'Synthetic first line\nSecond line');
      expect(restored.conditions, const [
        InsightCondition('mood', 0, 3),
        InsightCondition('energy', 6, 10),
      ]);
      expect(restored.entryId, entryId);
      expect(restored.helpedEvents, hasLength(2));
      final legacy = (await target.readInsightById(100))!;
      expect(legacy.text, isNull);
      expect(legacy.context, 'legacy context');
      expect(legacy.category, InsightCategory.general);
      expect(legacy.advice, ['first advice', 'second advice']);
      expect(legacy.identity, 'legacy identity');
      expect(legacy.entryId, 999);
      expect(legacy.stateLabel, StateLabel.neutral);
      expect(legacy.periodLabel, StateLabel.low);
      expect(legacy.conditions, isEmpty);
      expect(legacy.helpedEvents, isEmpty);
      expect(await target.isHidden(DateTime(2024, 3, 31)), isTrue);
      expect(await target.isCardHidden(insight.id, DateTime(2024, 3, 31)), isTrue);
      expect(await target.readHiddenCards(DateTime(2024, 3, 31)), {insight.id});
      expect(await target.readFirstInsightId(DateTime(2024, 3, 31)), insight.id);
      expect(await target.isHidden(DateTime(2024, 4)), isFalse);
      expect(await target.readHiddenCards(DateTime(2024, 4)), isEmpty);
      expect(await target.readFirstInsightId(DateTime(2024, 4)), isNull);

      final roundtrip = await target.createMobileBackup(
        openArchive: copyArchive,
      );
      expect(roundtrip.tables, decoded.tables);
      expect(
        roundtrip.archive.map((item) => item.toJson()),
        decoded.archive.map((item) => item.toJson()),
      );
    },
  );

  test('v5 copy restores without v6 tables or invented associations', () async {
    final sourceDb = await HostDatabase.create('source.db');
    final targetDb = await HostDatabase.create('target.db');
    final source = await EntryRepository.open(databasePath: sourceDb.path);
    final target = await EntryRepository.open(databasePath: targetDb.path);
    addTearDown(() async {
      await source.close();
      await target.close();
      await sourceDb.dispose();
      await targetDb.dispose();
    });
    final raw = await openDatabase(sourceDb.path, singleInstance: false);
    await raw.insert('insights', {
      'id': 1,
      'context': 'legacy context',
      'category': 'general',
      'advice': jsonEncode(['first advice', 'second advice']),
      'identity': null,
      'entry_id': 999,
      'created_at': 1,
      'updated_at': 2,
      'deleted_at': null,
      'state_label': null,
      'period_label': null,
      'text': null,
    });
    await raw.close();
    final backup = await source.createMobileBackup(openArchive: copyArchive);
    final root =
        jsonDecode(utf8.decode(backup.encode())) as Map<String, dynamic>
          ..['version'] = 5
          ..['schemaVersion'] = 15;
    final tables = root['tables'] as Map<String, dynamic>;
    for (final table in const [
      'insight_conditions',
      'insight_helped_events',
      'insight_card_dismissals',
      'insight_rotation',
    ]) {
      tables.remove(table);
    }
    for (final insight in tables['insights'] as List) {
      (insight as Map<String, dynamic>).remove('text');
    }
    final old = MobileBackup.parse(
      Uint8List.fromList(utf8.encode(jsonEncode(root))),
    );
    expect(old.tables['insight_conditions'], isEmpty);
    expect(old.tables['insight_helped_events'], isEmpty);
    expect(old.tables['insight_card_dismissals'], isEmpty);
    expect(old.tables['insight_rotation'], isEmpty);
    expect(old.tables['insights']!.single['text'], isNull);
    expect(old.tables['insights']!.single['advice'], '["first advice","second advice"]');

    expect(
      await target.restoreMobileBackup(old, sealArchive: copyArchive),
      isTrue,
    );
    final restored = (await target.readInsightById(1))!;
    expect(restored.text, isNull);
    expect(restored.context, 'legacy context');
    expect(restored.category, InsightCategory.general);
    expect(restored.advice, ['first advice', 'second advice']);
    expect(restored.entryId, 999);
    expect(restored.conditions, isEmpty);
    expect(restored.helpedEvents, isEmpty);
  });

  test('v6 preserves sleep minutes, but sleep is visible', () async {
    final db = await HostDatabase.create();
    final repo = await EntryRepository.open(
      databasePath: db.path,
      now: () => DateTime.utc(2024, 3, 31, 12),
    );
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    final entryId = await repo.create(
      Entry(
        date: DateTime(2024, 3, 31),
        ratings: {'mood': 2, 'energy': 7, 'anxiety': 4},
        sleepMinutes: 435,
      ),
    );
    final insight = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic v6 advice',
        conditions: [InsightCondition('mood', 0, 3)],
      ),
    );
    await repo.addHelpedEvent(insight.id);
    await repo.scaleCatalog.setSeriesVisible('mood', false);
    final safety = await repo.createMobileBackup(openArchive: copyArchive);
    final wire = jsonDecode(utf8.decode(safety.encode())) as Map<String, dynamic>
      ..['version'] = 6
      ..['schemaVersion'] = 16;
    Uint8List payload() => Uint8List.fromList(utf8.encode(jsonEncode(wire)));

    final old = MobileBackup.parse(payload());
    final tables = wire['tables'] as Map<String, dynamic>;
    final hidden = tables['hidden_series'] as List;
    hidden.single['scale_id'] = sleepSeriesId;
    expect(() => MobileBackup.parse(payload()), throwsA(backupError('invalid')));

    expect(
      await repo.restoreMobileBackup(
        old,
        safetyCopy: safety,
        sealArchive: copyArchive,
      ),
      isTrue,
    );
    expect((await repo.readById(entryId))!.entry.sleepMinutes, 435);
    expect(await repo.scaleCatalog.readHiddenSeries(), {'mood'});
    final restored = (await repo.readInsightById(insight.id))!;
    expect(restored.text, 'Synthetic v6 advice');
    expect(restored.conditions, [const InsightCondition('mood', 0, 3)]);
    expect(restored.helpedEvents, hasLength(1));
  });

  test('rejects invalid insight data before replacement', () async {
    final db = await HostDatabase.create();
    final repo = await EntryRepository.open(
      databasePath: db.path,
      now: () => DateTime.utc(2024, 3, 31, 12),
    );
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    final entryId = await repo.create(
      Entry(
        date: DateTime(2024, 3, 31),
        ratings: {'mood': 2, 'energy': 7, 'anxiety': 4},
      ),
    );
    final insight = await repo.createInsight(
      InsightDraft(
        text: 'Synthetic text',
        conditions: const [
          InsightCondition('mood', 0, 3),
          InsightCondition('energy', 6, 10),
        ],
        entryId: entryId,
      ),
    );
    await repo.addHelpedEvent(insight.id);
    await repo.hide(DateTime(2024, 3, 31));
    await repo.hideCard(insight.id, DateTime(2024, 3, 31));
    await repo.recordInsightFirstShown(insight.id, DateTime(2024, 3, 31));
    final backup = await repo.createMobileBackup(openArchive: copyArchive);
    MobileBackup fresh() => MobileBackup.parse(backup.encode());
    void expectInvalid(void Function(MobileBackup backup) mutate) {
      final malformed = fresh();
      mutate(malformed);
      expect(
        () => MobileBackup.parse(malformed.encode()),
        throwsA(backupError('invalid')),
      );
    }

    Map<String, Object?> legacyRow({
      Object? category = 'general',
      Object? advice = '["synthetic"]',
    }) {
      final row = Map<String, Object?>.of(
        fresh().tables['insights']!.firstWhere((row) => row['text'] != null),
      );
      return {
        ...row,
        'id': 1000,
        'context': 'legacy',
        'category': category,
        'advice': advice,
        'text': null,
      };
    }

    expectInvalid((b) => b.tables['insights']!.first['text'] = '   ');
    expectInvalid((b) => b.tables['insights']!.first['text'] = null);
    expectInvalid((b) => b.tables['insights']!.add(legacyRow(category: null)));
    expectInvalid((b) => b.tables['insights']!.add(legacyRow(advice: null)));
    expectInvalid((b) => b.tables['insights']!.add(legacyRow(advice: 'not json')));
    expectInvalid((b) => b.tables['insights']!.add(legacyRow(advice: '[1]')));
    expectInvalid((b) => b.tables['insights']!.add(legacyRow(advice: '{}')));
    expectInvalid((b) => b.tables['insights']!.add(legacyRow(category: 'other')));

    expectInvalid(
      (b) => b.tables['insight_conditions']!.first['scale_id'] = 'missing',
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.first['scale_id'] = summaryScaleId,
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.first['scale_id'] = sleepSeriesId,
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.first['min_value'] = -1,
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.first['max_value'] = 11,
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.first['min_value'] = 4,
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.first['position'] = -1,
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.last['position'] = 0,
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.first['insight_id'] = 999,
    );
    expectInvalid(
      (b) => b.tables['insight_conditions']!.add({
        ...b.tables['insight_conditions']!.first,
      }),
    );
    expectInvalid(
      (b) => b.tables['insight_helped_events']!.add({
        ...b.tables['insight_helped_events']!.single,
      }),
    );
    expectInvalid(
      (b) => b.tables['insight_helped_events']!.single['insight_id'] = 999,
    );
    expectInvalid(
      (b) => b.tables['insight_helped_events']!.single['helped_at'] =
          8640000000000000001,
    );
    expectInvalid(
      (b) => b.tables['insight_helped_events']!.single['helped_at'] = null,
    );
    expectInvalid(
      (b) => b.tables['insight_card_dismissals']!.single['insight_id'] = 999,
    );
    expectInvalid(
      (b) => b.tables['insight_card_dismissals']!.single['day'] = '2024-02-30',
    );
    expectInvalid(
      (b) => b.tables['insight_rotation']!.single['insight_id'] = 999,
    );
    expectInvalid(
      (b) => b.tables['insight_rotation']!.single['day'] = '2024-3-31',
    );
    expectInvalid(
      (b) => b.tables['insight_card_dismissals']!.add({
        'insight_id': insight.id,
        'day': '2024-03-31',
      }),
    );
    expectInvalid(
      (b) => b.tables['insight_rotation']!.add({
        'day': '2024-03-31',
        'insight_id': insight.id,
      }),
    );
    // Мягкая ссылка на отсутствующую запись и пропавшая цель не ошибка.
    final dangling = fresh()..tables['insights']!.first['entry_id'] = 123456;
    expect(dangling.tables['insights']!.first['entry_id'], 123456);
    expect(() => MobileBackup.parse(dangling.encode()), returnsNormally);
  });

  test('condition change after a safety copy is detected as changed', () async {
    final db = await HostDatabase.create();
    final target = await EntryRepository.open(databasePath: db.path);
    addTearDown(() async {
      await target.close();
      await db.dispose();
    });
    final insight = await target.createInsight(
      const InsightDraft(
        text: 'Synthetic',
        conditions: [InsightCondition('mood', 0, 3)],
      ),
    );
    final safety = await target.createMobileBackup(openArchive: copyArchive);
    await target.updateInsightConditions(insight.id, const [
      InsightCondition('mood', 0, 10),
    ]);
    await expectLater(
      target.restoreMobileBackup(
        safety,
        safetyCopy: safety,
        sealArchive: copyArchive,
      ),
      throwsA(backupError('changed')),
    );
    expect(
      (await target.readInsightById(insight.id))!.conditions,
      const [InsightCondition('mood', 0, 10)],
    );
  });
}
