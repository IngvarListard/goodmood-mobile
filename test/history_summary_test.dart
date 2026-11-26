import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';

void main() {
  test(
    'averages present days equally and keeps zero distinct from absence',
    () {
      final summary = HistorySummary([
        SummaryDay(DateTime(2024, 2, 28), {
          SummaryAxis.mood: 2,
          SummaryAxis.focus: 0,
        }),
        SummaryDay(DateTime(2024, 2, 29), {}),
        SummaryDay(DateTime(2024, 3, 1), {
          SummaryAxis.mood: 8,
          SummaryAxis.energy: 0,
        }),
      ]);

      expect(summary.average(SummaryAxis.mood), 5);
      expect(summary.average(SummaryAxis.focus), 0);
      expect(summary.average(SummaryAxis.energy), 0);
      expect(summary.average(SummaryAxis.aggression), isNull);
      expect(const HistorySummary([]).average(SummaryAxis.mood), isNull);
    },
  );
}
