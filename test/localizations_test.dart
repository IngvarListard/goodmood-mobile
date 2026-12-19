import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';

void main() {
  final ru = lookupAppLocalizations(const Locale('ru'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('RU trash count uses one/few/many, including 21 and 22', () {
    expect(ru.trashCount(1), '1 запись');
    expect(ru.trashCount(2), '2 записи');
    expect(ru.trashCount(5), '5 записей');
    expect(ru.trashCount(11), '11 записей');
    expect(ru.trashCount(21), '21 запись');
    expect(ru.trashCount(22), '22 записи');
  });

  test('RU activity overflow keeps the real hidden count', () {
    expect(ru.entryActivitiesOverflow(1), '+1');
    expect(ru.entryActivitiesOverflow(2), '+2');
    expect(ru.entryActivitiesOverflow(5), '+5');
    expect(ru.entryActivitiesOverflow(11), '+11');
    expect(ru.entryActivitiesOverflow(21), '+21');
    expect(ru.entryActivitiesOverflow(22), '+22');
  });

  test('EN plural forms stay singular only for one', () {
    expect(en.trashCount(1), '1 entry');
    expect(en.trashCount(2), '2 entries');
    expect(en.trashCount(21), '21 entries');
    expect(en.entryActivitiesOverflow(1), '+1');
    expect(en.entryActivitiesOverflow(2), '+2');
    expect(en.entryActivitiesOverflow(21), '+21');
  });

  test('RU library and search counts use one/few/many', () {
    expect(ru.libraryAssignedCount(1), '1 мысль с подсказкой');
    expect(ru.libraryAssignedCount(2), '2 мысли с подсказкой');
    expect(ru.libraryAssignedCount(5), '5 мыслей с подсказкой');
    expect(ru.libraryAssignedCount(11), '11 мыслей с подсказкой');
    expect(ru.libraryAssignedCount(21), '21 мысль с подсказкой');
    expect(ru.libraryAssignedCount(22), '22 мысли с подсказкой');
    expect(ru.libraryUnassignedCount(11), '11 мыслей без подсказки');
    expect(ru.libraryHelpedCount(1), '1 отметка');
    expect(ru.libraryHelpedCount(2), '2 отметки');
    expect(ru.libraryHelpedCount(5), '5 отметок');
    expect(ru.libraryHelpedCount(21), '21 отметка');
    expect(ru.insightSearchFoundCount(1), 'Найдена 1 мысль');
    expect(ru.insightSearchFoundCount(2), 'Найдено 2 мысли');
    expect(ru.insightSearchFoundCount(5), 'Найдено 5 мыслей');
    expect(ru.insightSearchFoundCount(11), 'Найдено 11 мыслей');
    expect(ru.insightSearchFoundCount(21), 'Найдена 21 мысль');
    expect(ru.insightSearchFoundCount(22), 'Найдено 22 мысли');
  });

  test('EN library and search counts stay singular only for one', () {
    expect(en.libraryAssignedCount(1), '1 thought with cue');
    expect(en.libraryAssignedCount(2), '2 thoughts with cue');
    expect(en.libraryAssignedCount(21), '21 thoughts with cue');
    expect(en.libraryUnassignedCount(1), '1 thought without cue');
    expect(en.libraryUnassignedCount(2), '2 thoughts without cue');
    expect(en.libraryHelpedCount(1), '1 mark');
    expect(en.libraryHelpedCount(2), '2 marks');
    expect(en.insightSearchFoundCount(1), '1 thought found');
    expect(en.insightSearchFoundCount(2), '2 thoughts found');
    expect(en.insightSearchFoundCount(21), '21 thoughts found');
  });

  test('condition placeholders render with scale names and ranges', () {
    expect(ru.conditionRangeText(0, 3), 'от 0 до 3');
    expect(en.conditionRangeText(4, 6), 'from 4 to 6');
    expect(
      ru.conditionSkippedOne('Сон'),
      'Шкала «Сон» не указана — условие не добавлено.',
    );
    expect(
      en.conditionSkippedMany('Sleep, Focus'),
      'Not rated: Sleep, Focus — no conditions added.',
    );
    expect(ru.libraryTrashBadgeSemantics(3), 'Корзина, мыслей: 3');
    expect(en.libraryUpdatedOn('Dec 19'), 'Updated Dec 19');
  });

  test('summary sleep uses localized units and keeps zero-padded minutes', () {
    expect(en.summarySleep, 'Sleep');
    expect(ru.summarySleep, 'Сон');
    expect(en.summarySleepDuration(7, '05'), '7 h 05 min');
    expect(ru.summarySleepDuration(7, '05'), '7 ч 05 мин');
    expect(en.summarySleepDuration(0, '00'), '0 h 00 min');
    expect(ru.summarySleepDuration(0, '00'), '0 ч 00 мин');
  });

  test('matching placeholders render reason and basis text', () {
    expect(en.carouselBasis('14:00'), 'Basis — latest entry: 14:00');
    expect(ru.matchBasisLatest('14:00'), 'Последняя запись · 14:00');
    expect(ru.matchConditionInside('Сон', 7, 4, 6), 'Сон 7 (4–6)');
    expect(
      en.matchConditionOutside('Sleep', 3, 4, 6, 1),
      'Sleep 3 outside 4–6 · by 1',
    );
    expect(en.matchConditionMissing('Focus'), 'Focus — no score');
  });
}
