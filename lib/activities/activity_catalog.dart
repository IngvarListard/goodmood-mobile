import 'package:sqflite/sqflite.dart';

import 'activity.dart';

class ActivityCatalogSnapshot {
  const ActivityCatalogSnapshot({
    required this.groups,
    required this.activities,
    required this.usedIds,
  });

  final List<ActivityGroup> groups;
  final List<Activity> activities;

  /// Includes links from entries in the trash until those entries are purged.
  final Set<int> usedIds;
}

class ActivityCatalogException implements Exception {
  const ActivityCatalogException(this.code);

  final String code;

  @override
  String toString() => 'ActivityCatalogException: $code';
}

abstract interface class ActivityCatalog {
  Future<ActivityCatalogSnapshot> readCatalog();
  Future<int> createGroup(String name);
  Future<void> renameGroup(int id, String name);
  Future<void> deleteGroup(int id);
  Future<void> moveGroup(int id, int offset);

  Future<int> createActivity({
    required int groupId,
    required String name,
    required ActivityIcon icon,
  });
  Future<void> updateActivity(
    int id, {
    String? name,
    ActivityIcon? icon,
    int? groupId,
  });
  Future<void> moveActivity(int id, int offset);
  Future<void> setArchived(int id, {required bool archived});
  Future<void> deleteActivity(int id);
}

class SqliteActivityCatalog implements ActivityCatalog {
  const SqliteActivityCatalog(this._database);

  final Database _database;
  static const _groups = 'activity_groups';
  static const _activities = 'activities';
  static const _links = 'entry_activities';

  @override
  Future<ActivityCatalogSnapshot> readCatalog() => _inTransaction((txn) async {
    final groups = await txn.query(_groups, orderBy: 'position, id');
    final activities = await txn.rawQuery('''
      SELECT a.* FROM activities a JOIN activity_groups g ON g.id = a.group_id
      ORDER BY g.position, g.id, a.position, a.id
    ''');
    final used = await txn.query(
      _links,
      columns: ['activity_id'],
      distinct: true,
    );
    return ActivityCatalogSnapshot(
      groups: List.unmodifiable(groups.map(ActivityGroup.fromRow)),
      activities: List.unmodifiable(activities.map(Activity.fromRow)),
      usedIds: Set.unmodifiable(used.map((row) => row['activity_id'] as int)),
    );
  });

  @override
  Future<int> createGroup(String name) => _inTransaction((txn) async {
    return txn.insert(_groups, {
      ..._nameValues(name),
      'position': await _nextPosition(txn, _groups),
    });
  });

  @override
  Future<void> renameGroup(int id, String name) => _inTransaction((txn) async {
    await _update(txn, _groups, id, _nameValues(name));
  });

  @override
  Future<void> deleteGroup(int id) => _inTransaction((txn) async {
    if (await _exists(txn, _activities, 'group_id', id)) {
      throw const ActivityCatalogException('group_not_empty');
    }
    await _delete(txn, _groups, id);
  });

  @override
  Future<void> moveGroup(int id, int offset) =>
      _inTransaction((txn) => _move(txn, _groups, id, offset));

  @override
  Future<int> createActivity({
    required int groupId,
    required String name,
    required ActivityIcon icon,
  }) => _inTransaction((txn) async {
    final values = {..._nameValues(name), ..._iconValues(icon)};
    await _requireGroup(txn, groupId);
    return txn.insert(_activities, {
      ...values,
      'group_id': groupId,
      'position': await _nextPosition(txn, _activities, groupId: groupId),
    });
  });

  @override
  Future<void> updateActivity(
    int id, {
    String? name,
    ActivityIcon? icon,
    int? groupId,
  }) => _inTransaction((txn) async {
    final values = <String, Object?>{
      if (name != null) ..._nameValues(name),
      if (icon != null) ..._iconValues(icon),
    };
    final oldGroup = await _activityGroup(txn, id);
    if (groupId != null && groupId != oldGroup) {
      await _requireGroup(txn, groupId);
      values['group_id'] = groupId;
      values['position'] = await _nextPosition(
        txn,
        _activities,
        groupId: groupId,
      );
    }
    if (values.isNotEmpty) await _update(txn, _activities, id, values);
  });

  @override
  Future<void> moveActivity(int id, int offset) => _inTransaction((txn) async {
    final groupId = await _activityGroup(txn, id);
    await _move(txn, _activities, id, offset, groupId: groupId);
  });

  @override
  Future<void> setArchived(int id, {required bool archived}) => _inTransaction(
    (txn) => _update(txn, _activities, id, {'archived': archived ? 1 : 0}),
  );

  @override
  Future<void> deleteActivity(int id) => _inTransaction((txn) async {
    if (await _exists(txn, _links, 'activity_id', id)) {
      throw const ActivityCatalogException('activity_in_use');
    }
    await _delete(txn, _activities, id);
  });

  Future<T> _inTransaction<T>(Future<T> Function(Transaction) operation) async {
    try {
      return await _database.transaction(operation);
    } on DatabaseException {
      // SQLite errors can include bound values, including private names/icons.
      throw const ActivityCatalogException('storage_error');
    }
  }

  static Map<String, Object?> _nameValues(String name) {
    if (!isValidActivityName(name)) {
      throw const ActivityCatalogException('invalid_name');
    }
    return {'name': name.trim(), 'name_key': null};
  }

  static Map<String, Object?> _iconValues(ActivityIcon icon) {
    if (!isValidActivityIcon(icon.kind, icon.value)) {
      throw const ActivityCatalogException('invalid_icon');
    }
    return {'icon_kind': icon.kind, 'icon_value': icon.value};
  }

  static Future<bool> _exists(
    Transaction txn,
    String table,
    String column,
    int value,
  ) async => (await txn.rawQuery(
    'SELECT 1 FROM $table WHERE $column = ? LIMIT 1',
    [value],
  )).isNotEmpty;

  static Future<void> _requireGroup(Transaction txn, int id) async {
    if (!await _exists(txn, _groups, 'id', id)) throw _missing(_groups);
  }

  static Future<int> _activityGroup(Transaction txn, int id) async {
    final rows = await txn.query(
      _activities,
      columns: ['group_id'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) throw _missing(_activities);
    return rows.single['group_id'] as int;
  }

  static Future<void> _update(
    Transaction txn,
    String table,
    int id,
    Map<String, Object?> values,
  ) async {
    final changed = await txn.update(
      table,
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed != 1) throw _missing(table);
  }

  static Future<void> _delete(Transaction txn, String table, int id) async {
    final changed = await txn.delete(table, where: 'id = ?', whereArgs: [id]);
    if (changed != 1) throw _missing(table);
  }

  static ActivityCatalogException _missing(String table) =>
      ActivityCatalogException(
        table == _groups ? 'group_not_found' : 'activity_not_found',
      );

  static Future<int> _nextPosition(
    Transaction txn,
    String table, {
    int? groupId,
  }) async {
    final rows = await txn.rawQuery(
      'SELECT MAX(position) AS last FROM $table${groupId == null ? '' : ' WHERE group_id = ?'}',
      groupId == null ? null : [groupId],
    );
    return ((rows.single['last'] as int?) ?? -1) + 1;
  }

  static Future<void> _move(
    Transaction txn,
    String table,
    int id,
    int offset, {
    int? groupId,
  }) async {
    final rows = await txn.query(
      table,
      columns: ['id', 'position'],
      where: groupId == null ? null : 'group_id = ?',
      whereArgs: groupId == null ? null : [groupId],
      orderBy: 'position, id',
    );
    final current = rows.indexWhere((row) => row['id'] == id);
    if (current == -1) throw _missing(table);
    final target =
        current + offset.clamp(-current, rows.length - 1 - current).toInt();
    if (target == current) return;

    // Reassign positions after moving in the stable order. This also works for
    // gapped or tied positions, for example after deleting or importing rows.
    final batch = txn.batch();
    for (var index = 0; index < rows.length; index++) {
      var position = index;
      if (index == current) {
        position = target;
      } else if (current < index && index <= target) {
        position--;
      } else if (target <= index && index < current) {
        position++;
      }
      final row = rows[index];
      if (row['position'] != position) {
        batch.update(
          table,
          {'position': position},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    }
    await batch.commit(noResult: true);
  }
}
