import '../entries/entry_repository.dart';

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
        databasePath ?? path.join(await getDatabasesPath(), 'entries.db');
    final repository = await EntryRepository.open(databasePath: databasePath);
    await repository.close();
    return openDatabase(location, singleInstance: false);
  }

  static Future<AppPreferences> readLegacy(String location) async {
    if (!await databaseExists(location)) return const AppPreferences();
    final db = await openDatabase(
      location,
      readOnly: true,
      singleInstance: false,
    );
    try {
      if (await db.getVersion() != 1) {
        throw StateError('Unsupported preferences database version');
      }
      return await const SqlitePreferencesStore()._read(db);
    } finally {
      await db.close();
    }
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
