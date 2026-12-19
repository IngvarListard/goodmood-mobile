import 'dart:math' as math;

import '../entries/entry.dart';
import '../entries/entry_repository.dart';
import 'insight_dismissal.dart';
import 'insight_repository.dart';

/// How long an entry can serve as the basis for matching.
const insightActualDuration = Duration(hours: 24);

/// Local event instant of an entry, or null when its time is unknown.
///
/// Time is never inferred from creation or from a historical period.
DateTime? resolveInsightEventAt(SavedEntry saved) {
  final minute = saved.entry.eventMinuteOfDay;
  if (minute == null) return null;
  final date = saved.entry.date;
  return DateTime(date.year, date.month, date.day, minute ~/ 60, minute % 60);
}

/// Actual entries are from now (inclusive) up to, but not including, 24 hours
/// in the past. Future and exactly 24-hour-old events are stale.
bool isInsightEntryActual(DateTime eventAt, DateTime now) {
  final age = now.difference(eventAt);
  return !age.isNegative && age < insightActualDuration;
}

/// One condition checked against the latest entry's ratings.
class InsightConditionMatch {
  const InsightConditionMatch({
    required this.condition,
    required this.value,
    required this.distance,
  });

  final InsightCondition condition;
  final int? value;

  /// Null when the entry has no rating for the condition's scale.
  final int? distance;

  bool get missing => value == null;
  bool get isInside => distance == 0;
  bool get isOutside => distance != null && distance! > 0;
}

/// Evaluates every condition against [ratings] without substituting missing
/// values. [maxDistance] is null when a rating is missing or there are no
/// conditions.
({List<InsightConditionMatch> matches, int? maxDistance})
evaluateInsightConditions(
  List<InsightCondition> conditions,
  Map<String, int> ratings,
) {
  if (conditions.isEmpty) {
    return (matches: const <InsightConditionMatch>[], maxDistance: null);
  }
  final matches = <InsightConditionMatch>[];
  var maxDistance = 0;
  var missing = false;
  for (final condition in conditions) {
    final value = ratings[condition.scaleId];
    int? distance;
    if (value != null) {
      if (value < condition.from) {
        distance = condition.from - value;
      } else if (value > condition.to) {
        distance = value - condition.to;
      } else {
        distance = 0;
      }
      maxDistance = math.max(maxDistance, distance);
    } else {
      missing = true;
    }
    matches.add(
      InsightConditionMatch(
        condition: condition,
        value: value,
        distance: distance,
      ),
    );
  }
  return (
    matches: List.unmodifiable(matches),
    maxDistance: missing ? null : maxDistance,
  );
}

/// Null when unassigned or when a required rating is missing.
int? insightMatchDistance(
  List<InsightCondition> conditions,
  Map<String, int> ratings,
) => evaluateInsightConditions(conditions, ratings).maxDistance;

enum MatchSourceStatus { ready, noEntry, stale }

enum InsightMatchKind { exact, near }

class InsightMatchBasis {
  const InsightMatchBasis({
    required this.entryId,
    required this.eventAt,
    required this.ratings,
  });

  final int entryId;
  final DateTime eventAt;
  final Map<String, int> ratings;

  DateTime get expiresAt => eventAt.add(insightActualDuration);
}

class InsightMatch {
  const InsightMatch({
    required this.insight,
    required this.kind,
    required this.maxDistance,
    required this.conditions,
  });

  final SavedInsight insight;
  final InsightMatchKind kind;
  final int maxDistance;
  final List<InsightConditionMatch> conditions;
}

/// Snapshot for feed, list and reminder consumers.
class InsightMatches {
  const InsightMatches({
    required this.sourceStatus,
    required this.basis,
    required this.now,
    required this.localDay,
    required this.exact,
    required this.near,
    required this.hiddenCardIds,
    required this.blockHidden,
    required this.firstRecordedId,
    required this.pinnedFirstId,
  });

  final MatchSourceStatus sourceStatus;
  final InsightMatchBasis? basis;
  final DateTime now;
  final DateTime localDay;

  /// All current exact matches in daily rotation order.
  final List<InsightMatch> exact;

  /// Populated only when requested; stable non-rotating order.
  final List<InsightMatch> near;
  final Set<int> hiddenCardIds;
  final bool blockHidden;

  /// Raw `insight_rotation` row for today, if any (may point to a stale or
  /// non-exact insight; the row is immutable for the day).
  final int? firstRecordedId;

  /// Recorded first match only when it is still an exact candidate.
  final int? pinnedFirstId;

  bool get hasSource =>
      sourceStatus == MatchSourceStatus.ready && basis != null;

  DateTime? get expiresAt => basis?.expiresAt;

  /// Exact matches visible in the feed carousel, matches list and reminder.
  List<InsightMatch> get visibleExact {
    if (blockHidden) return const [];
    return [
      for (final match in exact)
        if (!hiddenCardIds.contains(match.insight.id)) match,
    ];
  }

  /// Near matches visible in the matches list (same whole/card hides).
  List<InsightMatch> get visibleNear {
    if (blockHidden) return const [];
    return [
      for (final match in near)
        if (!hiddenCardIds.contains(match.insight.id)) match,
    ];
  }

  bool get carouselAvailable =>
      hasSource && !blockHidden && visibleExact.isNotEmpty;

  /// True only when the first actual carousel display should record the day's
  /// first card. Callers must never use this for list/background checks.
  bool get shouldRecordFirstShown =>
      carouselAvailable && firstRecordedId == null;
}

class InsightMatchReadException implements Exception {
  const InsightMatchReadException(this.code);

  /// Stable code only; never includes personal data.
  final String code;

  @override
  String toString() => 'InsightMatchReadException($code)';
}

/// Shared matching service. Reads are side-effect free; only [recordFirstShown]
/// and hide methods write, and only when an actual UI action calls them.
class InsightMatchService {
  InsightMatchService({
    required this.insights,
    required this.entries,
    required this.dismissals,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final InsightStore insights;
  final EntryStore entries;
  final InsightDismissalStore dismissals;
  final DateTime Function() _clock;

  DateTime _nowOr(DateTime? now) => now ?? _clock();

  Future<InsightMatches> readMatches({
    DateTime? now,
    bool includeNear = false,
  }) async {
    final at = _nowOr(now);
    final local = at.toLocal();
    final localDay = DateTime(local.year, local.month, local.day);

    SavedEntry? latest;
    try {
      latest = await entries.readLatest();
    } catch (_) {
      throw const InsightMatchReadException('entries');
    }

    if (latest == null) {
      return InsightMatches(
        sourceStatus: MatchSourceStatus.noEntry,
        basis: null,
        now: at,
        localDay: localDay,
        exact: const [],
        near: const [],
        hiddenCardIds: const {},
        blockHidden: false,
        firstRecordedId: null,
        pinnedFirstId: null,
      );
    }

    final eventAt = resolveInsightEventAt(latest);
    if (eventAt == null || !isInsightEntryActual(eventAt, at)) {
      return InsightMatches(
        sourceStatus: MatchSourceStatus.stale,
        basis: null,
        now: at,
        localDay: localDay,
        exact: const [],
        near: const [],
        hiddenCardIds: const {},
        blockHidden: false,
        firstRecordedId: null,
        pinnedFirstId: null,
      );
    }

    List<SavedInsight> loadedInsights;
    try {
      loadedInsights = await insights.readInsights();
    } catch (_) {
      throw const InsightMatchReadException('insights');
    }

    Set<int> hiddenCardIds;
    bool blockHidden;
    try {
      hiddenCardIds = await dismissals.readHiddenCards(localDay);
      blockHidden = await dismissals.isHidden(localDay);
    } catch (_) {
      throw const InsightMatchReadException('visibility');
    }

    int? firstRecordedId;
    Map<int, DateTime> lastShown;
    try {
      firstRecordedId = await insights.readFirstInsightId(localDay);
      lastShown = await insights.readLastFirstShownDays();
    } catch (_) {
      throw const InsightMatchReadException('rotation');
    }

    final ratings = latest.entry.ratings;
    final exact = <InsightMatch>[];
    final near = <InsightMatch>[];

    for (final insight in loadedInsights) {
      final evaluation = evaluateInsightConditions(insight.conditions, ratings);
      final distance = evaluation.maxDistance;
      if (distance == null) continue;
      if (distance == 0) {
        exact.add(
          InsightMatch(
            insight: insight,
            kind: InsightMatchKind.exact,
            maxDistance: 0,
            conditions: evaluation.matches,
          ),
        );
      } else if (distance == 1 && includeNear) {
        near.add(
          InsightMatch(
            insight: insight,
            kind: InsightMatchKind.near,
            maxDistance: 1,
            conditions: evaluation.matches,
          ),
        );
      }
    }

    exact.sort(
      (a, b) => _compareDailyPriority(a.insight, b.insight, lastShown),
    );
    int? pinnedFirstId;
    if (firstRecordedId != null) {
      final pinnedIndex = exact.indexWhere(
        (match) => match.insight.id == firstRecordedId,
      );
      if (pinnedIndex >= 0) {
        pinnedFirstId = firstRecordedId;
        final pinned = exact.removeAt(pinnedIndex);
        exact.insert(0, pinned);
      }
    }
    near.sort((a, b) => _compareStablePriority(a.insight, b.insight));

    return InsightMatches(
      sourceStatus: MatchSourceStatus.ready,
      basis: InsightMatchBasis(
        entryId: latest.id,
        eventAt: eventAt,
        ratings: Map.unmodifiable(ratings),
      ),
      now: at,
      localDay: localDay,
      exact: List.unmodifiable(exact),
      near: List.unmodifiable(near),
      hiddenCardIds: Set.unmodifiable(hiddenCardIds),
      blockHidden: blockHidden,
      firstRecordedId: firstRecordedId,
      pinnedFirstId: pinnedFirstId,
    );
  }

  /// Records the card that actually held first place in the feed carousel.
  /// Only call from the actual first carousel display; never from checks,
  /// lists, or background work.
  Future<void> recordFirstShown(int insightId, [DateTime? now]) async {
    final local = _nowOr(now).toLocal();
    final day = DateTime(local.year, local.month, local.day);
    await insights.recordInsightFirstShown(insightId, day);
  }

  Future<void> hideCard(int insightId, [DateTime? now]) async {
    await dismissals.hideCard(insightId, _localDay(_nowOr(now)));
  }

  Future<void> unhideCard(int insightId, [DateTime? now]) async {
    await dismissals.unhideCard(insightId, _localDay(_nowOr(now)));
  }

  Future<void> hideBlock([DateTime? now]) async {
    await dismissals.hide(_localDay(_nowOr(now)));
  }

  Future<void> unhideBlock([DateTime? now]) async {
    await dismissals.unhide(_localDay(_nowOr(now)));
  }

  DateTime _localDay(DateTime value) {
    final local = value.toLocal();
    return DateTime(local.year, local.month, local.day);
  }
}

/// Deterministic daily rotation priority for exact matches.
int compareInsightRotation(
  SavedInsight a,
  SavedInsight b,
  Map<int, DateTime> lastFirstShownDays,
) => _compareDailyPriority(a, b, lastFirstShownDays);

int _compareDailyPriority(
  SavedInsight a,
  SavedInsight b,
  Map<int, DateTime> lastShown,
) {
  final aLast = lastShown[a.id];
  final bLast = lastShown[b.id];
  if (aLast == null && bLast != null) return -1;
  if (aLast != null && bLast == null) return 1;
  if (aLast != null && bLast != null) {
    final byDay = aLast.compareTo(bLast);
    if (byDay != 0) return byDay;
  }
  return _compareStablePriority(a, b);
}

int _compareStablePriority(SavedInsight a, SavedInsight b) {
  final byConditions = b.conditions.length.compareTo(a.conditions.length);
  if (byConditions != 0) return byConditions;
  final byCreated = b.createdAt.compareTo(a.createdAt);
  if (byCreated != 0) return byCreated;
  return a.id.compareTo(b.id);
}

/// Orders exact matches for the current day, pinning the day's first match when
/// it is still exact and hiding nothing here (visibility is a separate step).
List<SavedInsight> orderInsightExactMatches({
  required List<SavedInsight> candidates,
  required int? firstRecordedId,
  required Map<int, DateTime> lastFirstShownDays,
}) {
  final ordered = List<SavedInsight>.of(candidates)
    ..sort((a, b) => _compareDailyPriority(a, b, lastFirstShownDays));
  if (firstRecordedId == null) return ordered;
  final index = ordered.indexWhere((item) => item.id == firstRecordedId);
  if (index < 0) return ordered;
  final pinned = ordered.removeAt(index);
  ordered.insert(0, pinned);
  return ordered;
}
