import 'dart:collection';

import '../scales/diary_scale.dart';

class _Mean {
  double total = 0;
  int count = 0;

  void add(num value) {
    total += value;
    count++;
  }

  double get value => total / count;
}

int? _contribution(DiaryScale scale, int value) => switch (scale.contribution) {
  ScaleContribution.direct => value,
  ScaleContribution.reverse => 10 - value,
  ScaleContribution.none => null,
};

/// An inclusive window of civil dates. UTC is used only for day arithmetic,
/// not to convert the input instant or determine which day it belongs to.
class SummaryWindow {
  factory SummaryWindow({required int days, required DateTime through}) {
    if (through.year < 1 || through.year > 9999) {
      throw ArgumentError.value(through, 'through', 'must be in years 1–9999');
    }
    final end = _civilUtc(through);
    if (!_fits(days, end)) {
      throw ArgumentError.value(days, 'days', 'must fit the supported calendar');
    }
    final start = end.subtract(Duration(days: days - 1));
    return SummaryWindow._(
      days,
      start,
      _calendarDate(start),
      _calendarDate(end),
    );
  }

  const SummaryWindow._(this.days, this._startUtc, this.start, this.through);

  static final _earliestUtc = DateTime.utc(1);
  static final DateTime earliestDate = _calendarDate(_earliestUtc);

  static bool supports(int days, DateTime through) =>
      through.year >= 1 &&
      through.year <= 9999 &&
      _fits(days, _civilUtc(through));

  static bool _fits(int days, DateTime end) =>
      days > 0 && days <= end.difference(_earliestUtc).inDays + 1;

  static DateTime _civilUtc(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  static DateTime _calendarDate(DateTime date) {
    final local = DateTime(date.year, date.month, date.day);
    // Some historical offset changes skipped an entire date in local time.
    return local.day == date.day ? local : date;
  }

  final int days;
  final DateTime _startUtc;
  final DateTime start;
  final DateTime through;

  DateTime dateAt(int index) {
    RangeError.checkValidIndex(index, this, 'index', days);
    if (index == 0) return start;
    if (index == days - 1) return through;
    return _calendarDate(_startUtc.add(Duration(days: index)));
  }

  /// Returns the index of the civil date, or -1 if outside the window.
  int indexOf(DateTime date) {
    final index = _civilUtc(date).difference(_startUtc).inDays;
    return index >= 0 && index < days ? index : -1;
  }
}

 class SummaryDay {
   const SummaryDay(
     this.date,
     this.values, {
     this.sleepMinutes,
     this.entryCount = 0,
   });
 
   final DateTime date;
   final Map<String, double> values;
   final int? sleepMinutes;
 
   /// Active diary entries on this local calendar date, including entries
   /// without ratings or sleep.
   final int entryCount;
 }
 
 class _Daily {
   Map<String, _Mean>? ratings;
   int? sleepMinutes;
   int entryCount = 0;
 }
 
 class _SummaryDays extends ListBase<SummaryDay> {
   _SummaryDays(this.window, this.recorded, this.entryCounts);
 
   final SummaryWindow window;
   final Map<int, SummaryDay> recorded;
   final Map<int, int> entryCounts;

  @override
  int get length => window.days;

  @override
  set length(int value) => throw UnsupportedError('Summary days are read-only');

   @override
   SummaryDay operator [](int index) =>
       recorded[index] ??
       SummaryDay(
         window.dateAt(index),
         const {},
         entryCount: entryCounts[index] ?? 0,
       );

  @override
  void operator []=(int index, SummaryDay value) =>
      throw UnsupportedError('Summary days are read-only');
}

 class HistorySummary {
   HistorySummary._(
     SummaryWindow window,
      Map<int, SummaryDay> recorded,
      Map<int, int> entryCounts,
      this.scales,
      this.averageSleepMinutes,
    )
    : days = _SummaryDays(window, recorded, entryCounts),
      recordedDays = recorded.values;

  /// Scores present participating ratings using the current formula, including
  /// historical ratings of disabled scales. Null means there are no inputs.
  static double? scoreEntry(
    Map<String, int> ratings,
    Iterable<DiaryScale> scales,
  ) {
    var total = 0;
    var count = 0;
    for (final scale in scales) {
      final raw = ratings[scale.id];
      if (raw == null) continue;
      final value = _contribution(scale, raw);
      if (value == null) continue;
      total += value;
      count++;
    }
    return count == 0 ? null : total / count;
  }

  static HistorySummary calculate({
    required int days,
    required DateTime through,
    required Iterable<({DateTime date, Map<String, int> ratings})> entries,
     required List<DiaryScale> scales,
     Iterable<({DateTime date, int sleepMinutes})> sleepEntries = const [],
   }) => HistorySummary.fromWindow(
     window: SummaryWindow(days: days, through: through),
     entries: entries,
     scales: scales,
     sleepEntries: sleepEntries,
  );

  /// The repository supplies only active (non-deleted) entries. Every active
  /// entry appears once in [entries], including entries without ratings or
  /// sleep; [sleepEntries] contributes sleep data and never adds entry counts.
  factory HistorySummary.fromWindow({
    required SummaryWindow window,
    required Iterable<({DateTime date, Map<String, int> ratings})> entries,
     required List<DiaryScale> scales,
     Iterable<({DateTime date, int sleepMinutes})> sleepEntries = const [],
   }) {
    final byIndex = <int, _Daily>{};
     final byId = {for (final scale in scales) scale.id: scale};
     for (final entry in entries) {
       final index = window.indexOf(entry.date);
       if (index == -1) continue;
       final entryDaily = byIndex.putIfAbsent(index, _Daily.new);
       entryDaily.entryCount++;
       Map<String, _Mean>? daily;
       var scoreTotal = 0;
       var scoreCount = 0;
       for (final MapEntry(key: id, value: raw) in entry.ratings.entries) {
         final scale = byId[id];
         if (scale == null) continue;
          daily ??= (entryDaily.ratings ??= {});
         (daily[id] ??= _Mean()).add(raw);
         final value = _contribution(scale, raw);
         if (value == null) continue;
         scoreTotal += value;
         scoreCount++;
       }
       if (scoreCount != 0) {
         (daily![summaryScaleId] ??= _Mean()).add(scoreTotal / scoreCount);
       }
     }
     var sleepTotal = 0;
     var sleepDays = 0;
     for (final entry in sleepEntries) {
       final index = window.indexOf(entry.date);
       if (index == -1) continue;
       final daily = byIndex.putIfAbsent(index, _Daily.new);
       final previous = daily.sleepMinutes;
       if (previous == null) sleepDays++;
       daily.sleepMinutes = (previous ?? 0) + entry.sleepMinutes;
       sleepTotal += entry.sleepMinutes;
     }
     final indices = byIndex.keys.toList()..sort();
     final recorded = <int, SummaryDay>{};
     final entryCounts = <int, int>{};
     for (final index in indices) {
       final daily = byIndex[index]!;
       if (daily.entryCount != 0) entryCounts[index] = daily.entryCount;
       final ratings = daily.ratings;
       if (ratings == null && daily.sleepMinutes == null) continue;
       recorded[index] = SummaryDay(
         window.dateAt(index),
         ratings == null
             ? const {}
             : Map.unmodifiable({
                 for (final item in ratings.entries)
                   item.key: item.value.value,
               }),
         sleepMinutes: daily.sleepMinutes,
         entryCount: daily.entryCount,
       );
     }
     return HistorySummary._(
       window,
       recorded,
       entryCounts,
       List.unmodifiable(scales),
       sleepDays == 0 ? null : (sleepTotal + sleepDays ~/ 2) ~/ sleepDays,
     );
  }

   final List<SummaryDay> days;
 
   /// Days with ratings or sleep, in ascending civil-date order.
   final Iterable<SummaryDay> recordedDays;
 
   final List<DiaryScale> scales;
 
   /// Mean over days with sleep, rounded to the nearest minute, half up.
   final int? averageSleepMinutes;

  double? average(String scaleId) {
    var total = 0.0;
    var count = 0;
    for (final day in recordedDays) {
      final value = day.values[scaleId];
      if (value != null) {
        total += value;
        count++;
      }
    }
    return count == 0 ? null : total / count;
  }
}
