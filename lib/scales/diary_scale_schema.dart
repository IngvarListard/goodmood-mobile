import 'diary_scale.dart';

abstract final class DiaryScaleSchema {
  static const version = 14;
  static final _customId = RegExp(r'^custom-[0-9a-f]{32}$');

  static bool isOpaqueColor(Object? color) =>
      color is int && color >= 0xff000000 && color <= 0xffffffff;

  static bool isValidDefinitionRow(Map<String, Object?> row) {
    final id = row['id'];
    final name = row['name'];
    final position = row['position'];
    if (id is! String) return false;
    final builtin = builtinDiaryScaleIds.contains(id);
    return (builtin || _customId.hasMatch(id)) &&
        (name == null
            ? builtin
            : name is String &&
                  name.isNotEmpty &&
                  name == name.trim() &&
                  !name.contains('\u0000')) &&
        isOpaqueColor(row['color']) &&
        ScaleMarker.values.any((marker) => marker.name == row['marker']) &&
        ScaleContribution.values.any(
          (contribution) => contribution.name == row['contribution'],
        ) &&
        _isFlag(row['is_required']) &&
        _isFlag(row['is_enabled']) &&
        position is int &&
        position >= 0;
  }

  /// Закреплённая строка «Состояния»: имя, вклад, обязательность,
  /// отключение и позиция недоступны для правки (D49).
  static bool isValidSummaryRow(Map<String, Object?> row) =>
      row['id'] == summaryScaleId &&
      row['name'] == null &&
      row['is_required'] == 0 &&
      row['is_enabled'] == 1 &&
      row['contribution'] == ScaleContribution.none.name &&
      row['position'] == -1 &&
      isOpaqueColor(row['color']) &&
      ScaleMarker.values.any((marker) => marker.name == row['marker']);

  static bool _isFlag(Object? value) =>
      value is int && (value == 0 || value == 1);

  static const _builtinIds =
      "'mood', 'energy', 'anxiety', 'focus', 'aggression'";
  static const _colors = [
    0xff3a7045,
    0xffa35d02,
    0xff89529b,
    0xff246b89,
    0xffa84343,
  ];
  static const _markers = ['circle', 'triangle', 'square', 'diamond', 'circle'];
  static const _contributions = [
    'direct',
    'direct',
    'reverse',
    'direct',
    'reverse',
  ];

  /// Производный ряд «Состояние» с начальным оформлением; позиция -1
  /// закрепляет его первым в порядке каталога.
  static final summaryRow = Map<String, Object?>.unmodifiable({
    'id': summaryScaleId,
    'name': null,
    'is_required': 0,
    'color': 0xff315c39,
    'marker': 'circle',
    'contribution': 'none',
    'is_enabled': 1,
    'position': -1,
  });

  static final starterRows = List<Map<String, Object?>>.unmodifiable([
    summaryRow,
    for (var i = 0; i < builtinDiaryScaleIds.length; i++)
      Map<String, Object?>.unmodifiable({
        'id': builtinDiaryScaleIds[i],
        'name': null,
        'is_required': i < 3 ? 1 : 0,
        'color': _colors[i],
        'marker': _markers[i],
        'contribution': _contributions[i],
        'is_enabled': 1,
        'position': i,
      }),
  ]);

  /// Определение каталога v13: CHECK-ограничения отвергают строку «overall».
  /// Миграция v13 → v14 сверяет этот текст до пересборки таблицы.
  static const previousDiaryScalesTable =
      '''
    CREATE TABLE diary_scales (
      id TEXT PRIMARY KEY NOT NULL CHECK (id IN ($_builtinIds) OR (
        length(id) = 39 AND substr(id, 1, 7) = 'custom-'
        AND substr(id, 8) NOT GLOB '*[^0-9a-f]*'
      )),
      name TEXT CHECK ((name IS NULL AND id IN ($_builtinIds)) OR (
        typeof(name) = 'text' AND length(trim(name)) > 0
        AND instr(name, char(0)) = 0
      )),
      is_required INTEGER NOT NULL CHECK (is_required IN (0, 1)),
      color INTEGER NOT NULL CHECK (typeof(color) = 'integer' AND color BETWEEN 4278190080 AND 4294967295),
      marker TEXT NOT NULL CHECK (marker IN ('circle', 'triangle', 'square', 'diamond')),
      contribution TEXT NOT NULL CHECK (contribution IN ('direct', 'reverse', 'none')),
      is_enabled INTEGER NOT NULL CHECK (is_enabled IN (0, 1)),
      position INTEGER NOT NULL CHECK (typeof(position) = 'integer' AND position >= 0)
    )
  ''';

  static const diaryScalesTable =
      '''
    CREATE TABLE diary_scales (
      id TEXT PRIMARY KEY NOT NULL CHECK (id IN ($_builtinIds, '$summaryScaleId') OR (
        length(id) = 39 AND substr(id, 1, 7) = 'custom-'
        AND substr(id, 8) NOT GLOB '*[^0-9a-f]*'
      )),
      name TEXT CHECK ((name IS NULL AND id IN ($_builtinIds, '$summaryScaleId')) OR (
        typeof(name) = 'text' AND length(trim(name)) > 0
        AND instr(name, char(0)) = 0
      )),
      is_required INTEGER NOT NULL CHECK (is_required IN (0, 1)),
      color INTEGER NOT NULL CHECK (typeof(color) = 'integer' AND color BETWEEN 4278190080 AND 4294967295),
      marker TEXT NOT NULL CHECK (marker IN ('circle', 'triangle', 'square', 'diamond')),
      contribution TEXT NOT NULL CHECK (contribution IN ('direct', 'reverse', 'none')),
      is_enabled INTEGER NOT NULL CHECK (is_enabled IN (0, 1)),
      position INTEGER NOT NULL CHECK (typeof(position) = 'integer' AND (
        (id = '$summaryScaleId' AND position = -1) OR
        (id != '$summaryScaleId' AND position >= 0)
      )),
      CHECK (id != '$summaryScaleId' OR (
        name IS NULL AND is_required = 0 AND contribution = 'none' AND is_enabled = 1
      ))
    )
  ''';

  static const entryRatingsTable = '''
    CREATE TABLE entry_ratings (
      entry_id INTEGER NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
      scale_id TEXT NOT NULL REFERENCES diary_scales(id) ON DELETE RESTRICT,
      value INTEGER NOT NULL CHECK (typeof(value) = 'integer' AND value BETWEEN 0 AND 10),
      PRIMARY KEY (entry_id, scale_id)
    )
  ''';

  static const entryRatingsIndex =
      'CREATE INDEX entry_ratings_scale_id ON entry_ratings(scale_id)';

  static const hiddenSeriesTable =
      'CREATE TABLE hidden_series (scale_id TEXT PRIMARY KEY NOT NULL)';

  static const previousHiddenSeriesInsertTrigger =
      '''
    CREATE TRIGGER hidden_series_insert BEFORE INSERT ON hidden_series
    WHEN NEW.scale_id != '$summaryScaleId' AND NOT EXISTS (
      SELECT 1 FROM diary_scales WHERE id = NEW.scale_id
    ) BEGIN
      SELECT RAISE(ABORT, 'Unknown series');
    END
  ''';

  static const hiddenSeriesInsertTrigger =
      '''
    CREATE TRIGGER hidden_series_insert BEFORE INSERT ON hidden_series
    WHEN NEW.scale_id NOT IN ('$summaryScaleId', '$sleepSeriesId') AND NOT EXISTS (
      SELECT 1 FROM diary_scales WHERE id = NEW.scale_id
    ) BEGIN
      SELECT RAISE(ABORT, 'Unknown series');
    END
  ''';

  static const tableStatements = [
    diaryScalesTable,
    entryRatingsTable,
    entryRatingsIndex,
    hiddenSeriesTable,
  ];
}
