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

variable "athena_results_bucket_name" {
  description = "Globally unique name of the bucket for Athena query results."
  type        = string
}

variable "athena_results_retention_days" {
  description = "Days to keep Athena query results."
  type        = number
  default     = 7
}

variable "athena_bytes_scanned_cutoff" {
  description = "Cost control: maximum bytes one Athena query can read (10 MB is the minimum allowed)."
  type        = number
  default     = 10485760
}

variable "projection_start_date" {
  description = "First day (yyyy-MM-dd) of the partition projection range of the bronze tables."
  type        = string
  default     = "2026-10-01"
}
