import 'dart:convert';
import 'dart:typed_data';

import '../activities/activity.dart';
import '../activities/activity_schema.dart';
import '../entries/entry.dart';
import '../entries/entry_schema.dart';
import '../insights/insight_repository.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_schema.dart';
import 'legacy_payload.dart';

class MobileBackupException implements Exception {
  const MobileBackupException(this.code);
  final String code;
  @override
  String toString() => 'MobileBackupException: $code';
}

class MobileBackupArchive {
  const MobileBackupArchive({
    required this.sourceId,
    required this.ownerId,
    required this.table,
    required this.key,
    required this.document,
  });

  final String sourceId;
  final int ownerId;
  final String table;
  final String key;
  final Map<String, Object?> document;

  Map<String, Object?> toJson() => {
    'source_id': sourceId,
    'owner_id': ownerId,
    'entity_table': table,
    'entity_key': key,
    'document': document,
  };
}

class MobileRestorePreview {
  const MobileRestorePreview({required this.hasUserData});
  final bool hasUserData;
}

class MobileBackup {
  MobileBackup({
    required Map<String, List<Map<String, Object?>>> tables,
    required List<MobileBackupArchive> archive,
  }) : this._(tables: tables, archive: archive, allowHiddenSleep: true);

  MobileBackup._({
    required this.tables,
    required this.archive,
    required bool allowHiddenSleep,
  }) {
    _validate(allowHiddenSleep: allowHiddenSleep);
  }

  static const formatVersion = 7;
  static const schemaVersion = EntrySchema.version;
  static const maxPlaintextSize = 32 * 1024 * 1024 - (8 + 1 + 32);
  // The fixed columns are part of the v1–v3 wire format, not the current catalog.
  static const _fixedScaleIds = [
    'mood',
    'energy',
    'anxiety',
    'focus',
    'aggression',
  ];
  static const _baseTableColumns = <String, List<String>>{
    'entries': [
      'id',
      'date',
      'created_at',
      'sleep_minutes',
      'note',
      'deleted_at',
      'state_label',
      'historical_created_at',
      'stable_id',
      'event_minute_of_day',
      'historical_event_period',
    ],
    'entry_tombstones': ['id', 'stable_id'],
    'insights': [
      'id',
      'context',
      'category',
      'advice',
      'identity',
      'entry_id',
      'created_at',
      'updated_at',
      'deleted_at',
      'state_label',
      'period_label',
    ],
    'state_periods': ['id', 'start_date', 'end_date', 'state_label'],
    'preferences': ['id', 'language', 'theme'],
    'reminder_settings': ['slot', 'minute', 'enabled'],
    'legacy_provenance': [
      'source_id',
      'owner_id',
      'entity_table',
      'entity_key',
      'local_id',
      'related_entry_key',
      'group_key',
    ],
  };
  static const _activityTableColumns = <String, List<String>>{
    ..._baseTableColumns,
    'activity_groups': ['id', 'name', 'name_key', 'position'],
    'activities': [
      'id',
      'group_id',
      'name',
      'name_key',
      'icon_kind',
      'icon_value',
      'position',
      'archived',
    ],
    'entry_activities': ['entry_id', 'activity_id'],
  };
  static const _v4TableColumns = <String, List<String>>{
    ..._activityTableColumns,
    'diary_scales': [
      'id',
      'name',
      'is_required',
      'color',
      'marker',
      'contribution',
      'is_enabled',
      'position',
    ],
    'entry_ratings': ['entry_id', 'scale_id', 'value'],
    'hidden_series': ['scale_id'],
  };
  static const _v5TableColumns = <String, List<String>>{
    ..._v4TableColumns,
    'dismissals': ['day'],
  };
  static final Map<String, List<String>> tableColumns =
      Map<String, List<String>>.unmodifiable({
        ..._v5TableColumns,
        'insights': [
          ..._baseTableColumns['insights']!,
          'text',
        ],
        'insight_conditions': const [
          'insight_id',
          'scale_id',
          'min_value',
          'max_value',
          'position',
        ],
        'insight_helped_events': const ['id', 'insight_id', 'helped_at'],
        'insight_card_dismissals': const ['insight_id', 'day'],
        'insight_rotation': const ['day', 'insight_id'],
      });
  static const _integerColumns = <String, Set<String>>{
    'entries': {
      'id',
      'created_at',
      'sleep_minutes',
      'deleted_at',
      'event_minute_of_day',
    },
    'entry_tombstones': {'id'},
    'insights': {'id', 'entry_id', 'created_at', 'updated_at', 'deleted_at'},
    'state_periods': {'id'},
    'preferences': {'id'},
    'reminder_settings': {'slot', 'minute', 'enabled'},
    'legacy_provenance': {'owner_id', 'local_id'},
    'activity_groups': {'id', 'position'},
    'activities': {'id', 'group_id', 'position', 'archived'},
    'entry_activities': {'entry_id', 'activity_id'},
    'diary_scales': {'is_required', 'color', 'is_enabled', 'position'},
    'entry_ratings': {'entry_id', 'value'},
    'hidden_series': {},
    'dismissals': {},
    'insight_conditions': {
      'insight_id',
      'min_value',
      'max_value',
      'position',
    },
    'insight_helped_events': {'id', 'insight_id', 'helped_at'},
    'insight_card_dismissals': {'insight_id'},
    'insight_rotation': {'insight_id'},
  };
  static const _requiredColumns = <String, Set<String>>{
    'entries': {'id', 'date', 'stable_id'},
    'entry_tombstones': {'id', 'stable_id'},
    'insights': {'id', 'created_at', 'updated_at'},
    'state_periods': {'id', 'start_date', 'state_label'},
    'preferences': {'id', 'language', 'theme'},
    'reminder_settings': {'slot', 'enabled'},
    'legacy_provenance': {
      'source_id',
      'owner_id',
      'entity_table',
      'entity_key',
    },
    'activity_groups': {'id', 'position'},
    'activities': {
      'id',
      'group_id',
      'icon_kind',
      'icon_value',
      'position',
      'archived',
    },
    'entry_activities': {'entry_id', 'activity_id'},
    'diary_scales': {
      'id',
      'is_required',
      'color',
      'marker',
      'contribution',
      'is_enabled',
      'position',
    },
    'entry_ratings': {'entry_id', 'scale_id', 'value'},
    'hidden_series': {'scale_id'},
    'dismissals': {'day'},
    'insight_conditions': {
      'insight_id',
      'scale_id',
      'min_value',
      'max_value',
      'position',
    },
    'insight_helped_events': {'id', 'insight_id', 'helped_at'},
    'insight_card_dismissals': {'insight_id', 'day'},
    'insight_rotation': {'day', 'insight_id'},
  };

  final Map<String, List<Map<String, Object?>>> tables;
  final List<MobileBackupArchive> archive;

  int get entryCount =>
      tables['entries']!.where((row) => row['deleted_at'] == null).length;
  int get trashCount => tables['entries']!.length - entryCount;

  Uint8List encode() {
    final bytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'version': formatVersion,
          'schemaVersion': schemaVersion,
          'tables': tables,
          'archive': archive.map((item) => item.toJson()).toList(),
        }),
      ),
    );
    if (bytes.length > maxPlaintextSize) {
      throw const MobileBackupException('size');
    }
    return bytes;
  }

  factory MobileBackup.parse(Uint8List bytes) {
    try {
      if (bytes.length > maxPlaintextSize) {
        throw const MobileBackupException('size');
      }
      final text = utf8.decode(bytes);
      _BackupJsonGuard(text).check();
      final root = jsonDecode(text);
      if (root is! Map<String, dynamic> ||
          root.length != 4 ||
          root['version'] is! int ||
          root['schemaVersion'] is! int ||
          root['tables'] is! Map<String, dynamic> ||
          root['archive'] is! List) {
        throw const MobileBackupException('invalid');
      }
      if (!const {
        (1, 10),
        (2, 11),
        (3, 12),
        (4, 14),
        (5, 15),
        (6, 16),
        (formatVersion, schemaVersion),
      }.contains((root['version'], root['schemaVersion']))) {
        throw const MobileBackupException('version');
      }
      final version = root['version'] as int;
      final columns = switch (version) {
        1 || 2 => _baseTableColumns,
        3 => _activityTableColumns,
        4 => _v4TableColumns,
        5 => _v5TableColumns,
        _ => tableColumns,
      };
      final rawTables = root['tables'] as Map<String, dynamic>;
      if (rawTables.length != columns.length ||
          !columns.keys.every(rawTables.containsKey)) {
        throw const MobileBackupException('invalid');
      }
      final tables = <String, List<Map<String, Object?>>>{};
      final legacyRatings = <Map<String, Object?>>[];
      for (final name in columns.keys) {
        final rows = rawTables[name];
        if (rows is! List) throw const MobileBackupException('invalid');
        tables[name] = rows.map((row) {
          if (row is! Map<String, dynamic>) {
            throw const MobileBackupException('invalid');
          }
          final result = Map<String, Object?>.from(row);
          if (version < 4 && name == 'entries') {
            for (final id in _fixedScaleIds) {
              if (!result.containsKey(id)) {
                throw const MobileBackupException('invalid');
              }
              final value = result.remove(id);
              if (value == null && id != 'mood') continue;
              if (value is! int || value < 0 || value > 10) {
                throw const MobileBackupException('invalid');
              }
              legacyRatings.add({
                'entry_id': result['id'],
                'scale_id': id,
                'value': value,
              });
            }
            if (version == 1) {
              if (result.containsKey('event_minute_of_day') ||
                  result.containsKey('historical_event_period')) {
                throw const MobileBackupException('invalid');
              }
              result['event_minute_of_day'] = null;
              result['historical_event_period'] = null;
            }
          }
          return result;
        }).toList();
      }
      if (version < 3) {
        tables['activity_groups'] = ActivitySchema.starterGroupRows;
        tables['activities'] = ActivitySchema.starterActivityRows;
        tables['entry_activities'] = [];
      }
      if (version < 4) {
        tables['diary_scales'] = DiaryScaleSchema.starterRows
            .map((row) => Map<String, Object?>.of(row))
            .toList();
        tables['entry_ratings'] = legacyRatings;
        tables['hidden_series'] = [];
      }
      if (version < 5) {
        tables['dismissals'] = [];
      }
      if (version < 6) {
        tables['insight_conditions'] = [];
        tables['insight_helped_events'] = [];
        tables['insight_card_dismissals'] = [];
        tables['insight_rotation'] = [];
        for (final row in tables['insights']!) {
          row['text'] = null;
        }
      }
      final archive = (root['archive'] as List).map((item) {
        if (item is! Map<String, dynamic> ||
            item.length != 5 ||
            item['source_id'] is! String ||
            item['owner_id'] is! int ||
            item['entity_table'] is! String ||
            item['entity_key'] is! String ||
            item['document'] is! Map<String, dynamic>) {
          throw const MobileBackupException('invalid');
        }
        return MobileBackupArchive(
          sourceId: item['source_id'] as String,
          ownerId: item['owner_id'] as int,
          table: item['entity_table'] as String,
          key: item['entity_key'] as String,
          document: Map<String, Object?>.from(item['document'] as Map),
        );
      }).toList();
      return MobileBackup._(
        tables: tables,
        archive: archive,
        allowHiddenSleep: version >= 7,
      );
    } on MobileBackupException {
      rethrow;
    } on FormatException {
      throw const MobileBackupException('invalid');
    } on TypeError {
      throw const MobileBackupException('invalid');
    }
  }

  static Map<String, Object?> parseArchiveDocument(Uint8List bytes) {
    try {
      final text = utf8.decode(bytes);
      _BackupJsonGuard(text).check();
      final document = jsonDecode(text);
      if (document is! Map<String, dynamic>) {
        throw const MobileBackupException('invalid');
      }
      return Map<String, Object?>.from(document);
    } on FormatException {
      throw const MobileBackupException('invalid');
    }
  }

  void _validate({required bool allowHiddenSleep}) {
    if (tables.length != tableColumns.length ||
        !tableColumns.keys.every(tables.containsKey)) {
      throw const MobileBackupException('invalid');
    }
    for (final table in tableColumns.entries) {
      final columns = table.value;
      final primary = <Object?>{};
      for (final row in tables[table.key]!) {
        if (row.length != columns.length || !columns.every(row.containsKey)) {
          throw const MobileBackupException('invalid');
        }
        for (final column in columns) {
          final value = row[column];
          if (_requiredColumns[table.key]!.contains(column) && value == null) {
            throw const MobileBackupException('invalid');
          }
          final intColumn = _integerColumns[table.key]!.contains(column);
          if (value != null && (intColumn ? value is! int : value is! String)) {
            throw const MobileBackupException('invalid');
          }
        }
        final id = switch (table.key) {
          'legacy_provenance' => (
            row['source_id'],
            row['owner_id'],
            row['entity_table'],
            row['entity_key'],
          ),
          'reminder_settings' => row['slot'],
          'entry_ratings' => (row['entry_id'], row['scale_id']),
          'hidden_series' => row['scale_id'],
          'dismissals' => row['day'],
          'entry_activities' => (row['entry_id'], row['activity_id']),
          'insight_conditions' => (row['insight_id'], row['scale_id']),
          'insight_card_dismissals' => (row['insight_id'], row['day']),
          'insight_rotation' => row['day'],
          _ => row['id'],
        };
        if (!primary.add(id)) throw const MobileBackupException('invalid');
      }
    }
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final activeLabels = StateLabel.values.map((value) => value.name).toSet();
    final categories = InsightCategory.values
        .map((value) => value.name)
        .toSet();
    bool validDate(Object? date) {
      final parsed = DateTime.tryParse('${date}T00:00:00.000Z');
      return parsed != null &&
          parsed.toIso8601String().substring(0, 10) == date;
    }

    bool validTime(Object? time) =>
        time == null ||
        time is int &&
            time >= -8640000000000000000 &&
            time <= 8640000000000000000;
    bool validLabel(Object? label) =>
        label == null || activeLabels.contains(label);
    final entriesById = <int, Map<String, Object?>>{};
    final stableEntries = <String>{};
    final stableTombstones = <String>{};
    for (final row in tables['entries']!) {
      if (!uuid.hasMatch(row['stable_id'] as String) ||
          !stableEntries.add(row['stable_id'] as String)) {
        throw const MobileBackupException('invalid');
      }
      entriesById[row['id'] as int] = row;
      if (row['id'] as int < 1) {
        throw const MobileBackupException('invalid');
      }
      final eventMinute = row['event_minute_of_day'] as int?;
      final eventPeriod = row['historical_event_period'] as String?;
      if ((eventMinute != null && (eventMinute < 0 || eventMinute >= 1440)) ||
          (eventPeriod != null &&
              !const {'morning', 'day', 'evening'}.contains(eventPeriod))) {
        throw const MobileBackupException('invalid');
      }
      if (!validDate(row['date']) ||
          !validTime(row['created_at']) ||
          !validTime(row['deleted_at']) ||
          !validLabel(row['state_label']) ||
          (row['sleep_minutes'] as int? ?? 0) < 0) {
        throw const MobileBackupException('invalid');
      }
    }
    _validateActivityCatalog(entriesById);
    _validateDiaryScales(entriesById, allowHiddenSleep: allowHiddenSleep);
    final tombstoneIds = <Object?>{};
    for (final row in tables['entry_tombstones']!) {
      if ((row['id'] as int) < 1 ||
          !uuid.hasMatch(row['stable_id'] as String) ||
          !stableTombstones.add(row['stable_id'] as String)) {
        throw const MobileBackupException('invalid');
      }
      tombstoneIds.add(row['id']);
      final entry = entriesById[row['id']];
      if (entry == null
          ? stableEntries.contains(row['stable_id'])
          : entry['stable_id'] != row['stable_id'] ||
                entry['deleted_at'] == null) {
        throw const MobileBackupException('invalid');
      }
    }
    var openPeriods = 0;
    for (final row in tables['state_periods']!) {
      final start = row['start_date'] as String;
      final end = row['end_date'] as String?;
      if ((row['id'] as int) < 1 ||
          !validDate(start) ||
          !validLabel(row['state_label']) ||
          (end != null && (!validDate(end) || start.compareTo(end) > 0)) ||
          (end == null && ++openPeriods > 1)) {
        throw const MobileBackupException('invalid');
      }
    }
    final insightIds = <int>{};
    for (final row in tables['insights']!) {
      final context = row['context'];
      final category = row['category'];
      final rawAdvice = row['advice'];
      final text = row['text'];
      final hasLegacy = context != null || category != null || rawAdvice != null;
      if ((hasLegacy &&
              (context == null || category == null || rawAdvice == null)) ||
          (text != null && (text as String).trim().isEmpty) ||
          (text == null && context == null)) {
        throw const MobileBackupException('invalid');
      }
      if (rawAdvice != null) {
        final Object? advice;
        try {
          advice = jsonDecode(rawAdvice as String);
        } on FormatException {
          throw const MobileBackupException('invalid');
        }
        if (advice is! List || advice.any((item) => item is! String)) {
          throw const MobileBackupException('invalid');
        }
      }
      final id = row['id'] as int;
      if (id < 1 ||
          (category != null && !categories.contains(category)) ||
          !validLabel(row['state_label']) ||
          !validLabel(row['period_label']) ||
          !validTime(row['created_at']) ||
          !validTime(row['updated_at']) ||
          !validTime(row['deleted_at'])) {
        throw const MobileBackupException('invalid');
      }
      insightIds.add(id);
    }
    final scaleIds = <String>{
      for (final row in tables['diary_scales']!) row['id'] as String,
    };
    final conditionPositions = <int, Set<int>>{};
    for (final row in tables['insight_conditions']!) {
      final insightId = row['insight_id'] as int;
      final scaleId = row['scale_id'] as String;
      final min = row['min_value'] as int;
      final max = row['max_value'] as int;
      final position = row['position'] as int;
      if (!insightIds.contains(insightId) ||
          !scaleIds.contains(scaleId) ||
          scaleId == summaryScaleId ||
          min < 0 ||
          min > 10 ||
          max < 0 ||
          max > 10 ||
          min > max ||
          position < 0 ||
          !(conditionPositions[insightId] ??= <int>{}).add(position)) {
        throw const MobileBackupException('invalid');
      }
    }
    for (final row in tables['insight_helped_events']!) {
      if (!insightIds.contains(row['insight_id'] as int) ||
          !validTime(row['helped_at'])) {
        throw const MobileBackupException('invalid');
      }
    }
    for (final row in tables['insight_card_dismissals']!) {
      if (!insightIds.contains(row['insight_id'] as int) ||
          !EntrySchema.isValidDay(row['day'])) {
        throw const MobileBackupException('invalid');
      }
    }
    for (final row in tables['insight_rotation']!) {
      if (!EntrySchema.isValidDay(row['day']) ||
          !insightIds.contains(row['insight_id'] as int)) {
        throw const MobileBackupException('invalid');
      }
    }
    final preferences = tables['preferences']!;
    if (preferences.length != 1 ||
        preferences.single['id'] != 1 ||
        !{
          'system',
          'russian',
          'english',
        }.contains(preferences.single['language']) ||
        !{'system', 'light', 'dark'}.contains(preferences.single['theme'])) {
      throw const MobileBackupException('invalid');
    }
    final reminders = tables['reminder_settings']!;
    if (reminders.length != 4 ||
        !reminders.map((row) => row['slot']).toSet().containsAll({
          0,
          1,
          2,
          3,
        })) {
      throw const MobileBackupException('invalid');
    }
    for (final row in reminders) {
      final minute = row['minute'] as int?;
      if (!{0, 1}.contains(row['enabled']) ||
          (minute != null && (minute < 0 || minute >= 1440)) ||
          (row['enabled'] == 1 && minute == null)) {
        throw const MobileBackupException('invalid');
      }
    }
    if (tables['dismissals']!.any(
      (row) => !EntrySchema.isValidDay(row['day']),
    )) {
      throw const MobileBackupException('invalid');
    }
    final groups = <String, Map<String, List<Map<String, Object?>>>>{};
    const legacyTables = [
      'entries',
      'medications',
      'medication_logs',
      'medication_dose_changes',
      'insights',
      'user_notification_settings',
      'ai_findings',
      'user_ai_settings',
      'state_periods',
      'ai_chat_messages',
      'episode_warnings',
    ];
    final localIds = <int>{};
    final provenance =
        <(Object?, Object?, Object?, Object?), Map<String, Object?>>{};
    for (final row in tables['legacy_provenance']!) {
      final local = row['local_id'] as int?;
      if (!legacyTables.contains(row['entity_table']) ||
          (row['owner_id'] as int) <= 0 ||
          !RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ).hasMatch(row['source_id'] as String) ||
          row['entity_key'] == '' ||
          (row['entity_table'] == 'entries'
              ? local == null ||
                    local < 1 ||
                    !localIds.add(local) ||
                    (!entriesById.containsKey(local) &&
                        !tombstoneIds.contains(local))
              : local != null)) {
        throw const MobileBackupException('invalid');
      }
      provenance[(
            row['source_id'],
            row['owner_id'],
            row['entity_table'],
            row['entity_key'],
          )] =
          row;
    }
    final archiveKeys = <(Object?, Object?, Object?, Object?)>{};
    for (final item in archive) {
      final identity = (item.sourceId, item.ownerId, item.table, item.key);
      final provenanceRow = provenance[identity];
      if (!archiveKeys.add(identity) ||
          provenanceRow == null ||
          item.document.length != 4 ||
          item.document['version'] is! int ||
          item.document['version'] != 1 ||
          item.document['hash'] is! String ||
          !(item.document['hash'] as String).contains(
            RegExp(r'^[0-9a-f]{64}$'),
          ) ||
          item.document['values'] is! Map ||
          item.document['links'] is! Map) {
        throw const MobileBackupException('invalid');
      }
      final values = Map<String, Object?>.from(item.document['values'] as Map);
      final links = item.document['links'] as Map;
      final related = item.table == 'insights'
          ? values['entry_id']?.toString()
          : null;
      final groupReference = item.table == 'ai_chat_messages'
          ? values['session_id']?.toString()
          : {'medication_logs', 'medication_dose_changes'}.contains(item.table)
          ? values['medication_id']?.toString()
          : null;
      if (provenanceRow['related_entry_key'] != related ||
          provenanceRow['group_key'] != groupReference) {
        throw const MobileBackupException('invalid');
      }
      if (item.table == 'entries' &&
          values.keys.any(
            (key) => {
              'date',
              'mood_score',
              'energy',
              'anxiety',
              'focus',
              'aggression',
              'note',
            }.contains(key),
          )) {
        throw const MobileBackupException('invalid');
      }
      final key = item.table == 'user_ai_settings'
          ? '${item.ownerId}'
          : item.table == 'user_notification_settings'
          ? values['slot']
          : '${values['id']}';
      if (key != item.key || values['user_id'] != item.ownerId) {
        throw const MobileBackupException('invalid');
      }
      final expectedLinks = <String, String>{
        if (item.table == 'entries') 'state_period_id': 'state_periods',
        if (item.table == 'insights') 'entry_id': 'entries',
        if (item.table == 'medication_logs' ||
            item.table == 'medication_dose_changes')
          'medication_id': 'medications',
      };
      for (final link in expectedLinks.entries) {
        final value = values[link.key];
        final detail = links[link.key];
        if (value == null
            ? detail != null
            : detail is! Map ||
                  detail.length != 3 ||
                  detail['table'] != link.value ||
                  detail['id'] != value ||
                  detail['resolved'] is! bool) {
          throw const MobileBackupException('invalid');
        }
      }
      if (links.keys.any((key) => !expectedLinks.containsKey(key))) {
        throw const MobileBackupException('invalid');
      }
      final groupKey = jsonEncode([item.sourceId, item.ownerId]);
      final group = groups.putIfAbsent(
        groupKey,
        () => {
          for (final table in legacyTables) table: <Map<String, Object?>>[],
        },
      );
      if (item.table == 'entries') {
        values.putIfAbsent('date', () => '2000-01-01');
        values.putIfAbsent('mood_score', () => 0);
        values.putIfAbsent('energy', () => null);
        values.putIfAbsent('anxiety', () => null);
        values.putIfAbsent('focus', () => null);
        values.putIfAbsent('aggression', () => null);
        values.putIfAbsent('sleep_hours', () => null);
        values.putIfAbsent('note', () => null);
        values.putIfAbsent('created_at', () => '2000-01-01');
      }
      group[item.table]!.add(values);
    }
    for (final MapEntry(key: identity, value: row) in provenance.entries) {
      if (!archiveKeys.contains(identity) &&
          !(row['entity_table'] == 'entries' &&
              tombstoneIds.contains(row['local_id']) &&
              !entriesById.containsKey(row['local_id']))) {
        throw const MobileBackupException('invalid');
      }
    }
    for (final group in groups.entries) {
      final identity = jsonDecode(group.key) as List;
      try {
        LegacyPayload.parse(
          utf8.encode(
            jsonEncode({
              'version': 1,
              'sourceId': identity[0],
              'ownerId': identity[1],
              'excludedUnowned': 0,
              'tables': group.value,
            }),
          ),
        );
      } on LegacyPayloadException {
        throw const MobileBackupException('invalid');
      }
    }
    // Корзина остаётся связанной с метками удаления после полного восстановления.
    if (entriesById.entries.any(
      (entry) =>
          entry.value['deleted_at'] != null &&
          !tombstoneIds.contains(entry.key),
    )) {
      throw const MobileBackupException('invalid');
    }
  }

  void _validateActivityCatalog(Map<int, Map<String, Object?>> entriesById) {
    final groupIds = <int>{};
    for (final row in tables['activity_groups']!) {
      final id = row['id'] as int;
      if (id < 1 ||
          (row['position'] as int) < 0 ||
          !isValidActivityGroupNameFields(
            row['name'] as String?,
            row['name_key'] as String?,
          )) {
        throw const MobileBackupException('invalid');
      }
      groupIds.add(id);
    }
    final activityIds = <int>{};
    for (final row in tables['activities']!) {
      final id = row['id'] as int;
      if (id < 1 ||
          !groupIds.contains(row['group_id']) ||
          (row['position'] as int) < 0 ||
          !const {0, 1}.contains(row['archived']) ||
          !isValidActivityNameFields(
            row['name'] as String?,
            row['name_key'] as String?,
          ) ||
          !isValidActivityIcon(
            row['icon_kind'] as String,
            row['icon_value'] as String,
          )) {
        throw const MobileBackupException('invalid');
      }
      activityIds.add(id);
    }
    for (final row in tables['entry_activities']!) {
      // Trashed entries still have a row; a tombstone alone cannot be linked.
      if (!entriesById.containsKey(row['entry_id']) ||
          !activityIds.contains(row['activity_id'])) {
        throw const MobileBackupException('invalid');
      }
    }
  }

  void _validateDiaryScales(
    Map<int, Map<String, Object?>> entriesById, {
    required bool allowHiddenSleep,
  }) {
    final scaleIds = <String>{};
    var summaryRows = 0;
    for (final row in tables['diary_scales']!) {
      if (row['id'] == summaryScaleId) summaryRows++;
      if (row['id'] == summaryScaleId
          ? !DiaryScaleSchema.isValidSummaryRow(row)
          : !DiaryScaleSchema.isValidDefinitionRow(row)) {
        throw const MobileBackupException('invalid');
      }
      scaleIds.add(row['id'] as String);
    }
    // Снимок v4 обязан содержать ровно одну закреплённую строку «Состояния».
    if (summaryRows != 1) throw const MobileBackupException('invalid');
    for (final row in tables['entry_ratings']!) {
      final value = row['value'] as int;
      if (row['scale_id'] == summaryScaleId ||
          !entriesById.containsKey(row['entry_id']) ||
          !scaleIds.contains(row['scale_id']) ||
          value < 0 ||
          value > 10) {
        throw const MobileBackupException('invalid');
      }
    }
    for (final row in tables['hidden_series']!) {
      final id = row['scale_id'];
      if (!scaleIds.contains(id) && !(allowHiddenSleep && id == sleepSeriesId)) {
        throw const MobileBackupException('invalid');
      }
    }
  }
}

class _BackupJsonGuard {
  _BackupJsonGuard(this.text);
  final String text;
  int pos = 0;
  Never fail() => throw const MobileBackupException('invalid');
  void space() {
    while (pos < text.length && ' \n\r\t'.contains(text[pos])) {
      pos++;
    }
  }

  String string() {
    final start = pos++;
    while (pos < text.length) {
      final c = text[pos++];
      if (c == '\\') {
        if (pos >= text.length) fail();
        pos++;
      } else if (c == '"') {
        final value = jsonDecode(text.substring(start, pos)) as String;
        for (var i = 0; i < value.length; i++) {
          final unit = value.codeUnitAt(i);
          if (unit >= 0xd800 && unit <= 0xdbff) {
            if (++i >= value.length ||
                value.codeUnitAt(i) < 0xdc00 ||
                value.codeUnitAt(i) > 0xdfff) {
              fail();
            }
          } else if (unit >= 0xdc00 && unit <= 0xdfff) {
            fail();
          }
        }
        return value;
      }
    }
    fail();
  }

  void check() {
    value(0);
    space();
    if (pos != text.length) fail();
  }

  void value(int depth) {
    if (depth > 32) fail();
    space();
    if (pos >= text.length) fail();
    final c = text[pos];
    if (c == '"') {
      string();
      return;
    }
    if (c == '{' || c == '[') {
      pos++;
      final object = c == '{';
      final end = object ? '}' : ']';
      final keys = <String>{};
      space();
      if (pos < text.length && text[pos] == end) {
        pos++;
        return;
      }
      while (true) {
        if (object) {
          space();
          if (pos >= text.length || text[pos] != '"' || !keys.add(string())) {
            fail();
          }
          space();
          if (pos >= text.length || text[pos++] != ':') fail();
        }
        value(depth + 1);
        space();
        if (pos >= text.length) fail();
        final next = text[pos++];
        if (next == end) return;
        if (next != ',') fail();
      }
    }
    final start = pos;
    while (pos < text.length && !' \n\r\t,]}'.contains(text[pos])) {
      pos++;
    }
    if (start == pos) fail();
    final token = text.substring(start, pos);
    if (RegExp(r'^-?(?:0|[1-9]\d*)$').hasMatch(token)) {
      final decoded = jsonDecode(token);
      if (decoded is! int || BigInt.parse(token) != BigInt.from(decoded)) {
        fail();
      }
    }
  }
}
