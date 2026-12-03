import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Host SQLite for repository tests. Keeps Android-only checks on a device.
void initHostSqlite() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

/// A unique temporary database file removed with the test.
class HostDatabase {
  HostDatabase._(this.directory, this.path);

  final Directory directory;
  final String path;

  static Future<HostDatabase> create([String name = 'entries.db']) async {
    final directory = await Directory.systemTemp.createTemp('goodmood_host_');
    return HostDatabase._(directory, p.join(directory.path, name));
  }

  Future<void> dispose() async {
    if (await databaseFactory.databaseExists(path)) {
      await databaseFactory.deleteDatabase(path);
    }
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}
