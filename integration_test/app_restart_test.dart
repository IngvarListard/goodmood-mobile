// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity_picker.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:goodmood_mobile/scales/diary_scale_editor.dart';
import 'package:integration_test/integration_test.dart';

import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

// Две фазы одного доказательства: seed пишет через UI в боевой путь БД,
// read запускается после force-stop и офлайн и обязан увидеть ту же запись.
const phase = String.fromEnvironment('restartPhase');
const runId = String.fromEnvironment('restartRun', defaultValue: 'default');
const note = '<synthetic> restart offline keeps this entry ($runId)';
const scaleName = 'Stamina';

// Кадры для визуальной приёмки 4.2; без define доказательство не зависит
// от преобразования поверхности.
const captureScreenshots = bool.fromEnvironment('CAPTURE_RESTART_SCREENSHOTS');

class _EnglishPreferences implements PreferencesStore {
  @override
  Future<AppPreferences> read() async =>
      const AppPreferences(language: AppLanguage.english);

  @override
  Future<void> write(AppPreferences value) async {}
}

/// Доскролливает элемент, пока он не выйдет из-под закреплённой панели.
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

Finder _pickerScroll() => find.descendant(
  of: find.byType(ActivityPicker),
  matching: find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.down,
  ),
);

Finder _historyCard() => find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == '_HistoryCard',
);

Finder _activityChipsRow() => find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == '_ActivityChipsRow',
);

var _surfaceConverted = false;
Future<void> capture(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester,
  String name,
) async {
  if (!captureScreenshots) return;
  if (!_surfaceConverted) {
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    _surfaceConverted = true;
  }
  final output = File(
    path.join(await getDatabasesPath(), 'activity-restart-$name.png'),
  );
  await output.writeAsBytes(await binding.takeScreenshot(name));
  // ignore: avoid_print
  print('ACTIVITY_RESTART_CAPTURE ${output.path}');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('diary entry survives a full offline restart ($phase)', (
    tester,
  ) async {
    // Без --dart-define=restartPhase тест не имеет доказательной силы: две фазы
    // запускаются вручную, с force-stop и офлайн между ними.
    if (phase.isEmpty) {
      markTestSkipped('Run with --dart-define=restartPhase=seed then read.');
      return;
    }
    await tester.pumpWidget(
      GoodMoodApp(preferencesStore: _EnglishPreferences()),
    );
    await tester.pumpAndSettle();

    if (phase == 'read') {
      expect(find.text(note), findsOneWidget);

      // Лента: две записи, у первой — обе активности без вытеснения в «+N»,
      // у второй (создана без активностей) строки активностей нет вовсе.
      final cards = _historyCard();
      expect(cards, findsNWidgets(2));
      final noteCard = find.ancestor(of: find.text(note), matching: cards);
      expect(noteCard, findsOneWidget);
      expect(
        find.descendant(of: noteCard, matching: _activityChipsRow()),
        findsOneWidget,
      );
      expect(
        find.descendant(of: noteCard, matching: find.text('Walk')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: noteCard, matching: find.text('Reading')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: noteCard, matching: find.text('$scaleName  0')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: noteCard,
          matching: find.byKey(const ValueKey('feed-activities-overflow')),
        ),
        findsNothing,
      );
      final otherCards = <Finder>[
        for (var i = 0; i < 2; i++)
          if (find
              .descendant(of: cards.at(i), matching: find.text(note))
              .evaluate()
              .isEmpty)
            cards.at(i),
      ];
      expect(otherCards, hasLength(1));
      final noActivityCard = otherCards.single;
      expect(
        find.descendant(of: noActivityCard, matching: _activityChipsRow()),
        findsNothing,
      );
      expect(
        find.descendant(
          of: noActivityCard,
          matching: find.byKey(const ValueKey('feed-activities-overflow')),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: noActivityCard,
          matching: find.textContaining(scaleName),
        ),
        findsNothing,
      );
      await capture(binding, tester, 'feed');

      await tester.tap(find.text(note));
      await tester.pumpAndSettle();
      expect(find.textContaining('Time: '), findsOneWidget);
      expect(find.textContaining('Added: '), findsOneWidget);
      expect(find.text('$scaleName: 0'), findsOneWidget);
      expect(find.text('No entries yet.'), findsNothing);
      expect(find.text('Activities (2)'), findsOneWidget);
      expect(find.text('Walk'), findsOneWidget);
      expect(find.text('Reading'), findsOneWidget);
      await capture(binding, tester, 'detail');

      // Правка активностей из детали: попадаем в чистый пикер без формы,
      // снимаем «Прогулка» и после сохранения видим только «Чтение».
      final detailScroll = find
          .descendant(
            of: find.byType(EntryDetail),
            matching: find.byType(Scrollable),
          )
          .first;
      final editActivities = find.byKey(
        const ValueKey('entry-edit-activities'),
      );
      await tester.scrollUntilVisible(
        editActivities,
        150,
        scrollable: detailScroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(editActivities);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityPicker), findsOneWidget);
      expect(find.byType(Form), findsNothing);
      await capture(binding, tester, 'direct-editor');
      final walk = find.byKey(const ValueKey('activity-1'));
      await reveal(tester, walk, _pickerScroll());
      await tester.tap(walk);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('activities-save')));
      await tester.pumpAndSettle();
      expect(find.text('Activities (1)'), findsOneWidget);
      expect(find.text('Reading'), findsOneWidget);
      expect(find.text('Walk'), findsNothing);
      await capture(binding, tester, 'detail-updated');
      return;
    }

    expect(phase, 'seed');
    final navigation = find.byType(NavigationBar);
    Finder nav(String label) =>
        find.descendant(of: navigation, matching: find.text(label));
    await tester.tap(nav('Settings'));
    await tester.pumpAndSettle();
    final scales = find.byKey(const ValueKey('settings-diary-scales'));
    await tester.ensureVisible(scales);
    await tester.tap(scales);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add scale'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('scale-name')), scaleName);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final scaleEditorScroll = find
        .descendant(
          of: find.byType(DiaryScaleEditor),
          matching: find.byType(Scrollable),
        )
        .first;
    final direct = find.byKey(const ValueKey('scale-contribution-direct'));
    await reveal(tester, direct, scaleEditorScroll);
    await tester.tap(direct);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('scale-save')));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(nav('Feed'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('root-new-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('event-time')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    final formScroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    for (final pair in [
      ('Mood (0–10)', '3'),
      ('Energy (0–10)', '7'),
      ('Anxiety (0–10)', '4'),
      ('$scaleName (0–10)', '0'),
    ]) {
      final field = find.byKey(ValueKey(pair.$1));
      await tester.scrollUntilVisible(field, 150, scrollable: formScroll);
      await tester.enterText(field, pair.$2);
    }
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('Note')),
      250,
      scrollable: formScroll,
    );
    await tester.enterText(find.byKey(const ValueKey('Note')), note);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('entry-next'));
    await tester.scrollUntilVisible(next, 250, scrollable: formScroll);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();
    // Первая запись: «Прогулка» (id 1) и «Чтение» (id 10); второе имя лежит
    // ниже закреплённого футера, поэтому его показывает reveal.
    expect(find.byType(ActivityPicker), findsOneWidget);
    final pickerScroll = _pickerScroll();
    final walk = find.byKey(const ValueKey('activity-1'));
    await reveal(tester, walk, pickerScroll);
    await tester.tap(walk);
    await tester.pumpAndSettle();
    final reading = find.byKey(const ValueKey('activity-10'));
    await reveal(tester, reading, pickerScroll);
    await tester.tap(reading);
    await tester.pumpAndSettle();
    expect(
      tester.widget<ActivityPicker>(find.byType(ActivityPicker)).selection,
      {1, 10},
    );
    await tester.tap(find.byKey(const ValueKey('activities-save')));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.text(note), findsOneWidget);

    // Вторая запись без активностей: форма → оценки → Next → Save с пустым
    // выбором, чтобы read доказал оба вида карточек.
    await tester.tap(find.byKey(const ValueKey('root-new-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-entry')));
    await tester.pumpAndSettle();
    final secondScroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    for (final pair in [
      ('Mood (0–10)', '5'),
      ('Energy (0–10)', '6'),
      ('Anxiety (0–10)', '2'),
    ]) {
      final field = find.byKey(ValueKey(pair.$1));
      await tester.scrollUntilVisible(field, 150, scrollable: secondScroll);
      await tester.enterText(field, pair.$2);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final secondNext = find.byKey(const ValueKey('entry-next'));
    await tester.scrollUntilVisible(secondNext, 250, scrollable: secondScroll);
    await tester.pumpAndSettle();
    await tester.tap(secondNext);
    await tester.pumpAndSettle();
    expect(find.byType(ActivityPicker), findsOneWidget);
    expect(
      tester.widget<ActivityPicker>(find.byType(ActivityPicker)).selection,
      isEmpty,
    );
    await tester.tap(find.byKey(const ValueKey('activities-save')));
    await tester.pumpAndSettle();
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.text(note), findsOneWidget);
    expect(_historyCard(), findsNWidgets(2));
  });
}
