# GoodMood Mobile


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

Для интеграционного smoke-теста нужен уже доступный Android: `flutter test integration_test/app_smoke_test.dart -d <android-device-id>`. Он проверяет только запуск шаблона, не сохранность данных. iOS на Linux не проверена. CI описан в [SETUP](SETUP.md);
