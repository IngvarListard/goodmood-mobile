import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

abstract interface class InsightDismissalStore {
  Future<bool> isHidden(DateTime localDay);
  Future<void> hide(DateTime localDay);
  Future<void> unhide(DateTime localDay);
}

class SqliteInsightDismissalStore implements InsightDismissalStore {
  const SqliteInsightDismissalStore({this.databasePath});

  final String? databasePath;

  Future<Database> _open() async {
    return openDatabase(
      databasePath ??
          path.join(await getDatabasesPath(), 'insight_dismissals.db'),
      version: 1,
      singleInstance: false,
      onCreate: (db, version) async {
        final existing = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' "
          "AND name != 'android_metadata'",
        );
        if (existing.isNotEmpty) {
          throw StateError('Unversioned dismissal database is not empty');
        }
        await db.execute(
          'CREATE TABLE dismissals (day TEXT PRIMARY KEY NOT NULL)',
        );
      },
      onOpen: (db) async {
        final schema = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'dismissals'",
        );
        if (schema.length != 1 ||
            schema.single['sql'] !=
                'CREATE TABLE dismissals (day TEXT PRIMARY KEY NOT NULL)') {
          throw StateError('Incompatible dismissal schema');
        }
      },
      onDowngrade: (db, oldVersion, newVersion) async {
        throw StateError('Unsupported dismissal database version: $oldVersion');
      },
    );
  }

  String _day(DateTime value) => '${value.year}-${value.month}-${value.day}';

  @override
  Future<bool> isHidden(DateTime localDay) async {
    final db = await _open();
    try {
      return (await db.query(
        'dismissals',
        columns: ['day'],
        where: 'day = ?',
        whereArgs: [_day(localDay)],
      )).isNotEmpty;
    } finally {
      await db.close();
    }
  }

  @override
  Future<void> hide(DateTime localDay) async {
    final db = await _open();
    try {
      await db.insert('dismissals', {
        'day': _day(localDay),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } finally {
      await db.close();
    }
  }

  @override
  Future<void> unhide(DateTime localDay) async {
    final db = await _open();
    try {
      await db.delete(
        'dismissals',
        where: 'day = ?',
        whereArgs: [_day(localDay)],
      );
    } finally {
      await db.close();
    }
  }
}
