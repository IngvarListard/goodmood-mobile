import 'dart:io';

import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

const _captureScreenshots = bool.fromEnvironment(
  'CAPTURE_BOTTOM_NAV_SCREENSHOTS',
);

// Синтетический проход по слотам панели на устройстве: четыре раздела
// (Лента, Сводка, Инсайты, Настройки) и центральное «+» с меню «Запись» /
// «Инсайт». Вкладка не меняется, панель скрыта на вложенных маршрутах.
// RU/EN × светлая/тёмная тема.
class _Prefs implements PreferencesStore {
  _Prefs(this.value);
  AppPreferences value;

  @override
  Future<AppPreferences> read() async => value;

  @override
  Future<void> write(AppPreferences value) async => this.value = value;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      testWidgets(
        'nav slots ${locale.languageCode} ${theme.name} keep the current tab',
        (tester) async {
          tester.platformDispatcher.localesTestValue = [locale];
          addTearDown(tester.platformDispatcher.clearLocalesTestValue);
          final brightness = theme == AppTheme.dark
              ? Brightness.dark
              : Brightness.light;
          final dbPath = path.join(
            await getDatabasesPath(),
            'synthetic_nav_${locale.languageCode}_${theme.name}.db',
          );
          await deleteDatabase(dbPath);
          addTearDown(() => deleteDatabase(dbPath));
          final preferences = _Prefs(AppPreferences(theme: theme));
          await tester.pumpWidget(
            GoodMoodApp(
              openStore: () => EntryRepository.open(databasePath: dbPath),
              preferencesStore: preferences,
            ),
          );
          await tester.pumpAndSettle();

          final bar = find.byType(NavigationBar);
          final add = find.byKey(const ValueKey('root-new-entry'));
          final l = AppLocalizations.of(tester.element(bar))!;
          final view = tester.view;
          final safeBottom =
              (view.physicalSize.height - view.viewPadding.bottom) /
              view.devicePixelRatio;
          for (final control in [
            add,
            ...find
                .byType(NavigationDestination)
                .evaluate()
                .map((element) => find.byWidget(element.widget)),
          ]) {
            final bounds = tester.getRect(control);
            expect(bounds.width, greaterThanOrEqualTo(48));
            expect(bounds.height, greaterThanOrEqualTo(48));
            expect(bounds.bottom, lessThanOrEqualTo(safeBottom));
          }
          if (_captureScreenshots) {
            expect(view.physicalSize.width / view.devicePixelRatio, 360);
            await binding.convertFlutterSurfaceToImage();
            await tester.pumpAndSettle();
            final name = 'bottom-nav-${locale.languageCode}-${theme.name}';
            final image = await binding.takeScreenshot(name);
            await File(path.join(path.dirname(dbPath), '$name.png'))
                .writeAsBytes(image);
          }

          Future<void> closeMenu() async {
            await tester.tap(add, warnIfMissed: false);
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('create-entry')), findsNothing);
            expect(find.byKey(const ValueKey('create-insight')), findsNothing);
          }

          final plusRect = tester.getRect(add);
          final barRect = tester.getRect(bar);
          expect(barRect.top - plusRect.top, closeTo(12, 0.1));
          await tester.tapAt(Offset(plusRect.center.dx, plusRect.top + 1));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('create-menu')), findsOneWidget);
          await closeMenu();

          Finder slot(String label) =>
              find.descendant(of: bar, matching: find.text(label));
          int selected() => tester.widget<NavigationBar>(bar).selectedIndex;

          Future<void> back() async {
            final insightBack = find.byKey(const ValueKey('insight-back'));
            if (insightBack.evaluate().isNotEmpty) {
              await tester.tap(insightBack);
            } else {
              await tester.tap(find.byType(BackButton));
            }
            await tester.pumpAndSettle();
          }

          expect(Theme.of(tester.element(bar)).brightness, brightness);

          // «+» — меню поверх вкладки: панель не меняет вкладку, вложенный
          // экран скрывает панель. Повторное нажатие закрывает меню без записи.
          for (final (label, index) in [
            (l.feedTitle, 0),
            (l.summary, 1),
            (l.insightsTitle, 2),
            (l.settings, 3),
          ]) {
            await tester.tap(slot(label));
            await tester.pumpAndSettle();
            expect(selected(), index);

            await tester.tap(add);
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('create-entry')), findsOneWidget);
            expect(
              find.byKey(const ValueKey('create-insight')),
              findsOneWidget,
            );
            expect(selected(), index);
            await closeMenu();
            expect(selected(), index);

            await tester.tap(add);
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('create-entry')));
            await tester.pumpAndSettle();
            expect(find.byType(Form), findsOneWidget);
            expect(find.byType(NavigationBar), findsNothing);
            await back();
            expect(selected(), index);
            expect(find.byType(NavigationBar), findsOneWidget);
          }

          // «+» → «Инсайт» из любого раздела открывает форму мысли и
          // возвращает на прежнюю вкладку.
          for (final (label, index) in [
            (l.feedTitle, 0),
            (l.insightsTitle, 2),
            (l.settings, 3),
          ]) {
            await tester.tap(slot(label));
            await tester.pumpAndSettle();
            await tester.tap(add);
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('create-insight')));
            await tester.pumpAndSettle();
            expect(
              find.byKey(const ValueKey('insight-form-screen')),
              findsOneWidget,
            );
            expect(find.byType(NavigationBar), findsNothing);
            await back();
            expect(selected(), index);
            expect(find.byType(NavigationBar), findsOneWidget);
          }

          // Меню закрывается касанием фона без создания записи.
          await tester.tap(slot(l.feedTitle));
          await tester.pumpAndSettle();
          await tester.tap(add);
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('create-entry')), findsOneWidget);
          await tester.tapAt(const Offset(20, 20));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('create-entry')), findsNothing);
          expect(find.byType(Form), findsNothing);
          expect(selected(), 0);

          // «Сводка» — корневая вкладка: панель остаётся, экран внутри стека.
          await tester.tap(slot(l.summary));
          await tester.pumpAndSettle();
          expect(selected(), 1);
          expect(find.byType(SummaryScreen).hitTestable(), findsOneWidget);
          expect(find.byType(NavigationBar), findsOneWidget);

          // Persist the local setting through a fresh root-app instance; the
          // entry form then opens directly and the selected tab stays intact.
          await tester.tap(slot(l.settings));
          await tester.pumpAndSettle();
          final insightsToggle = find.byKey(
            const ValueKey('settings-insights-enabled'),
          );
          expect(insightsToggle, findsOneWidget);
          await tester.tap(insightsToggle);
          await tester.pumpAndSettle();
          expect(tester.widget<SwitchListTile>(insightsToggle).value, isFalse);
          expect(preferences.value.insightsEnabled, isFalse);
          await tester.pumpWidget(
            GoodMoodApp(
              key: const ValueKey('restarted-root'),
              openStore: () => EntryRepository.open(databasePath: dbPath),
              preferencesStore: preferences,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(slot(l.settings));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<SwitchListTile>(
                  find.byKey(const ValueKey('settings-insights-enabled')),
                )
                .value,
            isFalse,
          );
          await tester.tap(find.byKey(const ValueKey('root-new-entry')));
          await tester.pumpAndSettle();
          expect(find.byType(Form), findsOneWidget);
          expect(find.byKey(const ValueKey('create-menu')), findsNothing);
        },
      );
    }
  }
}
