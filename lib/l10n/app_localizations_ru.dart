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
  String get eventTime => 'Время';

  @override
  String get eventNow => 'Сейчас';

  @override
  String get pastTimeRequired => 'Выберите время для прошедшей даты.';

  @override
  String get futureTime => 'Выберите время не позже текущей минуты.';

  @override
  String get eventMorning => 'Утро · ≈09:00';

  @override
  String get eventDay => 'День · ≈14:00';

  @override
  String get eventEvening => 'Вечер · ≈20:00';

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
  String get entryNext => 'Далее';

  @override
  String get activityTitle => 'Активности';

  @override
  String get activitySearch => 'Поиск по названию';

  @override
  String get activityClearSearch => 'Очистить поиск';

  @override
  String get activitySave => 'Сохранить';

  @override
  String get activitySelected => 'выбрано';

  @override
  String activitySelectionCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Выбрано: $countString';
  }

  @override
  String get activityReadError => 'Не удалось загрузить активности.';

  @override
  String get activityEmpty => 'Пока нет активностей.';

  @override
  String get activityNoResults => 'Ничего не найдено.';

  @override
  String get activityGroupMovement => 'Движение';

  @override
  String get activityGroupSocial => 'Общение';

  @override
  String get activityGroupTasks => 'Дела';

  @override
  String get activityGroupRest => 'Отдых';

  @override
  String get activityWalk => 'Прогулка';

  @override
  String get activityGym => 'Тренировка';

  @override
  String get activityBike => 'Велосипед';

  @override
  String get activityFamily => 'Семья';

  @override
  String get activityFriends => 'Друзья';

  @override
  String get activityMeet => 'Встреча';

  @override
  String get activityWork => 'Работа';

  @override
  String get activityStudy => 'Учёба';

  @override
  String get activityHome => 'Домашние дела';

  @override
  String get activityRead => 'Чтение';

  @override
  String get activityMovie => 'Фильм или сериал';

  @override
  String get activityGames => 'Игры';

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
      'Укажите оценки от 0 до 10 или оставьте поля пустыми.';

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
      one: '$count запись',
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
  String get notifications => 'Уведомления';

  @override
  String get reminderMorning => 'Утро';

  @override
  String get reminderDay => 'День';

  @override
  String get reminderEvening => 'Вечер';

  @override
  String get reminderChooseTime => 'Выбрать время';

  @override
  String get reminderUnavailable =>
      'Уведомления недоступны. Проверьте разрешение и настройки уведомлений.';

  @override
  String get reminderError =>
      'Не удалось изменить или загрузить напоминания. Попробуйте ещё раз.';

  @override
  String get summary => 'Сводка';

  @override
  String get summaryPreview => 'Состояние · 7 дней';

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
  String get summarySleep => 'Сон';

  @override
  String summarySleepDuration(int hours, String minutes) {
    return '$hours ч $minutes мин';
  }

  @override
  String get summarySleepMixedLegend =>
      'Линии — баллы, столбики — сон в часах. Черта на нуле — 0 ч.';

  @override
  String get summarySleepOnlyLegend => 'Сон в часах. Черта на нуле — 0 ч.';

  @override
  String summaryAxisRange(int maximum) {
    return 'Ось: 0–$maximum.';
  }

  @override
  String summarySelectedDay(String date) {
    return 'Выбран день: $date';
  }

  @override
  String summaryWindow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дней',
      many: '$count дней',
      few: '$count дня',
      one: '$count день',
    );
    return '$_temp0';
  }

  @override
  String get summaryMore => 'Ещё';

  @override
  String get summaryToday => 'К сегодня';

  @override
  String get summaryPrevious => 'Предыдущий диапазон';

  @override
  String get summaryNext => 'Следующий диапазон';

  @override
  String get summaryEndDate => 'Дата окончания';

  @override
  String get summaryDuration => 'Длительность';

  @override
  String get summaryDurationHint => 'Конечная дата не изменится.';

  @override
  String get summaryCustomDays => 'Своя длительность (дни)';

  @override
  String get summaryCustomHint => 'Введите целое число от 1.';

  @override
  String get summaryDurationOutOfRange =>
      'Начало диапазона раньше первой поддерживаемой даты.';

  @override
  String get summaryApply => 'Применить';

  @override
  String summaryRangePreview(String range) {
    return 'На графике: $range';
  }

  @override
  String get insightsTitle => 'Инсайты';

  @override
  String get feedTitle => 'Лента';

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
      'Эта копия не зашифрована и не защищена паролем. Любой, у кого есть файл, сможет прочитать ваши заметки и архив, увидеть личные названия групп, активностей и шкал, отмеченные активности и оценки по шкалам. Храните копию в безопасном месте.';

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

  @override
  String get activityEditorNewTitle => 'Новая активность';

  @override
  String get activityEditorEditTitle => 'Изменить активность';

  @override
  String activityEditorStep(int step) {
    return 'Шаг $step из 3';
  }

  @override
  String get activityEditorNameLabel => 'Название';

  @override
  String get activityEditorNameHint => 'Как называется активность?';

  @override
  String get activityEditorNameRequired => 'Введите название активности.';

  @override
  String get activityEditorNameTaken =>
      'Такая активность уже есть (возможно, в архиве).';

  @override
  String get activityEditorGroupLabel => 'Группа';

  @override
  String get activityEditorGroupHint =>
      'Выберите существующую или создайте новую.';

  @override
  String get activityEditorGroupRequired => 'Выберите группу.';

  @override
  String get activityEditorNewGroup => 'Новая группа…';

  @override
  String get activityEditorGroupNameRequired =>
      'Введите название новой группы.';

  @override
  String get activityEditorGroupNameTaken =>
      'Такая группа уже есть — выберите её из списка.';

  @override
  String get activityEditorGroupNewTitle => 'Новая группа';

  @override
  String get activityEditorGroupRenameTitle => 'Переименовать группу';

  @override
  String get activityEditorGroupNameLabel => 'Название группы';

  @override
  String get activityEditorIconLabel => 'Значок';

  @override
  String get activityEditorIconHint =>
      'Встроенный значок или эмодзи с клавиатуры.';

  @override
  String get activityEditorIconSearch => 'Поиск значков';

  @override
  String get activityEditorIconSearchEmpty => 'Нет подходящих значков.';

  @override
  String get activityEditorEmojiLabel => 'Или свой эмодзи:';

  @override
  String get activityEditorEmojiHint => 'Вставьте эмодзи 🙂';

  @override
  String get activityEditorEmojiInvalid =>
      'Здесь нужен эмодзи — вставьте его с клавиатуры или очистите поле.';

  @override
  String get activityEditorNext => 'Далее';

  @override
  String get activityEditorSave => 'Сохранить';

  @override
  String get activityEditorCancel => 'Отмена';

  @override
  String get activityEditorWriteError =>
      'Не удалось сохранить активность. Данные не изменены.';

  @override
  String get catalogTitle => 'Управление активностями';

  @override
  String get catalogActiveTab => 'Активные';

  @override
  String catalogArchiveTab(int count) {
    return 'Архив ($count)';
  }

  @override
  String get catalogAdd => 'Добавить активность';

  @override
  String get catalogActivityAdded => 'Активность добавлена в выбор.';

  @override
  String get catalogUsed => 'Использована';

  @override
  String get catalogUnused => 'Не использована';

  @override
  String get catalogInEntry => 'В записи';

  @override
  String get catalogGroupLabel => 'Группа';

  @override
  String get catalogGroupEmpty => 'Группа пуста — её можно удалить.';

  @override
  String get catalogArchiveHint =>
      'Архивные активности скрыты из нового выбора, а прежние записи с ними сохраняются.';

  @override
  String get catalogArchiveEmptyTitle => 'Архив пуст';

  @override
  String get catalogArchiveEmptyText =>
      'Здесь появятся активности, которые вы отправите в архив.';

  @override
  String get catalogMoveUp => 'Выше';

  @override
  String get catalogMoveDown => 'Ниже';

  @override
  String get catalogRenameTooltip => 'Переименовать';

  @override
  String get catalogChangeIconTooltip => 'Сменить значок';

  @override
  String get catalogMoveTooltip => 'Перенести в другую группу';

  @override
  String get catalogRenameGroupTooltip => 'Переименовать группу';

  @override
  String get catalogDeleteGroupTooltip => 'Удалить группу';

  @override
  String get catalogArchiveTooltip => 'В архив';

  @override
  String get catalogRestoreTooltip => 'Восстановить';

  @override
  String get catalogDeleteTooltip => 'Удалить';

  @override
  String catalogArchiveTitle(String name) {
    return 'Архивировать «$name»?';
  }

  @override
  String get catalogArchiveText =>
      'Активность исчезнет из нового выбора, но записи, где она есть, сохранятся. Из архива её можно восстановить.';

  @override
  String catalogDeleteTitle(String name) {
    return 'Удалить «$name»?';
  }

  @override
  String get catalogDeleteUnusedText =>
      'Активность нигде не использована, поэтому её можно удалить безвозвратно.';

  @override
  String catalogDeleteUsedTitle(String name) {
    return 'Удалить «$name» нельзя';
  }

  @override
  String get catalogDeleteUsedText =>
      'Эта активность есть в записях дневника, включая записи в корзине до их окончательного удаления. Удаление нарушило бы прежние записи, поэтому доступно только архивирование.';

  @override
  String get catalogUnderstood => 'Понятно';

  @override
  String catalogDeleteGroupTitle(String name) {
    return 'Удалить группу «$name»?';
  }

  @override
  String get catalogDeleteGroupText =>
      'В группе нет активностей, поэтому её можно удалить.';

  @override
  String catalogGroupNotEmptyTitle(String name) {
    return 'Группа «$name» не пуста';
  }

  @override
  String catalogGroupNotEmptyText(int active, int archived) {
    return 'Активных активностей: $active, в архиве: $archived. Сначала перенесите активные в другую группу и восстановите архивные.';
  }

  @override
  String get catalogWriteErrorActivityInUse =>
      'Активность используется в записи, поэтому удалить её нельзя.';

  @override
  String get catalogWriteErrorGroupNotEmpty =>
      'В группе ещё есть активности, поэтому удалить её нельзя.';

  @override
  String get catalogWriteError =>
      'Не удалось сохранить изменение. Данные не изменены.';

  @override
  String get activityArchivedBadge => 'В архиве';

  @override
  String entryActivitiesTitle(int count) {
    return 'Активности ($count)';
  }

  @override
  String get entryActivitiesEmpty => 'Нет активностей.';

  @override
  String get entryActivitiesArchivedHint =>
      'Активности из архива остаются в записи. Их можно оставить или снять при изменении.';

  @override
  String get entryEditActivities => 'Изменить активности';

  @override
  String entryActivitiesOverflow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count',
      many: '+$count',
      few: '+$count',
      one: '+$count',
    );
    return '$_temp0';
  }

  @override
  String get scaleCatalogTitle => 'Шкалы дневника';

  @override
  String get scaleCatalogSubtitle => 'Состав формы, порядок и оформление.';

  @override
  String get scaleActiveTab => 'Активные';

  @override
  String get scaleDisabledTab => 'Отключённые';

  @override
  String get scaleAdd => 'Добавить шкалу';

  @override
  String get scaleOrderHint =>
      'Перетащите шкалу за ручку или нажмите на неё, чтобы изменить порядок.';

  @override
  String get scaleOrderHandle => 'Изменить порядок шкалы';

  @override
  String scaleMoved(int position, int total) {
    return 'Позиция $position из $total.';
  }

  @override
  String get scaleDisabledHint =>
      'Отключённые шкалы скрыты в новых записях. Сохранённые оценки остаются.';

  @override
  String get scaleNoActive => 'Нет активных шкал';

  @override
  String get scaleNoActiveHint =>
      'Добавьте новую шкалу или восстановите отключённую.';

  @override
  String get scaleNoDisabled => 'Нет отключённых шкал';

  @override
  String get scaleNoDisabledHint =>
      'Здесь появятся шкалы, которые вы отключите.';

  @override
  String get scaleRestore => 'Восстановить';

  @override
  String get scaleReadError => 'Не удалось загрузить шкалы.';

  @override
  String get scaleWriteError =>
      'Не удалось сохранить изменения шкал. Попробуйте снова.';

  @override
  String get scaleNew => 'Новая шкала';

  @override
  String get scaleEdit => 'Изменить шкалу';

  @override
  String get scaleName => 'Название';

  @override
  String get scaleNameExample => 'Например, Сосредоточенность';

  @override
  String get scaleNameError => 'Введите название шкалы.';

  @override
  String get scaleRequired => 'Обязательная';

  @override
  String get scaleOptional => 'Необязательная';

  @override
  String get scaleRequiredTitle => 'Обязательная шкала';

  @override
  String get scaleRequiredHint => 'Без оценки нельзя сохранить новую запись.';

  @override
  String get scaleColor => 'Цвет';

  @override
  String get scaleMarker => 'Маркер';

  @override
  String get scaleGreen => 'Зелёный';

  @override
  String get scaleBlue => 'Синий';

  @override
  String get scalePurple => 'Фиолетовый';

  @override
  String get scalePink => 'Розовый';

  @override
  String get scaleTerracotta => 'Терракотовый';

  @override
  String get scaleOlive => 'Оливковый';

  @override
  String get scaleCurrentColor => 'Текущий цвет';

  @override
  String get scaleCircle => 'Круг';

  @override
  String get scaleTriangle => 'Треугольник';

  @override
  String get scaleSquare => 'Квадрат';

  @override
  String get scaleDiamond => 'Ромб';

  @override
  String get scalePreview => 'Предпросмотр';

  @override
  String get scalePreviewName => 'Название шкалы';

  @override
  String get scaleRange => 'Фиксированный диапазон 0–10';

  @override
  String get scaleContribution => 'Направление в формуле';

  @override
  String get scaleContributionHint => 'Как эта шкала влияет на сводный балл.';

  @override
  String get scaleDirect => 'Больше — лучше';

  @override
  String get scaleDirectHint => '0 → 0, 10 → 10 в формуле.';

  @override
  String get scaleReverse => 'Меньше — лучше';

  @override
  String get scaleReverseHint => '0 → 10, 10 → 0 в формуле.';

  @override
  String get scaleNoContribution => 'Не учитывать';

  @override
  String get scaleNoContributionHint => 'Не влияет на сводный балл.';

  @override
  String get scaleContributionError => 'Выберите вклад этой шкалы.';

  @override
  String get scaleRecalculate => 'Пересчитать прошлые баллы?';

  @override
  String get scaleRecalculateHint =>
      'Изменение пересчитает сводный балл в прошлых записях с этой шкалой. Исходные оценки от 0 до 10 не изменятся.';

  @override
  String get scaleRecalculateAction => 'Сохранить и пересчитать';

  @override
  String get scaleDisable => 'Отключить шкалу';

  @override
  String get scaleDisableTitle => 'Отключить эту шкалу?';

  @override
  String get scaleDisableHint =>
      'Шкала исчезнет из новых записей. Сохранённые оценки и их вклад в сводный балл останутся.';

  @override
  String get summaryOverall => 'Состояние';

  @override
  String get summaryVisibilityError => 'Не удалось сохранить видимость ряда.';

  @override
  String get entryRequiredLegend => 'Обязательные шкалы помечены звёздочкой.';

  @override
  String get emptyDiaryEntry =>
      'Перед сохранением добавьте оценку, активность, сон или заметку.';

  @override
  String entryDisabledScale(String name) {
    return '$name (отключена)';
  }

  @override
  String entryScoreCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Учтено $count шкал',
      few: 'Учтены $count шкалы',
      one: 'Учтена $count шкала',
    );
    return '$_temp0';
  }

  @override
  String get entryScoreRule =>
      'Балл — среднее учтённых оценок. Для обратной шкалы используется 10 минус оценка. Пропуски и исключённые шкалы не учитываются.';

  @override
  String get conditionTitle => 'Условия';

  @override
  String get conditionIntro =>
      'Мысль появится в подборе, когда совпадут все условия последней записи.';

  @override
  String get conditionThoughtPreview => 'Мысль';

  @override
  String get conditionEmptyTitle => 'Условий пока нет';

  @override
  String get conditionEmptyHint =>
      'Пока условий нет. Мысль останется без подсказки, если сохранить так.';

  @override
  String get conditionAdd => 'Добавить условие';

  @override
  String get conditionAddScale => 'Добавить шкалу';

  @override
  String get conditionCloseScalePicker => 'Скрыть выбор шкалы';

  @override
  String get conditionAllScalesAdded => 'Все шкалы уже добавлены.';

  @override
  String conditionRemove(String name) {
    return 'Убрать условие «$name»';
  }

  @override
  String conditionPresets(String name) {
    return 'Пресеты для шкалы «$name»';
  }

  @override
  String conditionRangeText(int from, int to) {
    return 'от $from до $to';
  }

  @override
  String conditionRangeSemantics(String name) {
    return 'Шкала «$name»: диапазон от 0 до 10';
  }

  @override
  String get conditionSave => 'Сохранить условия';

  @override
  String get conditionSaveWithout => 'Сохранить без условий';

  @override
  String get conditionBack => 'Назад без сохранения';

  @override
  String conditionSnapshot(String date) {
    return 'Диапазоны из записи от $date (±1). Это снимок, а не связь с записью.';
  }

  @override
  String conditionSkippedOne(String name) {
    return 'Шкала «$name» не указана — условие не добавлено.';
  }

  @override
  String conditionSkippedMany(String names) {
    return 'Не указаны шкалы: $names — условия не добавлены.';
  }

  @override
  String get conditionUndoSubstitution => 'Вернуть прежние';

  @override
  String get conditionSourceTitle => 'Взять из записи';

  @override
  String get conditionSourceNote =>
      'Оценки записи с запасом ±1. Ссылка на мысль не изменится.';

  @override
  String get conditionSourceEmpty =>
      'Записей пока нет. Диапазоны можно настроить вручную или пресетами.';

  @override
  String get conditionLatestEntry => 'Из последней записи';

  @override
  String get conditionOtherEntry => 'Другая запись';

  @override
  String get conditionEntriesError =>
      'Не удалось прочитать записи. Попробуйте снова.';

  @override
  String get conditionChooseEntry => 'Выбрать запись';

  @override
  String get conditionNoNote => 'Без заметки';

  @override
  String get conditionLatestBadge => 'Последняя';

  @override
  String get presetLowNeuter => 'Низкое';

  @override
  String get presetLowFeminine => 'Низкая';

  @override
  String get presetLowMasculine => 'Низкий';

  @override
  String get presetMidNeuter => 'Среднее';

  @override
  String get presetMidFeminine => 'Средняя';

  @override
  String get presetMidMasculine => 'Средний';

  @override
  String get presetHighNeuter => 'Высокое';

  @override
  String get presetHighFeminine => 'Высокая';

  @override
  String get presetHighMasculine => 'Высокий';

  @override
  String get createMenuTooltip => 'Создать запись или инсайт';

  @override
  String get createMenuTitle => 'Что добавить?';

  @override
  String get createMenuHint => 'Выберите, с чего начать. Ввод можно отменить.';

  @override
  String get createMenuEntry => 'Запись';

  @override
  String get createMenuEntrySubtitle =>
      'Отметить настроение, энергию и тревогу';

  @override
  String get createMenuInsight => 'Инсайт';

  @override
  String get createMenuInsightSubtitle =>
      'Сохранить мысль, которая поможет позже';

  @override
  String get createMenuClose => 'Закрыть меню';

  @override
  String get automaticInsights => 'Показывать инсайты автоматически';

  @override
  String get automaticInsightsDescription =>
      'Карточки в ленте и уведомления об инсайтах; при отключении «+» сразу открывает запись.';

  @override
  String get backToTop => 'Наверх';

  @override
  String get libraryTitle => 'Личные инсайты';

  @override
  String get libraryNewThought => 'Новая мысль';

  @override
  String get libraryOpenMatches => 'Подборка';

  @override
  String get librarySearchTooltip => 'Поиск по мыслям';

  @override
  String get libraryTrashTooltip => 'Корзина';

  @override
  String libraryTrashBadgeSemantics(int count) {
    return 'Корзина, мыслей: $count';
  }

  @override
  String get libraryTabAssigned => 'С подсказкой';

  @override
  String get libraryTabUnassigned => 'Без подсказки';

  @override
  String libraryAssignedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count мысли с подсказкой',
      many: '$count мыслей с подсказкой',
      few: '$count мысли с подсказкой',
      one: '$count мысль с подсказкой',
    );
    return '$_temp0';
  }

  @override
  String libraryUnassignedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count мысли без подсказки',
      many: '$count мыслей без подсказки',
      few: '$count мысли без подсказки',
      one: '$count мысль без подсказки',
    );
    return '$_temp0';
  }

  @override
  String libraryUpdatedOn(String date) {
    return 'Изменено $date';
  }

  @override
  String get libraryConditions => 'Условия';

  @override
  String get libraryHelped => 'Мне помогло';

  @override
  String libraryHelpedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count отметки',
      many: '$count отметок',
      few: '$count отметки',
      one: '$count отметка',
    );
    return '$_temp0';
  }

  @override
  String libraryHelpedRemove(String date) {
    return 'Убрать отметку от $date';
  }

  @override
  String get libraryHelpedAdded => 'Отмечено: мысль пригодилась';

  @override
  String get libraryHelpedRemoved => 'Отметка убрана';

  @override
  String get libraryHelpedError =>
      'Не удалось обновить отметки. Попробуйте снова.';

  @override
  String get libraryReadError =>
      'Не удалось прочитать мысли. Попробуйте снова.';

  @override
  String get libraryMutationError =>
      'Не удалось изменить мысль. Попробуйте снова.';

  @override
  String get libraryConditionsSaved => 'Условия сохранены';

  @override
  String get libraryConditionsCleared => 'Мысль теперь без подсказки';

  @override
  String get libraryConditionsConfigured => 'Подсказка настроена';

  @override
  String get libraryEmptyTitle => 'Пока нет мыслей';

  @override
  String get libraryEmptyText =>
      'Запиши то, что помогает тебе в трудный момент. Достаточно пары строк — без заголовка и категорий.';

  @override
  String get libraryCreateThought => 'Создать мысль';

  @override
  String get libraryEmptyAssignedTitle => 'Нет мыслей с подсказкой';

  @override
  String get libraryEmptyAssignedText =>
      'Добавь условия к мысли, чтобы она появлялась, когда последняя запись подходит по всем шкалам.';

  @override
  String get libraryGoUnassigned => 'Перейти к мыслям без подсказки';

  @override
  String get libraryEmptyUnassignedTitle => 'Здесь пока пусто';

  @override
  String get libraryEmptyUnassignedText =>
      'Все мысли уже с условиями. Можно снять условия у мысли или создать новую без подсказки.';

  @override
  String get libraryGoAssigned => 'К мыслям с подсказкой';

  @override
  String get libraryTrashIntro =>
      'Удалённые мысли не участвуют в подборе и поиске. Открой мысль, чтобы восстановить её.';

  @override
  String get libraryTrashEmptyTitle => 'В корзине пусто';

  @override
  String get libraryTrashEmptyText =>
      'Сюда попадают удалённые мысли. Их можно восстановить вместе с условиями и историей «Мне помогло».';

  @override
  String get libraryBackToLibrary => 'В библиотеку';

  @override
  String libraryTrashDeleted(String date) {
    return 'Удалена $date';
  }

  @override
  String get libraryTrashBannerTitle => 'Мысль в корзине';

  @override
  String libraryTrashBannerText(String date) {
    return 'Удалена $date. Условия, ссылка и история «Мне помогло» сохранятся после восстановления.';
  }

  @override
  String get libraryTrashRestored => 'Мысль восстановлена';

  @override
  String get libraryTrashMoved => 'Мысль перемещена в корзину';

  @override
  String get libraryDeleteTitle => 'Переместить мысль в корзину?';

  @override
  String get libraryDeleteMessage =>
      'Мысль можно будет восстановить. Условия, связанная запись и история «Мне помогло» сохранятся.';

  @override
  String get libraryUndo => 'Отменить';

  @override
  String get libraryDetailTitle => 'Мысль';

  @override
  String get libraryDetailTrashedTitle => 'Удалённая мысль';

  @override
  String libraryCreated(String date) {
    return 'Создано $date';
  }

  @override
  String get libraryEditThought => 'Изменить мысль';

  @override
  String get libraryAdd => 'Добавить';

  @override
  String get libraryChange => 'Изменить';

  @override
  String get libraryNoConditions =>
      'Условия не заданы. Мысль остаётся в библиотеке и поиске, но не появляется в подборе.';

  @override
  String get libraryNoConditionsTrashed =>
      'Условий нет — после восстановления мысль будет в «Без подсказки».';

  @override
  String get libraryLinkedEntry => 'Связанная запись';

  @override
  String get libraryLinkedEntryMissingTitle => 'Запись недоступна';

  @override
  String get libraryLinkedEntryMissingText =>
      'Ссылка сохранена, но запись не найдена. Мысль и условия не изменились.';

  @override
  String get libraryLinkedEntryNote =>
      'Ссылка не влияет на подбор и сохранится, даже если запись удалить.';

  @override
  String get libraryLinkedEntryError =>
      'Не удалось прочитать связанную запись.';

  @override
  String get libraryNoNote => 'Без заметки';

  @override
  String get libraryLegacyIdentity => 'Что я понял о себе';

  @override
  String get libraryHelpedNote =>
      'Отмечай, когда мысль пригодилась. Это только для тебя.';

  @override
  String get libraryHelpedNoteTrashed =>
      'Отметки сохранятся после восстановления.';

  @override
  String get libraryHelpedEmpty => 'Пока нет отметок.';

  @override
  String get libraryUnlink => 'Убрать связь';

  @override
  String get libraryFormIntroNew =>
      'Своими словами. Заголовок, категории и оценки не нужны.';

  @override
  String get libraryFormIntroEdit =>
      'Условия и история «Мне помогло» сохранятся.';

  @override
  String get libraryTextLabel => 'Мысль';

  @override
  String get libraryTextHint => 'Что помогает тебе в трудный момент?';

  @override
  String get libraryTextRequired =>
      'Введи текст мысли. Одни пробелы и пустые строки не сохраняются.';

  @override
  String get libraryConditionsOptionTitle => 'Условия подсказки';

  @override
  String get libraryConditionsOptionSubAssigned =>
      'Будут показаны, когда совпадут все условия.';

  @override
  String get libraryConditionsOptionSubUnassigned =>
      'Необязательно. Без условий мысль останется в библиотеке.';

  @override
  String get librarySetUp => 'Настроить';

  @override
  String get libraryLinkOptional => 'Необязательно. Не влияет на подбор.';

  @override
  String get libraryLinkEntrySheetTitle => 'Связать с записью';

  @override
  String get libraryLinkEntrySheetSub =>
      'Ссылка не влияет на подбор и сохранится, даже если запись удалить.';

  @override
  String get libraryChooseEntry => 'Выбрать';

  @override
  String get libraryEntriesEmpty => 'Записей пока нет.';

  @override
  String get libraryEntriesError => 'Не удалось прочитать записи.';

  @override
  String get librarySaveThought => 'Сохранить мысль';

  @override
  String get libraryDiscardNewTitle => 'Продолжить ввод?';

  @override
  String get libraryDiscardNewText =>
      'Мысль ещё не сохранена. Вернись к вводу или отбрось черновик — тогда текст, условия и связь будут потеряны.';

  @override
  String get libraryDiscardEditTitle => 'Выйти без сохранения?';

  @override
  String get libraryDiscardEditText =>
      'Изменения текста и связи не сохранятся. Условия подсказки и история «Мне помогло» останутся прежними.';

  @override
  String get libraryExitWithoutSaving => 'Выйти без сохранения';

  @override
  String get libraryThoughtSaved => 'Мысль сохранена';

  @override
  String get libraryChangesSaved => 'Изменения сохранены';

  @override
  String get insightSearchTitle => 'Поиск';

  @override
  String get insightSearchPlaceholder => 'Слово или фраза из мысли';

  @override
  String get insightSearchPromptTitle => 'Поиск по мыслям';

  @override
  String get insightSearchPromptText =>
      'Найди фразу из любой мысли. Поиск смотрит обе вкладки, а удалённые мысли не показывает.';

  @override
  String get insightSearchNeedWordTitle => 'Введи слово для поиска';

  @override
  String get insightSearchNeedWordText =>
      'Достаточно одного слова или короткой фразы из мысли.';

  @override
  String get insightSearchEmptyTitle => 'Ничего не нашлось';

  @override
  String get insightSearchEmptyText =>
      'Попробуй другое слово или более короткий фрагмент. Удалённые мысли в поиск не попадают.';

  @override
  String insightSearchFoundCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Найдено $count мысли',
      many: 'Найдено $count мыслей',
      few: 'Найдено $count мысли',
      one: 'Найдена $count мысль',
    );
    return '$_temp0';
  }

  @override
  String get insightSearchClear => 'Очистить поиск';

  @override
  String get carouselTitle => 'Сейчас может помочь';

  @override
  String carouselBasis(String when) {
    return 'Основа — последняя запись: $when';
  }

  @override
  String get carouselAllMatches => 'Все совпадения';

  @override
  String get carouselHideBlock => 'Скрыть блок';

  @override
  String get carouselHideCard => 'Скрыть мысль на сегодня';

  @override
  String get carouselReadMore => 'Читать';

  @override
  String get carouselCardHidden => 'Мысль скрыта до завтра';

  @override
  String get carouselBlockHidden => 'Блок скрыт до завтра';

  @override
  String get carouselSemantics => 'Точные совпадения с последней записью';

  @override
  String get matchTitle => 'Подборка';

  @override
  String get matchOpenInsight => 'Открыть мысль';

  @override
  String get matchSourceLabel => 'Основа подбора';

  @override
  String matchBasisLatest(String when) {
    return 'Последняя запись · $when';
  }

  @override
  String get matchBasisNote =>
      'Точные — все шкалы внутри диапазонов. У похожих одна или несколько оценок выходят за границы на один балл. Нужны все выбранные шкалы.';

  @override
  String get matchExactSection => 'Точные совпадения';

  @override
  String get matchNearSection => 'Похожие';

  @override
  String get matchNearSubtitle =>
      'Одна или несколько оценок выходят за границы на один балл. Показываются только здесь — по запросу.';

  @override
  String get matchExactEmpty => 'Сегодня точных совпадений нет.';

  @override
  String get matchNearEmpty => 'Похожих мыслей сегодня нет.';

  @override
  String get matchNoSourceTitle => 'Пока не из чего выбирать';

  @override
  String get matchNoSourceText =>
      'Подборка опирается на последнюю запись. Создайте её — и здесь появятся подходящие мысли.';

  @override
  String get matchReadError =>
      'Не удалось прочитать подборку. Попробуйте снова.';

  @override
  String get matchFootNote =>
      'Мысли, которым не хватает данных для подбора, остаются в библиотеке.';

  @override
  String matchConditionInside(String name, int value, int from, int to) {
    return '$name $value ($from–$to)';
  }

  @override
  String matchConditionOutside(
    String name,
    int value,
    int from,
    int to,
    int distance,
  ) {
    return '$name $value вне $from–$to · на $distance';
  }

  @override
  String matchConditionMissing(String name) {
    return '$name — нет оценки';
  }

  @override
  String get matchDayToday => 'сегодня';

  @override
  String get matchDayYesterday => 'вчера';

  @override
  String get dayReviewTitle => 'Обзор дня';

  @override
  String get dayReviewPreviousDay => 'Предыдущий день';

  @override
  String get dayReviewNextDay => 'Следующий день';

  @override
  String dayReviewChooseDate(String date) {
    return 'Выбрать дату: $date';
  }

  @override
  String get dayReviewEntries => 'Записи';

  @override
  String dayReviewEntryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count записей',
      many: '$count записей',
      few: '$count записи',
      one: '$count запись',
    );
    return '$_temp0';
  }

  @override
  String get dayReviewEmptyTitle => 'В этот день записей нет';

  @override
  String get dayReviewEmptyText =>
      'Записи можно добавлять не каждый день. Откройте соседний день или выберите дату в календаре.';

  @override
  String get dayReviewReadError =>
      'Не удалось прочитать этот день. Попробуйте снова.';

  @override
  String get dayReviewScales => 'Шкалы';

  @override
  String get dayReviewNoActiveScales => 'В каталоге нет активных шкал.';

  @override
  String get dayReviewScaleSaveError => 'Не удалось сохранить выбор шкал.';

  @override
  String get dayReviewChartTitle => 'Оценки в течение дня';

  @override
  String get dayReviewChartHint =>
      'Точки — записи в своё время. Пропуски не считаются нулём.';

  @override
  String get dayReviewChartNoScales =>
      'Выберите хотя бы одну шкалу, чтобы построить график и сводку.';

  @override
  String get dayReviewChartNoTimed =>
      'Нет оценок с точным временем для графика.';

  @override
  String dayReviewChartSemantics(String scales, String date) {
    return '$scales за $date: оценки от 0 до 10 в течение дня';
  }

  @override
  String get dayReviewComparisonTitle => 'Сводка по шкалам';

  @override
  String get dayReviewScaleHeader => 'Шкала';

  @override
  String get dayReviewMinimum => 'Мин';

  @override
  String get dayReviewMean => 'Сред';

  @override
  String get dayReviewMaximum => 'Макс';

  @override
  String get dayReviewRange => 'Размах';

  @override
  String get dayReviewDeltaHint =>
      'Δ — изменение: последняя оценка минус первая. При одной оценке размах и Δ — «—»; при неточном времени Δ — «—».';

  @override
  String get dayReviewAmbiguousDelta => '— (время неточное)';

  @override
  String get dayReviewTimelineTitle => 'Хронология';

  @override
  String get dayReviewApproximateTime => 'Примерное время';

  @override
  String get dayReviewUnknownTime => 'Время не указано';

  @override
  String get dayReviewPeriodMorning => 'Утро';

  @override
  String get dayReviewPeriodDay => 'День';

  @override
  String get dayReviewPeriodEvening => 'Вечер';

  @override
  String get dayReviewNoSelectedScores => 'Нет оценок по выбранным шкалам';

  @override
  String get dayReviewOpenEntry => 'Открыть запись';

  @override
  String get dayReviewChooseEntry => 'Выберите запись';

  @override
  String get dayReviewEntryMissingTitle => 'Запись недоступна';

  @override
  String get dayReviewEntryMissingText =>
      'Эта запись больше недоступна. Вернитесь к дню, чтобы увидеть актуальные записи.';
}
