-- Retenção semanal por coorte (semana do 1º evento), contando só uso humano.
WITH ev AS (
  SELECT user_pseudo_id AS u, DATE(TIMESTAMP_MICROS(event_timestamp), 'America/Sao_Paulo') AS d, event_name,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'env') AS env,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'human') AS human
  FROM `harbofly.analytics_548454416.events_*`
),
prod AS (SELECT * FROM ev WHERE env IS NULL OR env = 'prod'),
first_seen AS (SELECT u, DATE_TRUNC(MIN(d), WEEK(MONDAY)) AS cohort FROM prod GROUP BY u),
human AS (
  SELECT DISTINCT u, DATE_TRUNC(d, WEEK(MONDAY)) AS wk FROM prod
  WHERE event_name IN ('ui_opened', 'pane_duration', 'delete_clicked', 'feature_used', 'ui_changed', 'info_action')
     OR (event_name = 'daily_active' AND human = '1')
)
SELECT f.cohort, COUNT(DISTINCT f.u) AS cohort_users,
  COUNT(DISTINCT IF(DATE_DIFF(h.wk, f.cohort, WEEK) = 1, h.u, NULL)) AS w1,
  COUNT(DISTINCT IF(DATE_DIFF(h.wk, f.cohort, WEEK) = 2, h.u, NULL)) AS w2,
  COUNT(DISTINCT IF(DATE_DIFF(h.wk, f.cohort, WEEK) = 4, h.u, NULL)) AS w4,
  COUNT(DISTINCT IF(DATE_DIFF(h.wk, f.cohort, WEEK) >= 8, h.u, NULL)) AS w8_plus
FROM first_seen f LEFT JOIN human h USING (u)
GROUP BY f.cohort ORDER BY f.cohort;
