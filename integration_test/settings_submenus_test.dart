// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:goodmood_mobile/reminders/reminder_settings.dart';
import 'package:integration_test/integration_test.dart';

// Две фазы: seed проверяет подменю и незавершённую форму, read — сохранение
// выбора после force-stop и переустановки через --no-uninstall.
const phase = String.fromEnvironment('settingsPhase');
const note = '<synthetic> settings submenu draft';

Future<void> reveal(
  WidgetTester tester,
  Finder finder,
  Finder scrollable,
) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
  await tester.pumpAndSettle();
  for (var i = 0; i < 6 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(scrollable, const Offset(0, -120));
    await tester.pumpAndSettle();
  }
  expect(finder.hitTestable(), findsOneWidget);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('settings submenus and preferences survive restart ($phase)', (
    tester,
  ) async {
    if (phase != 'seed' && phase != 'read') {
      markTestSkipped('Run with --dart-define=settingsPhase=seed then read.');
      return;
    }
    tester.view.physicalSize = const Size(360, 748);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const GoodMoodApp());
    await tester.pumpAndSettle();

    final navigation = find.byType(NavigationBar);
    Finder navIcon(IconData icon) =>
        find.descendant(of: navigation, matching: find.byIcon(icon));

    if (phase == 'seed') {
      await tester.tap(navIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();

      final notifications = find.byKey(
        const ValueKey('settings-notifications'),
      );
      expect(notifications, findsOneWidget);
      await tester.tap(notifications);
      await tester.pumpAndSettle();
      expect(find.byType(ReminderSettingsScreen), findsOneWidget);
      expect(find.byType(Switch), findsNWidgets(4));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('settings-language')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(RadioListTile<AppLanguage>).at(2));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(RadioListTile<AppLanguage>).at(1));
      await tester.pumpAndSettle();
      expect(find.text('Язык'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Русский'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('settings-theme')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(RadioListTile<AppTheme>).at(1));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
        Brightness.light,
      );
      await tester.tap(find.byType(RadioListTile<AppTheme>).at(2));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
        Brightness.dark,
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Тёмная'), findsOneWidget);

      await tester.tap(navIcon(Icons.view_agenda_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('root-new-entry')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create-entry')));
      await tester.pumpAndSettle();
      final formScroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      final noteField = find.byKey(const ValueKey('Заметка'));
      await reveal(tester, noteField, formScroll);
      await tester.enterText(noteField, note);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Настройки'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('settings-notifications')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('settings-theme')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(RadioListTile<AppTheme>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(note), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(Form))).brightness,
        Brightness.light,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Отбросить запись?'), findsOneWidget);
      await tester.tap(find.text('Отбросить'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.tap(navIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings-theme')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(RadioListTile<AppTheme>).at(2));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Тёмная'), findsOneWidget);
      expect(find.text('Русский'), findsOneWidget);
      return;
    }

    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );
    await tester.tap(navIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-notifications')),
      findsOneWidget,
    );
    expect(find.text('Русский'), findsOneWidget);
    expect(find.text('Тёмная'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-notifications')));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderSettingsScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Уведомления'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  });
}
