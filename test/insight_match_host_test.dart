import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_matching.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';

import 'support/host_sqlite.dart';

void main() {
  setUpAll(initHostSqlite);

  test(
    'service matches, recalculates on update/new/delete and rotation',
    () async {
      final db = await HostDatabase.create();
      addTearDown(db.dispose);
      var now = DateTime(2024, 6, 15, 10);
      final repo = await EntryRepository.open(
        databasePath: db.path,
        now: () => now,
      );
      addTearDown(repo.close);
      final service = InsightMatchService(
        insights: repo,
        entries: repo,
        dismissals: repo,
        clock: () => now,
      );

      final firstEntryId = await repo.create(
        Entry(
          date: DateTime(2024, 6, 15),
          ratings: const {'mood': 6, 'energy': 4, 'anxiety': 7},
          eventMinuteOfDay: 580,
        ),
        savedAt: DateTime.utc(2024, 6, 15, 9, 40),
      );
      final exact = await repo.createInsight(
        const InsightDraft(
          text: 'Synthetic exact thought',
          conditions: [
            InsightCondition('mood', 5, 7),
            InsightCondition('energy', 3, 5),
          ],
        ),
      );
      final near = await repo.createInsight(
        const InsightDraft(
          text: 'Synthetic near thought',
          conditions: [
            InsightCondition('mood', 5, 7),
            InsightCondition('energy', 5, 8),
          ],
        ),
      );

      final initial = await service.readMatches(now: now, includeNear: true);
      expect(initial.exact.map((item) => item.insight.id), [exact.id]);
      expect(initial.near.map((item) => item.insight.id), [near.id]);
      expect(initial.shouldRecordFirstShown, isTrue);
      expect(initial.visibleExact, hasLength(1));

      // The actual first carousel card is recorded once; repeated writes do not
      // replace the day's row.
      await service.recordFirstShown(exact.id, now);
      await service.recordFirstShown(near.id, now);
      expect(await repo.readFirstInsightId(DateTime(2024, 6, 15)), exact.id);
      final pinned = await service.readMatches(now: now);
      expect(pinned.pinnedFirstId, exact.id);
      expect(pinned.shouldRecordFirstShown, isFalse);

      // Edit the source so the condition no longer matches.
      final saved = (await repo.readById(firstEntryId))!;
      await repo.update(
        saved,
        Entry(
          date: DateTime(2024, 6, 15),
          ratings: const {'mood': 1, 'energy': 4, 'anxiety': 7},
          eventMinuteOfDay: 580,
        ),
      );
      final edited = await service.readMatches(now: now, includeNear: true);
      expect(edited.exact, isEmpty);
      expect(edited.near, isEmpty);

      // A newer entry changes the basis and brings the exact thought back.
      final secondId = await repo.create(
        Entry(
          date: DateTime(2024, 6, 15),
          ratings: const {'mood': 6, 'energy': 4, 'anxiety': 7},
          eventMinuteOfDay: 600,
        ),
        savedAt: DateTime.utc(2024, 6, 15, 10),
      );
      now = DateTime(2024, 6, 15, 10, 5);
      final newer = await service.readMatches(now: now);
      expect(newer.basis!.entryId, secondId);
      expect(newer.exact.map((item) => item.insight.id), [exact.id]);

      // Trashing the latest entry recalculates to the previous active record.
      await repo.moveToTrash(secondId);
      final afterTrash = await service.readMatches(now: now, includeNear: true);
      expect(afterTrash.basis!.entryId, firstEntryId);
      expect(afterTrash.exact, isEmpty);
      expect(afterTrash.near, isEmpty);

      // Hides are persisted on the same day and ignored on another day.
      await repo.moveToTrash(firstEntryId);
      final freshId = await repo.create(
        Entry(
          date: DateTime(2024, 6, 15),
          ratings: const {'mood': 6, 'energy': 4, 'anxiety': 7},
          eventMinuteOfDay: 610,
        ),
        savedAt: DateTime.utc(2024, 6, 15, 10, 10),
      );
      now = DateTime(2024, 6, 15, 10, 15);
      await service.hideCard(exact.id, now);
      final hidden = await service.readMatches(now: now);
      expect(hidden.visibleExact, isEmpty);
      expect(hidden.exact, hasLength(1));
      final nextService = InsightMatchService(
        insights: repo,
        entries: repo,
        dismissals: repo,
        clock: () => now,
      );
      expect((await nextService.readMatches(now: now)).visibleExact, isEmpty);
      await service.unhideCard(exact.id, now);
      expect(
        (await nextService.readMatches(now: now)).visibleExact
            .map((item) => item.insight.id),
        [exact.id],
      );
      expect(freshId, isNot(firstEntryId));
    },
  );

  test(
    'exact 24h boundary and closed storage are reported as no source/error',
    () async {
      final db = await HostDatabase.create();
      addTearDown(db.dispose);
      var now = DateTime(2024, 6, 15, 10);
      final repo = await EntryRepository.open(
        databasePath: db.path,
        now: () => now,
      );
      final service = InsightMatchService(
        insights: repo,
        entries: repo,
        dismissals: repo,
        clock: () => now,
      );
      await repo.create(
        Entry(
          date: DateTime(2024, 6, 15),
          ratings: const {'mood': 6, 'energy': 5, 'anxiety': 5},
          eventMinuteOfDay: 600,
        ),
        savedAt: DateTime.utc(2024, 6, 15, 10),
      );
      await repo.createInsight(
        const InsightDraft(
          text: 'Synthetic exact',
          conditions: [InsightCondition('mood', 5, 7)],
        ),
      );
      final atEvent = await service.readMatches(now: DateTime(2024, 6, 15, 10));
      expect(atEvent.sourceStatus, MatchSourceStatus.ready);
      final stale = await service.readMatches(now: DateTime(2024, 6, 16, 10));
      expect(stale.sourceStatus, MatchSourceStatus.stale);
      expect(stale.exact, isEmpty);

      await repo.close();
      await expectLater(
        service.readMatches(now: DateTime(2024, 6, 16, 9)),
        throwsA(
          isA<InsightMatchReadException>().having(
            (error) => error.code,
            'code',
            'entries',
          ),
        ),
      );
    },
  );
}
