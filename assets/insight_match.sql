-- Visible exact matches for the latest active actual entry.
-- Binds: ?1 local day yyyy-MM-dd (hides), ?2 current UTC epoch seconds.
-- Returns one column: insight_id. Read-only; no text, rotation or writes.
WITH latest AS (
  SELECT
    e.id,
    e.event_minute_of_day,
    CAST(strftime(
      '%s',
      e.date || ' ' ||
        printf('%02d:%02d:00', e.event_minute_of_day / 60, e.event_minute_of_day % 60),
      'utc'
    ) AS INTEGER) AS event_at
  FROM entries e
  WHERE e.deleted_at IS NULL
  ORDER BY e.date DESC, e.event_minute_of_day DESC, e.created_at DESC, e.id DESC
  LIMIT 1
),
actual AS (
  SELECT id
  FROM latest
  WHERE event_minute_of_day IS NOT NULL
    AND event_at IS NOT NULL
    AND CAST(?2 AS INTEGER) >= event_at
    AND CAST(?2 AS INTEGER) - event_at < 86400
)
SELECT i.id AS insight_id
FROM insights i
JOIN actual a
WHERE i.deleted_at IS NULL
  AND EXISTS (
    SELECT 1 FROM insight_conditions c WHERE c.insight_id = i.id
  )
  AND NOT EXISTS (
    SELECT 1 FROM insight_conditions c
    WHERE c.insight_id = i.id
      AND NOT EXISTS (
        SELECT 1 FROM entry_ratings r
        WHERE r.entry_id = a.id
          AND r.scale_id = c.scale_id
          AND r.value BETWEEN c.min_value AND c.max_value
      )
  )
  AND NOT EXISTS (
    SELECT 1 FROM dismissals d WHERE d.day = ?1
  )
  AND NOT EXISTS (
    SELECT 1 FROM insight_card_dismissals h
    WHERE h.insight_id = i.id AND h.day = ?1
  )
ORDER BY i.id ASC
