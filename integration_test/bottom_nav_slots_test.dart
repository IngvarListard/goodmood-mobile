import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

// Синтетический проход по слотам панели на устройстве: «+» и «Статистика»
// открывают экраны поверх вкладки, вкладка не меняется, панель скрыта на
// вложенных маршрутах. RU/EN × светлая/тёмная тема.
class _Prefs implements PreferencesStore {
  _Prefs(this.value);
  AppPreferences value;

  @override
  Future<AppPreferences> read() async => value;

  @override
  Future<void> write(AppPreferences value) async => this.value = value;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      testWidgets(
        'nav slots ${locale.languageCode} ${theme.name} keep the current tab',
        (tester) async {
          tester.platformDispatcher.localesTestValue = [locale];
          addTearDown(tester.platformDispatcher.clearLocalesTestValue);
          final ru = locale.languageCode == 'ru';
          final brightness = theme == AppTheme.dark
              ? Brightness.dark
              : Brightness.light;
          final dbPath = path.join(
            await getDatabasesPath(),
            'synthetic_nav_${locale.languageCode}_${theme.name}.db',
          );
          await deleteDatabase(dbPath);
          addTearDown(() => deleteDatabase(dbPath));
          await tester.pumpWidget(
            GoodMoodApp(
              openStore: () => EntryRepository.open(databasePath: dbPath),
              preferencesStore: _Prefs(AppPreferences(theme: theme)),
            ),
          );
          await tester.pumpAndSettle();

          Finder slot(String label) => find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          );
          int selected() =>
              tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;
          Future<void> back() async {
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
          }
          expect(
            Theme.of(
              tester.element(find.byType(NavigationBar)),
            ).brightness,
            brightness,
          );

          // «+» — действие поверх вкладки: панель скрыта, вкладка не меняется.
          for (final (label, index) in [
            (ru ? 'Лента' : 'Feed', 0),
            (ru ? 'Инсайты' : 'Insights', 1),
            (ru ? 'Настройки' : 'Settings', 3),
            (ru ? 'Статистика' : 'Statistics', 2),
          ]) {
            await tester.tap(slot(label));
            await tester.pumpAndSettle();
            expect(selected(), index);

            await tester.tap(find.byKey(const ValueKey('root-new-entry')));
            await tester.pumpAndSettle();
            expect(find.byType(Form), findsOneWidget);
            expect(find.byType(NavigationBar), findsNothing);
            await back();
            await tester.pumpAndSettle();
            expect(selected(), index);
          }

          // «Статистика» — вкладка: панель остаётся, сводка внутри стека.
          for (final label in [
            ru ? 'Лента' : 'Feed',
            ru ? 'Инсайты' : 'Insights',
            ru ? 'Настройки' : 'Settings',
          ]) {
            await tester.tap(slot(label));
            await tester.pumpAndSettle();
            await tester.tap(slot(ru ? 'Статистика' : 'Statistics'));
            await tester.pumpAndSettle();
            expect(selected(), 2);
            expect(find.byType(SummaryScreen).hitTestable(), findsOneWidget);
            expect(find.byType(NavigationBar), findsOneWidget);
          }
        },
      );
    }
  }
}
