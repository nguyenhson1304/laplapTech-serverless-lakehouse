import os
import json
import gzip
from datetime import datetime, timezone, timedelta
import boto3
import clickhouse_connect

# Initialize AWS clients outside handler for Lambda warm-start reuse
secrets_client = boto3.client("secretsmanager")
s3_client = boto3.client("s3")

RAW_BUCKET = os.environ["RAW_BUCKET_NAME"]
SECRET_ARN = os.environ["SECRET_ARN"]

# 5 smaller master/fact tables -> full daily snapshot[cite: 4]
FULL_REFRESH_TABLES = [
    "brand",
    "cpu_model",
    "gpu_model",
    "laptop_model",
    "laptop_benchmark_result",
]

# Heavy clickstream log table -> incremental extraction by elton_created_at[cite: 4]
INCREMENTAL_TABLE = "user_event_tracking"


def get_clickhouse_client():
    """Fetch ClickHouse credentials from AWS Secrets Manager and return a client."""
    response = secrets_client.get_secret_value(SecretId=SECRET_ARN)
    creds = json.loads(response["SecretString"])

    return clickhouse_connect.get_client(
        host=creds.get("host", "applog.xomdata.com"),
        port=int(creds.get("port", 443)),
        username=creds["username"],
        password=creds["password"],
        database=creds.get("database", "laplaptech"),
        secure=True,
    )


def upload_rows_as_ndjson_gz(rows, column_names, s3_key):
    """Serialize ClickHouse rows to Gzipped NDJSON and upload to S3 Raw zone."""
    lines = []
    for row in rows:
        record = {}
        for col, val in zip(column_names, row):
            # Convert datetime objects to ISO strings for clean JSON serialization
            if isinstance(val, datetime):
                record[col] = val.isoformat()
            else:
                record[col] = val
        lines.append(json.dumps(record, ensure_ascii=False))

    payload = "\n".join(lines).encode("utf-8")
    compressed_payload = gzip.compress(payload)

    s3_client.put_object(
        Bucket=RAW_BUCKET,
        Key=s3_key,
        Body=compressed_payload,
        ContentType="application/x-ndjson",
        ContentEncoding="gzip",
    )
    return len(rows)


def lambda_handler(event, context):
    client = get_clickhouse_client()

    # Use UTC+7 (Vietnam timezone) date partitions for S3 folder hierarchy
    vn_tz = timezone(timedelta(hours=7))
    now_vn = datetime.now(vn_tz)
    date_partition = f"year={now_vn.strftime('%Y')}/month={now_vn.strftime('%m')}/day={now_vn.strftime('%d')}"

    # Default lookback window: last 24 hours (can override via EventBridge test payload)
    lookback_hours = int(event.get("lookback_hours", 24)) if isinstance(event, dict) else 24
    cutoff_time = (datetime.now(timezone.utc) - timedelta(hours=lookback_hours)).strftime("%Y-%m-%d %H:%M:%S")

    summary = {}

    # 1. Extract full snapshots for Dimension & Benchmark tables[cite: 4]
    for table in FULL_REFRESH_TABLES:
        result = client.query(f"SELECT * FROM {table}")
        s3_key = f"raw/{table}/{date_partition}/{table}.json.gz"
        row_count = upload_rows_as_ndjson_gz(result.result_rows, result.column_names, s3_key)
        summary[table] = {"rows": row_count, "s3_key": s3_key}
        print(f"Exported {row_count} rows from {table} -> s3://{RAW_BUCKET}/{s3_key}")

    # 2. Extract incremental window for user_event_tracking[cite: 4]
    inc_query = f"""
        SELECT *
        FROM {INCREMENTAL_TABLE}
        WHERE elton_created_at >= toDateTime64('{cutoff_time}', 3)
    """
    inc_result = client.query(inc_query)
    inc_s3_key = f"raw/{INCREMENTAL_TABLE}/{date_partition}/{INCREMENTAL_TABLE}_{now_vn.strftime('%H%M%S')}.json.gz"
    inc_rows = upload_rows_as_ndjson_gz(inc_result.result_rows, inc_result.column_names, inc_s3_key)
    summary[INCREMENTAL_TABLE] = {"rows": inc_rows, "s3_key": inc_s3_key, "cutoff_utc": cutoff_time}
    print(f"Exported {inc_rows} incremental rows from {INCREMENTAL_TABLE} -> s3://{RAW_BUCKET}/{inc_s3_key}")

    return {
        "statusCode": 200,
        "body": json.dumps(summary),
    }