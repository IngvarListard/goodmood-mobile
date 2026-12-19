import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/reminders/reminder_channel.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

const reminderSeed = String.fromEnvironment('reminderSeed');
const reminderAlter = String.fromEnvironment('reminderAlter');
const reminderSeedValues = {'exact', 'near', 'hidden', 'hidden-card'};
const reminderAlterValues = {'hide-block', 'hide-card', 'new-nonmatch'};
const syntheticReminderThought = 'Synthetic reminder thought';
const syntheticReminderEntry = 'Synthetic reminder entry';

/// Test-only fixture shared by `reminder_native_test.dart` and the optional
/// standalone launcher `reminder_fixture_main.dart`. Never imported by `lib/`.
Future<int> seedReminderFixture(String seed) async {
  if (!reminderSeedValues.contains(seed)) {
    throw ArgumentError.value(seed, 'seed');
  }
  final repository = await EntryRepository.open();
  late final int alarmMinute;
  try {
    alarmMinute = await _seedContent(repository, seed);
  } finally {
    await repository.close();
  }
  await _scheduleSlot(alarmMinute);
  return alarmMinute;
}

/// Seeds only when the synthetic marker is absent, so subsequent launches
/// (including a cold notification tap) run the real app main untouched.
Future<void> bootstrapReminderFixture(String seed) async {
  if (!reminderSeedValues.contains(seed)) {
    throw ArgumentError.value(seed, 'seed');
  }
  final repository = await EntryRepository.open();
  int? alarmMinute;
  try {
    final existing = await repository.readInsights(trashed: true);
    if (!existing.any((item) => item.text == syntheticReminderThought)) {
      alarmMinute = await _seedContent(repository, seed);
    }
  } finally {
    await repository.close();
  }
  if (alarmMinute != null) await _scheduleSlot(alarmMinute);
}

Future<int> _seedContent(EntryRepository repository, String seed) async {
  final now = DateTime.now();
  final alarmAt = now.add(const Duration(minutes: 2));
  final alarmMinute = alarmAt.hour * 60 + alarmAt.minute;
  final alarmDay = DateTime(alarmAt.year, alarmAt.month, alarmAt.day);
  await repository.create(
    Entry(
      date: DateTime(now.year, now.month, now.day),
      ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
      eventMinuteOfDay: now.hour * 60 + now.minute,
      note: syntheticReminderEntry,
    ),
    savedAt: now.toUtc(),
  );
  final insight = await repository.createInsight(
    InsightDraft(
      text: syntheticReminderThought,
      conditions: seed == 'near'
          ? const [InsightCondition('mood', 4, 4)]
          : const [InsightCondition('mood', 4, 6)],
    ),
  );
  if (seed == 'hidden-card') {
    await repository.hideCard(insight.id, alarmDay);
  } else if (seed == 'hidden') {
    await repository.hide(alarmDay);
  }
  return alarmMinute;
}

Future<void> _scheduleSlot(int alarmMinute) async {
  final dbPath = path.join(await getDatabasesPath(), 'entries.db');
  final db = await openDatabase(dbPath, singleInstance: false);
  try {
    await db.update(
      'reminder_settings',
      {'minute': alarmMinute, 'enabled': 1},
      where: 'slot = ?',
      whereArgs: [3],
    );
  } finally {
    await db.close();
  }
  await reminderChannel.invokeMethod<Object?>('reconcile');
}

Future<void> alterReminderFixture(String alter) async {
  if (!reminderAlterValues.contains(alter)) {
    throw ArgumentError.value(alter, 'alter');
  }
  final repository = await EntryRepository.open();
  try {
    final now = DateTime.now();
    if (alter == 'hide-block') {
      await repository.hide(now);
    } else if (alter == 'hide-card') {
      final insight = (await repository.readInsights()).firstWhere(
        (item) => item.text == syntheticReminderThought,
      );
      await repository.hideCard(insight.id, now);
    } else {
      await repository.create(
        Entry(
          date: DateTime(now.year, now.month, now.day),
          ratings: const {'mood': 10, 'energy': 5, 'anxiety': 5},
          eventMinuteOfDay: now.hour * 60 + now.minute,
          note: 'Synthetic newer nonmatching entry',
        ),
        savedAt: now.toUtc(),
      );
    }
  } finally {
    await repository.close();
  }
}
