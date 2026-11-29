import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';

void main() {
  test('event time and historical period preserve only valid values', () {
    Entry make(int? minute, String? period) => Entry(
      date: DateTime(2020), mood: 5, energy: 5, anxiety: 5,
      eventMinuteOfDay: minute, historicalEventPeriod: period,
    );
    expect(make(null, null).eventMinuteOfDay, isNull);
    expect(make(0, 'morning').eventMinuteOfDay, 0);
    expect(make(1439, 'evening').historicalEventPeriod, 'evening');
    expect(make(500, 'day').historicalEventPeriod, 'day');
    expect(() => make(-1, null), throwsArgumentError);
    expect(() => make(1440, null), throwsArgumentError);
    expect(() => make(null, 'night'), throwsArgumentError);
  });

  Entry entry({DateTime? date, int mood = 0, int? focus, int? sleepMinutes}) =>
      Entry(
        date: date ?? DateTime(2020),
        mood: mood,
        energy: 10,
        anxiety: 5,
        focus: focus,
        sleepMinutes: sleepMinutes,
      );

  test('scores and sleep accept boundaries and reject out of range', () {
    expect(entry(focus: 0, sleepMinutes: 0).focus, 0);
    expect(entry(sleepMinutes: 1440).sleepMinutes, 1440);
    expect(() => entry(mood: -1), throwsArgumentError);
    expect(() => entry(focus: 11), throwsArgumentError);
    expect(() => entry(sleepMinutes: -1), throwsArgumentError);
    expect(entry(sleepMinutes: 1441).sleepMinutes, 1441);
    expect(entry(sleepMinutes: 1441).validateForCreation, throwsArgumentError);
    expect(entry().sleepMinutes, isNull);
  });

  test('historical missing core scores cannot be used for creation', () {
    final historical = Entry(date: DateTime(2020), mood: 5, energy: null, anxiety: null);
    expect(historical.energy, isNull);
    expect(historical.anxiety, isNull);
    expect(historical.validateForCreation, throwsArgumentError);
  });

  test('future dates are rejected for creation, not for reading', () {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final future = entry(date: tomorrow);
    expect(future.validateForCreation, throwsArgumentError);
    expect(entry(date: DateTime(2000)).validateForCreation, returnsNormally);
  });
}
