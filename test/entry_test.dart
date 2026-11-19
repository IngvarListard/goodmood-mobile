import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';

void main() {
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
    expect(() => entry(sleepMinutes: 1441), throwsArgumentError);
    expect(entry().sleepMinutes, isNull);
  });

  test('future dates are rejected for creation, not for reading', () {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final future = entry(date: tomorrow);
    expect(future.validateForCreation, throwsArgumentError);
    expect(entry(date: DateTime(2000)).validateForCreation, returnsNormally);
  });
}
