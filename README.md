# GoodMood Mobile

## Что это

GoodMood — локальный офлайн-дневник самонаблюдения для взрослых: настроение, энергия и тревога 0–10, необязательные фокус, агрессия, сон и заметка; история по дням, правка, корзина, импорт старой истории с защищённым читаемым архивом, локальный бэкап, сводка, ручные периоды, личные инсайты и Android-напоминания. Аккаунта, сервера и сети в основной работе нет; SQLite на устройстве — источник истины. Android первый, iOS на Linux не проверен. Это не медицинский продукт: без диагностики, лечения и придуманных советов.

Требования и план — только [OpenSpec](openspec/README.md); принятые решения и открытые gates — [decisions.md](openspec/decisions.md); что реально проверено — [verification.md](openspec/verification.md); визуальная основа — [DESIGN.md](DESIGN.md); окружение и ограничения — [SETUP.md](SETUP.md).

## Полная локальная резервная копия

Ручная и страховочная копии `.gmbackup` сохраняют дневник, включая корзину и метки удаления, инсайты, периоды, архив старых данных и его связи, а также язык, тему и время напоминаний. В копию также входят группы и активности с названиями, значками, порядком и отметками архива, а также выбор активностей в каждой записи, включая записи в корзине. Намеренно пустой каталог восстанавливается пустым. Поддерживаемые копии, сделанные до появления каталога, восстанавливаются со стартовым набором без привязки к старым записям; исторические поля `activity` и `effect` остаются без изменений.

Файл не зашифрован и не защищён паролем: любой, у кого он есть, сможет прочитать заметки и архив, увидеть личные названия групп и активностей и узнать, какие активности вы отмечали. Храните копию в безопасном месте. Автоматический системный бэкап и перенос данных Android отключены.

Приложение проверяет выбранный файл до восстановления. Восстановление заменяет данные целиком, а не объединяет их. Если на устройстве уже есть пользовательские данные, перед заменой нужна отдельная проверенная страховочная копия и ваше подтверждение. Локальные метки удаления сохраняются: если файл вернул бы запись, удаление которой известно этому устройству, восстановление блокируется. На чистой установке прежняя история удалений может быть неизвестна. После восстановления напоминания выключены до повторного включения.

## Проверки

```bash
source ../env.sh                 # если Flutter отсутствует в PATH
flutter --version               # ожидается 3.50.0; Dart входит в Flutter
flutter pub get
dart format lib test integration_test
flutter analyze
flutter test
npm ci --ignore-scripts --no-audit --no-fund
npm run spec:validate
python3 scripts/check-dart-mcp.py
```

Для интеграционных тестов нужен уже доступный Android: `flutter test integration_test/app_smoke_test.dart -d <android-device-id>` создаёт запись через форму и проверяет её в SQLite; перезапуск офлайн доказывается `integration_test/app_restart_test.dart` в две фазы (см. [verification.md](openspec/verification.md)). iOS на Linux не проверена. CI описан в [SETUP](SETUP.md).

## Сборка APK

Из каталога `goodmood-mobile`:

**Сборка release и integration_test:** `flutter build apk --release` падает с ошибкой `package dev.flutter.plugins.integration_test does not exist` — плагин попадает в сгенерированный `GeneratedPluginRegistrant.java`, но отсутствует в release-classpath. Обход: временно закомментировать `integration_test` в `dev_dependencies`, выполнить `flutter pub get`, собрать, вернуть зависимость и снова `flutter pub get`. Тестовые файлы в APK не входят.

```bash
source ../env.sh                         # Flutter, JDK и Android SDK в PATH
flutter pub get
flutter build apk --debug                # для проверки, крупнее и медленнее
flutter build apk --release              # один универсальный APK
flutter build apk --release --split-per-abi   # отдельные APK по ABI, меньше размер
```

Готовые файлы — в `build/app/outputs/flutter-apk/`: `app-debug.apk`, `app-release.apk` или `app-arm64-v8a-release.apk` и другие ABI. Установка на подключённое устройство: `flutter devices`, затем `adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

**Примечание о проекте:**

- Для локальной release-сборки задайте `ANDROID_RELEASE_KEYSTORE` (абсолютный путь к PKCS12 с алиасом `goodmood`) и `ANDROID_RELEASE_KEYSTORE_PASSWORD`. Без релизного ключа сборка завершается ошибкой; debug-сборки его не требуют. Для GitHub Releases см. [настройку публикации](SETUP.md#публикация-android-apk-в-github-releases).
- Версия берётся из `pubspec.yaml` (`version: 1.0.0+1` → `versionName=1.0.0`, `versionCode=1`); для обновления установленного APK увеличивайте `+N`.
- Android проверялся только debug-сборкой (JDK 25, установка на AVD `goodmood_api36`); release-сборка не проверялась.

## Служебные стенды Android

AVD `daylio_play_api36` — стенд с Daylio, используется как внешний референс. **Не удалять AVD и его данные**; останавливать можно, но wipe/create/delete запрещены без отдельного решения.
