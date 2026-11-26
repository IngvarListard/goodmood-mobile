import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../insights/insight_repository.dart';
import 'entry.dart';
import 'history_summary.dart';
import 'state_period.dart';

class EntryWriteRolledBack implements Exception {
  const EntryWriteRolledBack(this.cause);
  final Object cause;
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
  EntryRepository._(this._database, this._now);

  final Database _database;
  final DateTime Function() _now;
  static const _retention = Duration(hours: 720);

  static Future<EntryRepository> open({
    String? databasePath,
    DateTime Function()? now,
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
    const periodIndex = 'CREATE UNIQUE INDEX state_periods_one_open ON state_periods ((1)) WHERE end_date IS NULL';
    final upgradedSchema = schema.trim().replaceFirst(
      RegExp(r'\)$'),
      ', deleted_at INTEGER)',
    );
    final currentEntrySchema = upgradedSchema.replaceFirst(
      RegExp(r'\)$'), ', state_label TEXT)');
    final previousInsightSchema = insightSchema.trim().replaceFirst(
      RegExp(r'\)$'), ', state_label TEXT)');
    final currentInsightSchema = previousInsightSchema.replaceFirst(
      RegExp(r'\)$'), ', period_label TEXT)');
    Future<void> validate(DatabaseExecutor db, String expected) async {
      final tables = await db.rawQuery(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entries'",
      );
      if (tables.length != 1 || tables.single['sql'] != expected) {
        throw StateError('Incompatible entries schema');
      }
    }

    final db = await openDatabase(
      databasePath ?? path.join(await getDatabasesPath(), 'entries.db'),
      version: 7,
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
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion == 1) {
          await validate(db, schema.trim());
          await db.execute('ALTER TABLE entries ADD COLUMN deleted_at INTEGER');
          await db.execute(tombstoneSchema);
        } else {
          await validate(db, oldVersion < 4 ? upgradedSchema : currentEntrySchema);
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
          if (insights.length != 1 || insights.single['sql'] !=
              (oldVersion < 4 ? insightSchema.trim() : previousInsightSchema)) {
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
          if (periods.length != 1 || periods.single['sql'] != legacyPeriodSchema.trim()) {
            throw StateError('Incompatible periods schema');
          }
          await db.execute('ALTER TABLE state_periods RENAME TO state_periods_legacy');
          await db.execute(periodSchema);
          await db.execute('INSERT INTO state_periods SELECT * FROM state_periods_legacy');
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
          if (periods.length != 1 || periods.single['sql'] != periodSchema.trim() ||
              indexes.length != 1 || indexes.single['sql'] != periodIndex) {
            throw StateError('Incompatible periods schema or index');
          }
        }
        if (oldVersion < 6) await db.execute(periodIndex);
        await db.execute('ALTER TABLE insights ADD COLUMN period_label TEXT');
      },
      onOpen: (db) async {
        await validate(db, currentEntrySchema);
        final tables = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'entry_tombstones'",
        );
        if (tables.length != 1 || tables.single['sql'] != tombstoneSchema) {
          throw StateError('Incompatible tombstone schema');
        }
        final insights = await db.rawQuery(
          "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'insights'",
        );
        if (insights.length != 1 || insights.single['sql'] != currentInsightSchema) {
          throw StateError('Incompatible insights schema');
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
      },
    );
    return EntryRepository._(db, now ?? DateTime.now);
  }

  static String _calendarDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Map<String, Object?> _periodValues(DateTime start, DateTime? end, StateLabel label) {
    final startDate = _calendarDate(start);
    final endDate = end == null ? null : _calendarDate(end);
    if (endDate != null && startDate.compareTo(endDate) > 0) {
      throw ArgumentError('Period start must not be after end');
    }
    return {'start_date': startDate, 'end_date': endDate, 'state_label': label.name};
  }

  StatePeriod _periodFromRow(Map<String, Object?> row) => StatePeriod(
    id: row['id'] as int,
    start: DateTime.parse(row['start_date'] as String),
    end: row['end_date'] == null ? null : DateTime.parse(row['end_date'] as String),
    label: StateLabel.values.byName(row['state_label'] as String),
  );

  Future<void> _checkPeriod(DatabaseExecutor db, String start, String? end, {int? excludeId}) async {
    final rows = await db.rawQuery('''
      SELECT id FROM state_periods
      WHERE (? IS NULL OR id != ?)
        AND (? IS NULL OR start_date <= ?)
        AND (end_date IS NULL OR end_date >= ?)
      LIMIT 1
    ''', [excludeId, excludeId, end, end, start]);
    if (rows.isNotEmpty) throw const PeriodConflict();
  }

  void _checkNotFuture(DateTime date) {
    if (_calendarDate(date).compareTo(_calendarDate(_now().toLocal())) > 0) {
      throw const PeriodConflict();
    }
  }

  Future<StatePeriod> _currentPeriod(DatabaseExecutor db, int id) async {
    final rows = await db.query('state_periods',
        where: 'id = ? AND end_date IS NULL', whereArgs: [id], limit: 1);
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
    final rows = await _database.query('state_periods', where: 'end_date IS NULL', limit: 1);
    return rows.isEmpty ? null : _periodFromRow(rows.single);
  }

  @override
  Future<DateTime?> readSuggestedPeriodStart(StateLabel label, DateTime today) async {
    final end = DateTime(today.year, today.month, today.day);
    final rows = await _database.rawQuery('''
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
    ''', [
      for (var i = 0; i < 7; i++)
        _calendarDate(DateTime(end.year, end.month, end.day - i)),
      _calendarDate(end),
    ]);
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
  Future<void> createPeriod(DateTime start, DateTime end, StateLabel label) async {
    final values = _periodValues(start, end, label);
    await _database.transaction((txn) async {
      await _checkPeriod(txn, values['start_date'] as String, values['end_date'] as String);
      await txn.insert('state_periods', values);
    });
  }

  @override
  Future<void> updatePeriod(int id, DateTime start, DateTime end, StateLabel label) async {
    final values = _periodValues(start, end, label);
    await _database.transaction((txn) async {
      final rows = await txn.query('state_periods', where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) throw StateError('Period $id is no longer present');
      if (rows.single['start_date'] != values['start_date'] || rows.single['end_date'] != values['end_date']) {
        await _checkPeriod(txn, values['start_date'] as String, values['end_date'] as String, excludeId: id);
      }
      await txn.update('state_periods', values, where: 'id = ?', whereArgs: [id]);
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
  Future<void> switchPeriod(int currentId, DateTime start, StateLabel label) async {
    _checkNotFuture(start);
    await _database.transaction((txn) async {
      final current = await _currentPeriod(txn, currentId);
      final startDate = _calendarDate(start);
      final currentStart = _calendarDate(current.start);
      if (startDate.compareTo(currentStart) < 0) throw const PeriodConflict();
      if (startDate == currentStart) {
        await txn.update('state_periods', {'state_label': label.name},
            where: 'id = ?', whereArgs: [currentId]);
        return;
      }
      await _checkPeriod(txn, startDate, null, excludeId: currentId);
      final previousDay = DateTime(start.year, start.month, start.day - 1);
      await txn.update('state_periods', {'end_date': _calendarDate(previousDay)},
          where: 'id = ?', whereArgs: [currentId]);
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
      await _checkPeriod(txn, _calendarDate(current.start), _calendarDate(end), excludeId: currentId);
      await txn.update('state_periods', {'end_date': _calendarDate(end)},
          where: 'id = ?', whereArgs: [currentId]);
    });
  }

  @override
  Future<void> restorePeriod(StatePeriod period) async {
    final values = _periodValues(period.start, period.end, period.label);
    await _database.transaction((txn) async {
      final existing = await txn.query('state_periods', columns: ['id'],
          where: 'id = ?', whereArgs: [period.id], limit: 1);
      if (existing.isNotEmpty) throw const PeriodConflict();
      await _checkPeriod(txn, values['start_date'] as String, values['end_date'] as String?);
      await txn.insert('state_periods', {'id': period.id, ...values});
    });
  }

  @override
  Future<void> deletePeriod(int id) async {
    final changed = await _database.delete('state_periods', where: 'id = ?', whereArgs: [id]);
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
    entry.validateForCreation();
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
            createdAt: DateTime.fromMicrosecondsSinceEpoch(
              row['created_at'] as int,
              isUtc: true,
            ),
            entry: Entry(
              date: DateTime.parse(row['date'] as String),
              mood: row['mood'] as int,
              energy: row['energy'] as int,
              anxiety: row['anxiety'] as int,
              focus: row['focus'] as int?,
              aggression: row['aggression'] as int?,
              sleepMinutes: row['sleep_minutes'] as int?,
              note: row['note'] as String?,
              stateLabel: row['state_label'] == null ? null : StateLabel.values.byName(row['state_label'] as String),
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
      stateLabel: row['state_label'] == null ? null : StateLabel.values.byName(row['state_label'] as String),
      periodLabel: row['period_label'] == null ? null : StateLabel.values.byName(row['period_label'] as String),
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
    if (draft.advice.isEmpty || draft.advice.any((text) => text.trim().isEmpty)) {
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
    final rows = await _database.rawQuery('''
      WITH labels AS (
        SELECT
          (SELECT state_label FROM entries
           WHERE deleted_at IS NULL AND date = ?
           ORDER BY created_at DESC, id DESC LIMIT 1) AS entry_label,
          (SELECT state_label FROM state_periods
           WHERE end_date IS NULL AND start_date <= ? LIMIT 1) AS period_label
      )
      SELECT insights.* FROM insights, labels
      WHERE deleted_at IS NULL AND (
        (insights.period_label = labels.period_label AND insights.state_label = labels.entry_label)
        OR (insights.period_label = labels.period_label AND insights.state_label IS NULL)
        OR (insights.period_label IS NULL AND insights.state_label = labels.entry_label)
      )
      ORDER BY CASE
        WHEN insights.period_label IS NOT NULL AND insights.state_label IS NOT NULL THEN 0
        WHEN insights.period_label IS NOT NULL THEN 1
        ELSE 2
      END, updated_at DESC, id DESC LIMIT 1
    ''', [_calendarDate(date), _calendarDate(date)]);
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
