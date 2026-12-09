-- Funil de ativação por mês de instalação: instalou → 1º scan → 1ª limpeza,
-- e mediana de horas até a 1ª limpeza.
WITH ev AS (
  SELECT user_pseudo_id AS u, TIMESTAMP_MICROS(event_timestamp) AS t, event_name,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'env') AS env
  FROM `harbofly.analytics_548454416.events_*`
),
prod AS (SELECT * FROM ev WHERE env IS NULL OR env = 'prod'),
per_user AS (
  SELECT u,
    MIN(IF(event_name = 'app_first_launch', t, NULL)) AS installed,
    MIN(IF(event_name = 'scan_first', t, NULL)) AS first_scan,
    MIN(IF(event_name IN ('first_cleanup', 'delete_confirmed', 'duplicates_deleted'), t, NULL)) AS first_clean
  FROM prod GROUP BY u
)
SELECT FORMAT_TIMESTAMP('%Y-%m', installed) AS month, COUNT(*) AS installed,
  COUNTIF(first_scan IS NOT NULL) AS scanned,
  COUNTIF(first_clean IS NOT NULL) AS cleaned,
  ROUND(100 * COUNTIF(first_clean IS NOT NULL) / COUNT(*)) AS pct_cleaned,
  APPROX_QUANTILES(TIMESTAMP_DIFF(first_clean, installed, MINUTE) / 60, 2)[OFFSET(1)] AS median_hours_to_clean
FROM per_user WHERE installed IS NOT NULL
GROUP BY month ORDER BY month;
