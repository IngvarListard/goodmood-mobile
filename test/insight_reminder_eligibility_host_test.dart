import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:sqflite/sqflite.dart';

import 'support/host_sqlite.dart';

/// Runs the same shared asset and Android-style string binds used by
/// `InsightReminderEligibility` against a synthetic v16 database.
void main() {
  setUpAll(initHostSqlite);

  final asset = File('assets/insight_match.sql').readAsStringSync();

  Future<EntryRepository> openRepo(HostDatabase db) async {
    final repo = await EntryRepository.open(
      databasePath: db.path,
      now: () => DateTime.utc(2024, 6, 15, 12),
    );
    addTearDown(repo.close);
    return repo;
  }

  Future<Database> openRaw(HostDatabase db) async {
    final raw = await openDatabase(db.path, singleInstance: false);
    addTearDown(raw.close);
    return raw;
  }

  Future<int> eventSeconds(Database raw, DateTime date, int minute) async {
    final day =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    final rows = await raw.rawQuery(
      "SELECT CAST(strftime('%s', ? || ' ' || printf('%02d:%02d:00', ?, ?), 'utc') AS INTEGER) AS event_at",
      [day, minute ~/ 60, minute % 60],
    );
    return rows.single['event_at'] as int;
  }

  Future<List<int>> match(Database raw, String day, int nowSeconds) async {
    final rows = await raw.rawQuery(asset, [day, '$nowSeconds']);
    return rows.map((row) => row['insight_id'] as int).toList();
  }

  Future<int> addEntry(
    EntryRepository repo, {
    required DateTime date,
    int? minute = 600,
    Map<String, int>? ratings,
    DateTime? savedAt,
  }) => repo.create(
    Entry(
      date: date,
      ratings: ratings ?? const {'mood': 5, 'energy': 5, 'anxiety': 5},
      eventMinuteOfDay: minute,
      note: 'Synthetic entry',
    ),
    savedAt: savedAt ?? DateTime.utc(2024, 6, 15, 12),
  );

  test('shared asset returns only visible exact matches on v16', () async {
    final db = await HostDatabase.create();
    addTearDown(db.dispose);
    final repo = await openRepo(db);
    final day = DateTime(2024, 6, 15);
    await addEntry(repo, date: day);
    final exact = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic exact',
        conditions: [InsightCondition('mood', 4, 6)],
      ),
    );
    final near = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic near',
        conditions: [InsightCondition('mood', 4, 4)],
      ),
    );
    await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic missing',
        conditions: [InsightCondition('focus', 0, 10)],
      ),
    );
    await repo.createInsight(const InsightDraft(text: 'Synthetic unassigned'));

    final raw = await openRaw(db);
    expect((await raw.rawQuery('PRAGMA user_version')).single.values.first, 17);
    final now = await eventSeconds(raw, day, 600);
    // Android passes both binds as strings through rawQuery.
    expect(await match(raw, '2024-06-15', now), [exact.id]);
    expect(near.id, isNot(exact.id));
  });

  test('latest active entry rules and 24h boundary', () async {
    final db = await HostDatabase.create();
    addTearDown(db.dispose);
    final repo = await openRepo(db);
    final day = DateTime(2024, 6, 15);
    await addEntry(repo, date: day);
    final exact = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic exact',
        conditions: [InsightCondition('mood', 4, 6)],
      ),
    );
    final raw = await openRaw(db);
    final eventAt = await eventSeconds(raw, day, 600);
    expect(await match(raw, '2024-06-15', eventAt - 1), isEmpty);
    expect(await match(raw, '2024-06-15', eventAt), [exact.id]);
    expect(await match(raw, '2024-06-15', eventAt + 86399), [exact.id]);
    expect(await match(raw, '2024-06-15', eventAt + 86400), isEmpty);
  });

  test('latest entry without event time is not guessed', () async {
    final db = await HostDatabase.create();
    addTearDown(db.dispose);
    final repo = await openRepo(db);
    final yesterday = DateTime(2024, 6, 14);
    await addEntry(repo, date: yesterday, minute: 600);
    final insight = await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic exact',
        conditions: [InsightCondition('mood', 4, 6)],
      ),
    );
    await addEntry(repo, date: DateTime(2024, 6, 15), minute: null);
    final raw = await openRaw(db);
    final eventAt = await eventSeconds(raw, yesterday, 600);
    expect(await match(raw, '2024-06-15', eventAt + 3600), isEmpty);
    expect(await repo.readInsightById(insight.id), isNotNull);
  });

  test('later event minute on the same day wins over creation order', () async {
    final db = await HostDatabase.create();
    addTearDown(db.dispose);
    final repo = await openRepo(db);
    final day = DateTime(2024, 6, 15);
    await addEntry(
      repo,
      date: day,
      minute: 600,
      ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      savedAt: DateTime.utc(2024, 6, 15, 12, 30),
    );
    await addEntry(
      repo,
      date: day,
      minute: 700,
      ratings: const {'mood': 10, 'energy': 5, 'anxiety': 5},
      savedAt: DateTime.utc(2024, 6, 15, 12),
    );
    await repo.createInsight(
      const InsightDraft(
        text: 'Synthetic exact',
        conditions: [InsightCondition('mood', 4, 6)],
      ),
    );
    final raw = await openRaw(db);
    final now = await eventSeconds(raw, day, 700);
    expect(await match(raw, '2024-06-15', now), isEmpty);
  });

  test(
    'block hide, card hide and trash suppress only matching scope',
    () async {
      final db = await HostDatabase.create();
      addTearDown(db.dispose);
      final repo = await openRepo(db);
      final day = DateTime(2024, 6, 15);
      await addEntry(repo, date: day);
      final first = await repo.createInsight(
        const InsightDraft(
          text: 'Synthetic first',
          conditions: [InsightCondition('mood', 4, 6)],
        ),
      );
      final second = await repo.createInsight(
        const InsightDraft(
          text: 'Synthetic second',
          conditions: [InsightCondition('mood', 5, 5)],
        ),
      );
      final raw = await openRaw(db);
      final now = await eventSeconds(raw, day, 600);

      await repo.hideCard(first.id, day);
      expect(await match(raw, '2024-06-15', now), [second.id]);
      await repo.unhideCard(first.id, day);
      await repo.hideCard(first.id, DateTime(2024, 6, 16));
      expect(await match(raw, '2024-06-15', now), [first.id, second.id]);

      await repo.hide(day);
      expect(await match(raw, '2024-06-15', now), isEmpty);
      await repo.unhide(day);

      await repo.trashInsight(second.id);
      expect(await match(raw, '2024-06-15', now), [first.id]);
      await repo.restoreInsight(second.id);
      expect(await match(raw, '2024-06-15', now), [first.id, second.id]);
    },
  );
}
