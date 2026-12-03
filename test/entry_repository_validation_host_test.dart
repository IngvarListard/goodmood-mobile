import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';

import 'support/host_sqlite.dart';

void main() {
  setUpAll(initHostSqlite);

  test(
    'update keeps historical sleep and date but rejects invalid changes',
    () async {
      final db = await HostDatabase.create();
      final repo = await EntryRepository.open(databasePath: db.path);
      addTearDown(() async {
        await repo.close();
        await db.dispose();
      });

      final future = DateTime(2099, 1, 1);
      final imported = await repo.importLegacyBatch([
        LegacyImportRow(
          identity: const LegacyIdentity('validation', 1, 'entries', '42'),
          entry: Entry(
            date: future,
            ratings: const {'mood': 4},
            sleepMinutes: 1530,
          ),
          historicalCreatedAt: '2020-01-01 12:00:00',
          ciphertext: Uint8List.fromList([1, 2, 3]),
        ),
      ]);
      final id = imported.single.localId!;
      final saved = (await repo.readById(id))!;
      expect(saved.entry.sleepMinutes, 1530);
      expect(saved.entry.date, future);

      final edited = await repo.update(
        saved,
        Entry(date: future, ratings: const {'mood': 7}, sleepMinutes: 1530),
      );
      expect(edited.entry.ratings, {'mood': 7});

      await expectLater(
        repo.update(
          edited,
          Entry(date: future, ratings: const {'mood': 7}, sleepMinutes: 1531),
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        repo.update(
          edited,
          Entry(
            date: future.add(const Duration(days: 1)),
            ratings: const {'mood': 7},
            sleepMinutes: 1530,
          ),
        ),
        throwsA(isA<ArgumentError>()),
      );
      await expectLater(
        repo.update(
          edited,
          Entry(
            date: future,
            ratings: const {'mood': 7, summaryScaleId: 5},
            sleepMinutes: 1530,
          ),
        ),
        throwsA(isA<ArgumentError>()),
      );

      final unchanged = (await repo.readById(id))!;
      expect(unchanged.entry.ratings, {'mood': 7});
      expect(unchanged.entry.sleepMinutes, 1530);
      expect(unchanged.entry.date, future);

      final allowed = await repo.update(
        edited,
        Entry(
          date: DateTime(2020, 1, 2),
          ratings: const {'mood': 7},
          sleepMinutes: 1440,
        ),
      );
      expect(allowed.entry.sleepMinutes, 1440);
      expect(allowed.entry.date, DateTime(2020, 1, 2));
    },
  );

  test('disabled scale can be removed but not added back', () async {
    final db = await HostDatabase.create();
    final repo = await EntryRepository.open(databasePath: db.path);
    addTearDown(() async {
      await repo.close();
      await db.dispose();
    });

    final id = await repo.create(
      Entry(
        date: DateTime(2020, 1, 1),
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3, 'focus': 0},
      ),
    );
    final saved = (await repo.readById(id))!;
    await repo.scaleCatalog.setEnabled('focus', false);

    final changed = await repo.update(
      saved,
      Entry(
        date: saved.entry.date,
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3, 'focus': 4},
      ),
    );
    expect(changed.entry.ratings['focus'], 4);

    final removed = await repo.update(
      changed,
      Entry(
        date: changed.entry.date,
        ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
      ),
    );
    expect(removed.entry.ratings.containsKey('focus'), isFalse);

    await expectLater(
      repo.update(
        removed,
        Entry(
          date: removed.entry.date,
          ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3, 'focus': 5},
        ),
      ),
      throwsA(
        isA<EntryWriteRolledBack>().having(
          (error) => error.cause,
          'cause',
          isA<ArgumentError>(),
        ),
      ),
    );

    await expectLater(
      repo.create(
        Entry(
          date: DateTime(2020, 1, 2),
          ratings: const {'energy': 2, 'anxiety': 3},
        ),
      ),
      throwsA(isA<EntryWriteRolledBack>()),
    );
    await expectLater(
      repo.create(
        Entry(
          date: DateTime(2020, 1, 2),
          ratings: const {
            'mood': 1,
            'energy': 2,
            'anxiety': 3,
            summaryScaleId: 5,
          },
        ),
      ),
      throwsA(isA<ArgumentError>()),
    );

    final after = (await repo.readById(id))!;
    expect(after.entry.ratings, {'mood': 1, 'energy': 2, 'anxiety': 3});
  });
}
