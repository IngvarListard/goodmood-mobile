import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';

import 'support/host_sqlite.dart';

void main() {
  setUpAll(initHostSqlite);

  test('restored insight stays hidden today but not tomorrow', () async {
    final db = await HostDatabase.create();
    final repo = await EntryRepository.open(
      databasePath: db.path,
      now: () => DateTime(2024, 4, 1, 10),
    );
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });

    final insight = await repo.createInsight(
      const InsightDraft(
        context: 'Synthetic context',
        category: InsightCategory.general,
        advice: ['Synthetic advice'],
        stateLabel: StateLabel.low,
      ),
    );
    final today = DateTime(2024, 4, 1, 10);
    await repo.hide(today);
    expect(await repo.isHidden(today), isTrue);

    await repo.trashInsight(insight.id);
    expect(
      (await repo.readInsights()).where((item) => item.id == insight.id),
      isEmpty,
    );
    await repo.restoreInsight(insight.id);

    expect((await repo.readInsights()).single.id, insight.id);
    expect(await repo.isHidden(DateTime(2024, 4, 1, 23, 59)), isTrue);
    expect(await repo.isHidden(DateTime(2024, 4, 2)), isFalse);
  });
}
