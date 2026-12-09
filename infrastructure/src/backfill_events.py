import os
import json
import gzip
from datetime import datetime
from dotenv import load_dotenv
import boto3
import clickhouse_connect

# Load local .env variables (CLICKHOUSE_USER, CLICKHOUSE_PASSWORD, etc.)
load_dotenv()

BUCKET_NAME = "laplaptech-bronze"
TABLE_NAME = "user_event_tracking"

# Uses your local AWS CLI credentials (from `aws configure`)
s3_client = boto3.client("s3", region_name="us-east-1")

ch_client = clickhouse_connect.get_client(
    host="applog.xomdata.com",
    port=443,
    username=os.getenv("CLICKHOUSE_USER"),
    password=os.getenv("CLICKHOUSE_PASSWORD"),
    database="laplaptech",
    secure=True,
)


def upload_day_to_s3(rows, column_names, date_str):
    """Serialize one day of ClickHouse rows to Gzipped NDJSON and upload to S3."""
    year, month, day = date_str.split("-")
    s3_key = f"{TABLE_NAME}/year={year}/month={month}/day={day}/{TABLE_NAME}_{date_str}.json.gz"

    lines = []
    for row in rows:
        record = {}
        for col, val in zip(column_names, row):
            record[col] = val.isoformat() if isinstance(val, datetime) else val
        lines.append(json.dumps(record, ensure_ascii=False))

    compressed_payload = gzip.compress("\n".join(lines).encode("utf-8"))

    s3_client.put_object(
        Bucket=BUCKET_NAME,
        Key=s3_key,
        Body=compressed_payload,
        ContentType="application/x-ndjson",
        ContentEncoding="gzip",
    )
    return s3_key, len(rows)


def run_backfill():
    print("Fetching distinct dates from ClickHouse...")
    days_res = ch_client.query(
        f"SELECT DISTINCT toDate(elton_created_at) AS event_date FROM {TABLE_NAME} ORDER BY event_date"
    )
    dates = [str(row[0]) for row in days_res.result_rows if row[0] is not None]
    print(f"Found {len(dates)} days to backfill ({dates[0]} -> {dates[-1]}).")

    total_rows = 0
    for idx, date_str in enumerate(dates, start=1):
        query = f"SELECT * FROM {TABLE_NAME} WHERE toDate(elton_created_at) = '{date_str}'"
        res = ch_client.query(query)

        if not res.result_rows:
            continue

        s3_key, count = upload_day_to_s3(res.result_rows, res.column_names, date_str)
        total_rows += count
        print(f"[{idx}/{len(dates)}] Uploaded {count:,} rows -> s3://{BUCKET_NAME}/{s3_key}")

    print(f"\nBackfill complete! Total rows exported: {total_rows:,}")


if __name__ == "__main__":
    run_backfill()