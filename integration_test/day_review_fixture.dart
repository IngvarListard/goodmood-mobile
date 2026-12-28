import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

/// Local synthetic "now" shared by all three day-review processes.
final DateTime dayReviewNow = DateTime(2026, 12, 15, 17);

/// Local civil date [daysAgo] days before [dayReviewNow].
DateTime reviewDay(int daysAgo) => DateTime(
  dayReviewNow.year,
  dayReviewNow.month,
  dayReviewNow.day - daysAgo,
);

const movingNote = 'Synthetic entry to move';
const sameMinuteNote = 'Synthetic entry at the same minute';
const movedNote = 'Synthetic entry moved';

/// Exact source-row facts used to prove untouched fields survive a move.
const int namedEntryMinute = 9 * 60;
const int movingOriginalAge = 2;
const int movedDestinationAge = 1;
const int movingEntryId = 15;
const int sameMinuteEntryId = 14;
const int destinationEntryId = 18;
const Map<String, int> movingRatings = {
  'mood': 8,
  'energy': 6,
  'anxiety': 2,
  'focus': 7,
  'aggression': 3,
};
const int movingSleepMinutes = 420;
const Map<String, int> sameMinuteRatings = {
  'mood': 4,
  'energy': 5,
  'anxiety': 6,
  'focus': 4,
  'aggression': 5,
};
final DateTime movingCreatedAt = DateTime.utc(2026, 12, 13, 9);

const _databaseFilename = 'entries.db';
const _rootDirectoryName = 'day-review-flow';
const _captureFlag = bool.fromEnvironment('CAPTURE_DAY_REVIEW');
const _allowedSeedFiles = {
  _databaseFilename,
  '$_databaseFilename-journal',
  '$_databaseFilename-wal',
  '$_databaseFilename-shm',
};

class _Row {
  const _Row({
    required this.minute,
    required this.mood,
    required this.energy,
    required this.anxiety,
    this.focus,
    this.aggression,
    this.sleepMinutes,
    this.note,
  });

  final int minute;
  final int mood;
  final int energy;
  final int anxiety;
  final int? focus;
  final int? aggression;
  final int? sleepMinutes;
  final String? note;
}

// Ages 0/1/2/3 hold 0/1/5/12 entries; age 2 includes the two named 09:00 rows.
const List<_Row> _ageThreeRows = [
  _Row(
    minute: 8 * 60 + 10,
    mood: 4,
    energy: 3,
    anxiety: 6,
    focus: 5,
    aggression: 4,
    sleepMinutes: 390,
    note: 'Synthetic early start',
  ),
  _Row(minute: 9 * 60 + 30, mood: 5, energy: 5, anxiety: 5, aggression: 5),
  _Row(
    minute: 10 * 60 + 15,
    mood: 6,
    energy: 4,
    anxiety: 4,
    focus: 6,
    aggression: 4,
    note: 'Synthetic brisk walk',
  ),
  _Row(
    minute: 11 * 60 + 40,
    mood: 3,
    energy: 4,
    anxiety: 5,
    focus: 4,
    aggression: 5,
  ),
  _Row(
    minute: 12 * 60 + 20,
    mood: 7,
    energy: 6,
    anxiety: 3,
    focus: 7,
    aggression: 2,
    note: 'Synthetic focused work',
  ),
  _Row(
    minute: 13 * 60 + 5,
    mood: 6,
    energy: 5,
    anxiety: 5,
    focus: 5,
    aggression: 4,
  ),
  _Row(
    minute: 14 * 60 + 30,
    mood: 8,
    energy: 7,
    anxiety: 2,
    focus: 7,
    aggression: 2,
    note: 'Synthetic lunch with family',
  ),
  _Row(
    minute: 15 * 60 + 50,
    mood: 5,
    energy: 4,
    anxiety: 6,
    focus: 4,
    aggression: 4,
  ),
  _Row(
    minute: 17 * 60 + 10,
    mood: 4,
    energy: 5,
    anxiety: 4,
    aggression: 5,
  ),
  _Row(
    minute: 18 * 60 + 25,
    mood: 6,
    energy: 5,
    anxiety: 5,
    focus: 5,
    aggression: 3,
  ),
  _Row(
    minute: 20 * 60,
    mood: 7,
    energy: 6,
    anxiety: 3,
    focus: 6,
    aggression: 2,
    note: 'Synthetic film evening',
  ),
  _Row(
    minute: 21 * 60 + 35,
    mood: 5,
    energy: 4,
    anxiety: 3,
    aggression: 3,
  ),
];

const List<_Row> _ageTwoRows = [
  _Row(
    minute: 7 * 60 + 30,
    mood: 5,
    energy: 4,
    anxiety: 4,
    focus: 5,
    aggression: 2,
    sleepMinutes: 450,
    note: 'Synthetic calm morning',
  ),
  _Row(
    minute: namedEntryMinute,
    mood: 4,
    energy: 5,
    anxiety: 6,
    focus: 4,
    aggression: 5,
    note: sameMinuteNote,
  ),
  _Row(
    minute: namedEntryMinute,
    mood: 8,
    energy: 6,
    anxiety: 2,
    focus: 7,
    aggression: 3,
    sleepMinutes: movingSleepMinutes,
    note: movingNote,
  ),
  _Row(
    minute: 13 * 60 + 15,
    mood: 6,
    energy: 7,
    anxiety: 3,
    focus: 6,
    aggression: 2,
    note: 'Synthetic midday walk',
  ),
  _Row(
    minute: 21 * 60 + 40,
    mood: 7,
    energy: 4,
    anxiety: 3,
    focus: 5,
    aggression: 2,
    note: 'Synthetic evening wind-down',
  ),
];

const List<_Row> _ageOneRows = [
  _Row(
    minute: 10 * 60,
    mood: 3,
    energy: 5,
    anxiety: 7,
    focus: 4,
    aggression: 4,
    sleepMinutes: 510,
    note: 'Synthetic single-entry day',
  ),
];

/// Dedicated synthetic storage under `getDatabasesPath()/day-review-flow`.
///
/// The real repository and preferences store share that private root and the
/// same fixed clock, so values persist across a process restart without
/// touching the app's real databases or any other test directory.
///
/// Screenshots are written only with `--dart-define=CAPTURE_DAY_REVIEW=true`
/// as app-private `day-review-<name>.png` files in the databases directory.
/// Fetch each printed `DAY_REVIEW_CAPTURE <path>` with a binary-safe command:
/// `adb -s "$device" exec-out run-as dev.goodmood.app cat '<path>' > '<name>.png'`
class DayReviewFixture {
  DayReviewFixture._(
    this.repository,
    this.preferences,
    this._root,
    this._rootWasPopulatedAtOpen,
  );

  final EntryRepository repository;
  final SqlitePreferencesStore preferences;
  final Directory _root;
  final bool _rootWasPopulatedAtOpen;
  bool _seeded = false;
  bool _surfaceConverted = false;

  static Future<DayReviewFixture> open() async {
    final root = Directory(
      path.join(await getDatabasesPath(), _rootDirectoryName),
    );
    var populated = false;
    if (await root.exists()) {
      populated = !(await root.list().isEmpty);
    } else {
      await root.create(recursive: true);
    }
    final databasePath = path.join(root.path, _databaseFilename);
    final repository = await EntryRepository.open(
      databasePath: databasePath,
      now: () => dayReviewNow,
    );
    return DayReviewFixture._(
      repository,
      SqlitePreferencesStore(databasePath: databasePath),
      root,
      populated,
    );
  }

  Future<void> seed() async {
    if (_seeded) {
      throw StateError('day-review-flow seed was already requested');
    }
    if (_rootWasPopulatedAtOpen) {
      throw StateError(
        'day-review-flow seed refused: storage directory was not empty',
      );
    }
    final names = [
      for (final entity in _root.listSync()) path.basename(entity.path),
    ]..sort();
    final unexpected = [
      for (final name in names)
        if (!_allowedSeedFiles.contains(name)) name,
    ];
    if (unexpected.isNotEmpty) {
      throw StateError(
        'day-review-flow seed refused: unexpected files $unexpected',
      );
    }
    _seeded = true;

    Future<void> createRows(DateTime date, List<_Row> rows) async {
      for (final row in rows) {
        await repository.create(
          Entry(
            date: date,
            ratings: {
              'mood': row.mood,
              'energy': row.energy,
              'anxiety': row.anxiety,
              'focus': ?row.focus,
              'aggression': ?row.aggression,
            },
            sleepMinutes: row.sleepMinutes,
            note: row.note,
            eventMinuteOfDay: row.minute,
          ),
          savedAt: DateTime.utc(
            date.year,
            date.month,
            date.day,
            row.minute ~/ 60,
            row.minute % 60,
          ),
        );
      }
    }

    await createRows(reviewDay(3), _ageThreeRows);
    await createRows(reviewDay(2), _ageTwoRows);
    await createRows(reviewDay(1), _ageOneRows);
    await preferences.write(
      const AppPreferences(
        language: AppLanguage.english,
        theme: AppTheme.light,
      ),
    );
  }

  Future<void> capture(
    IntegrationTestWidgetsFlutterBinding binding,
    WidgetTester tester,
    String name,
  ) async {
    if (!_captureFlag) return;
    final safeName = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');
    if (safeName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be empty');
    }
    if (!_surfaceConverted) {
      await binding.convertFlutterSurfaceToImage();
      await tester.pumpAndSettle();
      _surfaceConverted = true;
    }
    final output = File(
      path.join(await getDatabasesPath(), 'day-review-$safeName.png'),
    );
    await output.writeAsBytes(await binding.takeScreenshot(safeName));
    // ignore: avoid_print
    print('DAY_REVIEW_CAPTURE ${output.path}');
  }
}
