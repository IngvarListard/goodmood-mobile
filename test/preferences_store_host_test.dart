import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';

import 'support/host_sqlite.dart';

void main() {
  setUpAll(initHostSqlite);

  late HostDatabase database;
  late SqlitePreferencesStore store;

  setUp(() async {
    database = await HostDatabase.create();
    store = SqlitePreferencesStore(databasePath: database.path);
  });

  tearDown(() => database.dispose());

  test(
    'insights default to enabled and persist when database is reopened',
    () async {
      expect((await store.read()).insightsEnabled, isTrue);

      await store.write(
        const AppPreferences(theme: AppTheme.dark, insightsEnabled: false),
      );
      final reopened = SqlitePreferencesStore(databasePath: database.path);

      expect((await reopened.read()).insightsEnabled, isFalse);
      expect((await reopened.read()).theme, AppTheme.dark);
    },
  );

  test('unreadable insight preference fails closed', () async {
    await store.read();
    final sidecar = File('${database.directory.path}/insights_enabled');
    await sidecar.writeAsString('invalid');

    expect((await store.read()).insightsEnabled, isFalse);
  });
}
