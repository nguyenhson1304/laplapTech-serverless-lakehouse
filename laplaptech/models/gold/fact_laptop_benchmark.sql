SELECT
    br.id AS benchmark_id,
    br.laptop_model_id,
    CAST(br.created_on AS DATE) AS tested_date,

    -- Raw Battery Results (Minutes)
    br.office_battery_result_minutes,
    br.gaming_battery_result_minutes,
    br.foldable_opening_battery_result_minutes,

    -- Derived Battery KPIs (Hours & Efficiency)
    CAST(br.office_battery_result_minutes / 60.0 AS DECIMAL(10, 2)) AS office_battery_hours,
    CAST(br.gaming_battery_result_minutes / 60.0 AS DECIMAL(10, 2)) AS gaming_battery_hours,
    CAST(br.office_battery_result_minutes / NULLIF(lm.battery_capacity_whr, 0) AS DECIMAL(10, 2)) AS office_battery_min_per_whr,

    -- Geekbench 6 Raw Scores
    br.geekbench_6_cpu_single_core_plugged_in,
    br.geekbench_6_cpu_single_core_battery,
    br.geekbench_6_cpu_multi_core_plugged_in,
    br.geekbench_6_cpu_multi_core_battery,
    br.geekbench_6_compute_gpu_plugged_in,
    br.geekbench_6_compute_gpu_battery,

    -- Geekbench 7 Raw Scores
    br.geekbench_7_cpu_single_core_plugged_in,
    br.geekbench_7_cpu_single_core_battery,
    br.geekbench_7_cpu_multi_core_plugged_in,
    br.geekbench_7_cpu_multi_core_battery,
    br.geekbench_7_compute_gpu_plugged_in,
    br.geekbench_7_compute_gpu_battery,

    -- Derived Performance Retention (AC vs. DC Battery) & Portability Ratios
    CAST(br.geekbench_6_cpu_multi_core_battery / NULLIF(br.geekbench_6_cpu_multi_core_plugged_in, 0) AS DECIMAL(10, 4)) AS gb6_multicore_battery_retention_pct,
    CAST(br.geekbench_6_compute_gpu_battery / NULLIF(br.geekbench_6_compute_gpu_plugged_in, 0) AS DECIMAL(10, 4)) AS gb6_gpu_battery_retention_pct,
    CAST(br.geekbench_7_cpu_multi_core_battery / NULLIF(br.geekbench_7_cpu_multi_core_plugged_in, 0) AS DECIMAL(10, 4)) AS gb7_multicore_battery_retention_pct,
    CAST(br.geekbench_6_cpu_multi_core_plugged_in / NULLIF(lm.laptop_weight, 0) AS DECIMAL(10, 2)) AS gb6_multicore_per_kg,

    br.review_video_url,
    br.note,
    CAST(br.created_on AS TIMESTAMP(3)) AS created_on,
    CAST(br.changed_on AS TIMESTAMP(3)) AS changed_on
FROM {{ ref('laptop_benchmark_result') }} AS br
INNER JOIN {{ ref('laptop_model') }} AS lm
    ON br.laptop_model_id = lm.id
WHERE br.is_active = TRUE