import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('summary excludes trash and persists visibility across reopen', (
    _,
  ) async {
    final databasePath = path.join(
      await getDatabasesPath(),
      'synthetic_summary.db',
    );
    await deleteDatabase(databasePath);
    addTearDown(() => deleteDatabase(databasePath));
    final date = DateTime(2024, 3, 1);
    var repository = await EntryRepository.open(databasePath: databasePath);
    try {
      final id = await repository.create(
        Entry(
           date: date,
           ratings: const {'mood': 0, 'energy': 6, 'anxiety': 8},
           sleepMinutes: 435,
        ),
      );
      var summary = await repository.readSummary(days: 7, through: date);
       expect(summary.average('mood'), 0);
       expect(summary.averageSleepMinutes, 435);
       // Строка «Состояние» — реальная строка diary_scales с настройками
      // по умолчанию, идущая в определениях первой.
      final state = summary.scales.first;
      expect(state.id, summaryScaleId);
      expect(state.name, isNull);
      expect(state.color, 0xff315c39);
      expect(state.marker, ScaleMarker.circle);
      expect(state.contribution, ScaleContribution.none);
      expect(state.isEnabled, isTrue);
      await repository.moveToTrash(id);
      summary = await repository.readSummary(days: 7, through: date);
       expect(summary.days.every((day) => day.values.isEmpty), isTrue);
       expect(summary.days.last.sleepMinutes, isNull);
       expect(summary.averageSleepMinutes, isNull);
       await repository.restoreFromTrash(id);
      await repository.scaleCatalog.setSeriesVisible(summaryScaleId, false);
      // Внешний вид «Состояния» настраивается только по цвету и маркеру;
      // строка overall хранит эти настройки как обычная строка каталога.
      await repository.scaleCatalog.update(
        summaryScaleId,
        const DiaryScaleDraft(
          name: null,
          isRequired: false,
          color: 0xff445566,
          marker: ScaleMarker.diamond,
          contribution: ScaleContribution.none,
        ),
      );
    } finally {
      await repository.close();
    }
    repository = await EntryRepository.open(databasePath: databasePath);
    try {
      expect(await repository.scaleCatalog.readHiddenSeries(), {
        summaryScaleId,
      });
      final summary = await repository.readSummary(days: 7, through: date);
      expect(summary.average('mood'), 0);
      expect(summary.average(summaryScaleId), closeTo(8 / 3, 1e-10));
       expect(summary.recordedDays.single.sleepMinutes, 435);
       expect(summary.averageSleepMinutes, 435);
      // Обновлённый вид «Состояния» сохраняется между перезапусками.
      final state = summary.scales.first;
      expect(state.id, summaryScaleId);
      expect(state.color, 0xff445566);
      expect(state.marker, ScaleMarker.diamond);
      expect(state.name, isNull);
      expect(state.contribution, ScaleContribution.none);
      expect(state.isEnabled, isTrue);
    } finally {
      await repository.close();
    }
  });
}
