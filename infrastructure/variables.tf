# S3 variables
variable "bucket_name" {
  description = "The name of the S3 bucket."
  type        = list
  default     = ["laplaptech-bronze", "laplaptech-silver", "laplaptech-gold"]
}

variable "tags" {
    description = "A map of tags to assign to the resources."
    type        = map(list(string))
    default     = {
        Environment = ["dev"]
        Project     = ["laplaptech"]
        # Name        = ["bronze", "silver", "gold"]
    }
}