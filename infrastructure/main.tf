# S3 Bucket
resource "aws_s3_bucket" "laplaptech_bucket" {
  count = length(var.bucket_name)
  bucket = var.bucket_name[count.index]

  tags = {
    # count_tags_name = length(var.tags["Name"])
    # Name        = var.tags["Name"][length(var.tags["Name"]).index]
    Environment = var.tags["Environment"][0]
    Project     = var.tags["Project"][0]
  }
}

# VPC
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

# Free S3 Gateway Endpoint attached to private route tables (replaces enable_s3_endpoint)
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

