import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity.dart';
import 'package:goodmood_mobile/activities/activity_schema.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/portability/mobile_backup.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_schema.dart';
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

Uint8List _payloadBytes(Map<String, dynamic> json) =>
    Uint8List.fromList(utf8.encode(jsonEncode(json)));

void _removeV6(Map<String, dynamic> tables) {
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
}

Matcher _backupError(String code) =>
    isA<MobileBackupException>().having((e) => e.code, 'code', code);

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
      LegacyImportRow(
        identity: identity,
        ciphertext: document,
        entry: Entry(
          date: DateTime(2020, 1, 2),
          ratings: {'mood': 4},
          sleepMinutes: 433,
          note: 'synthetic',
          eventMinuteOfDay: 1439,
          historicalEventPeriod: 'evening',
        ),
      ),
      LegacyImportRow(
        identity: LegacyIdentity(identity.sourceId, 1, 'ai_chat_messages', '7'),
        groupKey: '3',
        ciphertext: Uint8List.fromList(
          utf8.encode(
            jsonEncode({
              'version': 1,
              'hash': '0' * 64,
              'links': {},
              'values': {
                'id': 7,
                'user_id': 1,
                'role': 'user',
                'content': 'Synthetic',
                'created_at': '2020-01-02',
                'session_id': 3,
              },
            }),
          ),
        ),
      ),
    ]);
    final catalog = source.activityCatalog;
    final group = await catalog.createGroup('Synthetic group');
    await catalog.moveGroup(group, -100);
    await catalog.renameGroup(1, 'Synthetic movement');
    const icon = ActivityIcon(activityEmojiIconKind, '👩🏽‍💻');
    final custom = await catalog.createActivity(
      groupId: group,
      name: 'Synthetic activity',
      icon: icon,
    );
    await catalog.updateActivity(1, groupId: group);
    await source.replaceActivities(1, {2});
    final scales = source.scaleCatalog;
    final customScale = await scales.create(
      const DiaryScaleDraft(
        name: 'Synthetic scale',
        isRequired: true,
        color: 0xff123456,
        marker: ScaleMarker.diamond,
        contribution: ScaleContribution.reverse,
      ),
    );
    await scales.reorder([customScale, ...builtinDiaryScaleIds]);
    final trashId = await source.create(
      Entry(
        date: DateTime(2020, 1, 3),
        ratings: {
          'mood': 5,
          'energy': 5,
          'anxiety': 5,
          'focus': 8,
          customScale: 0,
        },
      ),
      activityIds: {custom, 1},
    );
    await catalog.setArchived(custom, archived: true);
    await scales.setEnabled('focus', false);
    await scales.setSeriesVisible('focus', false);
    await scales.setSeriesVisible(summaryScaleId, false);
    await source.moveToTrash(trashId);
    final db = await openDatabase(sourcePath, singleInstance: false);
    await db.insert('insights', {
      'id': 1,
      'context': 'synthetic',
      'category': 'general',
      'advice': '["synthetic"]',
      'created_at': 1,
      'updated_at': 1,
      'entry_id': 1,
    });
    await db.insert('state_periods', {
      'id': 1,
      'start_date': '2020-01-02',
      'state_label': 'neutral',
    });
    await db.update('preferences', {'theme': 'dark', 'language': 'russian'});
    await db.update(
      'reminder_settings',
      {'minute': 600, 'enabled': 1},
      where: 'slot = ?',
      whereArgs: [0],
    );
    await db.close();
    await source.hide(DateTime(2024, 3, 31));
    final backup = await source.createMobileBackup(openArchive: copyArchive);
    final decoded = MobileBackup.parse(backup.encode());
    expect(decoded.tables['entry_activities'], [
      {'entry_id': 1, 'activity_id': 2},
      {'entry_id': trashId, 'activity_id': 1},
      {'entry_id': trashId, 'activity_id': custom},
    ]);
    expect((await target.previewMobileRestore(decoded)).hasUserData, isFalse);
    expect(
      await target.restoreMobileBackup(decoded, sealArchive: copyArchive),
      isTrue,
    );
    final restored = await target.createMobileBackup(openArchive: copyArchive);
    expect(restored.tables, {
      ...backup.tables,
      'reminder_settings': [
        for (final slot in backup.tables['reminder_settings']!)
          {...slot, 'enabled': 0},
      ],
    });
    expect(
      restored.archive.map((item) => item.toJson()),
      backup.archive.map((item) => item.toJson()),
    );
    expect(await target.isHidden(DateTime(2024, 3, 31)), isTrue);
    final restoredCatalog = await target.activityCatalog.readCatalog();
    expect(restoredCatalog.groups.first.id, group);
    expect(restoredCatalog.groups[1].name, 'Synthetic movement');
    final trash = (await target.readTrash()).single;
    expect(trash.id, trashId);
    expect(trash.entry.ratings, {
      'mood': 5,
      'energy': 5,
      'anxiety': 5,
      'focus': 8,
      customScale: 0,
    });
    final restoredScales = await target.scaleCatalog.readAll();
    final restoredScale = restoredScales.singleWhere(
      (scale) => scale.id == customScale,
    );
    expect(restoredScale.name, 'Synthetic scale');
    expect(restoredScale.isRequired, isTrue);
    expect(restoredScale.color, 0xff123456);
    expect(restoredScale.marker, ScaleMarker.diamond);
    expect(restoredScale.contribution, ScaleContribution.reverse);
    expect(restoredScale.position, 0);
    expect(
      restoredScales.singleWhere((scale) => scale.id == 'focus').isEnabled,
      isFalse,
    );
    expect(await target.scaleCatalog.readHiddenSeries(), {
      'focus',
      summaryScaleId,
    });
    expect(trash.activities.map((item) => (item.id, item.archived)), [
      (custom, true),
      (1, false),
    ]);
    expect(trash.activities.first.icon.kind, icon.kind);
    expect(trash.activities.first.icon.value, icon.value);

    await expectLater(
      target.restoreMobileBackup(decoded, sealArchive: copyArchive),
      throwsA(
        isA<MobileBackupException>().having((e) => e.code, 'code', 'changed'),
      ),
    );
    final staleLinks = MobileBackup.parse(restored.encode());
    await target.replaceActivities(1, {3});
    await expectLater(
      target.restoreMobileBackup(
        decoded,
        safetyCopy: staleLinks,
        sealArchive: copyArchive,
      ),
      throwsA(_backupError('changed')),
    );
    final stale = MobileBackup.parse(
      (await target.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    await target.create(
      Entry(
        date: DateTime(2021),
        ratings: {'mood': 5, 'energy': 5, 'anxiety': 5, customScale: 0},
      ),
    );
    await expectLater(
      target.restoreMobileBackup(
        decoded,
        safetyCopy: stale,
        sealArchive: copyArchive,
      ),
      throwsA(
        isA<MobileBackupException>().having((e) => e.code, 'code', 'changed'),
      ),
    );
    final safety = MobileBackup.parse(
      (await target.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    final triggerDb = await openDatabase(targetPath, singleInstance: false);
    await triggerDb.execute(
      "CREATE TRIGGER synthetic_failure BEFORE INSERT ON insights BEGIN SELECT RAISE(ABORT, 'synthetic'); END",
    );
    await triggerDb.close();
    await expectLater(
      target.restoreMobileBackup(
        decoded,
        safetyCopy: safety,
        sealArchive: copyArchive,
      ),
      throwsA(anything),
    );
    final after = await target.createMobileBackup(openArchive: copyArchive);
    expect(after.tables, safety.tables);
    expect(
      after.archive.map((item) => item.toJson()),
      safety.archive.map((item) => item.toJson()),
    );

    await target.restoreFromTrash(trashId);
    final rehydrated = (await target.readById(trashId))!;
    expect(rehydrated.entry.ratings, trash.entry.ratings);
    expect(rehydrated.activities.map((item) => (item.id, item.archived)), [
      (custom, true),
      (1, false),
    ]);
  });

  testWidgets(
    'D28 uses stable and legacy identities, not colliding local ids',
    (_) async {
      await target.importLegacyBatch([
        LegacyImportRow(
          identity: identity,
          ciphertext: document,
          entry: Entry(date: DateTime(2020, 1, 2), ratings: {'mood': 4}),
        ),
      ]);
      final before = await target.createMobileBackup(openArchive: copyArchive);
      final raw =
          jsonDecode(utf8.decode(before.encode())) as Map<String, dynamic>;
      final tables = raw['tables'] as Map<String, dynamic>;
      (tables['entries'] as List).single['stable_id'] =
          'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
      (tables['entries'] as List).single['id'] = 55;
      (tables['entry_ratings'] as List).single['entry_id'] = 55;
      (tables['legacy_provenance'] as List).single['local_id'] = 55;
      final older = MobileBackup.parse(
        Uint8List.fromList(utf8.encode(jsonEncode(raw))),
      );
      await target.moveToTrash(1);
      await expectLater(
        target.previewMobileRestore(older),
        throwsA(
          isA<MobileBackupException>().having((e) => e.code, 'code', 'deleted'),
        ),
      );
      await source.create(
        Entry(
          date: DateTime(2022),
          ratings: {'mood': 6, 'energy': 6, 'anxiety': 6},
        ),
      );
      final unrelated = await source.createMobileBackup(
        openArchive: copyArchive,
      );
      final safety = MobileBackup.parse(
        (await target.createMobileBackup(openArchive: copyArchive)).encode(),
      );
      await target.restoreMobileBackup(
        unrelated,
        safetyCopy: safety,
        sealArchive: copyArchive,
      );
      expect((await target.readById(1))!.entry.ratings, {
        'mood': 6,
        'energy': 6,
        'anxiety': 6,
      });
      expect(
        (await target.lookupLegacyEntry(identity)).disposition,
        LegacyDisposition.deleted,
      );
      final replaced = await target.createMobileBackup(
        openArchive: copyArchive,
      );
      expect(replaced.tables['entry_tombstones']!.single['id'], isNot(1));
    },
  );

  testWidgets('same trash can be retained but purged trash cannot return', (
    _,
  ) async {
    await source.create(
      Entry(
        date: DateTime(2020),
        ratings: {'mood': 4, 'energy': 0, 'anxiety': 4},
      ),
    );
    final active = await source.createMobileBackup(openArchive: copyArchive);
    await target.restoreMobileBackup(active, sealArchive: copyArchive);
    await target.moveToTrash(1);
    final trash = MobileBackup.parse(
      (await target.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    final changedRating = MobileBackup.parse(trash.encode());
    changedRating.tables['entry_ratings']!.removeWhere(
      (row) => row['scale_id'] == 'energy',
    );
    await expectLater(
      target.previewMobileRestore(changedRating),
      throwsA(_backupError('deleted')),
    );
    await target.restoreMobileBackup(
      trash,
      safetyCopy: trash,
      sealArchive: copyArchive,
    );
    final db = await openDatabase(targetPath, singleInstance: false);
    await db.delete('entries', where: 'id = ?', whereArgs: [1]);
    await db.close();
    await expectLater(
      target.previewMobileRestore(trash),
      throwsA(
        isA<MobileBackupException>().having((e) => e.code, 'code', 'deleted'),
      ),
    );
  });

  for (final (version, schemaVersion) in [(1, 10), (2, 11), (3, 12)]) {
    testWidgets(
      'v$version restores the starter catalog without inventing history',
      (_) async {
        await source.importLegacyBatch([
          LegacyImportRow(
            identity: identity,
            ciphertext: document,
            entry: Entry(
              date: DateTime(2020),
              ratings: {'mood': 4, 'energy': 0, 'anxiety': 4},
              sleepMinutes: 435,
              eventMinuteOfDay: 600,
              historicalEventPeriod: 'day',
            ),
          ),
        ]);
        if (version == 3) {
          await source.activityCatalog.renameGroup(1, 'Synthetic v3 group');
          await source.replaceActivities(1, {1});
        }
        final backup = await source.createMobileBackup(
          openArchive: copyArchive,
        );
        final raw =
            jsonDecode(utf8.decode(backup.encode())) as Map<String, dynamic>;
        raw['version'] = version;
        raw['schemaVersion'] = schemaVersion;
        final tables = raw['tables'] as Map<String, dynamic>;
        tables.remove('dismissals');
        tables.remove('diary_scales');
        tables.remove('entry_ratings');
        tables.remove('hidden_series');
        _removeV6(tables);
        if (version < 3) {
          tables.remove('activity_groups');
          tables.remove('activities');
          tables.remove('entry_activities');
        }
        final row = (tables['entries'] as List).single as Map<String, dynamic>;
        row.addAll({
          'mood': 4,
          'energy': 0,
          'anxiety': 4,
          'focus': null,
          'aggression': null,
        });
        if (version == 1) {
          row.remove('event_minute_of_day');
          row.remove('historical_event_period');
        }
        final old = MobileBackup.parse(_payloadBytes(raw));

        await target.activityCatalog.renameGroup(1, 'Synthetic replacement');
        final safety = MobileBackup.parse(
          (await target.createMobileBackup(openArchive: copyArchive)).encode(),
        );
        expect(
          await target.restoreMobileBackup(
            old,
            safetyCopy: safety,
            sealArchive: copyArchive,
          ),
          isTrue,
        );
        final restored = (await target.readAll()).single;
        expect(restored.entry.eventMinuteOfDay, version == 1 ? null : 600);
        expect(
          restored.entry.historicalEventPeriod,
          version == 1 ? null : 'day',
        );
        expect(restored.entry.ratings, {'mood': 4, 'energy': 0, 'anxiety': 4});
        expect(restored.entry.sleepMinutes, 435);
        expect(
          restored.activities.map((activity) => activity.id),
          version == 3 ? [1] : [],
        );
        final restoredBackup = await target.createMobileBackup(
          openArchive: copyArchive,
        );
        expect(
          restoredBackup.tables['diary_scales'],
          backup.tables['diary_scales'],
        );
        expect(restoredBackup.tables['hidden_series'], isEmpty);
        expect(
          restoredBackup.tables['activity_groups'],
          version == 3
              ? backup.tables['activity_groups']
              : ActivitySchema.starterGroupRows,
        );
        expect(
          restoredBackup.tables['activities'],
          ActivitySchema.starterActivityRows,
        );
        expect(
          restoredBackup.tables['entry_activities'],
          version == 3
              ? [
                  {'entry_id': 1, 'activity_id': 1},
                ]
              : [],
        );
        expect(
          jsonDecode(utf8.decode((await target.readLegacyArchive(identity))!)),
          jsonDecode(utf8.decode(document)),
        );

        expect(
          restoredBackup.tables['diary_scales'],
          unorderedEquals(DiaryScaleSchema.starterRows),
        );
        // Прежние копии получают закреплённую строку «Состояния» с начальными полями.
        expect(
          restoredBackup.tables['diary_scales']!.singleWhere(
            (row) => row['id'] == summaryScaleId,
          ),
          equals(DiaryScaleSchema.starterRows.first),
        );
        row['mood'] = null;
        expect(
          () => MobileBackup.parse(_payloadBytes(raw)),
          throwsA(_backupError('invalid')),
        );
        row['mood'] = 4;
        row.remove('focus');
        expect(
          () => MobileBackup.parse(_payloadBytes(raw)),
          throwsA(_backupError('invalid')),
        );
        row['focus'] = null;

        if (version == 1) {
          row['event_minute_of_day'] = null;
          expect(
            () => MobileBackup.parse(_payloadBytes(raw)),
            throwsA(_backupError('invalid')),
          );
        } else {
          for (final invalid in [-1, 1440, '600']) {
            row['event_minute_of_day'] = invalid;
            expect(
              () => MobileBackup.parse(_payloadBytes(raw)),
              throwsA(_backupError('invalid')),
            );
          }
          row['event_minute_of_day'] = 600;
          row['historical_event_period'] = 'night';
          expect(
            () => MobileBackup.parse(_payloadBytes(raw)),
            throwsA(_backupError('invalid')),
          );
        }
      },
    );
  }

  testWidgets('v4 backup restores with an empty dismissal set', (_) async {
    await source.hide(DateTime(2024, 3, 31));
    final backup = await source.createMobileBackup(openArchive: copyArchive);
    final raw =
        jsonDecode(utf8.decode(backup.encode())) as Map<String, dynamic>;
    raw['version'] = 4;
    raw['schemaVersion'] = 14;
    final tables = raw['tables'] as Map<String, dynamic>;
    tables.remove('dismissals');
    _removeV6(tables);
    final old = MobileBackup.parse(_payloadBytes(raw));
    expect(
      await target.restoreMobileBackup(old, sealArchive: copyArchive),
      isTrue,
    );
    final restored = await target.createMobileBackup(openArchive: copyArchive);
    expect(restored.tables['dismissals'], isEmpty);
    expect(
      restored.archive.map((item) => item.toJson()),
      backup.archive.map((item) => item.toJson()),
    );
  });

  testWidgets('v5 copy restores legacy fields without v6 data', (_) async {
    final rawDb = await openDatabase(sourcePath, singleInstance: false);
    await rawDb.insert('insights', {
      'id': 1,
      'context': 'Legacy synthetic context',
      'category': 'general',
      'advice': jsonEncode(['Legacy first advice', 'Legacy second advice']),
      'identity': 'Legacy synthetic identity',
      'entry_id': 999,
      'created_at': 1,
      'updated_at': 2,
      'deleted_at': null,
      'state_label': 'neutral',
      'period_label': null,
      'text': null,
    });
    await rawDb.close();
    await source.hide(DateTime(2024, 3, 31));
    final backup = await source.createMobileBackup(openArchive: copyArchive);
    final raw =
        jsonDecode(utf8.decode(backup.encode())) as Map<String, dynamic>;
    raw['version'] = 5;
    raw['schemaVersion'] = 15;
    final tables = raw['tables'] as Map<String, dynamic>;
    _removeV6(tables);
    final old = MobileBackup.parse(_payloadBytes(raw));
    expect(old.tables['insight_conditions'], isEmpty);
    expect(old.tables['insight_helped_events'], isEmpty);
    expect(old.tables['insight_card_dismissals'], isEmpty);
    expect(old.tables['insight_rotation'], isEmpty);
    expect(old.tables['insights']!.single['text'], isNull);
    expect(
      await target.restoreMobileBackup(old, sealArchive: copyArchive),
      isTrue,
    );
    final restored = (await target.readInsightById(1))!;
    expect(restored.text, isNull);
    expect(restored.context, 'Legacy synthetic context');
    expect(restored.category, InsightCategory.general);
    expect(restored.advice, ['Legacy first advice', 'Legacy second advice']);
    expect(restored.identity, 'Legacy synthetic identity');
    expect(restored.entryId, 999);
    expect(restored.stateLabel, StateLabel.neutral);
    expect(restored.conditions, isEmpty);
    expect(restored.helpedEvents, isEmpty);
    expect(await target.isHidden(DateTime(2024, 3, 31)), isTrue);
    final restoredBackup = await target.createMobileBackup(
      openArchive: copyArchive,
    );
    expect(restoredBackup.tables['insight_conditions'], isEmpty);
    expect(restoredBackup.tables['insight_helped_events'], isEmpty);
    expect(restoredBackup.tables['insight_card_dismissals'], isEmpty);
    expect(restoredBackup.tables['insight_rotation'], isEmpty);
    expect(restoredBackup.tables['dismissals'], [
      {'day': '2024-03-31'},
    ]);
  });

  testWidgets('v7 visibility and insights survive both backup restores', (
    _,
  ) async {
    final entryId = await source.create(
      Entry(
        date: DateTime(2024, 3, 31),
        ratings: {'mood': 2, 'energy': 7, 'anxiety': 4},
        sleepMinutes: 435,
      ),
    );
    final zeroId = await source.create(
      Entry(
        date: DateTime(2024, 4),
        ratings: {'mood': 2, 'energy': 7, 'anxiety': 4},
        sleepMinutes: 0,
      ),
    );
    final missingId = await source.create(
      Entry(
        date: DateTime(2024, 4, 2),
        ratings: {'mood': 2, 'energy': 7, 'anxiety': 4},
      ),
    );
    final insight = await source.createInsight(
      InsightDraft(
        text: 'Synthetic first line\nSynthetic second line',
        conditions: const [
          InsightCondition('mood', 0, 3),
          InsightCondition('energy', 6, 10),
        ],
        entryId: entryId,
      ),
    );
    await source.addHelpedEvent(insight.id);
    await source.hide(DateTime(2024, 3, 31));
    await source.hideCard(insight.id, DateTime(2024, 3, 31));
    await source.recordInsightFirstShown(insight.id, DateTime(2024, 3, 31));
    await source.scaleCatalog.setSeriesVisible(sleepSeriesId, false);
    final manual = MobileBackup.parse(
      (await source.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    await target.scaleCatalog.setSeriesVisible(sleepSeriesId, false);
    await target.scaleCatalog.setSeriesVisible('mood', false);
    expect((await target.previewMobileRestore(manual)).hasUserData, isTrue);
    final safety = MobileBackup.parse(
      (await target.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    expect(
      await target.restoreMobileBackup(
        manual,
        safetyCopy: safety,
        sealArchive: copyArchive,
      ),
      isTrue,
    );
    final restored = (await target.readInsightById(insight.id))!;
    expect(restored.text, 'Synthetic first line\nSynthetic second line');
    expect(restored.conditions, const [
      InsightCondition('mood', 0, 3),
      InsightCondition('energy', 6, 10),
    ]);
    expect(restored.entryId, entryId);
    expect(restored.helpedEvents, hasLength(1));
    expect((await target.readById(entryId))!.entry.sleepMinutes, 435);
    expect((await target.readById(zeroId))!.entry.sleepMinutes, 0);
    expect((await target.readById(missingId))!.entry.sleepMinutes, isNull);
    expect(await target.scaleCatalog.readHiddenSeries(), {sleepSeriesId});
    expect(await target.isHidden(DateTime(2024, 3, 31)), isTrue);
    expect(await target.isCardHidden(insight.id, DateTime(2024, 3, 31)), isTrue);
    expect(await target.readHiddenCards(DateTime(2024, 3, 31)), {insight.id});
    expect(await target.readFirstInsightId(DateTime(2024, 3, 31)), insight.id);
    expect(await target.isHidden(DateTime(2024, 4)), isFalse);
    await target.scaleCatalog.setSeriesVisible(sleepSeriesId, true);
    final safetyBeforeReverse = MobileBackup.parse(
      (await target.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    expect(
      await target.restoreMobileBackup(
        safety,
        safetyCopy: safetyBeforeReverse,
        sealArchive: copyArchive,
      ),
      isTrue,
    );
    final restoredSafety = await target.createMobileBackup(
      openArchive: copyArchive,
    );
    expect(restoredSafety.tables, safety.tables);
    expect(await target.scaleCatalog.readHiddenSeries(), {sleepSeriesId, 'mood'});
    expect(await target.readInsightById(insight.id), isNull);
    expect(await target.isHidden(DateTime(2024, 3, 31)), isFalse);
  });

  testWidgets('a lone dismissal needs a safety copy and is replaced', (
    _,
  ) async {
    await target.hide(DateTime(2024, 3, 31));
    final incoming = await source.createMobileBackup(openArchive: copyArchive);
    expect((await target.previewMobileRestore(incoming)).hasUserData, isTrue);
    await expectLater(
      target.restoreMobileBackup(incoming, sealArchive: copyArchive),
      throwsA(_backupError('changed')),
    );
    final safety = MobileBackup.parse(
      (await target.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    expect(
      await target.restoreMobileBackup(
        incoming,
        safetyCopy: safety,
        sealArchive: copyArchive,
      ),
      isTrue,
    );
    final restored = await target.createMobileBackup(openArchive: copyArchive);
    expect(restored.tables['dismissals'], isEmpty);
  });

  testWidgets(
    'an intentionally empty catalog is restored and needs a safety copy',
    (_) async {
      final starter = await target.createMobileBackup(openArchive: copyArchive);
      final catalog = source.activityCatalog;
      final snapshot = await catalog.readCatalog();
      for (final activity in snapshot.activities) {
        await catalog.deleteActivity(activity.id);
      }
      for (final group in snapshot.groups) {
        await catalog.deleteGroup(group.id);
      }
      final empty = MobileBackup.parse(
        (await source.createMobileBackup(openArchive: copyArchive)).encode(),
      );
      expect((await target.previewMobileRestore(empty)).hasUserData, isFalse);
      expect(
        await target.restoreMobileBackup(empty, sealArchive: copyArchive),
        isTrue,
      );
      final restored = await target.activityCatalog.readCatalog();
      expect(restored.groups, isEmpty);
      expect(restored.activities, isEmpty);
      expect((await target.previewMobileRestore(starter)).hasUserData, isTrue);
      await expectLater(
        target.restoreMobileBackup(starter, sealArchive: copyArchive),
        throwsA(_backupError('changed')),
      );
    },
  );

  testWidgets('v4 keeps a trimmed catalogue and requires the summary row', (
    _,
  ) async {
    final starter = await target.createMobileBackup(openArchive: copyArchive);
    final raw =
        jsonDecode(utf8.decode(starter.encode())) as Map<String, dynamic>;
    final tables = raw['tables'] as Map<String, dynamic>;
    tables['diary_scales'] = DiaryScaleSchema.starterRows
        .where((row) => row['id'] == summaryScaleId)
        .map((row) => Map<String, Object?>.of(row))
        .toList();
    final trimmed = MobileBackup.parse(_payloadBytes(raw));

    expect((await target.previewMobileRestore(trimmed)).hasUserData, isFalse);
    expect(
      await target.restoreMobileBackup(trimmed, sealArchive: copyArchive),
      isTrue,
    );
    final restored = await target.scaleCatalog.readAll();
    expect(restored.map((scale) => scale.id), [summaryScaleId]);
    expect(
      (await target.createMobileBackup(openArchive: copyArchive))
          .tables['activity_groups'],
      ActivitySchema.starterGroupRows,
    );
    expect((await target.previewMobileRestore(starter)).hasUserData, isTrue);
    await expectLater(
      target.restoreMobileBackup(starter, sealArchive: copyArchive),
      throwsA(_backupError('changed')),
    );

    // Снимок v4 без закреплённой строки «Состояния» отклоняется целиком.
    final rejected =
        jsonDecode(utf8.decode(starter.encode())) as Map<String, dynamic>;
    (rejected['tables'] as Map<String, dynamic>)['diary_scales'] =
        ((rejected['tables'] as Map<String, dynamic>)['diary_scales'] as List)
            .where((row) => (row as Map)['id'] != summaryScaleId)
            .toList();
    expect(
      () => MobileBackup.parse(_payloadBytes(rejected)),
      throwsA(_backupError('invalid')),
    );
  });

  testWidgets('configured summary appearance survives a backup roundtrip', (
    _,
  ) async {
    await source.scaleCatalog.update(
      summaryScaleId,
      const DiaryScaleDraft(
        name: null,
        isRequired: false,
        color: 0xff456789,
        marker: ScaleMarker.diamond,
        contribution: ScaleContribution.none,
      ),
    );
    final backup = MobileBackup.parse(
      (await source.createMobileBackup(openArchive: copyArchive)).encode(),
    );
    expect((await target.previewMobileRestore(backup)).hasUserData, isFalse);
    expect(
      await target.restoreMobileBackup(backup, sealArchive: copyArchive),
      isTrue,
    );
    final summary = (await target.scaleCatalog.readAll()).singleWhere(
      (scale) => scale.id == summaryScaleId,
    );
    expect(summary.color, 0xff456789);
    expect(summary.marker, ScaleMarker.diamond);
    expect(summary.name, isNull);
    expect(summary.contribution, ScaleContribution.none);
    expect(summary.position, -1);
  });

  testWidgets('catalog-only edits need a current safety copy', (_) async {
    final starter = await source.createMobileBackup(openArchive: copyArchive);
    final catalog = target.activityCatalog;
    for (final change in <Future<void> Function()>[
      () => catalog.moveGroup(2, -1),
      () => catalog.setArchived(1, archived: true),
      () => target.scaleCatalog.setEnabled('focus', false),
      () => target.scaleCatalog.setSeriesVisible(summaryScaleId, false),
      () => target.scaleCatalog.setSeriesVisible(sleepSeriesId, false),
    ]) {
      expect((await target.previewMobileRestore(starter)).hasUserData, isFalse);
      final stale = MobileBackup.parse(
        (await target.createMobileBackup(openArchive: copyArchive)).encode(),
      );
      await change();
      expect((await target.previewMobileRestore(starter)).hasUserData, isTrue);
      await expectLater(
        target.restoreMobileBackup(
          starter,
          safetyCopy: stale,
          sealArchive: copyArchive,
        ),
        throwsA(_backupError('changed')),
      );
      final safety = MobileBackup.parse(
        (await target.createMobileBackup(openArchive: copyArchive)).encode(),
      );
      expect(
        await target.restoreMobileBackup(
          starter,
          safetyCopy: safety,
          sealArchive: copyArchive,
        ),
        isTrue,
      );
    }
  });

  testWidgets(
    'invalid catalog references and duplicate keys are rejected before replacement',
    (_) async {
      await source.create(
        Entry(
          date: DateTime(2020),
          ratings: {'mood': 4, 'energy': 4, 'anxiety': 4},
        ),
        activityIds: {1},
      );
      await source.scaleCatalog.setSeriesVisible(summaryScaleId, false);
      final input = (await source.createMobileBackup(openArchive: copyArchive))
          .encode();
      await target.create(
        Entry(
          date: DateTime(2021),
          ratings: {'mood': 5, 'energy': 5, 'anxiety': 5},
        ),
        activityIds: {2},
      );
      await target.activityCatalog.renameGroup(1, 'Synthetic target group');
      await target.scaleCatalog.setSeriesVisible(sleepSeriesId, false);
      final safety = MobileBackup.parse(
        (await target.createMobileBackup(openArchive: copyArchive)).encode(),
      );
      for (final mutate in <void Function(MobileBackup)>[
        (backup) => backup.tables['activities']!.first['group_id'] = 999,
        (backup) => backup.tables['entry_activities']!.single['entry_id'] = 999,
        (backup) =>
            backup.tables['entry_activities']!.single['activity_id'] = 999,
        (backup) => backup.tables['entry_ratings']!.first['entry_id'] = 999,
        (backup) =>
            backup.tables['entry_ratings']!.first['scale_id'] = 'missing',
        (backup) => backup.tables['entry_ratings']!.first['value'] = -1,
        (backup) =>
            backup.tables['entry_ratings']!.first['scale_id'] = summaryScaleId,
        (backup) =>
            backup.tables['entry_ratings']!.first['scale_id'] = sleepSeriesId,
        (backup) =>
            backup.tables['diary_scales']!.first['id'] = sleepSeriesId,
        (backup) => backup.tables['diary_scales']!.first['marker'] = 'unknown',
        (backup) =>
            backup.tables['diary_scales']!.first['contribution'] = 'unknown',
        (backup) => backup.tables['diary_scales']!.first['color'] = 0x00123456,
        (backup) => backup.tables['diary_scales']!.removeWhere(
          (row) => row['id'] == summaryScaleId,
        ),
        (backup) => backup.tables['diary_scales']!.add(
          Map<String, Object?>.of(
            backup.tables['diary_scales']!.firstWhere(
              (row) => row['id'] == summaryScaleId,
            ),
          ),
        ),
        (backup) => backup.tables['diary_scales']!.firstWhere(
          (row) => row['id'] == summaryScaleId,
        )['contribution'] = 'direct',
        (backup) => backup.tables['diary_scales']!.firstWhere(
          (row) => row['id'] == summaryScaleId,
        )['is_enabled'] = 0,
        (backup) => backup.tables['diary_scales']!.firstWhere(
          (row) => row['id'] == summaryScaleId,
        )['position'] = 0,
        (backup) => backup.tables['diary_scales']!.firstWhere(
          (row) => row['id'] == summaryScaleId,
        )['name'] = 'Synthetic rename',
        (backup) => backup.tables['diary_scales']!.firstWhere(
          (row) => row['id'] == summaryScaleId,
        )['is_required'] = 1,
        (backup) =>
            backup.tables['hidden_series']!.single['scale_id'] = 'missing',
        for (final table in [
          'activity_groups',
          'activities',
          'entry_activities',
          'diary_scales',
          'entry_ratings',
          'hidden_series',
        ])
          (backup) {
            final rows = backup.tables[table]!;
            rows.add({...rows.first});
          },
      ]) {
        final malformed = MobileBackup.parse(input);
        mutate(malformed);
        expect(
          () => target.previewMobileRestore(malformed),
          throwsA(_backupError('invalid')),
        );
        await expectLater(
          target.restoreMobileBackup(
            malformed,
            safetyCopy: safety,
            sealArchive: copyArchive,
          ),
          throwsA(_backupError('invalid')),
        );
      }
      final after = await target.createMobileBackup(openArchive: copyArchive);
      expect(after.tables, safety.tables);
    },
  );

  testWidgets('rejects unknown tables, types and duplicate keys', (_) async {
    final backup = await source.createMobileBackup(openArchive: copyArchive);
    final raw =
        jsonDecode(utf8.decode(backup.encode())) as Map<String, dynamic>;
    raw['version'] = MobileBackup.formatVersion + 1;
    expect(
      () => MobileBackup.parse(_payloadBytes(raw)),
      throwsA(_backupError('version')),
    );
    raw['version'] = 3;
    raw['schemaVersion'] = 12;
    expect(
      () => MobileBackup.parse(_payloadBytes(raw)),
      throwsA(_backupError('invalid')),
    );
    raw['version'] = MobileBackup.formatVersion;
    raw['schemaVersion'] = MobileBackup.schemaVersion;
    (raw['tables'] as Map<String, dynamic>)['unknown'] = [];
    expect(
      () =>
          MobileBackup.parse(Uint8List.fromList(utf8.encode(jsonEncode(raw)))),
      throwsA(isA<MobileBackupException>()),
    );
    (raw['tables'] as Map<String, dynamic>).remove('unknown');
    ((raw['tables'] as Map<String, dynamic>)['preferences'] as List)
            .single['id'] =
        '1';
    expect(
      () =>
          MobileBackup.parse(Uint8List.fromList(utf8.encode(jsonEncode(raw)))),
      throwsA(isA<MobileBackupException>()),
    );
    ((raw['tables'] as Map<String, dynamic>)['dismissals'] as List).add({
      'day': '2024-02-30',
    });
    expect(
      () =>
          MobileBackup.parse(Uint8List.fromList(utf8.encode(jsonEncode(raw)))),
      throwsA(isA<MobileBackupException>()),
    );
    const version = '"version":${MobileBackup.formatVersion}';
    final duplicate = utf8
        .decode(backup.encode())
        .replaceFirst(version, '$version,$version');
    expect(
      () => MobileBackup.parse(Uint8List.fromList(utf8.encode(duplicate))),
      throwsA(isA<MobileBackupException>()),
    );
  });
}
