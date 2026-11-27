import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_dismissal.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String dismissalPath;
  late String entriesPath;
  late String preferencesPath;

  setUp(() async {
    final root = await getDatabasesPath();
    dismissalPath = path.join(root, 'synthetic_dismissals.db');
    entriesPath = path.join(root, 'synthetic_dismissal_entries.db');
    preferencesPath = path.join(root, 'synthetic_dismissal_preferences.db');
    await deleteDatabase(dismissalPath);
    await deleteDatabase(entriesPath);
    await deleteDatabase(preferencesPath);
  });

  tearDown(() async {
    await deleteDatabase(dismissalPath);
    await deleteDatabase(entriesPath);
    await deleteDatabase(preferencesPath);
  });

  testWidgets('dismissal survives reopen by date without changing other data', (
    _,
  ) async {
    final repo = await EntryRepository.open(databasePath: entriesPath);
    final insight = await repo.createInsight(
      const InsightDraft(
        context: 'Synthetic context',
        category: InsightCategory.coping,
        advice: ['Synthetic advice'],
      ),
    );
    final preferences = SqlitePreferencesStore(databasePath: preferencesPath);
    await preferences.write(
      const AppPreferences(language: AppLanguage.english, theme: AppTheme.dark),
    );
    var store = SqliteInsightDismissalStore(databasePath: dismissalPath);
    final today = DateTime(2024, 3, 31, 23, 59);
    final sameDay = DateTime.utc(2024, 3, 31, 1);
    final tomorrow = DateTime(2024, 4, 1);
    expect(await store.isHidden(today), isFalse);
    await store.hide(today);
    await store.hide(sameDay);
    store = SqliteInsightDismissalStore(databasePath: dismissalPath);
    expect(await store.isHidden(sameDay), isTrue);
    expect(await store.isHidden(tomorrow), isFalse);
    await store.hide(tomorrow);
    await store.unhide(today);
    expect(await store.isHidden(sameDay), isFalse);
    expect(await store.isHidden(tomorrow), isTrue);
    expect((await repo.readInsights()).single.id, insight.id);
    final savedPreferences = await preferences.read();
    expect(savedPreferences.language, AppLanguage.english);
    expect(savedPreferences.theme, AppTheme.dark);
    await repo.close();
  });

  testWidgets('unversioned unrelated database is not overwritten', (_) async {
    final db = await openDatabase(dismissalPath, singleInstance: false);
    await db.execute('CREATE TABLE unrelated (value TEXT)');
    await db.insert('unrelated', {'value': 'synthetic'});
    await db.close();
    final store = SqliteInsightDismissalStore(databasePath: dismissalPath);
    await expectLater(store.hide(DateTime(2024)), throwsStateError);
    final reopened = await openDatabase(dismissalPath, singleInstance: false);
    expect((await reopened.query('unrelated')).single['value'], 'synthetic');
    await reopened.close();
  });
}
