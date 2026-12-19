import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/insights/insight_schema.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:sqflite/sqflite.dart';

import 'support/host_sqlite.dart';

Future<void> downgradeToV15(Database db) async {
  for (final object in InsightSchema.schemaObjects.reversed) {
    await db.execute('DROP ${object.type} ${object.name}');
  }
  await db.execute('DROP TABLE insights');
  await db.execute(InsightSchema.v15InsightsTable);
}

void main() {
  setUpAll(initHostSqlite);

  test('empty database creates schema v16 and preserves text and conditions', () async {
    final db = await HostDatabase.create();
    final repo = await EntryRepository.open(databasePath: db.path);
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });

    final first = await repo.createInsight(
      const InsightDraft(
        text: '  Synthetic multiline\nsecond line  ',
        conditions: [
          InsightCondition('mood', 0, 3),
          InsightCondition('anxiety', 7, 10),
        ],
      ),
    );
    expect(first.text, '  Synthetic multiline\nsecond line  ');
    expect(first.conditions, const [
      InsightCondition('mood', 0, 3),
      InsightCondition('anxiety', 7, 10),
    ]);
    expect(first.advice, isEmpty);
    expect(first.context, isNull);
    expect(first.category, isNull);
    expect(first.trashedAt, isNull);
    expect(first.helpedEvents, isEmpty);

    final raw = await openDatabase(db.path, singleInstance: false);
    expect(await raw.getVersion(), 16);
    expect(await raw.query('insight_conditions', orderBy: 'position'), [
      {
        'insight_id': first.id,
        'scale_id': 'mood',
        'min_value': 0,
        'max_value': 3,
        'position': 0,
      },
      {
        'insight_id': first.id,
        'scale_id': 'anxiety',
        'min_value': 7,
        'max_value': 10,
        'position': 1,
      },
    ]);
    await raw.close();
    await expectLater(
      repo.createInsight(const InsightDraft(text: '   \n\t ')),
      throwsArgumentError,
    );
    await expectLater(
      repo.createInsight(
        const InsightDraft(text: 'Synthetic', conditions: [
          InsightCondition('mood', 5, 4),
        ]),
      ),
      throwsArgumentError,
    );
    await expectLater(
      repo.createInsight(
        const InsightDraft(text: 'Synthetic', conditions: [
          InsightCondition('unknown', 0, 10),
        ]),
      ),
      throwsArgumentError,
    );
    await expectLater(
      repo.createInsight(
        const InsightDraft(text: 'Synthetic', conditions: [
          InsightCondition('overall', 0, 10),
        ]),
      ),
      throwsArgumentError,
    );
    expect((await repo.readInsights()).single.id, first.id);
  });

  test('v15 database upgrades preserving legacy rows, ids, trash and hides', () async {
    final db = await HostDatabase.create();
    var repo = await EntryRepository.open(databasePath: db.path);
    final entryId = await repo.create(
      Entry(
        date: DateTime(2024, 4, 1),
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      ),
    );
    await repo.hide(DateTime(2024, 4, 1));
    await repo.close();

    var raw = await openDatabase(db.path, singleInstance: false);
    await downgradeToV15(raw);
    await raw.insert('insights', {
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
    await raw.insert('insights', {
      'id': 8,
      'context': 'Synthetic trashed context',
      'category': 'general',
      'advice': '[]',
      'identity': null,
      'entry_id': null,
      'created_at': 3,
      'updated_at': 4,
      'deleted_at': 5,
      'state_label': null,
      'period_label': null,
    });
    await raw.setVersion(15);
    await raw.close();

    repo = await EntryRepository.open(databasePath: db.path);
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    final legacy = (await repo.readInsights()).single;
    expect(legacy.id, 7);
    expect(legacy.text, isNull);
    expect(legacy.conditions, isEmpty);
    expect(legacy.context, 'Synthetic legacy context');
    expect(legacy.category, InsightCategory.coping);
    expect(legacy.advice, const [
      'First advice',
      'Second advice',
      'Third advice',
    ]);
    expect(legacy.identity, 'Synthetic identity');
    expect(legacy.entryId, entryId);
    expect(legacy.createdAt, DateTime.fromMicrosecondsSinceEpoch(1, isUtc: true));
    expect(legacy.updatedAt, DateTime.fromMicrosecondsSinceEpoch(2, isUtc: true));
    expect(legacy.stateLabel, StateLabel.steady);
    expect(legacy.periodLabel, StateLabel.low);
    final trashed = (await repo.readInsights(trashed: true)).single;
    expect(trashed.id, 8);
    expect(trashed.trashedAt, DateTime.fromMicrosecondsSinceEpoch(5, isUtc: true));
    expect(await repo.isHidden(DateTime(2024, 4, 1)), isTrue);

    final updated = await repo.updateInsightConditions(legacy.id, const [
      InsightCondition('mood', 5, 7),
      InsightCondition('energy', 0, 10),
    ]);
    expect(updated.text, isNull);
    expect(updated.context, 'Synthetic legacy context');
    expect(updated.advice, legacy.advice);
    expect(updated.entryId, entryId);
    expect(updated.createdAt, legacy.createdAt);
    expect(updated.updatedAt.isAfter(legacy.updatedAt), isTrue);
    final edited = await repo.updateInsight(
      legacy.id,
      InsightDraft(
        text: 'Synthetic first edit',
        conditions: const [InsightCondition('mood', 5, 7)],
        entryId: entryId,
      ),
    );
    expect(edited.text, 'Synthetic first edit');
    expect(edited.context, 'Synthetic legacy context');
    expect(edited.advice, const [
      'First advice',
      'Second advice',
      'Third advice',
    ]);
    expect(edited.identity, 'Synthetic identity');
    expect(edited.stateLabel, StateLabel.steady);
    expect(edited.periodLabel, StateLabel.low);
    expect(edited.entryId, entryId);

    raw = await openDatabase(db.path, singleInstance: false);
    expect(await raw.getVersion(), 16);
    expect(await raw.query('insights', orderBy: 'id'), hasLength(2));
    final rawLegacy = (await raw.query('insights', where: 'id = 7')).single;
    expect(rawLegacy['text'], 'Synthetic first edit');
    expect(rawLegacy['context'], 'Synthetic legacy context');
    expect(rawLegacy['advice'], '["First advice","Second advice","Third advice"]');
    expect(await raw.query('dismissals'), [
      {'day': '2024-04-01'},
    ]);
    await raw.close();
  });

  test('failed v15 upgrade rolls back and a retry upgrades once', () async {
    final db = await HostDatabase.create();
    var repo = await EntryRepository.open(databasePath: db.path);
    await repo.close();

    var raw = await openDatabase(db.path, singleInstance: false);
    await downgradeToV15(raw);
    await raw.insert('insights', {
      'id': 7,
      'context': 'Synthetic legacy context',
      'category': 'coping',
      'advice': '["First advice","Second advice"]',
      'identity': null,
      'entry_id': null,
      'created_at': 1,
      'updated_at': 2,
      'deleted_at': null,
      'state_label': null,
      'period_label': null,
    });
    await raw.execute(
      'CREATE VIEW insight_conditions AS SELECT 1 AS synthetic_value',
    );
    await raw.setVersion(15);
    await raw.close();

    await expectLater(
      EntryRepository.open(databasePath: db.path),
      throwsA(anything),
    );
    raw = await openDatabase(db.path, singleInstance: false);
    expect(await raw.getVersion(), 15);
    expect(await raw.query('insights'), hasLength(1));
    expect(await raw.query('insights').then((rows) => rows.single['context']),
        'Synthetic legacy context');
    expect(
      await raw.query(
        'sqlite_master',
        where: 'name IN (?, ?)',
        whereArgs: ['insight_helped_events', 'insight_card_dismissals'],
      ),
      isEmpty,
    );
    expect(
      await raw.query(
        'sqlite_master',
        where: 'type = ? AND name = ?',
        whereArgs: ['view', 'insight_conditions'],
      ),
      hasLength(1),
    );
    await raw.execute('DROP VIEW insight_conditions');
    await raw.close();

    addTearDown(db.dispose);
    repo = await EntryRepository.open(databasePath: db.path);
    expect((await repo.readInsights()).single.context, 'Synthetic legacy context');
    await repo.close();
    final reopened = await EntryRepository.open(databasePath: db.path);
    expect((await reopened.readInsights()).single.advice, const [
      'First advice',
      'Second advice',
    ]);
    await reopened.close();
  });

  test('helped events never change updated_at and survive trash roundtrip', () async {
    final db = await HostDatabase.create();
    var now = DateTime.utc(2024, 4, 1, 9);
    final repo = await EntryRepository.open(
      databasePath: db.path,
      now: () => now,
    );
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    final insight = await repo.createInsight(
      const InsightDraft(text: 'Synthetic helped'),
    );
    now = now.add(const Duration(minutes: 1));
    final first = await repo.addHelpedEvent(insight.id);
    now = now.add(const Duration(minutes: 1));
    final second = await repo.addHelpedEvent(insight.id);
    final events = (await repo.readInsightById(insight.id))!;
    expect(events.updatedAt, insight.updatedAt);
    expect(events.helpedEvents.map((event) => event.id), [second.id, first.id]);
    expect(events.helpedEvents.first.at, now);

    await repo.removeHelpedEvent(insight.id, second.id);
    expect(
      (await repo.readInsightById(insight.id))!.helpedEvents.single.id,
      first.id,
    );
    await expectLater(
      repo.removeHelpedEvent(insight.id, second.id),
      throwsStateError,
    );
    await repo.trashInsight(insight.id);
    expect(
      (await repo.readInsightById(insight.id))!.helpedEvents.single.id,
      first.id,
    );
    await repo.restoreInsight(insight.id);
    expect(
      (await repo.readInsights()).single.helpedEvents.single.id,
      first.id,
    );
  });

  test('failed condition write rolls back text, link and timestamp', () async {
    final db = await HostDatabase.create();
    final repo = await EntryRepository.open(databasePath: db.path);
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    final insight = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic original',
        conditions: [InsightCondition('mood', 0, 4)],
      ),
    );
    final before = insight.updatedAt;
    final raw = await openDatabase(db.path, singleInstance: false);
    await raw.execute('''
      CREATE TRIGGER fail_conditions BEFORE INSERT ON insight_conditions
      BEGIN SELECT RAISE(ABORT, 'synthetic condition failure'); END;
    ''');
    await raw.close();

    await expectLater(
      repo.updateInsight(
        insight.id,
        const InsightDraft(
          text: 'Synthetic changed',
          conditions: [InsightCondition('energy', 5, 10)],
        ),
      ),
      throwsA(anything),
    );
    final unchanged = (await repo.readInsightById(insight.id))!;
    expect(unchanged.text, 'Synthetic original');
    expect(unchanged.conditions, const [InsightCondition('mood', 0, 4)]);
    expect(unchanged.updatedAt, before);
    await expectLater(
      repo.updateInsightConditions(insight.id, const [
        InsightCondition('energy', 5, 10),
      ]),
      throwsA(anything),
    );
    expect(
      (await repo.readInsightById(insight.id))!.conditions,
      const [InsightCondition('mood', 0, 4)],
    );

    final rawAgain = await openDatabase(db.path, singleInstance: false);
    await rawAgain.execute('DROP TRIGGER fail_conditions');
    await rawAgain.close();
    final event = await repo.addHelpedEvent(insight.id);
    final cleared = await repo.updateInsightConditions(insight.id, const []);
    expect(cleared.conditions, isEmpty);
    expect(cleared.text, 'Synthetic original');
    expect(cleared.helpedEvents.single.id, event.id);
    expect(cleared.updatedAt.isAfter(before), isTrue);

    final rawHelp = await openDatabase(db.path, singleInstance: false);
    await rawHelp.execute('''
      CREATE TRIGGER fail_helped BEFORE INSERT ON insight_helped_events
      BEGIN SELECT RAISE(ABORT, 'synthetic helped failure'); END;
    ''');
    await rawHelp.close();
    await expectLater(repo.addHelpedEvent(insight.id), throwsA(anything));
    expect(
      (await repo.readInsightById(insight.id))!.helpedEvents.single.id,
      event.id,
    );
    final rawHelpAgain = await openDatabase(db.path, singleInstance: false);
    await rawHelpAgain.execute('DROP TRIGGER fail_helped');
    await rawHelpAgain.close();
    final repeated = await repo.addHelpedEvent(insight.id);
    expect(
      (await repo.readInsightById(insight.id))!.helpedEvents.map((e) => e.id),
      [repeated.id, event.id],
    );
  });

  test('conditions keep scale identity across rename, disable and re-enable', () async {
    final db = await HostDatabase.create();
    final repo = await EntryRepository.open(databasePath: db.path);
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    final insight = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic scale identity',
        conditions: [
          InsightCondition('mood', 0, 3),
          InsightCondition('anxiety', 7, 10),
        ],
      ),
    );
    final scales = await repo.scaleCatalog.readAll();
    final mood = scales.singleWhere((scale) => scale.id == 'mood');
    final reordered = [
      for (final scale in scales.reversed)
        if (!scale.isRequired || scale.id != summaryScaleId) scale.id,
    ]..remove(summaryScaleId);
    await repo.scaleCatalog.update(
      'mood',
      DiaryScaleDraft(
        name: 'Synthetic renamed mood',
        isRequired: mood.isRequired,
        color: mood.color,
        marker: mood.marker,
        contribution: mood.contribution,
      ),
    );
    await repo.scaleCatalog.reorder([
      for (final id in reordered)
        if (scales.singleWhere((scale) => scale.id == id).isEnabled) id,
    ]);
    await repo.scaleCatalog.setEnabled('mood', false);
    final disabled = (await repo.readInsightById(insight.id))!;
    expect(disabled.conditions, const [
      InsightCondition('mood', 0, 3),
      InsightCondition('anxiety', 7, 10),
    ]);
    final tuned = await repo.updateInsightConditions(insight.id, const [
      InsightCondition('mood', 1, 2),
      InsightCondition('anxiety', 8, 10),
    ]);
    expect(tuned.conditions, const [
      InsightCondition('mood', 1, 2),
      InsightCondition('anxiety', 8, 10),
    ]);
    await repo.scaleCatalog.setEnabled('mood', true);
    final reenabled = (await repo.readInsightById(insight.id))!;
    expect(reenabled.conditions, const [
      InsightCondition('mood', 1, 2),
      InsightCondition('anxiety', 8, 10),
    ]);
    expect(
      (await repo.scaleCatalog.readAll()).singleWhere((s) => s.id == 'mood').name,
      'Synthetic renamed mood',
    );
  });

  test('soft links remain historical and rotation first show is immutable', () async {
    final db = await HostDatabase.create();
    var now = DateTime.utc(2024, 4, 1, 9);
    final repo = await EntryRepository.open(
      databasePath: db.path,
      now: () => now,
    );
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    final entryId = await repo.create(
      Entry(
        date: DateTime(2024, 3, 31),
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      ),
    );
    final first = await repo.createInsight(
      InsightDraft(text: 'Synthetic first', entryId: entryId),
    );
    final second = await repo.createInsight(
      const InsightDraft(text: 'Synthetic second'),
    );
    await repo.moveToTrash(entryId);
    now = now.add(const Duration(hours: 720));
    await repo.purgeExpiredTrash();
    expect(await repo.readById(entryId), isNull);
    final preserved = (await repo.readInsightById(first.id))!;
    expect(preserved.entryId, entryId);
    await expectLater(
      repo.updateInsight(
        first.id,
        const InsightDraft(text: 'Synthetic edited', entryId: 999),
      ),
      throwsArgumentError,
    );
    expect((await repo.readInsightById(first.id))!.entryId, entryId);

    final day = DateTime(2024, 4, 2, 20);
    await repo.recordInsightFirstShown(second.id, day);
    await repo.recordInsightFirstShown(first.id, day);
    expect(await repo.readFirstInsightId(DateTime(2024, 4, 2)), second.id);
    expect(await repo.readFirstInsightId(DateTime(2024, 4, 3)), isNull);
    await repo.recordInsightFirstShown(first.id, DateTime(2024, 4, 3));
    final days = await repo.readLastFirstShownDays();
    expect(days[second.id], DateTime(2024, 4, 2));
    expect(days[first.id], DateTime(2024, 4, 3));
    await expectLater(
      repo.recordInsightFirstShown(999, day),
      throwsStateError,
    );
  });

  test('latest active entry orders by local event time then creation and id', () async {
    final db = await HostDatabase.create();
    var now = DateTime.utc(2024, 4, 1, 8);
    final repo = await EntryRepository.open(
      databasePath: db.path,
      now: () => now,
    );
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });
    final date = DateTime(2024, 4, 1);
    final early = await repo.create(
      Entry(
        date: date,
        ratings: const {'mood': 1, 'energy': 1, 'anxiety': 1},
        eventMinuteOfDay: 600,
      ),
      savedAt: now,
    );
    now = now.add(const Duration(minutes: 5));
    final late = await repo.create(
      Entry(
        date: date,
        ratings: const {'mood': 2, 'energy': 1, 'anxiety': 1},
        eventMinuteOfDay: 720,
      ),
      savedAt: now,
    );
    now = now.add(const Duration(minutes: 5));
    await repo.create(
      Entry(
        date: date,
        ratings: const {'mood': 3, 'energy': 1, 'anxiety': 1},
      ),
      savedAt: now,
    );
    expect((await repo.readLatest())!.id, late);
    await repo.moveToTrash(late);
    expect((await repo.readLatest())!.id, early);
    await repo.moveToTrash(early);
    expect((await repo.readLatest())!.entry.ratings, {
      'mood': 3,
      'energy': 1,
      'anxiety': 1,
    });
  });
}
