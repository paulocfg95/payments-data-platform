variable "region" {
  description = "AWS region of the bronze bucket. It must match AWS_DEFAULT_REGION in .env."
  type        = string
  default     = "us-east-2"
}

variable "bucket_name" {
  description = "Globally unique name of the bronze bucket (BRONZE_BUCKET in .env)."
  type        = string
}

variable "budget_email" {
  description = "Email that receives the billing alert."
  type        = string
}

variable "bronze_retention_days" {
  description = "Days to keep bronze files. Older files are deleted to keep costs low."
  type        = number
  default     = 90
}
