with row_num as (
    select
        cast(id as int) as id,
        cast(laptop_model_id as int) as laptop_model_id,
        cast(office_battery_result_minutes as decimal(10, 2)) as office_battery_result_minutes,
        cast(gaming_battery_result_minutes as decimal(10, 2)) as gaming_battery_result_minutes,
        cast(foldable_opening_battery_result_minutes as decimal(10, 2)) as foldable_opening_battery_result_minutes,
        cast(geekbench_6_compute_gpu_plugged_in as decimal(10, 2)) as geekbench_6_compute_gpu_plugged_in,
        cast(geekbench_6_compute_gpu_battery as decimal(10, 2)) as geekbench_6_compute_gpu_battery,
        cast(geekbench_6_cpu_single_core_plugged_in as decimal(10, 2)) as geekbench_6_cpu_single_core_plugged_in,
        cast(geekbench_6_cpu_single_core_battery as decimal(10, 2)) as geekbench_6_cpu_single_core_battery,
        cast(geekbench_6_cpu_multi_core_plugged_in as decimal(10, 2)) as geekbench_6_cpu_multi_core_plugged_in,
        cast(geekbench_6_cpu_multi_core_battery as decimal(10, 2)) as geekbench_6_cpu_multi_core_battery,
        cast(geekbench_7_compute_gpu_plugged_in as decimal(10, 2)) as geekbench_7_compute_gpu_plugged_in,
        cast(geekbench_7_compute_gpu_battery as decimal(10, 2)) as geekbench_7_compute_gpu_battery,
        cast(geekbench_7_cpu_single_core_plugged_in as decimal(10, 2)) as geekbench_7_cpu_single_core_plugged_in,
        cast(geekbench_7_cpu_single_core_battery as decimal(10, 2)) as geekbench_7_cpu_single_core_battery,
        cast(geekbench_7_cpu_multi_core_plugged_in as decimal(10, 2)) as geekbench_7_cpu_multi_core_plugged_in,
        cast(geekbench_7_cpu_multi_core_battery as decimal(10, 2)) as geekbench_7_cpu_multi_core_battery,
        cast(review_video_url as varchar(255)) as review_video_url,
        cast(note as varchar(255)) as note,
        cast(is_active as boolean) as is_active,
        cast(from_iso8601_timestamp(created_on) as timestamp) as created_on,
        cast(from_iso8601_timestamp(changed_on) as timestamp) as changed_on,
        cast(created_by_fk as int) as created_by_fk,
        cast(changed_by_fk as int) as changed_by_fk,
        cast(from_iso8601_timestamp(elton_created_at) as timestamp) as elton_created_at,
        row_number() over (partition by id order by from_iso8601_timestamp(elton_created_at) desc, from_iso8601_timestamp(changed_on) desc) as row_num
    from {{ source('laplaptech_bronze', 'laptop_benchmark_result') }}
    where id is not null and laptop_model_id is not null
)

select
    rn.id,
    rn.laptop_model_id,
    rn.office_battery_result_minutes,
    rn.gaming_battery_result_minutes,
    rn.foldable_opening_battery_result_minutes,
    rn.geekbench_6_compute_gpu_plugged_in,
    rn.geekbench_6_compute_gpu_battery,
    rn.geekbench_6_cpu_single_core_plugged_in,
    rn.geekbench_6_cpu_single_core_battery,
    rn.geekbench_6_cpu_multi_core_plugged_in,
    rn.geekbench_6_cpu_multi_core_battery,
    rn.geekbench_7_compute_gpu_plugged_in,
    rn.geekbench_7_compute_gpu_battery,
    rn.geekbench_7_cpu_single_core_plugged_in,
    rn.geekbench_7_cpu_single_core_battery,
    rn.geekbench_7_cpu_multi_core_plugged_in,
    rn.geekbench_7_cpu_multi_core_battery,
    rn.review_video_url,
    rn.note,
    rn.is_active,
    rn.created_on,
    rn.changed_on,
    rn.created_by_fk,
    rn.changed_by_fk,
    rn.elton_created_at
from row_num as rn
right join {{ ref("laptop_model") }} as lm on rn.laptop_model_id = lm.id
where rn.row_num = 1