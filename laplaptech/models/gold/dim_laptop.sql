WITH benchmark_summary AS (
    SELECT
        laptop_model_id,
        COUNT(*) AS active_benchmark_count
    FROM {{ ref('laptop_benchmark_result') }}
    WHERE is_active = TRUE
    GROUP BY laptop_model_id
)
SELECT
    lm.id AS laptop_model_id,
    lm.name AS laptop_name,
    lm.brand_model_codename,
    lm.year_introduce,

    -- OEM Brand
    lm.brand_id AS oem_brand_id,
    oem.name AS oem_brand_name,

    -- CPU & Silicon Maker
    lm.cpu_model_id,
    cm.name AS cpu_name,
    cpu_b.name AS cpu_brand_name,
    lm.cpu_note,
    lm.cpu_tdp_w,

    -- GPU & Silicon Maker
    lm.gpu_model_id,
    gm.name AS gpu_name,
    gpu_b.name AS gpu_brand_name,
    lm.gpu_note,
    lm.gpu_tdp_w,
    CAST(COALESCE(lm.cpu_tdp_w, 0) + COALESCE(lm.gpu_tdp_w, 0) AS DECIMAL(10, 2)) AS total_system_tdp_w,

    -- Segment Classification
    CASE
        WHEN lm.is_gaming_laptop = TRUE THEN 'Gaming'
        WHEN lm.is_workstation = TRUE THEN 'Workstation'
        WHEN lm.is_mobile_device = TRUE THEN 'Ultraportable'
        ELSE 'Standard'
    END AS product_segment,
    lm.is_gaming_laptop,
    lm.is_workstation,
    lm.is_mobile_device,

    -- Physical & Display Specs
    lm.battery_capacity_whr,
    lm.screen_size,
    lm.screen_dimension_width,
    lm.screen_dimension_height,
    CAST(lm.screen_dimension_width / NULLIF(lm.screen_dimension_height, 0) AS DECIMAL(10, 2)) AS screen_aspect_ratio,
    lm.screen_ppi,
    lm.laptop_weight,
    lm.charger_weight,
    CAST(lm.laptop_weight + COALESCE(lm.charger_weight, 0) AS DECIMAL(10, 2)) AS total_carry_weight,
    lm.thumbnail_image_url,

    -- Governance & Benchmark Coverage
    lm.is_visible,
    lm.is_active,
    CASE WHEN COALESCE(bs.active_benchmark_count, 0) > 0 THEN TRUE ELSE FALSE END AS has_active_benchmark,
    COALESCE(bs.active_benchmark_count, 0) AS active_benchmark_count,
    CAST(lm.created_on AS TIMESTAMP(3)) AS created_on,
    CAST(lm.changed_on AS TIMESTAMP(3)) AS changed_on
FROM {{ ref('laptop_model') }} AS lm
INNER JOIN {{ ref('brand') }} AS oem
    ON lm.brand_id = oem.id
INNER JOIN {{ ref('cpu_model') }} AS cm
    ON lm.cpu_model_id = cm.id
INNER JOIN {{ ref('brand') }} AS cpu_b
    ON cm.brand_id = cpu_b.id
INNER JOIN {{ ref('gpu_model') }} AS gm
    ON lm.gpu_model_id = gm.id
INNER JOIN {{ ref('brand') }} AS gpu_b
    ON gm.brand_id = gpu_b.id
LEFT JOIN benchmark_summary AS bs
    ON lm.id = bs.laptop_model_id