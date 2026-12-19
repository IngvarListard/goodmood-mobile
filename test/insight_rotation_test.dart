import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';

import 'support/insight_fakes.dart';

SavedEntry _entryFor(DateTime day, {int id = 1}) => makeEntry(
  id: id,
  date: day,
  minute: 9 * 60 + 40,
  ratings: const {'mood': 6, 'energy': 4},
);

void main() {
  const mood = InsightCondition('mood', 5, 7);
  const energy = InsightCondition('energy', 3, 7);
  final createdAt = DateTime.utc(2024, 1, 1, 12);

  test('priority: unseen, older shown, more conditions, newer, id', () async {
    final day = DateTime(2024, 4, 10);
    final entries = FakeEntryStore()..latest = _entryFor(day);
    final insights = FakeInsightStore([
      makeInsight(id: 1, conditions: const [mood], createdAt: createdAt),
      makeInsight(
        id: 2,
        conditions: const [mood, energy],
        createdAt: createdAt,
      ),
      makeInsight(
        id: 3,
        conditions: const [mood, energy],
        createdAt: createdAt.add(const Duration(days: 1)),
      ),
      makeInsight(
        id: 4,
        conditions: const [mood, energy],
        createdAt: createdAt.add(const Duration(days: 1)),
      ),
      makeInsight(
        id: 5,
        conditions: const [mood, energy],
        createdAt: createdAt.add(const Duration(days: 2)),
      ),
    ]);
    insights.rotation['2024-04-01'] = 5;
    insights.rotation['2024-04-02'] = 3;

    final service = makeService(
      entries: entries,
      insights: insights,
      dismissals: FakeDismissalStore(),
    );
    final result = await service.readMatches(now: DateTime(2024, 4, 10, 10));
    // Unseen come first (4 then 2, then 1 with fewer conditions); shown follow
    // by older first-shown day (5 on Apr 1, then 3 on Apr 2).
    expect(result.exact.map((item) => item.insight.id), [4, 2, 1, 5, 3]);
  });

  test('never first comes before older shown and older shown first', () async {
    final day = DateTime(2024, 4, 10);
    final entries = FakeEntryStore()..latest = _entryFor(day);
    final insights = FakeInsightStore([
      makeInsight(id: 1, conditions: const [mood], createdAt: createdAt),
      makeInsight(id: 2, conditions: const [mood], createdAt: createdAt),
      makeInsight(id: 3, conditions: const [mood], createdAt: createdAt),
    ]);
    insights.rotation['2024-04-08'] = 1;
    insights.rotation['2024-04-09'] = 2;

    final service = makeService(
      entries: entries,
      insights: insights,
      dismissals: FakeDismissalStore(),
    );
    final result = await service.readMatches(now: DateTime(2024, 4, 10, 10));
    expect(result.exact.map((item) => item.insight.id), [3, 1, 2]);
  });

  test('same day stays stable after actual first card is recorded', () async {
    final day = DateTime(2024, 4, 10);
    final entries = FakeEntryStore()..latest = _entryFor(day);
    final insights = FakeInsightStore([
      makeInsight(id: 1, conditions: const [mood], createdAt: createdAt),
      makeInsight(id: 2, conditions: const [mood], createdAt: createdAt),
    ]);
    final service = makeService(
      entries: entries,
      insights: insights,
      dismissals: FakeDismissalStore(),
    );
    final now = DateTime(2024, 4, 10, 10);
    final first = await service.readMatches(now: now);
    expect(first.exact.map((item) => item.insight.id), [1, 2]);
    expect(first.shouldRecordFirstShown, isTrue);
    expect(first.pinnedFirstId, isNull);
    expect(insights.recordCalls, 0);

    await service.recordFirstShown(1, now);
    expect(insights.recordCalls, 1);
    final second = await service.readMatches(now: now);
    expect(second.exact.map((item) => item.insight.id), [1, 2]);
    expect(second.firstRecordedId, 1);
    expect(second.pinnedFirstId, 1);
    expect(second.shouldRecordFirstShown, isFalse);

    // Opening the list, rebuilding or checking in background must not write.
    await service.readMatches(now: now, includeNear: true);
    await service.readMatches(now: now, includeNear: true);
    expect(insights.recordCalls, 1);
  });

  test('rotation advances on the next day and follows shown recency', () async {
    final day1 = DateTime(2024, 4, 10);
    final entries = FakeEntryStore()..latest = _entryFor(day1);
    final insights = FakeInsightStore([
      makeInsight(id: 1, conditions: const [mood], createdAt: createdAt),
      makeInsight(id: 2, conditions: const [mood], createdAt: createdAt),
    ]);
    final service = makeService(
      entries: entries,
      insights: insights,
      dismissals: FakeDismissalStore(),
    );

    final day1Now = DateTime(2024, 4, 10, 10);
    expect(
      (await service.readMatches(now: day1Now)).exact
          .map((item) => item.insight.id),
      [1, 2],
    );
    await service.recordFirstShown(1, day1Now);

    final day2 = DateTime(2024, 4, 11);
    entries.latest = _entryFor(day2, id: 2);
    final day2Now = DateTime(2024, 4, 11, 10);
    final rotated = await service.readMatches(now: day2Now);
    expect(rotated.exact.map((item) => item.insight.id), [2, 1]);
    await service.recordFirstShown(2, day2Now);

    final day3 = DateTime(2024, 4, 12);
    entries.latest = _entryFor(day3, id: 3);
    final day3Now = DateTime(2024, 4, 12, 10);
    final rotatedBack = await service.readMatches(now: day3Now);
    expect(rotatedBack.exact.map((item) => item.insight.id), [1, 2]);
  });

  test('recorded first row is immutable for the day', () async {
    final day = DateTime(2024, 4, 10);
    final entries = FakeEntryStore()..latest = _entryFor(day);
    final insights = FakeInsightStore([
      makeInsight(id: 1, conditions: const [mood], createdAt: createdAt),
      makeInsight(id: 2, conditions: const [mood], createdAt: createdAt),
    ]);
    final service = makeService(
      entries: entries,
      insights: insights,
      dismissals: FakeDismissalStore(),
    );
    final now = DateTime(2024, 4, 10, 10);
    await service.recordFirstShown(1, now);
    await service.recordFirstShown(2, now);
    expect(insights.rotation['2024-04-10'], 1);
    final result = await service.readMatches(now: now);
    expect(result.pinnedFirstId, 1);
    expect(result.exact.map((item) => item.insight.id), [1, 2]);
  });

  test('stale pinned row is ignored without being replaced', () async {
    final day = DateTime(2024, 4, 10);
    final entries = FakeEntryStore()..latest = _entryFor(day);
    final insights = FakeInsightStore([
      makeInsight(id: 1, conditions: const [mood], createdAt: createdAt),
      makeInsight(id: 2, conditions: const [mood], createdAt: createdAt),
    ]);
    insights.rotation['2024-04-10'] = 1;
    insights.items.removeAt(0); // insight 1 is no longer an exact candidate

    final service = makeService(
      entries: entries,
      insights: insights,
      dismissals: FakeDismissalStore(),
    );
    final now = DateTime(2024, 4, 10, 10);
    final result = await service.readMatches(now: now);
    expect(result.firstRecordedId, 1);
    expect(result.pinnedFirstId, isNull);
    expect(result.exact.map((item) => item.insight.id), [2]);
    expect(result.shouldRecordFirstShown, isFalse);
    await service.recordFirstShown(2, now);
    expect(insights.rotation['2024-04-10'], 1);
  });

  test(
    'hides and undo do not change exact order or first-shown state',
    () async {
      final day = DateTime(2024, 4, 10);
      final entries = FakeEntryStore()..latest = _entryFor(day);
      final insights = FakeInsightStore([
        makeInsight(id: 1, conditions: const [mood], createdAt: createdAt),
        makeInsight(id: 2, conditions: const [mood], createdAt: createdAt),
        makeInsight(id: 3, conditions: const [mood], createdAt: createdAt),
      ]);
      final dismissals = FakeDismissalStore();
      final service = makeService(
        entries: entries,
        insights: insights,
        dismissals: dismissals,
      );
      final now = DateTime(2024, 4, 10, 10);

      await service.hideCard(1, now);
      final hidden = await service.readMatches(now: now);
      expect(hidden.exact.map((item) => item.insight.id), [1, 2, 3]);
      expect(hidden.visibleExact.map((item) => item.insight.id), [2, 3]);
      expect(hidden.shouldRecordFirstShown, isTrue);

      await service.hideBlock(now);
      final blocked = await service.readMatches(now: now);
      expect(blocked.visibleExact, isEmpty);
      expect(blocked.shouldRecordFirstShown, isFalse);

      await service.unhideBlock(now);
      await service.unhideCard(1, now);
      final restored = await service.readMatches(now: now);
      expect(restored.visibleExact.map((item) => item.insight.id), [1, 2, 3]);
      expect(insights.recordCalls, 0);
    },
  );

  test('near order is stable and independent of rotation', () async {
    final day = DateTime(2024, 4, 10);
    final entries = FakeEntryStore()..latest = _entryFor(day);
    final insights = FakeInsightStore([
      // mood=6 exact is ignored; near: energy=4 is 1 below 5-8
      makeInsight(
        id: 1,
        conditions: const [mood, InsightCondition('energy', 5, 8)],
        createdAt: createdAt,
      ),
      makeInsight(
        id: 2,
        conditions: const [mood, InsightCondition('energy', 5, 8)],
        createdAt: createdAt,
      ),
      makeInsight(
        id: 3,
        conditions: const [mood, InsightCondition('energy', 5, 8)],
        createdAt: createdAt.add(const Duration(days: 1)),
      ),
    ]);
    insights.rotation['2024-04-09'] = 1;
    final service = makeService(
      entries: entries,
      insights: insights,
      dismissals: FakeDismissalStore(),
    );
    final first = await service.readMatches(
      now: DateTime(2024, 4, 10, 10),
      includeNear: true,
    );
    expect(first.near.map((item) => item.insight.id), [3, 1, 2]);
    await service.readMatches(
      now: DateTime(2024, 4, 10, 11),
      includeNear: true,
    );
    final second = await service.readMatches(
      now: DateTime(2024, 4, 10, 11),
      includeNear: true,
    );
    expect(second.near.map((item) => item.insight.id), [3, 1, 2]);
  });

  test('restart and other day keep only matching-day hides', () async {
    final day1 = DateTime(2024, 4, 10);
    final entries = FakeEntryStore()..latest = _entryFor(day1);
    final insights = FakeInsightStore([
      makeInsight(id: 1, conditions: const [mood], createdAt: createdAt),
      makeInsight(id: 2, conditions: const [mood], createdAt: createdAt),
    ]);
    final dismissals = FakeDismissalStore();
    final service = makeService(
      entries: entries,
      insights: insights,
      dismissals: dismissals,
    );
    await service.hideCard(1, DateTime(2024, 4, 10, 10));

    // A new service instance represents restart / same copied database.
    final restarted = makeService(
      entries: entries,
      insights: insights,
      dismissals: dismissals,
    );
    final sameDay = await restarted.readMatches(now: DateTime(2024, 4, 10, 18));
    expect(sameDay.hiddenCardIds, {1});
    expect(sameDay.visibleExact.map((item) => item.insight.id), [2]);

    final day2 = DateTime(2024, 4, 11);
    entries.latest = _entryFor(day2, id: 2);
    final otherDay = await restarted.readMatches(
      now: DateTime(2024, 4, 11, 10),
    );
    expect(otherDay.hiddenCardIds, isEmpty);
    expect(otherDay.visibleExact.map((item) => item.insight.id), [1, 2]);
  });
}
