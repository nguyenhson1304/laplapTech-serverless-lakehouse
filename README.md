# LaplapTech Cloud Data Lakehouse Platform

An end-to-end **AWS Serverless Data Lakehouse** and **Infrastructure-as-Code (IaC)** analytics platform built for the **LaplapTech** hardware review and benchmarking ecosystem.

Provisioned declaratively with **Terraform**, the platform automates daily ingestion from an external **ClickHouse** database into a three-tier **Medallion Architecture (Bronze, Silver, Gold)** on **Amazon S3**—transforming semi-structured clickstream logs and relational hardware catalogs into **Apache Iceberg** Star Schema models via **dbt-athena** and serving executive analytics in **Metabase**.

---

## Table of Contents
- [1. Business Problem & Objectives](#1-business-problem--objectives)
- [2. Architecture & Tech Stack](#2-architecture--tech-stack)
- [3. Medallion Data Model](#3-medallion-data-model-bronze--silver--gold)
- [4. Repository Structure](#4-repository-structure)
- [5. Quick-Start Deployment Guide](#5-quick-start-deployment-guide)
- [6. CI/CD Automation & Data Quality](#6-cicd-automation--data-quality)
- [7. Cost Management & Clean-Up](#7-cost-management--clean-up)

---

## 1. Business Problem & Objectives

LaplapTech generates relational hardware specifications, lab benchmark records, and high-frequency user clickstream telemetry in an external ClickHouse server. Querying raw operational logs directly creates critical data engineering and analytical bottlenecks:
- **Fragmented & Semi-Structured Source Data:** Raw clickstream telemetry (`user_event_tracking`) stores deeply nested JSON payloads (`event_data`, `device`) alongside normalized catalog entities, making direct BI querying slow, complex, and error-prone.
- **Lack of Automated Ingestion & Schema Governance:** Without scheduled extraction, Hive-style date partitioning, and centralized metadata cataloging, downstream consumers risk stale data, schema drift, and high query scan costs.
- **Absence of Data Quality & Dimensional Modeling:** Raw operational tables lack deduplication, standardized data types, automated integrity checks, and Star Schema modeling required to serve reliable analytics at scale.

### Engineering Objectives & Key Outcomes
- **Reliable & Scalable Lakehouse Foundation:** Provision a reproducible, Multi-AZ **AWS Serverless Data Lakehouse** via **Terraform** implementing a three-tier **Medallion Architecture (Bronze → Silver → Gold)** on Amazon S3.
- **Zero-Touch Automated ELT:** Automate daily extraction (`EventBridge` → `Step Functions` → `Lambda` → `Glue Crawler`) and transformation (`GitHub Actions` → `dbt-athena`) with idempotent Apache Iceberg `MERGE` upserts and columnar Snappy Parquet storage (~80–90% reduction in Athena scan volume).
- **Production-Grade Data Quality:** Enforce automated schema, uniqueness, and referential integrity gates across every pipeline run with **127+ dbt tests** (`ERROR=0`).
- **Analytics-Ready Serving Layer:** Materialize a 7-table **Gold Star Schema & Business Mart** layer (`laplaptech_gold`) and connect foundational **Metabase** dashboards to validate end-to-end data consumption and readiness for future business analysis.

---

## 2. Architecture & Tech Stack

> **[Data Architecture]**

![data architecture](/images/data-architecture.png)

> **[AWS Architecture Diagram]**

![aws architecture](/images/aws-architecture.png)

| Layer | Technology / AWS Service | Role in Platform |
| :--- | :--- | :--- |
| **Infrastructure as Code** | **Terraform** | Declaratively provisions VPC networking, IAM, S3, Secrets Manager, Lambda, Glue, Athena, EventBridge, and Step Functions. |
| **Networking & Security** | **Amazon VPC (Multi-AZ)**, **NAT Gateway**, **S3 Gateway Endpoint**, **AWS Secrets Manager** | Isolates Lambda workers in private subnets (`us-east-1a/1b`), routes S3 traffic privately over the AWS backbone, and secures ClickHouse credentials. |
| **Orchestration** | **Amazon EventBridge**, **AWS Step Functions** | Triggers daily ingestion at `17:00 UTC` (`00:00 UTC+7`) and coordinates Lambda extraction with Glue Crawler schema discovery. |
| **Ingestion & Storage** | **AWS Lambda (Python 3.11)**, **Amazon S3** | Extracts full catalog snapshots and 24-hour incremental event windows (`clickhouse-connect`) into `laplaptech-bronze`, `laplaptech-silver`, and `laplaptech-gold`. |
| **Catalog & Query Engine** | **AWS Glue Data Catalog**, **Amazon Athena** | Registers Hive partitions (`year=/month=/day=`) and executes serverless Trino/Presto SQL transformations. |
| **Lakehouse Modeling** | **dbt (`dbt-athena-community`)**, **Apache Iceberg** | Handles deduplication, JSON flattening, idempotent `MERGE` upserts, Star Schema modeling, and automated data testing. |
| **CI/CD & BI** | **GitHub Actions**, **Metabase (Docker)** | Automates daily `dbt build` runs at `17:15 UTC` (`00:15 UTC+7`) and serves interactive executive dashboards. |

---

## 3. Medallion Data Model (Bronze → Silver → Gold)

> **[dbt Docs Lineage Graph]**

![dbt Docs Lineage Graph](/images/lineage-graph.png)

### Bronze Layer (`laplaptech_bronze` — Raw Landing Zone)
- **Format:** Gzipped NDJSON (`.json.gz`) partitioned by `year=YYYY/month=MM/day=DD/`.
- **Entities (6 Source Tables):** `brand`, `cpu_model`, `gpu_model`, `laptop_model`, `laptop_benchmark_result`, and `user_event_tracking`.

### Silver Layer (`laplaptech_silver` — Cleansed Apache Iceberg Tables)
- **Format:** Apache Iceberg + Snappy Parquet.
- **Transformations:**
  - Deduplicates daily catalog/benchmark snapshots using `ROW_NUMBER()` window functions.
  - Standardizes CPU/GPU TDP strings into numeric wattages (`DECIMAL(10,2)`).
  - Flattens nested `event_data` and `device` JSON strings, flags bot/crawler traffic (`is_bot`), and applies incremental Iceberg `MERGE` upserts on `user_event_tracking` (~793,596 deduplicated events).

### Gold Layer (`laplaptech_gold` — Dimensional Star Schema & Business Marts)
- **Conformed Dimensions:**
  - `dim_date`: Calendar dimension (`2020-01-01` to `2030-12-31`).
  - `dim_laptop`: Denormalized product master combining laptop specs, OEM/CPU/GPU brands, derived `product_segment` (`Gaming`, `Workstation`, `Ultraportable`, `Standard`), `total_carry_weight`, and benchmark coverage flags.
- **Core Fact Tables:**
  - `fact_laptop_benchmark`: Active lab benchmarks enriched with `office_battery_hours`, `office_battery_min_per_whr`, `gb6_multicore_battery_retention_pct`, and `gb6_multicore_per_kg`.
  - `fact_user_events`: Deduplicated clickstream event fact table linked to `dim_laptop` and `dim_date`.
- **Pre-Aggregated Business Marts:**
  - `mart_laptop_demand_vs_benchmark`: Ranks unbenchmarked laptops by human pageviews and comparison selections (`testing_priority_tier`).
  - `mart_user_sessions`: Session-level engagement and discovery funnel metrics across 89,864+ sessions.
  - `mart_search_intent`: Collapses rapid autocomplete keystroke prefixes via `LEAD()` window functions into true search queries and tracks downstream click-through rates.

---

## 4. Repository Structure

```text
├── .github/
│   └── workflows/
│       └── dbt_daily.yml               # GitHub Actions CI/CD workflow for daily dbt runs
├── images/
│   ├── aws-architecture.png            # End-to-end AWS data pipeline architecture diagram
│   └── lineage-graph.png               # dbt data lineage DAG visualization
├── infrastructure/                     # Infrastructure-as-Code (Terraform) & Lambda ingestion scripts
│   ├── src/
│   │   ├── backfill_events.py          # Historical event data backfill script
│   │   ├── ingest.py                   # AWS Lambda handler for raw data ingestion
│   │   └── requirements.txt            # Python dependencies for Lambda functions
│   ├── main.tf                         # Core AWS resource definitions (S3, Glue, Athena, Lambda, VPC)
│   ├── outputs.tf                      # Terraform output values
│   ├── terraform.tf                    # Terraform & AWS provider version constraints
│   └── variables.tf                    # Configurable input variables
├── laplaptech/                         # Core dbt transformation project (managed with uv)
│   ├── macros/                         # Reusable Jinja/SQL macros across dbt models
│   │   └── generate_schema_name.sql    # Custom macro overriding default schema naming behavior
│   ├── models/                         # Medallion SQL transformations and source definitions
│   │   ├── silver/                     # Cleansed, deduplicated, and JSON-flattened Apache Iceberg models
│   │   │   ├── *.sql                   # Staging models (brand, cpu_model, gpu_model, laptop_model, etc.)
│   │   │   └── schema.yml              # Silver layer column descriptions and data quality tests
│   │   ├── gold/                       # Dimensional Star Schema and pre-aggregated business marts
│   │   │   ├── *.sql                   # Dimension, fact, and mart models (dim_laptop, fact_user_events, etc.)
│   │   │   └── schema.yml              # Gold layer column descriptions and integrity tests
│   │   └── source.yml                  # Bronze source table declarations (awsdatacatalog.laplaptech_bronze)
│   ├── seeds/                          # Static CSV reference files loadable into Athena via dbt seed
│   ├── snapshots/                      # Slowly Changing Dimension (SCD Type 2) historical tracking configs
│   ├── test/                           # Custom data quality tests
│   │   └── generic/                    # Reusable parameterized generic test blocks
│   │       └── *.sql                   # Custom generic test definitions
│   ├── .gitignore                      # dbt-specific exclusions (target/, dbt_packages/, logs/)
│   ├── .python-version                 # Pinned Python runtime version (3.11) for uv
│   ├── dbt_project.yml                 # dbt project configuration, materializations, and paths
│   ├── main.py                         # Project entry point / utility runner
│   ├── pyproject.toml                  # Python project metadata and dependencies (dbt-athena, boto3)
│   ├── uv.lock                         # Reproducible dependency lockfile
│   └── README.md                       # dbt-specific setup and execution notes
├── .env.example                        # Template for required environment variables
├── .gitignore                          # Git exclusion rules (state files, secrets, .venv)
├── docker-compose.yml                  # Local container orchestration setup
└── README.md                           # Main project documentation                        
```

---

## 5. Quick-Start Deployment Guide

### Prerequisites
- AWS Account (`us-east-1`) with programmatic IAM permissions
- **Terraform CLI** (`>= 1.5`), **AWS CLI**, **Python 3.11**, and **Docker Desktop**
- Remote ClickHouse connection credentials

### Step 1: Provision AWS Infrastructure with Terraform
```powershell
cd infrastructure
terraform init
terraform apply -auto-approve
```

### Step 2: Store ClickHouse Credentials in AWS Secrets Manager
```powershell
aws secretsmanager put-secret-value `
  --secret-id "laplaptech/clickhouse-credentials" `
  --secret-string '{"host":"applog.xomdata.com","port":443,"username":"<YOUR_USER>","password":"<YOUR_PASSWORD>","database":"laplaptech"}' `
  --region us-east-1
```

### Step 3: Backfill Historical Events & Trigger Initial Ingestion
```powershell
# 1. Load historical partitioned clickstream logs into S3 Bronze
python infrastructure/src/backfill_events.py

# 2. Trigger AWS Step Functions (laplaptech-ingestion-pipeline) to extract catalog snapshots & run Glue Crawler
aws stepfunctions start-execution `
  --state-machine-arn "<YOUR_STATE_MACHINE_ARN>" `
  --input "{}" `
  --region us-east-1
```

### Step 4: Build Silver & Gold Iceberg Models with dbt
Configure `~/.dbt/profiles.yml` targeting `laplaptech-workgroup` (`us-east-1`), then run:
```powershell
cd laplaptech
dbt debug
dbt build --full-refresh
```

### Step 5: Launch Metabase BI Dashboards
```powershell
docker compose up -d
```
Access Metabase at `http://localhost:3000`, connect **Amazon Athena** (`Workgroup: laplaptech-workgroup`, `Database: laplaptech_gold`, `Staging: s3://laplaptech-gold/athena-query-results/`), and explore the Gold Star Schema.

> **[Insert Metabase Dashboard Screenshot Here]** *(e.g., `docs/metabase_dashboard.png`)*

---

## 6. CI/CD Automation & Data Quality

- **Automated Daily Schedule:**
  - **17:00 UTC (`00:00 UTC+7`):** Amazon EventBridge triggers `laplaptech-ingestion-pipeline` (Step Functions → Lambda → Glue Crawler).
  - **17:15 UTC (`00:15 UTC+7`):** GitHub Actions (`.github/workflows/dbt_daily.yml`) runs `dbt build` to incrementally merge new events into Silver, rebuild Gold marts, and execute all **127+ automated data quality tests**.
- **GitHub Secrets Required:** Add `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` under **Settings → Secrets and variables → Actions**.

---

## 7. Cost Management & Clean-Up

The serverless data stack (`S3`, `Lambda`, `Step Functions`, `EventBridge`, `Glue`, `Athena`) costs **~$0.70/month** during active usage, while the single-AZ VPC NAT Gateway incurs **~$0.045/hour** (`~$32.40/month` if left running 24/7).

To tear down all resources cleanly when idle:
```powershell
# 1. Stop local Metabase container
docker compose down

# 2. Empty Medallion S3 buckets
aws s3 rm s3://laplaptech-bronze --recursive
aws s3 rm s3://laplaptech-silver --recursive
aws s3 rm s3://laplaptech-gold --recursive

# 3. Destroy AWS infrastructure
cd infrastructure
terraform destroy -auto-approve
```