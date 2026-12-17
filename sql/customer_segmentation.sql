-- =====================================================================
-- Customer segmentation for a new feature rollout
-- Active users (last 30 days) -> high-value (top 20% by net spend, last 365 days)
-- -> preference trends with lift vs. all active users
--
-- Standard SQL: CTEs, window functions (CUME_DIST, SUM OVER), CASE WHEN, UNION ALL.
-- Date functions use SQLite syntax. Tested in notebooks/03_customer_segmentation_query.ipynb
-- =====================================================================

-- ---------------------------------------------------------------------
-- Recommended indexes (run once)
-- ---------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_ua_last_login ON user_activity(last_login_date, user_id, account_type, feature_usage_count);
CREATE INDEX IF NOT EXISTS idx_tx_user_date  ON transactions(user_id, transaction_date, amount);   -- covering index
CREATE UNIQUE INDEX IF NOT EXISTS idx_up_user ON user_preferences(user_id);

-- ---------------------------------------------------------------------
-- Query 1: list of high-value active customers with their preferences
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT '2026-12-16' AS as_of_date, 30 AS active_days, 365 AS spend_days, 0.20 AS top_share
),
active_users AS (
    SELECT ua.user_id, ua.account_type, ua.feature_usage_count, ua.last_login_date
    FROM user_activity ua CROSS JOIN params p
    WHERE ua.last_login_date >= date(p.as_of_date, '-' || p.active_days || ' days')
      AND ua.last_login_date <= p.as_of_date
),
user_spend AS (
    SELECT t.user_id, SUM(t.amount) AS total_spend, COUNT(*) AS txn_count,
           MAX(t.transaction_date) AS last_txn_at
    FROM params p
    CROSS JOIN active_users a                         -- start from the small active set
    CROSS JOIN transactions t ON t.user_id = a.user_id -- then index lookup per user
    WHERE t.transaction_date >= date(p.as_of_date, '-' || p.spend_days || ' days')
      AND t.transaction_date <  date(p.as_of_date, '+1 day')
    GROUP BY t.user_id
    HAVING SUM(t.amount) > 0
),
ranked AS (
    SELECT us.*, CUME_DIST() OVER (ORDER BY us.total_spend DESC) AS spend_cume_dist
    FROM user_spend us
),
high_value AS (
    SELECT r.* FROM ranked r CROSS JOIN params p WHERE r.spend_cume_dist <= p.top_share
),
segmented AS (
    SELECT a.user_id, a.account_type, a.feature_usage_count,
           CASE WHEN hv.user_id IS NOT NULL THEN 1 ELSE 0 END AS is_high_value,
           hv.total_spend, hv.txn_count, hv.spend_cume_dist,
           COALESCE(up.communication_preference, 'not set') AS communication_preference,
           COALESCE(up.interface_theme, 'not set')          AS interface_theme,
           COALESCE(up.notification_settings, 'not set')    AS notification_settings
    FROM active_users a
    LEFT JOIN high_value hv       ON hv.user_id = a.user_id
    LEFT JOIN user_preferences up ON up.user_id = a.user_id
)

SELECT user_id, account_type, feature_usage_count, ROUND(total_spend, 2) AS total_spend,
       txn_count, ROUND(spend_cume_dist, 4) AS spend_cume_dist,
       communication_preference, interface_theme, notification_settings
FROM segmented WHERE is_high_value = 1 ORDER BY total_spend DESC;

-- ---------------------------------------------------------------------
-- Query 2: preference trends (high-value vs. all active users, with lift)
-- ---------------------------------------------------------------------
WITH params AS (
    SELECT '2026-12-16' AS as_of_date, 30 AS active_days, 365 AS spend_days, 0.20 AS top_share
),
active_users AS (
    SELECT ua.user_id, ua.account_type, ua.feature_usage_count, ua.last_login_date
    FROM user_activity ua CROSS JOIN params p
    WHERE ua.last_login_date >= date(p.as_of_date, '-' || p.active_days || ' days')
      AND ua.last_login_date <= p.as_of_date
),
user_spend AS (
    SELECT t.user_id, SUM(t.amount) AS total_spend, COUNT(*) AS txn_count,
           MAX(t.transaction_date) AS last_txn_at
    FROM params p
    CROSS JOIN active_users a                         -- start from the small active set
    CROSS JOIN transactions t ON t.user_id = a.user_id -- then index lookup per user
    WHERE t.transaction_date >= date(p.as_of_date, '-' || p.spend_days || ' days')
      AND t.transaction_date <  date(p.as_of_date, '+1 day')
    GROUP BY t.user_id
    HAVING SUM(t.amount) > 0
),
ranked AS (
    SELECT us.*, CUME_DIST() OVER (ORDER BY us.total_spend DESC) AS spend_cume_dist
    FROM user_spend us
),
high_value AS (
    SELECT r.* FROM ranked r CROSS JOIN params p WHERE r.spend_cume_dist <= p.top_share
),
segmented AS (
    SELECT a.user_id, a.account_type, a.feature_usage_count,
           CASE WHEN hv.user_id IS NOT NULL THEN 1 ELSE 0 END AS is_high_value,
           hv.total_spend, hv.txn_count, hv.spend_cume_dist,
           COALESCE(up.communication_preference, 'not set') AS communication_preference,
           COALESCE(up.interface_theme, 'not set')          AS interface_theme,
           COALESCE(up.notification_settings, 'not set')    AS notification_settings
    FROM active_users a
    LEFT JOIN high_value hv       ON hv.user_id = a.user_id
    LEFT JOIN user_preferences up ON up.user_id = a.user_id
)
,
pref_long AS (
    SELECT is_high_value, 'communication_preference' AS preference, communication_preference AS value FROM segmented
    UNION ALL SELECT is_high_value, 'interface_theme', interface_theme FROM segmented
    UNION ALL SELECT is_high_value, 'notification_settings', notification_settings FROM segmented
),
pref_counts AS (
    SELECT preference, value,
           SUM(CASE WHEN is_high_value = 1 THEN 1 ELSE 0 END) AS high_value_users,
           COUNT(*) AS active_users
    FROM pref_long GROUP BY preference, value
)
SELECT preference, value, high_value_users,
       ROUND(100.0 * high_value_users / NULLIF(SUM(high_value_users) OVER w, 0), 1) AS high_value_pct,
       active_users,
       ROUND(100.0 * active_users / SUM(active_users) OVER w, 1) AS active_pct,
       ROUND((1.0 * high_value_users / NULLIF(SUM(high_value_users) OVER w, 0))
           / NULLIF(1.0 * active_users / SUM(active_users) OVER w, 0), 2) AS lift
FROM pref_counts
WINDOW w AS (PARTITION BY preference)
ORDER BY preference, lift DESC;
