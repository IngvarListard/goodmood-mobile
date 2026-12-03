import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late String entriesPath;
  late String legacyPath;

  setUp(() async {
    root = Directory(
      path.join(await getDatabasesPath(), 'synthetic_dismissals'),
    );
    await root.create(recursive: true);
    entriesPath = path.join(root.path, 'entries.db');
    legacyPath = path.join(root.path, 'insight_dismissals.db');
    await deleteDatabase(entriesPath);
    await deleteDatabase(legacyPath);
  });

  tearDown(() async {
    await deleteDatabase(entriesPath);
    await deleteDatabase(legacyPath);
    if (await root.exists()) await root.delete(recursive: true);
  });

  testWidgets('dismissal survives reopen by date without changing other data', (
    _,
  ) async {
    final repo = await EntryRepository.open(databasePath: entriesPath);
    final insight = await repo.createInsight(
      const InsightDraft(
        context: 'Synthetic context',
        category: InsightCategory.coping,
        advice: ['Synthetic advice'],
      ),
    );
    final today = DateTime(2024, 3, 31, 23, 59);
    final sameDay = DateTime.utc(2024, 3, 31, 1);
    final tomorrow = DateTime(2024, 4, 1);
    expect(await repo.isHidden(today), isFalse);
    await repo.hide(today);
    await repo.hide(sameDay);
    await repo.close();

    final reopened = await EntryRepository.open(databasePath: entriesPath);
    expect(await reopened.isHidden(sameDay), isTrue);
    expect(await reopened.isHidden(tomorrow), isFalse);
    await reopened.hide(tomorrow);
    await reopened.unhide(today);
    expect(await reopened.isHidden(sameDay), isFalse);
    expect(await reopened.isHidden(tomorrow), isTrue);
    expect((await reopened.readInsights()).single.id, insight.id);
    await reopened.close();

    final db = await openDatabase(entriesPath, singleInstance: false);
    expect(
      (await db.query('dismissals', columns: ['day'])).map((row) => row['day']),
      ['2024-04-01'],
    );
    await db.close();
  });

  testWidgets('legacy dismissal database is imported once and removed', (
    _,
  ) async {
    final initial = await EntryRepository.open(databasePath: entriesPath);
    await initial.close();
    final main = await openDatabase(entriesPath, singleInstance: false);
    await main.execute('DROP TABLE dismissals');
    await main.setVersion(14);
    await main.close();

    final legacy = await openDatabase(
      legacyPath,
      version: 1,
      singleInstance: false,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE dismissals (day TEXT PRIMARY KEY NOT NULL)',
        );
      },
    );
    await legacy.insert('dismissals', {'day': '2024-3-31'});
    await legacy.insert('dismissals', {'day': '2024-4-1'});
    await legacy.close();

    final migrated = await EntryRepository.open(databasePath: entriesPath);
    expect(await migrated.isHidden(DateTime(2024, 3, 31)), isTrue);
    expect(await migrated.isHidden(DateTime(2024, 4, 1)), isTrue);
    expect(await databaseExists(legacyPath), isFalse);
    await migrated.close();

    final restored = await openDatabase(entriesPath, singleInstance: false);
    expect(
      (await restored.query(
        'dismissals',
        columns: ['day'],
        orderBy: 'day',
      )).map((row) => row['day']),
      ['2024-03-31', '2024-04-01'],
    );
    await restored.close();
  });

  testWidgets('incompatible legacy database is preserved and ignored', (
    _,
  ) async {
    final legacy = await openDatabase(legacyPath, singleInstance: false);
    await legacy.execute('CREATE TABLE unrelated (value TEXT)');
    await legacy.insert('unrelated', {'value': 'synthetic'});
    await legacy.close();

    final repo = await EntryRepository.open(databasePath: entriesPath);
    expect(await repo.isHidden(DateTime(2024, 3, 31)), isFalse);
    await repo.close();
    expect(await databaseExists(legacyPath), isTrue);

    final reopened = await openDatabase(legacyPath, singleInstance: false);
    expect((await reopened.query('unrelated')).single['value'], 'synthetic');
    await reopened.close();
  });

  testWidgets('interrupted v15 migration keeps v14 and the legacy source', (
    _,
  ) async {
    final initial = await EntryRepository.open(databasePath: entriesPath);
    await initial.close();

    final main = await openDatabase(entriesPath, singleInstance: false);
    await main.execute('DROP TABLE dismissals');
    await main.execute(
      'CREATE TABLE dismissals (day TEXT PRIMARY KEY NOT NULL)',
    );
    await main.execute('''
      CREATE TRIGGER synthetic_abort BEFORE INSERT ON dismissals
      BEGIN SELECT RAISE(ABORT, 'synthetic'); END
    ''');
    await main.setVersion(14);
    await main.close();

    final legacy = await openDatabase(
      legacyPath,
      version: 1,
      singleInstance: false,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE dismissals (day TEXT PRIMARY KEY NOT NULL)',
        );
      },
    );
    await legacy.insert('dismissals', {'day': '2024-04-01'});
    await legacy.close();

    await expectLater(
      EntryRepository.open(databasePath: entriesPath),
      throwsA(anything),
    );
    expect(await databaseExists(legacyPath), isTrue);

    final preserved = await openDatabase(entriesPath, singleInstance: false);
    expect(await preserved.getVersion(), 14);
    expect(await preserved.query('dismissals'), isEmpty);
    await preserved.execute('DROP TRIGGER synthetic_abort');
    await preserved.close();

    final migrated = await EntryRepository.open(databasePath: entriesPath);
    expect(await migrated.isHidden(DateTime(2024, 4, 1)), isTrue);
    expect(await databaseExists(legacyPath), isFalse);
    await migrated.unhide(DateTime(2024, 4, 1));
    await migrated.close();

    final returned = await openDatabase(
      legacyPath,
      version: 1,
      singleInstance: false,
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE dismissals (day TEXT PRIMARY KEY NOT NULL)',
        );
      },
    );
    await returned.insert('dismissals', {'day': '2024-04-01'});
    await returned.close();

    final reopened = await EntryRepository.open(databasePath: entriesPath);
    expect(await reopened.isHidden(DateTime(2024, 4, 1)), isFalse);
    expect(await databaseExists(legacyPath), isFalse);
    await reopened.close();
  });
}
