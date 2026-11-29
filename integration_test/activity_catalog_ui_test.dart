import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity_picker.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

const _captureScreenshots = bool.fromEnvironment(
  'CAPTURE_ACTIVITY_CATALOG_SCREENSHOTS',
);

Finder _key(String value) => find.byKey(ValueKey(value));

class _RussianLightPreferences implements PreferencesStore {
  @override
  Future<AppPreferences> read() async => const AppPreferences(
    language: AppLanguage.russian,
    theme: AppTheme.light,
  );

  @override
  Future<void> write(AppPreferences value) async {}
}


/// Доскролливает элемент, пока он не выйдет из-под закреплённой панели.
Future<void> reveal(WidgetTester tester, Finder finder, Finder scrollable) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
  await tester.pumpAndSettle();
  for (var i = 0; i < 6 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(scrollable, const Offset(0, -120));
    await tester.pumpAndSettle();
  }
  expect(finder.hitTestable(), findsOneWidget);
}

/// Открывает/закрывает панель строки каталога тапом по самой строке
/// (`catalog-activity-row-<id>` на InkWell); ключ Column охватывает и раскрытую
/// панель, поэтому центр «раскрытой» строки попадает в кнопки панели.
Future<void> tapRowHeader(WidgetTester tester, Finder scrollable, int id) async {
  final row = find.byKey(ValueKey('catalog-activity-row-$id'));
  await tester.scrollUntilVisible(row, 200, scrollable: scrollable);
  await tester.pumpAndSettle();
  for (var i = 0; i < 6 && row.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(scrollable, const Offset(0, -120));
    await tester.pumpAndSettle();
  }
  expect(row.hitTestable(), findsOneWidget);
  await tester.tap(row);
  await tester.pumpAndSettle();
}
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'picker add, settings catalog, archive, restore and delete rules',
    (tester) async {
      expect(Platform.isAndroid, isTrue);
      final directory = await getDatabasesPath();
      final dbPath = path.join(
        directory,
        'synthetic_catalog_ui_${DateTime.now().microsecondsSinceEpoch}.db',
      );

      var surfaceConverted = false;
      Future<void> capture(String name) async {
        if (!_captureScreenshots) return;
        if (!surfaceConverted) {
          await binding.convertFlutterSurfaceToImage();
          await tester.pumpAndSettle();
          surfaceConverted = true;
        }
        final output = File(
          path.join(directory, 'activity-catalog-$name.png'),
        );
        await output.writeAsBytes(await binding.takeScreenshot(name));
        // ignore: avoid_print
        print('ACTIVITY_CATALOG_CAPTURE ${output.path}');
      }

      // The scrollable of the wizard route owning the footer button.
      Finder editorScroll(String footer) => find
          .descendant(
            of: find
                .ancestor(of: _key(footer), matching: find.byType(Scaffold))
                .first,
            matching: find.byType(Scrollable),
          )
          .first;

      double topOf(Finder finder) => tester.getTopLeft(finder).dy;

      try {
        await tester.pumpWidget(
          GoodMoodApp(
            openStore: () => EntryRepository.open(databasePath: dbPath),
            preferencesStore: _RussianLightPreferences(),
          ),
        );
        await tester.pumpAndSettle();

        // (a) New entry → picker: create «Йога у моря» in the new group
        // «Эксперименты» with a builtin icon; it must be auto-marked and
        // saved with the entry.
        await tester.tap(_key('root-new-entry'));
        await tester.pumpAndSettle();
        expect(find.byType(Form), findsOneWidget);
        final formScroll = find.descendant(
          of: find.byType(Form),
          matching: find.byType(Scrollable),
        ).first;
        for (final (label, score) in [
          ('Настроение', '5'),
          ('Энергия', '6'),
          ('Тревога', '2'),
        ]) {
          final field = _key('$label (0–10)');
          await tester.scrollUntilVisible(field, 150, scrollable: formScroll);
          await tester.enterText(field, score);
        }
        final note = _key('Заметка');
        await tester.scrollUntilVisible(note, 150, scrollable: formScroll);
        await tester.enterText(note, 'Эксперимент с йогой');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        final entryNext = _key('entry-next');
        await tester.scrollUntilVisible(
          entryNext,
          200,
          scrollable: formScroll,
        );
        await tester.tap(entryNext);
        await tester.pumpAndSettle();

        final picker = find.byType(ActivityPicker);
        final pickerContext = tester.element(picker);
        expect(Localizations.localeOf(pickerContext).languageCode, 'ru');
        expect(Theme.of(pickerContext).brightness, Brightness.light);
        final pickerScroll = find.descendant(
          of: picker,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          ),
        );

        await tester.tap(_key('activity-add'));
        await tester.pumpAndSettle();

        // Wizard step 1: name.
        await tester.enterText(_key('activity-editor-name'), 'Йога у моря');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await capture('wizard-name');
        await tester.tap(_key('activity-editor-next'));
        await tester.pumpAndSettle();

        // Wizard step 2: new group «Эксперименты» via the dialog.
        final newGroup = _key('activity-editor-new-group');
        await tester.scrollUntilVisible(
          newGroup,
          200,
          scrollable: editorScroll('activity-editor-next'),
        );
        await tester.tap(newGroup);
        await tester.pumpAndSettle();
        await tester.enterText(_key('activity-group-name'), 'Эксперименты');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.tap(_key('activity-group-save'));
        await tester.pumpAndSettle();
        await tester.tap(_key('activity-editor-next'));
        await tester.pumpAndSettle();

        // Wizard step 3: the builtin «Тренировка» icon, then save.
        final builtinGym = _key('activity-editor-builtin-gym');
        await tester.scrollUntilVisible(
          builtinGym,
          200,
          scrollable: editorScroll('activity-editor-save'),
        );
        await tester.tap(builtinGym);
        await tester.pumpAndSettle();
        await capture('wizard-icon');
        await tester.tap(_key('activity-editor-save'));
        await tester.pumpAndSettle();

        // Back in the picker: the new activity is auto-marked.
        expect(find.text('Активность добавлена в выбор.'), findsOneWidget);
        final yoga = _key('activity-13');
        await reveal(tester, yoga, pickerScroll);
        expect(
          tester.widget<ActivityPicker>(find.byType(ActivityPicker)).selection,
          contains(13),
        );
        expect(find.text('Эксперименты'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('выбрано'), findsOneWidget);

        // Also pick «Прогулка», so the entry uses a starter activity.
        tester.state<ScrollableState>(pickerScroll).position.jumpTo(0);
        await tester.pumpAndSettle();
        final walk = _key('activity-1');
        expect(walk.hitTestable(), findsOneWidget);
        await tester.tap(walk);
        await tester.pumpAndSettle();
        expect(find.text('2'), findsOneWidget);
        tester
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
            .hideCurrentSnackBar();
        await tester.pumpAndSettle();
        await tester.tap(_key('activities-save'));
        await tester.pumpAndSettle();
        expect(find.text('Эксперимент с йогой'), findsOneWidget);

        // (b) Settings → «Активности»: manage the catalog.
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Настройки'),
          ),
        );
        await tester.pumpAndSettle();
        final catalogTile = find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Активности'),
        );
        final settingsScroll = find
            .ancestor(of: catalogTile, matching: find.byType(Scrollable))
            .first;
        await reveal(tester, catalogTile, settingsScroll);
        await tester.tap(catalogTile);
        await tester.pumpAndSettle();
        // Якорь — вертикальный список активной вкладки: первый Scrollable под
        // Scaffold — горизонтальный PageView вкладок, а кнопка «Добавить»
        // уничтожается ListView при прокрутке.
        final catalogScroll = find
            .descendant(
              of: find.byType(Scaffold),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              ),
            )
            .first;

        // The catalog shows the starter groups plus «Эксперименты».
        for (final header in [
          'Движение · 3',
          'Общение · 3',
          'Дела · 3',
          'Отдых · 3',
          'Эксперименты · 1',
        ]) {
          await tester.scrollUntilVisible(
            find.text(header),
            200,
            scrollable: catalogScroll,
          );
        }
        tester.state<ScrollableState>(catalogScroll).position.jumpTo(0);
        await tester.pumpAndSettle();
        await capture('catalog-active');

        // Move «Движение» down below «Общение».
        final movementDown = _key('catalog-group-down-1');
        final socialDown = _key('catalog-group-down-2');
        expect(topOf(movementDown), lessThan(topOf(socialDown)));
        await tester.tap(movementDown);
        await tester.pumpAndSettle();
        expect(topOf(socialDown), lessThan(topOf(movementDown)));

        // Move «Тренировка» up inside «Движение».
        final gymRow = _key('catalog-activity-2');
        await tester.scrollUntilVisible(
          gymRow,
          200,
          scrollable: catalogScroll,
        );
        await tapRowHeader(tester, catalogScroll, 2);
        await tester.pumpAndSettle();
        final gymUp = _key('catalog-activity-up-2');
        await tester.scrollUntilVisible(gymUp, 200, scrollable: catalogScroll);
        await tester.tap(gymUp);
        await tester.pumpAndSettle();
        // The panel closed after the move; reopen it to check the order.
        await tester.scrollUntilVisible(
          gymRow,
          200,
          scrollable: catalogScroll,
        );
        await tapRowHeader(tester, catalogScroll, 2);
        await tester.pumpAndSettle();
        expect(tester.widget<OutlinedButton>(gymUp).onPressed, isNull);
        expect(
          tester
              .widget<OutlinedButton>(_key('catalog-activity-down-2'))
              .onPressed,
          isNotNull,
        );
        await tapRowHeader(tester, catalogScroll, 2);

        final yogaRow = _key('catalog-activity-13');
        await tester.scrollUntilVisible(
          yogaRow,
          200,
          scrollable: catalogScroll,
        );
        await tapRowHeader(tester, catalogScroll, 13);
        final archiveYoga = find.descendant(
          of: yogaRow,
          matching: find.text('В архив'),
        );
        await reveal(tester, archiveYoga, catalogScroll);
        await tester.tap(archiveYoga);
        await tester.pumpAndSettle();
        expect(find.text('Архивировать «Йога у моря»?'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('В архив'),
          ),
        );
        await tester.pumpAndSettle();

        // Archive tab: listed with a restore button; restore it.
        await tester.tap(find.text('Архив (1)'));
        await tester.pumpAndSettle();
        final restoreYoga = _key('catalog-restore-13');
        expect(restoreYoga.hitTestable(), findsOneWidget);
        expect(find.text('Йога у моря'), findsOneWidget);
        expect(find.text('В записи'), findsOneWidget);
        await capture('catalog-archive');
        await tester.tap(restoreYoga);
        await tester.pumpAndSettle();
        expect(find.text('Архив пуст'), findsOneWidget);

        // (c) Deleting a used starter activity is blocked.
        await tester.tap(find.text('Активные'));
        await tester.pumpAndSettle();
        tester.state<ScrollableState>(catalogScroll).position.jumpTo(0);
        await tester.pumpAndSettle();
        final walkRow = _key('catalog-activity-1');
        await tester.scrollUntilVisible(
          walkRow,
          200,
          scrollable: catalogScroll,
        );
        await tapRowHeader(tester, catalogScroll, 1);
        await tester.pumpAndSettle();
        final deleteWalk = find.descendant(
          of: walkRow,
          matching: find.text('Удалить'),
        );
        await reveal(tester, deleteWalk, catalogScroll);
        await tester.tap(deleteWalk);
        await tester.pumpAndSettle();
        expect(find.text('Удалить «Прогулка» нельзя'), findsOneWidget);
        await tester.tap(find.text('Понятно'));
        await tester.pumpAndSettle();
        expect(walkRow, findsOneWidget);
        expect(
          find.descendant(of: walkRow, matching: find.text('Использована')),
          findsOneWidget,
        );
        await tapRowHeader(tester, catalogScroll, 1);
        await tester.pumpAndSettle();

        // (d) Per-group add in «Движение» with a compound emoji.
        final movementAdd = _key('catalog-group-add-1');
        await tester.scrollUntilVisible(
          movementAdd,
          200,
          scrollable: catalogScroll,
        );
        await tester.tap(movementAdd);
        await tester.pumpAndSettle();
        await tester.enterText(
          _key('activity-editor-name'),
          'Работа за ноутбуком',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.tap(_key('activity-editor-next'));
        await tester.pumpAndSettle();
        // «Движение» is preselected from the per-group add button.
        expect(_key('activity-editor-group-1'), findsOneWidget);
        await tester.tap(_key('activity-editor-next'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          _key('activity-editor-emoji'),
          200,
          scrollable: editorScroll('activity-editor-save'),
        );
        await tester.enterText(_key('activity-editor-emoji'), '👩🏽‍💻');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.tap(_key('activity-editor-save'));
        await tester.pumpAndSettle();

        // The created row shows the compound emoji.
        await tester.scrollUntilVisible(
          _key('catalog-activity-14'),
          200,
          scrollable: catalogScroll,
        );
        expect(find.text('Работа за ноутбуком'), findsOneWidget);
        expect(find.text('👩🏽‍💻'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await deleteDatabase(dbPath);
      }
    },
  );
}