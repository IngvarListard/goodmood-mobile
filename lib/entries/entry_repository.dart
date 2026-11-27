import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../insights/insight_repository.dart';
import '../portability/mobile_backup.dart';
import '../preferences/preferences_store.dart';
import '../reminders/reminder_channel.dart';
import 'entry.dart';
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
  const LegacyArchiveItem(this.identity, this.localId, this.relatedEntryKey, [this.groupKey]);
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
  Future<int> create(Entry entry);
  Future<SavedEntry> update(SavedEntry saved, Entry entry);
  Future<SavedEntry?> readById(int id);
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

class EntryRepository implements EntryStore, InsightStore, PeriodStore {
  EntryRepository._(this._database, this._now, this._nativeReminders);

  final Database _database;
  final DateTime Function() _now;
  final bool _nativeReminders;
  Digest? _safetyDigest;
  Digest? _safetyTables;
  List<(LegacyIdentity, Uint8List)>? _safetyArchive;
  static const _retention = Duration(hours: 720);
  static const _legacyWhere =
      'source_id = ? AND owner_id = ? AND entity_table = ? AND entity_key = ?';

  List<Object> _legacyArgs(LegacyIdentity id) =>
      [id.sourceId, id.ownerId, id.table, id.key];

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
      'legacy_provenance', where: _legacyWhere, whereArgs: _legacyArgs(identity),
    );
    if (existing.isEmpty) {
      return LegacyImportStatus(identity,
          row.expectedCiphertext == null ? LegacyDisposition.newItem : LegacyDisposition.conflict, null);
    }
    final localId = existing.single['local_id'] as int?;
    if (identity.table == 'entries' && localId != null) {
      final deleted = await db.rawQuery('''
        SELECT id FROM entry_tombstones WHERE id = ?
        UNION ALL SELECT id FROM entries WHERE id = ? AND deleted_at IS NOT NULL
      ''', [localId, localId]);
      if (deleted.isNotEmpty) {
        return LegacyImportStatus(identity, LegacyDisposition.deleted, localId);
      }
      final active = await db.query('entries', columns: ['id'],
          where: 'id = ?', whereArgs: [localId]);
      if (active.isEmpty) {
        return LegacyImportStatus(identity, LegacyDisposition.deleted, localId);
      }
    }
    if (lookup) {
      final archive = await db.query('legacy_archive', columns: ['entity_key'],
          where: _legacyWhere, whereArgs: _legacyArgs(identity), limit: 1);
      return LegacyImportStatus(identity, archive.isEmpty
          ? LegacyDisposition.conflict : LegacyDisposition.unchanged, localId);
    }
    final actual = await _readLegacyCiphertext(db, identity);
    return LegacyImportStatus(identity,
        actual != null && row.expectedCiphertext != null &&
                listEquals(actual, row.expectedCiphertext)
            ? LegacyDisposition.unchanged : LegacyDisposition.conflict,
        localId);
  }

  Future<LegacyImportStatus> lookupLegacyEntry(LegacyIdentity identity) =>
      _database.transaction((txn) => _legacyStatus(
          txn, LegacyImportRow(identity: identity), lookup: true));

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
    final rows = await _database.rawQuery('''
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
    ''', [table, table, filter?.sourceId, filter?.sourceId, filter?.ownerId,
      filter?.key, limit, offset]);
    return rows.map((row) => LegacyArchiveItem(
      LegacyIdentity(row['source_id'] as String, row['owner_id'] as int,
          row['entity_table'] as String, row['entity_key'] as String),
      row['local_id'] as int?, row['related_entry_key'] as String?,
      row['group_key'] as String?,
    )).toList();
  }

  Future<List<LegacyImportStatus>> _previewLegacy(
    DatabaseExecutor db, List<LegacyImportRow> rows,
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

  Future<List<LegacyImportStatus>> previewLegacyImport(List<LegacyImportRow> rows) =>
      _database.transaction((txn) => _previewLegacy(txn, rows));

  static const _mobileTableOrder = [
    'entries', 'entry_tombstones', 'insights', 'state_periods', 'preferences',
    'reminder_settings', 'legacy_provenance',
  ];

  Future<Map<String, List<Map<String, Object?>>>> _readMobileTables(
    DatabaseExecutor db,
  ) async {
    final result = <String, List<Map<String, Object?>>>{};
    for (final table in _mobileTableOrder) {
      final order = table == 'legacy_provenance'
          ? 'source_id, owner_id, entity_table, entity_key'
          : table == 'reminder_settings' ? 'slot' : 'id';
      final rows = await db.rawQuery('SELECT * FROM "$table" ORDER BY $order');
      result[table] = rows
          .map((row) => Map<String, Object?>.from(row))
          .toList();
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
        final id = LegacyIdentity(row['source_id'] as String, row['owner_id'] as int,
            row['entity_table'] as String, row['entity_key'] as String);
        archive.add((id, (await _readLegacyCiphertext(txn, id))!));
      }
      return (tables: tables, archive: archive);
    });
    final archive = <MobileBackupArchive>[];
    for (final (id, ciphertext) in snapshot.archive) {
      final plaintext = await openArchive(ciphertext, id);
      archive.add(MobileBackupArchive(
        sourceId: id.sourceId, ownerId: id.ownerId, table: id.table,
        key: id.key, document: MobileBackup.parseArchiveDocument(plaintext),
      ));
    }
    final backup = MobileBackup(tables: snapshot.tables, archive: archive);
    final bytes = backup.encode();
    _safetyDigest = sha256.convert(bytes);
    bytes.fillRange(0, bytes.length, 0);
    _safetyTables = sha256.convert(utf8.encode(jsonEncode(snapshot.tables)));
    _safetyArchive = snapshot.archive;
    return backup;
  }

  Future<bool> _hasMobileUserData(DatabaseExecutor db) async {
    for (final table in const [
      'entries', 'entry_tombstones', 'insights', 'state_periods',
      'legacy_provenance', 'legacy_archive',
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
    return preferences.isNotEmpty || reminders.isNotEmpty;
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
    Future<void> checkEntry(Map<String, Object?> incoming, int oldId) async {
      final current = await db.query('entries', where: 'id = ?', whereArgs: [oldId]);
      final sameDeleted = current.length == 1 &&
          current.single['deleted_at'] != null && incoming['deleted_at'] != null &&
          MobileBackup.tableColumns['entries']!.where((column) =>
              column != 'id' && column != 'stable_id').every(
              (column) => current.single[column] == incoming[column]);
      if (!sameDeleted) throw const MobileBackupException('deleted');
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
      final plaintext = Uint8List.fromList(utf8.encode(jsonEncode(item.document)));
      try {
        final ciphertext = await sealArchive(plaintext, id);
        sealed.add((id, identical(ciphertext, plaintext)
            ? Uint8List.fromList(ciphertext) : ciphertext));
      } finally {
        plaintext.fillRange(0, plaintext.length, 0);
      }
    }
    await _database.transaction((txn) async {
      if (safetyCopy != null || await _hasMobileUserData(txn)) {
        final candidate = safetyCopy?.encode();
        try {
          if (candidate == null || _safetyDigest == null ||
              sha256.convert(candidate) != _safetyDigest ||
              sha256.convert(utf8.encode(jsonEncode(await _readMobileTables(txn)))) != _safetyTables) {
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
            if (row['source_id'] != id.sourceId || row['owner_id'] != id.ownerId ||
                row['entity_table'] != id.table || row['entity_key'] != id.key ||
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
        'entries', 'entry_tombstones', 'insights', 'state_periods', 'preferences',
        'reminder_settings', 'legacy_archive', 'legacy_provenance',
      ]) {
        await txn.delete(table);
      }
      for (final table in const [
        'entries', 'entry_tombstones', 'insights', 'state_periods',
      ]) {
        for (final row in backup.tables[table]!) {
          await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.abort);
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
            (row) => row['stable_id'] == marker['stable_id']);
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
          await txn.insert('entry_tombstones', {'id': id, 'stable_id': marker['stable_id']});
        }
        remapped[marker['id'] as int] = id;
      }
      final preferences = backup.tables['preferences']!.single;
      await txn.insert('preferences', preferences);
      for (final row in backup.tables['reminder_settings']!) {
        await txn.insert('reminder_settings', {
          ...row,
          'enabled': 0,
        });
      }
      for (final row in backup.tables['legacy_provenance']!) {
        await txn.insert('legacy_provenance', row);
      }
      for (final row in preserved) {
        final exists = backup.tables['legacy_provenance']!.any((incoming) =>
            incoming['source_id'] == row['source_id'] &&
            incoming['owner_id'] == row['owner_id'] &&
            incoming['entity_table'] == row['entity_table'] &&
            incoming['entity_key'] == row['entity_key']);
        if (!exists) {
          await txn.insert('legacy_provenance', {
            'source_id': row['source_id'], 'owner_id': row['owner_id'],
            'entity_table': row['entity_table'], 'entity_key': row['entity_key'],
            'local_id': remapped[row['local_id']]!, 'related_entry_key': null, 'group_key': null,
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

  Future<List<LegacyImportStatus>> importLegacyBatch(List<LegacyImportRow> rows) async {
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
          if (row.ciphertext == null || row.ciphertext!.isEmpty ||
              (row.identity.table == 'entries') != (row.entry != null) ||
              (row.createdAt != null && !row.createdAt!.isUtc) ||
              (row.historicalCreatedAt != null &&
                  utf8.encode(row.historicalCreatedAt!).length > 256 * 1024)) {
            throw const LegacyImportException('row');
          }
          int? localId;
          if (row.entry != null) {
            final maximum = Sqflite.firstIntValue(await txn.rawQuery('''
              SELECT MAX(id) FROM (
                SELECT id FROM entries UNION ALL SELECT id FROM entry_tombstones
              )
            '''));
            if (maximum == 9223372036854775807) {
              throw const LegacyImportException('id_exhausted');
            }
            localId = maximum == null || maximum < 0 ? 1 : maximum + 1;
            await txn.insert('entries', {
              'id': localId, ..._values(row.entry!),
              'created_at': row.createdAt?.microsecondsSinceEpoch,
              'historical_created_at': row.historicalCreatedAt,
            });
          }
          final identity = _legacyIdentityValues(row.identity);
          await txn.insert('legacy_provenance', {
            ...identity, 'local_id': localId,
            'related_entry_key': row.relatedEntryKey,
            'group_key': row.groupKey,
          });
          await txn.insert('legacy_archive', {
            ...identity, 'ciphertext': row.ciphertext,
          });
          result.add(LegacyImportStatus(row.identity, LegacyDisposition.newItem, localId));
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
    const insightSchema = '''
          CREATE TABLE insights (
            id INTEGER PRIMARY KEY,
            context TEXT NOT NULL,
            category TEXT NOT NULL,
            advice TEXT NOT NULL,
            identity TEXT,
            entry_id INTEGER,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            deleted_at INTEGER
          )
        ''';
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
    const uuid = "lower(hex(randomblob(4))) || '-' || lower(hex(randomblob(2))) || '-4' || substr(lower(hex(randomblob(2))), 2) || '-' || substr('89ab', (random() & 3) + 1, 1) || substr(lower(hex(randomblob(2))), 2) || '-' || lower(hex(randomblob(6)))";
    Future<void> addStableIdentities(DatabaseExecutor db) async {
      await db.execute('ALTER TABLE entries ADD COLUMN stable_id TEXT');
      await db.execute('ALTER TABLE entry_tombstones ADD COLUMN stable_id TEXT');
      await db.execute('UPDATE entries SET stable_id = $uuid');
      await db.execute('''
        UPDATE entry_tombstones SET stable_id = COALESCE(
          (SELECT stable_id FROM entries WHERE entries.id = entry_tombstones.id), $uuid)
      ''');
      await db.execute('CREATE UNIQUE INDEX entries_stable_id ON entries(stable_id)');
      await db.execute('CREATE UNIQUE INDEX entry_tombstones_stable_id ON entry_tombstones(stable_id)');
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
    final previousInsightSchema = insightSchema.trim().replaceFirst(
      RegExp(r'\)$'),
      ', state_label TEXT)',
    );
    final currentInsightSchema = previousInsightSchema.replaceFirst(
      RegExp(r'\)$'),
      ', period_label TEXT)',
    );
    Future<void> validate(DatabaseExecutor db, String expected) async {
      final tables = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entries'",
      );
      if (tables.length != 1 || tables.single['sql'] != expected) {
        throw StateError('Incompatible entries schema');
      }
    }
    final databaseDirectory = databasePath == null ? await getDatabasesPath() : null;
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
      } else if (databasePath == null && !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        raw = await reminderChannel.invokeMethod<Object?>('readLegacyConfiguration');
      } else {
        raw = List.generate(4, (slot) => {'slot': slot, 'minute': null, 'enabled': false});
      }
      if (raw is! List || raw.length != 4) {
        throw const FormatException('Invalid legacy reminder configuration');
      }
      final slots = <int, Map>{};
      for (final item in raw) {
        if (item is! Map || item['slot'] is! int ||
            item['slot'] < 0 || item['slot'] > 3 ||
            item['enabled'] is! bool ||
            (item['minute'] != null && (item['minute'] is! int ||
                item['minute'] < 0 || item['minute'] >= 1440)) ||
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
      await db.execute('CREATE TABLE reminder_settings (slot INTEGER PRIMARY KEY NOT NULL, minute INTEGER NULL, enabled INTEGER NOT NULL)');
      for (var slot = 0; slot < 4; slot++) {
        final item = slots[slot]!;
        await db.insert('reminder_settings', {
          'slot': slot,
          'minute': item['minute'],
          'enabled': item['enabled'] == true ? 1 : 0,
        });
      }
    }


    final db = await openDatabase(
      databasePath ?? path.join(databaseDirectory!, 'entries.db'),
      version: 10,
      singleInstance: false,
      onCreate: (db, version) async {
        final existingTables = await db.rawQuery('''
          SELECT name FROM sqlite_master
          WHERE type = 'table' AND name NOT LIKE 'sqlite_%'
            AND name != 'android_metadata'
        ''');
        if (existingTables.isNotEmpty) {
          throw StateError('Cannot initialize a non-empty database');
        }
        await db.execute(schema);
        await db.execute('ALTER TABLE entries ADD COLUMN deleted_at INTEGER');
        await db.execute(tombstoneSchema);
        await db.execute(insightSchema);
        await db.execute('ALTER TABLE entries ADD COLUMN state_label TEXT');
        await db.execute('ALTER TABLE insights ADD COLUMN state_label TEXT');
        await db.execute('ALTER TABLE insights ADD COLUMN period_label TEXT');
        await db.execute(periodSchema);
        await db.execute(periodIndex);
        await migrateSettings(db);
        await upgradeEntries(db);
        await addStableIdentities(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 9) {
        if (oldVersion == 1) {
          await validate(db, schema.trim());
          await db.execute('ALTER TABLE entries ADD COLUMN deleted_at INTEGER');
          await db.execute(tombstoneSchema);
        } else {
          await validate(
            db,
            oldVersion < 4 ? upgradedSchema : currentEntrySchema,
          );
          final tables = await db.rawQuery(
            "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entry_tombstones'",
          );
          if (tables.length != 1 || tables.single['sql'] != tombstoneSchema) {
            throw StateError('Incompatible tombstone schema');
          }
        }
        if (oldVersion < 3) {
          await db.execute(insightSchema);
        } else {
          final insights = await db.rawQuery(
            "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'insights'",
          );
          if (insights.length != 1 ||
              insights.single['sql'] !=
                  (oldVersion < 4
                      ? insightSchema.trim()
                      : oldVersion < 7 ? previousInsightSchema : currentInsightSchema)) {
            throw StateError('Incompatible insights schema');
          }
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE entries ADD COLUMN state_label TEXT');
          await db.execute('ALTER TABLE insights ADD COLUMN state_label TEXT');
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
          await db.execute('ALTER TABLE insights ADD COLUMN period_label TEXT');
        }
        if (oldVersion < 8) await migrateSettings(db);
          await upgradeEntries(db);
        } else {
          await validate(db, v9EntrySchema);
          final tables = await db.rawQuery(
            "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entry_tombstones'",
          );
          if (tables.length != 1 || tables.single['sql'] != tombstoneSchema) {
            throw StateError('Incompatible tombstone schema');
          }
        }
        await addStableIdentities(db);
      },
      onOpen: (db) async {
        await validate(db, v9EntrySchema.replaceFirst(RegExp(r'\)$'), ', stable_id TEXT)'));
        final tables = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entry_tombstones'",
        );
        if (tables.length != 1 || tables.single['sql'] !=
            tombstoneSchema.replaceFirst(RegExp(r'\)$'), ', stable_id TEXT)')) {
          throw StateError('Incompatible tombstone schema');
        }
        final insights = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'insights'",
        );
        if (insights.length != 1 ||
            insights.single['sql'] != currentInsightSchema) {
          throw StateError('Incompatible insights schema');
        }
        final periods = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'state_periods'",
        );
        if (periods.length != 1 ||
            periods.single['sql'] != periodSchema.trim()) {
          throw StateError('Incompatible periods schema');
        }
        final indexes = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'index' AND name = 'state_periods_one_open'",
        );
        if (indexes.length != 1 || indexes.single['sql'] != periodIndex) {
          throw StateError('Incompatible periods index');
        }
      },
    );
    if (databasePath == null && !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      try {
        await reminderChannel.invokeMethod<Object?>('reconcile');
      } catch (_) {
        await db.close();
        rethrow;
      }
    }
    return EntryRepository._(
      db,
      now ?? DateTime.now,
      databasePath == null && !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android,
    );
  }

  static String _calendarDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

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
    'mood': entry.mood,
    'energy': entry.energy,
    'anxiety': entry.anxiety,
    'focus': entry.focus,
    'aggression': entry.aggression,
    'sleep_minutes': entry.sleepMinutes,
    'note': entry.note,
    'state_label': entry.stateLabel?.name,
  };

  @override
  Future<int> create(Entry entry) async {
    entry.validateForCreation();
    return _database.transaction((txn) async {
      try {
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
        return await txn.insert('entries', {
          'id': maximum == null || maximum < 0 ? 1 : maximum + 1,
          ..._values(entry),
          'created_at': DateTime.now().toUtc().microsecondsSinceEpoch,
        });
      } catch (error, stack) {
        try {
          await txn.execute('ROLLBACK');
        } catch (_) {
          Error.throwWithStackTrace(error, stack);
        }
        throw EntryWriteRolledBack(error);
      }
    });
  }

  /// Обновляет только видимые поля: идентификатор и created_at не меняются.
  @override
  Future<SavedEntry> update(SavedEntry saved, Entry entry) async {
    if ((entry.energy == null && saved.entry.energy != null) ||
        (entry.anxiety == null && saved.entry.anxiety != null) ||
        (entry.sleepMinutes != saved.entry.sleepMinutes &&
            entry.sleepMinutes != null && entry.sleepMinutes! > 1440)) {
      throw ArgumentError('Invalid edited entry');
    }
    final today = DateTime.now();
    if (entry.date != saved.entry.date &&
        entry.date.isAfter(DateTime(today.year, today.month, today.day))) {
      throw ArgumentError('Invalid edited date');
    }
    return _database.transaction((txn) async {
      try {
        final changed = await txn.update(
          'entries',
          _values(entry),
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: [saved.id],
        );
        if (changed != 1) {
          throw StateError('Entry ${saved.id} is no longer present');
        }
        return SavedEntry(
          id: saved.id,
          createdAt: saved.createdAt,
          entry: entry,
          historicalCreatedAt: saved.historicalCreatedAt,
        );
      } catch (error, stack) {
        try {
          await txn.execute('ROLLBACK');
        } catch (_) {
          Error.throwWithStackTrace(error, stack);
        }
        throw EntryWriteRolledBack(error);
      }
    });
  }

  @override
  Future<SavedEntry?> readById(int id) async {
    final rows = await _database.query(
      'entries',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _entriesFromRows(rows).single;
  }

  Future<List<SavedEntry>> readAll() async {
    final rows = await _database.query(
      'entries',
      where: 'deleted_at IS NULL',
      orderBy: 'date DESC, created_at DESC, id DESC',
    );
    return _entriesFromRows(rows);
  }

  @override
  Future<List<SavedEntry>> readPage({DateTime? before}) async {
    final beforeDate = before == null ? null : _calendarDate(before);
    final rows = await _database.rawQuery(
      '''
      SELECT * FROM entries WHERE deleted_at IS NULL AND date IN (
        SELECT DISTINCT date FROM entries
        WHERE deleted_at IS NULL ${beforeDate == null ? '' : 'AND date < ?'}
        ORDER BY date DESC LIMIT 7
      ) ORDER BY date DESC, created_at DESC, id DESC
    ''',
      [?beforeDate],
    );
    return _entriesFromRows(rows);
  }

  @override
  Future<HistorySummary> readSummary({
    required int days,
    required DateTime through,
  }) async {
    if (days != 3 && days != 7 && days != 30) {
      throw ArgumentError.value(days, 'days', 'must be 3, 7 or 30');
    }
    final end = DateTime(through.year, through.month, through.day);
    final start = DateTime(end.year, end.month, end.day - days + 1);
    final rows = await _database.rawQuery(
      '''
      SELECT date, AVG(mood) AS mood, AVG(energy) AS energy,
             AVG(anxiety) AS anxiety, AVG(focus) AS focus,
             AVG(aggression) AS aggression
      FROM entries
      WHERE deleted_at IS NULL AND date >= ? AND date <= ?
      GROUP BY date ORDER BY date
    ''',
      [_calendarDate(start), _calendarDate(end)],
    );
    final byDate = {for (final row in rows) row['date'] as String: row};
    return HistorySummary([
      for (var i = 0; i < days; i++)
        () {
          final date = DateTime(start.year, start.month, start.day + i);
          final row = byDate[_calendarDate(date)];
          return SummaryDay(date, {
            for (final axis in SummaryAxis.values)
              if (row?[axis.name] != null)
                axis: (row![axis.name] as num).toDouble(),
          });
        }(),
    ]);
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
  Future<List<SavedEntry>> readTrash() async {
    final cutoff = _utcNow - _retention.inMicroseconds;
    final rows = await _database.query(
      'entries',
      where: 'deleted_at IS NOT NULL AND deleted_at > ?',
      whereArgs: [cutoff],
      orderBy: 'deleted_at DESC, id DESC',
    );
    return _entriesFromRows(rows);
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
      await txn.rawDelete('''
        DELETE FROM legacy_archive WHERE entity_table = 'entries' AND EXISTS (
          SELECT 1 FROM legacy_provenance p JOIN entries e ON e.id = p.local_id
          WHERE p.source_id = legacy_archive.source_id
            AND p.owner_id = legacy_archive.owner_id
            AND p.entity_table = legacy_archive.entity_table
            AND p.entity_key = legacy_archive.entity_key
            AND e.deleted_at IS NOT NULL AND e.deleted_at <= ?
        )
      ''', [cutoff]);
      await txn.delete(
        'entries',
        where: 'deleted_at IS NOT NULL AND deleted_at <= ?',
        whereArgs: [cutoff],
      );
    });
  }

  List<SavedEntry> _entriesFromRows(List<Map<String, Object?>> rows) {
    return rows
        .map(
          (row) => SavedEntry(
            id: row['id'] as int,
            createdAt: row['created_at'] == null ? null : DateTime.fromMicrosecondsSinceEpoch(
              row['created_at'] as int,
              isUtc: true,
            ),
            historicalCreatedAt: row['historical_created_at'] as String?,
            entry: Entry(
              date: DateTime.parse(row['date'] as String),
              mood: row['mood'] as int,
              energy: row['energy'] as int?,
              anxiety: row['anxiety'] as int?,
              focus: row['focus'] as int?,
              aggression: row['aggression'] as int?,
              sleepMinutes: row['sleep_minutes'] as int?,
              note: row['note'] as String?,
              stateLabel: row['state_label'] == null
                  ? null
                  : StateLabel.values.byName(row['state_label'] as String),
            ),
          ),
        )
        .toList();
  }

  SavedInsight _insightFromRow(Map<String, Object?> row) => SavedInsight(
    id: row['id'] as int,
    draft: InsightDraft(
      context: row['context'] as String,
      category: InsightCategory.values.byName(row['category'] as String),
      advice: (jsonDecode(row['advice'] as String) as List).cast<String>(),
      identity: row['identity'] as String?,
      entryId: row['entry_id'] as int?,
      stateLabel: row['state_label'] == null
          ? null
          : StateLabel.values.byName(row['state_label'] as String),
      periodLabel: row['period_label'] == null
          ? null
          : StateLabel.values.byName(row['period_label'] as String),
    ),
    createdAt: DateTime.fromMicrosecondsSinceEpoch(
      row['created_at'] as int,
      isUtc: true,
    ),
    updatedAt: DateTime.fromMicrosecondsSinceEpoch(
      row['updated_at'] as int,
      isUtc: true,
    ),
  );

  Map<String, Object?> _insightValues(InsightDraft draft) => {
    'context': draft.context,
    'category': draft.category.name,
    'advice': jsonEncode(draft.advice),
    'identity': draft.identity,
    'entry_id': draft.entryId,
    'state_label': draft.stateLabel?.name,
    'period_label': draft.periodLabel?.name,
  };

  Future<void> _validateInsight(
    Transaction txn,
    InsightDraft draft, {
    int? previousEntryId,
  }) async {
    if (draft.context.trim().isEmpty) {
      throw ArgumentError.value(draft.context, 'context', 'must not be empty');
    }
    if (draft.advice.isEmpty ||
        draft.advice.any((text) => text.trim().isEmpty)) {
      throw ArgumentError.value(draft.advice, 'advice', 'must not be empty');
    }
    if (draft.entryId != null && draft.entryId != previousEntryId) {
      final rows = await txn.query(
        'entries',
        columns: ['id'],
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [draft.entryId],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Linked entry is not active');
    }
  }

  Future<SavedInsight?> readMatchingInsight(DateTime date) async {
    final query = await rootBundle.loadString('assets/insight_match.sql');
    final rows = await _database.rawQuery(
      '$query SELECT insights.* FROM insights JOIN matched_insight ON insights.id = matched_insight.id',
      [_calendarDate(date), _calendarDate(date)],
    );
    return rows.isEmpty ? null : _insightFromRow(rows.single);
  }

  @override
  Future<List<SavedInsight>> readInsights({bool trashed = false}) async {
    final rows = await _database.query(
      'insights',
      where: trashed ? 'deleted_at IS NOT NULL' : 'deleted_at IS NULL',
      orderBy: 'updated_at DESC, id DESC',
    );
    return rows.map(_insightFromRow).toList();
  }

  @override
  Future<SavedInsight> createInsight(InsightDraft draft) =>
      _database.transaction((txn) async {
        await _validateInsight(txn, draft);
        final now = _utcNow;
        final values = {
          ..._insightValues(draft),
          'created_at': now,
          'updated_at': now,
        };
        final id = await txn.insert('insights', values);
        return _insightFromRow({'id': id, ...values});
      });

  @override
  Future<SavedInsight> updateInsight(int id, InsightDraft draft) =>
      _database.transaction((txn) async {
        final rows = await txn.query(
          'insights',
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: [id],
          limit: 1,
        );
        if (rows.isEmpty) throw StateError('Insight $id is not active');
        await _validateInsight(
          txn,
          draft,
          previousEntryId: rows.single['entry_id'] as int?,
        );
        final values = {..._insightValues(draft), 'updated_at': _utcNow};
        await txn.update('insights', values, where: 'id = ?', whereArgs: [id]);
        return _insightFromRow({...rows.single, ...values});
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
  Future<void> close() => _database.close();
}
