# GoodMood Mobile

GoodMood задуман как качественное приложение для портфолио и распространения: дневник и самонаблюдение для широкой взрослой аудитории, без обещаний диагностики или лечения. Первая внешняя поставка намечена как закрытая Android-бета, не публичный релиз и не только демо.

Пока это Flutter-шаблон, а не готовое приложение: продуктовые экраны, SQLite и импорт не реализованы; продуктовая реализация не разрешена. Основная работа будущего приложения — локальная, без аккаунта и сервера. Используйте только синтетические данные.

Единственный план и требования — [OpenSpec](openspec/README.md); визуальный ориентир — [DESIGN](DESIGN.md); настройка и ограничения — [SETUP](SETUP.md).

Из корня мобильного проекта:

```bash
source ../env.sh                 # если Flutter отсутствует в PATH
flutter --version               # ожидается 3.50.0; Dart входит в Flutter
flutter pub get
flutter analyze
flutter test
npm ci --ignore-scripts --no-audit --no-fund
npm run spec:validate
python3 scripts/check-dart-mcp.py
```

Для интеграционного smoke-теста нужен уже доступный Android: `flutter test integration_test/app_smoke_test.dart -d <android-device-id>`. Он проверяет только запуск шаблона, не сохранность данных. iOS на Linux не проверена. CI описан в [SETUP](SETUP.md); успешный запуск в GitHub ещё не подтверждён.
