-- Falhas por área, motivo e versão nos últimos 30 dias.
SELECT
  (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'category') AS area,
  (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'reason') AS reason,
  (SELECT value.string_value FROM UNNEST(user_properties) WHERE key = 'app_version') AS version,
  COUNT(*) AS events, COUNT(DISTINCT user_pseudo_id) AS users
FROM `harbofly.analytics_548454416.events_*`
WHERE event_name = 'failure'
  AND _TABLE_SUFFIX >= FORMAT_DATE('%Y%m%d', DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY))
  AND IFNULL((SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'env'), 'prod') = 'prod'
GROUP BY area, reason, version ORDER BY users DESC, events DESC;
