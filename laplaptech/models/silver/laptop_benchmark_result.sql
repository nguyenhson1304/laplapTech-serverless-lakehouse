select
    *
from {{ source('laplaptech_bronze', 'laptop_benchmark_result') }}
