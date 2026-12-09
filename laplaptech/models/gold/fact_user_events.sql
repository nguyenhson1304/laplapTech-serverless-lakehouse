SELECT
    e.event_id,
    CAST(e.event_local_ts AS DATE) AS event_date,
    CAST(EXTRACT(HOUR FROM e.event_local_ts) AS INT) AS event_hour,
    CAST(e.event_local_ts AS TIMESTAMP(3)) AS event_local_ts,
    CAST(e.event_server_ts AS TIMESTAMP(3)) AS event_server_ts,
    e.ingestion_latency_seconds,

    -- Validated FK to dim_laptop (NULL for non-device pages or deleted IDs)
    CASE
        WHEN lm.id IS NOT NULL THEN CAST(e.target_laptop_model_id AS INT)
        ELSE NULL
    END AS target_laptop_model_id,
    e.comparison_device_ids,

    -- Session & User Identity
    e.session_id,
    e.user_id,
    e.user_pseudo_id,
    CASE WHEN e.user_id IS NOT NULL THEN TRUE ELSE FALSE END AS is_authenticated_user,

    -- Event & Interaction Attributes
    e.event_name,
    e.page_name,
    e.page_url,
    e.referrer_url,
    e.search_keyword,
    e.pagination_page,
    e.sort_by,
    e.sort_direction,
    e.geekbench_version,

    -- Client Environment
    e.os_name,
    e.os_version,
    e.client_device_category,
    e.is_bot,
    e.app_version
FROM {{ ref('user_event_tracking') }} AS e
LEFT JOIN {{ ref('laptop_model') }} AS lm
    ON CAST(e.target_laptop_model_id AS INT) = lm.id