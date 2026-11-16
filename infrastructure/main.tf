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
  description   = "Daily incremental ingestion from ClickHouse to S3 Raw zone"
  handler       = "ingest.lambda_handler"
  runtime       = "python3.11"
  timeout       = 300 # 5 minutes for batch extraction
  memory_size   = 512

  # Package local Python code from ./src
  source_path = "${path.module}/src"

  # Attach Lambda to Multi-AZ Private Subnets & Security Group
  vpc_subnet_ids         = module.vpc.private_subnets
  vpc_security_group_ids = [aws_security_group.lambda_ingest_sg.id]
  attach_network_policy  = true # Automatically grants EC2 ENI permissions for VPC

  # Grant permission to write to your existing laplaptech S3 buckets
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
  }

  environment_variables = {
    # Assumes index [0] in var.bucket_name is your Raw/Bronze bucket
    RAW_BUCKET_NAME = aws_s3_bucket.laplaptech_bucket[0].bucket
  }

  tags = {
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}