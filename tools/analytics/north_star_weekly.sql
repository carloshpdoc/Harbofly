-- North Star: instalações com ≥1 limpeza bem-sucedida na semana (manual ou
-- automática) e GB liberados. trigger só existe a partir da 1.18.0.
WITH ev AS (
  SELECT user_pseudo_id AS u, DATE_TRUNC(DATE(TIMESTAMP_MICROS(event_timestamp), 'America/Sao_Paulo'), WEEK(MONDAY)) AS wk,
    event_name,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'env') AS env,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'trigger') AS trig,
    (SELECT COALESCE(value.double_value, value.float_value, value.int_value) FROM UNNEST(event_params) WHERE key = 'gb') AS gb
  FROM `harbofly.analytics_548454416.events_*`
  WHERE event_name IN ('delete_confirmed', 'duplicates_deleted', 'autoclean_ran')
)
SELECT wk, COUNT(DISTINCT u) AS users_with_cleanup,
  COUNT(DISTINCT IF(trig = 'auto' OR event_name = 'autoclean_ran', u, NULL)) AS users_auto,
  ROUND(SUM(IF(event_name != 'autoclean_ran', gb, 0)), 1) AS gb_freed
FROM ev WHERE (env IS NULL OR env = 'prod')
GROUP BY wk ORDER BY wk;
