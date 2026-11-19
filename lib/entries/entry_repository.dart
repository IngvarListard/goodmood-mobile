import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'entry.dart';

class EntryCreateRolledBack implements Exception {
  const EntryCreateRolledBack(this.cause);
  final Object cause;
}

abstract interface class EntryStore {
  Future<int> create(Entry entry);
  Future<List<SavedEntry>> readPage({DateTime? before});
  Future<void> close();
}

class EntryRepository implements EntryStore {
  EntryRepository._(this._database);

  final Database _database;

  static Future<EntryRepository> open({String? databasePath}) async {
    const schema = '''
          CREATE TABLE entries (
            id INTEGER PRIMARY KEY,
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
        ''';
    final db = await openDatabase(
      databasePath ?? path.join(await getDatabasesPath(), 'entries.db'),
      version: 1,
      onCreate: (db, version) async {
        final existingTables = await db.rawQuery('''
          SELECT name FROM sqlite_master
          WHERE type = 'table' AND name NOT LIKE 'sqlite_%'
            AND name != 'android_metadata'
        ''');
        if (existingTables.isNotEmpty) {
          throw StateError('Cannot initialize a non-empty database');
        }
        await db.execute(schema);
      },
      onOpen: (db) async {
        final tables = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entries'",
        );
        if (tables.length != 1 || tables.single['sql'] != schema.trim()) {
          throw StateError('Incompatible entries schema');
        }
      },
    );
    return EntryRepository._(db);
  }

  @override
  Future<int> create(Entry entry) async {
    entry.validateForCreation();
    final date = entry.date;
    final calendarDate =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    return _database.transaction((txn) async {
      try {
        return await txn.insert('entries', {
          'date': calendarDate,
          'created_at': DateTime.now().toUtc().microsecondsSinceEpoch,
          'mood': entry.mood,
          'energy': entry.energy,
          'anxiety': entry.anxiety,
          'focus': entry.focus,
          'aggression': entry.aggression,
          'sleep_minutes': entry.sleepMinutes,
          'note': entry.note,
        });
      } catch (error, stack) {
        try {
          await txn.execute('ROLLBACK');
        } catch (_) {
          Error.throwWithStackTrace(error, stack);
        }
        throw EntryCreateRolledBack(error);
      }
    });
  }

  Future<List<SavedEntry>> readAll() async {
    final rows = await _database.query(
      'entries',
      orderBy: 'date DESC, created_at DESC, id DESC',
    );
    return _entriesFromRows(rows);
  }

  @override
  Future<List<SavedEntry>> readPage({DateTime? before}) async {
    final beforeDate = before == null
        ? null
        : '${before.year.toString().padLeft(4, '0')}-'
              '${before.month.toString().padLeft(2, '0')}-'
              '${before.day.toString().padLeft(2, '0')}';
    final rows = await _database.rawQuery(
      '''
      SELECT * FROM entries WHERE date IN (
        SELECT DISTINCT date FROM entries
        ${beforeDate == null ? '' : 'WHERE date < ?'}
        ORDER BY date DESC LIMIT 7
      ) ORDER BY date DESC, created_at DESC, id DESC
    ''',
      [?beforeDate],
    );
    return _entriesFromRows(rows);
  }

  List<SavedEntry> _entriesFromRows(List<Map<String, Object?>> rows) {
    return rows
        .map(
          (row) => SavedEntry(
            id: row['id'] as int,
            createdAt: DateTime.fromMicrosecondsSinceEpoch(
              row['created_at'] as int,
              isUtc: true,
            ),
            entry: Entry(
              date: DateTime.parse(row['date'] as String),
              mood: row['mood'] as int,
              energy: row['energy'] as int,
              anxiety: row['anxiety'] as int,
              focus: row['focus'] as int?,
              aggression: row['aggression'] as int?,
              sleepMinutes: row['sleep_minutes'] as int?,
              note: row['note'] as String?,
            ),
          ),
        )
        .toList();
  }

  @override
  Future<void> close() => _database.close();
}
