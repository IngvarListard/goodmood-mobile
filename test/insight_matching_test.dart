import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/insights/insight_matching.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';

import 'support/insight_fakes.dart';

void main() {
  const moodRange = InsightCondition('mood', 5, 7);
  const energyLow = InsightCondition('energy', 0, 2);
  const energyMid = InsightCondition('energy', 5, 8);
  const energyWide = InsightCondition('energy', 4, 8);
  const focusAny = InsightCondition('focus', 0, 4);

  group('condition distance', () {
    test('inclusive boundaries and conjunction', () {
      expect(
        insightMatchDistance(
          const [
            InsightCondition('mood', 0, 3),
            InsightCondition('energy', 6, 10),
          ],
          const {'mood': 3, 'energy': 6},
        ),
        0,
      );
      expect(
        insightMatchDistance(
          const [
            InsightCondition('mood', 0, 3),
            InsightCondition('energy', 6, 10),
          ],
          const {'mood': 0, 'energy': 10},
        ),
        0,
      );
      expect(
        insightMatchDistance(
          const [
            InsightCondition('mood', 0, 3),
            InsightCondition('energy', 6, 10),
          ],
          const {'mood': 4, 'energy': 6},
        ),
        1,
      );
      expect(
        insightMatchDistance(
          const [
            InsightCondition('mood', 0, 3),
            InsightCondition('energy', 6, 10),
          ],
          const {'mood': 5, 'energy': 5},
        ),
        2,
      );
    });

    test('missing scale is never substituted', () {
      expect(
        insightMatchDistance(const [moodRange, focusAny], const {'mood': 6}),
        isNull,
      );
      expect(insightMatchDistance(const [], const {'mood': 6}), isNull);
    });

    test('near requires at least one deviation and none above one', () {
      expect(insightMatchDistance(const [moodRange], const {'mood': 4}), 1);
      expect(insightMatchDistance(const [moodRange], const {'mood': 3}), 2);
      expect(insightMatchDistance(const [moodRange], const {'mood': 8}), 1);
      expect(insightMatchDistance(const [moodRange], const {'mood': 9}), 2);
      expect(
        insightMatchDistance(
          const [moodRange, energyMid],
          const {'mood': 8, 'energy': 4},
        ),
        1,
      );
    });

    test('condition order and scale identity do not change the result', () {
      final forward = insightMatchDistance(
        const [moodRange, energyWide],
        const {'mood': 6, 'energy': 4},
      );
      final reversed = insightMatchDistance(
        const [energyWide, moodRange],
        const {'mood': 6, 'energy': 4},
      );
      expect(forward, 0);
      expect(reversed, forward);
      expect(
        insightMatchDistance(
          const [InsightCondition('custom-scale', 4, 6)],
          const {'custom-scale': 6},
        ),
        0,
      );
    });
  });

  group('latest active actual entry', () {
    final now = DateTime(2024, 4, 1, 10);
    final day = DateTime(2024, 4, 1);
    final ratings = <String, int>{'mood': 6, 'energy': 4, 'anxiety': 7};

    test('exact and near only, near requires an explicit request', () async {
      final entries = FakeEntryStore()
        ..latest = makeEntry(id: 1, date: day, minute: 580, ratings: ratings);
      final insights = FakeInsightStore([
        makeInsight(id: 1, conditions: const [moodRange]),
        makeInsight(id: 2, conditions: const [moodRange, energyMid]),
        makeInsight(id: 3, conditions: const [moodRange, energyWide, focusAny]),
        makeInsight(id: 4),
        makeInsight(id: 5, conditions: const [moodRange, energyLow]),
      ]);
      final service = makeService(
        entries: entries,
        insights: insights,
        dismissals: FakeDismissalStore(),
      );

      final exactOnly = await service.readMatches(now: now);
      expect(exactOnly.sourceStatus, MatchSourceStatus.ready);
      expect(exactOnly.basis!.entryId, 1);
      expect(exactOnly.exact.map((item) => item.insight.id), [1]);
      expect(exactOnly.near, isEmpty);
      expect(exactOnly.exact.single.kind, InsightMatchKind.exact);
      expect(exactOnly.exact.single.conditions.single.isInside, isTrue);

      final withNear = await service.readMatches(now: now, includeNear: true);
      expect(withNear.exact.map((item) => item.insight.id), [1]);
      expect(withNear.near.map((item) => item.insight.id), [2]);
      expect(withNear.near.single.kind, InsightMatchKind.near);
      expect(withNear.near.single.conditions[1].isOutside, isTrue);
    });

    test('duplicate scales cannot both match', () async {
      final entries = FakeEntryStore()
        ..latest = makeEntry(id: 1, date: day, minute: 580, ratings: ratings);
      final insights = FakeInsightStore([
        makeInsight(
          id: 1,
          conditions: const [
            InsightCondition('mood', 5, 7),
            InsightCondition('mood', 0, 3),
          ],
        ),
      ]);
      final service = makeService(
        entries: entries,
        insights: insights,
        dismissals: FakeDismissalStore(),
      );
      final result = await service.readMatches(now: now, includeNear: true);
      expect(result.exact, isEmpty);
      expect(result.near, isEmpty);
    });

    test('midnight is not a boundary; age is measured from event time', () {
      final entry = makeEntry(
        id: 1,
        date: DateTime(2024, 3, 31),
        minute: 23 * 60 + 50,
        ratings: ratings,
      );
      final eventAt = resolveInsightEventAt(entry)!;
      expect(eventAt, DateTime(2024, 3, 31, 23, 50));
      expect(
        isInsightEntryActual(eventAt, DateTime(2024, 4, 1, 0, 10)),
        isTrue,
      );
      expect(
        isInsightEntryActual(eventAt, DateTime(2024, 4, 1, 23, 49, 59)),
        isTrue,
      );
      expect(
        isInsightEntryActual(eventAt, DateTime(2024, 4, 1, 23, 50)),
        isFalse,
      );
      expect(
        isInsightEntryActual(eventAt, DateTime(2024, 3, 31, 23, 49, 59)),
        isFalse,
      );
    });

    test('missing event time is never guessed', () async {
      final entries = FakeEntryStore()
        ..latest = makeEntry(
          id: 1,
          date: day,
          ratings: ratings,
          createdAt: now.toUtc(),
        );
      final service = makeService(
        entries: entries,
        insights: FakeInsightStore([
          makeInsight(id: 1, conditions: const [moodRange]),
        ]),
        dismissals: FakeDismissalStore(),
      );
      final result = await service.readMatches(now: now);
      expect(result.sourceStatus, MatchSourceStatus.stale);
      expect(result.exact, isEmpty);
      expect(result.carouselAvailable, isFalse);
    });

    test('source changes, disappears, and returns noEntry', () async {
      final entries = FakeEntryStore()
        ..latest = makeEntry(id: 1, date: day, minute: 580, ratings: ratings);
      final insights = FakeInsightStore([
        makeInsight(id: 1, conditions: const [moodRange]),
      ]);
      final service = makeService(
        entries: entries,
        insights: insights,
        dismissals: FakeDismissalStore(),
      );

      expect((await service.readMatches(now: now)).exact, hasLength(1));

      entries.latest = makeEntry(
        id: 2,
        date: day,
        minute: 590,
        ratings: {'mood': 1, 'energy': 4},
      );
      final changed = await service.readMatches(now: now, includeNear: true);
      expect(changed.exact, isEmpty);
      expect(changed.near, isEmpty);
      expect(changed.basis!.entryId, 2);

      entries.latest = null;
      final missing = await service.readMatches(now: now);
      expect(missing.sourceStatus, MatchSourceStatus.noEntry);
      expect(missing.exact, isEmpty);
    });

    test('stale at exactly 24 hours and in the future', () async {
      final entries = FakeEntryStore()
        ..latest = makeEntry(id: 1, date: day, minute: 580, ratings: ratings);
      final service = makeService(
        entries: entries,
        insights: FakeInsightStore([
          makeInsight(id: 1, conditions: const [moodRange]),
        ]),
        dismissals: FakeDismissalStore(),
      );
      expect(
        (await service.readMatches(now: DateTime(2024, 4, 2, 9, 39, 59)))
            .sourceStatus,
        MatchSourceStatus.ready,
      );
      expect(
        (await service.readMatches(now: DateTime(2024, 4, 2, 9, 40)))
            .sourceStatus,
        MatchSourceStatus.stale,
      );
      expect(
        (await service.readMatches(now: DateTime(2024, 4, 1, 9, 39, 59)))
            .sourceStatus,
        MatchSourceStatus.stale,
      );
    });
  });

  group('visibility and read errors', () {
    final now = DateTime(2024, 4, 1, 10);
    final day = DateTime(2024, 4, 1);
    final ratings = <String, int>{'mood': 6, 'energy': 4};
    SavedEntry entry() =>
        makeEntry(id: 1, date: day, minute: 580, ratings: ratings);

    test(
      'block and card hides filter carousel but keep full list data',
      () async {
        final entries = FakeEntryStore()..latest = entry();
        final insights = FakeInsightStore([
          makeInsight(id: 1, conditions: const [moodRange]),
          makeInsight(id: 2, conditions: const [moodRange]),
        ]);
        final dismissals = FakeDismissalStore();
        final service = makeService(
          entries: entries,
          insights: insights,
          dismissals: dismissals,
        );

        await service.hideCard(1, now);
        final afterCard = await service.readMatches(
          now: now,
          includeNear: true,
        );
        expect(afterCard.exact.map((item) => item.insight.id), hasLength(2));
        expect(afterCard.visibleExact.map((item) => item.insight.id), [2]);
        expect(afterCard.visibleNear, isEmpty);
        expect(afterCard.carouselAvailable, isTrue);

        await service.hideBlock(now);
        final afterBlock = await service.readMatches(
          now: now,
          includeNear: true,
        );
        expect(afterBlock.exact, hasLength(2));
        expect(afterBlock.visibleExact, isEmpty);
        expect(afterBlock.visibleNear, isEmpty);
        expect(afterBlock.carouselAvailable, isFalse);

        await service.unhideBlock(now);
        await service.unhideCard(1, now);
        final restored = await service.readMatches(now: now);
        expect(restored.visibleExact.map((item) => item.insight.id), [1, 2]);
      },
    );

    test('hides apply by local day only', () async {
      final entries = FakeEntryStore()..latest = entry();
      final service = makeService(
        entries: entries,
        insights: FakeInsightStore([
          makeInsight(id: 1, conditions: const [moodRange]),
        ]),
        dismissals: FakeDismissalStore(),
      );
      await service.hideCard(1, now);
      expect(
        (await service.readMatches(now: DateTime(2024, 4, 1, 23))).visibleExact,
        isEmpty,
      );
      final nextDay = await service.readMatches(
        now: DateTime(2024, 4, 2, 9, 39),
      );
      expect(nextDay.visibleExact, hasLength(1));
    });

    test('business read failures are distinguishable and data-free', () async {
      final entries = FakeEntryStore()..latest = entry();
      final insights = FakeInsightStore([
        makeInsight(id: 1, conditions: const [moodRange]),
      ]);
      final dismissals = FakeDismissalStore();
      final service = makeService(
        entries: entries,
        insights: insights,
        dismissals: dismissals,
      );

      entries.failLatest = true;
      await expectLater(
        service.readMatches(now: now),
        throwsA(
          isA<InsightMatchReadException>().having(
            (error) => error.code,
            'code',
            'entries',
          ),
        ),
      );
      entries.failLatest = false;
      insights.failRead = true;
      await expectLater(
        service.readMatches(now: now),
        throwsA(
          isA<InsightMatchReadException>().having(
            (error) => error.code,
            'code',
            'insights',
          ),
        ),
      );
      insights.failRead = false;
      dismissals.failRead = true;
      await expectLater(
        service.readMatches(now: now),
        throwsA(
          isA<InsightMatchReadException>().having(
            (error) => error.code,
            'code',
            'visibility',
          ),
        ),
      );
      dismissals.failRead = false;
      insights.failRotation = true;
      await expectLater(
        service.readMatches(now: now),
        throwsA(
          isA<InsightMatchReadException>().having(
            (error) => error.code,
            'code',
            'rotation',
          ),
        ),
      );
    });
  });
}
