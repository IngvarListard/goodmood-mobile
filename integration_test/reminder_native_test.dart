import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/reminders/reminder_channel.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'reminder_fixture.dart';

/// Android-only check/fixture for D40 slot 3.
///
/// With no defines it only checks native schedule persistence and reconcile.
/// With `--dart-define=reminderSeed=exact|near|hidden|hidden-card` it seeds
/// synthetic data and schedules slot 3 for the local minute two minutes ahead,
/// then exits so Main can kill the process and observe the cold alarm result.
/// With `--dart-define=reminderAlter=hide-block|hide-card|new-nonmatch` it
/// mutates the seeded data after a notification to test tap re-checking.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native reminder settings persist and reconcile', (_) async {
    if (reminderSeed.isNotEmpty || reminderAlter.isNotEmpty) {
      markTestSkipped('Fixture run with reminderSeed/reminderAlter.');
      return;
    }
    final repository = await EntryRepository.open();
    await repository.close();
    final before = await readReminders();
    final dbPath = path.join(await getDatabasesPath(), 'entries.db');
    final db = await openDatabase(dbPath, singleInstance: false);
    final original = await db.query('reminder_settings', orderBy: 'slot');

    addTearDown(() async {
      await db.delete('reminder_settings');
      for (final row in original) {
        await db.insert('reminder_settings', row);
      }
      await db.close();
      await reminderChannel.invokeMethod<Object?>('reconcile');
    });

    final syntheticMinute = before.slots[3].minute == 1140 ? 1141 : 1140;
    final afterWrite = await writeReminder(3, false, syntheticMinute);
    expect(afterWrite.slots[3].minute, syntheticMinute);
    expect(afterWrite.slots[3].enabled, isFalse);
    for (var slot = 0; slot < 3; slot++) {
      expect(afterWrite.slots[slot].minute, before.slots[slot].minute);
      expect(afterWrite.slots[slot].enabled, before.slots[slot].enabled);
    }

    // A restore inserts reminder_settings with enabled=0 and calls reconcile;
    // simulate that DB state and verify native state follows it.
    await db.update(
      'reminder_settings',
      {'minute': 1200, 'enabled': 0},
      where: 'slot = ?',
      whereArgs: [3],
    );
    await reminderChannel.invokeMethod<Object?>('reconcile');
    final reconciled = await readReminders();
    expect(reconciled.slots[3].minute, 1200);
    expect(reconciled.slots[3].enabled, isFalse);
  });

  testWidgets('seed cold reminder fixture ($reminderSeed)', (_) async {
    if (!reminderSeedValues.contains(reminderSeed)) {
      markTestSkipped('Run with --dart-define=reminderSeed=exact|near|hidden.');
      return;
    }
    final alarmMinute = await seedReminderFixture(reminderSeed);
    final snapshot = await readReminders();
    expect(snapshot.slots[3].enabled, isTrue);
    expect(snapshot.slots[3].minute, alarmMinute);
  });

  testWidgets('alter cold reminder fixture ($reminderAlter)', (_) async {
    if (!reminderAlterValues.contains(reminderAlter)) {
      markTestSkipped(
        'Run with --dart-define=reminderAlter=hide-block|hide-card|new-nonmatch.',
      );
      return;
    }
    await alterReminderFixture(reminderAlter);
  });
}
