{{
  config(
    materialized='incremental',
    table_type='iceberg',
    format='parquet',
    incremental_strategy='merge',
    unique_key='event_id'
  )
}}

WITH source_events AS (
    SELECT
        CAST(id AS BIGINT) AS event_id,
        TRIM(event_name) AS event_name,
        CAST(user_id AS BIGINT) AS user_id,
        TRIM(user_psuedo_id) AS user_pseudo_id,
        TRIM(session_id) AS session_id,
        NULLIF(TRIM(app_version), '') AS app_version,

        -- 1. All 9 verified keys from event_data JSON
        NULLIF(TRIM(json_extract_scalar(event_data, '$.page_name')), '') AS page_name,
        TRY_CAST(json_extract_scalar(event_data, '$.device_id') AS BIGINT) AS target_laptop_model_id,
        CAST(json_extract(event_data, '$.device_ids') AS ARRAY(VARCHAR)) AS comparison_device_ids,
        NULLIF(TRIM(json_extract_scalar(event_data, '$.url')), '') AS page_url,
        NULLIF(TRIM(json_extract_scalar(event_data, '$.referrer')), '') AS referrer_url,
        TRY_CAST(json_extract_scalar(event_data, '$.page') AS INTEGER) AS pagination_page,
        NULLIF(
            LOWER(TRIM(REGEXP_REPLACE(json_extract_scalar(event_data, '$.keyword'), '\s+', ' '))),
            ''
        ) AS search_keyword,
        NULLIF(TRIM(json_extract_scalar(event_data, '$.sort_by')), '') AS sort_by,
        NULLIF(LOWER(TRIM(json_extract_scalar(event_data, '$.sort_direction'))), '') AS sort_direction,
        TRY_CAST(json_extract_scalar(event_data, '$.geekbench_version') AS INTEGER) AS geekbench_version,

        -- 2. Verified non-null fields from device JSON + derived client attributes
        NULLIF(NULLIF(TRIM(json_extract_scalar(device, '$.os_name')), ''), 'none') AS os_name,
        NULLIF(NULLIF(TRIM(json_extract_scalar(device, '$.os_version')), ''), 'none') AS os_version,
        NULLIF(TRIM(BOTH '"' FROM TRIM(json_extract_scalar(device, '$.user_agent'))), '') AS user_agent,

        CASE
            WHEN LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%bot%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%crawler%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%spider%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%meta-externalagent%'
            THEN TRUE
            ELSE FALSE
        END AS is_bot,

        CASE
            WHEN LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%bot%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%crawler%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%spider%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%meta-externalagent%'
            THEN 'Bot'
            WHEN LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%mobile%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%iphone%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%android%'
            THEN 'Mobile'
            WHEN LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%ipad%'
              OR LOWER(json_extract_scalar(device, '$.user_agent')) LIKE '%tablet%'
            THEN 'Tablet'
            ELSE 'Desktop'
        END AS client_device_category,

        -- 3. Timestamps & Ingestion Latency
        from_unixtime(CAST(event_local_timestamp AS DOUBLE)) AS event_local_ts,
        from_unixtime(CAST(event_received_on_server_timestamp AS DOUBLE)) AS event_server_ts,
        CAST(event_received_on_server_timestamp - event_local_timestamp AS BIGINT) AS ingestion_latency_seconds,
        CAST(from_iso8601_timestamp(elton_created_at) AS TIMESTAMP) AS elton_created_at,

        ROW_NUMBER() OVER (
            PARTITION BY id
            ORDER BY from_iso8601_timestamp(elton_created_at) DESC
        ) AS rn
    FROM {{ source('laplaptech_bronze', 'user_event_tracking') }}
    WHERE id IS NOT NULL
    {% if is_incremental() %}
      AND CONCAT(year, '-', month, '-', day) >= (
          SELECT COALESCE(date_format(date_add('day', -1, max(elton_created_at)), '%Y-%m-%d'), '1970-01-01')
          FROM {{ this }}
      )
    {% endif %}
)

SELECT
    event_id,
    event_name,
    user_id,
    user_pseudo_id,
    session_id,
    app_version,
    page_name,
    target_laptop_model_id,
    comparison_device_ids,
    page_url,
    referrer_url,
    pagination_page,
    search_keyword,
    sort_by,
    sort_direction,
    geekbench_version,
    os_name,
    os_version,
    user_agent,
    is_bot,
    client_device_category,
    event_local_ts,
    event_server_ts,
    ingestion_latency_seconds,
    elton_created_at
FROM source_events
WHERE rn = 1