output "bronze_bucket" {
  description = "Value for BRONZE_BUCKET in .env."
  value       = aws_s3_bucket.bronze.bucket
}

output "region" {
  description = "Value for AWS_DEFAULT_REGION in .env."
  value       = var.region
}

output "pipeline_user" {
  description = "IAM user of the pipeline. Create its access key in the console."
  value       = aws_iam_user.pipeline.name
}
