WITH ordered_events AS (
    SELECT
        session_id,
        event_id,
        event_date,
        event_local_ts,
        user_id,
        user_pseudo_id,
        is_authenticated_user,
        event_name,
        page_name,
        target_laptop_model_id,
        pagination_page,
        os_name,
        client_device_category,
        is_bot,
        FIRST_VALUE(page_name) IGNORE NULLS OVER (
            PARTITION BY session_id
            ORDER BY event_local_ts ASC, event_id ASC
        ) AS entry_page,
        FIRST_VALUE(page_name) IGNORE NULLS OVER (
            PARTITION BY session_id
            ORDER BY event_local_ts DESC, event_id DESC
        ) AS exit_page
    FROM {{ ref('fact_user_events') }}
    WHERE session_id IS NOT NULL
)
SELECT
    session_id,
    MIN(event_date) AS session_date,
    ARBITRARY(user_pseudo_id) AS user_pseudo_id,
    MAX(user_id) AS user_id,
    MAX(is_authenticated_user) AS is_authenticated_user,
    ARBITRARY(client_device_category) AS client_device_category,
    ARBITRARY(os_name) AS os_name,
    MAX(is_bot) AS is_bot,

    MIN(event_local_ts) AS session_start_ts,
    MAX(event_local_ts) AS session_end_ts,
    DATE_DIFF('second', MIN(event_local_ts), MAX(event_local_ts)) AS session_duration_seconds,

    COUNT(*) AS total_events,
    COUNT_IF(event_name = 'pageview') AS pageview_count,
    COUNT(DISTINCT target_laptop_model_id) AS distinct_laptops_interacted,
    COUNT_IF(event_name = 'search_for_device') AS search_events_count,
    COUNT_IF(event_name IN ('add_to_comparison', 'select_device_for_comparison', 'comparison_chart_sort_selection', 'comparison_chart_geekbench_version_selection')) AS comparison_events_count,
    COALESCE(MAX(pagination_page), 1) AS max_pagination_page,

    -- Funnel Stage Flags
    CASE WHEN COUNT_IF(event_name = 'search_for_device') > 0 THEN TRUE ELSE FALSE END AS did_search_flag,
    CASE WHEN COUNT_IF(event_name = 'pageview' AND page_name = 'DeviceDetail') > 0 THEN TRUE ELSE FALSE END AS did_view_device_flag,
    CASE WHEN COUNT_IF(event_name IN ('add_to_comparison', 'select_device_for_comparison')) > 0 THEN TRUE ELSE FALSE END AS did_compare_flag,

    MAX(entry_page) AS entry_page,
    MAX(exit_page) AS exit_page
FROM ordered_events
GROUP BY session_id