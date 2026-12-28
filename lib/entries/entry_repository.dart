import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../activities/activity.dart';
import '../activities/activity_catalog.dart';
import '../activities/activity_schema.dart';
import '../insights/insight_dismissal.dart';
import '../insights/insight_repository.dart';
import '../insights/insight_schema.dart';
import '../portability/mobile_backup.dart';
import '../preferences/preferences_store.dart';
import '../reminders/reminder_channel.dart';
import '../scales/diary_scale.dart';
import '../scales/diary_scale_catalog.dart';
import '../scales/diary_scale_schema.dart';
import 'entry.dart';
import 'entry_schema.dart';
import 'history_summary.dart';
import 'state_period.dart';

class EntryWriteRolledBack implements Exception {
  const EntryWriteRolledBack(this.cause);
  final Object cause;
}

class LegacyIdentity {
  const LegacyIdentity(this.sourceId, this.ownerId, this.table, this.key);
  final String sourceId;
  final int ownerId;
  final String table;
  final String key;
}

class LegacyImportRow {
  const LegacyImportRow({
    required this.identity,
    this.expectedCiphertext,
    this.ciphertext,
    this.entry,
    this.createdAt,
    this.historicalCreatedAt,
    this.relatedEntryKey,
    this.groupKey,
  });
  final LegacyIdentity identity;
  final Uint8List? expectedCiphertext;
  final Uint8List? ciphertext;
  final Entry? entry;
  final DateTime? createdAt;
  final String? historicalCreatedAt;
  final String? relatedEntryKey;
  final String? groupKey;
}

enum LegacyDisposition { newItem, unchanged, deleted, conflict }

class LegacyImportStatus {
  const LegacyImportStatus(this.identity, this.disposition, this.localId);
  final LegacyIdentity identity;
  final LegacyDisposition disposition;
  final int? localId;
}

class LegacyArchiveItem {
  const LegacyArchiveItem(
    this.identity,
    this.localId,
    this.relatedEntryKey, [
    this.groupKey,
  ]);
  final LegacyIdentity identity;
  final int? localId;
  final String? relatedEntryKey;
  final String? groupKey;
}

class LegacyImportException implements Exception {
  const LegacyImportException(this.code);
  final String code;
  @override
  String toString() => 'LegacyImportException: $code';
}

abstract interface class EntryStore {
  ActivityCatalog get activityCatalog;
  DiaryScaleCatalog get scaleCatalog;
  Future<int> create(
    Entry entry, {
    DateTime? savedAt,
    Set<int> activityIds = const {},
  });
  Future<SavedEntry> update(SavedEntry saved, Entry entry);
  Future<SavedEntry> replaceActivities(int entryId, Set<int> activityIds);
  Future<SavedEntry?> readById(int id);
  Future<SavedEntry?> readLatest();
  Future<List<SavedEntry>> readDay(DateTime date);
  Future<List<SavedEntry>> readPage({DateTime? before});
  Future<HistorySummary> readSummary({
    required int days,
    required DateTime through,
  });
  Future<void> moveToTrash(int id);
  Future<List<SavedEntry>> readTrash();
  Future<void> restoreFromTrash(int id);
  Future<void> purgeExpiredTrash();
  Future<void> close();
}

class EntryRepository
    implements EntryStore, InsightStore, PeriodStore, InsightDismissalStore {
  EntryRepository._(this._database, this._now, this._nativeReminders);

  final Database _database;
  final DateTime Function() _now;
  final bool _nativeReminders;
  Digest? _safetyDigest;
  Digest? _safetyTables;
  List<(LegacyIdentity, Uint8List)>? _safetyArchive;
  @override
  late final ActivityCatalog activityCatalog = SqliteActivityCatalog(_database);
  @override
  late final DiaryScaleCatalog scaleCatalog = SqliteDiaryScaleCatalog(
    _database,
  );

  static const _retention = Duration(hours: 720);
  static const _legacyWhere =
      'source_id = ? AND owner_id = ? AND entity_table = ? AND entity_key = ?';

  List<Object> _legacyArgs(LegacyIdentity id) => [
    id.sourceId,
    id.ownerId,
    id.table,
    id.key,
  ];

  Map<String, Object> _legacyIdentityValues(LegacyIdentity id) => {
    'source_id': id.sourceId,
    'owner_id': id.ownerId,
    'entity_table': id.table,
    'entity_key': id.key,
  };

  Future<Uint8List?> _readLegacyCiphertext(
    DatabaseExecutor db,
    LegacyIdentity identity,
  ) async {
    final args = _legacyArgs(identity);
    final sizes = await db.rawQuery(
      'SELECT length(ciphertext) AS size FROM legacy_archive WHERE $_legacyWhere',
      args,
    );
    if (sizes.isEmpty) return null;
    final size = sizes.single['size'] as int;
    final result = BytesBuilder(copy: false);
    const chunkSize = 256 * 1024;
    for (var offset = 0; offset < size; offset += chunkSize) {
      final chunks = await db.rawQuery(
        'SELECT substr(ciphertext, ?, ?) AS chunk FROM legacy_archive WHERE $_legacyWhere',
        [offset + 1, chunkSize, ...args],
      );
      result.add(chunks.single['chunk'] as Uint8List);
    }
    return result.takeBytes();
  }

  Future<Uint8List?> readLegacyArchive(LegacyIdentity identity) =>
      _database.transaction((txn) => _readLegacyCiphertext(txn, identity));

  Future<LegacyImportStatus> _legacyStatus(
    DatabaseExecutor db,
    LegacyImportRow row, {
    bool lookup = false,
  }) async {
    final identity = row.identity;
    final existing = await db.query(
      'legacy_provenance',
      where: _legacyWhere,
      whereArgs: _legacyArgs(identity),
    );
    if (existing.isEmpty) {
      return LegacyImportStatus(
        identity,
        row.expectedCiphertext == null
            ? LegacyDisposition.newItem
            : LegacyDisposition.conflict,
        null,
      );
    }
    final localId = existing.single['local_id'] as int?;
    if (identity.table == 'entries' && localId != null) {
      final deleted = await db.rawQuery(
        '''
        SELECT id FROM entry_tombstones WHERE id = ?
        UNION ALL SELECT id FROM entries WHERE id = ? AND deleted_at IS NOT NULL
      ''',
        [localId, localId],
      );
      if (deleted.isNotEmpty) {
        return LegacyImportStatus(identity, LegacyDisposition.deleted, localId);
      }
      final active = await db.query(
        'entries',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [localId],
      );
      if (active.isEmpty) {
        return LegacyImportStatus(identity, LegacyDisposition.deleted, localId);
      }
    }
    if (lookup) {
      final archive = await db.query(
        'legacy_archive',
        columns: ['entity_key'],
        where: _legacyWhere,
        whereArgs: _legacyArgs(identity),
        limit: 1,
      );
      return LegacyImportStatus(
        identity,
        archive.isEmpty
            ? LegacyDisposition.conflict
            : LegacyDisposition.unchanged,
        localId,
      );
    }
    final actual = await _readLegacyCiphertext(db, identity);
    return LegacyImportStatus(
      identity,
      actual != null &&
              row.expectedCiphertext != null &&
              listEquals(actual, row.expectedCiphertext)
          ? LegacyDisposition.unchanged
          : LegacyDisposition.conflict,
      localId,
    );
  }

  Future<LegacyImportStatus> lookupLegacyEntry(LegacyIdentity identity) =>
      _database.transaction(
        (txn) => _legacyStatus(
          txn,
          LegacyImportRow(identity: identity),
          lookup: true,
        ),
      );

  Future<List<LegacyArchiveItem>> listLegacyArchive({
    String? table,
    LegacyIdentity? parent,
    int limit = 50,
    int offset = 0,
  }) async {
    if (limit < 1 || limit > 200 || offset < 0) {
      throw const LegacyImportException('pagination');
    }
    final filter = table == null ? null : parent;
    final rows = await _database.rawQuery(
      '''
      SELECT p.source_id, p.owner_id, p.entity_table, p.entity_key,
             p.local_id, p.related_entry_key, p.group_key
      FROM legacy_provenance p JOIN legacy_archive a
        ON p.source_id = a.source_id AND p.owner_id = a.owner_id
       AND p.entity_table = a.entity_table AND p.entity_key = a.entity_key
      WHERE (? IS NULL OR p.entity_table = ?)
        AND (? IS NULL OR (p.source_id = ? AND p.owner_id = ? AND p.group_key = ?))
      ORDER BY p.source_id, p.owner_id, p.entity_table,
        CASE WHEN p.entity_table = 'ai_chat_messages'
          THEN CAST(p.group_key AS INTEGER) END,
        CASE WHEN p.entity_table = 'ai_chat_messages' THEN p.group_key END,
        CASE WHEN p.entity_table IN (
          'entries', 'medications', 'medication_logs', 'medication_dose_changes',
          'insights', 'ai_findings', 'state_periods', 'ai_chat_messages',
          'episode_warnings'
        ) THEN CAST(p.entity_key AS INTEGER) END,
        p.entity_key
      LIMIT ? OFFSET ?
    ''',
      [
        table,
        table,
        filter?.sourceId,
        filter?.sourceId,
        filter?.ownerId,
        filter?.key,
        limit,
        offset,
      ],
    );
    return rows
        .map(
          (row) => LegacyArchiveItem(
            LegacyIdentity(
              row['source_id'] as String,
              row['owner_id'] as int,
              row['entity_table'] as String,
              row['entity_key'] as String,
            ),
            row['local_id'] as int?,
            row['related_entry_key'] as String?,
            row['group_key'] as String?,
          ),
        )
        .toList();
  }

  Future<List<LegacyImportStatus>> _previewLegacy(
    DatabaseExecutor db,
    List<LegacyImportRow> rows,
  ) async {
    final seen = <String>{};
    final result = <LegacyImportStatus>[];
    for (final row in rows) {
      final id = row.identity;
      if (!seen.add(jsonEncode(_legacyArgs(id)))) {
        throw const LegacyImportException('duplicate');
      }
      result.add(await _legacyStatus(db, row));
    }
    return result;
  }

  Future<List<LegacyImportStatus>> previewLegacyImport(
    List<LegacyImportRow> rows,
  ) => _database.transaction((txn) => _previewLegacy(txn, rows));

  Future<Map<String, List<Map<String, Object?>>>> _readMobileTables(
    DatabaseExecutor db,
  ) async {
    final result = <String, List<Map<String, Object?>>>{};
    for (final MapEntry(key: table, value: columns)
        in MobileBackup.tableColumns.entries) {
      final order = switch (table) {
        'legacy_provenance' => 'source_id, owner_id, entity_table, entity_key',
        'reminder_settings' => 'slot',
        'entry_activities' => 'entry_id, activity_id',
        'entry_ratings' => 'entry_id, scale_id',
        'hidden_series' => 'scale_id',
        'dismissals' => 'day',
        'insight_conditions' => 'insight_id, position, scale_id',
        'insight_helped_events' => 'insight_id, helped_at, id',
        'insight_card_dismissals' => 'day, insight_id',
        'insight_rotation' => 'day',
        _ => 'id',
      };
      final rows = await db.query(table, columns: columns, orderBy: order);
      result[table] = [
        for (final row in rows)
          {for (final column in columns) column: row[column]},
      ];
    }
    return result;
  }

  Future<MobileBackup> createMobileBackup({
    required Future<Uint8List> Function(Uint8List, LegacyIdentity) openArchive,
  }) async {
    final snapshot = await _database.transaction((txn) async {
      final tables = await _readMobileTables(txn);
      final rows = await txn.rawQuery('''
        SELECT source_id, owner_id, entity_table, entity_key
        FROM legacy_archive
        ORDER BY source_id, owner_id, entity_table, entity_key
      ''');
      final archive = <(LegacyIdentity, Uint8List)>[];
      for (final row in rows) {
        final id = LegacyIdentity(
          row['source_id'] as String,
          row['owner_id'] as int,
          row['entity_table'] as String,
          row['entity_key'] as String,
        );
        archive.add((id, (await _readLegacyCiphertext(txn, id))!));
      }
      return (tables: tables, archive: archive);
    });
    final archive = <MobileBackupArchive>[];
    for (final (id, ciphertext) in snapshot.archive) {
      final plaintext = await openArchive(ciphertext, id);
      archive.add(
        MobileBackupArchive(
          sourceId: id.sourceId,
          ownerId: id.ownerId,
          table: id.table,
          key: id.key,
          document: MobileBackup.parseArchiveDocument(plaintext),
        ),
      );
    }
    final backup = MobileBackup(tables: snapshot.tables, archive: archive);
    final bytes = backup.encode();
    _safetyDigest = sha256.convert(bytes);
    bytes.fillRange(0, bytes.length, 0);
    _safetyTables = sha256.convert(utf8.encode(jsonEncode(snapshot.tables)));
    _safetyArchive = snapshot.archive;
    return backup;
  }

  // Скрытия входят в полную копию вместе с остальными пользовательскими
  // данными, поэтому учитываются при решении о страховочной копии.
  Future<bool> _hasMobileUserData(DatabaseExecutor db) async {
    for (final table in const [
      'entries',
      'entry_tombstones',
      'insights',
      'insight_conditions',
      'insight_helped_events',
      'insight_card_dismissals',
      'insight_rotation',
      'dismissals',
      'state_periods',
      'legacy_provenance',
      'legacy_archive',
      'hidden_series',
    ]) {
      final rows = await db.rawQuery('SELECT 1 FROM "$table" LIMIT 1');
      if (rows.isNotEmpty) return true;
    }
    final preferences = await db.rawQuery('''
      SELECT 1 FROM preferences
      WHERE language != 'system' OR theme != 'system' LIMIT 1
    ''');
    final reminders = await db.rawQuery('''
      SELECT 1 FROM reminder_settings
      WHERE enabled = 1 OR minute IS NOT NULL LIMIT 1
    ''');
    if (preferences.isNotEmpty || reminders.isNotEmpty) return true;
    return !(await _matchesStarterRows(
          db,
          'activity_groups',
          ActivitySchema.starterGroupRows,
        ) &&
        await _matchesStarterRows(
          db,
          'activities',
          ActivitySchema.starterActivityRows,
        ) &&
        await _matchesStarterRows(
          db,
          'diary_scales',
          DiaryScaleSchema.starterRows,
          orderBy: 'position, id',
        ));
  }

  Future<bool> _matchesStarterRows(
    DatabaseExecutor db,
    String table,
    List<Map<String, Object?>> starter, {
    String orderBy = 'id',
  }) async {
    final rows = await db.query(
      table,
      orderBy: orderBy,
      limit: starter.length + 1,
    );
    if (rows.length != starter.length) return false;
    for (var i = 0; i < rows.length; i++) {
      if (!mapEquals(rows[i], starter[i])) return false;
    }
    return true;
  }

  Future<void> _checkMobileRestore(
    DatabaseExecutor db,
    MobileBackup backup,
  ) async {
    final markers = await db.query('entry_tombstones');
    final deletedLegacy = await db.rawQuery('''
      SELECT p.* FROM legacy_provenance p
      JOIN entry_tombstones t ON t.id = p.local_id
      WHERE p.entity_table = 'entries'
    ''');
    final ratingsByEntry = <int, Map<String, int>>{};
    for (final rating in backup.tables['entry_ratings']!) {
      (ratingsByEntry[rating['entry_id'] as int] ??= {})[rating['scale_id']
              as String] =
          rating['value'] as int;
    }
    Future<void> checkEntry(Map<String, Object?> incoming, int oldId) async {
      final current = await db.query(
        'entries',
        where: 'id = ?',
        whereArgs: [oldId],
      );
      final sameDeleted =
          current.length == 1 &&
          current.single['deleted_at'] != null &&
          incoming['deleted_at'] != null &&
          MobileBackup.tableColumns['entries']!
              .where((column) => column != 'id' && column != 'stable_id')
              .every((column) => current.single[column] == incoming[column]);
      if (!sameDeleted ||
          !mapEquals(
            (await _readRatings(db, 'id = ?', [oldId]))[oldId] ?? const {},
            ratingsByEntry[incoming['id']] ?? const {},
          )) {
        throw const MobileBackupException('deleted');
      }
    }

    for (final incoming in backup.tables['entries']!) {
      for (final marker in markers) {
        if (marker['stable_id'] == incoming['stable_id']) {
          await checkEntry(incoming, marker['id'] as int);
        }
      }
    }
    for (final old in deletedLegacy) {
      for (final incoming in backup.tables['legacy_provenance']!) {
        if (incoming['source_id'] == old['source_id'] &&
            incoming['owner_id'] == old['owner_id'] &&
            incoming['entity_table'] == old['entity_table'] &&
            incoming['entity_key'] == old['entity_key']) {
          for (final entry in backup.tables['entries']!) {
            if (entry['id'] == incoming['local_id']) {
              await checkEntry(entry, old['local_id'] as int);
            }
          }
        }
      }
    }
  }

  Future<MobileRestorePreview> previewMobileRestore(MobileBackup backup) {
    final bytes = backup.encode();
    try {
      backup = MobileBackup.parse(bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
    return _database.transaction((txn) async {
      await _checkMobileRestore(txn, backup);
      return MobileRestorePreview(hasUserData: await _hasMobileUserData(txn));
    });
  }

  Future<bool> restoreMobileBackup(
    MobileBackup backup, {
    MobileBackup? safetyCopy,
    required Future<Uint8List> Function(Uint8List, LegacyIdentity) sealArchive,
  }) async {
    final input = backup.encode();
    try {
      backup = MobileBackup.parse(input);
    } finally {
      input.fillRange(0, input.length, 0);
    }
    final sealed = <(LegacyIdentity, Uint8List)>[];
    for (final item in backup.archive) {
      final id = LegacyIdentity(
        item.sourceId,
        item.ownerId,
        item.table,
        item.key,
      );
      final plaintext = Uint8List.fromList(
        utf8.encode(jsonEncode(item.document)),
      );
      try {
        final ciphertext = await sealArchive(plaintext, id);
        sealed.add((
          id,
          identical(ciphertext, plaintext)
              ? Uint8List.fromList(ciphertext)
              : ciphertext,
        ));
      } finally {
        plaintext.fillRange(0, plaintext.length, 0);
      }
    }
    await _database.transaction((txn) async {
      if (safetyCopy != null || await _hasMobileUserData(txn)) {
        final candidate = safetyCopy?.encode();
        try {
          if (candidate == null ||
              _safetyDigest == null ||
              sha256.convert(candidate) != _safetyDigest ||
              sha256.convert(
                    utf8.encode(jsonEncode(await _readMobileTables(txn))),
                  ) !=
                  _safetyTables) {
            throw const MobileBackupException('changed');
          }
          final identities = await txn.rawQuery('''
            SELECT source_id, owner_id, entity_table, entity_key FROM legacy_archive
            ORDER BY source_id, owner_id, entity_table, entity_key
          ''');
          if (identities.length != _safetyArchive!.length) {
            throw const MobileBackupException('changed');
          }
          for (var i = 0; i < identities.length; i++) {
            final row = identities[i];
            final (id, ciphertext) = _safetyArchive![i];
            if (row['source_id'] != id.sourceId ||
                row['owner_id'] != id.ownerId ||
                row['entity_table'] != id.table ||
                row['entity_key'] != id.key ||
                !listEquals(await _readLegacyCiphertext(txn, id), ciphertext)) {
              throw const MobileBackupException('changed');
            }
          }
        } finally {
          candidate?.fillRange(0, candidate.length, 0);
        }
      }
      await _checkMobileRestore(txn, backup);
      final preserved = await txn.rawQuery('''
        SELECT p.* FROM legacy_provenance p
        JOIN entry_tombstones t ON t.id = p.local_id
        WHERE p.entity_table = 'entries'
      ''');
      final oldMarkers = await txn.query('entry_tombstones');
      for (final table in const [
        'insight_conditions',
        'insight_helped_events',
        'insight_card_dismissals',
        'insight_rotation',
        'entry_ratings',
        'hidden_series',
        'diary_scales',
        'entry_activities',
        'activities',
        'activity_groups',
        'entries',
        'entry_tombstones',
        'insights',
        'state_periods',
        'preferences',
        'reminder_settings',
        'legacy_archive',
        'legacy_provenance',
        'dismissals',
      ]) {
        await txn.delete(table);
      }
      for (final table in const [
        'entries',
        'entry_tombstones',
        'insights',
        'state_periods',
        'activity_groups',
        'activities',
        'entry_activities',
        'diary_scales',
        'entry_ratings',
        'hidden_series',
        'dismissals',
        'insight_conditions',
        'insight_helped_events',
        'insight_card_dismissals',
        'insight_rotation',
      ]) {
        for (final row in backup.tables[table]!) {
          await txn.insert(
            table,
            row,
            conflictAlgorithm: ConflictAlgorithm.abort,
          );
        }
      }
      final reserved = <int>{
        ...backup.tables['entries']!.map((row) => row['id'] as int),
        ...backup.tables['entry_tombstones']!.map((row) => row['id'] as int),
      };
      var nextId = reserved.fold<int>(0, (max, id) => id > max ? id : max);
      final remapped = <int, int>{};
      for (final marker in oldMarkers) {
        final matching = backup.tables['entry_tombstones']!.where(
          (row) => row['stable_id'] == marker['stable_id'],
        );
        var id = marker['id'] as int;
        if (matching.isNotEmpty) {
          id = matching.single['id'] as int;
        } else {
          if (reserved.contains(id)) {
            if (nextId == 9223372036854775807) {
              throw const MobileBackupException('id_exhausted');
            }
            id = ++nextId;
          }
          reserved.add(id);
          await txn.insert('entry_tombstones', {
            'id': id,
            'stable_id': marker['stable_id'],
          });
        }
        remapped[marker['id'] as int] = id;
      }
      final preferences = backup.tables['preferences']!.single;
      await txn.insert('preferences', preferences);
      for (final row in backup.tables['reminder_settings']!) {
        await txn.insert('reminder_settings', {...row, 'enabled': 0});
      }
      for (final row in backup.tables['legacy_provenance']!) {
        await txn.insert('legacy_provenance', row);
      }
      for (final row in preserved) {
        final exists = backup.tables['legacy_provenance']!.any(
          (incoming) =>
              incoming['source_id'] == row['source_id'] &&
              incoming['owner_id'] == row['owner_id'] &&
              incoming['entity_table'] == row['entity_table'] &&
              incoming['entity_key'] == row['entity_key'],
        );
        if (!exists) {
          await txn.insert('legacy_provenance', {
            'source_id': row['source_id'],
            'owner_id': row['owner_id'],
            'entity_table': row['entity_table'],
            'entity_key': row['entity_key'],
            'local_id': remapped[row['local_id']]!,
            'related_entry_key': null,
            'group_key': null,
          });
        }
      }
      for (final (id, ciphertext) in sealed) {
        await txn.insert('legacy_archive', {
          ..._legacyIdentityValues(id),
          'ciphertext': ciphertext,
        });
      }
    });
    if (_nativeReminders) {
      try {
        await reminderChannel.invokeMethod<Object?>('reconcile');
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  Future<List<LegacyImportStatus>> importLegacyBatch(
    List<LegacyImportRow> rows,
  ) async {
    try {
      return await _database.transaction((txn) async {
        final statuses = await _previewLegacy(txn, rows);
        if (statuses.any((s) => s.disposition == LegacyDisposition.deleted)) {
          throw const LegacyImportException('deleted');
        }
        if (statuses.any((s) => s.disposition == LegacyDisposition.conflict)) {
          throw const LegacyImportException('conflict');
        }
        final result = <LegacyImportStatus>[];
        for (var i = 0; i < rows.length; i++) {
          final row = rows[i];
          if (statuses[i].disposition == LegacyDisposition.unchanged) {
            result.add(statuses[i]);
            continue;
          }
          if (row.ciphertext == null ||
              row.ciphertext!.isEmpty ||
              (row.identity.table == 'entries') != (row.entry != null) ||
              (row.createdAt != null && !row.createdAt!.isUtc) ||
              (row.historicalCreatedAt != null &&
                  utf8.encode(row.historicalCreatedAt!).length > 256 * 1024)) {
            throw const LegacyImportException('row');
          }
          int? localId;
          if (row.entry != null) {
            final maximum = Sqflite.firstIntValue(
              await txn.rawQuery('''
              SELECT MAX(id) FROM (
                SELECT id FROM entries UNION ALL SELECT id FROM entry_tombstones
              )
            '''),
            );
            if (maximum == 9223372036854775807) {
              throw const LegacyImportException('id_exhausted');
            }
            localId = maximum == null || maximum < 0 ? 1 : maximum + 1;
            final entry = row.entry!;
            if (!entry.ratings.keys.every(builtinDiaryScaleIds.contains)) {
              throw const LegacyImportException('row');
            }
            for (final starter in DiaryScaleSchema.starterRows) {
              if (entry.ratings.containsKey(starter['id'])) {
                await txn.insert(
                  'diary_scales',
                  starter,
                  conflictAlgorithm: ConflictAlgorithm.ignore,
                );
              }
            }
            await txn.insert('entries', {
              'id': localId,
              ..._values(entry),
              'created_at': row.createdAt?.microsecondsSinceEpoch,
              'historical_created_at': row.historicalCreatedAt,
            });
            await _insertRatings(txn, localId, entry.ratings);
          }
          final identity = _legacyIdentityValues(row.identity);
          await txn.insert('legacy_provenance', {
            ...identity,
            'local_id': localId,
            'related_entry_key': row.relatedEntryKey,
            'group_key': row.groupKey,
          });
          await txn.insert('legacy_archive', {
            ...identity,
            'ciphertext': row.ciphertext,
          });
          result.add(
            LegacyImportStatus(
              row.identity,
              LegacyDisposition.newItem,
              localId,
            ),
          );
        }
        return result;
      });
    } on LegacyImportException {
      rethrow;
    } catch (_) {
      throw const LegacyImportException('storage');
    }
  }

  static Future<EntryRepository> open({
    String? databasePath,
    DateTime Function()? now,
    String? legacyPreferencesPath,
    Future<Object?> Function()? readLegacyReminders,
  }) async {
    const schema = '''
          CREATE TABLE entries (
            id INTEGER PRIMARY KEY,
            date TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            mood INTEGER NOT NULL,
            energy INTEGER NOT NULL,
            anxiety INTEGER NOT NULL,
            focus INTEGER,
            aggression INTEGER,
            sleep_minutes INTEGER,
            note TEXT
          )
        ''';
    const tombstoneSchema =
        'CREATE TABLE entry_tombstones (id INTEGER PRIMARY KEY)';
    const legacyPeriodSchema = '''
          CREATE TABLE state_periods (
            id INTEGER PRIMARY KEY,
            start_date TEXT NOT NULL,
            end_date TEXT NOT NULL,
            state_label TEXT NOT NULL,
            CHECK (start_date <= end_date)
          )
        ''';
    const periodSchema = '''
          CREATE TABLE state_periods (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            start_date TEXT NOT NULL,
            end_date TEXT,
            state_label TEXT NOT NULL,
            CHECK (end_date IS NULL OR start_date <= end_date)
          )
        ''';
    const periodIndex =
        'CREATE UNIQUE INDEX state_periods_one_open ON state_periods ((1)) WHERE end_date IS NULL';
    final upgradedSchema = schema.trim().replaceFirst(
      RegExp(r'\)$'),
      ', deleted_at INTEGER)',
    );
    final currentEntrySchema = upgradedSchema.replaceFirst(
      RegExp(r'\)$'),
      ', state_label TEXT)',
    );
    final v9EntrySchema = currentEntrySchema
        .replaceFirst('created_at INTEGER NOT NULL', 'created_at INTEGER')
        .replaceFirst('energy INTEGER NOT NULL', 'energy INTEGER')
        .replaceFirst('anxiety INTEGER NOT NULL', 'anxiety INTEGER')
        .replaceFirst(RegExp(r'\)$'), ', historical_created_at TEXT)');
    final v10EntrySchema = v9EntrySchema.replaceFirst(
      RegExp(r'\)$'),
      ', stable_id TEXT)',
    );
    const minuteColumn =
        'event_minute_of_day INTEGER CHECK (event_minute_of_day IS NULL OR (typeof(event_minute_of_day) = \'integer\' AND event_minute_of_day BETWEEN 0 AND 1439))';
    const periodColumn =
        "historical_event_period TEXT CHECK (historical_event_period IS NULL OR historical_event_period IN ('morning', 'day', 'evening'))";
    final v11EntrySchema = v10EntrySchema.replaceFirst(
      RegExp(r'\)$'),
      ', $minuteColumn, $periodColumn)',
    );
    final normalizedEntrySchema = v11EntrySchema.replaceFirst(
      RegExp(r' *mood INTEGER NOT NULL,[\s\S]*?aggression INTEGER,\n'),
      '',
    );
    const entryColumns =
        'id, date, created_at, sleep_minutes, note, deleted_at, '
        'state_label, historical_created_at, stable_id, event_minute_of_day, '
        'historical_event_period';
    Future<void> addEventTime(DatabaseExecutor db) async {
      await db.execute('ALTER TABLE entries ADD COLUMN $minuteColumn');
      await db.execute('ALTER TABLE entries ADD COLUMN $periodColumn');
    }

    const uuid =
        "lower(hex(randomblob(4))) || '-' || lower(hex(randomblob(2))) || '-4' || substr(lower(hex(randomblob(2))), 2) || '-' || substr('89ab', (random() & 3) + 1, 1) || substr(lower(hex(randomblob(2))), 2) || '-' || lower(hex(randomblob(6)))";
    Future<void> installStableIdentityObjects(DatabaseExecutor db) async {
      await db.execute(
        'CREATE UNIQUE INDEX entries_stable_id ON entries(stable_id)',
      );
      await db.execute(
        'CREATE UNIQUE INDEX entry_tombstones_stable_id ON entry_tombstones(stable_id)',
      );
      await db.execute('''
        CREATE TRIGGER entries_stable_id_insert AFTER INSERT ON entries
        WHEN NEW.stable_id IS NULL BEGIN
          UPDATE entries SET stable_id = $uuid WHERE id = NEW.id;
        END
      ''');
      await db.execute('''
        CREATE TRIGGER entry_tombstones_stable_id_insert AFTER INSERT ON entry_tombstones
        WHEN NEW.stable_id IS NULL BEGIN
          UPDATE entry_tombstones SET stable_id = COALESCE(
            (SELECT stable_id FROM entries WHERE id = NEW.id), $uuid) WHERE id = NEW.id;
        END
      ''');
    }

    Future<void> addStableIdentities(DatabaseExecutor db) async {
      await db.execute('ALTER TABLE entries ADD COLUMN stable_id TEXT');
      await db.execute(
        'ALTER TABLE entry_tombstones ADD COLUMN stable_id TEXT',
      );
      await db.execute('UPDATE entries SET stable_id = $uuid');
      await db.execute('''
        UPDATE entry_tombstones SET stable_id = COALESCE(
          (SELECT stable_id FROM entries WHERE entries.id = entry_tombstones.id), $uuid)
      ''');
      await installStableIdentityObjects(db);
    }

    Future<void> createLegacyTables(DatabaseExecutor db) async {
      await db.execute('''
        CREATE TABLE legacy_provenance (
          source_id TEXT NOT NULL, owner_id INTEGER NOT NULL,
          entity_table TEXT NOT NULL, entity_key TEXT NOT NULL,
          local_id INTEGER, related_entry_key TEXT, group_key TEXT,
          PRIMARY KEY (source_id, owner_id, entity_table, entity_key)
        )
      ''');
      await db.execute('''
        CREATE TABLE legacy_archive (
          source_id TEXT NOT NULL, owner_id INTEGER NOT NULL,
          entity_table TEXT NOT NULL, entity_key TEXT NOT NULL,
          ciphertext BLOB NOT NULL,
          PRIMARY KEY (source_id, owner_id, entity_table, entity_key)
        )
      ''');
    }

    Future<void> upgradeEntries(DatabaseExecutor db) async {
      final indexes = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'index' AND tbl_name = 'entries' AND sql IS NOT NULL",
      );
      await db.execute('ALTER TABLE entries RENAME TO entries_v8');
      await db.execute(v9EntrySchema);
      await db.execute('''
        INSERT INTO entries (id, date, created_at, mood, energy, anxiety,
          focus, aggression, sleep_minutes, note, deleted_at, state_label)
        SELECT id, date, created_at, mood, energy, anxiety,
          focus, aggression, sleep_minutes, note, deleted_at, state_label
        FROM entries_v8
      ''');
      await db.execute('DROP TABLE entries_v8');
      for (final index in indexes) {
        await db.execute(index['sql'] as String);
      }
      await createLegacyTables(db);
    }

    final previousInsightSchema = InsightSchema.legacyInsightsTable;
    final v15InsightSchema = InsightSchema.v15InsightsTable;
    Future<void> validate(DatabaseExecutor db, String expected) async {
      final tables = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entries'",
      );
      if (tables.length != 1 || tables.single['sql'] != expected) {
        throw StateError('Incompatible entries schema');
      }
    }

    final currentTombstoneSchema = tombstoneSchema.replaceFirst(
      RegExp(r'\)$'),
      ', stable_id TEXT)',
    );
    Future<void> validateSql(
      DatabaseExecutor db,
      String type,
      String name,
      String expected,
    ) async {
      final rows = await db.rawQuery(
        'SELECT sql FROM sqlite_master WHERE type = ? AND name = ?',
        [type, name],
      );
      if (rows.length != 1 ||
          (rows.single['sql'] as String?)?.trim() != expected.trim()) {
        throw StateError('Incompatible $name schema');
      }
    }

    Future<void> installInsightSchema(DatabaseExecutor db) async {
      for (final object in InsightSchema.schemaObjects) {
        final existing = await db.rawQuery(
          "SELECT 1 FROM sqlite_master WHERE type = ? AND name = ? LIMIT 1",
          [object.type, object.name],
        );
        if (existing.isEmpty) await db.execute(object.sql);
      }
    }

    Future<String?> tableSql(DatabaseExecutor db, String name) async {
      final rows = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
        [name],
      );
      return rows.length == 1 ? (rows.single['sql'] as String?)?.trim() : null;
    }

    Future<void> upgradeInsightsV16(DatabaseExecutor db) async {
      // Повтор после сбоя и синтетические фикстуры: схема уже v16.
      if (await tableSql(db, 'insights') ==
          InsightSchema.insightsTable.trim()) {
        await installInsightSchema(db);
        return;
      }
      await validateSql(db, 'table', 'insights', v15InsightSchema);
      await db.execute('ALTER TABLE insights RENAME TO insights_v15');
      await db.execute(InsightSchema.insightsTable);
      await db.execute('''
        INSERT INTO insights (id, context, category, advice, identity, entry_id,
          created_at, updated_at, deleted_at, state_label, period_label, text)
        SELECT id, context, category, advice, identity, entry_id,
          created_at, updated_at, deleted_at, state_label, period_label, NULL
        FROM insights_v15
      ''');
      await db.execute('DROP TABLE insights_v15');
      await installInsightSchema(db);
    }

    Future<void> validateCurrentSchema(
      DatabaseExecutor db, {
      bool beforeRatings = false,
      bool requireDismissals = true,
      bool insightsV15 = false,
    }) async {
      await validate(
        db,
        beforeRatings ? v11EntrySchema : normalizedEntrySchema,
      );
      final tables = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entry_tombstones'",
      );
      if (tables.length != 1 ||
          tables.single['sql'] != currentTombstoneSchema) {
        throw StateError('Incompatible tombstone schema');
      }
      final insightSql = await tableSql(db, 'insights');
      final expectedInsightSql = insightsV15
          ? v15InsightSchema.trim()
          : InsightSchema.insightsTable.trim();
      if (insightSql != expectedInsightSql &&
          !(insightsV15 &&
              insightSql == InsightSchema.insightsTable.trim())) {
        throw StateError('Incompatible insights schema');
      }
      if (insightSql == InsightSchema.insightsTable.trim()) {
        for (final (name, sql) in [
          ('insight_conditions', InsightSchema.conditionsTable),
          ('insight_helped_events', InsightSchema.helpedEventsTable),
          ('insight_card_dismissals', InsightSchema.cardDismissalsTable),
          ('insight_rotation', InsightSchema.rotationTable),
        ]) {
          await validateSql(db, 'table', name, sql);
        }
        for (final (name, sql) in [
          ('insight_conditions_scale_id', InsightSchema.conditionsScaleIndex),
          ('insight_helped_events_insight_id', InsightSchema.helpedEventsIndex),
          ('insight_card_dismissals_day', InsightSchema.cardDismissalsIndex),
          ('insight_rotation_insight_id', InsightSchema.rotationIndex),
        ]) {
          await validateSql(db, 'index', name, sql);
        }
      }
      final periods = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'state_periods'",
      );
      if (periods.length != 1 || periods.single['sql'] != periodSchema.trim()) {
        throw StateError('Incompatible periods schema');
      }
      final indexes = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'index' AND name = 'state_periods_one_open'",
      );
      if (indexes.length != 1 || indexes.single['sql'] != periodIndex) {
        throw StateError('Incompatible periods index');
      }
      if (requireDismissals) {
        final dismissals = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'dismissals'",
        );
        if (dismissals.length != 1 ||
            dismissals.single['sql'] != EntrySchema.dismissalsTable) {
          throw StateError('Incompatible dismissals schema');
        }
      }
    }

    final databaseDirectory = databasePath == null
        ? await getDatabasesPath()
        : null;
    Future<void> migrateSettings(DatabaseExecutor db) async {
      final preferences = databasePath != null && legacyPreferencesPath == null
          ? const AppPreferences()
          : await SqlitePreferencesStore.readLegacy(
              legacyPreferencesPath ??
                  path.join(databaseDirectory!, 'app_preferences.db'),
            );
      final Object? raw;
      if (readLegacyReminders != null) {
        raw = await readLegacyReminders();
      } else if (databasePath == null &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        raw = await reminderChannel.invokeMethod<Object?>(
          'readLegacyConfiguration',
        );
      } else {
        raw = List.generate(
          4,
          (slot) => {'slot': slot, 'minute': null, 'enabled': false},
        );
      }
      if (raw is! List || raw.length != 4) {
        throw const FormatException('Invalid legacy reminder configuration');
      }
      final slots = <int, Map>{};
      for (final item in raw) {
        if (item is! Map ||
            item['slot'] is! int ||
            item['slot'] < 0 ||
            item['slot'] > 3 ||
            item['enabled'] is! bool ||
            (item['minute'] != null &&
                (item['minute'] is! int ||
                    item['minute'] < 0 ||
                    item['minute'] >= 1440)) ||
            (item['enabled'] == true && item['minute'] == null) ||
            slots.containsKey(item['slot'])) {
          throw const FormatException('Invalid legacy reminder slot');
        }
        slots[item['slot'] as int] = item;
      }
      await db.execute('''
          CREATE TABLE preferences (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            language TEXT NOT NULL CHECK (language IN ('system', 'russian', 'english')),
            theme TEXT NOT NULL CHECK (theme IN ('system', 'light', 'dark'))
          )
        ''');
      await db.insert('preferences', {
        'id': 1,
        'language': preferences.language.name,
        'theme': preferences.theme.name,
      });
      await db.execute(
        'CREATE TABLE reminder_settings (slot INTEGER PRIMARY KEY NOT NULL, minute INTEGER NULL, enabled INTEGER NOT NULL)',
      );
      for (var slot = 0; slot < 4; slot++) {
        final item = slots[slot]!;
        await db.insert('reminder_settings', {
          'slot': slot,
          'minute': item['minute'],
          'enabled': item['enabled'] == true ? 1 : 0,
        });
      }
    }

    Future<void> installActivitySchema(DatabaseExecutor db) async {
      for (final statement in ActivitySchema.statements) {
        await db.execute(statement);
      }
      await ActivitySchema.seedStarterCatalog(db);
    }

    Future<void> installRatingTables(
      DatabaseExecutor db, {
      required String hiddenSeriesInsertTrigger,
    }) async {
      for (final statement in DiaryScaleSchema.tableStatements) {
        await db.execute(statement);
      }
      await db.execute(hiddenSeriesInsertTrigger);
      for (final row in DiaryScaleSchema.starterRows) {
        await db.insert('diary_scales', row);
      }
    }

    Future<void> installSummaryScale(DatabaseExecutor db) async {
      final scales = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'diary_scales'",
      );
      if (scales.length != 1 ||
          scales.single['sql'] !=
              DiaryScaleSchema.previousDiaryScalesTable.trim()) {
        throw StateError('Incompatible diary scales schema');
      }
      // CHECK-ограничения v13 отвергают строку «overall»: пересобираем каталог.
      await db.execute('''
        CREATE TEMP TABLE saved_entry_ratings AS
        SELECT entry_id, scale_id, value FROM entry_ratings
      ''');
      await db.execute('DROP TABLE entry_ratings');
      // RENAME переписывает тела триггеров; триггер пересоздаётся из схемы.
      await db.execute('DROP TRIGGER IF EXISTS hidden_series_insert');
      await db.execute('ALTER TABLE diary_scales RENAME TO diary_scales_v13');
      await db.execute(DiaryScaleSchema.diaryScalesTable);
      await db.execute('''
        INSERT INTO diary_scales (id, name, is_required, color, marker,
          contribution, is_enabled, position)
        SELECT id, name, is_required, color, marker, contribution,
          is_enabled, position
        FROM diary_scales_v13
      ''');
      // Строка отсутствует по построению (v13 не хранит overall); обычный
      // INSERT не глотает RAISE(ABORT) тестовых триггеров отката.
      await db.insert('diary_scales', DiaryScaleSchema.summaryRow);
      await db.execute('DROP TABLE diary_scales_v13');
      await db.execute(DiaryScaleSchema.entryRatingsTable);
      await db.execute(DiaryScaleSchema.entryRatingsIndex);
      await db.execute(DiaryScaleSchema.previousHiddenSeriesInsertTrigger);
      await db.execute('''
        INSERT INTO entry_ratings (entry_id, scale_id, value)
        SELECT entry_id, scale_id, value FROM saved_entry_ratings
      ''');
      await db.execute('DROP TABLE saved_entry_ratings');
    }

    Future<void> normalizeRatings(DatabaseExecutor db) async {
      await validateCurrentSchema(
        db,
        beforeRatings: true,
        requireDismissals: false,
        insightsV15: true,
      );
      // Android's platform SQLite may predate ALTER TABLE DROP COLUMN.
      // Keep FKs on and stage the child rows so none cascade on parent rebuild.
      final entryObjects = await db.rawQuery('''
        SELECT sql FROM sqlite_master
        WHERE type IN ('index', 'trigger') AND tbl_name = 'entries'
          AND sql IS NOT NULL
      ''');
      await db.execute('''
        CREATE TEMP TABLE saved_entry_activities AS
        SELECT entry_id, activity_id FROM entry_activities
      ''');
      await db.execute('DROP TABLE entry_activities');
      // SQLite 3.25+ renames references in triggers; detach this one first.
      final markerTrigger = await db.rawQuery('''
        SELECT sql FROM sqlite_master
        WHERE type = 'trigger' AND name = 'entry_tombstones_stable_id_insert'
      ''');
      if (markerTrigger.isNotEmpty) {
        await db.execute('DROP TRIGGER entry_tombstones_stable_id_insert');
      }
      await db.execute('ALTER TABLE entries RENAME TO entries_fixed_ratings');
      await db.execute(normalizedEntrySchema);
      await db.execute('''
        INSERT INTO entries ($entryColumns)
        SELECT $entryColumns FROM entries_fixed_ratings
      ''');
      await installRatingTables(
        db,
        hiddenSeriesInsertTrigger:
            DiaryScaleSchema.previousHiddenSeriesInsertTrigger,
      );
      for (final id in builtinDiaryScaleIds) {
        await db.rawInsert(
          '''
          INSERT INTO entry_ratings (entry_id, scale_id, value)
          SELECT id, ?, $id FROM entries_fixed_ratings WHERE $id IS NOT NULL
        ''',
          [id],
        );
      }
      await db.execute('DROP TABLE entries_fixed_ratings');
      for (final row in [...entryObjects, ...markerTrigger]) {
        await db.execute(row['sql'] as String);
      }
      // Rebuild only the link table; keep activity IDs and sequences.
      for (final statement in ActivitySchema.statements) {
        if (statement.contains('CREATE TABLE entry_activities') ||
            statement.startsWith('CREATE INDEX entry_activities_')) {
          await db.execute(statement);
        }
      }
      await db.execute('''
        INSERT INTO entry_activities (entry_id, activity_id)
        SELECT entry_id, activity_id FROM saved_entry_activities
      ''');
      await db.execute('DROP TABLE saved_entry_activities');
    }

    final databaseFilePath =
        databasePath ?? path.join(databaseDirectory!, 'entries.db');
    final legacyDismissalPath = path.join(
      path.dirname(databaseFilePath),
      'insight_dismissals.db',
    );
    Future<List<String>?> readLegacyDismissals() async {
      // Синтетические базы в тестах не должны читать или удалять
      // пользовательский файл скрытий из общего каталога.
      if (databasePath != null &&
          path.basename(databaseFilePath) != 'entries.db') {
        return null;
      }
      if (!await databaseFactory.databaseExists(legacyDismissalPath)) {
        return null;
      }
      Database? legacy;
      try {
        legacy = await openDatabase(
          legacyDismissalPath,
          readOnly: true,
          singleInstance: false,
        );
        final schema = await legacy.rawQuery(
          "SELECT sql FROM sqlite_master "
          "WHERE type = 'table' AND name = 'dismissals'",
        );
        if (schema.length != 1 ||
            schema.single['sql'] != EntrySchema.dismissalsTable) {
          return null;
        }
        final rows = await legacy.query('dismissals', columns: ['day']);
        final days = <String>[];
        for (final row in rows) {
          final day = EntrySchema.normalizeDay(row['day'] as String);
          if (day == null) return null;
          days.add(day);
        }
        return days;
      } catch (_) {
        return null;
      } finally {
        await legacy?.close();
      }
    }

    Future<void> installDismissals(
      DatabaseExecutor db,
      List<String>? days,
    ) async {
      await db.execute(EntrySchema.dismissalsTableIfNotExists);
      for (final day in days ?? const <String>[]) {
        await db.insert('dismissals', {
          'day': day,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }

    final legacyDismissals = await readLegacyDismissals();
    var schemaValidated = false;
    final db = await openDatabase(
      databaseFilePath,
      version: EntrySchema.version,
      singleInstance: false,
      // sqflite invokes this before the schema transaction. SQLite ignores
      // changes to foreign_keys while a transaction is in progress.
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        final existingTables = await db.rawQuery('''
          SELECT name FROM sqlite_master
          WHERE type = 'table' AND name NOT LIKE 'sqlite_%'
            AND name != 'android_metadata'
        ''');
        if (existingTables.isNotEmpty) {
          throw StateError('Cannot initialize a non-empty database');
        }
        await db.execute(normalizedEntrySchema);
        await db.execute(currentTombstoneSchema);
        await db.execute(InsightSchema.insightsTable);
        await db.execute(periodSchema);
        await db.execute(periodIndex);
        await migrateSettings(db);
        await createLegacyTables(db);
        await installStableIdentityObjects(db);
        await installActivitySchema(db);
        await installRatingTables(
          db,
          hiddenSeriesInsertTrigger: DiaryScaleSchema.hiddenSeriesInsertTrigger,
        );
        await installInsightSchema(db);
        await installDismissals(db, legacyDismissals);
        await validateCurrentSchema(db);
        schemaValidated = true;
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 11) {
          if (oldVersion < 9) {
            if (oldVersion == 1) {
              await validate(db, schema.trim());
              await db.execute(
                'ALTER TABLE entries ADD COLUMN deleted_at INTEGER',
              );
              await db.execute(tombstoneSchema);
            } else {
              await validate(
                db,
                oldVersion < 4 ? upgradedSchema : currentEntrySchema,
              );
              final tables = await db.rawQuery(
                "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entry_tombstones'",
              );
              if (tables.length != 1 ||
                  tables.single['sql'] != tombstoneSchema) {
                throw StateError('Incompatible tombstone schema');
              }
            }
            if (oldVersion < 3) {
              await db.execute(InsightSchema.baseInsightsTable);
            } else {
              final insights = await db.rawQuery(
                "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'insights'",
              );
              if (insights.length != 1 ||
                  insights.single['sql'] !=
                      (oldVersion < 4
                          ? InsightSchema.baseInsightsTable.trim()
                          : oldVersion < 7
                          ? previousInsightSchema
                          : v15InsightSchema)) {
                throw StateError('Incompatible insights schema');
              }
            }
            if (oldVersion < 4) {
              await db.execute(
                'ALTER TABLE entries ADD COLUMN state_label TEXT',
              );
              await db.execute(
                'ALTER TABLE insights ADD COLUMN state_label TEXT',
              );
            }
            if (oldVersion == 5) {
              final periods = await db.rawQuery(
                "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'state_periods'",
              );
              if (periods.length != 1 ||
                  periods.single['sql'] != legacyPeriodSchema.trim()) {
                throw StateError('Incompatible periods schema');
              }
              await db.execute(
                'ALTER TABLE state_periods RENAME TO state_periods_legacy',
              );
              await db.execute(periodSchema);
              await db.execute(
                'INSERT INTO state_periods SELECT * FROM state_periods_legacy',
              );
              await db.execute('DROP TABLE state_periods_legacy');
            } else if (oldVersion < 5) {
              await db.execute(periodSchema);
            } else {
              final periods = await db.rawQuery(
                "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'state_periods'",
              );
              final indexes = await db.rawQuery(
                "SELECT sql FROM sqlite_master WHERE type = 'index' AND name = 'state_periods_one_open'",
              );
              if (periods.length != 1 ||
                  periods.single['sql'] != periodSchema.trim() ||
                  indexes.length != 1 ||
                  indexes.single['sql'] != periodIndex) {
                throw StateError('Incompatible periods schema or index');
              }
            }
            if (oldVersion < 6) await db.execute(periodIndex);
            if (oldVersion < 7) {
              await db.execute(
                'ALTER TABLE insights ADD COLUMN period_label TEXT',
              );
            }
            if (oldVersion < 8) await migrateSettings(db);
            await upgradeEntries(db);
          } else if (oldVersion == 9) {
            await validate(db, v9EntrySchema);
            final tables = await db.rawQuery(
              "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entry_tombstones'",
            );
            if (tables.length != 1 || tables.single['sql'] != tombstoneSchema) {
              throw StateError('Incompatible tombstone schema');
            }
          }
          if (oldVersion < 10) {
            await addStableIdentities(db);
          } else {
            await validate(db, v10EntrySchema);
            final tables = await db.rawQuery(
              "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entry_tombstones'",
            );
            if (tables.length != 1 ||
                tables.single['sql'] != currentTombstoneSchema) {
              throw StateError('Incompatible tombstone schema');
            }
          }
          await addEventTime(db);
        }
        if (oldVersion < ActivitySchema.version) {
          await installActivitySchema(db);
        }
        if (oldVersion < 13) {
          await normalizeRatings(db);
        } else if (oldVersion < 14) {
          await installSummaryScale(db);
        }
        if (oldVersion < 15) {
          await installDismissals(db, legacyDismissals);
        }
        if (oldVersion < 16) {
          await upgradeInsightsV16(db);
        }
        if (oldVersion < 17) {
          await db.execute('DROP TRIGGER hidden_series_insert');
          await db.execute(DiaryScaleSchema.hiddenSeriesInsertTrigger);
        }
        // Validate before sqflite commits the upgrade and its user_version.
        await validateCurrentSchema(db);
        schemaValidated = true;
      },
      onDowngrade: (db, oldVersion, newVersion) async {
        throw StateError('Unsupported entries schema version: $oldVersion');
      },
      onOpen: (db) async {
        if (!schemaValidated) await validateCurrentSchema(db);
      },
    );
    if (databasePath == null &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      try {
        await reminderChannel.invokeMethod<Object?>('reconcile');
      } catch (_) {
        await db.close();
        rethrow;
      }
    }
    if (legacyDismissals != null) {
      try {
        await deleteDatabase(legacyDismissalPath);
      } catch (_) {
        // Старый файл остаётся как есть; повторного импорта при v15 нет.
      }
    }
    return EntryRepository._(
      db,
      now ?? DateTime.now,
      databasePath == null &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android,
    );
  }

  static String _calendarDate(DateTime date) => EntrySchema.formatDay(date);

  Map<String, Object?> _periodValues(
    DateTime start,
    DateTime? end,
    StateLabel label,
  ) {
    final startDate = _calendarDate(start);
    final endDate = end == null ? null : _calendarDate(end);
    if (endDate != null && startDate.compareTo(endDate) > 0) {
      throw ArgumentError('Period start must not be after end');
    }
    return {
      'start_date': startDate,
      'end_date': endDate,
      'state_label': label.name,
    };
  }

  StatePeriod _periodFromRow(Map<String, Object?> row) => StatePeriod(
    id: row['id'] as int,
    start: DateTime.parse(row['start_date'] as String),
    end: row['end_date'] == null
        ? null
        : DateTime.parse(row['end_date'] as String),
    label: StateLabel.values.byName(row['state_label'] as String),
  );

  Future<void> _checkPeriod(
    DatabaseExecutor db,
    String start,
    String? end, {
    int? excludeId,
  }) async {
    final rows = await db.rawQuery(
      '''
      SELECT id FROM state_periods
      WHERE (? IS NULL OR id != ?)
        AND (? IS NULL OR start_date <= ?)
        AND (end_date IS NULL OR end_date >= ?)
      LIMIT 1
    ''',
      [excludeId, excludeId, end, end, start],
    );
    if (rows.isNotEmpty) throw const PeriodConflict();
  }

  void _checkNotFuture(DateTime date) {
    if (_calendarDate(date).compareTo(_calendarDate(_now().toLocal())) > 0) {
      throw const PeriodConflict();
    }
  }

  Future<StatePeriod> _currentPeriod(DatabaseExecutor db, int id) async {
    final rows = await db.query(
      'state_periods',
      where: 'id = ? AND end_date IS NULL',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw const PeriodConflict();
    return _periodFromRow(rows.single);
  }

  @override
  Future<List<StatePeriod>> readPeriods() async {
    final rows = await _database.query(
      'state_periods',
      orderBy: 'start_date DESC, end_date DESC, id DESC',
    );
    return rows.map(_periodFromRow).toList();
  }

  @override
  Future<StatePeriod?> readCurrentPeriod() async {
    final rows = await _database.query(
      'state_periods',
      where: 'end_date IS NULL',
      limit: 1,
    );
    return rows.isEmpty ? null : _periodFromRow(rows.single);
  }

  @override
  Future<DateTime?> readSuggestedPeriodStart(
    StateLabel label,
    DateTime today,
  ) async {
    final end = DateTime(today.year, today.month, today.day);
    final rows = await _database.rawQuery(
      '''
      SELECT days.date,
        (SELECT state_label FROM entries
         WHERE entries.date = days.date AND deleted_at IS NULL
         ORDER BY created_at DESC, id DESC LIMIT 1) AS state_label
      FROM (
        SELECT ? AS date UNION ALL SELECT ? UNION ALL SELECT ?
        UNION ALL SELECT ? UNION ALL SELECT ? UNION ALL SELECT ?
        UNION ALL SELECT ?
      ) AS days, (
        SELECT MAX(boundary) AS date FROM (
          SELECT end_date AS boundary FROM state_periods
          WHERE end_date IS NOT NULL AND start_date <= ?
          UNION ALL
          SELECT start_date AS boundary FROM state_periods WHERE end_date IS NULL
        )
      ) AS floor
      WHERE floor.date IS NULL OR days.date > floor.date
      ORDER BY days.date DESC
    ''',
      [
        for (var i = 0; i < 7; i++)
          _calendarDate(DateTime(end.year, end.month, end.day - i)),
        _calendarDate(end),
      ],
    );
    var gaps = 0;
    var matches = 0;
    DateTime? earliest;
    for (final row in rows) {
      final state = row['state_label'] as String?;
      if (state == null) {
        if (++gaps == 2) break;
      } else if (state != label.name) {
        break;
      } else {
        gaps = 0;
        matches++;
        earliest = DateTime.parse(row['date'] as String);
      }
    }
    return matches >= 2 ? earliest : null;
  }

  @override
  Future<void> createPeriod(
    DateTime start,
    DateTime end,
    StateLabel label,
  ) async {
    final values = _periodValues(start, end, label);
    await _database.transaction((txn) async {
      await _checkPeriod(
        txn,
        values['start_date'] as String,
        values['end_date'] as String,
      );
      await txn.insert('state_periods', values);
    });
  }

  @override
  Future<void> updatePeriod(
    int id,
    DateTime start,
    DateTime end,
    StateLabel label,
  ) async {
    final values = _periodValues(start, end, label);
    await _database.transaction((txn) async {
      final rows = await txn.query(
        'state_periods',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Period $id is no longer present');
      if (rows.single['start_date'] != values['start_date'] ||
          rows.single['end_date'] != values['end_date']) {
        await _checkPeriod(
          txn,
          values['start_date'] as String,
          values['end_date'] as String,
          excludeId: id,
        );
      }
      await txn.update(
        'state_periods',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  @override
  Future<void> startPeriod(DateTime start, StateLabel label) async {
    _checkNotFuture(start);
    final values = _periodValues(start, null, label);
    await _database.transaction((txn) async {
      await _checkPeriod(txn, values['start_date'] as String, null);
      await txn.insert('state_periods', values);
    });
  }

  @override
  Future<void> switchPeriod(
    int currentId,
    DateTime start,
    StateLabel label,
  ) async {
    _checkNotFuture(start);
    await _database.transaction((txn) async {
      final current = await _currentPeriod(txn, currentId);
      final startDate = _calendarDate(start);
      final currentStart = _calendarDate(current.start);
      if (startDate.compareTo(currentStart) < 0) throw const PeriodConflict();
      if (startDate == currentStart) {
        await txn.update(
          'state_periods',
          {'state_label': label.name},
          where: 'id = ?',
          whereArgs: [currentId],
        );
        return;
      }
      await _checkPeriod(txn, startDate, null, excludeId: currentId);
      final previousDay = DateTime(start.year, start.month, start.day - 1);
      await txn.update(
        'state_periods',
        {'end_date': _calendarDate(previousDay)},
        where: 'id = ?',
        whereArgs: [currentId],
      );
      await txn.insert('state_periods', _periodValues(start, null, label));
    });
  }

  @override
  Future<void> finishPeriod(int currentId, DateTime end) async {
    _checkNotFuture(end);
    await _database.transaction((txn) async {
      final current = await _currentPeriod(txn, currentId);
      if (_calendarDate(end).compareTo(_calendarDate(current.start)) < 0) {
        throw const PeriodConflict();
      }
      await _checkPeriod(
        txn,
        _calendarDate(current.start),
        _calendarDate(end),
        excludeId: currentId,
      );
      await txn.update(
        'state_periods',
        {'end_date': _calendarDate(end)},
        where: 'id = ?',
        whereArgs: [currentId],
      );
    });
  }

  @override
  Future<void> restorePeriod(StatePeriod period) async {
    final values = _periodValues(period.start, period.end, period.label);
    await _database.transaction((txn) async {
      final existing = await txn.query(
        'state_periods',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [period.id],
        limit: 1,
      );
      if (existing.isNotEmpty) throw const PeriodConflict();
      await _checkPeriod(
        txn,
        values['start_date'] as String,
        values['end_date'] as String?,
      );
      await txn.insert('state_periods', {'id': period.id, ...values});
    });
  }

  @override
  Future<void> deletePeriod(int id) async {
    final changed = await _database.delete(
      'state_periods',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed != 1) throw StateError('Period $id is no longer present');
  }

  Map<String, Object?> _values(Entry entry) => {
    'date': _calendarDate(entry.date),
    'sleep_minutes': entry.sleepMinutes,
    'note': entry.note,
    'state_label': entry.stateLabel?.name,
    'event_minute_of_day': entry.eventMinuteOfDay,
    'historical_event_period': entry.historicalEventPeriod,
  };

  static const _activeEntryById = 'id = ? AND deleted_at IS NULL';
  static const _activeEntriesOrder = 'date DESC, created_at DESC, id DESC';

  Future<T> _writeEntry<T>(Future<T> Function(Transaction) write) =>
      _database.transaction((txn) async {
        try {
          return await write(txn);
        } catch (error, stack) {
          try {
            await txn.execute('ROLLBACK');
          } catch (_) {
            Error.throwWithStackTrace(error, stack);
          }
          throw EntryWriteRolledBack(error);
        }
      });

  void _addActivityLink(Batch batch, int entryId, int activityId) {
    // An unavailable activity produces NULL and fails the link's constraint.
    batch.rawInsert(
      '''
      INSERT INTO entry_activities (entry_id, activity_id)
      VALUES (?, (SELECT id FROM activities WHERE id = ? AND archived = 0))
    ''',
      [entryId, activityId],
    );
  }

  void _addRating(Batch batch, int entryId, String scaleId, int value) {
    batch.insert('entry_ratings', {
      'entry_id': entryId,
      'scale_id': scaleId,
      'value': value,
    });
  }

  Future<void> _insertRatings(
    Transaction txn,
    int entryId,
    Map<String, int> ratings,
  ) async {
    if (ratings.isEmpty) return;
    final batch = txn.batch();
    for (final rating in ratings.entries) {
      _addRating(batch, entryId, rating.key, rating.value);
    }
    await batch.commit(noResult: true);
  }

  Future<void> _validateRatings(
    Transaction txn,
    Map<String, int> ratings, {
    Map<String, int>? previous,
  }) async {
    final rows = await txn.query(
      'diary_scales',
      columns: ['id', 'is_enabled', 'is_required'],
    );
    final allowed = <String>{};
    for (final row in rows) {
      final id = row['id'] as String;
      // Производный ряд «Состояние» не принимает оценок.
      if (id == summaryScaleId) continue;
      if (row['is_enabled'] == 1) {
        allowed.add(id);
        if (previous == null &&
            row['is_required'] == 1 &&
            !ratings.containsKey(id)) {
          throw ArgumentError('A required scale is missing');
        }
      } else if (previous?.containsKey(id) == true) {
        allowed.add(id);
      }
    }
    if (!ratings.keys.every(allowed.contains)) {
      throw ArgumentError('A rating refers to an unavailable scale');
    }
  }

  @override
  Future<int> create(
    Entry entry, {
    DateTime? savedAt,
    Set<int> activityIds = const {},
  }) async {
    entry.validateForCreation();
    if (entry.ratings.containsKey(summaryScaleId)) {
      throw ArgumentError('The summary scale does not accept ratings');
    }
    final selected = activityIds.isEmpty ? const <int>{} : Set.of(activityIds);
    if (entry.ratings.isEmpty &&
        selected.isEmpty &&
        entry.sleepMinutes == null &&
        (entry.note?.trim().isEmpty ?? true) &&
        entry.stateLabel == null) {
      throw ArgumentError('An entry must have content');
    }
    return _writeEntry((txn) async {
      await _validateRatings(txn, entry.ratings);
      final maximum = Sqflite.firstIntValue(
        await txn.rawQuery('''
          SELECT MAX(id) FROM (
            SELECT id FROM entries UNION ALL SELECT id FROM entry_tombstones
          )
        '''),
      );
      if (maximum == 9223372036854775807) {
        throw StateError('Entry identifiers exhausted');
      }
      final id = await txn.insert('entries', {
        'id': maximum == null || maximum < 0 ? 1 : maximum + 1,
        ..._values(entry),
        'created_at': (savedAt ?? _now()).toUtc().microsecondsSinceEpoch,
      });
      if (selected.isNotEmpty || entry.ratings.isNotEmpty) {
        final batch = txn.batch();
        for (final rating in entry.ratings.entries) {
          _addRating(batch, id, rating.key, rating.value);
        }
        for (final activityId in selected) {
          _addActivityLink(batch, id, activityId);
        }
        await batch.commit(noResult: true);
      }
      return id;
    });
  }

  @override
  Future<SavedEntry> replaceActivities(int entryId, Set<int> activityIds) {
    final selected = activityIds.isEmpty ? const <int>{} : Set.of(activityIds);
    return _writeEntry((txn) async {
      final args = [entryId];
      final rows = await txn.query(
        'entries',
        where: _activeEntryById,
        whereArgs: args,
      );
      if (rows.isEmpty) throw StateError('Entry $entryId is no longer present');

      final existing = await txn.query(
        'entry_activities',
        columns: ['activity_id'],
        where: 'entry_id = ?',
        whereArgs: args,
      );
      final previous = {
        for (final link in existing) link['activity_id'] as int,
      };
      final batch = txn.batch();
      for (final activityId in previous) {
        if (!selected.contains(activityId)) {
          batch.delete(
            'entry_activities',
            where: 'entry_id = ? AND activity_id = ?',
            whereArgs: [entryId, activityId],
          );
        }
      }
      for (final activityId in selected) {
        if (!previous.contains(activityId)) {
          _addActivityLink(batch, entryId, activityId);
        }
      }
      if (batch.length != 0) await batch.commit(noResult: true);
      final activities = await _readEntryActivities(
        txn,
        _activeEntryById,
        args,
      );
      final ratings = await _readRatings(txn, _activeEntryById, args);
      return _entryFromRow(
        rows.single,
        ratings[entryId] ?? const {},
        activities[entryId] ?? const [],
      );
    });
  }

  /// Обновляет только видимые поля: идентификатор и created_at не меняются.
  @override
  Future<SavedEntry> update(SavedEntry saved, Entry entry) async {
    if (entry.ratings.containsKey(summaryScaleId)) {
      throw ArgumentError('The summary scale does not accept ratings');
    }
    if (entry.sleepMinutes != saved.entry.sleepMinutes &&
        entry.sleepMinutes != null &&
        entry.sleepMinutes! > 1440) {
      throw ArgumentError('Invalid edited entry');
    }
    final today = DateTime.now();
    if (entry.date != saved.entry.date &&
        entry.date.isAfter(DateTime(today.year, today.month, today.day))) {
      throw ArgumentError('Invalid edited date');
    }
    return _writeEntry((txn) async {
      final args = [saved.id];
      final previous =
          (await _readRatings(txn, _activeEntryById, args))[saved.id] ??
          const <String, int>{};
      await _validateRatings(txn, entry.ratings, previous: previous);
      final changed = await txn.update(
        'entries',
        _values(entry),
        where: _activeEntryById,
        whereArgs: args,
      );
      if (changed != 1) {
        throw StateError('Entry ${saved.id} is no longer present');
      }
      final batch = txn.batch();
      for (final id in previous.keys) {
        if (!entry.ratings.containsKey(id)) {
          batch.delete(
            'entry_ratings',
            where: 'entry_id = ? AND scale_id = ?',
            whereArgs: [saved.id, id],
          );
        }
      }
      for (final rating in entry.ratings.entries) {
        if (!previous.containsKey(rating.key)) {
          _addRating(batch, saved.id, rating.key, rating.value);
        } else if (previous[rating.key] != rating.value) {
          batch.update(
            'entry_ratings',
            {'value': rating.value},
            where: 'entry_id = ? AND scale_id = ?',
            whereArgs: [saved.id, rating.key],
          );
        }
      }
      if (batch.length != 0) await batch.commit(noResult: true);
      final activities = await _readEntryActivities(
        txn,
        _activeEntryById,
        args,
      );
      return SavedEntry(
        id: saved.id,
        createdAt: saved.createdAt,
        historicalCreatedAt: saved.historicalCreatedAt,
        entry: entry,
        activities: activities[saved.id] ?? const [],
      );
    });
  }

  @override
  Future<SavedEntry?> readById(int id) => _database.transaction((txn) async {
    final entries = await _readEntries(txn, _activeEntryById, [id]);
    return entries.isEmpty ? null : entries.single;
  });

  @override
  Future<SavedEntry?> readLatest() => _database.transaction((txn) async {
    final rows = await txn.query(
      'entries',
      columns: ['id'],
      where: 'deleted_at IS NULL',
      orderBy:
          'date DESC, event_minute_of_day DESC, created_at DESC, id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final entries = await _readEntries(txn, _activeEntryById, [
      rows.single['id'] as int,
    ]);
    return entries.isEmpty ? null : entries.single;
  });

  Future<List<SavedEntry>> readAll() => _database.transaction(
    (txn) => _readEntries(
      txn,
      'deleted_at IS NULL',
      const [],
      orderBy: _activeEntriesOrder,
    ),
  );

  /// Active entries of one civil local day, without inferring missing times.
  ///
  /// Exact event minutes sort first in ascending order; entries without an
  /// exact minute follow by ascending ID so approximate periods never order
  /// them. Callers still project and sort independently for presentation.
  @override
  Future<List<SavedEntry>> readDay(DateTime date) {
    final day = _calendarDate(date);
    return _database.transaction(
      (txn) => _readEntries(
        txn,
        'deleted_at IS NULL AND date = ?',
        [day],
        orderBy: 'event_minute_of_day IS NULL, event_minute_of_day, id',
      ),
    );
  }

  @override
  Future<List<SavedEntry>> readPage({DateTime? before}) {
    final beforeDate = before == null ? null : _calendarDate(before);
    final where =
        '''
      deleted_at IS NULL AND date IN (
        SELECT DISTINCT date FROM entries
        WHERE deleted_at IS NULL ${beforeDate == null ? '' : 'AND date < ?'}
        ORDER BY date DESC LIMIT 7
      )
    ''';
    return _database.transaction(
      (txn) =>
          _readEntries(txn, where, [?beforeDate], orderBy: _activeEntriesOrder),
    );
  }

  @override
  Future<HistorySummary> readSummary({
    required int days,
    required DateTime through,
  }) async {
    final window = SummaryWindow(days: days, through: through);
    final snapshot = await _database.transaction((txn) async {
      final scales = await SqliteDiaryScaleCatalog.readDefinitions(txn);
      final rows = await txn.rawQuery(
        '''
        SELECT e.id, e.date, e.sleep_minutes, r.scale_id, r.value
        FROM entries e LEFT JOIN entry_ratings r ON r.entry_id = e.id
        WHERE e.deleted_at IS NULL AND e.date >= ? AND e.date <= ?
      ''',
        [_calendarDate(window.start), _calendarDate(window.through)],
      );
      return (scales: scales, rows: rows);
    });
     final byEntry =
         <int, ({DateTime date, Map<String, int> ratings, int? sleepMinutes})>{};
     for (final row in snapshot.rows) {
       final scaleId = row['scale_id'] as String?;
       final reading = byEntry.putIfAbsent(
         row['id'] as int,
         () => (
           date: DateTime.parse('${row['date']}T00:00:00Z'),
           ratings: scaleId == null ? const <String, int>{} : <String, int>{},
           sleepMinutes: row['sleep_minutes'] as int?,
         ),
       );
       if (scaleId != null) reading.ratings[scaleId] = row['value'] as int;
     }
     final entries = byEntry.values;
     return HistorySummary.fromWindow(
       window: window,
       // Every active row is passed once so counts also include entries with
       // only a note; sleep rows stay separate and never add counts.
       entries: entries.map(
         (entry) => (date: entry.date, ratings: entry.ratings),
       ),
       scales: snapshot.scales,
       sleepEntries: entries.where((entry) => entry.sleepMinutes != null).map(
         (entry) => (date: entry.date, sleepMinutes: entry.sleepMinutes!),
       ),
     );
  }

  int get _utcNow => _now().toUtc().microsecondsSinceEpoch;

  @override
  Future<void> moveToTrash(int id) async {
    await _database.transaction((txn) async {
      final deletedAt = _utcNow;
      final changed = await txn.update(
        'entries',
        {'deleted_at': deletedAt},
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      if (changed != 1) throw StateError('Entry $id is not active');
      await txn.insert('entry_tombstones', {'id': id});
    });
  }

  @override
  Future<List<SavedEntry>> readTrash() {
    final cutoff = _utcNow - _retention.inMicroseconds;
    return _database.transaction(
      (txn) => _readEntries(txn, 'deleted_at IS NOT NULL AND deleted_at > ?', [
        cutoff,
      ], orderBy: 'deleted_at DESC, id DESC'),
    );
  }

  @override
  Future<void> restoreFromTrash(int id) async {
    await _database.transaction((txn) async {
      final cutoff = _utcNow - _retention.inMicroseconds;
      final changed = await txn.update(
        'entries',
        {'deleted_at': null},
        where: 'id = ? AND deleted_at IS NOT NULL AND deleted_at > ?',
        whereArgs: [id, cutoff],
      );
      if (changed != 1) throw StateError('Entry $id cannot be restored');
      final removed = await txn.delete(
        'entry_tombstones',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (removed != 1) throw StateError('Missing deletion marker for $id');
    });
  }

  @override
  Future<void> purgeExpiredTrash() async {
    await _database.transaction((txn) async {
      final cutoff = _utcNow - _retention.inMicroseconds;
      await txn.rawInsert(
        '''
        INSERT OR IGNORE INTO entry_tombstones (id)
        SELECT id FROM entries WHERE deleted_at IS NOT NULL AND deleted_at <= ?
      ''',
        [cutoff],
      );
      await txn.rawDelete(
        '''
        DELETE FROM legacy_archive WHERE entity_table = 'entries' AND EXISTS (
          SELECT 1 FROM legacy_provenance p JOIN entries e ON e.id = p.local_id
          WHERE p.source_id = legacy_archive.source_id
            AND p.owner_id = legacy_archive.owner_id
            AND p.entity_table = legacy_archive.entity_table
            AND p.entity_key = legacy_archive.entity_key
            AND e.deleted_at IS NOT NULL AND e.deleted_at <= ?
        )
      ''',
        [cutoff],
      );
      await txn.delete(
        'entries',
        where: 'deleted_at IS NOT NULL AND deleted_at <= ?',
        whereArgs: [cutoff],
      );
    });
  }

  Future<List<SavedEntry>> _readEntries(
    DatabaseExecutor db,
    String where,
    List<Object> args, {
    String? orderBy,
  }) async {
    final rows = await db.query(
      'entries',
      where: where,
      whereArgs: args,
      orderBy: orderBy,
    );
    if (rows.isEmpty) return const [];
    final activities = await _readEntryActivities(db, where, args);
    final ratings = await _readRatings(db, where, args);
    return [
      for (final row in rows)
        _entryFromRow(
          row,
          ratings[row['id']] ?? const {},
          activities[row['id']] ?? const [],
        ),
    ];
  }

  Future<Map<int, Map<String, int>>> _readRatings(
    DatabaseExecutor db,
    String entryWhere,
    List<Object> args,
  ) async {
    final rows = await db.rawQuery('''
      SELECT entry_id, scale_id, value FROM entry_ratings
      WHERE entry_id IN (SELECT id FROM entries WHERE $entryWhere)
    ''', args);
    final byEntry = <int, Map<String, int>>{};
    for (final row in rows) {
      (byEntry[row['entry_id'] as int] ??= {})[row['scale_id'] as String] =
          row['value'] as int;
    }
    return byEntry;
  }

  Future<Map<int, List<Activity>>> _readEntryActivities(
    DatabaseExecutor db,
    String entryWhere,
    List<Object> args,
  ) async {
    // Repeat the entry selection in SQL instead of binding an ID per entry.
    final rows = await db.rawQuery('''
      SELECT links.entry_id, a.*
      FROM entry_activities links
      JOIN activities a ON a.id = links.activity_id
      JOIN activity_groups g ON g.id = a.group_id
      WHERE links.entry_id IN (SELECT id FROM entries WHERE $entryWhere)
      ORDER BY links.entry_id, g.position, g.id, a.position, a.id
    ''', args);
    final byEntry = <int, List<Activity>>{};
    for (final row in rows) {
      (byEntry[row['entry_id'] as int] ??= []).add(Activity.fromRow(row));
    }
    return byEntry;
  }

  SavedEntry _entryFromRow(
    Map<String, Object?> row,
    Map<String, int> ratings,
    List<Activity> activities,
  ) {
    final createdAt = row['created_at'] as int?;
    return SavedEntry(
      id: row['id'] as int,
      createdAt: createdAt == null
          ? null
          : DateTime.fromMicrosecondsSinceEpoch(createdAt, isUtc: true),
      historicalCreatedAt: row['historical_created_at'] as String?,
      entry: Entry(
        date: DateTime.parse(row['date'] as String),
        ratings: ratings,
        sleepMinutes: row['sleep_minutes'] as int?,
        note: row['note'] as String?,
        eventMinuteOfDay: row['event_minute_of_day'] as int?,
        historicalEventPeriod: row['historical_event_period'] as String?,
        stateLabel: row['state_label'] == null
            ? null
            : StateLabel.values.byName(row['state_label'] as String),
      ),
      activities: activities,
    );
  }

  SavedInsight _insightFromRow(
    Map<String, Object?> row,
    List<InsightCondition> conditions,
    List<InsightHelpedEvent> helpedEvents,
  ) {
    final advice = row['advice'] as String?;
    final deletedAt = row['deleted_at'] as int?;
    return SavedInsight(
      id: row['id'] as int,
      text: row['text'] as String?,
      conditions: List.unmodifiable(conditions),
      entryId: row['entry_id'] as int?,
      createdAt: DateTime.fromMicrosecondsSinceEpoch(
        row['created_at'] as int,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMicrosecondsSinceEpoch(
        row['updated_at'] as int,
        isUtc: true,
      ),
      trashedAt: deletedAt == null
          ? null
          : DateTime.fromMicrosecondsSinceEpoch(deletedAt, isUtc: true),
      helpedEvents: List.unmodifiable(helpedEvents),
      context: row['context'] as String?,
      category: row['category'] == null
          ? null
          : InsightCategory.values.byName(row['category'] as String),
      advice: List.unmodifiable(
        advice == null
            ? const <String>[]
            : (jsonDecode(advice) as List).cast<String>(),
      ),
      identity: row['identity'] as String?,
      stateLabel: row['state_label'] == null
          ? null
          : StateLabel.values.byName(row['state_label'] as String),
      periodLabel: row['period_label'] == null
          ? null
          : StateLabel.values.byName(row['period_label'] as String),
    );
  }

  Future<Map<int, List<InsightCondition>>> _readInsightConditions(
    DatabaseExecutor db,
    String insightWhere,
    List<Object> args,
  ) async {
    final rows = await db.rawQuery('''
      SELECT c.insight_id, c.scale_id, c.min_value, c.max_value
      FROM insight_conditions c
      WHERE c.insight_id IN (SELECT id FROM insights WHERE $insightWhere)
      ORDER BY c.insight_id, c.position, c.scale_id
    ''', args);
    final result = <int, List<InsightCondition>>{};
    for (final row in rows) {
      (result[row['insight_id'] as int] ??= []).add(
        InsightCondition(
          row['scale_id'] as String,
          row['min_value'] as int,
          row['max_value'] as int,
        ),
      );
    }
    return result;
  }

  Future<Map<int, List<InsightHelpedEvent>>> _readInsightHelpedEvents(
    DatabaseExecutor db,
    String insightWhere,
    List<Object> args,
  ) async {
    final rows = await db.rawQuery('''
      SELECT h.id, h.insight_id, h.helped_at
      FROM insight_helped_events h
      WHERE h.insight_id IN (SELECT id FROM insights WHERE $insightWhere)
      ORDER BY h.insight_id, h.helped_at DESC, h.id DESC
    ''', args);
    final result = <int, List<InsightHelpedEvent>>{};
    for (final row in rows) {
      (result[row['insight_id'] as int] ??= []).add(
        InsightHelpedEvent(
          id: row['id'] as int,
          insightId: row['insight_id'] as int,
          at: DateTime.fromMicrosecondsSinceEpoch(
            row['helped_at'] as int,
            isUtc: true,
          ),
        ),
      );
    }
    return result;
  }

  Future<SavedInsight?> _readInsight(
    DatabaseExecutor db,
    int id,
  ) async {
    final rows = await db.query(
      'insights',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final conditions = await _readInsightConditions(db, 'id = ?', [id]);
    final helped = await _readInsightHelpedEvents(db, 'id = ?', [id]);
    return _insightFromRow(
      rows.single,
      conditions[id] ?? const [],
      helped[id] ?? const [],
    );
  }

  void _validateInsightText(String text) {
    if (text.trim().isEmpty) {
      throw ArgumentError('Insight text must not be empty');
    }
  }

  Future<void> _validateInsightConditions(
    DatabaseExecutor db,
    List<InsightCondition> conditions,
  ) async {
    final seen = <String>{};
    for (final condition in conditions) {
      if (condition.from < 0 ||
          condition.to > 10 ||
          condition.from > condition.to) {
        throw ArgumentError('Invalid condition range');
      }
      if (!seen.add(condition.scaleId)) {
        throw ArgumentError('Duplicate condition scale');
      }
    }
    if (seen.isEmpty) return;
    final rows = await db.query('diary_scales', columns: ['id']);
    final known = <String>{
      for (final row in rows)
        if (row['id'] != summaryScaleId) row['id'] as String,
    };
    if (!seen.every(known.contains)) {
      throw ArgumentError('Unknown condition scale');
    }
  }

  Future<void> _validateInsightLink(
    DatabaseExecutor db,
    int? entryId, {
    int? previousEntryId,
  }) async {
    if (entryId == null || entryId == previousEntryId) return;
    final rows = await db.query(
      'entries',
      columns: ['id'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [entryId],
      limit: 1,
    );
    if (rows.isEmpty) throw ArgumentError('Linked entry is not active');
  }

  Future<void> _writeInsightConditions(
    Transaction txn,
    int insightId,
    List<InsightCondition> conditions,
  ) async {
    await txn.delete(
      'insight_conditions',
      where: 'insight_id = ?',
      whereArgs: [insightId],
    );
    if (conditions.isEmpty) return;
    final batch = txn.batch();
    for (var position = 0; position < conditions.length; position++) {
      final condition = conditions[position];
      batch.insert('insight_conditions', {
        'insight_id': insightId,
        'scale_id': condition.scaleId,
        'min_value': condition.from,
        'max_value': condition.to,
        'position': position,
      });
    }
    await batch.commit(noResult: true);
  }

  Future<void> _checkActiveInsight(DatabaseExecutor db, int id) async {
    final rows = await db.query(
      'insights',
      columns: ['id'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Insight $id is not active');
  }

  @override
  Future<List<SavedInsight>> readInsights({bool trashed = false}) =>
      _database.transaction((txn) async {
        final where = trashed ? 'deleted_at IS NOT NULL' : 'deleted_at IS NULL';
        final rows = await txn.query(
          'insights',
          where: where,
          orderBy: 'updated_at DESC, id DESC',
        );
        if (rows.isEmpty) return const <SavedInsight>[];
        final conditions = await _readInsightConditions(txn, where, const []);
        final helped = await _readInsightHelpedEvents(txn, where, const []);
        return [
          for (final row in rows)
            _insightFromRow(
              row,
              conditions[row['id'] as int] ?? const [],
              helped[row['id'] as int] ?? const [],
            ),
        ];
      });

  @override
  Future<SavedInsight?> readInsightById(int id) =>
      _database.transaction((txn) => _readInsight(txn, id));

  @override
  Future<SavedInsight> createInsight(InsightDraft draft) =>
      _database.transaction((txn) async {
        _validateInsightText(draft.text);
        await _validateInsightLink(txn, draft.entryId);
        await _validateInsightConditions(txn, draft.conditions);
        final now = _utcNow;
        final id = await txn.insert('insights', {
          'text': draft.text,
          'entry_id': draft.entryId,
          'created_at': now,
          'updated_at': now,
        });
        await _writeInsightConditions(txn, id, draft.conditions);
        return (await _readInsight(txn, id))!;
      });

  @override
  Future<SavedInsight> updateInsight(int id, InsightDraft draft) =>
      _database.transaction((txn) async {
        final rows = await txn.query(
          'insights',
          columns: ['entry_id'],
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty) throw StateError('Insight $id is not active');
        _validateInsightText(draft.text);
        await _validateInsightLink(
          txn,
          draft.entryId,
          previousEntryId: rows.single['entry_id'] as int?,
        );
        await _validateInsightConditions(txn, draft.conditions);
        final changed = await txn.update(
          'insights',
          {
            'text': draft.text,
            'entry_id': draft.entryId,
            'updated_at': _utcNow,
          },
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: [id],
        );
        if (changed != 1) throw StateError('Insight $id is not active');
        await _writeInsightConditions(txn, id, draft.conditions);
        return (await _readInsight(txn, id))!;
      });

  @override
  Future<SavedInsight> updateInsightConditions(
    int id,
    List<InsightCondition> conditions,
  ) => _database.transaction((txn) async {
    await _checkActiveInsight(txn, id);
    await _validateInsightConditions(txn, conditions);
    final changed = await txn.update(
      'insights',
      {'updated_at': _utcNow},
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
    if (changed != 1) throw StateError('Insight $id is not active');
    await _writeInsightConditions(txn, id, conditions);
    return (await _readInsight(txn, id))!;
  });

  @override
  Future<InsightHelpedEvent> addHelpedEvent(int insightId) =>
      _database.transaction((txn) async {
        final rows = await txn.query(
          'insights',
          columns: ['id'],
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: [insightId],
          limit: 1,
        );
        if (rows.isEmpty) throw StateError('Insight $insightId is not active');
        final at = _utcNow;
        final eventId = await txn.insert('insight_helped_events', {
          'insight_id': insightId,
          'helped_at': at,
        });
        return InsightHelpedEvent(
          id: eventId,
          insightId: insightId,
          at: DateTime.fromMicrosecondsSinceEpoch(at, isUtc: true),
        );
      });

  @override
  Future<void> removeHelpedEvent(int insightId, int eventId) =>
      _database.transaction((txn) async {
        final changed = await txn.delete(
          'insight_helped_events',
          where: 'id = ? AND insight_id = ?',
          whereArgs: [eventId, insightId],
        );
        if (changed != 1) {
          throw StateError('Helped event $eventId is not attached');
        }
      });

  @override
  Future<int?> readFirstInsightId(DateTime localDay) async {
    final rows = await _database.query(
      'insight_rotation',
      columns: ['insight_id'],
      where: 'day = ?',
      whereArgs: [EntrySchema.formatDay(localDay)],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['insight_id'] as int;
  }

  @override
  Future<Map<int, DateTime>> readLastFirstShownDays() async {
    final rows = await _database.rawQuery(
      'SELECT insight_id, MAX(day) AS day FROM insight_rotation GROUP BY insight_id',
    );
    return {
      for (final row in rows)
        row['insight_id'] as int: DateTime.parse(row['day'] as String),
    };
  }

  @override
  Future<void> recordInsightFirstShown(int insightId, DateTime localDay) =>
      _database.transaction((txn) async {
        final rows = await txn.query(
          'insights',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [insightId],
          limit: 1,
        );
        if (rows.isEmpty) throw StateError('Insight $insightId is not present');
        await txn.insert('insight_rotation', {
          'day': EntrySchema.formatDay(localDay),
          'insight_id': insightId,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      });

  Future<void> _setInsightTrashed(int id, bool trashed) =>
      _database.transaction((txn) async {
        final changed = await txn.update(
          'insights',
          {'deleted_at': trashed ? _utcNow : null},
          where: trashed
              ? 'id = ? AND deleted_at IS NULL'
              : 'id = ? AND deleted_at IS NOT NULL',
          whereArgs: [id],
        );
        if (changed != 1) throw StateError('Insight $id cannot be changed');
      });

  @override
  Future<void> trashInsight(int id) => _setInsightTrashed(id, true);

  @override
  Future<void> restoreInsight(int id) => _setInsightTrashed(id, false);

  @override
  Future<bool> isHidden(DateTime localDay) async {
    final rows = await _database.query(
      'dismissals',
      columns: ['day'],
      where: 'day = ?',
      whereArgs: [EntrySchema.formatDay(localDay)],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> hide(DateTime localDay) => _database.insert('dismissals', {
    'day': EntrySchema.formatDay(localDay),
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  @override
  Future<void> unhide(DateTime localDay) => _database.delete(
    'dismissals',
    where: 'day = ?',
    whereArgs: [EntrySchema.formatDay(localDay)],
  );

  @override
  Future<Set<int>> readHiddenCards(DateTime localDay) async {
    final rows = await _database.query(
      'insight_card_dismissals',
      columns: ['insight_id'],
      where: 'day = ?',
      whereArgs: [EntrySchema.formatDay(localDay)],
    );
    return {for (final row in rows) row['insight_id'] as int};
  }

  @override
  Future<bool> isCardHidden(int insightId, DateTime localDay) async {
    final rows = await _database.query(
      'insight_card_dismissals',
      columns: ['insight_id'],
      where: 'insight_id = ? AND day = ?',
      whereArgs: [insightId, EntrySchema.formatDay(localDay)],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> hideCard(int insightId, DateTime localDay) =>
      _database.transaction((txn) async {
        final rows = await txn.query(
          'insights',
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [insightId],
          limit: 1,
        );
        if (rows.isEmpty) throw StateError('Insight $insightId is not present');
        await txn.insert('insight_card_dismissals', {
          'insight_id': insightId,
          'day': EntrySchema.formatDay(localDay),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      });

  @override
  Future<void> unhideCard(int insightId, DateTime localDay) =>
      _database.delete(
        'insight_card_dismissals',
        where: 'insight_id = ? AND day = ?',
        whereArgs: [insightId, EntrySchema.formatDay(localDay)],
      );

  @override
  Future<void> close() => _database.close();
}
