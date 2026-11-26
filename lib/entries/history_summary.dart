enum SummaryAxis { mood, energy, anxiety, focus, aggression }

class SummaryDay {
  const SummaryDay(this.date, this.values);

  final DateTime date;
  final Map<SummaryAxis, double> values;
}

class HistorySummary {
  const HistorySummary(this.days);

  final List<SummaryDay> days;

  double? average(SummaryAxis axis) {
    var total = 0.0;
    var count = 0;
    for (final day in days) {
      final value = day.values[axis];
      if (value != null) {
        total += value;
        count++;
      }
    }
    return count == 0 ? null : total / count;
  }
}
