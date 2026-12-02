select distinct
    id,
    name,
    is_chip_brand,
    created_on,
    changed_on,
    created_by_fk,
    changed_by_fk,
    elton_created_at
from {{ source('laplaptech_bronze', 'brand') }}