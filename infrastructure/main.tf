# S3 Bucket resource
resource "aws_s3_bucket" "laplaptech_bucket" {
  count  = length(var.bucket_name)
  bucket = var.bucket_name[count.index]

  tags = {
    Name        = var.bucket_name[count.index]
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# VPC module
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "laplaptech-vpc"
  cidr = "10.0.0.0/16"

  azs             = ["us-east-1a", "us-east-1b"]
  private_subnets = ["10.0.11.0/24", "10.0.12.0/24"]
  public_subnets  = ["10.0.1.0/24", "10.0.2.0/24"]

  enable_nat_gateway     = true
  single_nat_gateway     = true
  one_nat_gateway_per_az = false
  enable_vpn_gateway     = false

  tags = {
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# Free S3 Gateway Endpoint attached to private route tables
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.us-east-1.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc.private_route_table_ids

  tags = {
    Name        = "laplaptech-s3-endpoint"
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# 1. Security Group for Lambda inside Private Subnets
resource "aws_security_group" "lambda_ingest_sg" {
  name        = "laplaptech-lambda-ingest-sg"
  description = "Allow outbound traffic from Lambda to ClickHouse and S3"
  vpc_id      = module.vpc.vpc_id

  # Outbound all traffic (allows reaching NAT Gateway -> ClickHouse & S3 Endpoint)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "laplaptech-lambda-ingest-sg"
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# 2. AWS Lambda Function (Multi-AZ Private Subnets)
module "lambda_ingest" {
  source  = "terraform-aws-modules/lambda/aws"
  version = "~> 7.0"

  function_name = "laplaptech-clickhouse-ingest"
  description   = "Daily incremental ingestion from ClickHouse to S3 Bronze zone"
  handler       = "ingest.lambda_handler"
  runtime       = "python3.11"
  timeout       = 300 # 5 minutes for daily incremental extraction
  memory_size   = 512

  # Package local Python code from ./src
  source_path = "${path.module}/src"

  # Attach Lambda to Multi-AZ Private Subnets & Security Group
  vpc_subnet_ids         = module.vpc.private_subnets
  vpc_security_group_ids = [aws_security_group.lambda_ingest_sg.id]
  attach_network_policy  = true # Automatically grants EC2 ENI permissions for VPC

  # Grant permission to write to S3 AND read ClickHouse credentials from Secrets Manager
  attach_policy_statements = true
  policy_statements = {
    s3_write = {
      effect  = "Allow"
      actions = ["s3:PutObject", "s3:GetObject", "s3:ListBucket"]
      resources = concat(
        aws_s3_bucket.laplaptech_bucket[*].arn,
        [for b in aws_s3_bucket.laplaptech_bucket : "${b.arn}/*"]
      )
    }
    secrets_read = {
      effect    = "Allow"
      actions   = ["secretsmanager:GetSecretValue"]
      resources = [aws_secretsmanager_secret.clickhouse_creds.arn]
    }
  }

  environment_variables = {
    RAW_BUCKET_NAME = aws_s3_bucket.laplaptech_bucket[0].bucket
    SECRET_ARN      = aws_secretsmanager_secret.clickhouse_creds.arn
  }

  tags = {
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# ==============================================================================
# 3. AWS Secrets Manager (ClickHouse Credentials)
# ==============================================================================
resource "aws_secretsmanager_secret" "clickhouse_creds" {
  name                    = "laplaptech/clickhouse-credentials"
  description             = "Connection credentials for remote ClickHouse database"
  recovery_window_in_days = 0 # Allows clean immediate deletion when running terraform destroy

  tags = {
    Name        = "laplaptech-clickhouse-creds"
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# ==============================================================================
# 4. Amazon EventBridge (Triggers Step Functions Orchestrator Daily)
# ==============================================================================
resource "aws_cloudwatch_event_rule" "daily_ingest_schedule" {
  name                = "laplaptech-daily-clickhouse-ingest"
  description         = "Trigger LaplapTech ingestion & catalog pipeline daily at midnight UTC+7 (17:00 UTC)"
  schedule_expression = "cron(0 17 * * ? *)"

  tags = {
    Name        = "laplaptech-daily-ingest-rule"
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

resource "aws_iam_role" "eventbridge_sfn_role" {
  name = "laplaptech-eventbridge-sfn-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "events.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "eventbridge_sfn_policy" {
  name = "laplaptech-eventbridge-start-sfn"
  role = aws_iam_role.eventbridge_sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["states:StartExecution"]
      Resource = [aws_sfn_state_machine.ingestion_pipeline.arn]
    }]
  })
}

resource "aws_cloudwatch_event_target" "trigger_sfn_pipeline" {
  rule      = aws_cloudwatch_event_rule.daily_ingest_schedule.name
  target_id = "TriggerIngestionStepFunctions"
  arn       = aws_sfn_state_machine.ingestion_pipeline.arn
  role_arn  = aws_iam_role.eventbridge_sfn_role.arn
}

# ==============================================================================
# 5. AWS Glue Data Catalog (Medallion Databases: Bronze, Silver, Gold)
# ==============================================================================
resource "aws_glue_catalog_database" "medallion_dbs" {
  for_each    = toset(["laplaptech_bronze", "laplaptech_silver", "laplaptech_gold"])
  name        = each.value
  description = "Glue Data Catalog database for ${each.value} layer"
}

# ==============================================================================
# 6. Amazon Athena Workgroup
# ==============================================================================
resource "aws_athena_workgroup" "laplaptech_wg" {
  name          = "laplaptech-workgroup"
  force_destroy = true

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = false

    result_configuration {
      output_location = "s3://${aws_s3_bucket.laplaptech_bucket[2].bucket}/athena-query-results/"
    }
  }

  tags = {
    Name        = "laplaptech-workgroup"
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# ==============================================================================
# 7. IAM Role & AWS Glue Crawler for Bronze Layer Discovery
# ==============================================================================
resource "aws_iam_role" "glue_crawler_role" {
  name = "laplaptech-glue-crawler-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "glue.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

resource "aws_iam_role_policy_attachment" "glue_service_role" {
  role       = aws_iam_role.glue_crawler_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

resource "aws_iam_role_policy" "glue_s3_bronze_read" {
  name = "laplaptech-glue-s3-bronze-read"
  role = aws_iam_role.glue_crawler_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:ListBucket"]
        Resource = [
          aws_s3_bucket.laplaptech_bucket[0].arn,
          "${aws_s3_bucket.laplaptech_bucket[0].arn}/*"
        ]
      }
    ]
  })
}

resource "aws_glue_crawler" "bronze_crawler" {
  name          = "laplaptech-bronze-crawler"
  database_name = aws_glue_catalog_database.medallion_dbs["laplaptech_bronze"].name
  role          = aws_iam_role.glue_crawler_role.arn

  depends_on = [
    aws_iam_role_policy_attachment.glue_service_role,
    aws_iam_role_policy.glue_s3_bronze_read
  ]

  # Crawl all 6 table folders in laplaptech-bronze
  dynamic "s3_target" {
    for_each = [
      "brand",
      "cpu_model",
      "gpu_model",
      "laptop_model",
      "laptop_benchmark_result",
      "user_event_tracking"
    ]
    content {
      path = "s3://${aws_s3_bucket.laplaptech_bucket[0].bucket}/${s3_target.value}/"
    }
  }

  schema_change_policy {
    delete_behavior = "LOG"
    update_behavior = "UPDATE_IN_DATABASE"
  }

  tags = {
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# ==============================================================================
# 8. AWS Step Functions (Orchestrate Lambda Ingest -> Glue Crawler)
# ==============================================================================
resource "aws_iam_role" "sfn_orchestrator_role" {
  name = "laplaptech-sfn-orchestrator-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "states.amazonaws.com" }
    }]
  })

  tags = {
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

resource "aws_iam_role_policy" "sfn_orchestrator_policy" {
  name = "laplaptech-sfn-orchestrator-policy"
  role = aws_iam_role.sfn_orchestrator_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["lambda:InvokeFunction"]
        Resource = [module.lambda_ingest.lambda_function_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["glue:StartCrawler", "glue:GetCrawler"]
        Resource = [aws_glue_crawler.bronze_crawler.arn]
      }
    ]
  })
}

resource "aws_sfn_state_machine" "ingestion_pipeline" {
  name     = "laplaptech-ingestion-pipeline"
  role_arn = aws_iam_role.sfn_orchestrator_role.arn

  definition = jsonencode({
    Comment = "Orchestrates daily ClickHouse Lambda ingestion followed by Glue Bronze Crawler"
    StartAt = "RunClickHouseIngest"
    States = {
      RunClickHouseIngest = {
        Type     = "Task"
        Resource = "arn:aws:states:::lambda:invoke"
        Parameters = {
          FunctionName = module.lambda_ingest.lambda_function_arn
          "Payload.$"  = "$"
        }
        Retry = [{
          ErrorEquals     = ["Lambda.ServiceException", "Lambda.AWSLambdaException", "Lambda.SdkClientException", "States.TaskFailed"]
          IntervalSeconds = 10
          MaxAttempts     = 2
          BackoffRate     = 2.0
        }]
        Next = "StartBronzeCrawler"
      }
      StartBronzeCrawler = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:glue:startCrawler"
        Parameters = {
          Name = aws_glue_crawler.bronze_crawler.name
        }
        Next = "WaitForCrawler"
      }
      WaitForCrawler = {
        Type    = "Wait"
        Seconds = 20
        Next    = "CheckCrawlerStatus"
      }
      CheckCrawlerStatus = {
        Type     = "Task"
        Resource = "arn:aws:states:::aws-sdk:glue:getCrawler"
        Parameters = {
          Name = aws_glue_crawler.bronze_crawler.name
        }
        Next = "IsCrawlerDone"
      }
      IsCrawlerDone = {
        Type = "Choice"
        Choices = [
          {
            Variable     = "$.Crawler.State"
            StringEquals = "READY"
            Next         = "PipelineSucceeded"
          }
        ]
        Default = "WaitForCrawler"
      }
      PipelineSucceeded = {
        Type = "Succeed"
      }
    }
  })

  tags = {
    Name        = "laplaptech-ingestion-pipeline"
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}