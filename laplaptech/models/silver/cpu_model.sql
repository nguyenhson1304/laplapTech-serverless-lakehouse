select
    *
from {{ source('laplaptech_bronze', 'cpu_model') }}
