import 'package:sqflite/sqflite.dart';

import 'diary_scale.dart';
import 'diary_scale_schema.dart';

class DiaryScaleCatalogException implements Exception {
  const DiaryScaleCatalogException(this.code);

  final String code;

  @override
  String toString() => 'DiaryScaleCatalogException: $code';
}

abstract interface class DiaryScaleCatalog {
  Future<List<DiaryScale>> readAll();
  Future<String> create(DiaryScaleDraft draft);
  Future<void> update(String id, DiaryScaleDraft draft);
  Future<void> setEnabled(String id, bool enabled);
  Future<void> reorder(List<String> enabledIds);
  Future<Set<String>> readHiddenSeries();
  Future<void> setSeriesVisible(String id, bool visible);
}

class SqliteDiaryScaleCatalog implements DiaryScaleCatalog {
  const SqliteDiaryScaleCatalog(this._db);

  final Database _db;

  static Future<List<DiaryScale>> readDefinitions(DatabaseExecutor db) async {
    final rows = await db.query('diary_scales', orderBy: 'position, id');
    return [
      for (final row in rows)
        DiaryScale(
          id: row['id'] as String,
          name: row['name'] as String?,
          isRequired: row['is_required'] == 1,
          color: row['color'] as int,
          marker: ScaleMarker.values.byName(row['marker'] as String),
          contribution: ScaleContribution.values.byName(
            row['contribution'] as String,
          ),
          isEnabled: row['is_enabled'] == 1,
          position: row['position'] as int,
        ),
    ];
  }

  @override
  Future<List<DiaryScale>> readAll() => readDefinitions(_db);

  Map<String, Object?> _draftValues(String id, DiaryScaleDraft draft) {
    final name = draft.name?.trim();
    if (name == null
        ? !builtinDiaryScaleIds.contains(id) && id != summaryScaleId
        : name.isEmpty || name.contains('\u0000')) {
      throw const DiaryScaleCatalogException('name');
    }
    if (!DiaryScaleSchema.isOpaqueColor(draft.color)) {
      throw const DiaryScaleCatalogException('color');
    }
    return {
      'name': name,
      'is_required': draft.isRequired ? 1 : 0,
      'color': draft.color,
      'marker': draft.marker.name,
      'contribution': draft.contribution.name,
    };
  }

  @override
  Future<String> create(DiaryScaleDraft draft) => _db.transaction((txn) async {
    final id =
        (await txn.rawQuery(
              "SELECT 'custom-' || lower(hex(randomblob(16))) AS id",
            )).single['id']
            as String;
    final values = _draftValues(id, draft);
    final maximum = Sqflite.firstIntValue(
      await txn.rawQuery('SELECT MAX(position) FROM diary_scales'),
    );
    final int position;
    if (maximum == 9223372036854775807) {
      // A restored catalogue can use sparse positions up to SQLite's limit.
      final scales = await readDefinitions(txn);
      await _writeOrder(txn, scales.map((scale) => scale.id));
      position = scales.length;
    } else {
      position = (maximum ?? -1) + 1;
    }
    await txn.insert('diary_scales', {
      'id': id,
      ...values,
      'is_enabled': 1,
      'position': position,
    });
    return id;
  });

  Future<void> _update(String id, Map<String, Object?> values) async {
    final changed = await _db.update(
      'diary_scales',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed != 1) throw const DiaryScaleCatalogException('not_found');
  }

  @override
  Future<void> update(String id, DiaryScaleDraft draft) async {
    if (id == summaryScaleId) {
      // Для закреплённой строки доступны только цвет и маркер (D49).
      if (draft.name != null ||
          draft.isRequired ||
          draft.contribution != ScaleContribution.none) {
        throw const DiaryScaleCatalogException('summary');
      }
    }
    return _update(id, _draftValues(id, draft));
  }

  @override
  Future<void> setEnabled(String id, bool enabled) async {
    if (id == summaryScaleId) {
      // Производный ряд нельзя отключить или удалить (D49).
      throw const DiaryScaleCatalogException('summary');
    }
    return _update(id, {'is_enabled': enabled ? 1 : 0});
  }

  Future<void> _writeOrder(Transaction txn, Iterable<String> ids) async {
    final batch = txn.batch();
    var position = 0;
    for (final id in ids) {
      batch.update(
        'diary_scales',
        {'position': position++},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> reorder(List<String> enabledIds) {
    final order = List<String>.of(enabledIds);
    return _db.transaction((txn) async {
      final scales = await readDefinitions(txn);
      // Закреплённая строка «Состояния» не участвует в ручном порядке.
      final ordinary = scales
          .where((scale) => scale.id != summaryScaleId)
          .toList();
      final enabled = {
        for (final scale in ordinary)
          if (scale.isEnabled) scale.id,
      };
      if (order.length != enabled.length ||
          !order.every((id) => enabled.remove(id))) {
        throw const DiaryScaleCatalogException('order');
      }
      var next = 0;
      await _writeOrder(
        txn,
        ordinary.map((scale) => scale.isEnabled ? order[next++] : scale.id),
      );
    });
  }

  @override
  Future<Set<String>> readHiddenSeries() async => {
    for (final row in await _db.query('hidden_series'))
      row['scale_id'] as String,
  };

  @override
  Future<void> setSeriesVisible(String id, bool visible) => _db.transaction((
    txn,
  ) async {
    if (id != summaryScaleId && id != sleepSeriesId) {
      final matches = await txn.query(
        'diary_scales',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [id],
      );
      if (matches.isEmpty) throw const DiaryScaleCatalogException('not_found');
    }
    if (visible) {
      await txn.delete('hidden_series', where: 'scale_id = ?', whereArgs: [id]);
    } else {
      await txn.insert('hidden_series', {
        'scale_id': id,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  });
}
