select
    *
from {{ source('laplaptech_bronze', 'user_event_tracking') }}
