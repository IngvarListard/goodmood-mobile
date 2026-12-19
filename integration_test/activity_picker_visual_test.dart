import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity.dart';
import 'package:goodmood_mobile/activities/activity_picker.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

const _captureScreenshots = bool.fromEnvironment(
  'CAPTURE_ACTIVITY_PICKER_SCREENSHOTS',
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

Future<void> _capture(
  IntegrationTestWidgetsFlutterBinding binding,
  String directory,
  String name,
) async {
  final output = File(path.join(directory, 'activity-picker-$name.png'));
  await output.writeAsBytes(await binding.takeScreenshot(name));
  // ignore: avoid_print
  print('ACTIVITY_PICKER_CAPTURE ${output.path}');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture the real Russian light picker at 360 dp', (
    tester,
  ) async {
    expect(Platform.isAndroid, isTrue);
    final directory = await getDatabasesPath();
    final dbPath = path.join(
      directory,
      'synthetic_picker_${DateTime.now().microsecondsSinceEpoch}.db',
    );
    final preferences = _RussianLightPreferences();
    try {
      final seed = await EntryRepository.open(databasePath: dbPath);
      final int yoga;
      try {
        final catalog = seed.activityCatalog;
        final starter = await catalog.readCatalog();
        final movement = starter.groups.singleWhere(
          (group) => group.nameKey == 'movement',
        );
        yoga = await catalog.createActivity(
          groupId: movement.id,
          name: 'Йога',
          icon: const ActivityIcon(activityEmojiIconKind, '🌿'),
        );
        await catalog.createGroup('Эксперименты');
      } finally {
        await seed.close();
      }
      await tester.pumpWidget(
        GoodMoodApp(
          openStore: () => EntryRepository.open(databasePath: dbPath),
          preferencesStore: preferences,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(_key('root-new-entry'));
      await tester.pumpAndSettle();
      await tester.tap(_key('create-entry'));
      await tester.pumpAndSettle();
      expect(find.byType(Form), findsOneWidget);
      final formScroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      for (final (label, score) in [
        ('Настроение', '5'),
        ('Энергия', '6'),
        ('Тревога', '2'),
      ]) {
        final field = _key('$label (0–10)');
        expect(field, findsOneWidget);
        await tester.scrollUntilVisible(field, 150, scrollable: formScroll);
        await tester.enterText(field, score);
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final next = _key('entry-next');
      await tester.scrollUntilVisible(next, 200, scrollable: formScroll);
      await tester.tap(next);
      await tester.pumpAndSettle();

      final picker = find.byType(ActivityPicker);
      final context = tester.element(picker);
      expect(Localizations.localeOf(context).languageCode, 'ru');
      expect(Theme.of(context).brightness, Brightness.light);
      final media = MediaQuery.of(context);
      expect(media.size.width, closeTo(360, 0.5));
      expect(media.textScaler.scale(16), closeTo(16, 0.01));
      final usable = Rect.fromLTRB(
        media.viewPadding.left,
        media.viewPadding.top,
        media.size.width - media.viewPadding.right,
        media.size.height - media.viewPadding.bottom,
      );
      // ignore: avoid_print
      print(
        'ACTIVITY_PICKER_VIEW dp=${media.size} dpr=${media.devicePixelRatio} '
        'usable=$usable scale=${media.textScaler.scale(16) / 16}',
      );

      final scroll = find.descendant(
        of: picker,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );
      final position = tester.state<ScrollableState>(scroll).position;
      final initialOffset = position.pixels;
      final save = _key('activities-save');
      final walk = _key('activity-1');
      final read = _key('activity-10');
      expect(save.hitTestable(), findsOneWidget);
      expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      expect(walk.hitTestable(), findsOneWidget);
      expect(find.text('Йога'), findsOneWidget);

      Map<String, Rect> geometry(String name) {
        final bounds = {
          'app-bar': tester.getRect(find.byType(AppBar)),
          for (final key in [
            'activities-search',
            'activity-add',
            'activities-save',
            for (final id in [1, 2, 3, yoga]) 'activity-$id',
          ])
            key: tester.getRect(_key(key)),
        }.map((key, rect) => MapEntry(key, rect.shift(-usable.topLeft)));
        // ignore: avoid_print
        print('ACTIVITY_PICKER_GEOMETRY $name dp from usable origin: $bounds');
        return bounds;
      }

      await binding.convertFlutterSurfaceToImage();
      await tester.pumpAndSettle();
      final emptyBounds = geometry('empty');
      await _capture(binding, directory, 'empty');
      await tester.tap(walk);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(read, 180, scrollable: scroll);
      for (var i = 0; i < 6 && read.hitTestable().evaluate().isEmpty; i++) {
        await tester.drag(scroll, const Offset(0, -120));
        await tester.pumpAndSettle();
      }
      expect(read.hitTestable(), findsOneWidget);
      expect(save.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(save).shift(-usable.topLeft),
        emptyBounds['activities-save'],
      );
      await tester.tap(read);
      await tester.pumpAndSettle();
      position.jumpTo(initialOffset);
      await tester.pumpAndSettle();
      expect(geometry('selected'), equals(emptyBounds));
      await _capture(binding, directory, 'selected');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await deleteDatabase(dbPath);
    }
  }, skip: !_captureScreenshots);
}
