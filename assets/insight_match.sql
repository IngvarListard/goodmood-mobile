WITH labels AS (
  SELECT
    (SELECT state_label FROM entries
     WHERE deleted_at IS NULL AND date = ?
     ORDER BY created_at DESC, id DESC LIMIT 1) AS entry_label,
    (SELECT state_label FROM state_periods
     WHERE end_date IS NULL AND start_date <= ? LIMIT 1) AS period_label
), matched_insight AS (
  SELECT insights.id FROM insights, labels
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
)
