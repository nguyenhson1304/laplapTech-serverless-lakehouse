WITH dataset_anchor AS (
    SELECT MAX(event_date) AS max_event_date
    FROM {{ ref('fact_user_events') }}
),
device_traffic AS (
    SELECT
        e.target_laptop_model_id AS laptop_model_id,
        COUNT_IF(e.event_name = 'pageview' AND e.page_name = 'DeviceDetail') AS total_detail_views_all_time,
        COUNT_IF(
            e.event_name = 'pageview'
            AND e.page_name = 'DeviceDetail'
            AND e.event_date >= DATE_ADD('day', -30, a.max_event_date)
        ) AS total_detail_views_30d,
        COUNT(DISTINCT CASE WHEN e.event_name = 'pageview' AND e.page_name = 'DeviceDetail' THEN e.user_pseudo_id END) AS unique_viewers_all_time,
        COUNT_IF(e.event_name IN ('add_to_comparison', 'select_device_for_comparison')) AS comparison_add_count
    FROM {{ ref('fact_user_events') }} AS e
    CROSS JOIN dataset_anchor AS a
    WHERE e.is_bot = FALSE
      AND e.target_laptop_model_id IS NOT NULL
    GROUP BY e.target_laptop_model_id
),
benchmark_metrics AS (
    SELECT
        laptop_model_id,
        COUNT(*) AS benchmark_run_count,
        CAST(AVG(office_battery_hours) AS DECIMAL(10, 2)) AS avg_office_battery_hours,
        CAST(AVG(gaming_battery_hours) AS DECIMAL(10, 2)) AS avg_gaming_battery_hours,
        CAST(AVG(office_battery_min_per_whr) AS DECIMAL(10, 2)) AS avg_office_battery_min_per_whr,
        CAST(AVG(geekbench_6_cpu_single_core_plugged_in) AS DECIMAL(10, 2)) AS avg_gb6_single_core_plugged_in,
        CAST(AVG(geekbench_6_cpu_multi_core_plugged_in) AS DECIMAL(10, 2)) AS avg_gb6_multi_core_plugged_in,
        CAST(AVG(gb6_multicore_battery_retention_pct) AS DECIMAL(10, 4)) AS avg_gb6_multicore_battery_retention_pct,
        CAST(AVG(gb6_multicore_per_kg) AS DECIMAL(10, 2)) AS avg_gb6_multicore_per_kg,
        MAX(review_video_url) AS latest_review_video_url
    FROM {{ ref('fact_laptop_benchmark') }}
    GROUP BY laptop_model_id
)
SELECT
    d.laptop_model_id,
    d.laptop_name,
    d.oem_brand_name,
    d.cpu_name,
    d.cpu_brand_name,
    d.gpu_name,
    d.gpu_brand_name,
    d.year_introduce,
    d.product_segment,
    d.battery_capacity_whr,
    d.laptop_weight,
    d.total_carry_weight,
    d.is_visible,
    d.is_active,
    d.has_active_benchmark,

    -- Demand Metrics (Human Traffic Only)
    COALESCE(t.total_detail_views_all_time, 0) AS total_detail_views_all_time,
    COALESCE(t.total_detail_views_30d, 0) AS total_detail_views_30d,
    COALESCE(t.unique_viewers_all_time, 0) AS unique_viewers_all_time,
    COALESCE(t.comparison_add_count, 0) AS comparison_add_count,

    -- Benchmark Metrics
    COALESCE(b.benchmark_run_count, 0) AS benchmark_run_count,
    b.avg_office_battery_hours,
    b.avg_gaming_battery_hours,
    b.avg_office_battery_min_per_whr,
    b.avg_gb6_single_core_plugged_in,
    b.avg_gb6_multi_core_plugged_in,
    b.avg_gb6_multicore_battery_retention_pct,
    b.avg_gb6_multicore_per_kg,
    b.latest_review_video_url,

    -- Editorial Prioritization Tier
    CASE
        WHEN d.has_active_benchmark = FALSE AND COALESCE(t.total_detail_views_all_time, 0) >= 500 THEN '1 - High Demand / Needs Benchmark'
        WHEN d.has_active_benchmark = FALSE AND COALESCE(t.total_detail_views_all_time, 0) >= 100 THEN '2 - Moderate Demand / Needs Benchmark'
        WHEN d.has_active_benchmark = TRUE THEN '3 - Benchmarked'
        ELSE '4 - Low Demand / Unbenchmarked'
    END AS testing_priority_tier
FROM {{ ref('dim_laptop') }} AS d
LEFT JOIN device_traffic AS t
    ON d.laptop_model_id = t.laptop_model_id
LEFT JOIN benchmark_metrics AS b
    ON d.laptop_model_id = b.laptop_model_id