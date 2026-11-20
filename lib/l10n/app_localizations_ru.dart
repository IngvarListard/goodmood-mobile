// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'GoodMood';

  @override
  String get history => 'Дневник';

  @override
  String get newEntry => 'Новая запись';

  @override
  String get empty => 'Записей пока нет.';

  @override
  String get date => 'Дата';

  @override
  String get mood => 'Настроение';

  @override
  String get energy => 'Энергия';

  @override
  String get anxiety => 'Тревога';

  @override
  String get focus => 'Фокус';

  @override
  String get aggression => 'Агрессия';

  @override
  String get sleep => 'Сон';

  @override
  String sleepDuration(int hours, int minutes) {
    return '$hours ч $minutes мин';
  }

  @override
  String get hours => 'Часы';

  @override
  String get minutes => 'Минуты';

  @override
  String get note => 'Заметка';

  @override
  String get save => 'Сохранить запись';

  @override
  String get requiredScore => 'Выберите число от 0 до 10';

  @override
  String get optionalScore => 'Введите число от 0 до 10 или оставьте поле пустым';

  @override
  String get invalidSleep => 'Введите 0–24 часа и 0–59 минут, всего не больше 24 часов';

  @override
  String get saveError => 'Не удалось сохранить. Введённые данные остались в форме. Попробуйте снова.';

  @override
  String get historyError => 'Не удалось открыть или прочитать дневник. Данные не удалены.';

  @override
  String get retry => 'Повторить';

  @override
  String get discardTitle => 'Отбросить запись?';

  @override
  String get discardMessage => 'Несохранённые данные будут потеряны.';

  @override
  String get keepEditing => 'Продолжить ввод';

  @override
  String get discard => 'Отбросить';

  @override
  String get added => 'Добавлено';

  @override
  String get today => 'Сегодня';

  @override
  String get yesterday => 'Вчера';

  @override
  String get loadMore => 'Загрузить ещё';

  @override
  String get detail => 'Запись';

  @override
  String get futureDate => 'Выберите сегодняшнюю или прошедшую дату.';

  @override
  String get saveUnknown => 'Не удалось подтвердить, сохранена ли запись. Проверьте историю, прежде чем закрыть форму. Повторное сохранение отключено.';

  @override
  String get scoreUnset => 'Не выбрано';

  @override
  String get checkHistory => 'Проверить историю';

  @override
  String get historySubtitle => 'Твои записи — в твоём ритме';

  @override
  String get formTitle => 'Как ты сейчас?';

  @override
  String get formSubtitle => 'Настроение, энергия и тревога обязательны. Остальное — по желанию.';

  @override
  String get noteHint => 'Что хочется запомнить?';
}
