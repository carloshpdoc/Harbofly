-- Adoção de versão: usuários por versão nos últimos 7 dias.
SELECT (SELECT value.string_value FROM UNNEST(user_properties) WHERE key = 'app_version') AS version,
  COUNT(DISTINCT user_pseudo_id) AS users
FROM `harbofly.analytics_548454416.events_*`
WHERE _TABLE_SUFFIX >= FORMAT_DATE('%Y%m%d', DATE_SUB(CURRENT_DATE(), INTERVAL 7 DAY))
  AND IFNULL((SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'env'), 'prod') = 'prod'
GROUP BY version ORDER BY users DESC;
