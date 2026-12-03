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
}
