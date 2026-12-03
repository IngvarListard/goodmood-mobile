import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'historical_entry_fixture.dart';

const v1Schema = '''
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

const draft = InsightDraft(
  context: 'Synthetic context',
  category: InsightCategory.coping,
  advice: ['First', 'Second', 'Third'],
  identity: 'Synthetic identity',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String databasePath;
  setUp(() async {
    databasePath = path.join(await getDatabasesPath(), 'synthetic_insights.db');
    await deleteDatabase(databasePath);
  });
  tearDown(() async => deleteDatabase(databasePath));

  testWidgets('empty database preserves edits and trash across reopen', (
    _,
  ) async {
    var now = DateTime.utc(2024);
    var repo = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
    expect(await repo.readInsights(), isEmpty);
    final created = await repo.createInsight(draft);
    for (final category in InsightCategory.values) {
      final item = await repo.createInsight(
        InsightDraft(
          context: category.name,
          category: category,
          advice: const ['Synthetic'],
        ),
      );
      expect(item.draft.category, category);
      await repo.trashInsight(item.id);
    }
    now = now.add(const Duration(seconds: 1));
    final edited = await repo.updateInsight(
      created.id,
      const InsightDraft(
        context: 'Synthetic context',
        category: InsightCategory.coping,
        advice: ['First', 'Changed', 'Third'],
        identity: 'Synthetic identity',
      ),
    );
    expect(edited.createdAt, created.createdAt);
    expect(edited.updatedAt.isAfter(created.updatedAt), isTrue);
    expect(edited.draft.advice, ['First', 'Changed', 'Third']);
    await repo.trashInsight(created.id);
    await repo.close();
    now = now.add(const Duration(days: 1000));
    repo = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
    expect(await repo.readInsights(), isEmpty);
    expect(
      (await repo.readInsights(trashed: true))
          .firstWhere((item) => item.id == created.id)
          .draft
          .advice,
      edited.draft.advice,
    );
    await repo.purgeExpiredTrash();
    await repo.restoreInsight(created.id);
    expect(
      (await repo.readInsights()).single.draft.identity,
      'Synthetic identity',
    );
    expect(
      (await repo.readInsights(trashed: true)).map((item) => item.id),
      isNot(contains(created.id)),
    );
    await repo.close();
  });

  testWidgets('actual v2 migration retains entries and tombstones', (_) async {
    var db = await openDatabase(databasePath);
    await db.execute(v1Schema);
    await db.execute('ALTER TABLE entries ADD COLUMN deleted_at INTEGER');
    await db.execute('CREATE TABLE entry_tombstones (id INTEGER PRIMARY KEY)');
    final row = {
      'id': 42,
      'date': '2020-01-02',
      'created_at': 123456,
      'mood': 1,
      'energy': 2,
      'anxiety': 3,
      'note': 'synthetic',
      'deleted_at': null,
    };
    await db.insert('entries', row);
    await db.insert('entry_tombstones', {'id': 17});
    await db.setVersion(2);
    await db.close();
    final repo = await EntryRepository.open(databasePath: databasePath);
    expect((await repo.readById(42))!.entry.note, 'synthetic');
    expect(await repo.readInsights(), isEmpty);
    await repo.createInsight(draft);
    await repo.close();
    db = await openDatabase(databasePath);
    expect(await db.getVersion(), 15);
    expect((await db.query('entries')).single, {
      ...withoutFixedRatings(row),
      'sleep_minutes': null,
      'state_label': null,
      'historical_created_at': null,
      'stable_id': isA<String>(),
      'event_minute_of_day': null,
      'historical_event_period': null,
    });
    expect(await db.query('entry_tombstones'), [
      {'id': 17, 'stable_id': isA<String>()},
    ]);
    await db.close();
  });

  testWidgets(
    'v3 migration preserves synthetic records and labels round trip',
    (_) async {
      var db = await openDatabase(databasePath);
      await db.execute(v1Schema);
      await db.execute('ALTER TABLE entries ADD COLUMN deleted_at INTEGER');
      await db.execute(
        'CREATE TABLE entry_tombstones (id INTEGER PRIMARY KEY)',
      );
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
      await db.insert('entries', {
        'id': 42,
        'date': '2020-01-02',
        'created_at': 1,
        'mood': 1,
        'energy': 2,
        'anxiety': 3,
        'note': 'synthetic',
      });
      await db.insert('insights', {
        'id': 7,
        'context': 'synthetic',
        'category': 'coping',
        'advice': '["one","two"]',
        'identity': 'identity',
        'entry_id': 42,
        'created_at': 1,
        'updated_at': 2,
      });
      await db.setVersion(3);
      await db.close();
      final repo = await EntryRepository.open(databasePath: databasePath);
      final original = (await repo.readById(42))!;
      expect(original.entry.stateLabel, isNull);
      expect((await repo.readInsights()).single.draft.advice, ['one', 'two']);
      expect((await repo.readInsights()).single.draft.stateLabel, isNull);
      final updated = await repo.update(
        original,
        Entry(
          date: original.entry.date,
          ratings: const {'mood': 4, 'energy': 2, 'anxiety': 3},
          note: original.entry.note,
          stateLabel: StateLabel.steady,
        ),
      );
      await repo.updateInsight(
        7,
        const InsightDraft(
          context: 'synthetic',
          category: InsightCategory.coping,
          advice: ['one', 'two'],
          identity: 'identity',
          entryId: 42,
          stateLabel: StateLabel.steady,
        ),
      );
      expect((await repo.readById(42))!.entry.stateLabel, StateLabel.steady);
      expect(
        (await repo.readInsights()).single.draft.stateLabel,
        StateLabel.steady,
      );
      final day = DateTime(2020, 1, 2);
      expect((await repo.readMatchingInsight(day))!.id, 7);
      final newer = await repo.createInsight(
        const InsightDraft(
          context: 'new synthetic',
          category: InsightCategory.general,
          advice: ['advice'],
          stateLabel: StateLabel.steady,
        ),
      );
      expect((await repo.readMatchingInsight(day))!.id, newer.id);
      await repo.trashInsight(newer.id);
      expect((await repo.readMatchingInsight(day))!.id, 7);
      await repo.restoreInsight(newer.id);
      expect((await repo.readMatchingInsight(day))!.id, newer.id);
      final unlabelled = await repo.create(
        Entry(date: day, ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3}),
      );
      expect(await repo.readMatchingInsight(day), isNull);
      await repo.moveToTrash(unlabelled);
      expect((await repo.readMatchingInsight(day))!.id, newer.id);
      await repo.update(
        updated,
        Entry(
          date: original.entry.date,
          ratings: const {'mood': 4, 'energy': 2, 'anxiety': 3},
          note: original.entry.note,
        ),
      );
      expect((await repo.readById(42))!.entry.stateLabel, isNull);
      await repo.close();
      db = await openDatabase(databasePath);
      expect(await db.getVersion(), 15);
      expect(
        (await db.query(
          'insights',
          where: 'id = ?',
          whereArgs: [7],
        )).single['identity'],
        'identity',
      );
      await db.close();
    },
  );

  testWidgets(
    'v6 migration preserves active and trashed insights and period data',
    (_) async {
      var repo = await EntryRepository.open(databasePath: databasePath);
      await repo.close();
      var db = await openDatabase(databasePath);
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
      final active = {
        'id': 7,
        'context': 'synthetic active',
        'category': 'coping',
        'advice': '["one","two"]',
        'identity': 'self',
        'entry_id': 42,
        'created_at': 11,
        'updated_at': 12,
        'deleted_at': null,
        'state_label': 'steady',
      };
      final trashed = {
        ...active,
        'id': 8,
        'context': 'synthetic trash',
        'deleted_at': 13,
      };
      await db.insert('entries', {
        'id': 42,
        'date': '2020-01-02',
        'created_at': 1,
        'mood': 1,
        'energy': 2,
        'anxiety': 3,
        'state_label': 'steady',
      });
      await db.insert('insights', active);
      await db.insert('insights', trashed);
      await db.insert('state_periods', {
        'id': 3,
        'start_date': '2020-01-01',
        'end_date': null,
        'state_label': 'low',
      });
      await db.execute('DROP TABLE preferences');
      await db.execute('DROP TABLE reminder_settings');
      await db.setVersion(6);
      await db.close();

      repo = await EntryRepository.open(databasePath: databasePath);
      final saved = (await repo.readInsights()).single;
      expect(saved.id, 7);
      expect(saved.draft.advice, ['one', 'two']);
      expect(saved.draft.entryId, 42);
      expect(saved.draft.stateLabel, StateLabel.steady);
      expect(saved.draft.periodLabel, isNull);
      expect(
        (await repo.readInsights(trashed: true)).single.draft.periodLabel,
        isNull,
      );
      expect((await repo.readCurrentPeriod())!.label, StateLabel.low);
      await repo.close();
      db = await openDatabase(databasePath);
      expect(await db.getVersion(), 15);
      expect(await db.query('insights', orderBy: 'id'), [
        {...active, 'period_label': null},
        {...trashed, 'period_label': null},
      ]);
      await db.close();
    },
  );

  testWidgets(
    'v6 invalid period index rejects migration without changing data',
    (_) async {
      var repo = await EntryRepository.open(databasePath: databasePath);
      await repo.close();
      var db = await openDatabase(databasePath);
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
      await db.insert('insights', {
        'id': 1,
        'context': 'synthetic',
        'category': 'general',
        'advice': '["one"]',
        'created_at': 1,
        'updated_at': 2,
      });
      await db.execute('DROP INDEX state_periods_one_open');
      await db.setVersion(6);
      await db.close();
      await expectLater(
        EntryRepository.open(databasePath: databasePath),
        throwsStateError,
      );
      db = await openDatabase(databasePath);
      expect(await db.getVersion(), 6);
      expect((await db.query('insights')).single['context'], 'synthetic');
      expect(
        (await db.rawQuery('PRAGMA table_info(insights)'))
            .map((row) => row['name']),
        isNot(contains('period_label')),
      );
      await db.close();
    },
  );

  testWidgets(
    'matching uses period and latest active manual entry label by priority',
    (_) async {
      final day = DateTime(2020, 1, 2);
      var now = DateTime(2024);
      final repo = await EntryRepository.open(
        databasePath: databasePath,
        now: () => now,
      );
      Future<SavedInsight> add(
        String context, {
        StateLabel? entry,
        StateLabel? period,
      }) => repo.createInsight(
        InsightDraft(
          context: context,
          category: InsightCategory.general,
          advice: const ['synthetic'],
          stateLabel: entry,
          periodLabel: period,
        ),
      );
      final entryOnly = await add('entry only', entry: StateLabel.anxiety);
      final periodOnly = await add('period only', period: StateLabel.low);
      final both = await add(
        'both',
        entry: StateLabel.anxiety,
        period: StateLabel.low,
      );
      await add(
        'wrong entry',
        entry: StateLabel.steady,
        period: StateLabel.low,
      );
      await add(
        'wrong period',
        entry: StateLabel.anxiety,
        period: StateLabel.uplift,
      );
      await add('no labels');
      now = now.add(const Duration(seconds: 1));
      await repo.updateInsight(
        periodOnly.id,
        const InsightDraft(
          context: 'period only',
          category: InsightCategory.general,
          advice: ['synthetic'],
          periodLabel: StateLabel.low,
        ),
      );
      expect(await repo.readMatchingInsight(day), isNull);
      final entryId = await repo.create(
        Entry(
          date: day,
          ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
          stateLabel: StateLabel.anxiety,
        ),
      );
      expect((await repo.readMatchingInsight(day))!.id, entryOnly.id);
      await repo.startPeriod(day, StateLabel.low);
      expect(await repo.readMatchingInsight(DateTime(2020, 1, 1)), isNull);
      expect((await repo.readMatchingInsight(day))!.id, both.id);
      final tied = await add(
        'both tie',
        entry: StateLabel.anxiety,
        period: StateLabel.low,
      );
      final laterId = await add(
        'both same timestamp',
        entry: StateLabel.anxiety,
        period: StateLabel.low,
      );
      expect((await repo.readMatchingInsight(day))!.id, laterId.id);
      await repo.trashInsight(laterId.id);
      expect((await repo.readMatchingInsight(day))!.id, tied.id);
      await repo.trashInsight(tied.id);
      expect((await repo.readMatchingInsight(day))!.id, both.id);
      await repo.trashInsight(both.id);
      expect((await repo.readMatchingInsight(day))!.id, periodOnly.id);
      final unlabeled = await repo.create(
        Entry(date: day, ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3}),
      );
      await repo.restoreInsight(both.id);
      expect((await repo.readMatchingInsight(day))!.id, periodOnly.id);
      await repo.moveToTrash(unlabeled);
      expect((await repo.readMatchingInsight(day))!.id, both.id);
      await repo.moveToTrash(entryId);
      expect((await repo.readMatchingInsight(day))!.id, periodOnly.id);
      final current = (await repo.readCurrentPeriod())!;
      await repo.finishPeriod(current.id, day);
      expect(await repo.readMatchingInsight(day), isNull);
      await repo.restoreFromTrash(entryId);
      expect((await repo.readMatchingInsight(day))!.id, entryOnly.id);
      await repo.close();
    },
  );

  testWidgets('period labels survive edit trash restore and reopen', (_) async {
    var repo = await EntryRepository.open(databasePath: databasePath);
    final created = await repo.createInsight(
      const InsightDraft(
        context: 'synthetic',
        category: InsightCategory.coping,
        advice: ['one', 'two'],
        stateLabel: StateLabel.anxiety,
        periodLabel: StateLabel.low,
      ),
    );
    expect(created.draft.periodLabel, StateLabel.low);
    await repo.trashInsight(created.id);
    await repo.close();
    repo = await EntryRepository.open(databasePath: databasePath);
    expect(
      (await repo.readInsights(trashed: true)).single.draft.periodLabel,
      StateLabel.low,
    );
    await repo.restoreInsight(created.id);
    final updated = await repo.updateInsight(
      created.id,
      const InsightDraft(
        context: 'synthetic',
        category: InsightCategory.coping,
        advice: ['one', 'two'],
        stateLabel: StateLabel.anxiety,
      ),
    );
    expect(updated.draft.periodLabel, isNull);
    await repo.close();
    repo = await EntryRepository.open(databasePath: databasePath);
    expect((await repo.readInsights()).single.draft.periodLabel, isNull);
    expect(
      (await repo.readInsights()).single.draft.stateLabel,
      StateLabel.anxiety,
    );
    await repo.close();
  });

  testWidgets('v2 migration failure rolls back schema and rows', (_) async {
    var db = await openDatabase(databasePath);
    await db.execute(v1Schema);
    await db.execute('ALTER TABLE entries ADD COLUMN deleted_at INTEGER');
    await db.execute('CREATE TABLE entry_tombstones (id INTEGER PRIMARY KEY)');
    await db.insert('entries', {
      'id': 1,
      'date': '2020-01-01',
      'created_at': 1,
      'mood': 1,
      'energy': 1,
      'anxiety': 1,
    });
    await db.execute('CREATE VIEW insights AS SELECT 1 AS value');
    await db.setVersion(2);
    await db.close();
    await expectLater(
      EntryRepository.open(databasePath: databasePath),
      throwsA(isA<DatabaseException>()),
    );
    db = await openDatabase(databasePath);
    expect(await db.getVersion(), 2);
    expect((await db.query('entries')).single['id'], 1);
    expect(await db.query('insights'), [
      {'value': 1},
    ]);
    await db.close();
  });

  testWidgets('links survive trash and purge and reject new dangling links', (
    _,
  ) async {
    var now = DateTime.utc(2024);
    final repo = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
    final entryId = await repo.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
      ),
    );
    final secondEntryId = await repo.create(
      Entry(
        date: DateTime(2020),
        ratings: const {'mood': 2, 'energy': 3, 'anxiety': 4},
      ),
    );
    final linked = await repo.createInsight(
      InsightDraft(
        context: 'Linked',
        category: InsightCategory.general,
        advice: const ['Advice'],
        entryId: entryId,
      ),
    );
    final unlinked = await repo.createInsight(draft);
    expect(unlinked.draft.entryId, isNull);
    await repo.moveToTrash(entryId);
    expect(await repo.readById(entryId), isNull);
    await expectLater(
      repo.updateInsight(
        unlinked.id,
        InsightDraft(
          context: 'Linked',
          category: InsightCategory.general,
          advice: const ['Advice'],
          entryId: entryId,
        ),
      ),
      throwsStateError,
    );
    final changedLink = await repo.updateInsight(
      unlinked.id,
      InsightDraft(
        context: 'Linked',
        category: InsightCategory.general,
        advice: const ['Advice'],
        entryId: secondEntryId,
      ),
    );
    expect(changedLink.draft.entryId, secondEntryId);
    await repo.restoreFromTrash(entryId);
    expect(await repo.readById(entryId), isNotNull);
    await repo.moveToTrash(entryId);
    now = now.add(const Duration(days: 31));
    await repo.purgeExpiredTrash();
    final edited = await repo.updateInsight(
      linked.id,
      InsightDraft(
        context: 'Edited',
        category: InsightCategory.general,
        advice: const ['Advice'],
        entryId: entryId,
      ),
    );
    expect(edited.draft.entryId, entryId);
    expect(await repo.readById(entryId), isNull);
    await expectLater(
      repo.createInsight(
        InsightDraft(
          context: 'New',
          category: InsightCategory.general,
          advice: const ['Advice'],
          entryId: entryId,
        ),
      ),
      throwsStateError,
    );
    await repo.trashInsight(linked.id);
    await repo.restoreInsight(linked.id);
    expect(
      (await repo.readInsights())
          .firstWhere((item) => item.id == linked.id)
          .draft
          .entryId,
      entryId,
    );
    await repo.close();
  });

  testWidgets('invalid drafts and failed SQL leave existing data unchanged', (
    _,
  ) async {
    final repo = await EntryRepository.open(databasePath: databasePath);
    final saved = await repo.createInsight(draft);
    for (final invalid in [
      const InsightDraft(
        context: ' ',
        category: InsightCategory.general,
        advice: ['ok'],
      ),
      const InsightDraft(
        context: 'ok',
        category: InsightCategory.general,
        advice: [],
      ),
      const InsightDraft(
        context: 'ok',
        category: InsightCategory.general,
        advice: ['ok', ' '],
      ),
    ]) {
      await expectLater(repo.createInsight(invalid), throwsArgumentError);
      await expectLater(
        repo.updateInsight(saved.id, invalid),
        throwsArgumentError,
      );
    }
    await expectLater(repo.updateInsight(999, draft), throwsStateError);
    expect((await repo.readInsights()).single.draft.advice, draft.advice);
    await repo.close();
    var db = await openDatabase(databasePath);
    await db.execute(
      "CREATE TRIGGER reject_insight_update AFTER UPDATE ON insights BEGIN SELECT RAISE(ABORT, 'synthetic failure'); END",
    );
    await db.close();
    final reopened = await EntryRepository.open(databasePath: databasePath);
    await expectLater(
      reopened.updateInsight(
        saved.id,
        const InsightDraft(
          context: 'Changed',
          category: InsightCategory.identity,
          advice: ['Changed'],
        ),
      ),
      throwsA(isA<DatabaseException>()),
    );
    expect((await reopened.readInsights()).single.draft.context, draft.context);
    expect((await reopened.readInsights()).single.draft.advice, draft.advice);
    await reopened.close();
  });
}
