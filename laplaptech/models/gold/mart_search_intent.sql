WITH search_events AS (
    SELECT
        event_id,
        event_date,
        event_local_ts,
        session_id,
        user_pseudo_id,
        is_authenticated_user,
        client_device_category,
        search_keyword,
        LEAD(search_keyword) OVER (
            PARTITION BY session_id
            ORDER BY event_local_ts ASC, event_id ASC
        ) AS next_keyword,
        LEAD(event_local_ts) OVER (
            PARTITION BY session_id
            ORDER BY event_local_ts ASC, event_id ASC
        ) AS next_search_ts
    FROM {{ ref('fact_user_events') }}
    WHERE event_name = 'search_for_device'
      AND is_bot = FALSE
      AND search_keyword IS NOT NULL
      AND session_id IS NOT NULL
),
collapsed_searches AS (
    -- Filter out intermediate autocomplete keystrokes (e.g., "lenov" -> "lenovo loq" within 5 seconds)
    SELECT
        event_id AS search_event_id,
        event_date AS search_date,
        event_local_ts AS search_ts,
        session_id,
        user_pseudo_id,
        is_authenticated_user,
        client_device_category,
        search_keyword AS final_search_keyword
    FROM search_events
    WHERE next_keyword IS NULL
       OR DATE_DIFF('second', event_local_ts, next_search_ts) > 5
       OR STRPOS(next_keyword, search_keyword) != 1
),
session_device_clicks AS (
    SELECT
        session_id,
        event_local_ts AS click_ts,
        target_laptop_model_id
    FROM {{ ref('fact_user_events') }}
    WHERE is_bot = FALSE
      AND target_laptop_model_id IS NOT NULL
      AND event_name IN ('pageview', 'select_device_for_comparison', 'add_to_comparison')
)
SELECT
    s.search_event_id,
    s.search_date,
    s.search_ts,
    s.session_id,
    s.user_pseudo_id,
    s.is_authenticated_user,
    s.client_device_category,
    s.final_search_keyword,
    CASE WHEN COUNT(c.target_laptop_model_id) > 0 THEN TRUE ELSE FALSE END AS resulted_in_device_interaction_flag,
    COUNT(DISTINCT c.target_laptop_model_id) AS distinct_devices_clicked_after_search
FROM collapsed_searches AS s
LEFT JOIN session_device_clicks AS c
    ON s.session_id = c.session_id
   AND c.click_ts >= s.search_ts
   AND DATE_DIFF('second', s.search_ts, c.click_ts) <= 300
GROUP BY
    s.search_event_id,
    s.search_date,
    s.search_ts,
    s.session_id,
    s.user_pseudo_id,
    s.is_authenticated_user,
    s.client_device_category,
    s.final_search_keyword