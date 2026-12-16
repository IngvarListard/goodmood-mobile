import 'dart:io';

import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

// Run on a disposable Android emulator with networking off. For 360 dp
// captures, use `adb shell wm size 1080x2340` and `adb shell wm density 480`.
// flutter test integration_test/flexible_statistics_window_test.dart -d <id>
// Add --dart-define=CAPTURE_FLEXIBLE_STATISTICS_SCREENSHOTS=true to save only
// these synthetic frames. For each STATISTICS_CAPTURE path printed in stdout:
// adb exec-out run-as dev.goodmood.app cat '<path>' > '<filename>.png'
// Add --dart-define=WAIT_FOR_FLEXIBLE_STATISTICS_ANDROID_BACK=true to verify
// native Back on the RU/light date picker. At STATISTICS_ANDROID_BACK, run:
// adb shell input keyevent KEYCODE_BACK
// Reset emulator overrides afterwards: `adb shell wm size reset` and
// `adb shell wm density reset`.
const _captureScreenshots = bool.fromEnvironment(
  'CAPTURE_FLEXIBLE_STATISTICS_SCREENSHOTS',
);
const _waitForAndroidBack = bool.fromEnvironment(
  'WAIT_FOR_FLEXIBLE_STATISTICS_ANDROID_BACK',
);

Finder _key(String value) => find.byKey(ValueKey(value));

class _Preferences implements PreferencesStore {
  _Preferences(this.value);
  AppPreferences value;

  @override
  Future<AppPreferences> read() async => value;

  @override
  Future<void> write(AppPreferences value) async => this.value = value;
}

Future<void> _seed(String databasePath, DateTime Function() now) async {
  final repository = await EntryRepository.open(
    databasePath: databasePath,
    now: now,
  );
  try {
    final yearStart = DateTime(2025, 2, 16);
    final today = now();
    for (final (date, mood, energy, anxiety) in [
      (yearStart, 1, 4, 8),
      (DateTime(2025, 10, 19), 0, 5, 4),
      (DateTime(2025, 11, 12), 7, 4, 2),
      (DateTime(2025, 12, 8), 3, 6, 8),
      (DateTime(2026, 1, 3), 9, 8, 1),
      (DateTime(2026, 1, 27), 6, 9, 7),
      (DateTime(2026, 2, 15), 4, 2, 2),
      (DateTime(2026, 2, 18), 5, 7, 3),
      (today, 8, 5, 2),
    ]) {
      await repository.create(
        Entry(
          date: date,
          ratings: {
            'mood': mood,
            'energy': energy,
            'anxiety': anxiety,
            if (date == yearStart) 'focus': 6,
            if (date == today) 'aggression': 2,
          },
        ),
      );
    }
  } finally {
    await repository.close();
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final (language, locale) in [
    (AppLanguage.russian, 'ru'),
    (AppLanguage.english, 'en'),
  ]) {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final largeText = locale == 'en' && theme == AppTheme.dark;
      final mode = '$locale-${theme.name}${largeText ? '-large' : ''}';
      testWidgets('Android statistics: $mode windows', (tester) async {
        expect(Platform.isAndroid, isTrue);
        final today = DateTime(2026, 2, 20);
        DateTime now() => today;
        final root = await Directory(await getDatabasesPath()).create(
          recursive: true,
        );
        final temp = await root.createTemp('synthetic_flexible_statistics_');
        final databasePath = path.join(temp.path, 'entries.db');
        addTearDown(() async {
          await deleteDatabase(databasePath);
          await temp.delete();
        });
        await _seed(databasePath, now);
        tester.platformDispatcher.textScaleFactorTestValue = largeText
            ? 1.5
            : 1;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        Future<void> tap(Finder control) async {
          await tester.ensureVisible(control);
          await tester.pumpAndSettle();
          expect(control.hitTestable(), findsOneWidget);
          await tester.tap(control);
          await tester.pumpAndSettle();
        }

        Future<void> capture(String state) async {
          if (!_captureScreenshots) return;
          final name = 'flexible-statistics-$mode-$state';
          final image = await binding.takeScreenshot(name);
          final file = File(path.join(root.path, '$name.png'));
          await file.writeAsBytes(image);
          // ignore: avoid_print
          print('STATISTICS_CAPTURE ${file.path}');
        }

        await tester.pumpWidget(
          GoodMoodApp(
            now: now,
            openStore: () => EntryRepository.open(
              databasePath: databasePath,
              now: now,
            ),
            preferencesStore: _Preferences(
              AppPreferences(language: language, theme: theme),
            ),
          ),
        );
        final semantics = tester.ensureSemantics();
        try {
          await tester.pumpAndSettle();
          final bar = find.byType(NavigationBar);
          final l = AppLocalizations.of(tester.element(bar))!;
          await tap(find.descendant(of: bar, matching: find.text(l.statsTab)));
          final screen = find.byType(SummaryScreen);
          final context = tester.element(screen);
          expect(Localizations.localeOf(context).languageCode, locale);
          expect(
            Theme.of(context).brightness,
            theme == AppTheme.dark ? Brightness.dark : Brightness.light,
          );
          final media = MediaQuery.of(context);
          expect(media.textScaler.scale(16), largeText ? 24 : 16);
          if (_captureScreenshots) {
            expect(media.size.width, closeTo(360, 0.5));
            await binding.convertFlutterSurfaceToImage();
            await tester.pumpAndSettle();
          }

          final date = _key('summary-date');
          final more = _key('summary-more');
          final apply = _key('summary-apply');
          final next = _key('summary-next');
          final prev = _key('summary-prev');
          final mood = _key('summary-series-mood');
          final yearEdge = _key('summary-series-focus');
          final todayOnly = _key('summary-series-aggression');
          final empty = find.text(l.summaryEmpty);
          final calendar = find.byType(CalendarDatePicker);
          final formatter = DateFormat.yMMMd(l.localeName);
          void expectRange(DateTime start, DateTime end) {
            final range =
                '${formatter.format(start)} – ${formatter.format(end)}';
            expect(tester.getSemantics(date).label, contains(range));
          }

          expectRange(DateTime(2026, 2, 14), today);
          expect(mood, findsOneWidget);
          expect(todayOnly, findsOneWidget);
          await capture('01-today-7');

          // A pending end date must not leak into the applied seven-day window.
          final historical = DateTime(2026, 2, 15);
          final day = MaterialLocalizations.of(context).formatDecimal(15);
          final dayButton = find.descendant(
            of: calendar,
            matching: find.text(day),
          );
          await tap(date);
          await tap(dayButton);
          if (_waitForAndroidBack && mode == 'ru-light') {
            // ignore: avoid_print
            print('STATISTICS_ANDROID_BACK: send KEYCODE_BACK now');
            for (
              var attempt = 0;
              attempt < 60 && calendar.evaluate().isNotEmpty;
              attempt++
            ) {
              await tester.pumpAndSettle(const Duration(milliseconds: 500));
            }
          } else {
            // Exercise the same Flutter pop dispatch without requiring ADB.
            expect(await binding.handlePopRoute(), isTrue);
            await tester.pumpAndSettle();
          }
          expect(calendar, findsNothing);
          expectRange(DateTime(2026, 2, 14), today);
          expect(todayOnly, findsOneWidget);

          await tap(date);
          await tap(dayButton);
          await capture('02-date-preview');
          await tap(apply);
          expectRange(DateTime(2026, 2, 9), historical);

          await tap(more);
          final custom = _key('summary-custom-days');
          await tester.ensureVisible(custom);
          await tester.enterText(custom, '120');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          await capture('03-custom-120-preview');
          await tap(apply);
          expectRange(DateTime(2025, 10, 19), historical);
          expect(mood, findsOneWidget);
          expect(yearEdge, findsNothing);
          expect(todayOnly, findsNothing);
          expect(empty, findsNothing);
          await capture('04-historical-120');

          await tap(more);
          await tap(_key('summary-preset-365'));
          await capture('05-preset-365-preview');
          await tap(apply);
          expectRange(DateTime(2025, 2, 16), historical);
          expect(mood, findsOneWidget);
          expect(yearEdge, findsOneWidget);
          expect(todayOnly, findsNothing);
          await capture('06-historical-365');

          await tap(prev);
          expectRange(DateTime(2024, 2, 17), DateTime(2025, 2, 15));
          expect(empty, findsOneWidget);
          expect(mood, findsNothing);
          await capture('07-empty-365');
          await tap(next);
          expectRange(DateTime(2025, 2, 16), historical);
          expect(mood, findsOneWidget);
          expect(yearEdge, findsOneWidget);

          await tap(_key('summary-today'));
          expectRange(DateTime(2025, 2, 21), today);
          expect(mood, findsOneWidget);
          expect(yearEdge, findsNothing);
          expect(todayOnly, findsOneWidget);
          expect(empty, findsNothing);
          await capture('08-returned-today-365');
        } finally {
          semantics.dispose();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
      });
    }
  }
}
