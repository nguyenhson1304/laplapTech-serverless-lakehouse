select
    *
from {{ source('laplaptech_bronze', 'laptop_model') }}
