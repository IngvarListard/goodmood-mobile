import 'dart:io';

import '../entries/entry_repository.dart';
import '../reminders/reminder_channel.dart';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

enum AppLanguage { system, russian, english }

enum AppTheme { system, light, dark }

class AppPreferences {
  const AppPreferences({
    this.language = AppLanguage.system,
    this.theme = AppTheme.system,
    this.insightsEnabled = true,
  });

  final AppLanguage language;
  final AppTheme theme;
  final bool insightsEnabled;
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

  Future<File> _insightsFile() async {
    final location =
        databasePath ?? path.join(await getDatabasesPath(), 'entries.db');
    return File(path.join(path.dirname(location), 'insights_enabled'));
  }

  Future<bool> _readInsightsEnabled() async {
    try {
      final file = await _insightsFile();
      if (!await file.exists()) return true;
      return (await file.readAsString()).trim() == 'true';
    } catch (_) {
      // A damaged or unreadable preference must never leak an insight alert.
      return false;
    }
  }

  Future<void> _writeInsightsEnabled(bool enabled) async {
    final file = await _insightsFile();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(enabled ? 'true' : 'false', flush: true);
    await temporary.rename(file.path);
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
      return await const SqlitePreferencesStore()._read(
        db,
        insightsEnabled: true,
      );
    } finally {
      await db.close();
    }
  }

  Future<AppPreferences> _read(
    DatabaseExecutor db, {
    required bool insightsEnabled,
  }) async {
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
    return AppPreferences(
      language: language.single,
      theme: theme.single,
      insightsEnabled: insightsEnabled,
    );
  }

  @override
  Future<AppPreferences> read() async {
    final insightsEnabled = await _readInsightsEnabled();
    final db = await _open();
    try {
      return await _read(db, insightsEnabled: insightsEnabled);
    } finally {
      await db.close();
    }
  }

  @override
  Future<void> write(AppPreferences value) async {
    final previousInsightsEnabled = await _readInsightsEnabled();
    final db = await _open();
    try {
      await db.transaction((txn) async {
        // Refuse to replace an unreadable or incompatible existing snapshot.
        await _read(txn, insightsEnabled: previousInsightsEnabled);
        await txn.insert('preferences', {
          'id': 1,
          'language': value.language.name,
          'theme': value.theme.name,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });
    } finally {
      await db.close();
    }
    if (value.insightsEnabled != previousInsightsEnabled) {
      await _writeInsightsEnabled(value.insightsEnabled);
      if (Platform.isAndroid) {
        try {
          await reminderChannel.invokeMethod<Object?>('reconcile');
        } catch (_) {
          await _writeInsightsEnabled(previousInsightsEnabled);
          rethrow;
        }
      }
    }
  }
}
