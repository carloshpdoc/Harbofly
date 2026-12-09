-- % de usuários com cada ajuste ligado (propriedades de usuário, 1.18.0+),
-- últimos 30 dias, estado mais recente de cada usuário.
WITH last_props AS (
  SELECT user_pseudo_id AS u, up.key, -- O GA4 grava "1"/"0" como número: ler texto ou número.
    ARRAY_AGG(COALESCE(up.value.string_value, CAST(up.value.int_value AS STRING),
                       CAST(up.value.double_value AS STRING)) ORDER BY event_timestamp DESC LIMIT 1)[OFFSET(0)] AS v
  FROM `harbofly.analytics_548454416.events_*`, UNNEST(user_properties) AS up
  WHERE _TABLE_SUFFIX >= FORMAT_DATE('%Y%m%d', DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY))
    AND up.key IN ('autoclean', 'notify', 'login_item', 'wt_reminder', 'account', 'notif_perm', 'full_disk_access')
    AND IFNULL((SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'env'), 'prod') = 'prod'
  GROUP BY u, up.key
)
SELECT key, v AS value, COUNT(*) AS users,
  ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY key)) AS pct
FROM last_props GROUP BY key, v ORDER BY key, users DESC;
