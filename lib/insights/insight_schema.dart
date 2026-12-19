import '../scales/diary_scale.dart';

/// Версия 16: свободный текст инсайта, условия по шкалам, свидетельства
/// применения, скрытия карточек и состояние ротации.
abstract final class InsightSchema {
  /// Таблица v15 до переноса: прежние поля обязательны и не имеют `text`.
  static const baseInsightsTable = '''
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

  static final legacyInsightsTable = baseInsightsTable.trim().replaceFirst(
    RegExp(r'\)$'),
    ', state_label TEXT)',
  );

  static final v15InsightsTable = legacyInsightsTable.replaceFirst(
    RegExp(r'\)$'),
    ', period_label TEXT)',
  );

  /// v16: прежние поля сохраняются как есть, но становятся необязательными
  /// для новых мыслей; текст добавляется отдельной nullable-колонкой.
  static const insightsTable = '''CREATE TABLE insights (
  id INTEGER PRIMARY KEY,
  context TEXT,
  category TEXT CHECK (category IS NULL OR category IN ('productivity', 'coping', 'identity', 'general')),
  advice TEXT,
  identity TEXT,
  entry_id INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted_at INTEGER,
  state_label TEXT,
  period_label TEXT,
  text TEXT,
  CHECK ((context IS NULL AND category IS NULL AND advice IS NULL)
    OR (context IS NOT NULL AND category IS NOT NULL AND advice IS NOT NULL)),
  CHECK ((text IS NOT NULL AND typeof(text) = 'text' AND length(trim(text)) > 0)
    OR context IS NOT NULL)
)''';

  static const conditionsTable = '''CREATE TABLE insight_conditions (
  insight_id INTEGER NOT NULL REFERENCES insights(id) ON DELETE CASCADE,
  scale_id TEXT NOT NULL REFERENCES diary_scales(id) ON DELETE RESTRICT,
  min_value INTEGER NOT NULL CHECK (typeof(min_value) = 'integer' AND min_value BETWEEN 0 AND 10),
  max_value INTEGER NOT NULL CHECK (typeof(max_value) = 'integer' AND max_value BETWEEN 0 AND 10),
  position INTEGER NOT NULL CHECK (typeof(position) = 'integer' AND position >= 0),
  PRIMARY KEY (insight_id, scale_id),
  UNIQUE (insight_id, position),
  CHECK (min_value <= max_value),
  CHECK (scale_id != '$summaryScaleId')
)''';
  static const conditionsScaleIndex =
      'CREATE INDEX insight_conditions_scale_id ON insight_conditions(scale_id)';

  static const helpedEventsTable = '''CREATE TABLE insight_helped_events (
  id INTEGER PRIMARY KEY,
  insight_id INTEGER NOT NULL REFERENCES insights(id) ON DELETE CASCADE,
  helped_at INTEGER NOT NULL CHECK (typeof(helped_at) = 'integer')
)''';
  static const helpedEventsIndex =
      'CREATE INDEX insight_helped_events_insight_id ON insight_helped_events(insight_id, helped_at DESC, id DESC)';

  /// Скрытие одной карточки на локальный день; блок остаётся в dismissals.
  static const cardDismissalsTable = '''CREATE TABLE insight_card_dismissals (
  insight_id INTEGER NOT NULL REFERENCES insights(id) ON DELETE CASCADE,
  day TEXT NOT NULL,
  PRIMARY KEY (insight_id, day)
)''';
  static const cardDismissalsIndex =
      'CREATE INDEX insight_card_dismissals_day ON insight_card_dismissals(day)';

  /// Одна строка на локальный день: мысль, фактически показанная первой.
  static const rotationTable = '''CREATE TABLE insight_rotation (
  day TEXT PRIMARY KEY NOT NULL,
  insight_id INTEGER NOT NULL REFERENCES insights(id) ON DELETE CASCADE
)''';
  static const rotationIndex =
      'CREATE INDEX insight_rotation_insight_id ON insight_rotation(insight_id)';

  static const tableNames = [
    'insights',
    'insight_conditions',
    'insight_helped_events',
    'insight_card_dismissals',
    'insight_rotation',
  ];

  /// Таблицы и индексы, создаваемые после таблицы insights и каталога шкал.
  static const schemaObjects = <({String type, String name, String sql})>[
    (type: 'table', name: 'insight_conditions', sql: conditionsTable),
    (
      type: 'index',
      name: 'insight_conditions_scale_id',
      sql: conditionsScaleIndex,
    ),
    (type: 'table', name: 'insight_helped_events', sql: helpedEventsTable),
    (
      type: 'index',
      name: 'insight_helped_events_insight_id',
      sql: helpedEventsIndex,
    ),
    (type: 'table', name: 'insight_card_dismissals', sql: cardDismissalsTable),
    (
      type: 'index',
      name: 'insight_card_dismissals_day',
      sql: cardDismissalsIndex,
    ),
    (type: 'table', name: 'insight_rotation', sql: rotationTable),
    (type: 'index', name: 'insight_rotation_insight_id', sql: rotationIndex),
  ];
}
