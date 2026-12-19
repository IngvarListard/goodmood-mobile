import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity_picker.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/entry_schema.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/insights/insight_schema.dart';
import 'package:goodmood_mobile/insights/insight_ui.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/portability/mobile_backup.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

// Сквозной синтетический сценарий 7.2 и 7.3 на Android-эмуляторе:
// две фазы с реальной остановкой процесса между ними.
//   flutter test --no-uninstall --dart-define=insightFlowPhase=seed \
//     integration_test/personal_insights_flow_test.dart -d <emulator>
//   adb shell am force-stop dev.goodmood.app   (проверить пустой pidof)
//   включить авиарежим
//   flutter test --no-uninstall --dart-define=insightFlowPhase=verify \
//     integration_test/personal_insights_flow_test.dart -d <emulator>
//
// Кадры для визуального свидетельства (360 dp, синтетика):
//   --dart-define=CAPTURE_PERSONAL_INSIGHTS_SCREENSHOTS=true
// Каждый путь печатается как PERSONAL_INSIGHTS_CAPTURE <path>; забрать:
//   adb exec-out run-as dev.goodmood.app cat '<path>' > <name>.png
// Остановка на состояниях для ручного `adb exec-out screencap -p` (видимый
// эмулятор, без Flutter-скриншота):
//   --dart-define=INSIGHT_FLOW_PAUSE_STATES=feed,library,form,conditions
// На паузе появляется файл databases/personal-insights-paused-<state>;
// в это время снять кадр, затем продолжить:
//   adb exec-out screencap -p > <state>.png
//   adb shell run-as dev.goodmood.app touch databases/personal-insights-continue
// Состояния seed: entry-form, feed, library, form, conditions, feed-match,
// detail, matches, library-assigned, feed-hidden. Verify: restart-feed,
// restart-library, restart-detail, before-restore, restored-feed,
// restored-library. Таймаут паузы: INSIGHT_FLOW_PAUSE_TIMEOUT_SECONDS
// (по умолчанию 120 с). Русский демо-вариант: --dart-define=insightFlowRu=true
// в обеих фазах. Тест не доказывает iOS, SAF/Keystore, системный бэкап
// Android или пользовательскую приёмку 7.4.

const _phase = String.fromEnvironment('insightFlowPhase');
const _captureScreenshots = bool.fromEnvironment(
  'CAPTURE_PERSONAL_INSIGHTS_SCREENSHOTS',
);
const _pauseStates = String.fromEnvironment('INSIGHT_FLOW_PAUSE_STATES');
const _pauseTimeoutSeconds = int.fromEnvironment(
  'INSIGHT_FLOW_PAUSE_TIMEOUT_SECONDS',
  defaultValue: 120,
);

final _binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

final _now = DateTime(2024, 5, 10, 9, 30);
const _ru = bool.fromEnvironment('insightFlowRu');
const _databaseName = 'synthetic_personal_insights_flow.db';
const _manualName = 'synthetic-personal-insights-manual.gmbackup';
const _safetyName = 'synthetic-personal-insights-safety.gmbackup';

const _legacyEntryNote = _ru
    ? 'Синтетическая прежняя запись после обновления'
    : 'Synthetic legacy entry kept after update';
const _trashedEntryNote = _ru
    ? 'Синтетическая запись в корзине'
    : 'Synthetic trashed entry';
const _legacyContext = _ru
    ? 'Синтетический прежний контекст'
    : 'Synthetic legacy context';
const _legacyAdvice1 = _ru
    ? 'Синтетический прежний совет первый'
    : 'Synthetic legacy advice first';
const _legacyAdvice2 = _ru
    ? 'Синтетический прежний совет второй'
    : 'Synthetic legacy advice second';
const _legacyAdvice3 = _ru
    ? 'Синтетический прежний совет третий'
    : 'Synthetic legacy advice third';
const _legacyIdentity = _ru
    ? 'Синтетическая прежняя идентичность'
    : 'Synthetic legacy identity';
const _newEntryNote = _ru
    ? 'Синтетическая запись для проверки подбора'
    : 'Synthetic new diary entry for matching';
const _newThoughtText = _ru
    ? 'Когда дел много, я записываю один важный пункт.\nОстальное может подождать до утра.'
    : 'Synthetic sudden thought about stepping back\nSecond line kept as written';

class _Preferences implements PreferencesStore {
  const _Preferences();

  @override
  Future<AppPreferences> read() async => AppPreferences(
    language: _ru ? AppLanguage.russian : AppLanguage.english,
    theme: AppTheme.light,
  );

  @override
  Future<void> write(AppPreferences value) async {}
}

Future<Uint8List> _copyArchive(Uint8List bytes, LegacyIdentity _) async =>
    Uint8List.fromList(bytes).asUnmodifiableView();

Finder _key(String value) => find.byKey(ValueKey(value));

Finder _verticalScroll(Finder parent) => find
    .descendant(
      of: parent,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .first;

Future<void> _reveal(
  WidgetTester tester,
  Finder finder,
  Finder scrollable,
) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
  await tester.pumpAndSettle();
  for (var i = 0; i < 8 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(scrollable, const Offset(0, -120));
    await tester.pumpAndSettle();
  }
  expect(finder.hitTestable(), findsOneWidget);
}

/// Прокручивает пассивный контейнер (Column/карточку без жеста) в видимую
/// область: hitTestable у такого layout-ключа зависит от промежутков между
/// детьми и не является его видимостью.
Future<void> _scrollToPassive(
  WidgetTester tester,
  Finder finder,
  Finder scrollable,
) async {
  await tester.pumpAndSettle();
  for (var i = 0; i < 16 && finder.evaluate().isEmpty; i++) {
    await tester.drag(scrollable, const Offset(0, -160));
    await tester.pumpAndSettle();
  }
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapNav(WidgetTester tester, String label) async {
  final bar = find.byType(NavigationBar);
  expect(bar, findsOneWidget);
  await _tap(tester, find.descendant(of: bar, matching: find.text(label)));
}

Future<void> _back(WidgetTester tester) async {
  for (final key in ['insight-detail-back', 'insight-form-back']) {
    final control = _key(key);
    if (control.evaluate().isNotEmpty) {
      await tester.tap(control);
      await tester.pumpAndSettle();
      return;
    }
  }
  final backButton = find.byType(BackButton);
  if (backButton.evaluate().isNotEmpty) {
    await tester.tap(backButton.last);
  } else {
    await tester.pageBack();
  }
  await tester.pumpAndSettle();
}

Future<void> _capture(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester,
  String name,
) async {
  if (!_captureScreenshots) return;
  if (tester.view.physicalSize.width / tester.view.devicePixelRatio != 360) {
    // Кадры сравниваются на 360 dp; фиксируем это в выводе прогона.
    // ignore: avoid_print
    print(
      'PERSONAL_INSIGHTS_VIEW dp=${tester.view.physicalSize.width / tester.view.devicePixelRatio}',
    );
  }
  if (!_surfaceConverted) {
    await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    _surfaceConverted = true;
  }
  final output = File(
    path.join(await getDatabasesPath(), 'personal-insights-$_phase-$name.png'),
  );
  await output.writeAsBytes(await binding.takeScreenshot(name));
  // ignore: avoid_print
  print('PERSONAL_INSIGHTS_CAPTURE ${output.path}');
}

var _surfaceConverted = false;

Future<void> _pause(WidgetTester tester, String state) async {
  final wanted = _pauseStates
      .split(',')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toSet();
  if (!wanted.contains(state)) return;
  final directory = await getDatabasesPath();
  final marker = File(path.join(directory, 'personal-insights-paused-$state'));
  final resume = File(path.join(directory, 'personal-insights-continue'));
  if (await resume.exists()) await resume.delete();
  await marker.writeAsString('$state\n');
  // ignore: avoid_print
  print('PERSONAL_INSIGHTS_PAUSE $state');
  try {
    await tester.runAsync(() async {
      final stopwatch = Stopwatch()..start();
      while (stopwatch.elapsed < Duration(seconds: _pauseTimeoutSeconds)) {
        if (await resume.exists()) {
          await resume.delete();
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    });
  } finally {
    if (await marker.exists()) await marker.delete();
  }
  await tester.pumpAndSettle();
  // ignore: avoid_print
  print('PERSONAL_INSIGHTS_PAUSE_DONE $state');
}

Future<void> _pumpApp(WidgetTester tester, String databasePath) async {
  await tester.pumpWidget(
    GoodMoodApp(
      now: () => _now,
      openStore: () =>
          EntryRepository.open(databasePath: databasePath, now: () => _now),
      preferencesStore: const _Preferences(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<void> _seedV15(String databasePath) async {
  await deleteDatabase(databasePath);
  final repository = await EntryRepository.open(
    databasePath: databasePath,
    now: () => _now,
  );
  final legacyId = await repository.create(
    Entry(
      date: DateTime(_now.year, _now.month, _now.day - 1),
      ratings: const {'mood': 2, 'energy': 8, 'anxiety': 2},
      note: _legacyEntryNote,
      eventMinuteOfDay: 9 * 60,
      stateLabel: StateLabel.anxiety,
    ),
    savedAt: DateTime(_now.year, _now.month, _now.day - 1, 9),
  );
  final trashedId = await repository.create(
    Entry(
      date: DateTime(_now.year, _now.month, _now.day - 2),
      ratings: const {'mood': 4, 'energy': 4, 'anxiety': 4},
      note: _trashedEntryNote,
      eventMinuteOfDay: 10 * 60,
    ),
    savedAt: DateTime(_now.year, _now.month, _now.day - 2, 10),
  );
  await repository.moveToTrash(trashedId);
  await repository.close();

  final db = await openDatabase(databasePath, singleInstance: false);
  try {
    for (final table in const [
      'insight_conditions',
      'insight_helped_events',
      'insight_card_dismissals',
      'insight_rotation',
    ]) {
      await db.execute('DROP TABLE IF EXISTS $table');
    }
    await db.execute('DROP TABLE IF EXISTS insights');
    await db.execute(InsightSchema.v15InsightsTable);
    final created = _now
        .subtract(const Duration(days: 5))
        .toUtc()
        .microsecondsSinceEpoch;
    final updated = _now
        .subtract(const Duration(hours: 2))
        .toUtc()
        .microsecondsSinceEpoch;
    await db.insert('insights', {
      'id': 1,
      'context': _legacyContext,
      'category': InsightCategory.coping.name,
      'advice': jsonEncode(const [
        _legacyAdvice1,
        _legacyAdvice2,
        _legacyAdvice3,
      ]),
      'identity': _legacyIdentity,
      'entry_id': legacyId,
      'created_at': created,
      'updated_at': updated,
      'deleted_at': null,
      'state_label': StateLabel.anxiety.name,
      'period_label': StateLabel.low.name,
    });
    await db.insert('insights', {
      'id': 2,
      'context': 'Synthetic trashed legacy context',
      'category': InsightCategory.general.name,
      'advice': jsonEncode(const ['Synthetic trashed advice']),
      'identity': null,
      'entry_id': null,
      'created_at': created,
      'updated_at': updated,
      'deleted_at': _now.toUtc().microsecondsSinceEpoch,
      'state_label': null,
      'period_label': null,
    });
    await db.insert('state_periods', {
      'start_date': EntrySchema.formatDay(
        DateTime(_now.year, _now.month, _now.day - 3),
      ),
      'end_date': null,
      'state_label': StateLabel.anxiety.name,
    });
    await db.setVersion(15);
  } finally {
    await db.close();
  }
}

Future<void> _fillRatings(
  WidgetTester tester,
  AppLocalizations l,
  Finder formScroll,
) async {
  for (final (label, score) in [
    ('${l.mood} (0–10)', '5'),
    ('${l.energy} (0–10)', '3'),
    ('${l.anxiety} (0–10)', '6'),
  ]) {
    final field = find.byKey(ValueKey(label));
    await tester.scrollUntilVisible(field, 150, scrollable: formScroll);
    await tester.enterText(field, score);
  }
}

Future<void> _createEntry(WidgetTester tester, AppLocalizations l) async {
  await _tap(tester, _key('root-new-entry'));
  expect(_key('create-entry'), findsOneWidget);
  expect(_key('create-insight'), findsOneWidget);
  await _tap(tester, _key('create-entry'));
  expect(find.byType(Form), findsOneWidget);
  expect(find.byType(NavigationBar), findsNothing);

  final formScroll = _verticalScroll(find.byType(Form));
  // Время события по умолчанию для новой записи за сегодня берётся из
  // внедрённого now (09:30) и попадает в окно актуальности подбора.
  await _fillRatings(tester, l, formScroll);
  final noteField = find.byKey(ValueKey(l.note));
  await tester.scrollUntilVisible(noteField, 150, scrollable: formScroll);
  await tester.enterText(noteField, _newEntryNote);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await _pause(tester, 'entry-form');
  final next = _key('entry-next');
  await tester.scrollUntilVisible(next, 250, scrollable: formScroll);
  await tester.pumpAndSettle();
  await tester.tap(next);
  await tester.pumpAndSettle();
  expect(find.byType(ActivityPicker), findsOneWidget);
  await tester.tap(_key('activities-save'));
  await tester.pumpAndSettle();
  expect(find.byType(HistoryScreen), findsOneWidget);
}

Future<void> _createAssignedInsight(
  WidgetTester tester,
  AppLocalizations l,
) async {
  await _tap(tester, _key('root-new-entry'));
  await _tap(tester, _key('create-insight'));
  expect(_key('insight-form-screen'), findsOneWidget);

  await tester.enterText(_key('insight-text-field'), _newThoughtText);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await _capture(_binding, tester, 'new-thought-form');
  await _pause(tester, 'form');
  await _tap(tester, _key('insight-conditions-open'));
  expect(_key('conditions-editor-screen'), findsOneWidget);

  await _tap(tester, _key('condition-add'));
  await _tap(tester, _key('condition-scale-mood'));
  await _tap(tester, _key('condition-preset-mood-mid'));
  await _tap(tester, _key('condition-add'));
  await _tap(tester, _key('condition-scale-energy'));
  await _tap(tester, _key('condition-preset-energy-low'));
  await _capture(_binding, tester, 'conditions-presets');
  await _pause(tester, 'conditions');
  await _tap(tester, _key('condition-save'));
  expect(_key('insight-form-screen'), findsOneWidget);
  await _tap(tester, _key('insight-form-save'));
  expect(find.byType(HistoryScreen), findsOneWidget);
}

Future<void> _openLibraryTab(
  WidgetTester tester,
  AppLocalizations l,
  String tabKey,
) async {
  await _tapNav(tester, l.insightsTitle);
  expect(_key('insight-library-screen'), findsOneWidget);
  await _tap(tester, _key(tabKey));
}

Future<void> _verifyLegacyInsight(
  WidgetTester tester,
  AppLocalizations l,
) async {
  await _openLibraryTab(tester, l, 'insight-tab-unassigned');
  expect(_key('insight-card-1'), findsOneWidget);
  await _tap(tester, _key('insight-card-1'));
  expect(_key('insight-detail-screen'), findsOneWidget);
  expect(find.text(_legacyContext), findsOneWidget);
  final detailScroll = _verticalScroll(_key('insight-detail-screen'));
  for (final paragraph in const [
    _legacyAdvice1,
    _legacyAdvice2,
    _legacyAdvice3,
  ]) {
    await _reveal(tester, find.text(paragraph), detailScroll);
    expect(find.text(paragraph), findsOneWidget);
  }
  await _back(tester);
  expect(_key('insight-library-screen'), findsOneWidget);
}

Future<void> _clearSnackBars(WidgetTester tester) async {
  final messenger = find.byType(ScaffoldMessenger);
  if (messenger.evaluate().isNotEmpty) {
    tester.state<ScaffoldMessengerState>(messenger.first).clearSnackBars();
    await tester.pumpAndSettle();
  }
}

Future<void> _assertHelpedHistory(
  WidgetTester tester,
  AppLocalizations l,
  Finder detailScroll,
  int expected,
) async {
  final detail = _key('insight-detail-screen');
  final history = _key('insight-helped-history');
  await _scrollToPassive(tester, history, detailScroll);
  expect(history, findsOneWidget);
  expect(
    find.descendant(
      of: detail,
      matching: find.text(l.libraryHelpedCount(expected)),
    ),
    findsOneWidget,
  );
  final dateLabel = formatInsightDateTime(tester.element(detail), _now);
  expect(
    find.descendant(of: history, matching: find.text(dateLabel)),
    findsNWidgets(expected),
  );
  final eventRows = find.descendant(
    of: history,
    matching: find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('insight-helped-event-');
    }),
  );
  expect(eventRows, findsNWidgets(expected));
}

Future<void> _verifyPersistedState(
  WidgetTester tester,
  AppLocalizations l,
  String capturePrefix,
  String pausePrefix,
  int expectedHelped,
) async {
  // Лента: новая запись и прежняя запись на месте; блок скрыт на сегодня.
  final feedScroll = _verticalScroll(find.byType(HistoryScreen));
  await _reveal(tester, find.text(_newEntryNote), feedScroll);
  expect(find.text(_newEntryNote), findsOneWidget);
  await _reveal(tester, find.text(_legacyEntryNote), feedScroll);
  expect(find.text(_legacyEntryNote), findsOneWidget);
  expect(_key('insight-carousel'), findsNothing);
  tester.state<ScrollableState>(feedScroll).position.jumpTo(0);
  await tester.pumpAndSettle();
  await _capture(_binding, tester, '$capturePrefix-feed-hidden');
  await _pause(tester, '$pausePrefix-feed');

  await _openLibraryTab(tester, l, 'insight-tab-assigned');
  expect(_key('insight-card-3'), findsOneWidget);
  expect(_key('insight-helped-count-3'), findsOneWidget);
  expect(
    find.descendant(
      of: _key('insight-helped-count-3'),
      matching: find.text('$expectedHelped'),
    ),
    findsOneWidget,
  );
  await _capture(_binding, tester, '$capturePrefix-library-assigned');
  await _pause(tester, '$pausePrefix-library');
  await _tap(tester, _key('insight-card-3'));
  expect(_key('insight-detail-screen'), findsOneWidget);
  expect(find.text(_newThoughtText), findsOneWidget);
  final persistedDetailScroll = _verticalScroll(_key('insight-detail-screen'));
  await _assertHelpedHistory(tester, l, persistedDetailScroll, expectedHelped);
  await _capture(_binding, tester, '$capturePrefix-detail');
  await _pause(tester, '$pausePrefix-detail');
  await _back(tester);
  await _tap(tester, _key('insight-tab-unassigned'));
  expect(_key('insight-card-1'), findsOneWidget);
}

Future<void> _openDetailHelped(WidgetTester tester, AppLocalizations l) async {
  await _openLibraryTab(tester, l, 'insight-tab-assigned');
  await _tap(tester, _key('insight-card-3'));
  expect(_key('insight-detail-screen'), findsOneWidget);
  final detailScroll = _verticalScroll(_key('insight-detail-screen'));
  await _reveal(tester, _key('insight-detail-helped'), detailScroll);
  await _tap(tester, _key('insight-detail-helped'));
  await _assertHelpedHistory(tester, l, detailScroll, 2);
}

Future<void> _restoreCopies(
  WidgetTester tester,
  String databasePath,
  String manualPath,
  String safetyPath,
) async {
  final manual = MobileBackup.parse(
    Uint8List.fromList(await File(manualPath).readAsBytes()),
  );
  final repo = await EntryRepository.open(
    databasePath: databasePath,
    now: () => _now,
  );
  try {
    // S1 (с двумя отметками) сохраняем как страховочную копию перед заменой.
    final safety = await repo.createMobileBackup(openArchive: _copyArchive);
    final safetyBytes = safety.encode();
    await File(safetyPath).writeAsBytes(safetyBytes);
    final safetyCopy = MobileBackup.parse(Uint8List.fromList(safetyBytes));

    expect((await repo.previewMobileRestore(manual)).hasUserData, isTrue);
    expect(
      await repo.restoreMobileBackup(
        manual,
        safetyCopy: safetyCopy,
        sealArchive: _copyArchive,
      ),
      isTrue,
    );
    final restoredManual = await repo.readInsights();
    final thought = restoredManual.singleWhere((item) => item.id == 3);
    expect(thought.text, _newThoughtText);
    expect(thought.conditions.map((c) => (c.scaleId, c.from, c.to)).toList(), [
      ('mood', 4, 6),
      ('energy', 0, 3),
    ]);
    expect(thought.helpedEvents, hasLength(1));
    expect(
      restoredManual.any((item) => item.id == 1 && item.text == null),
      isTrue,
    );
    expect(restoredManual.map((item) => item.id), unorderedEquals([1, 3]));
    // trashed:true возвращает только удалённые мысли, не объединение.
    final trashedAfterManual = (await repo.readInsights(trashed: true))
        .map((item) => item.id)
        .toList();
    expect(trashedAfterManual, [2]);
    expect(
      (await repo.readAll()).map((item) => item.id),
      unorderedEquals([1, 3]),
    );
    expect((await repo.readTrash()).map((item) => item.id).toList(), [2]);
    expect(await repo.isHidden(_now), isTrue);
    final manualTables = await repo.createMobileBackup(
      openArchive: _copyArchive,
    );
    expect(manualTables.tables['insight_helped_events']!.length, 1);
    expect(manualTables.tables['insight_conditions']!.length, 2);
    expect(manualTables.tables['dismissals']!.length, 1);
    expect(
      manualTables.tables['insight_rotation'],
      manual.tables['insight_rotation'],
    );

    // Возвращаем S1 из страховочной копии, сохранив текущее состояние S0
    // как новую страховочную копию для обратной замены.
    final beforeSafetyRestore = await repo.createMobileBackup(
      openArchive: _copyArchive,
    );
    expect(
      await repo.restoreMobileBackup(
        safetyCopy,
        safetyCopy: beforeSafetyRestore,
        sealArchive: _copyArchive,
      ),
      isTrue,
    );
    final restoredSafety = await repo.readInsights();
    final safetyThought = restoredSafety.singleWhere((item) => item.id == 3);
    expect(safetyThought.helpedEvents, hasLength(2));
    expect(safetyThought.conditions, hasLength(2));
    expect(restoredSafety.map((item) => item.id), unorderedEquals([1, 3]));
    final trashedAfterSafety = (await repo.readInsights(trashed: true))
        .map((item) => item.id)
        .toList();
    expect(trashedAfterSafety, [2]);
    expect((await repo.readTrash()).map((item) => item.id).toList(), [2]);
    expect(await repo.isHidden(_now), isTrue);
    final afterSafety = await repo.createMobileBackup(
      openArchive: _copyArchive,
    );
    for (final table in const [
      'insights',
      'insight_conditions',
      'insight_helped_events',
      'dismissals',
      'insight_card_dismissals',
      'insight_rotation',
      'entries',
      'entry_ratings',
      'state_periods',
    ]) {
      expect(
        afterSafety.tables[table],
        safetyCopy.tables[table],
        reason: 'safety copy keeps $table',
      );
    }
  } finally {
    await repo.close();
  }
}

void main() {
  final binding = _binding;

  testWidgets(
    'personal insights offline update, thought match and copies ($_phase)',
    (tester) async {
      expect(Platform.isAndroid, isTrue);
      if (_phase != 'seed' && _phase != 'verify') {
        markTestSkipped(
          'Run with --dart-define=insightFlowPhase=seed then verify.',
        );
        return;
      }
      final directory = await getDatabasesPath();
      final databasePath = path.join(directory, _databaseName);
      final manualPath = path.join(directory, _manualName);
      final safetyPath = path.join(directory, _safetyName);

      if (_phase == 'seed') {
        await deleteDatabase(databasePath);
        for (final file in [manualPath, safetyPath]) {
          final handle = File(file);
          if (await handle.exists()) await handle.delete();
        }
        await _seedV15(databasePath);
        await _pumpApp(tester, databasePath);
        final l = AppLocalizations.of(
          tester.element(find.byType(NavigationBar)),
        )!;

        // Обновление v15 → v16: прежние данные на месте, метки не стали
        // условиями, мысли без условий не подбираются автоматически.
        expect(find.byType(HistoryScreen), findsOneWidget);
        expect(_key('insight-carousel'), findsNothing);
        await _verifyLegacyInsight(tester, l);
        await _capture(binding, tester, '01-library-legacy-unassigned');
        await _pause(tester, 'library');

        // 7.3: дневник без инсайтов — новая запись через центральное меню.
        await _tapNav(tester, l.feedTitle);
        await _createEntry(tester, l);
        final createdFeedScroll = _verticalScroll(find.byType(HistoryScreen));
        await _reveal(tester, find.text(_newEntryNote), createdFeedScroll);
        expect(find.text(_newEntryNote), findsOneWidget);
        expect(_key('insight-carousel'), findsNothing);
        await _capture(binding, tester, '02-diary-without-insights');
        await _pause(tester, 'feed');

        // Внезапная мысль без метки и классификации, затем условия с пресетами.
        await _createAssignedInsight(tester, l);
        expect(_key('insight-carousel'), findsOneWidget);
        expect(_key('insight-carousel-card-3'), findsOneWidget);
        expect(_key('insight-carousel-basis'), findsOneWidget);
        await _capture(binding, tester, '03-feed-exact-match');
        await _pause(tester, 'feed-match');

        // Полный текст, «Мне помогло», подборка с точными (близких нет).
        await _tap(tester, _key('insight-carousel-card-3'));
        expect(_key('insight-detail-screen'), findsOneWidget);
        expect(find.text(_newThoughtText), findsOneWidget);
        final carouselDetailScroll = _verticalScroll(
          _key('insight-detail-screen'),
        );
        await _reveal(
          tester,
          _key('insight-detail-helped'),
          carouselDetailScroll,
        );
        await _tap(tester, _key('insight-detail-helped'));
        await _assertHelpedHistory(tester, l, carouselDetailScroll, 1);
        await _capture(binding, tester, '04-detail-helped');
        await _pause(tester, 'detail');
        await _back(tester);
        expect(_key('insight-carousel'), findsOneWidget);
        await _tap(tester, _key('insight-carousel-all'));
        expect(_key('insight-matches-screen'), findsOneWidget);
        final matchesScroll = _verticalScroll(_key('insight-matches-screen'));
        await _reveal(
          tester,
          _key('insight-matches-card-exact-3'),
          matchesScroll,
        );
        expect(_key('insight-matches-card-exact-3'), findsOneWidget);
        await _scrollToPassive(
          tester,
          _key('insight-matches-near'),
          matchesScroll,
        );
        expect(_key('insight-matches-near'), findsOneWidget);
        expect(_key('insight-matches-card-near-3'), findsNothing);
        await _capture(binding, tester, '05-matches-exact');
        await _pause(tester, 'matches');
        await _back(tester);

        // Назначенная мысль в библиотеке — до скрытия блока и без снекбара.
        await _openLibraryTab(tester, l, 'insight-tab-assigned');
        expect(_key('insight-card-3'), findsOneWidget);
        await _clearSnackBars(tester);
        await _capture(binding, tester, '06-library-assigned');
        await _pause(tester, 'library-assigned');

        // Скрытие блока на сегодня; библиотека остаётся доступной.
        await _tapNav(tester, l.feedTitle);
        expect(_key('insight-carousel'), findsOneWidget);
        await _tap(tester, _key('insight-carousel-hide-block'));
        expect(_key('insight-carousel'), findsNothing);
        await _capture(binding, tester, '07-feed-block-hidden');
        await _pause(tester, 'feed-hidden');
        await _closeApp(tester);

        // Снимок SQLite после пути: старый период открыт, legacy поля и новая
        // мысль/условия/отметка/скрытие/ротация сохранены.
        final db = await openDatabase(databasePath, singleInstance: false);
        try {
          expect(await db.getVersion(), 16);
          final periods = await db.query('state_periods');
          expect(periods, hasLength(1));
          expect(periods.single['end_date'], isNull);
          expect(periods.single['state_label'], StateLabel.anxiety.name);
          final legacy = await db.query(
            'insights',
            where: 'id = ?',
            whereArgs: [1],
          );
          expect(legacy.single['context'], _legacyContext);
          expect(legacy.single['text'], isNull);
          expect(jsonDecode(legacy.single['advice'] as String), [
            _legacyAdvice1,
            _legacyAdvice2,
            _legacyAdvice3,
          ]);
          final conditions = await db.query(
            'insight_conditions',
            where: 'insight_id = ?',
            whereArgs: [3],
            orderBy: 'position',
          );
          expect(
            conditions.map(
              (row) => (row['scale_id'], row['min_value'], row['max_value']),
            ),
            [('mood', 4, 6), ('energy', 0, 3)],
          );
          final helped = await db.query(
            'insight_helped_events',
            where: 'insight_id = ?',
            whereArgs: [3],
          );
          expect(helped, hasLength(1));
          final dismissals = await db.query('dismissals');
          expect(dismissals.map((row) => row['day']), [
            EntrySchema.formatDay(_now),
          ]);
          final rotation = await db.query('insight_rotation');
          expect(rotation, hasLength(1));
        } finally {
          await db.close();
        }

        // Ручная копия текущего состояния для фазы после перезапуска.
        final repository = await EntryRepository.open(
          databasePath: databasePath,
          now: () => _now,
        );
        try {
          final manual = await repository.createMobileBackup(
            openArchive: _copyArchive,
          );
          await File(manualPath).writeAsBytes(manual.encode());
        } finally {
          await repository.close();
        }
        // ignore: avoid_print
        print('PERSONAL_INSIGHTS_SEED_DONE');
        return;
      }

      // Фаза verify: холодный запуск после force-stop в авиарежиме.
      addTearDown(() async {
        await deleteDatabase(databasePath);
        for (final file in [manualPath, safetyPath]) {
          final handle = File(file);
          if (await handle.exists()) await handle.delete();
        }
      });
      expect(await File(databasePath).exists(), isTrue);
      expect(await File(manualPath).exists(), isTrue);
      await _pumpApp(tester, databasePath);
      final l = AppLocalizations.of(
        tester.element(find.byType(NavigationBar)),
      )!;

      await _verifyPersistedState(tester, l, '08-restart', 'restart', 1);
      // Вторая осознанная отметка «Мне помогло» создаёт S1 (два события).
      await _openDetailHelped(tester, l);
      await _capture(binding, tester, '09-before-restore');
      await _pause(tester, 'before-restore');
      await _closeApp(tester);

      await _restoreCopies(tester, databasePath, manualPath, safetyPath);

      // UI после восстановления ручной и страховочной копий видит сохранённые
      // историю, корзину, скрытие, текст, условия и отметки.
      await _pumpApp(tester, databasePath);
      final l2 = AppLocalizations.of(
        tester.element(find.byType(NavigationBar)),
      )!;
      await _verifyPersistedState(tester, l2, '10-restored', 'restored', 2);
      await _closeApp(tester);
      // ignore: avoid_print
      print('PERSONAL_INSIGHTS_VERIFY_DONE');
    },
  );
}
