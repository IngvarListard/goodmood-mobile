import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String testPath;

  setUp(() async {
    testPath = path.join(
      await getDatabasesPath(),
      'synthetic_repository_test.db',
    );
    await deleteDatabase(testPath);
  });
  tearDown(() async => deleteDatabase(testPath));

  testWidgets('initial database, complete values and reopen', (tester) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    final note = '${'x' * 6000}<synthetic>';
    await repository.create(
      Entry(
        date: DateTime(2020, 1, 2),
        mood: 0,
        energy: 10,
        anxiety: 5,
        focus: 0,
        aggression: 0,
        sleepMinutes: 422,
        note: note,
      ),
    );
    await repository.create(
      Entry(
        date: DateTime(2020, 1, 2),
        mood: 1,
        energy: 2,
        anxiety: 3,
        sleepMinutes: 0,
      ),
    );
    await repository.create(
      Entry(date: DateTime(2019), mood: 1, energy: 2, anxiety: 3),
    );
    await repository.close();
    repository = await EntryRepository.open(databasePath: testPath);
    final rows = await repository.readAll();
    expect(rows.length, 3);
    expect(rows.map((r) => r.entry.date), [
      DateTime(2020, 1, 2),
      DateTime(2020, 1, 2),
      DateTime(2019),
    ]);
    final complete = rows.singleWhere((r) => r.entry.note != null).entry;
    expect(complete.note, note);
    expect(
      [complete.focus, complete.aggression, complete.sleepMinutes],
      [0, 0, 422],
    );
    expect(
      rows.singleWhere((r) => r.entry.sleepMinutes == 0).entry.focus,
      isNull,
    );
    expect(
      rows
          .singleWhere((r) => r.entry.date == DateTime(2019))
          .entry
          .sleepMinutes,
      isNull,
    );
    await repository.close();
  });

  testWidgets('history ordering remains stable after reopen', (tester) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.close();

    final db = await openDatabase(testPath);
    for (final row in [
      {'id': 1, 'date': '2020-01-02', 'created_at': 200},
      {'id': 2, 'date': '2020-01-01', 'created_at': 900},
      {'id': 3, 'date': '2020-01-02', 'created_at': 100},
      {'id': 4, 'date': '2020-01-02', 'created_at': 200},
      {'id': 5, 'date': '2020-01-03', 'created_at': 50},
    ]) {
      await db.insert('entries', {
        ...row,
        'mood': 1,
        'energy': 2,
        'anxiety': 3,
      });
    }
    await db.close();

    repository = await EntryRepository.open(databasePath: testPath);
    expect((await repository.readAll()).map((row) => row.id), [5, 4, 1, 3, 2]);
    await repository.close();
  });

  testWidgets('history pages keep each day together', (tester) async {
    final repository = await EntryRepository.open(databasePath: testPath);
    for (var day = 1; day <= 8; day++) {
      final count = day == 8 ? 12 : 1;
      for (var i = 0; i < count; i++) {
        await repository.create(
          Entry(date: DateTime(2020, 1, day), mood: 1, energy: 2, anxiety: 3),
        );
      }
    }
    final first = await repository.readPage();
    expect(first, hasLength(18));
    expect(
      first.where((row) => row.entry.date == DateTime(2020, 1, 8)),
      hasLength(12),
    );
    final second = await repository.readPage(before: first.last.entry.date);
    expect(second, hasLength(1));
    expect(second.single.entry.date, DateTime(2020, 1, 1));
    expect(await repository.readPage(before: second.last.entry.date), isEmpty);
    await repository.close();
  });

  testWidgets('initialization rejects an existing unversioned database', (
    tester,
  ) async {
    var db = await openDatabase(testPath);
    await db.execute('CREATE TABLE existing_data (value TEXT NOT NULL)');
    await db.insert('existing_data', {'value': 'synthetic baseline'});
    await db.close();

    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsStateError,
    );

    db = await openDatabase(testPath);
    expect(await db.getVersion(), 0);
    expect(await db.query('existing_data'), [
      {'value': 'synthetic baseline'},
    ]);
    await db.close();
  });

  testWidgets('opening an incompatible schema fails without replacing data', (
    tester,
  ) async {
    var db = await openDatabase(testPath);
    await db.execute('CREATE TABLE entries (value TEXT NOT NULL)');
    await db.insert('entries', {'value': 'synthetic baseline'});
    await db.setVersion(1);
    await db.close();

    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsStateError,
    );

    db = await openDatabase(testPath);
    expect(await db.getVersion(), 1);
    expect(await db.query('entries'), [
      {'value': 'synthetic baseline'},
    ]);
    await db.close();
  });

  testWidgets(
    'same columns with incompatible types or constraints are rejected unchanged',
    (tester) async {
      for (final definition in [
        'id TEXT PRIMARY KEY, date TEXT NOT NULL, created_at INTEGER NOT NULL, mood INTEGER NOT NULL',
        'id INTEGER PRIMARY KEY, date TEXT NOT NULL, created_at INTEGER NOT NULL, mood TEXT NOT NULL',
        'id INTEGER PRIMARY KEY, date TEXT NOT NULL, created_at INTEGER NOT NULL, mood INTEGER',
      ]) {
        await deleteDatabase(testPath);
        var db = await openDatabase(testPath);
        await db.execute(
          'CREATE TABLE entries ($definition, energy INTEGER NOT NULL, anxiety INTEGER NOT NULL, focus INTEGER, aggression INTEGER, sleep_minutes INTEGER, note TEXT)',
        );
        await db.insert('entries', {
          'id': 1,
          'date': '2020-01-01',
          'created_at': 1,
          'mood': 1,
          'energy': 2,
          'anxiety': 3,
          'note': 'baseline',
        });
        await db.setVersion(1);
        final before = await db.query('entries');
        await db.close();
        await expectLater(
          EntryRepository.open(databasePath: testPath),
          throwsStateError,
        );
        db = await openDatabase(testPath);
        expect(await db.getVersion(), 1);
        expect(await db.query('entries'), before);
        await db.close();
      }
    },
  );

  testWidgets('whitespace-collision schema is rejected unchanged', (
    tester,
  ) async {
    var db = await openDatabase(testPath);
    await db.execute('''
          CREATE TABLE entries (
            id INTEGERPRIMARYKEY,
            date TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            mood INTEGER NOT NULL,
            energy INTEGER NOT NULL,
            anxiety INTEGER NOT NULL,
            focus INTEGER,
            aggression INTEGER,
            sleep_minutes INTEGER,
            note TEXT
          )
        ''');
    await db.insert('entries', {
      'id': 1,
      'date': '2020-01-01',
      'created_at': 1,
      'mood': 1,
      'energy': 2,
      'anxiety': 3,
      'note': 'synthetic baseline',
    });
    await db.setVersion(1);
    final rows = await db.query('entries');
    final schema = await db.query(
      'sqlite_master',
      where: 'name = ?',
      whereArgs: ['entries'],
    );
    await db.close();

    await expectLater(
      EntryRepository.open(databasePath: testPath),
      throwsStateError,
    );

    db = await openDatabase(testPath);
    expect(await db.getVersion(), 1);
    expect(await db.query('entries'), rows);
    expect(
      await db.query(
        'sqlite_master',
        where: 'name = ?',
        whereArgs: ['entries'],
      ),
      schema,
    );
    await db.close();
  });

  testWidgets('file opening failure leaves existing data untouched', (
    tester,
  ) async {
    final directory = await Directory.systemTemp.createTemp('synthetic_open_');
    final sentinel = File(path.join(directory.path, 'sentinel'));
    await sentinel.writeAsString('synthetic baseline');
    try {
      await expectLater(
        EntryRepository.open(databasePath: directory.path),
        throwsA(anything),
      );
      expect(await sentinel.readAsString(), 'synthetic baseline');
      expect(await Directory(directory.path).exists(), isTrue);
    } finally {
      await directory.delete(recursive: true);
    }
  });

  testWidgets('SQLite write failure rolls back and preserves existing data', (
    tester,
  ) async {
    var repository = await EntryRepository.open(databasePath: testPath);
    await repository.create(
      Entry(
        date: DateTime(2019),
        mood: 1,
        energy: 2,
        anxiety: 3,
        focus: 4,
        aggression: 5,
        sleepMinutes: 420,
        note: 'baseline',
      ),
    );
    final baseline = (await repository.readAll()).single;
    await repository.close();

    final db = await openDatabase(testPath);
    await db.execute('''
      CREATE TRIGGER fail_synthetic_insert AFTER INSERT ON entries
      WHEN NEW.note = 'attempted'
      BEGIN
        UPDATE entries SET note = 'changed' WHERE id = ${baseline.id};
        SELECT RAISE(ABORT, 'synthetic write failure');
      END
    ''');
    await db.close();

    repository = await EntryRepository.open(databasePath: testPath);
    await expectLater(
      repository.create(
        Entry(
          date: DateTime(2020),
          mood: 6,
          energy: 7,
          anxiety: 8,
          note: 'attempted',
        ),
      ),
      throwsA(
        isA<EntryCreateRolledBack>().having(
          (error) => error.cause.toString(),
          'cause',
          contains('synthetic write failure'),
        ),
      ),
    );
    await repository.close();
    repository = await EntryRepository.open(databasePath: testPath);
    final rows = await repository.readAll();
    expect(rows, hasLength(1));
    final saved = rows.single;
    expect(saved.id, baseline.id);
    expect(saved.createdAt, baseline.createdAt);
    expect(saved.entry.date, baseline.entry.date);
    expect(
      [
        saved.entry.mood,
        saved.entry.energy,
        saved.entry.anxiety,
        saved.entry.focus,
        saved.entry.aggression,
        saved.entry.sleepMinutes,
        saved.entry.note,
      ],
      [1, 2, 3, 4, 5, 420, 'baseline'],
    );
    final control = await openDatabase(testPath);
    await control.execute('DROP TRIGGER fail_synthetic_insert');
    await repository.create(
      Entry(
        date: DateTime(2020),
        mood: 6,
        energy: 7,
        anxiety: 8,
        note: 'attempted',
      ),
    );
    final retried = await repository.readAll();
    expect(retried, hasLength(2));
    expect(retried.where((row) => row.entry.note == 'attempted'), hasLength(1));
    await repository.close();
  });
}
