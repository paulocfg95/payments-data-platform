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

output "athena_workgroup" {
  description = "Athena workgroup to select in the console."
  value       = aws_athena_workgroup.payments.name
}

output "glue_database" {
  description = "Glue database with the bronze tables."
  value       = aws_glue_catalog_database.bronze.name
}
