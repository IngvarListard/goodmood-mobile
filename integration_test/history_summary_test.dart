import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('summary excludes trash and persists visibility across reopen', (_) async {
    final databasePath = path.join(await getDatabasesPath(), 'synthetic_summary.db');
    await deleteDatabase(databasePath);
    addTearDown(() => deleteDatabase(databasePath));
    final date = DateTime(2024, 3, 1);
    var repository = await EntryRepository.open(databasePath: databasePath);
    try {
      final id = await repository.create(Entry(
        date: date,
        ratings: const {'mood': 0, 'energy': 6, 'anxiety': 8},
      ));
      var summary = await repository.readSummary(days: 7, through: date);
      expect(summary.average('mood'), 0);
      expect(summary.average(summaryScaleId), closeTo(8 / 3, 1e-10));
      await repository.moveToTrash(id);
      summary = await repository.readSummary(days: 7, through: date);
      expect(summary.days.every((day) => day.values.isEmpty), isTrue);
      await repository.restoreFromTrash(id);
      await repository.scaleCatalog.setSeriesVisible(summaryScaleId, false);
      await repository.scaleCatalog.setSeriesVisible('mood', false);
    } finally {
      await repository.close();
    }
    repository = await EntryRepository.open(databasePath: databasePath);
    try {
      expect(await repository.scaleCatalog.readHiddenSeries(), {summaryScaleId, 'mood'});
      final summary = await repository.readSummary(days: 7, through: date);
      expect(summary.average('mood'), 0);
      expect(summary.average(summaryScaleId), closeTo(8 / 3, 1e-10));
    } finally {
      await repository.close();
    }
  });
}
