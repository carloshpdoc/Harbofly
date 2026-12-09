# Consultas do analytics (BigQuery, export do GA4)

Projeto `harbofly`, dataset `analytics_548454416` (app). Rodar com:

    bq query --project_id=harbofly --use_legacy_sql=false --format=pretty < arquivo.sql

Regras comuns:
- Produção = `env = 'prod'` ou sem `env` (versões antes da 1.18.0 não mandavam).
- Uso humano: a partir da 1.18.0, `daily_active.human = '1'` ou `ui_opened`; antes,
  eventos que só existem com alguém na tela (`pane_duration`, `delete_clicked`,
  `feature_used`, `ui_changed`, `info_action`). Scan de fundo NÃO é uso.
- Números de antes e depois da 1.18.0 não são comparáveis em volume de eventos
  (scan de fundo e cache_present passaram a ser rarefeitos).
