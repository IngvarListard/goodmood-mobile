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

int? _contribution(DiaryScale scale, int value) =>
    switch (scale.contribution) {
      ScaleContribution.direct => value,
      ScaleContribution.reverse => 10 - value,
      ScaleContribution.none => null,
    };

class SummaryDay {
  const SummaryDay(this.date, this.values);

  final DateTime date;
  final Map<String, double> values;
}

class HistorySummary {
  const HistorySummary(this.days, {this.scales = const []});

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

  /// The repository supplies only non-deleted entries. Dates are local
  /// calendar dates, so constructing each day also handles DST boundaries.
  static HistorySummary calculate({
    required int days,
    required DateTime through,
    required Iterable<({DateTime date, Map<String, int> ratings})> entries,
    required List<DiaryScale> scales,
  }) {
    if (days != 3 && days != 7 && days != 30) {
      throw ArgumentError.value(days, 'days', 'must be 3, 7 or 30');
    }
    final byDate = <DateTime, Map<String, _Mean>>{
      for (var i = days - 1; i >= 0; i--)
        DateTime(through.year, through.month, through.day - i): {},
    };
    final byId = {for (final scale in scales) scale.id: scale};
    for (final entry in entries) {
      final daily = byDate[entry.date];
      if (daily == null) continue;
      var scoreTotal = 0;
      var scoreCount = 0;
      for (final MapEntry(key: id, value: raw) in entry.ratings.entries) {
        final scale = byId[id];
        if (scale == null) continue;
        (daily[id] ??= _Mean()).add(raw);
        final value = _contribution(scale, raw);
        if (value == null) continue;
        scoreTotal += value;
        scoreCount++;
      }
      if (scoreCount != 0) {
        (daily[summaryScaleId] ??= _Mean()).add(scoreTotal / scoreCount);
      }
    }
    return HistorySummary([
      for (final MapEntry(key: date, value: means) in byDate.entries)
        SummaryDay(date, {
          for (final item in means.entries) item.key: item.value.value,
        }),
    ], scales: List.unmodifiable(scales));
  }

  final List<SummaryDay> days;
  final List<DiaryScale> scales;

  double? average(String scaleId) {
    var total = 0.0;
    var count = 0;
    for (final day in days) {
      final value = day.values[scaleId];
      if (value != null) {
        total += value;
        count++;
      }
    }
    return count == 0 ? null : total / count;
  }
}
