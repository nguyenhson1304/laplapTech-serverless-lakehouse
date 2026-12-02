select
    *
from {{ source('laplaptech_bronze', 'gpu_model') }}
