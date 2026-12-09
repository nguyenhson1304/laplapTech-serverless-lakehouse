with row_num as (
    select
        cast(id as int) as id,
        cast(name as varchar) as name,
        cast(brand_id as int) as brand_id,
        cast(is_active as boolean) as is_active,
        cast(from_iso8601_timestamp(created_on) as timestamp) as created_on,
        cast(from_iso8601_timestamp(changed_on) as timestamp) as changed_on,
        cast(created_by_fk as int) as created_by_fk,
        cast(changed_by_fk as int) as changed_by_fk,
        cast(from_iso8601_timestamp(elton_created_at) as timestamp) as elton_created_at,
        row_number() over (partition by id order by from_iso8601_timestamp(elton_created_at) desc, from_iso8601_timestamp(changed_on) desc) as row_num
    from {{ source('laplaptech_bronze', 'gpu_model') }}
    where id is not null and brand_id is not null
)

select
    rn.id,
    rn.name,
    rn.brand_id,
    rn.is_active,
    rn.created_on,
    rn.changed_on,
    rn.created_by_fk,
    rn.changed_by_fk,
    rn.elton_created_at
from row_num as rn
right join {{ ref('brand') }} as b on rn.brand_id = b.id
where rn.row_num = 1