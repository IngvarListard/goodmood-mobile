import 'entry.dart';

class StatePeriod {
  const StatePeriod({
    required this.id,
    required this.start,
    required this.end,
    required this.label,
  });

  final int id;
  final DateTime start;
  final DateTime? end;
  final StateLabel label;
}

class PeriodConflict implements Exception {
  const PeriodConflict();
}

abstract interface class PeriodStore {
  Future<List<StatePeriod>> readPeriods();
  Future<void> createPeriod(DateTime start, DateTime end, StateLabel label);
  Future<void> updatePeriod(
    int id,
    DateTime start,
    DateTime end,
    StateLabel label,
  );
  Future<StatePeriod?> readCurrentPeriod();
  Future<DateTime?> readSuggestedPeriodStart(StateLabel label, DateTime today);
  Future<void> startPeriod(DateTime start, StateLabel label);
  Future<void> switchPeriod(int currentId, DateTime start, StateLabel label);
  Future<void> finishPeriod(int currentId, DateTime end);
  Future<void> restorePeriod(StatePeriod period);
  Future<void> deletePeriod(int id);
}
