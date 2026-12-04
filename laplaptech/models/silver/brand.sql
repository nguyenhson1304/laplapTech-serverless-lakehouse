with row_num as (
    select
        cast(id as int) as id,
        cast(name as varchar) as name,
        cast(is_chip_brand as boolean) as is_chip_brand,
        cast(from_iso8601_timestamp(created_on) as timestamp) as created_on,
        cast(from_iso8601_timestamp(changed_on) as timestamp) as changed_on,
        cast(created_by_fk as int) as created_by_fk,
        cast(changed_by_fk as int) as changed_by_fk,
        cast(from_iso8601_timestamp(elton_created_at) as timestamp) as elton_created_at,
        row_number() over (partition by id order by from_iso8601_timestamp(elton_created_at) desc, from_iso8601_timestamp(changed_on) desc) as row_num
    from {{ source('laplaptech_bronze', 'brand') }}
    where id is not null
)
select
    id,
    name,
    is_chip_brand,
    created_on,
    changed_on,
    created_by_fk,
    changed_by_fk,
    elton_created_at
from row_num
where row_num = 1