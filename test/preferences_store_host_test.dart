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

  test('day review scale selection supports uncapped legitimate IDs', () async {
    expect(await store.readSelectedScaleIds(), isNull);

    final many = <String>{
      for (var i = 0; i < 70; i++)
        'custom-${i.toRadixString(16).padLeft(32, '0')}',
      'mood',
      'overall',
    };
    expect(many.length, greaterThan(64));
    await store.writeSelectedScaleIds(many);
    final reopened = SqlitePreferencesStore(databasePath: database.path);
    expect(await reopened.readSelectedScaleIds(), many);

    await reopened.writeSelectedScaleIds(<String>{});
    expect(await reopened.readSelectedScaleIds(), isEmpty);
    expect(await reopened.readSelectedScaleIds(), isNotNull);

    await File('${database.directory.path}/day_review_scales').writeAsString(
      'not json',
    );
    expect(await reopened.readSelectedScaleIds(), isNull);
    await File('${database.directory.path}/day_review_scales').writeAsString(
      '[1]',
    );
    expect(await reopened.readSelectedScaleIds(), isNull);
    await File('${database.directory.path}/day_review_scales').writeAsString(
      '["unknown-scale-id"]',
    );
    expect(await reopened.readSelectedScaleIds(), {'unknown-scale-id'});
  });

  test('rapid day review scale writes stay ordered and use unique temp files',
      () async {
    final first = 'custom-${'1'.padLeft(32, '0')}';
    final second = 'custom-${'2'.padLeft(32, '0')}';
    final writes = <Future<void>>[
      store.writeSelectedScaleIds({first}),
      store.writeSelectedScaleIds({second}),
    ];
    await Future.wait(writes);
    expect(await store.readSelectedScaleIds(), {second});
    expect(
      database.directory
          .listSync()
          .where((entity) => entity.path.endsWith('.tmp')),
      isEmpty,
    );
  });
}
