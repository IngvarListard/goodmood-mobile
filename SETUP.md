# Настройка GoodMood Mobile

Продуктовое приложение GoodMood Mobile: локальный офлайн-дневник (см. [README](README.md)). Dart-пакет: `goodmood_mobile`; Android application ID / namespace и iOS bundle ID приложения: `dev.goodmood.app`; отображаемое имя: GoodMood. Требования и план — [OpenSpec](openspec/README.md), проверенный статус — [verification.md](openspec/verification.md).

## Проверки

Из каталога `goodmood-mobile`:

```bash
source ../env.sh
flutter --version
flutter doctor -v
dart format lib test integration_test
flutter analyze
flutter test test/widget_test.dart
```

Ранее на этой машине с Flutter 3.50.0 и Dart 3.14.0 проходили `flutter analyze`, `flutter test` и проверка прежней версии OpenSpec-документов. Проверен только шаблон: widget-тест не проверяет работу продукта на устройстве или сохранность данных. Актуальные результаты — в `openspec/verification.md`.

## OpenSpec 2 (локально в проекте)

Требуется Node.js >=22.12.0. `package.json` и lockfile предназначены только для документационных инструментов; Flutter-приложение не зависит от Node в runtime.

```bash
npm ci --ignore-scripts --no-audit --no-fund
npm run openspec -- version
npm run spec:validate
```

Закреплён `@fission-ai/openspec@2.0.0`, шесть Pi skills установлены в проектной `.agents/skills/`. Использовать локальные npm-команды, не случайный глобальный `openspec`. Детали и безопасное обновление — `openspec/tooling.md`; план и требования — только `openspec/README.md`. Не запускать `update --force` без просмотра плана: он может менять глобальные prompts.

## Android

Шаблон использует Gradle 9.5.0 и Android Gradle Plugin 9.3.1; значения Flutter по умолчанию для этого SDK: compile/target SDK 36, min SDK 24 и NDK 28.2.13676358. Android SDK, platform-tools, emulator и образ API 36 установлены; необходимые лицензии приняты с разрешения пользователя.

`flutter build apk --debug` прошёл с JDK 25; APK установлен и запущен на AVD `goodmood_api36`. Тогда проверялась установка и запуск стандартного шаблона, а не функциональность GoodMood; продуктового сохранения ещё не было. Текущий статус реализации и проверок — [verification.md](openspec/verification.md). Не менять системные настройки и не принимать дополнительные лицензии без согласования.

## iOS

iOS-конфигурация изменена только в исходных файлах. На Linux сборка и запуск iOS не проверены; для проверки нужны macOS и Xcode. На подходящем Mac после настройки Flutter выполнить `flutter doctor -v`, `flutter build ios --no-codesign` и отдельно проверить запуск на симуляторе или устройстве с необходимой подписью.

## Проектный Dart MCP и Pi

`.pi/mcp.json` использует существующий pi-mcp-adapter, а не второй MCP stack. Начните новую сессию Pi из `goodmood-mobile/`; для project config может потребоваться отдельно одобренный project trust. Уже открытая сессия из родительского каталога автоматически не получает вложенные skills/config; её cwd не изменяем. Глобальные настройки и trust автоматически не меняются.

`bash scripts/dart-mcp.sh` запускает официальный `dart mcp-server`: использует Dart из PATH, иначе доверенный `../env.sh`; рабочий каталог — корень мобильного проекта. Проверка протокола без сохранения трафика: `python3 scripts/check-dart-mcp.py`. Оставлены analyze_files, run_tests, lsp и управление запуском/остановкой, устройствами и hot reload/restart. Прочие инструменты, включая pub, сеть поиска пакетов, логи, создание проекта и инспектор, отключены через поддерживаемые `--disable all`/`--enable`. Runtime — только с синтетическими данными. Не включать полный protocol/app logging и не передавать реальные данные или секреты. Каталог и roots не являются песочницей; техническая изоляция — отдельный будущий gate. Подключение именно в новой Pi-сессии ещё нужно проверить.

## CI и интеграционный тест

`.flutter-version` закрепляет Flutter 3.50.0 (Dart входит в SDK); GitHub Actions использует тот же файл. **Checks** проверяет формат, analyze, тесты и OpenSpec; debug APK собирает только по ручному запуску, не публикует его.

### Публикация Android APK в GitHub Releases

**Android Release** запускается только вручную и только из основной ветки. Он собирает release APK для `arm64-v8a`, проверяет, что пакет, подпись и номер версии позволяют обновить предыдущую сборку, и публикует APK в новом релизе `vX.Y.Z`. Обычный push релиз не создаёт.

Перед первым запуском:

1. В **Settings → Environments** создайте `android-release`. В его разделе **Environment secrets** добавьте `ANDROID_SIGNING_KEYSTORE_BASE64` — содержимое **того же** `debug.keystore`, которым подписан предыдущий APK, в Base64 без переносов строк. Новый ключ не подойдёт. Base64 не шифрует ключ: не сохраняйте его в Git, логах или артефактах.
2. Убедитесь, что в последнем опубликованном GitHub-релизе есть ровно один файл `*arm64-v8a.apk` — предыдущая выпущенная сборка. Если релизов в GitHub ещё нет, сначала вручную добавьте уже выпущенный APK в релиз его версии.

Дальше: **Actions → Android Release → Run workflow** → выберите основную ветку и укажите только `version_name` (`X.Y.Z`, без `v`). Тег `vX.Y.Z` не должен существовать. `versionCode` вычисляется автоматически: берётся больший номер из предыдущего APK и `pubspec.yaml`, плюс один. После успешного запуска APK появится в **Releases → Assets**. Установите его поверх предыдущего APK без удаления данных; только после проверки обновите версию в `pubspec.yaml`. Этот процесс не предназначен для Google Play.

Устройство не устанавливать и лицензии не принимать без согласования. При наличии доступного Android: `flutter devices`, затем `flutter test integration_test/app_smoke_test.dart -d <android-device-id>` (создание записи через UI и чтение из SQLite) и `integration_test/entry_repository_test.dart` (миграции, корзина, архив, бэкап). Полный перезапуск процесса офлайн — `integration_test/app_restart_test.dart` в две фазы с `--dart-define=restartPhase=seed|read` и `--no-uninstall` между ними; подробности и ограничения — [verification.md](openspec/verification.md). Реальное устройство, iOS и CI в GitHub этим не проверяются.
