import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

enum AppLanguage { system, russian, english }

enum AppTheme { system, light, dark }

class AppPreferences {
  const AppPreferences({
    this.language = AppLanguage.system,
    this.theme = AppTheme.system,
  });

  final AppLanguage language;
  final AppTheme theme;
}

abstract interface class PreferencesStore {
  Future<AppPreferences> read();
  Future<void> write(AppPreferences value);
}

class SqlitePreferencesStore implements PreferencesStore {
  const SqlitePreferencesStore({this.databasePath});

  final String? databasePath;

  Future<Database> _open() async {
    final location =
        databasePath ??
        path.join(await getDatabasesPath(), 'app_preferences.db');
    return openDatabase(
      location,
      version: 1,
      singleInstance: false,
      onCreate: (db, version) async {
        final existing = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' "
          "AND name != 'android_metadata'",
        );
        if (existing.isNotEmpty) {
          throw StateError('Unversioned preferences database is not empty');
        }
        await db.execute('''
          CREATE TABLE preferences (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            language TEXT NOT NULL CHECK (language IN ('system', 'russian', 'english')),
            theme TEXT NOT NULL CHECK (theme IN ('system', 'light', 'dark'))
          )
        ''');
      },
      onDowngrade: (db, oldVersion, newVersion) async {
        throw StateError(
          'Unsupported preferences database version: $oldVersion',
        );
      },
    );
  }

  Future<AppPreferences> _read(DatabaseExecutor db) async {
    final schema = await db.rawQuery(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'preferences'",
    );
    final sql = schema.length == 1 ? schema.single['sql'] : null;
    const expectedSchema =
        "createtablepreferences("
        "idintegerprimarykeycheck(id=1),"
        "languagetextnotnullcheck(languagein('system','russian','english')),"
        "themetextnotnullcheck(themein('system','light','dark')))";
    if (sql is! String ||
        sql.toLowerCase().replaceAll(RegExp(r'\s+'), '') != expectedSchema) {
      throw StateError('Incompatible preferences schema');
    }
    final rows = await db.query('preferences');
    if (rows.isEmpty) return const AppPreferences();
    if (rows.length != 1 || rows.single['id'] != 1) {
      throw StateError('Invalid preferences snapshot');
    }
    final row = rows.single;
    final language = AppLanguage.values.where(
      (value) => value.name == row['language'],
    );
    final theme = AppTheme.values.where((value) => value.name == row['theme']);
    if (language.length != 1 || theme.length != 1) {
      throw StateError('Invalid preferences values');
    }
    return AppPreferences(language: language.single, theme: theme.single);
  }

  @override
  Future<AppPreferences> read() async {
    final db = await _open();
    try {
      return await _read(db);
    } finally {
      await db.close();
    }
  }

  @override
  Future<void> write(AppPreferences value) async {
    final db = await _open();
    try {
      await db.transaction((txn) async {
        // Refuse to replace an unreadable or incompatible existing snapshot.
        await _read(txn);
        await txn.insert('preferences', {
          'id': 1,
          'language': value.language.name,
          'theme': value.theme.name,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });
    } finally {
      await db.close();
    }
  }
}
