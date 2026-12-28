import '../scales/diary_scale.dart';
import 'entry.dart';
import 'entry_repository.dart';
import 'history_summary.dart';

/// One active entry in a day review, without inventing a missing event time.
///
/// An exact minute exists only when [Entry.eventMinuteOfDay] is non-null.
/// Approximate historical periods stay approximate: they never fill a minute
/// and never place an entry into the chronological timeline or graph.
class DayReviewEntry {
  const DayReviewEntry(this.saved);

  final SavedEntry saved;

  int get id => saved.id;
  Entry get entry => saved.entry;

  /// Trusted local wall-clock minute (0–1439), or null when unknown.
  int? get eventMinuteOfDay => entry.eventMinuteOfDay;

  /// Original historical period (`morning`, `day`, `evening`), retained as
  /// stored even when an exact minute also exists.
  String? get historicalEventPeriod => entry.historicalEventPeriod;

  bool get hasExactTime => eventMinuteOfDay != null;

  bool get hasApproximatePeriod =>
      eventMinuteOfDay == null && historicalEventPeriod != null;

  bool get hasUnknownTime =>
      eventMinuteOfDay == null && historicalEventPeriod == null;

  int? rating(String scaleId) => entry.ratings[scaleId];
}

/// Why [DayScaleStats.delta] is present or missing.
enum DayDeltaStatus {
  /// The scale has no ratings on this day.
  noRatings,

  /// The scale has one rating; one point has no range or change.
  singleRating,

  /// At least two ratings and every rated entry has an exact event minute.
  /// The delta may be zero.
  exactOrder,

  /// At least two ratings, but a rated entry lacks an exact event minute, so
  /// the first and last positions cannot be established without guessing.
  ambiguousTime,
}

/// Statistics for one requested scale over all non-empty ratings of the day.
///
/// Values are raw ratings for diary scales and projected per-entry State
/// scores for [summaryScaleId]. Missing ratings are skipped, never replaced by
/// zero. A present zero stays zero in every statistic.
class DayScaleStats {
  const DayScaleStats({
    required this.scaleId,
    required this.count,
    required this.minimum,
    required this.mean,
    required this.maximum,
    required this.range,
    required this.delta,
    required this.deltaStatus,
  });

  final String scaleId;
  final int count;
  final num? minimum;
  final double? mean;
  final num? maximum;

  /// `maximum - minimum` for two or more ratings; null otherwise.
  final num? range;

  /// Last rating minus first rating in exact-time order. Present only when
  /// [deltaStatus] is [DayDeltaStatus.exactOrder]; zero is retained.
  final num? delta;

  final DayDeltaStatus deltaStatus;

  bool get hasValues => count > 0;
}

/// Pure, read-only day review projection for one civil local date.
class DayReviewProjection {
  DayReviewProjection._({
    required this.date,
    required this.timedEntries,
    required this.untimedEntries,
    required this.scaleStats,
  });

  /// Builds a projection from active entries of [date].
  ///
  /// [entries] must contain active entries for the day; deleted entries are
  /// excluded by the repository query. [selectedScaleIds] controls the rows of
  /// [scaleStats], including selected scales with no ratings. [scales] supplies
  /// definitions for the existing [HistorySummary.scoreEntry] State formula
  /// when [summaryScaleId] is requested.
  factory DayReviewProjection.fromEntries({
    required DateTime date,
    required Iterable<SavedEntry> entries,
    required Iterable<String> selectedScaleIds,
    Iterable<DiaryScale> scales = const [],
  }) {
    final day = DateTime(date.year, date.month, date.day);
    final all = [for (final saved in entries) DayReviewEntry(saved)];
    final timed = [
      for (final item in all)
        if (item.hasExactTime) item,
    ]..sort((a, b) {
      final byMinute = a.eventMinuteOfDay!.compareTo(b.eventMinuteOfDay!);
      return byMinute != 0 ? byMinute : a.id.compareTo(b.id);
    });
    final untimed = [
      for (final item in all)
        if (!item.hasExactTime) item,
    ]..sort((a, b) => a.id.compareTo(b.id));

    final definitions = List<DiaryScale>.of(scales);
    final stats = <String, DayScaleStats>{};
    for (final scaleId in selectedScaleIds) {
      stats.putIfAbsent(
        scaleId,
        () => _scaleStats(scaleId, all, definitions),
      );
    }
    return DayReviewProjection._(
      date: day,
      timedEntries: List.unmodifiable(timed),
      untimedEntries: List.unmodifiable(untimed),
      scaleStats: Map.unmodifiable(stats),
    );
  }

  static DayScaleStats _scaleStats(
    String scaleId,
    List<DayReviewEntry> entries,
    List<DiaryScale> definitions,
  ) {
    final values = <({DayReviewEntry entry, num value})>[];
    if (scaleId == summaryScaleId) {
      for (final item in entries) {
        final score = HistorySummary.scoreEntry(item.entry.ratings, definitions);
        if (score != null) values.add((entry: item, value: score));
      }
    } else {
      for (final item in entries) {
        final value = item.entry.ratings[scaleId];
        if (value != null) values.add((entry: item, value: value));
      }
    }
    final count = values.length;
    if (count == 0) {
      return DayScaleStats(
        scaleId: scaleId,
        count: 0,
        minimum: null,
        mean: null,
        maximum: null,
        range: null,
        delta: null,
        deltaStatus: DayDeltaStatus.noRatings,
      );
    }
    var minimum = values.first.value;
    var maximum = values.first.value;
    num total = 0;
    for (final item in values) {
      if (item.value < minimum) minimum = item.value;
      if (item.value > maximum) maximum = item.value;
      total += item.value;
    }
    final mean = total / count;
    if (count == 1) {
      return DayScaleStats(
        scaleId: scaleId,
        count: 1,
        minimum: minimum,
        mean: mean,
        maximum: maximum,
        range: null,
        delta: null,
        deltaStatus: DayDeltaStatus.singleRating,
      );
    }
    final range = maximum - minimum;
    if (values.any((item) => !item.entry.hasExactTime)) {
      return DayScaleStats(
        scaleId: scaleId,
        count: count,
        minimum: minimum,
        mean: mean,
        maximum: maximum,
        range: range,
        delta: null,
        deltaStatus: DayDeltaStatus.ambiguousTime,
      );
    }
    final ordered = List.of(values)
      ..sort((a, b) {
        final byMinute = a.entry.eventMinuteOfDay!.compareTo(
          b.entry.eventMinuteOfDay!,
        );
        return byMinute != 0 ? byMinute : a.entry.id.compareTo(b.entry.id);
      });
    return DayScaleStats(
      scaleId: scaleId,
      count: count,
      minimum: minimum,
      mean: mean,
      maximum: maximum,
      range: range,
      delta: ordered.last.value - ordered.first.value,
      deltaStatus: DayDeltaStatus.exactOrder,
    );
  }

  /// Normalized floating local civil date.
  final DateTime date;

  /// Entries with an exact event minute, ascending by minute then ID.
  final List<DayReviewEntry> timedEntries;

  /// Entries without an exact event minute (approximate period or unknown),
  /// ascending by ID only. They are not chronological and belong to neither
  /// the graph nor the timed timeline.
  final List<DayReviewEntry> untimedEntries;

  /// Requested scales in selection order, including scales with no values.
  final Map<String, DayScaleStats> scaleStats;

  int get entryCount => timedEntries.length + untimedEntries.length;

  bool get isEmpty => entryCount == 0;

  DayScaleStats? statsFor(String scaleId) => scaleStats[scaleId];
}

/// Reads active entries of [date] and builds its day review projection.
Future<DayReviewProjection> loadDayReview({
  required EntryStore store,
  required DateTime date,
  required Iterable<String> selectedScaleIds,
  Iterable<DiaryScale> scales = const [],
}) async {
  final selected = List<String>.of(selectedScaleIds);
  final definitions = List<DiaryScale>.of(scales);
  final entries = await store.readDay(date);
  return DayReviewProjection.fromEntries(
    date: date,
    entries: entries,
    selectedScaleIds: selected,
    scales: definitions,
  );
}
