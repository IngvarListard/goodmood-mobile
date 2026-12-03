import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

Entry _entry({DateTime? date, String note = 'synthetic note'}) => Entry(
  date: date ?? DateTime(2020, 1, 2),
  ratings: const {
    'mood': 1,
    'energy': 2,
    'anxiety': 3,
    'focus': 4,
    'aggression': 5,
  },
  sleepMinutes: 456,
  note: note,
  stateLabel: StateLabel.steady,
  eventMinuteOfDay: 1182,
  historicalEventPeriod: 'evening',
);

Iterable<int> _activityIds(SavedEntry saved) =>
    saved.activities.map((activity) => activity.id);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String testPath;
  late EntryRepository repository;
  late Database db;
  late DateTime now;

  setUp(() async {
    testPath = path.join(await getDatabasesPath(), 'synthetic_entry_links.db');
    await deleteDatabase(testPath);
    now = DateTime.utc(2024);
    repository = await EntryRepository.open(
      databasePath: testPath,
      now: () => now,
    );
    db = await openDatabase(testPath, singleInstance: false);
  });

  tearDown(() async {
    await db.close();
    await repository.close();
    await deleteDatabase(testPath);
  });

  testWidgets('link insert failure rolls back entry creation and replacement', (
    _,
  ) async {
    final id = await repository.create(_entry(), activityIds: {2});
    final entriesBefore = await db.query('entries');
    final linksBefore = await db.query('entry_activities');
    await db.execute('''
      CREATE TRIGGER reject_synthetic_link BEFORE INSERT ON entry_activities
      WHEN NEW.activity_id = 3
      BEGIN SELECT RAISE(ABORT, 'synthetic link failure'); END
    ''');
    final rolledBack = throwsA(
      isA<EntryWriteRolledBack>().having(
        (error) => error.cause.toString(),
        'cause',
        contains('synthetic link failure'),
      ),
    );
    await expectLater(
      repository.create(_entry(), activityIds: {1, 3}),
      rolledBack,
    );
    expect(await db.query('entries'), entriesBefore);
    expect(await db.query('entry_activities'), linksBefore);

    await expectLater(repository.replaceActivities(id, {1, 3}), rolledBack);
    expect(await db.query('entries'), entriesBefore);
    expect(await db.query('entry_activities'), linksBefore);

    await db.execute('DROP TRIGGER reject_synthetic_link');
    final replaced = await repository.replaceActivities(id, {1, 3});
    expect(_activityIds(replaced), [1, 3]);
  });

  testWidgets('same-day entries keep independent selections and order', (
    _,
  ) async {
    final first = await repository.create(_entry(), activityIds: {3, 1});
    final second = await repository.create(_entry(), activityIds: {4});
    final unlinked = await repository.create(_entry());
    final expected = <int, Iterable<int>>{
      unlinked: [],
      second: [4],
      first: [1, 3],
    };
    for (final rows in [
      await repository.readPage(),
      await repository.readAll(),
    ]) {
      expect(rows.map((saved) => saved.id), expected.keys);
      for (final saved in rows) {
        expect(_activityIds(saved), expected[saved.id]);
      }
    }
    expect(await repository.readPage(before: DateTime(2020, 1, 2)), isEmpty);
  });

  testWidgets('large same-day page attaches links without an ID bind per row', (
    _,
  ) async {
    final older = await repository.create(
      _entry(date: DateTime(2020, 1, 1)),
      activityIds: {2},
    );
    final day = await repository.create(_entry(), activityIds: {1});
    await db.execute('''
      WITH RECURSIVE counters(n) AS (
        SELECT 1 UNION ALL SELECT n + 1 FROM counters WHERE n < 1000
      )
      INSERT INTO entries (date, created_at)
      SELECT '2020-01-02', n FROM counters
    ''');
    final page = await repository.readPage(before: DateTime(2020, 1, 3));
    expect(page, hasLength(1002));
    expect(page.first.id, day);
    expect(page.last.id, older);
    expect(
      page.where((saved) => saved.activities.isNotEmpty).map(_activityIds),
      [
        [1],
        [2],
      ],
    );
  });

  testWidgets('link replacement and ordinary update write separate tables', (
    _,
  ) async {
    final id = await repository.create(_entry(), activityIds: {1, 2});
    await db.update('entries', {'historical_created_at': 'synthetic time'});
    final fieldsBefore = (await db.query('entries')).single;
    final original = (await repository.readById(id))!;
    await db.execute('''
      CREATE TRIGGER reject_synthetic_entry_update BEFORE UPDATE ON entries
      BEGIN SELECT RAISE(ABORT, 'unexpected entry update'); END
    ''');

    final edited = await repository.replaceActivities(id, {2, 4});
    expect(_activityIds(edited), [2, 4]);
    expect(edited.id, original.id);
    expect(edited.createdAt, original.createdAt);
    expect(edited.historicalCreatedAt, original.historicalCreatedAt);
    expect(edited.entry.note, original.entry.note);
    expect(edited.entry.eventMinuteOfDay, original.entry.eventMinuteOfDay);
    expect((await db.query('entries')).single, fieldsBefore);

    await db.execute('DROP TRIGGER reject_synthetic_entry_update');
    for (final operation in ['INSERT', 'DELETE', 'UPDATE']) {
      await db.execute('''
        CREATE TRIGGER reject_link_$operation BEFORE $operation ON entry_activities
        BEGIN SELECT RAISE(ABORT, 'unexpected link change'); END
      ''');
    }
    final updated = await repository.update(
      original,
      _entry(note: 'synthetic edited note'),
    );
    expect(updated.entry.note, 'synthetic edited note');
    expect(_activityIds(updated), [2, 4]);
    expect(_activityIds((await repository.readById(id))!), [2, 4]);
  });

  testWidgets('archived links can be retained or removed but not added', (
    _,
  ) async {
    final linked = await repository.create(_entry(), activityIds: {1});
    final other = await repository.create(_entry(), activityIds: {2});
    final catalog = repository.activityCatalog;
    await catalog.setArchived(1, archived: true);
    final rolledBack = throwsA(isA<EntryWriteRolledBack>());

    await expectLater(
      repository.create(_entry(), activityIds: {1, 3}),
      rolledBack,
    );
    expect((await repository.readAll()).map((saved) => saved.id), [
      other,
      linked,
    ]);
    await expectLater(repository.replaceActivities(other, {1}), rolledBack);
    expect(_activityIds((await repository.readById(other))!), [2]);

    final kept = await repository.replaceActivities(linked, {1, 3});
    expect(_activityIds(kept), [1, 3]);
    expect(kept.activities.first.archived, isTrue);
    final removed = await repository.replaceActivities(linked, {3});
    expect(_activityIds(removed), [3]);
    await expectLater(repository.replaceActivities(linked, {1, 3}), rolledBack);
    expect(_activityIds((await repository.readById(linked))!), [3]);
    await catalog.setArchived(1, archived: false);
    expect(_activityIds(await repository.replaceActivities(linked, {1})), [1]);
  });

  testWidgets('entry reads show current metadata and saved catalog order', (
    _,
  ) async {
    final id = await repository.create(_entry(), activityIds: {4, 3, 1});
    final catalog = repository.activityCatalog;
    await catalog.updateActivity(
      1,
      groupId: 2,
      name: 'synthetic renamed activity',
      icon: const ActivityIcon('emoji', '👩‍🚀'),
    );
    await catalog.moveGroup(2, -1);
    await catalog.setArchived(1, archived: true);

    void expectCurrent(SavedEntry saved) {
      expect(saved.id, id);
      expect(_activityIds(saved), [4, 1, 3]);
      final activity = saved.activities[1];
      expect(activity.groupId, 2);
      expect(activity.name, 'synthetic renamed activity');
      expect(activity.nameKey, isNull);
      expect(activity.icon.kind, 'emoji');
      expect(activity.icon.value, '👩‍🚀');
      expect(activity.archived, isTrue);
    }

    expectCurrent((await repository.readById(id))!);
    expectCurrent((await repository.readPage()).single);
    await repository.moveToTrash(id);
    expect(await repository.readById(id), isNull);
    expect(await repository.readPage(), isEmpty);
    expectCurrent((await repository.readTrash()).single);
    await repository.restoreFromTrash(id);
    expectCurrent((await repository.readById(id))!);
  });

  testWidgets(
    'expired trash purge removes only the expired entries and links',
    (_) async {
      final purged = await repository.create(_entry(), activityIds: {1, 2});
      final kept = await repository.create(_entry(), activityIds: {2});
      final catalog = repository.activityCatalog;
      await repository.moveToTrash(purged);
      expect((await catalog.readCatalog()).usedIds, {1, 2});
      await expectLater(
        repository.replaceActivities(purged, {}),
        throwsA(isA<EntryWriteRolledBack>()),
      );
      expect(_activityIds((await repository.readTrash()).single), [1, 2]);

      now = now.add(const Duration(days: 30));
      await repository.purgeExpiredTrash();
      expect(await repository.readTrash(), isEmpty);
      expect(await db.query('entries', columns: ['id']), [
        {'id': kept},
      ]);
      expect(await db.query('entry_activities'), [
        {'entry_id': kept, 'activity_id': 2},
      ]);
      final snapshot = await catalog.readCatalog();
      expect(snapshot.usedIds, {2});
      expect(
        snapshot.activities.map((activity) => activity.id),
        containsAll([1, 2]),
      );
      expect(snapshot.groups.map((group) => group.id), contains(1));
    },
  );
}
