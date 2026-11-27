enum StateLabel { mixed, anxiety, uplift, low, neutral, steady }

class Entry {
  Entry({
    required DateTime date,
    required this.mood,
    required this.energy,
    required this.anxiety,
    this.focus,
    this.aggression,
    this.sleepMinutes,
    this.note,
    this.stateLabel,
  }) : date = DateTime(date.year, date.month, date.day) {
    for (final value in [mood, energy, anxiety, focus, aggression]) {
      if (value != null && (value < 0 || value > 10)) {
        throw ArgumentError.value(value, 'score', 'must be between 0 and 10');
      }
    }
    if (sleepMinutes != null && sleepMinutes! < 0) {
      throw ArgumentError.value(sleepMinutes, 'sleepMinutes', 'must be nonnegative');
    }
  }

  final DateTime date;
  final int mood;
  final int? energy;
  final int? anxiety;
  final int? focus;
  final int? aggression;
  final int? sleepMinutes;
  final String? note;
  final StateLabel? stateLabel;

  void validateForCreation() {
    if (energy == null || anxiety == null) {
      throw ArgumentError('energy and anxiety are required for creation');
    }
    if (sleepMinutes != null && sleepMinutes! > 1440) {
      throw ArgumentError.value(sleepMinutes, 'sleepMinutes', 'must not exceed 1440');
    }
    final today = DateTime.now();
    if (date.isAfter(DateTime(today.year, today.month, today.day))) {
      throw ArgumentError.value(date, 'date', 'must not be in the future');
    }
  }
}

class SavedEntry {
  const SavedEntry({
    required this.id,
    required this.createdAt,
    this.historicalCreatedAt,
    required this.entry,
  });

  final int id;
  final DateTime? createdAt;
  final String? historicalCreatedAt;
  final Entry entry;
}
