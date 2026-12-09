with row_num as (
    select
        cast(id as int) as id,
        cast(name as varchar) as name,
        cast(brand_id as int) as brand_id,
        cast(cpu_model_id as int) as cpu_model_id,
        cast(gpu_model_id as int) as gpu_model_id,
        cast(year_introduce as int) as year_introduce,
        cast(brand_model_codename as varchar) as brand_model_codename,
        cast(cpu_note as varchar) as cpu_note,
        cast(gpu_note as varchar) as gpu_note,
        try_cast(regexp_replace(cpu_tdp, '[^0-9]', '') as decimal(10, 2)) AS cpu_tdp_w,
        try_cast(regexp_replace(gpu_tdp, '[^0-9]', '') as decimal(10, 2)) AS gpu_tdp_w,
        cast(battery_capacity_whr as decimal(10, 2)) as battery_capacity_whr,
        cast(screen_size as decimal(10, 2)) as screen_size,
        cast(screen_dimension_width as decimal(10, 2)) as screen_dimension_width,
        cast(screen_dimension_height as decimal(10, 2)) as screen_dimension_height,
        cast(screen_ppi as decimal(10, 2)) as screen_ppi,
        cast(laptop_weight as decimal(10, 2)) as laptop_weight,
        cast(charger_weight as decimal(10, 2)) as charger_weight,
        cast(thumbnail_image_url as varchar) as thumbnail_image_url,
        cast(is_gaming_laptop as boolean) as is_gaming_laptop,
        cast(is_workstation as boolean) as is_workstation,
        cast(is_mobile_device as boolean) as is_mobile_device,
        cast(is_visible as boolean) as is_visible,
        cast(is_active as boolean) as is_active,
        cast(from_iso8601_timestamp(created_on) as timestamp) as created_on,
        cast(from_iso8601_timestamp(changed_on) as timestamp) as changed_on,
        cast(created_by_fk as int) as created_by_fk,
        cast(changed_by_fk as int) as changed_by_fk,
        cast(from_iso8601_timestamp(elton_created_at) as timestamp) as elton_created_at,
        row_number() over (partition by id order by from_iso8601_timestamp(elton_created_at) desc, from_iso8601_timestamp(changed_on) desc) as row_num
    from {{ source('laplaptech_bronze', 'laptop_model') }}
    where id is not null and brand_id is not null and cpu_model_id is not null and gpu_model_id is not null
)

select
    rn.id,
    rn.name,
    rn.brand_id,
    rn.cpu_model_id,
    rn.gpu_model_id,
    rn.year_introduce,
    rn.brand_model_codename,
    rn.cpu_note,
    rn.gpu_note,
    rn.cpu_tdp_w,
    rn.gpu_tdp_w,
    rn.battery_capacity_whr,
    rn.screen_size,
    rn.screen_dimension_width,
    rn.screen_dimension_height,
    rn.screen_ppi,
    rn.laptop_weight,
    rn.charger_weight,
    rn.thumbnail_image_url,
    rn.is_gaming_laptop,
    rn.is_workstation,
    rn.is_mobile_device,
    rn.is_visible,
    rn.is_active,
    rn.created_on,
    rn.changed_on,
    rn.created_by_fk,
    rn.changed_by_fk,
    rn.elton_created_at
from row_num as rn
right join {{ ref('brand') }} as b on rn.brand_id = b.id
right join {{ ref('cpu_model') }} as cm on rn.cpu_model_id = cm.id
right join {{ ref('gpu_model') }} as gm on rn.gpu_model_id = gm.id
where rn.row_num = 1