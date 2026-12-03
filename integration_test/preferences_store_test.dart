import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String testPath;

  setUp(() async {
    testPath = path.join(
      await getDatabasesPath(),
      'synthetic_preferences_test.db',
    );
    await deleteDatabase(testPath);
  });
  tearDown(() async => deleteDatabase(testPath));

  testWidgets('defaults, persistence, and return to system', (tester) async {
    var store = SqlitePreferencesStore(databasePath: testPath);
    var value = await store.read();
    expect(value.language, AppLanguage.system);
    expect(value.theme, AppTheme.system);

    await store.write(
      const AppPreferences(language: AppLanguage.russian, theme: AppTheme.dark),
    );
    store = SqlitePreferencesStore(databasePath: testPath);
    value = await store.read();
    expect(value.language, AppLanguage.russian);
    expect(value.theme, AppTheme.dark);

    await store.write(
      const AppPreferences(
        language: AppLanguage.english,
        theme: AppTheme.light,
      ),
    );
    value = await SqlitePreferencesStore(databasePath: testPath).read();
    expect(value.language, AppLanguage.english);
    expect(value.theme, AppTheme.light);

    await store.write(const AppPreferences());
    value = await SqlitePreferencesStore(databasePath: testPath).read();
    expect(value.language, AppLanguage.system);
    expect(value.theme, AppTheme.system);
  });

  testWidgets('failed save preserves the entire previous snapshot', (
    tester,
  ) async {
    final store = SqlitePreferencesStore(databasePath: testPath);
    await store.write(
      const AppPreferences(language: AppLanguage.russian, theme: AppTheme.dark),
    );
    final db = await openDatabase(testPath);
    await db.execute('''
      CREATE TRIGGER fail_preferences_save BEFORE INSERT ON preferences
      BEGIN SELECT RAISE(ABORT, 'synthetic save failure'); END
    ''');
    await db.close();

    await expectLater(
      store.write(
        const AppPreferences(
          language: AppLanguage.english,
          theme: AppTheme.light,
        ),
      ),
      throwsA(isA<DatabaseException>()),
    );
    final value = await SqlitePreferencesStore(databasePath: testPath).read();
    expect(value.language, AppLanguage.russian);
    expect(value.theme, AppTheme.dark);
  });

  testWidgets('invalid values cannot be silently replaced', (tester) async {
    final store = SqlitePreferencesStore(databasePath: testPath);
    await store.read();
    final db = await openDatabase(testPath);
    await db.execute('PRAGMA ignore_check_constraints = ON');
    await db.update(
      'preferences',
      {'language': 'synthetic-unknown', 'theme': 'dark'},
      where: 'id = ?',
      whereArgs: [1],
    );
    await db.close();

    await expectLater(store.read(), throwsStateError);
    await expectLater(store.write(const AppPreferences()), throwsStateError);
    final reopened = await openDatabase(testPath);
    expect(
      (await reopened.query('preferences')).single['language'],
      'synthetic-unknown',
    );
    await reopened.close();
  });

  testWidgets('unversioned existing data is not overwritten', (tester) async {
    var db = await openDatabase(testPath);
    await db.execute('CREATE TABLE existing_data (value TEXT NOT NULL)');
    await db.insert('existing_data', {'value': 'synthetic'});
    await db.close();

    final store = SqlitePreferencesStore(databasePath: testPath);
    await expectLater(store.read(), throwsStateError);
    await expectLater(store.write(const AppPreferences()), throwsStateError);
    db = await openDatabase(testPath);
    expect(await db.getVersion(), 0);
    expect((await db.query('existing_data')).single['value'], 'synthetic');
    await db.close();
  });
}
