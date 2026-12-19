import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/insights/insight_schema.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String databasePath;
  setUp(() async {
    databasePath = path.join(
      await getDatabasesPath(),
      'synthetic_insights_v16.db',
    );
    await deleteDatabase(databasePath);
  });
  tearDown(() async => deleteDatabase(databasePath));

  testWidgets('empty database preserves text, conditions, helped and trash', (
    _,
  ) async {
    var now = DateTime.utc(2024, 4, 1, 9);
    var repo = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
    expect(await repo.readInsights(), isEmpty);
    final created = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic first line\nSynthetic second line',
        conditions: [
          InsightCondition('mood', 0, 3),
          InsightCondition('anxiety', 7, 10),
        ],
      ),
    );
    expect(created.text, 'Synthetic first line\nSynthetic second line');
    expect(created.conditions, const [
      InsightCondition('mood', 0, 3),
      InsightCondition('anxiety', 7, 10),
    ]);
    expect(created.createdAt, now);
    expect(created.trashedAt, isNull);

    now = now.add(const Duration(seconds: 5));
    final event = await repo.addHelpedEvent(created.id);
    expect(event.at, now);
    final beforeUpdate = now;
    now = now.add(const Duration(seconds: 5));
    final edited = await repo.updateInsight(
      created.id,
      const InsightDraft(
        text: 'Synthetic edited',
        conditions: [InsightCondition('energy', 4, 6)],
      ),
    );
    expect(edited.createdAt, beforeUpdate.subtract(const Duration(seconds: 5)));
    expect(edited.updatedAt, now);
    expect(edited.helpedEvents.single.id, event.id);
    expect(edited.helpedEvents.single.at, beforeUpdate);

    await repo.trashInsight(created.id);
    expect(await repo.readInsights(), isEmpty);
    expect((await repo.readInsights(trashed: true)).single.id, created.id);
    await repo.close();

    repo = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
    final trashed = (await repo.readInsights(trashed: true)).single;
    expect(trashed.text, 'Synthetic edited');
    expect(trashed.trashedAt, isNotNull);
    expect(trashed.conditions, const [InsightCondition('energy', 4, 6)]);
    expect(trashed.helpedEvents.single.id, event.id);
    await repo.restoreInsight(created.id);
    expect((await repo.readInsights()).single.id, created.id);
    await repo.close();
  });

  testWidgets('v2 migration retains entries and tombstones at v16', (_) async {
    var db = await openDatabase(databasePath);
    await db.execute(v1Schema);
    await db.execute('ALTER TABLE entries ADD COLUMN deleted_at INTEGER');
    await db.execute('CREATE TABLE entry_tombstones (id INTEGER PRIMARY KEY)');
    await db.insert('entries', {
      'id': 42,
      'date': '2020-01-02',
      'created_at': 123456,
      'mood': 1,
      'energy': 2,
      'anxiety': 3,
      'note': 'synthetic',
      'deleted_at': null,
    });
    await db.insert('entry_tombstones', {'id': 17});
    await db.setVersion(2);
    await db.close();
    final repo = await EntryRepository.open(databasePath: databasePath);
    expect((await repo.readById(42))!.entry.note, 'synthetic');
    expect(await repo.readInsights(), isEmpty);
    await repo.close();
    db = await openDatabase(databasePath);
    expect(await db.getVersion(), 16);
    for (final table in InsightSchema.tableNames) {
      expect(
        await db.query(
          'sqlite_master',
          where: 'type = ? AND name = ?',
          whereArgs: ['table', table],
        ),
        hasLength(1),
      );
    }
    await db.close();
  });

  testWidgets('v15 migration preserves legacy insight fields and hides', (
    _,
  ) async {
    var repo = await EntryRepository.open(databasePath: databasePath);
    final entryId = await repo.create(
      Entry(
        date: DateTime(2024, 4, 1),
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      ),
    );
    await repo.hide(DateTime(2024, 4, 1));
    await repo.close();

    var db = await openDatabase(databasePath, singleInstance: false);
    for (final object in InsightSchema.schemaObjects.reversed) {
      await db.execute('DROP ${object.type} ${object.name}');
    }
    await db.execute('DROP TABLE insights');
    await db.execute(InsightSchema.v15InsightsTable);
    await db.insert('insights', {
      'id': 7,
      'context': 'Synthetic legacy context',
      'category': 'coping',
      'advice': '["First advice","Second advice","Third advice"]',
      'identity': 'Synthetic identity',
      'entry_id': entryId,
      'created_at': 1,
      'updated_at': 2,
      'deleted_at': null,
      'state_label': 'steady',
      'period_label': 'low',
    });
    await db.setVersion(15);
    await db.close();

    repo = await EntryRepository.open(databasePath: databasePath);
    final legacy = (await repo.readInsights()).single;
    expect(legacy.id, 7);
    expect(legacy.text, isNull);
    expect(legacy.conditions, isEmpty);
    expect(legacy.context, 'Synthetic legacy context');
    expect(legacy.category, InsightCategory.coping);
    expect(legacy.advice, ['First advice', 'Second advice', 'Third advice']);
    expect(legacy.identity, 'Synthetic identity');
    expect(legacy.stateLabel, StateLabel.steady);
    expect(legacy.periodLabel, StateLabel.low);
    expect(legacy.entryId, entryId);
    expect(legacy.createdAt, DateTime.fromMicrosecondsSinceEpoch(1, isUtc: true));
    expect(await repo.isHidden(DateTime(2024, 4, 1)), isTrue);
    expect(await repo.readInsights(trashed: true), isEmpty);

    final conditionsOnly = await repo.updateInsightConditions(7, const [
      InsightCondition('mood', 5, 7),
    ]);
    expect(conditionsOnly.text, isNull);
    expect(conditionsOnly.context, 'Synthetic legacy context');
    expect(conditionsOnly.advice, [
      'First advice',
      'Second advice',
      'Third advice',
    ]);
    expect(conditionsOnly.entryId, entryId);
    expect(conditionsOnly.conditions, const [InsightCondition('mood', 5, 7)]);
    expect(
      (await repo.readInsightById(7))!.stateLabel,
      StateLabel.steady,
    );
    expect(
      (await repo.readInsightById(7))!.periodLabel,
      StateLabel.low,
    );
    await repo.close();

    db = await openDatabase(databasePath, singleInstance: false);
    expect(await db.getVersion(), 16);
    expect(
      (await db.query('insights')).single['text'],
      isNull,
    );
    expect(
      (await db.query('dismissals')).single['day'],
      '2024-04-01',
    );
    await db.close();
  });

  testWidgets('invalid v15 schema is rejected without changing data', (
    _,
  ) async {
    var db = await openDatabase(databasePath);
    await db.execute('CREATE TABLE entries (id INTEGER PRIMARY KEY)');
    await db.execute('CREATE TABLE insights (id INTEGER PRIMARY KEY)');
    await db.setVersion(15);
    await db.close();
    await expectLater(
      EntryRepository.open(databasePath: databasePath),
      throwsA(anything),
    );
    db = await openDatabase(databasePath, singleInstance: false);
    expect(await db.getVersion(), 15);
    expect(await db.query('insights'), isEmpty);
    await db.close();
  });

  testWidgets('conditions validate ranges, scale and atomic rollback', (
    _,
  ) async {
    final repo = await EntryRepository.open(databasePath: databasePath);
    final saved = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic thought',
        conditions: [
          InsightCondition('mood', 0, 0),
          InsightCondition('anxiety', 10, 10),
        ],
      ),
    );
    expect(saved.conditions.first.from, 0);
    expect(saved.conditions.last.to, 10);

    for (final invalid in const [
      [InsightCondition('mood', -1, 3)],
      [InsightCondition('mood', 0, 11)],
      [InsightCondition('mood', 7, 6)],
      [InsightCondition('unknown-scale', 0, 10)],
      [InsightCondition('overall', 0, 10)],
      [InsightCondition('mood', 0, 3), InsightCondition('mood', 5, 6)],
    ]) {
      await expectLater(
        repo.createInsight(
          InsightDraft(text: 'Synthetic invalid', conditions: invalid),
        ),
        throwsArgumentError,
      );
      await expectLater(
        repo.updateInsightConditions(saved.id, invalid),
        throwsArgumentError,
      );
    }
    final unchanged = (await repo.readInsightById(saved.id))!;
    expect(unchanged.conditions, const [
      InsightCondition('mood', 0, 0),
      InsightCondition('anxiety', 10, 10),
    ]);

    await repo.scaleCatalog.setEnabled('focus', false);
    final withDisabled = await repo.updateInsightConditions(saved.id, const [
      InsightCondition('focus', 0, 4),
      InsightCondition('mood', 5, 7),
    ]);
    expect(withDisabled.conditions, const [
      InsightCondition('focus', 0, 4),
      InsightCondition('mood', 5, 7),
    ]);
    expect(withDisabled.text, 'Synthetic thought');
    await repo.close();
  });

  testWidgets('helped events are independent, removable and survive trash', (
    _,
  ) async {
    var now = DateTime.utc(2024, 4, 1, 10);
    final repo = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
    final insight = await repo.createInsight(
      const InsightDraft(text: 'Synthetic thought'),
    );
    final initialUpdated = insight.updatedAt;
    now = now.add(const Duration(seconds: 1));
    final first = await repo.addHelpedEvent(insight.id);
    now = now.add(const Duration(seconds: 1));
    final second = await repo.addHelpedEvent(insight.id);
    expect(second.id, isNot(first.id));

    final afterEvents = (await repo.readInsightById(insight.id))!;
    expect(afterEvents.updatedAt, initialUpdated);
    expect(afterEvents.helpedEvents.map((event) => event.id), [
      second.id,
      first.id,
    ]);

    await repo.removeHelpedEvent(insight.id, first.id);
    final afterRemove = (await repo.readInsightById(insight.id))!;
    expect(afterRemove.helpedEvents.single.id, second.id);
    expect(afterRemove.updatedAt, initialUpdated);

    await expectLater(
      repo.removeHelpedEvent(insight.id, first.id),
      throwsStateError,
    );
    await expectLater(
      repo.addHelpedEvent(999),
      throwsStateError,
    );

    await repo.trashInsight(insight.id);
    expect((await repo.readInsightById(insight.id))!.helpedEvents.single.id,
        second.id);
    await expectLater(repo.addHelpedEvent(insight.id), throwsStateError);
    await repo.restoreInsight(insight.id);
    expect((await repo.readInsightById(insight.id))!.helpedEvents.single.id,
        second.id);
    await repo.close();
  });

  testWidgets('soft entry link survives deletion and purge without cascade', (
    _,
  ) async {
    var now = DateTime.utc(2024, 4, 1, 10);
    final repo = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
    final entryId = await repo.create(
      Entry(
        date: DateTime(2024, 4, 1),
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      ),
    );
    final linked = await repo.createInsight(
      InsightDraft(text: 'Synthetic linked', entryId: entryId),
    );
    await repo.moveToTrash(entryId);
    expect((await repo.readInsightById(linked.id))!.entryId, entryId);
    now = now.add(const Duration(hours: 720));
    await repo.purgeExpiredTrash();
    expect(await repo.readById(entryId), isNull);
    final preserved = (await repo.readInsightById(linked.id))!;
    expect(preserved.entryId, entryId);
    expect(preserved.text, 'Synthetic linked');

    final edited = await repo.updateInsight(
      linked.id,
      InsightDraft(text: 'Synthetic edited', entryId: entryId),
    );
    expect(edited.entryId, entryId);
    await expectLater(
      repo.updateInsight(
        linked.id,
        const InsightDraft(text: 'Synthetic edited', entryId: 999),
      ),
      throwsArgumentError,
    );
    final cleared = await repo.updateInsight(
      linked.id,
      const InsightDraft(text: 'Synthetic edited', entryId: null),
    );
    expect(cleared.entryId, isNull);
    expect(cleared.text, 'Synthetic edited');
    await expectLater(
      repo.createInsight(
        const InsightDraft(text: 'Synthetic dangling', entryId: 999),
      ),
      throwsArgumentError,
    );
    await repo.close();
  });

  testWidgets('rotation first show is immutable per local day', (_) async {
    var now = DateTime.utc(2024, 4, 1, 10);
    final repo = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
    final first = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic first',
        conditions: [InsightCondition('mood', 0, 5)],
      ),
    );
    final second = await repo.createInsight(
      const InsightDraft(text: 'Synthetic second'),
    );
    final day = DateTime(2024, 4, 1, 22);
    expect(await repo.readFirstInsightId(day), isNull);
    expect(await repo.readLastFirstShownDays(), isEmpty);

    await repo.recordInsightFirstShown(second.id, day);
    await repo.recordInsightFirstShown(first.id, day);
    expect(await repo.readFirstInsightId(DateTime(2024, 4, 1)), second.id);
    expect(await repo.readFirstInsightId(DateTime(2024, 4, 2)), isNull);
    await repo.recordInsightFirstShown(first.id, DateTime(2024, 4, 2));
    final lastDays = await repo.readLastFirstShownDays();
    expect(lastDays[second.id], DateTime(2024, 4, 1));
    expect(lastDays[first.id], DateTime(2024, 4, 2));
    await expectLater(
      repo.recordInsightFirstShown(999, day),
      throwsStateError,
    );
    await repo.close();
  });

  testWidgets('updating a legacy row preserves legacy advice and labels', (
    _,
  ) async {
    final repo = await EntryRepository.open(databasePath: databasePath);
    final entryId = await repo.create(
      Entry(
        date: DateTime(2024, 4, 1),
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      ),
    );
    // Прежние строки допустимы в v16 без нового текста.
    final db = await openDatabase(databasePath, singleInstance: false);
    await db.insert('insights', {
      'context': 'Legacy context',
      'category': 'identity',
      'advice': '["One","Two","Three"]',
      'identity': 'Legacy identity',
      'entry_id': entryId,
      'created_at': 10,
      'updated_at': 20,
      'deleted_at': null,
      'state_label': 'low',
      'period_label': 'mixed',
    });
    await db.close();

    final legacy = (await repo.readInsights()).single;
    expect(legacy.text, isNull);
    final edited = await repo.updateInsight(
      legacy.id,
      const InsightDraft(
        text: 'Synthetic replacement text',
        conditions: [InsightCondition('mood', 0, 4)],
        entryId: null,
      ),
    );
    expect(edited.text, 'Synthetic replacement text');
    expect(edited.context, 'Legacy context');
    expect(edited.category, InsightCategory.identity);
    expect(edited.advice, ['One', 'Two', 'Three']);
    expect(edited.identity, 'Legacy identity');
    expect(edited.stateLabel, StateLabel.low);
    expect(edited.periodLabel, StateLabel.mixed);
    expect(edited.createdAt, DateTime.fromMicrosecondsSinceEpoch(10, isUtc: true));
    expect(edited.entryId, isNull);
    await repo.close();
  });
}
