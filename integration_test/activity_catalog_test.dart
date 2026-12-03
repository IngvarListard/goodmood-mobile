import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity.dart';
import 'package:goodmood_mobile/activities/activity_catalog.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

const _walkIcon = ActivityIcon(activityBuiltinIconKind, 'walk');
const _compoundIcon = ActivityIcon(activityEmojiIconKind, '👩🏽‍💻');

Matcher _catalogError(String code) => throwsA(
  isA<ActivityCatalogException>().having((error) => error.code, 'code', code),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late String databasePath;
  late EntryRepository repository;
  late DateTime now;

  setUp(() async {
    now = DateTime.utc(2020, 6, 10);
    databasePath = path.join(
      await getDatabasesPath(),
      'synthetic_catalog_test.db',
    );
    await deleteDatabase(databasePath);
    repository = await EntryRepository.open(
      databasePath: databasePath,
      now: () => now,
    );
  });

  tearDown(() async {
    await repository.close();
    await deleteDatabase(databasePath);
  });

  testWidgets(
    'catalog order, transfer, names and icons persist after reopening',
    (_) async {
      final catalog = repository.activityCatalog;
      final starter = await catalog.readCatalog();
      final movement = starter.groups.first.id;
      final walk = starter.activities.first.id;
      final gym = starter.activities[1].id;
      final bike = starter.activities[2].id;
      final group = await catalog.createGroup('  Synthetic group  ');
      final activity = await catalog.createActivity(
        groupId: group,
        name: '  Synthetic activity  ',
        icon: _compoundIcon,
      );
      final created = await catalog.readCatalog();
      expect(created.groups.last.name, 'Synthetic group');
      expect(created.activities.last.name, 'Synthetic activity');
      expect(created.activities.last.icon.value, _compoundIcon.value);

      await catalog.moveGroup(group, -100);
      await catalog.moveActivity(bike, -2);
      await catalog.moveActivity(bike, 1);
      await catalog.renameGroup(movement, 'Synthetic movement');

      Iterable<int> movementOrder(ActivityCatalogSnapshot snapshot) => snapshot
          .activities
          .where((value) => value.groupId == movement)
          .map((value) => value.id);
      expect(movementOrder(await catalog.readCatalog()), [walk, bike, gym]);
      await catalog.updateActivity(
        walk,
        groupId: group,
        name: 'Synthetic walk',
      );
      await catalog.deleteActivity(gym);

      await repository.close();
      repository = await EntryRepository.open(databasePath: databasePath);
      final reopened = await repository.activityCatalog.readCatalog();
      expect(reopened.groups.map((value) => value.id), [
        group,
        ...starter.groups.map((value) => value.id),
      ]);
      expect(reopened.groups[1].name, 'Synthetic movement');
      expect(reopened.groups[1].nameKey, isNull);
      expect(reopened.activities.map((value) => value.id), [
        activity,
        walk,
        bike,
        ...starter.activities.skip(3).map((value) => value.id),
      ]);
      expect(reopened.activities.first.icon.kind, activityEmojiIconKind);
      expect(reopened.activities.first.icon.value, _compoundIcon.value);
      expect(reopened.activities[1].groupId, group);
      expect(reopened.activities[1].name, 'Synthetic walk');
      expect(reopened.activities[1].nameKey, isNull);
      expect(reopened.activities[1].icon.value, 'walk');
      expect(reopened.usedIds, isEmpty);
    },
  );

  testWidgets(
    'archived links protect catalog entries through trash and restore',
    (_) async {
      final catalog = repository.activityCatalog;
      final source = await catalog.createGroup('Synthetic source');
      final target = await catalog.createGroup('Synthetic target');
      final activity = await catalog.createActivity(
        groupId: source,
        name: 'Synthetic linked',
        icon: _walkIcon,
      );
      final entry = await repository.create(
        Entry(
          date: DateTime(2020, 6, 10),
          ratings: const {'mood': 1, 'energy': 2, 'anxiety': 3},
        ),
        activityIds: {activity},
      );

      expect((await catalog.readCatalog()).usedIds, {activity});
      await expectLater(
        catalog.deleteActivity(activity),
        _catalogError('activity_in_use'),
      );
      await catalog.updateActivity(
        activity,
        name: 'Synthetic edited',
        icon: _compoundIcon,
      );
      await catalog.setArchived(activity, archived: true);
      final edited = (await repository.readById(entry))!.activities.single;
      expect(edited.name, 'Synthetic edited');
      expect(edited.icon.value, _compoundIcon.value);
      expect(edited.archived, isTrue);
      await expectLater(
        catalog.deleteGroup(source),
        _catalogError('group_not_empty'),
      );

      await repository.moveToTrash(entry);
      expect((await catalog.readCatalog()).usedIds, {activity});
      expect(
        (await repository.readTrash()).single.activities.single.id,
        activity,
      );
      await expectLater(
        catalog.deleteActivity(activity),
        _catalogError('activity_in_use'),
      );
      await catalog.updateActivity(activity, groupId: target);
      await catalog.deleteGroup(source);

      await repository.restoreFromTrash(entry);
      final restored = (await repository.readById(entry))!.activities.single;
      expect(restored.id, activity);
      expect(restored.groupId, target);
      expect(restored.archived, isTrue);
      await catalog.setArchived(activity, archived: false);
      expect(
        (await repository.readById(entry))!.activities.single.archived,
        isFalse,
      );

      await repository.moveToTrash(entry);
      now = now.add(const Duration(days: 31));
      await repository.purgeExpiredTrash();
      final afterPurge = await catalog.readCatalog();
      expect(afterPurge.usedIds, isEmpty);
      expect(
        afterPurge.activities.any((value) => value.id == activity),
        isTrue,
      );
      await catalog.deleteActivity(activity);
      await catalog.deleteGroup(target);
      final afterDeletion = await catalog.readCatalog();
      expect(
        afterDeletion.activities.any((value) => value.id == activity),
        isFalse,
      );
      expect(afterDeletion.groups.any((value) => value.id == target), isFalse);
    },
  );

  testWidgets('catalog rejects invalid names, icons and incomplete transfers', (
    _,
  ) async {
    final catalog = repository.activityCatalog;
    final starter = await catalog.readCatalog();
    final group = starter.groups.first;
    final activity = starter.activities.first;
    await expectLater(
      catalog.createGroup(' \t '),
      _catalogError('invalid_name'),
    );
    await expectLater(
      catalog.createActivity(
        groupId: group.id,
        name: 'Synthetic',
        icon: const ActivityIcon('builtin', 'unknown'),
      ),
      _catalogError('invalid_icon'),
    );
    await expectLater(
      catalog.createActivity(groupId: 0, name: 'Synthetic', icon: _walkIcon),
      _catalogError('group_not_found'),
    );
    await expectLater(
      catalog.updateActivity(
        activity.id,
        name: 'Synthetic uncommitted',
        groupId: 0,
      ),
      _catalogError('group_not_found'),
    );
    for (final invalid in [
      'a',
      'e\u0301',
      '1',
      '🏽',
      '🇷',
      '😃😃',
      '😃\n',
      '😃\u200D',
    ]) {
      expect(isValidActivityEmoji(invalid), isFalse);
      await expectLater(
        catalog.updateActivity(
          activity.id,
          icon: ActivityIcon(activityEmojiIconKind, invalid),
        ),
        _catalogError('invalid_icon'),
      );
    }
    for (final emoji in [
      '🙂',
      '❤️',
      '👩🏽‍💻',
      '👩‍👩‍👧‍👦',
      '🇷🇺',
      '1️⃣',
      '🏴\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}',
    ]) {
      expect(isValidActivityEmoji(emoji), isTrue);
    }
    final unchanged = await catalog.readCatalog();
    expect(unchanged.groups.length, starter.groups.length);
    expect(unchanged.activities.length, starter.activities.length);
    expect(unchanged.activities.first.nameKey, activity.nameKey);
    expect(unchanged.activities.first.icon.value, activity.icon.value);
    expect(unchanged.activities.first.groupId, group.id);
  });
}
