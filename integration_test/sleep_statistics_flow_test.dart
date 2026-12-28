import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/portability/mobile_backup.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'historical_entry_fixture.dart';

// Dedicated Android emulator, portrait, offline for BOTH phases:
//   adb -s "$device" shell cmd connectivity airplane-mode enable
//   adb -s "$device" shell wm size 720x1600
//   adb -s "$device" shell wm density 320
//   flutter test --no-uninstall -d "$device" --dart-define=sleepFlowPhase=seed \
//     integration_test/sleep_statistics_flow_test.dart
//   adb -s "$device" shell am force-stop dev.goodmood.app
//   adb -s "$device" shell pidof dev.goodmood.app  # must be empty
//   flutter test --no-uninstall -d "$device" --dart-define=sleepFlowPhase=verify \
//     --dart-define=CAPTURE_SLEEP_STATISTICS=true \
//     integration_test/sleep_statistics_flow_test.dart
// Optional captures are private synthetic PNGs. For each SLEEP_CAPTURE path:
//   adb -s "$device" exec-out run-as dev.goodmood.app cat '<path>' > '<name>.png'
// Use a disposable device: the above changes its network and display settings.
// This exercises the app's repository/codec, not Android's file picker.
const _phase = String.fromEnvironment('sleepFlowPhase');
const _capture = bool.fromEnvironment('CAPTURE_SLEEP_STATISTICS');
final _now = DateTime(2026, 12, 16, 12);
DateTime _day(int age) => DateTime(_now.year, _now.month, _now.day - age);

// Newest first; matches the sleep episodes in design/statistics-sleep.html.
const _week = <List<int>>[
  [540, 120],
  [],
  [0],
  [435],
  [450, 45],
  [390],
  [480, 30],
];

class _Preferences implements PreferencesStore {
  _Preferences(this.value);
  AppPreferences value;

  @override
  Future<AppPreferences> read() async => value;

  @override
  Future<void> write(AppPreferences value) async => this.value = value;
}

Future<EntryRepository> _open(String filename) =>
    EntryRepository.open(databasePath: filename, now: () => _now);

Future<void> _seedV16(String filename) async {
  final repository = await _open(filename);
  final extraEpisodes = <int>[];
  try {
    for (var age = 0; age < _week.length; age++) {
      final episodes = _week[age];
      for (var i = 0; i < (episodes.isEmpty ? 1 : episodes.length); i++) {
        final id = await repository.create(
          Entry(
            date: _day(age),
            ratings: {'mood': 5 + age % 4, 'energy': 4 + age % 5, 'anxiety': 3},
            sleepMinutes: episodes.isEmpty ? null : episodes[i],
            eventMinuteOfDay: 8 * 60 + i * 60,
          ),
        );
        if (i > 0) extraEpisodes.add(id);
      }
    }
    await repository.scaleCatalog.setSeriesVisible('anxiety', false);
  } finally {
    await repository.close();
  }
  final db = await openDatabase(filename, singleInstance: false);
  try {
    // Historical records may contain sleep without the current required ratings.
    for (final id in extraEpisodes) {
      await db.delete('entry_ratings', where: 'entry_id = ?', whereArgs: [id]);
    }
    await restoreV16HiddenSeriesTrigger(db);
    expect(await db.getVersion(), 16);
  } finally {
    await db.close();
  }
}

Finder _key(String value) => find.byKey(ValueKey(value));
Finder _chip(String id) => find.descendant(
  of: _key('summary-series-$id'),
  matching: find.byType(FilterChip),
);

Future<AppLocalizations> _pumpStatistics(
  WidgetTester tester,
  String filename,
  AppLanguage language,
  AppTheme theme,
) async {
  await tester.pumpWidget(
    GoodMoodApp(
      now: () => _now,
      openStore: () => _open(filename),
      preferencesStore: _Preferences(
        AppPreferences(language: language, theme: theme),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final bar = find.byType(NavigationBar);
  final l = AppLocalizations.of(tester.element(bar))!;
  await tester.tap(find.descendant(of: bar, matching: find.text(l.summary)));
  await tester.pumpAndSettle();
  final summary = tester.element(find.byType(SummaryScreen));
  expect(
    Localizations.localeOf(summary).languageCode,
    language == AppLanguage.russian ? 'ru' : 'en',
  );
  expect(
    Theme.of(summary).brightness,
    theme == AppTheme.dark ? Brightness.dark : Brightness.light,
  );
  expect(tester.widget<FilterChip>(_chip('anxiety')).selected, isFalse);
  return l;
}

Future<void> _closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void _expectSleep(WidgetTester tester, {required bool visible}) {
  expect(tester.widget<FilterChip>(_chip(sleepSeriesId)).selected, visible);
  expect(
    tester.widget<Text>(_key('summary-axis-max')).data,
    visible ? '12' : '10',
  );
  expect(
    _key('summary-selected-value-sleep'),
    visible ? findsOneWidget : findsNothing,
  );
}

Future<void> _toggleSleep(WidgetTester tester) async {
  await tester.ensureVisible(_chip(sleepSeriesId));
  await tester.pumpAndSettle();
  await tester.tap(_chip(sleepSeriesId));
  await tester.pumpAndSettle();
}

Future<void> _show(WidgetTester tester, Finder target) async {
  final scroll = find.descendant(
    of: find.byType(SummaryScreen),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    ),
  ).first;
  await tester.scrollUntilVisible(target, 140, scrollable: scroll);
  await tester.pumpAndSettle();
}

Future<void> _selectChartDay(WidgetTester tester, int age) async {
  final chart = _key('summary-chart');
  await _show(tester, chart);
  final context = tester.element(chart);
  final labelWidth = MediaQuery.textScalerOf(context).scale(10) * 1.6;
  final inset = math.max(14.0, labelWidth / 2);
  final rect = tester.getRect(chart);
  final margin = math.min(inset, rect.width / 2);
  final span = rect.width - 2 * margin;
  final index = (_week.length - 1) - age;
  final x = margin + index * span / math.max(1, _week.length - 1);
  await tester.tapAt(Offset(rect.left + x, rect.center.dy));
  await tester.pumpAndSettle();
}

Future<Uint8List> _unexpectedArchive(Uint8List _, LegacyIdentity _) async =>
    throw StateError('The synthetic sleep fixture has no legacy archive');

Future<MobileBackup> _snapshot(EntryRepository repository) async {
  final original = await repository.createMobileBackup(
    openArchive: _unexpectedArchive,
  );
  final bytes = original.encode();
  final root = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  expect((root['version'], root['schemaVersion']), (7, 17));
  return MobileBackup.parse(bytes);
}

Future<void> _assertStoredWeek(EntryRepository repository) async {
  final summary = await repository.readSummary(days: 7, through: _day(0));
  expect(
    summary.days.map((day) => day.sleepMinutes),
    [510, 390, 495, 435, 0, null, 660],
  );
  expect(summary.averageSleepMinutes, 415);
  final scales = await repository.scaleCatalog.readAll();
  expect(scales.map((scale) => scale.id), isNot(contains(sleepSeriesId)));
}

Future<void> _roundTrip(String filename) async {
  final repository = await _open(filename);
  try {
    await _assertStoredWeek(repository);
    expect(await repository.scaleCatalog.readHiddenSeries(), {
      'anxiety',
      sleepSeriesId,
    });
    final manual = await _snapshot(repository);
    await repository.scaleCatalog.setSeriesVisible(sleepSeriesId, true);
    final added = await repository.create(
      Entry(
        date: _day(0),
        ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
        sleepMinutes: 30,
        eventMinuteOfDay: 13 * 60,
      ),
    );
    expect((await repository.previewMobileRestore(manual)).hasUserData, isTrue);
    final safety = await _snapshot(repository);
    expect(
      await repository.restoreMobileBackup(
        manual,
        safetyCopy: safety,
        sealArchive: _unexpectedArchive,
      ),
      isTrue,
    );
    expect(await repository.readById(added), isNull);
    await _assertStoredWeek(repository);
    expect(await repository.scaleCatalog.readHiddenSeries(), {
      'anxiety',
      sleepSeriesId,
    });
  } finally {
    await repository.close();
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var surfaceConverted = false;

  Future<void> capture(
    WidgetTester tester,
    String directory,
    String name,
  ) async {
    if (!_capture) return;
    if (!surfaceConverted) {
      await binding.convertFlutterSurfaceToImage();
      await tester.pumpAndSettle();
      surfaceConverted = true;
    }
    final file = File(path.join(directory, 'sleep-statistics-$name.png'));
    await file.writeAsBytes(await binding.takeScreenshot(name));
    // ignore: avoid_print
    print('SLEEP_CAPTURE ${file.path}');
  }

  testWidgets('sleep statistics offline migration and restore ($_phase)', (
    tester,
  ) async {
    if (_phase != 'seed' && _phase != 'verify') {
      markTestSkipped(
        'Run sleepFlowPhase=seed, force-stop, then sleepFlowPhase=verify.',
      );
      return;
    }
    expect(Platform.isAndroid, isTrue);
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(
      width,
      lessThanOrEqualTo(360),
      reason: 'Use a narrow portrait emulator.',
    );
    final directory = await getDatabasesPath();
    final filename = path.join(directory, 'synthetic_sleep_statistics_flow.db');

    if (_phase == 'seed') {
      await deleteDatabase(filename);
      await _seedV16(filename);
      await _pumpStatistics(
        tester,
        filename,
        AppLanguage.english,
        AppTheme.light,
      );
      _expectSleep(tester, visible: true);
      await _toggleSleep(tester);
      _expectSleep(tester, visible: false);
      await _closeApp(tester);
      final db = await openDatabase(filename, singleInstance: false);
      try {
        expect(await db.getVersion(), 17);
        expect(
          (await db.query('hidden_series')).map((row) => row['scale_id']),
          unorderedEquals(['anxiety', sleepSeriesId]),
        );
      } finally {
        await db.close();
      }
      return; // Verify uses this file in a new app process.
    }

    expect(
      await File(filename).exists(),
      isTrue,
      reason: 'Run the seed phase first.',
    );
    addTearDown(() => deleteDatabase(filename));
    await _pumpStatistics(tester, filename, AppLanguage.english, AppTheme.dark);
    _expectSleep(tester, visible: false);
    await _closeApp(tester);
    await _roundTrip(filename);

    for (final language in [AppLanguage.russian, AppLanguage.english]) {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final demo = language == AppLanguage.russian && theme == AppTheme.light;
        final l = await _pumpStatistics(tester, filename, language, theme);
        _expectSleep(tester, visible: false);
        await _toggleSleep(tester);
        _expectSleep(tester, visible: true);
        final selected = _key('summary-selected-value-sleep');
        final sleepName = (tester.widget<FilterChip>(_chip(sleepSeriesId)).label
            as Text).data;
        expect(
          tester.widget<Text>(selected).data,
          '$sleepName: ${l.summarySleepDuration(11, '00')}',
        );
        if (demo) await capture(tester, directory, 'week');
        for (final (age, duration) in [
          (1, '—'),
          (2, l.summarySleepDuration(0, '00')),
          (3, l.summarySleepDuration(7, '15')),
        ]) {
          await _selectChartDay(tester, age);
          expect(tester.widget<Text>(selected).data, '$sleepName: $duration');
          await tester.ensureVisible(_chip(sleepSeriesId));
          await tester.pumpAndSettle();
        }
        if (demo) await capture(tester, directory, 'selected');
        final average = _key('summary-average-sleep');
        await _show(tester, average);
        expect(
          tester.widget<Text>(average).data,
          contains(l.summarySleepDuration(6, '55')),
        );
        if (demo) await capture(tester, directory, 'table-average');
        await _toggleSleep(tester);
        _expectSleep(tester, visible: false);
        expect(_key('summary-average-sleep'), findsNothing);
        if (demo) await capture(tester, directory, 'hidden');
        await _closeApp(tester);
      }
    }
  });
}
