import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/state_period.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';
import 'package:goodmood_mobile/scales/diary_scale_schema.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'historical_entry_fixture.dart';

const legacyEntriesSchema = '''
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
        ''';

const legacyEntry = {
  'id': 42,
  'date': '2020-01-02',
  'created_at': 123456,
  'mood': 1,
  'energy': 2,
  'anxiety': 3,
  'focus': 4,
  'aggression': 5,
  'sleep_minutes': 432,
  'note': 'synthetic legacy',
};

Future<void> useV6InsightsSchema(Database db) async {
  await restorePreV9Entries(db);
  await db.execute('DROP TABLE insights');
  await db.execute('''
          CREATE TABLE insights (
            id INTEGER PRIMARY KEY,
            context TEXT NOT NULL,
            category TEXT NOT NULL,
            advice TEXT NOT NULL,
            identity TEXT,
            entry_id INTEGER,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER
          )
        ''');
  await db.execute('ALTER TABLE insights ADD COLUMN state_label TEXT');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String testPath;

  setUp(() async {
    testPath = path.join(
      await getDatabasesPath(),
      'synthetic_repository_test.db',
    );
    await deleteDatabase(testPath);
  });
  tearDown(() async => deleteDatabase(testPath));
  testWidgets('v10 migration retains data and leaves event time unknown', (
    _,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    final id = await repository.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        note: 'synthetic migration',
      ),
    );
    await repository.close();
    var db = await openDatabase(testPath);
    await restoreFixedEntries(db, version: 10);
    final before = (await db.query('entries')).single;
    await db.setVersion(10);
    await db.close();
    repository = await EntryRepository.open(databasePath: testPath);
    final entry = (await repository.readById(id))!;
    expect(entry.entry.eventMinuteOfDay, isNull);
    expect(entry.entry.historicalEventPeriod, isNull);
    await repository.close();
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 15);
    expect((await db.query('entries')).single, {
      ...withoutFixedRatings(before),
      'event_minute_of_day': null,
      'historical_event_period': null,
    });
    await expectLater(
      db.update('entries', {'event_minute_of_day': 1440}),
      throwsA(anything),
    );
    await expectLater(
      db.update('entries', {'historical_event_period': 'night'}),
      throwsA(anything),
    );
    await db.close();
  });

  testWidgets(
    'v10 incompatible schema fails without changing data or version',
    (_) async {
      var repository = await EntryRepository.open(databasePath: testPath);
      await repository.create(
        Entry(
          date: DateTime(2020),
          ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        ),
      );
      await repository.close();
      var db = await openDatabase(testPath);
      await removeActivityCatalog(db);
      final before = await db.query('entries');
      await db.setVersion(10);
      await db.close();
      await expectLater(
        EntryRepository.open(databasePath: testPath),
        throwsA(anything),
      );
      db = await openDatabase(testPath);
      expect(await db.getVersion(), 10);
      expect(await db.query('entries'), before);
      await db.close();
    },
  );

  testWidgets(
    'event fields and supplied creation instant survive updates and trash',
    (_) async {
      final savedAt = DateTime.utc(2024, 1, 2, 3, 4);
      final repository = await EntryRepository.open(databasePath: testPath);
      final id = await repository.create(
        Entry(
          date: DateTime(2020),
          ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
          eventMinuteOfDay: 0,
          historicalEventPeriod: 'morning',
        ),
        savedAt: savedAt,
      );
      final saved = (await repository.readById(id))!;
      expect(saved.createdAt, savedAt);
      await repository.update(
        saved,
        Entry(
          date: saved.entry.date,
          ratings: const {'mood': 2, 'energy': 2, 'anxiety': 3},
          eventMinuteOfDay: saved.entry.eventMinuteOfDay,
          historicalEventPeriod: saved.entry.historicalEventPeriod,
        ),
      );
      await repository.moveToTrash(id);
      await repository.restoreFromTrash(id);
      final restored = (await repository.readById(id))!;
      expect(restored.createdAt, savedAt);
      expect(restored.entry.eventMinuteOfDay, 0);
      expect(restored.entry.historicalEventPeriod, 'morning');
      await repository.close();
    },
  );

  testWidgets('v8 migration preserves data, tombstones and entry indexes', (
    _,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    final id = await repository.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        note: 'synthetic',
      ),
    );
    await repository.close();
    var db = await openDatabase(testPath);
    await restorePreV9Entries(db);
    await db.execute('CREATE INDEX synthetic_entries_date ON entries(date)');
    await db.insert('entry_tombstones', {'id': 99});
    await db.setVersion(8);
    await db.close();
    repository = await EntryRepository.open(
      databasePath: testPath,
      readLegacyReminders: () async =>
          throw StateError('unexpected settings migration'),
    );
    expect((await repository.readById(id))!.entry.note, 'synthetic');
    await repository.close();
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 15);
    expect(await db.query('entry_tombstones'), [
      {'id': 99, 'stable_id': isA<String>()},
    ]);
    expect(
      await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'synthetic_entries_date'",
      ),
      isNotEmpty,
    );
    await db.close();
  });

  testWidgets('v9 migration preserves entries, tombstones and legacy data', (
    _,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();
    var db = await openDatabase(testPath);
    await restoreV9Entries(db);
    final active = {
      ...legacyEntry,
      'historical_created_at': 'synthetic historical time',
    };
    final trashed = {
      ...legacyEntry,
      'id': 43,
      'note': 'synthetic trash',
      'deleted_at': 100,
    };
    await db.insert('entries', active);
    await db.insert('entries', trashed);
    await db.insert('entry_tombstones', {'id': 43});
    await db.insert('entry_tombstones', {'id': 44});
    final provenance = {
      'source_id': 'synthetic-source',
      'owner_id': 1,
      'entity_table': 'entries',
      'entity_key': '42',
      'local_id': 42,
      'related_entry_key': 'synthetic-related',
      'group_key': 'synthetic-group',
    };
    final archive = {
      'source_id': 'synthetic-source',
      'owner_id': 1,
      'entity_table': 'entries',
      'entity_key': '42',
      'ciphertext': Uint8List.fromList([1, 2, 3]),
    };
    await db.insert('legacy_provenance', provenance);
    await db.insert('legacy_archive', archive);
    final originalEntries = await db.query('entries', orderBy: 'id');
    await db.setVersion(9);
    await db.close();

    repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 15);
    final entries = await db.query('entries', orderBy: 'id');
    final tombstones = await db.query('entry_tombstones', orderBy: 'id');
    final activeId = entries[0]['stable_id'] as String;
    final trashedId = entries[1]['stable_id'] as String;
    final purgedId = tombstones[1]['stable_id'] as String;
    expect({activeId, trashedId, purgedId}, hasLength(3));
    expect([activeId, trashedId, purgedId], everyElement(isNotEmpty));
    expect(tombstones[0], {'id': 43, 'stable_id': trashedId});
    expect(tombstones[1]['id'], 44);
    expect(entries, [
      {
        ...withoutFixedRatings(originalEntries[0]),
        'stable_id': activeId,
        'event_minute_of_day': null,
        'historical_event_period': null,
      },
      {
        ...withoutFixedRatings(originalEntries[1]),
        'stable_id': trashedId,
        'event_minute_of_day': null,
        'historical_event_period': null,
      },
    ]);
    expect(await db.query('legacy_provenance'), [provenance]);
    final savedArchive = (await db.query('legacy_archive')).single;
    expect(savedArchive['ciphertext'], orderedEquals([1, 2, 3]));
    expect(Map.of(savedArchive)..remove('ciphertext'), {
      'source_id': 'synthetic-source',
      'owner_id': 1,
      'entity_table': 'entries',
      'entity_key': '42',
    });
    await db.close();

    repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();
    db = await openDatabase(testPath);
    expect(await db.query('entries', orderBy: 'id'), entries);
    expect(await db.query('entry_tombstones', orderBy: 'id'), tombstones);
    await db.close();
  });

  testWidgets('legacy batch is atomic and deleted identities stay blocked', (
    _,
  ) async {
    var now = DateTime.utc(2024, 1, 1);
    final repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    const diary = LegacyIdentity('synthetic-source', 1, 'entries', '42');
    const linked = LegacyIdentity('synthetic-source', 1, 'insights', '7');
    const bad = LegacyIdentity('synthetic-source', 1, 'insights', '8');
    final sealed = Uint8List.fromList(List.generate(1200000, (i) => i % 251));
    final entry = Entry(
      date: DateTime(2020),
      ratings: const {'mood': 1},
      sleepMinutes: 1530,
    );
    final first = LegacyImportRow(
      identity: diary,
      entry: entry,
      historicalCreatedAt: '2020-01-01 12:00:00',
      ciphertext: sealed,
    );
    await expectLater(
      repository.importLegacyBatch([
        first,
        const LegacyImportRow(identity: bad),
      ]),
      throwsA(isA<LegacyImportException>()),
    );
    expect(await repository.readAll(), isEmpty);
    expect(await repository.listLegacyArchive(), isEmpty);
    await expectLater(
      repository.importLegacyBatch([
        LegacyImportRow(
          identity: diary,
          entry: entry,
          ciphertext: sealed,
          createdAt: DateTime(2020),
        ),
      ]),
      throwsA(isA<LegacyImportException>()),
    );
    await expectLater(
      repository.importLegacyBatch([
        LegacyImportRow(
          identity: diary,
          entry: entry,
          ciphertext: sealed,
          historicalCreatedAt: 'x' * (256 * 1024 + 1),
        ),
      ]),
      throwsA(isA<LegacyImportException>()),
    );
    final imported = await repository.importLegacyBatch([
      first,
      LegacyImportRow(
        identity: linked,
        relatedEntryKey: '42',
        ciphertext: Uint8List.fromList([1, 2, 3]),
      ),
    ]);
    final id = imported.first.localId!;
    final saved = (await repository.readById(id))!;
    expect(saved.createdAt, isNull);
    // Импорт хранит только явно введённые оценки: пропуски не становятся нулями.
    expect(saved.entry.ratings, {'mood': 1});
    expect(saved.historicalCreatedAt, '2020-01-01 12:00:00');
    expect(saved.entry.sleepMinutes, 1530);
    expect(await repository.readLegacyArchive(diary), orderedEquals(sealed));
    final edited = await repository.update(
      saved,
      Entry(
        date: saved.entry.date,
        ratings: const {'mood': 2},
        sleepMinutes: 1530,
      ),
    );
    expect(edited.historicalCreatedAt, saved.historicalCreatedAt);
    expect(
      (await repository.previewLegacyImport([
        LegacyImportRow(identity: diary, expectedCiphertext: sealed),
      ])).single.disposition,
      LegacyDisposition.unchanged,
    );
    await expectLater(
      repository.importLegacyBatch([
        LegacyImportRow(
          identity: diary,
          expectedCiphertext: Uint8List.fromList([9]),
        ),
      ]),
      throwsA(isA<LegacyImportException>()),
    );
    await repository.moveToTrash(id);
    expect(
      (await repository.previewLegacyImport([
        LegacyImportRow(identity: diary, expectedCiphertext: sealed),
      ])).single.disposition,
      LegacyDisposition.deleted,
    );
    await expectLater(
      repository.importLegacyBatch([
        LegacyImportRow(identity: diary, expectedCiphertext: sealed),
      ]),
      throwsA(isA<LegacyImportException>()),
    );
    now = now.add(const Duration(days: 31));
    await repository.purgeExpiredTrash();
    expect(await repository.readLegacyArchive(diary), isNull);
    expect(await repository.readLegacyArchive(linked), [1, 2, 3]);
    expect(
      (await repository.lookupLegacyEntry(diary)).disposition,
      LegacyDisposition.deleted,
    );
    expect((await repository.listLegacyArchive()).single.relatedEntryKey, '42');
    await repository.close();
  });

  testWidgets(
    'legacy archive keeps hidden fields and never activates notifications',
    (_) async {
      final repository = await EntryRepository.open(databasePath: testPath);
      const diary = LegacyIdentity('synthetic-source', 1, 'entries', '42');
      const snapshot = LegacyIdentity(
        'synthetic-source',
        1,
        'user_notification_settings',
        'morning',
      );
      await repository.importLegacyBatch([
        LegacyImportRow(
          identity: diary,
          entry: Entry(
            date: DateTime(2020, 1, 2),
            ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
            sleepMinutes: 420,
            stateLabel: StateLabel.low,
          ),
          historicalCreatedAt: '2020-01-02 12:00:00',
          ciphertext: Uint8List.fromList([1, 2, 3]),
        ),
        LegacyImportRow(
          identity: snapshot,
          ciphertext: Uint8List.fromList([4, 5, 6]),
        ),
      ]);
      final saved = (await repository.readAll()).single;
      expect(saved.entry.ratings, {'mood': 4, 'energy': 5, 'anxiety': 6});
      final edited = await repository.update(
        saved,
        Entry(
          date: saved.entry.date,
          ratings: {...saved.entry.ratings, 'mood': 7},
          sleepMinutes: saved.entry.sleepMinutes,
          stateLabel: saved.entry.stateLabel,
        ),
      );
      expect(edited.entry.stateLabel, StateLabel.low);
      expect(edited.entry.ratings, {'mood': 7, 'energy': 5, 'anxiety': 6});
      expect(edited.historicalCreatedAt, saved.historicalCreatedAt);
      expect(
        (await repository.readById(saved.id))!.entry.stateLabel,
        StateLabel.low,
      );
      expect(await repository.readLegacyArchive(diary), [1, 2, 3]);
      expect(await repository.readLegacyArchive(snapshot), [4, 5, 6]);
      await repository.close();
      final db = await openDatabase(testPath);
      expect((await db.query('reminder_settings')).length, 4);
      expect(
        await db.query(
          'reminder_settings',
          where: 'enabled = 1 OR minute IS NOT NULL',
        ),
        isEmpty,
      );
      await db.close();
    },
  );

  testWidgets('archive pagination sorts numeric IDs numerically', (_) async {
    final repository = await EntryRepository.open(databasePath: testPath);
    await repository.importLegacyBatch([
      for (final key in ['10', '2', '1'])
        LegacyImportRow(
          identity: LegacyIdentity('synthetic-source', 1, 'insights', key),
          ciphertext: Uint8List.fromList([1]),
        ),
    ]);
    final first = await repository.listLegacyArchive(
      table: 'insights',
      limit: 2,
    );
    final second = await repository.listLegacyArchive(
      table: 'insights',
      limit: 2,
      offset: 2,
    );
    expect([...first, ...second].map((item) => item.identity.key), [
      '1',
      '2',
      '10',
    ]);
    await repository.close();
  });

  testWidgets('archive groups chat and isolates related medication rows', (
    _,
  ) async {
    final repository = await EntryRepository.open(databasePath: testPath);
    final ciphertext = Uint8List.fromList([1]);
    await repository.importLegacyBatch([
      for (final pair in [('10', '2'), ('2', '10'), ('1', '2'), ('3', '10')])
        LegacyImportRow(
          identity: LegacyIdentity('source-a', 1, 'ai_chat_messages', pair.$1),
          groupKey: pair.$2,
          ciphertext: ciphertext,
        ),
      for (final table in ['medication_logs', 'medication_dose_changes'])
        for (final item in [
          ('source-a', 1, '1', '7'),
          ('source-a', 1, '2', '8'),
          ('source-a', 1, '5', '7'),
          ('source-a', 2, '3', '7'),
          ('source-b', 1, '4', '7'),
        ])
          LegacyImportRow(
            identity: LegacyIdentity(item.$1, item.$2, table, item.$3),
            groupKey: item.$4,
            ciphertext: ciphertext,
          ),
    ]);
    final chat = [
      ...await repository.listLegacyArchive(
        table: 'ai_chat_messages',
        limit: 2,
      ),
      ...await repository.listLegacyArchive(
        table: 'ai_chat_messages',
        limit: 2,
        offset: 2,
      ),
    ];
    expect(chat.map((item) => (item.groupKey, item.identity.key)), [
      ('2', '1'),
      ('2', '10'),
      ('10', '2'),
      ('10', '3'),
    ]);
    const parent = LegacyIdentity('source-a', 1, 'medications', '7');
    for (final table in ['medication_logs', 'medication_dose_changes']) {
      final rows = [
        ...await repository.listLegacyArchive(
          table: table,
          parent: parent,
          limit: 1,
        ),
        ...await repository.listLegacyArchive(
          table: table,
          parent: parent,
          limit: 1,
          offset: 1,
        ),
      ];
      expect(rows.map((item) => item.identity.key), ['1', '5']);
      expect(rows.map((item) => item.groupKey), ['7', '7']);
      expect(
        await repository.listLegacyArchive(
          table: table,
          parent: parent,
          offset: 2,
        ),
        isEmpty,
      );
    }
    expect((await repository.listLegacyArchive(parent: parent)).length, 14);
    await repository.close();
  });

  testWidgets(
    'period suggestion scans seven calendar days and tolerates one gap',
    (_) async {
      var repository = await EntryRepository.open(databasePath: testPath);
      Future<void> add(int day) async {
        await repository.create(
          Entry(
            date: DateTime(2024, 3, day),
            ratings: const {'mood': 1, 'energy': 1, 'anxiety': 1},
            stateLabel: StateLabel.steady,
          ),
        );
      }

      await add(1);
      await add(4);
      await add(6);
      await add(8);
      await add(10);
      expect(
        await repository.readSuggestedPeriodStart(
          StateLabel.steady,
          DateTime(2024, 3, 10, 23),
        ),
        DateTime(2024, 3, 4),
      );
      expect(
        await repository.readSuggestedPeriodStart(
          StateLabel.steady,
          DateTime(2024, 3, 11),
        ),
        DateTime(2024, 3, 6),
      );
      expect(
        await repository.readSuggestedPeriodStart(
          StateLabel.steady,
          DateTime(2024, 3, 12),
        ),
        isNull,
      );
      expect(
        await repository.readSuggestedPeriodStart(
          StateLabel.steady,
          DateTime(2024, 3, 4),
        ),
        isNull,
      );
      await repository.close();
    },
  );

  testWidgets('period suggestion uses the latest active manual label only', (
    _,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();
    final db = await openDatabase(testPath);
    Future<void> add(
      int id,
      String date,
      int created,
      String? label, {
      bool trashed = false,
    }) async {
      await db.insert('entries', {
        'id': id,
        'date': date,
        'created_at': created,
        'state_label': label,
        'deleted_at': trashed ? 1 : null,
      });
    }

    await add(1, '2024-03-10', 1, 'steady');
    await add(2, '2024-03-09', 1, 'steady');
    await add(3, '2024-03-09', 1, 'low');
    await add(4, '2024-03-09', 2, 'steady', trashed: true);
    await add(5, '2024-03-08', 1, 'steady');
    await db.execute('CREATE TABLE archive (date TEXT, state_label TEXT)');
    await db.insert('archive', {'date': '2024-03-09', 'state_label': 'steady'});
    await db.close();
    repository = await EntryRepository.open(databasePath: testPath);
    expect(
      await repository.readSuggestedPeriodStart(
        StateLabel.steady,
        DateTime(2024, 3, 10),
      ),
      isNull,
    );
    await repository.close();
    final update = await openDatabase(testPath);
    await update.update(
      'entries',
      {'state_label': null},
      where: 'id = ?',
      whereArgs: [3],
    );
    await update.close();
    repository = await EntryRepository.open(databasePath: testPath);
    expect(
      await repository.readSuggestedPeriodStart(
        StateLabel.steady,
        DateTime(2024, 3, 10),
      ),
      DateTime(2024, 3, 8),
    );
    await repository.close();
  });

  testWidgets('period suggestion respects overlapping closed and open floors', (
    _,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    for (var day = 5; day <= 10; day++) {
      await repository.create(
        Entry(
          date: DateTime(2024, 3, day),
          ratings: const {'mood': 1, 'energy': 1, 'anxiety': 1},
          stateLabel: StateLabel.steady,
        ),
      );
    }
    await repository.close();
    var db = await openDatabase(testPath);
    for (final period in [
      ['2024-03-01', '2024-03-08'],
      ['2024-03-02', '2024-03-06'],
      ['2024-03-11', '2024-03-12'],
    ]) {
      await db.insert('state_periods', {
        'start_date': period[0],
        'end_date': period[1],
        'state_label': 'low',
      });
    }
    await db.close();
    repository = await EntryRepository.open(databasePath: testPath);
    expect(
      await repository.readSuggestedPeriodStart(
        StateLabel.steady,
        DateTime(2024, 3, 10),
      ),
      DateTime(2024, 3, 9),
    );
    await repository.close();
    db = await openDatabase(testPath);
    await db.insert('state_periods', {
      'start_date': '2024-03-09',
      'end_date': null,
      'state_label': 'low',
    });
    await db.close();
    repository = await EntryRepository.open(databasePath: testPath);
    expect(
      await repository.readSuggestedPeriodStart(
        StateLabel.steady,
        DateTime(2024, 3, 10),
      ),
      isNull,
    );
    await repository.close();
  });

  testWidgets('v5 overlapping periods survive migration without new overlaps', (
    _,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    final entryId = await repository.create(
      Entry(
        date: DateTime(2020, 1, 2),
        ratings: const {'mood': 3, 'energy': 4, 'anxiety': 5},
        stateLabel: StateLabel.steady,
      ),
    );
    await repository.close();
    var db = await openDatabase(testPath);
    await useV6InsightsSchema(db);
    await db.execute('DROP TABLE state_periods');
    await db.execute('''
          CREATE TABLE state_periods (
            id INTEGER PRIMARY KEY,
            start_date TEXT NOT NULL,
            end_date TEXT NOT NULL,
            state_label TEXT NOT NULL,
            CHECK (start_date <= end_date)
          )
        ''');
    await db.insert('state_periods', {
      'id': 10,
      'start_date': '2020-01-01',
      'end_date': '2020-01-03',
      'state_label': 'low',
    });
    await db.insert('state_periods', {
      'id': 11,
      'start_date': '2020-01-02',
      'end_date': '2020-01-02',
      'state_label': 'anxiety',
    });
    await db.execute('DROP TABLE preferences');
    await db.execute('DROP TABLE reminder_settings');
    await db.setVersion(5);
    await db.close();
    repository = await EntryRepository.open(databasePath: testPath);
    var periods = await repository.readPeriods();
    expect(periods.map((p) => p.id), [11, 10]);
    expect(periods.last.start, DateTime(2020, 1, 1));
    expect(periods.last.end, DateTime(2020, 1, 3));
    await repository.updatePeriod(
      10,
      DateTime(2020, 1, 1),
      DateTime(2020, 1, 3),
      StateLabel.uplift,
    );
    await expectLater(
      repository.updatePeriod(
        10,
        DateTime(2019, 12, 31),
        DateTime(2020, 1, 3),
        StateLabel.low,
      ),
      throwsA(isA<PeriodConflict>()),
    );
    await expectLater(
      repository.createPeriod(
        DateTime(2020, 1, 3),
        DateTime(2020, 1, 4),
        StateLabel.low,
      ),
      throwsA(isA<PeriodConflict>()),
    );
    await repository.close();
    repository = await EntryRepository.open(databasePath: testPath);
    periods = await repository.readPeriods();
    expect(periods.singleWhere((p) => p.id == 10).label, StateLabel.uplift);
    expect(periods.singleWhere((p) => p.id == 11).label, StateLabel.anxiety);
    expect(
      (await repository.readById(entryId))!.entry.stateLabel,
      StateLabel.steady,
    );
    expect(
      (await repository.readSummary(
        days: 3,
        through: DateTime(2020, 1, 2),
      )).average('mood'),
      3,
    );
    await repository.deletePeriod(10);
    await repository.moveToTrash(entryId);
    expect((await repository.readPeriods()).single.id, 11);
    await repository.close();
  });

  testWidgets('quick periods enforce conflicts, rollback and durable undo', (
    _,
  ) async {
    var repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => DateTime(2024, 3, 10),
    );
    await repository.startPeriod(DateTime(2024, 3, 1), StateLabel.low);
    final original = (await repository.readCurrentPeriod())!;
    await repository.switchPeriod(
      original.id,
      DateTime(2024, 3, 1, 23),
      StateLabel.steady,
    );
    expect((await repository.readCurrentPeriod())!.id, original.id);
    expect((await repository.readCurrentPeriod())!.label, StateLabel.steady);
    await repository.switchPeriod(original.id, original.start, original.label);
    await expectLater(
      repository.startPeriod(DateTime(2024, 3, 11), StateLabel.low),
      throwsA(isA<PeriodConflict>()),
    );
    await expectLater(
      repository.finishPeriod(original.id, DateTime(2024, 2, 29)),
      throwsA(isA<PeriodConflict>()),
    );
    await expectLater(
      repository.startPeriod(DateTime(2024, 3, 2), StateLabel.low),
      throwsA(isA<PeriodConflict>()),
    );
    await expectLater(
      repository.switchPeriod(
        original.id,
        DateTime(2024, 2, 29),
        StateLabel.low,
      ),
      throwsA(isA<PeriodConflict>()),
    );
    await expectLater(
      repository.switchPeriod(
        original.id,
        DateTime(2024, 3, 11),
        StateLabel.low,
      ),
      throwsA(isA<PeriodConflict>()),
    );
    await expectLater(
      repository.finishPeriod(original.id, DateTime(2024, 3, 11)),
      throwsA(isA<PeriodConflict>()),
    );
    await repository.close();
    var db = await openDatabase(testPath);
    await db.execute('''
      CREATE TRIGGER fail_period_insert BEFORE INSERT ON state_periods
      BEGIN SELECT RAISE(ABORT, 'synthetic'); END
    ''');
    await db.close();
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => DateTime(2024, 3, 10),
    );
    await expectLater(
      repository.switchPeriod(
        original.id,
        DateTime(2024, 3, 5),
        StateLabel.anxiety,
      ),
      throwsA(isA<DatabaseException>()),
    );
    expect((await repository.readCurrentPeriod())!.id, original.id);
    await repository.close();
    db = await openDatabase(testPath);
    await db.execute('DROP TRIGGER fail_period_insert');
    await db.close();
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => DateTime(2024, 3, 10),
    );
    await repository.switchPeriod(
      original.id,
      DateTime(2024, 3, 5),
      StateLabel.anxiety,
    );
    expect(
      (await repository.readPeriods())
          .singleWhere((p) => p.id == original.id)
          .end,
      DateTime(2024, 3, 4),
    );
    final current = (await repository.readCurrentPeriod())!;
    await repository.finishPeriod(current.id, DateTime(2024, 3, 8));
    await repository.deletePeriod(current.id);
    await repository.restorePeriod(
      StatePeriod(
        id: current.id,
        start: current.start,
        end: DateTime(2024, 3, 8),
        label: current.label,
      ),
    );
    await expectLater(
      repository.restorePeriod(current),
      throwsA(isA<PeriodConflict>()),
    );
    await repository.deletePeriod(current.id);
    await repository.startPeriod(DateTime(2024, 3, 9), StateLabel.steady);
    expect((await repository.readCurrentPeriod())!.id, greaterThan(current.id));
    await expectLater(
      repository.restorePeriod(current),
      throwsA(isA<PeriodConflict>()),
    );
    await repository.close();
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => DateTime(2024, 3, 10),
    );
    expect((await repository.readCurrentPeriod())!.start, DateTime(2024, 3, 9));
    await repository.close();
  });

  testWidgets('v5 incompatible periods schema rolls back unchanged', (_) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();
    var db = await openDatabase(testPath);
    await useV6InsightsSchema(db);
    await db.execute('DROP TABLE state_periods');
    await db.execute('CREATE TABLE state_periods (synthetic_value INTEGER)');
    await db.insert('state_periods', {'synthetic_value': 7});
    await db.setVersion(5);
    await db.close();
    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsStateError,
    );
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 5);
    expect(await db.query('state_periods'), [
      {'synthetic_value': 7},
    ]);
    await db.close();
  });

  testWidgets('v4 upgrade preserves entries and insights', (_) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();
    var db = await openDatabase(testPath);
    await useV6InsightsSchema(db);
    await db.execute('DROP TABLE state_periods');
    await db.insert('entries', {
      ...legacyEntry,
      'deleted_at': null,
      'state_label': 'steady',
    });
    await db.insert('insights', {
      'id': 7,
      'context': 'synthetic',
      'category': 'coping',
      'advice': '["synthetic"]',
      'entry_id': 42,
      'created_at': 1,
      'updated_at': 2,
      'state_label': 'steady',
    });
    await db.execute('DROP TABLE preferences');
    await db.execute('DROP TABLE reminder_settings');
    await db.setVersion(4);
    await db.close();
    repository = await EntryRepository.open(databasePath: testPath);
    expect((await repository.readById(42))!.entry.note, legacyEntry['note']);
    expect(
      (await repository.readById(42))!.entry.stateLabel,
      StateLabel.steady,
    );
    expect((await repository.readInsights()).single.draft.entryId, 42);
    expect(await repository.readPeriods(), isEmpty);
    await repository.createPeriod(
      DateTime(2020, 1, 2),
      DateTime(2020, 1, 2),
      StateLabel.steady,
    );
    await repository.close();
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 15);
    expect((await db.query('entries')).single['note'], legacyEntry['note']);
    expect((await db.query('insights')).single['entry_id'], 42);
    await db.close();
  });

  testWidgets('failed v4 period migration leaves existing data intact', (
    _,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();
    var db = await openDatabase(testPath);
    await useV6InsightsSchema(db);
    await db.execute('DROP TABLE state_periods');
    await db.execute('CREATE TABLE state_periods (synthetic_value INTEGER)');
    await db.insert('state_periods', {'synthetic_value': 7});
    await db.insert('entries', legacyEntry);
    await db.setVersion(4);
    await db.close();
    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsA(isA<DatabaseException>()),
    );
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 4);
    expect((await db.query('entries')).single['note'], legacyEntry['note']);
    expect(await db.query('state_periods'), [
      {'synthetic_value': 7},
    ]);
    await db.close();
  });

  testWidgets('initial database, complete values and reopen', (tester) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    final note = '${'x' * 6000}<synthetic>';
    await repository.create(
      Entry(
        date: DateTime(2020, 1, 2),
        ratings: const {
          'mood': 0,
          'energy': 10,
          'anxiety': 5,
          'focus': 0,
          'aggression': 0,
        },
        sleepMinutes: 422,
        note: note,
      ),
    );
    await repository.create(
      Entry(
        date: DateTime(2020, 1, 2),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        sleepMinutes: 0,
      ),
    );
    await repository.create(
      Entry(
        date: DateTime(2019),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
      ),
    );
    await repository.close();
    repository = await EntryRepository.open(databasePath: testPath);
    final rows = await repository.readAll();
    expect(rows.length, 3);
    expect(rows.map((r) => r.entry.date), [
      DateTime(2020, 1, 2),
      DateTime(2020, 1, 2),
      DateTime(2019),
    ]);
    final complete = rows.singleWhere((r) => r.entry.note != null).entry;
    expect(complete.note, note);
    expect(
      [
        complete.ratings['focus'],
        complete.ratings['aggression'],
        complete.sleepMinutes,
      ],
      [0, 0, 422],
    );
    expect(
      rows.singleWhere((r) => r.entry.sleepMinutes == 0).entry.ratings['focus'],
      isNull,
    );
    expect(
      rows
          .singleWhere((r) => r.entry.date == DateTime(2019))
          .entry
          .sleepMinutes,
      isNull,
    );
    await repository.close();
  });

  testWidgets('history ordering remains stable after reopen', (tester) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();

    final db = await openDatabase(testPath);
    for (final row in [
      {'id': 1, 'date': '2020-01-02', 'created_at': 200},
      {'id': 2, 'date': '2020-01-01', 'created_at': 900},
      {'id': 3, 'date': '2020-01-02', 'created_at': 100},
      {'id': 4, 'date': '2020-01-02', 'created_at': 200},
      {'id': 5, 'date': '2020-01-03', 'created_at': 50},
    ]) {
      await db.insert('entries', {...row});
    }
    await db.close();

    repository = await EntryRepository.open(databasePath: testPath);
    expect((await repository.readAll()).map((row) => row.id), [5, 4, 1, 3, 2]);
    await repository.close();
  });

  testWidgets('history pages keep each day together', (tester) async {
    final repository = await EntryRepository.open(databasePath: testPath);
    for (var day = 1; day <= 8; day++) {
      final count = day == 8 ? 12 : 1;
      for (var i = 0; i < count; i++) {
        await repository.create(
          Entry(
            date: DateTime(2020, 1, day),
            ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
          ),
        );
      }
    }
    final first = await repository.readPage();
    expect(first, hasLength(18));
    expect(
      first.where((row) => row.entry.date == DateTime(2020, 1, 8)),
      hasLength(12),
    );
    final second = await repository.readPage(before: first.last.entry.date);
    expect(second, hasLength(1));
    expect(second.single.entry.date, DateTime(2020, 1, 1));
    expect(await repository.readPage(before: second.last.entry.date), isEmpty);
    await repository.close();
  });

  testWidgets('summary uses calendar bounds and active daily averages', (
    tester,
  ) async {
    final repository = await EntryRepository.open(databasePath: testPath);
    Future<int> add(int month, int day, int mood, {int? focus}) =>
        repository.create(
          Entry(
            date: DateTime(2024, month, day),
            ratings: {
              'mood': mood,
              'energy': mood,
              'anxiety': mood,
              'focus': ?focus,
            },
            note: 'synthetic private note',
          ),
        );

    await add(2, 27, 10);
    await add(2, 28, 2, focus: 0);
    final changed = await add(2, 28, 4);
    await add(2, 28, 6);
    final last = await add(3, 1, 8);
    await add(3, 2, 10);

    Future<HistorySummary> summary(int days) =>
        repository.readSummary(days: days, through: DateTime(2024, 3, 1, 23));
    var result = await summary(3);
    expect(result.days.map((day) => day.date), [
      DateTime(2024, 2, 28),
      DateTime(2024, 2, 29),
      DateTime(2024, 3, 1),
    ]);
    expect(result.days[0].values['mood'], 4);
    expect(result.days[0].values['focus'], 0);
    expect(result.days[0].values.containsKey('aggression'), isFalse);
    expect(result.days[1].values, isEmpty);
    expect(result.average('mood'), 6);
    expect(result.average('focus'), 0);
    expect((await summary(7)).average('mood'), 22 / 3);
    expect((await summary(30)).days.first.date, DateTime(2024, 2, 1));
    final dstWindow = await repository.readSummary(
      days: 7,
      through: DateTime(2024, 3, 12),
    );
    expect(dstWindow.days.map((day) => day.date), [
      for (var day = 6; day <= 12; day++) DateTime(2024, 3, day),
    ]);
    await expectLater(summary(4), throwsArgumentError);

    final saved = (await repository.readById(changed))!;
    await repository.update(
      saved,
      Entry(
        date: DateTime(2024, 2, 29),
        ratings: const {'mood': 10, 'energy': 0, 'anxiety': 0},
      ),
    );
    result = await summary(3);
    expect(result.days[0].values['mood'], 4);
    expect(result.days[1].values['mood'], 10);
    expect(result.average('mood'), 22 / 3);
    await repository.moveToTrash(last);
    result = await summary(3);
    expect(result.days.last.values, isEmpty);
    expect(result.average('mood'), 7);
    await repository.restoreFromTrash(last);
    expect((await summary(3)).average('mood'), 22 / 3);
    await repository.close();
  });

  testWidgets('initialization rejects an existing unversioned database', (
    tester,
  ) async {
    var db = await openDatabase(testPath);
    await db.execute('CREATE TABLE existing_data (value TEXT NOT NULL)');
    await db.insert('existing_data', {'value': 'synthetic baseline'});
    await db.close();

    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsStateError,
    );

    db = await openDatabase(testPath);
    expect(await db.getVersion(), 0);
    expect(await db.query('existing_data'), [
      {'value': 'synthetic baseline'},
    ]);
    await db.close();
  });

  testWidgets('opening an incompatible schema fails without replacing data', (
    tester,
  ) async {
    var db = await openDatabase(testPath);
    await db.execute('CREATE TABLE entries (value TEXT NOT NULL)');
    await db.insert('entries', {'value': 'synthetic baseline'});
    await db.setVersion(1);
    await db.close();

    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsStateError,
    );

    db = await openDatabase(testPath);
    expect(await db.getVersion(), 1);
    expect(await db.query('entries'), [
      {'value': 'synthetic baseline'},
    ]);
    await db.close();
  });

  testWidgets(
    'same columns with incompatible types or constraints are rejected unchanged',
    (tester) async {
      for (final definition in [
        'id TEXT PRIMARY KEY, date TEXT NOT NULL, created_at INTEGER NOT NULL, mood INTEGER NOT NULL',
        'id INTEGER PRIMARY KEY, date TEXT NOT NULL, created_at INTEGER NOT NULL, mood TEXT NOT NULL',
        'id INTEGER PRIMARY KEY, date TEXT NOT NULL, created_at INTEGER NOT NULL, mood INTEGER',
      ]) {
        await deleteDatabase(testPath);
        var db = await openDatabase(testPath);
        await db.execute(
          'CREATE TABLE entries ($definition, energy INTEGER NOT NULL, anxiety INTEGER NOT NULL, focus INTEGER, aggression INTEGER, sleep_minutes INTEGER, note TEXT)',
        );
        await db.insert('entries', {
          'id': 1,
          'date': '2020-01-01',
          'created_at': 1,
          'mood': 1,
          'energy': 2,
          'anxiety': 3,
          'note': 'baseline',
        });
        await db.setVersion(1);
        final before = await db.query('entries');
        await db.close();
        await expectLater(
          EntryRepository.open(databasePath: testPath),
          throwsStateError,
        );
        db = await openDatabase(testPath);
        expect(await db.getVersion(), 1);
        expect(await db.query('entries'), before);
        await db.close();
      }
    },
  );

  testWidgets('whitespace-collision schema is rejected unchanged', (
    tester,
  ) async {
    var db = await openDatabase(testPath);
    await db.execute('''
          CREATE TABLE entries (
            id INTEGERPRIMARYKEY,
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
    await db.insert('entries', {
      'id': 1,
      'date': '2020-01-01',
      'created_at': 1,
      'mood': 1,
      'energy': 2,
      'anxiety': 3,
      'note': 'synthetic baseline',
    });
    await db.setVersion(1);
    final rows = await db.query('entries');
    final schema = await db.query(
      'sqlite_master',
      where: 'name = ?',
      whereArgs: ['entries'],
    );
    await db.close();

    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsStateError,
    );

    db = await openDatabase(testPath);
    expect(await db.getVersion(), 1);
    expect(await db.query('entries'), rows);
    expect(
      await db.query(
        'sqlite_master',
        where: 'name = ?',
        whereArgs: ['entries'],
      ),
      schema,
    );
    await db.close();
  });

  testWidgets('file opening failure leaves existing data untouched', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('synthetic_open_');
    final sentinel = File(path.join(directory.path, 'sentinel'));
    await sentinel.writeAsString('synthetic baseline');
    try {
      await expectLater(
        EntryRepository.open(databasePath: directory.path),
        throwsA(anything),
      );
      expect(await sentinel.readAsString(), 'synthetic baseline');
      expect(await Directory(directory.path).exists(), isTrue);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  testWidgets('SQLite write failure rolls back and preserves existing data', (
    tester,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.create(
      Entry(
        date: DateTime(2019),
        ratings: const {
          'mood': 1,
          'energy': 2,
          'anxiety': 3,
          'focus': 4,
          'aggression': 5,
        },
        sleepMinutes: 420,
        note: 'baseline',
      ),
    );
    final baseline = (await repository.readAll()).single;
    await repository.close();

    final db = await openDatabase(testPath);
    await db.execute('''
      CREATE TRIGGER fail_synthetic_insert AFTER INSERT ON entries
      WHEN NEW.note = 'attempted'
      BEGIN
        UPDATE entries SET note = 'changed' WHERE id = ${baseline.id};
        SELECT RAISE(ABORT, 'synthetic write failure');
      END
    ''');
    await db.close();

    repository = await EntryRepository.open(databasePath: testPath);
    await expectLater(
      repository.create(
        Entry(
          date: DateTime(2020),
          ratings: const {'mood': 6, 'energy': 7, 'anxiety': 8},
          note: 'attempted',
        ),
      ),
      throwsA(
        isA<EntryWriteRolledBack>().having(
          (error) => error.cause.toString(),
          'cause',
          contains('synthetic write failure'),
        ),
      ),
    );
    await repository.close();
    repository = await EntryRepository.open(databasePath: testPath);
    final rows = await repository.readAll();
    expect(rows, hasLength(1));
    final saved = rows.single;
    expect(saved.id, baseline.id);
    expect(saved.createdAt, baseline.createdAt);
    expect(saved.entry.date, baseline.entry.date);
    expect(
      [
        saved.entry.ratings['mood'],
        saved.entry.ratings['energy'],
        saved.entry.ratings['anxiety'],
        saved.entry.ratings['focus'],
        saved.entry.ratings['aggression'],
        saved.entry.sleepMinutes,
        saved.entry.note,
      ],
      [1, 2, 3, 4, 5, 420, 'baseline'],
    );
    final control = await openDatabase(testPath);
    await control.execute('DROP TRIGGER fail_synthetic_insert');
    await repository.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 6, 'energy': 7, 'anxiety': 8},
        note: 'attempted',
      ),
    );
    final retried = await repository.readAll();
    expect(retried, hasLength(2));
    expect(retried.where((row) => row.entry.note == 'attempted'), hasLength(1));
    await repository.close();
  });

  testWidgets('update keeps id and creation time, moves the day, rolls back', (
    tester,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.create(
      Entry(
        date: DateTime(2020, 1, 2),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        note: 'kept',
      ),
    );
    await repository.create(
      Entry(
        date: DateTime(2020, 1, 3),
        ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
      ),
    );
    final before = await repository.readAll();
    final target = before.last;
    final updated = await repository.update(
      target,
      Entry(
        date: DateTime(2020, 1, 5),
        ratings: const {'mood': 7, 'energy': 8, 'anxiety': 9, 'focus': 0},
        sleepMinutes: 437,
        note: 'edited',
      ),
    );
    expect(updated.id, target.id);
    expect(updated.createdAt, target.createdAt);
    expect((await repository.readAll()).map((row) => row.id), [
      target.id,
      before.first.id,
    ]);
    final fresh = await repository.readById(target.id);
    expect(fresh!.entry.date, DateTime(2020, 1, 5));
    expect(fresh.entry.note, 'edited');
    expect(
      [
        fresh.entry.ratings['focus'],
        fresh.entry.ratings['aggression'],
        fresh.entry.sleepMinutes,
      ],
      [0, null, 437],
    );
    expect(fresh.createdAt, target.createdAt);

    await repository.close();
    repository = await EntryRepository.open(databasePath: testPath);
    final edited = (await repository.readById(target.id))!;
    expect(edited.entry.date, DateTime(2020, 1, 5));
    expect(edited.entry.note, 'edited');
    expect(edited.createdAt, target.createdAt);

    final control = await openDatabase(testPath);
    await control.execute('''
      CREATE TRIGGER fail_synthetic_update BEFORE UPDATE ON entries
      WHEN NEW.note = 'blocked'
      BEGIN SELECT RAISE(ABORT, 'synthetic'); END
    ''');
    await expectLater(
      repository.update(
        edited,
        Entry(
          date: DateTime(2020, 1, 6),
          ratings: const {'mood': 1, 'energy': 1, 'anxiety': 1},
          note: 'blocked',
        ),
      ),
      throwsA(isA<EntryWriteRolledBack>()),
    );
    await expectLater(
      repository.update(
        SavedEntry(
          id: 999,
          createdAt: DateTime.utc(2020),
          entry: Entry(
            date: DateTime(2020),
            ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
          ),
        ),
        Entry(
          date: DateTime(2020),
          ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
        ),
      ),
      throwsA(isA<EntryWriteRolledBack>()),
    );
    final afterFailure = await repository.readById(target.id);
    expect(afterFailure!.entry.date, DateTime(2020, 1, 5));
    expect(afterFailure.entry.note, 'edited');
    expect(await repository.readAll(), hasLength(2));
    await repository.close();
  });
  testWidgets('v1 migration preserves records and initializes trash', (
    tester,
  ) async {
    var db = await openDatabase(testPath);
    await db.execute(legacyEntriesSchema);
    await db.insert('entries', legacyEntry);
    await db.setVersion(1);
    await db.close();

    final repository = await EntryRepository.open(databasePath: testPath);
    expect((await repository.readAll()).single.id, 42);
    expect(await repository.readTrash(), isEmpty);
    await repository.close();
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 15);
    expect(await db.query('entries'), [
      {
        ...withoutFixedRatings(legacyEntry),
        'deleted_at': null,
        'state_label': null,
        'historical_created_at': null,
        'stable_id': isA<String>(),
        'event_minute_of_day': null,
        'historical_event_period': null,
      },
    ]);
    expect(await db.query('entry_tombstones'), isEmpty);
    await db.close();
  });

  testWidgets('failed v1 migration rolls back schema, data and version', (
    tester,
  ) async {
    var db = await openDatabase(testPath);
    await db.execute(legacyEntriesSchema);
    await db.insert('entries', legacyEntry);
    await db.execute(
      'CREATE VIEW entry_tombstones AS SELECT 7 AS synthetic_value',
    );
    await db.setVersion(1);
    await db.close();

    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsA(isA<DatabaseException>()),
    );

    db = await openDatabase(testPath);
    expect(await db.getVersion(), 1);
    expect(await db.query('entries'), [legacyEntry]);
    expect(
      await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entries'",
      ),
      [
        {'sql': legacyEntriesSchema.trim()},
      ],
    );
    expect(await db.query('entry_tombstones'), [
      {'synthetic_value': 7},
    ]);
    await db.close();
  });

  testWidgets('trash restores complete records and filters both page stages', (
    tester,
  ) async {
    var now = DateTime.utc(2024);
    final repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    for (var day = 1; day <= 8; day++) {
      await repository.create(
        Entry(
          date: DateTime(2020, 1, day),
          ratings: const {
            'mood': 1,
            'energy': 2,
            'anxiety': 3,
            'focus': 4,
            'aggression': 5,
          },
          sleepMinutes: 432,
          note: 'day $day',
        ),
      );
    }
    final original = (await repository.readAll()).first;
    await repository.moveToTrash(original.id);
    expect(await repository.readById(original.id), isNull);
    expect(await repository.readPage(), hasLength(7));
    expect(
      (await repository.readPage()).first.entry.date,
      DateTime(2020, 1, 7),
    );
    await expectLater(
      repository.update(original, original.entry),
      throwsA(isA<EntryWriteRolledBack>()),
    );
    now = now.add(const Duration(hours: 720) - const Duration(microseconds: 1));
    expect((await repository.readTrash()).single.id, original.id);
    await repository.restoreFromTrash(original.id);
    await expectLater(
      repository.restoreFromTrash(original.id),
      throwsStateError,
    );
    final restored = (await repository.readAll()).first;
    expect(restored.id, original.id);
    expect(restored.createdAt, original.createdAt);
    expect(restored.entry.date, original.entry.date);
    expect(
      [
        restored.entry.ratings['mood'],
        restored.entry.ratings['energy'],
        restored.entry.ratings['anxiety'],
        restored.entry.ratings['focus'],
        restored.entry.ratings['aggression'],
        restored.entry.sleepMinutes,
        restored.entry.note,
      ],
      [1, 2, 3, 4, 5, 432, 'day 8'],
    );
    expect(await repository.readTrash(), isEmpty);
    await repository.close();
  });

  testWidgets('deadline purge keeps only marker and never reuses id', (
    tester,
  ) async {
    var now = DateTime.utc(2024);
    var repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    final keep = await repository.create(
      Entry(
        date: DateTime(2019),
        ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
      ),
    );
    final id = await repository.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        note: 'private',
      ),
    );
    await repository.moveToTrash(id);
    await repository.close();
    var db = await openDatabase(testPath);
    await db.execute('CREATE TABLE archive (entry_id INTEGER, content TEXT)');
    await db.insert('archive', {'entry_id': id, 'content': 'independent'});
    await db.close();
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    now = now.add(const Duration(hours: 720) - const Duration(microseconds: 1));
    await repository.purgeExpiredTrash();
    expect((await repository.readTrash()).single.id, id);
    now = now.add(const Duration(microseconds: 1));
    expect(await repository.readTrash(), isEmpty);
    await expectLater(repository.restoreFromTrash(id), throwsStateError);
    await repository.purgeExpiredTrash();
    expect((await repository.readAll()).single.id, keep);
    await repository.close();
    db = await openDatabase(testPath);
    expect(await db.query('entry_tombstones'), [
      {'id': id, 'stable_id': isA<String>()},
    ]);
    expect(await db.query('archive'), [
      {'entry_id': id, 'content': 'independent'},
    ]);
    expect(
      await db.query('entries', where: 'id = ?', whereArgs: [id]),
      isEmpty,
    );
    await db.close();
    now = DateTime.utc(2023);
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    expect(await repository.readTrash(), isEmpty);
    final next = await repository.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
      ),
    );
    expect(next, greaterThan(id));
    await repository.close();
  });

  testWidgets('failed purge and trash mutation preserve durable state', (
    tester,
  ) async {
    var now = DateTime.utc(2024);
    var repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    final id = await repository.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        note: 'retained',
      ),
    );
    await repository.close();
    var db = await openDatabase(testPath);
    await db.execute('''
      CREATE TRIGGER fail_marker BEFORE INSERT ON entry_tombstones
      BEGIN SELECT RAISE(ABORT, 'synthetic marker failure'); END
    ''');
    await db.close();
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    await expectLater(repository.moveToTrash(id), throwsA(anything));
    expect((await repository.readById(id))!.entry.note, 'retained');
    await repository.close();
    db = await openDatabase(testPath);
    expect(await db.query('entry_tombstones'), isEmpty);
    await db.execute('DROP TRIGGER fail_marker');
    await db.close();
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    await repository.moveToTrash(id);
    await repository.close();
    db = await openDatabase(testPath);
    await db.execute('''
      CREATE TRIGGER fail_purge BEFORE DELETE ON entries
      BEGIN SELECT RAISE(ABORT, 'synthetic purge failure'); END
    ''');
    await db.close();
    now = now.add(const Duration(hours: 720));
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    await expectLater(repository.purgeExpiredTrash(), throwsA(anything));
    await repository.close();
    db = await openDatabase(testPath);
    expect((await db.query('entries')).single['note'], 'retained');
    expect(await db.query('entry_tombstones'), [
      {'id': id, 'stable_id': isA<String>()},
    ]);
    await db.close();
  });

  testWidgets('v13 migration seeds the pinned summary row and is idempotent', (
    _,
  ) async {
    final repository = await EntryRepository.open(databasePath: testPath);
    final custom = await repository.scaleCatalog.create(
      const DiaryScaleDraft(
        name: 'Synthetic v13 scale',
        isRequired: false,
        color: 0xff4b7657,
        marker: ScaleMarker.triangle,
        contribution: ScaleContribution.direct,
      ),
    );
    final id = await repository.create(
      Entry(
        date: DateTime(2020),
        ratings: {'mood': 4, 'energy': 5, 'anxiety': 6, custom: 7},
      ),
    );
    await repository.scaleCatalog.setSeriesVisible(summaryScaleId, false);
    await repository.close();

    var db = await openDatabase(testPath);
    await restoreV13ScaleCatalog(db);
    await db.close();

    final migrated = await EntryRepository.open(databasePath: testPath);
    final scales = await migrated.scaleCatalog.readAll();
    expect(scales.first.id, summaryScaleId);
    final summary = scales.singleWhere((scale) => scale.id == summaryScaleId);
    expect(summary.name, isNull);
    expect(summary.isRequired, isFalse);
    expect(summary.color, 0xff315c39);
    expect(summary.marker, ScaleMarker.circle);
    expect(summary.contribution, ScaleContribution.none);
    expect(summary.isEnabled, isTrue);
    expect(summary.position, -1);
    expect((await migrated.readById(id))!.entry.ratings, {
      'mood': 4,
      'energy': 5,
      'anxiety': 6,
      custom: 7,
    });
    expect(await migrated.scaleCatalog.readHiddenSeries(), {summaryScaleId});
    await migrated.close();

    // Повторное открытие не дублирует закреплённую строку и не меняет версию.
    final again = await EntryRepository.open(databasePath: testPath);
    expect(
      (await again.scaleCatalog.readAll()).where(
        (scale) => scale.id == summaryScaleId,
      ),
      hasLength(1),
    );
    await again.close();
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 15);
    expect(await db.query('diary_scales', orderBy: 'position'), [
      ...DiaryScaleSchema.starterRows,
      {
        'id': custom,
        'name': 'Synthetic v13 scale',
        'is_required': 0,
        'color': 0xff4b7657,
        'marker': 'triangle',
        'contribution': 'direct',
        'is_enabled': 1,
        'position': 5,
      },
    ]);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await db.close();
  });

  testWidgets('failed v13 summary migration rolls back catalog and version', (
    _,
  ) async {
    final repository = await EntryRepository.open(databasePath: testPath);
    final id = await repository.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 4, 'energy': 5, 'anxiety': 6},
      ),
    );
    await repository.close();

    var db = await openDatabase(testPath);
    await restoreV13ScaleCatalog(db);
    // RENAME миграции уводит триггеры за переименованной таблицей, поэтому
    // сбой воспроизводим занятым именем: RENAME падает до правок каталога.
    await db.execute('CREATE TABLE diary_scales_v13 (id INTEGER PRIMARY KEY)');
    final before = (
      scales: await db.query('diary_scales', orderBy: 'position'),
      ratings: await db.query('entry_ratings'),
    );
    await db.close();

    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsA(isA<DatabaseException>()),
    );

    db = await openDatabase(testPath);
    expect(await db.getVersion(), 13);
    expect(await db.query('diary_scales', orderBy: 'position'), before.scales);
    expect(await db.query('entry_ratings'), before.ratings);
    expect((await db.query('entries')).single['id'], id);
    await db.execute('DROP TABLE diary_scales_v13');

    final migrated = await EntryRepository.open(databasePath: testPath);
    expect((await migrated.scaleCatalog.readAll()).first.id, summaryScaleId);
    await migrated.close();
  });

  testWidgets('the summary row accepts only appearance edits', (_) async {
    final repository = await EntryRepository.open(databasePath: testPath);
    final catalog = repository.scaleCatalog;
    Matcher summaryError() => isA<DiaryScaleCatalogException>().having(
      (error) => error.code,
      'code',
      'summary',
    );
    await expectLater(
      catalog.setEnabled(summaryScaleId, false),
      throwsA(summaryError()),
    );
    await expectLater(
      catalog.update(
        summaryScaleId,
        const DiaryScaleDraft(
          name: 'Synthetic rename',
          isRequired: false,
          color: 0xff123456,
          marker: ScaleMarker.diamond,
          contribution: ScaleContribution.none,
        ),
      ),
      throwsA(summaryError()),
    );
    await expectLater(
      catalog.update(
        summaryScaleId,
        const DiaryScaleDraft(
          name: null,
          isRequired: true,
          color: 0xff123456,
          marker: ScaleMarker.diamond,
          contribution: ScaleContribution.none,
        ),
      ),
      throwsA(summaryError()),
    );
    await expectLater(
      catalog.update(
        summaryScaleId,
        const DiaryScaleDraft(
          name: null,
          isRequired: false,
          color: 0xff123456,
          marker: ScaleMarker.diamond,
          contribution: ScaleContribution.direct,
        ),
      ),
      throwsA(summaryError()),
    );
    await catalog.update(
      summaryScaleId,
      const DiaryScaleDraft(
        name: null,
        isRequired: false,
        color: 0xff123456,
        marker: ScaleMarker.diamond,
        contribution: ScaleContribution.none,
      ),
    );
    final summary = (await catalog.readAll()).singleWhere(
      (scale) => scale.id == summaryScaleId,
    );
    expect(summary.name, isNull);
    expect(summary.isRequired, isFalse);
    expect(summary.color, 0xff123456);
    expect(summary.marker, ScaleMarker.diamond);
    expect(summary.contribution, ScaleContribution.none);
    expect(summary.isEnabled, isTrue);
    expect(summary.position, -1);

    // Производный ряд не принимает оценок записей.
    await expectLater(
      repository.create(
        Entry(
          date: DateTime(2020),
          ratings: {'mood': 3, 'energy': 3, 'anxiety': 3, summaryScaleId: 5},
        ),
      ),
      throwsArgumentError,
    );
    await repository.close();
  });
}
