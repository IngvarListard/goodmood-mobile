import 'package:sqflite/sqflite.dart';

abstract final class ActivitySchema {
  static const version = 12;

  static const _nameConstraint = '''
    CHECK ((name IS NULL AND typeof(name_key) = 'text' AND length(name_key) > 0)
        OR (name_key IS NULL AND typeof(name) = 'text' AND length(name) > 0))
  ''';
  static const _positionColumn =
      "position INTEGER NOT NULL CHECK (typeof(position) = 'integer' AND position >= 0)";

  static const statements = [
    '''
    CREATE TABLE activity_groups (
      id INTEGER PRIMARY KEY AUTOINCREMENT CHECK (id > 0),
      name TEXT,
      name_key TEXT,
      $_positionColumn,
      $_nameConstraint
    )
    ''',
    '''
    CREATE TABLE activities (
      id INTEGER PRIMARY KEY AUTOINCREMENT CHECK (id > 0),
      group_id INTEGER NOT NULL REFERENCES activity_groups(id) ON DELETE RESTRICT,
      name TEXT,
      name_key TEXT,
      icon_kind TEXT NOT NULL CHECK (icon_kind IN ('builtin', 'emoji')),
      icon_value TEXT NOT NULL CHECK (typeof(icon_value) = 'text' AND length(icon_value) > 0),
      $_positionColumn,
      archived INTEGER NOT NULL DEFAULT 0 CHECK (archived IN (0, 1)),
      $_nameConstraint
    )
    ''',
    '''
    CREATE TABLE entry_activities (
      entry_id INTEGER NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
      activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE RESTRICT,
      PRIMARY KEY (entry_id, activity_id)
    )
    ''',
    'CREATE INDEX activity_groups_position ON activity_groups(position)',
    'CREATE INDEX activities_group_position ON activities(group_id, position)',
    'CREATE INDEX entry_activities_activity_id ON entry_activities(activity_id)',
  ];

  // Keep the persisted IDs, order, and localization keys stable.
  static const starterGroupKeys = ['movement', 'social', 'tasks', 'rest'];
  static const starterActivityKeys = [
    ['walk', 'gym', 'bike'],
    ['family', 'friends', 'meet'],
    ['work', 'study', 'home'],
    ['read', 'movie', 'games'],
  ];

  static final starterGroupRows = List<Map<String, Object?>>.unmodifiable([
    for (var group = 0; group < starterGroupKeys.length; group++)
      Map<String, Object?>.unmodifiable({
        'id': group + 1,
        'name': null,
        'name_key': starterGroupKeys[group],
        'position': group,
      }),
  ]);

  static final starterActivityRows = _buildStarterActivityRows();

  static List<Map<String, Object?>> _buildStarterActivityRows() {
    var activityId = 1;
    return List.unmodifiable([
      for (var group = 0; group < starterActivityKeys.length; group++)
        for (
          var position = 0;
          position < starterActivityKeys[group].length;
          position++
        )
          Map<String, Object?>.unmodifiable({
            'id': activityId++,
            'group_id': group + 1,
            'name': null,
            'name_key': starterActivityKeys[group][position],
            'icon_kind': 'builtin',
            'icon_value': starterActivityKeys[group][position],
            'position': position,
            'archived': 0,
          }),
    ]);
  }

  /// Use only in the create/upgrade or legacy backup restore transaction.
  static Future<void> seedStarterCatalog(DatabaseExecutor db) async {
    for (final row in starterGroupRows) {
      await db.insert('activity_groups', row);
    }
    for (final row in starterActivityRows) {
      await db.insert('activities', row);
    }
  }
}
