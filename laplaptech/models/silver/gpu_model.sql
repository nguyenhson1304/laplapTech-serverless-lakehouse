select distinct
    cast(id as int) as id,
    cast(name as varchar) as name,
    cast(brand_id as int) as brand_id,
    cast(is_active as boolean) as is_active,
    cast(from_iso8601_timestamp(created_on) as timestamp) as created_on,
    cast(from_iso8601_timestamp(changed_on) as timestamp) as changed_on,
    cast(created_by_fk as int) as created_by_fk,
    cast(changed_by_fk as int) as changed_by_fk,
    cast(from_iso8601_timestamp(elton_created_at) as timestamp) as elton_created_at
from {{ source('laplaptech_bronze', 'gpu_model') }}
