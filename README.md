# GoodMood Mobile

## Что это

GoodMood — локальный офлайн-дневник самонаблюдения для взрослых: настроение, энергия и тревога 0–10, необязательные фокус, агрессия, сон и заметка; история по дням, правка, корзина, импорт старой истории с защищённым читаемым архивом, локальный бэкап, сводка, ручные периоды, личные инсайты и Android-напоминания. Аккаунта, сервера и сети в основной работе нет; SQLite на устройстве — источник истины. Android первый, iOS на Linux не проверен. Это не медицинский продукт: без диагностики, лечения и придуманных советов.

Требования и план — только [OpenSpec](openspec/README.md); принятые решения и открытые gates — [decisions.md](openspec/decisions.md); что реально проверено — [verification.md](openspec/verification.md); визуальная основа — [DESIGN.md](DESIGN.md); окружение и ограничения — [SETUP.md](SETUP.md).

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
