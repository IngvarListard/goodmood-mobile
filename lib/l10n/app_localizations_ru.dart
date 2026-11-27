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
  String get editEntry => 'Изменить запись';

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
  String get saveChanges => 'Сохранить изменения';

  @override
  String get requiredScore => 'Выберите число от 0 до 10';

  @override
  String get optionalScore =>
      'Введите число от 0 до 10 или оставьте поле пустым';

  @override
  String get invalidSleep =>
      'Введите 0–24 часа и 0–59 минут, всего не больше 24 часов';

  @override
  String get saveError =>
      'Не удалось сохранить. Введённые данные остались в форме. Попробуйте снова.';

  @override
  String get historyError =>
      'Не удалось открыть или прочитать дневник. Данные не удалены.';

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
  String get edit => 'Изменить';

  @override
  String get futureDate => 'Выберите сегодняшнюю или прошедшую дату.';

  @override
  String get saveUnknown =>
      'Не удалось подтвердить, сохранена ли запись. Проверьте историю, прежде чем закрыть форму. Повторное сохранение отключено.';

  @override
  String get scoreUnset => 'Не выбрано';

  @override
  String get checkHistory => 'Проверить историю';

  @override
  String get historySubtitle => 'Твои записи — в твоём ритме';

  @override
  String get formTitle => 'Как ты сейчас?';

  @override
  String get formSubtitle =>
      'Настроение, энергия и тревога обязательны. Остальное — по желанию.';

  @override
  String get noteHint => 'Что хочется запомнить?';

  @override
  String get trash => 'Корзина';

  @override
  String get trashEmpty => 'Корзина пуста.';

  @override
  String trashCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count записи',
      many: '$count записей',
      few: '$count записи',
      one: '1 запись',
    );
    return '$_temp0';
  }

  @override
  String get trashError => 'Не удалось прочитать корзину. Попробуйте снова.';

  @override
  String get cleanupError => 'Не удалось очистить корзину. Попробуйте позже.';

  @override
  String get deleteTitle => 'Переместить запись в корзину?';

  @override
  String get deleteMessage =>
      'Запись можно восстановить в течение 30 дней (720 часов). После этого она будет удалена безвозвратно. Существующие внешние копии не удаляются.';

  @override
  String get cancel => 'Отмена';

  @override
  String get moveToTrash => 'В корзину';

  @override
  String get restore => 'Восстановить';

  @override
  String get mutationError =>
      'Не удалось подтвердить изменение. Проверьте дневник и корзину.';

  @override
  String get settings => 'Настройки';

  @override
  String get language => 'Язык';

  @override
  String get theme => 'Тема';

  @override
  String get system => 'Системная';

  @override
  String get russian => 'Русский';

  @override
  String get english => 'Английский';

  @override
  String get light => 'Светлая';

  @override
  String get dark => 'Тёмная';

  @override
  String get preferencesReadError => 'Не удалось прочитать настройки.';

  @override
  String get preferencesWriteError =>
      'Не удалось сохранить настройки. Прежний выбор остаётся активным.';

  @override
  String get summary => 'Сводка';

  @override
  String get summaryPreview => 'Настроение · 7 дней';

  @override
  String get summaryEmpty => 'Нет данных для выбранных показателей.';

  @override
  String get summarySelect => 'Выберите показатель для сводки.';

  @override
  String get summaryError => 'Не удалось прочитать сводку.';

  @override
  String get summaryAverage => 'Средние';

  @override
  String get summaryDays => 'По дням';

  @override
  String get summaryNoData => 'Нет данных';

  @override
  String summaryWindow(int count) {
    return '$count дней';
  }

  @override
  String get insightsTitle => 'Инсайты';

  @override
  String get feedTitle => 'Лента';

  @override
  String get insightsSubtitle => 'Твои советы себе';

  @override
  String get insightFromYours => 'Из твоих инсайтов';

  @override
  String get insightOpen => 'Открыть инсайт';

  @override
  String get insightHideToday => 'Скрыть на сегодня';

  @override
  String get insightHidden => 'Инсайт скрыт на сегодня';

  @override
  String get insightDismissalError =>
      'Не удалось изменить видимость инсайта. Попробуйте снова.';

  @override
  String get insightNew => 'Новый инсайт';

  @override
  String get insightSave => 'Сохранить';

  @override
  String get insightEdit => 'Изменить инсайт';

  @override
  String get insightAll => 'Все';

  @override
  String get insightProductivity => 'Продуктивность';

  @override
  String get insightCoping => 'Как справляться';

  @override
  String get insightIdentityCategory => 'О себе';

  @override
  String get insightGeneral => 'Общее';

  @override
  String get insightEmpty => 'Инсайтов пока нет. Создай первый инсайт.';

  @override
  String get insightFilterEmpty => 'В этой категории инсайтов нет.';

  @override
  String get insightReadError =>
      'Не удалось прочитать инсайты. Попробуйте снова.';

  @override
  String get insightContext => 'Контекст';

  @override
  String get insightCategory => 'Категория';

  @override
  String get insightAdvice => 'Совет себе';

  @override
  String get insightAddAdvice => 'Добавить совет';

  @override
  String get insightRemoveAdvice => 'Удалить совет';

  @override
  String get insightIdentity => 'Что я понял о себе (необязательно)';

  @override
  String get insightEntry => 'Связанная запись (необязательно)';

  @override
  String get insightChooseEntry => 'Выбрать запись';

  @override
  String get insightRemoveEntry => 'Убрать связь';

  @override
  String get insightEntryUnavailable => 'Связанная запись недоступна.';

  @override
  String get insightEntryError => 'Не удалось прочитать связанную запись.';

  @override
  String get insightEntriesEmpty => 'Больше записей нет.';

  @override
  String get insightRequired => 'Введите текст.';

  @override
  String get insightDiscardTitle => 'Отбросить изменения?';

  @override
  String get insightDeleteTitle => 'Переместить инсайт в корзину?';

  @override
  String get insightDeleteMessage =>
      'Его можно восстановить позже. Связанная запись не будет удалена.';

  @override
  String get insightMutationError =>
      'Не удалось изменить инсайт. Попробуйте снова.';

  @override
  String get insightEntryStateLabel => 'Метка состояния записи (необязательно)';

  @override
  String get insightPeriodLabel => 'Метка периода (необязательно)';

  @override
  String get stateLabel => 'Метка состояния (необязательно)';

  @override
  String get stateNone => 'Без метки';

  @override
  String get stateMixed => 'Смешанное';

  @override
  String get stateAnxiety => 'Тревога';

  @override
  String get stateUplift => 'Подъём';

  @override
  String get stateLow => 'Спад';

  @override
  String get stateNeutral => 'Нейтрально';

  @override
  String get stateSteady => 'Ровно';

  @override
  String get periods => 'Периоды';

  @override
  String get periodAdd => 'Добавить период';

  @override
  String get periodEdit => 'Изменить период';

  @override
  String get periodsEmpty => 'Периодов пока нет. Добавьте период.';

  @override
  String get periodsReadError => 'Не удалось прочитать периоды.';

  @override
  String get periodWriteError =>
      'Не удалось изменить период. Попробуйте снова.';

  @override
  String get periodStart => 'Дата начала';

  @override
  String get periodEnd => 'Дата окончания';

  @override
  String get periodLabel => 'Метка состояния';

  @override
  String get periodInvalid => 'Дата начала не может быть позже даты окончания.';

  @override
  String get periodDelete => 'Удалить период';

  @override
  String get periodDeleteTitle => 'Удалить период?';

  @override
  String get periodDeleteMessage =>
      'Будет удалён только период, записи останутся.';

  @override
  String get periodOngoing => 'Продолжается';

  @override
  String get periodConflict =>
      'Период пересекается с историей. Исправьте историю, чтобы устранить конфликт.';

  @override
  String get periodCurrent => 'Текущий период';

  @override
  String get periodStartQuick => 'Начать период';

  @override
  String get periodSwitch => 'Сменить период';

  @override
  String get periodFinish => 'Завершить сегодня';

  @override
  String get periodRemove => 'Убрать период';

  @override
  String get periodUndo => 'Отменить';

  @override
  String get periodChooseLabel => 'Выберите метку состояния';

  @override
  String get periodOtherDate => 'Выбрать другую дату';

  @override
  String periodFromEntries(String date) {
    return 'По записям: $date';
  }

  @override
  String get periodSuggestionReadError =>
      'Не удалось прочитать подсказку даты.';

  @override
  String get periodReplaceTitle => 'Заменить текущую метку?';

  @override
  String get periodReplaceMessage => 'Дата начала совпадает. Заменить метку?';

  @override
  String get periodReplace => 'Заменить метку';

  @override
  String get periodChanged => 'Период изменён';

  @override
  String get periodRemoved => 'Период убран';

  @override
  String get reminderInsight => 'Инсайт';

  @override
  String get portabilityData => 'Данные';

  @override
  String get portabilityImport => 'Импортировать старый файл';

  @override
  String get portabilityArchive => 'Архив';

  @override
  String get portabilityChoose => 'Выбрать зашифрованный файл';

  @override
  String get portabilityPassword => 'Пароль переноса';

  @override
  String get portabilityOpen => 'Открыть';

  @override
  String get portabilityWarning =>
      'Старая система могла не сохранить историю удалений. Импорт может вернуть удалённые там данные. Продолжайте, только если принимаете этот риск.';

  @override
  String get portabilityConsent => 'Я понимаю и принимаю этот риск';

  @override
  String get portabilityConfirm => 'Импортировать';

  @override
  String get portabilityDone => 'Импорт завершён.';

  @override
  String get portabilityError =>
      'Не удалось выполнить операцию. Перед повторной попыткой проверьте дневник и архив.';

  @override
  String get portabilityInvalidData =>
      'Импорт остановлен: файл содержит неверные или неизвестные данные. Ничего не импортировано.';

  @override
  String get portabilityTransferAuth =>
      'Пароль неверен или файл повреждён. Ничего не импортировано.';

  @override
  String get portabilityTransferVersion =>
      'Эта версия формата переноса не поддерживается. Ничего не импортировано.';

  @override
  String get portabilityConflict =>
      'Импорт заблокирован: запись в источнике изменилась.';

  @override
  String get portabilityDeletedConflict =>
      'Импорт заблокирован: запись была удалена на этом устройстве.';

  @override
  String get portabilityTooLarge =>
      'Файл или текстовое поле превышает допустимый размер. Данные не импортированы.';

  @override
  String get portabilityAuthError =>
      'Требуется подтверждение личности или его срок истёк. Разблокируйте устройство и повторите попытку.';

  @override
  String get portabilitySkipped => 'Уже импортировано';

  @override
  String get portabilityLocked =>
      'Архив закрыт. Подтвердите личность средствами устройства.';

  @override
  String get portabilityUnlock => 'Открыть архив';

  @override
  String get portabilityEmpty => 'В архиве нет записей.';

  @override
  String get portabilityNull => 'Не указано';

  @override
  String get portabilityUnresolved => 'Исходная связь недоступна';

  @override
  String get portabilityDeleted => 'Связанная запись удалена';

  @override
  String get portabilityExcluded => 'Исключено строк без владельца';

  @override
  String get portabilityNegative => 'Отрицательных значений сна';

  @override
  String get portabilityRows => 'Строк';

  @override
  String get portabilityClose => 'Закрыть';

  @override
  String get portabilityMore => 'Показать ещё';

  @override
  String get portabilityUnknown => 'Неизвестно';

  @override
  String get portabilityYes => 'Да';

  @override
  String get portabilityNo => 'Нет';

  @override
  String get backupCreate => 'Создать копию';

  @override
  String get backupRestore => 'Восстановить из копии';

  @override
  String get backupChoose => 'Выбрать и проверить файл копии';

  @override
  String get backupCleartextWarning =>
      'Эта копия не зашифрована и не защищена паролем. Любой, у кого есть файл, сможет прочитать ваши заметки и архив. Храните копию в безопасном месте.';

  @override
  String get backupSave => 'Сохранить копию';

  @override
  String get backupSaved => 'Копия сохранена.';

  @override
  String get backupSummary => 'Содержимое копии';

  @override
  String get backupEntries => 'Записи дневника';

  @override
  String get backupTrash => 'Записи в корзине';

  @override
  String get backupInsights => 'Инсайты';

  @override
  String get backupPeriods => 'Периоды';

  @override
  String get backupArchive => 'Объекты архива';

  @override
  String get backupSafety =>
      'Перед заменой нужна отдельная страховочная копия текущих данных. Выберите другой файл и не перезаписывайте исходную копию.';

  @override
  String get backupSafetySave => 'Сохранить и проверить страховочную копию';

  @override
  String get backupSafetyReady => 'Страховочная копия сохранена и проверена.';

  @override
  String get backupConfirmTitle => 'Заменить все текущие данные?';

  @override
  String get backupConfirmMessage =>
      'Текущие данные будут заменены, а не объединены. Прежняя история удалений может быть неизвестна, в том числе при чистой установке, поэтому удалённые ранее данные могут вернуться. Напоминания будут выключены.';

  @override
  String get backupReplace => 'Заменить данные';

  @override
  String get backupRestored => 'Копия восстановлена.';

  @override
  String get backupReconcileWarning =>
      'Данные восстановлены, но не удалось обновить напоминания. Проверьте системные уведомления и настройки напоминаний.';

  @override
  String get backupInvalid => 'Файл копии некорректен. Данные не изменены.';

  @override
  String get backupVersion =>
      'Эта версия формата копии не поддерживается. Данные не изменены.';

  @override
  String get backupSize =>
      'Размер копии превышает допустимый. Данные не изменены.';

  @override
  String get backupDeleted =>
      'Восстановление заблокировано: копия противоречит удалению на этом устройстве. Данные не изменены.';

  @override
  String get backupChanged =>
      'Текущие данные изменились после создания страховочной копии. Проверьте файл и создайте новую страховочную копию.';

  @override
  String get backupAuth =>
      'Требуется подтверждение личности или оно отменено. Данные не изменены.';

  @override
  String get backupFailure =>
      'Не удалось выполнить операцию. Данные не изменены.';

  @override
  String get backupVerifyFailed =>
      'Не удалось проверить страховочную копию. Данные не изменены.';

  @override
  String get backupDestination =>
      'Выберите новый отдельный файл. Выбранный файл уже существует или является исходной копией. Данные не изменены.';

  @override
  String get backupIo =>
      'Не удалось прочитать или записать выбранный файл. Данные не изменены.';

  @override
  String get backupArchiveError =>
      'Ключ защищённого архива недоступен или архив не удалось открыть. Данные не изменены.';
}
