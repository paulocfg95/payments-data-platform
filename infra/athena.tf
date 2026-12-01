# Athena: SQL directly on the data lake (bronze Parquet files in S3).
# Athena charges by data read, so the workgroup has a limit per query.

# Query results go to their own bucket and are deleted after a few days.
resource "aws_s3_bucket" "athena_results" {
  bucket = var.athena_results_bucket_name
}

resource "aws_s3_bucket_public_access_block" "athena_results" {
  bucket = aws_s3_bucket.athena_results.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "athena_results" {
  bucket = aws_s3_bucket.athena_results.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "athena_results" {
  bucket = aws_s3_bucket.athena_results.id

  rule {
    id     = "expire-query-results"
    status = "Enabled"

    filter {}

    expiration {
      days = var.athena_results_retention_days
    }
  }
}

resource "aws_athena_workgroup" "payments" {
  name        = "payments"
  description = "Queries on the bronze layer of payments-data-platform."

  configuration {
    # Users of this workgroup can not change the settings below.
    enforce_workgroup_configuration = true

    # Cost control: a query that would read more than this is cancelled.
    bytes_scanned_cutoff_per_query = var.athena_bytes_scanned_cutoff

    result_configuration {
      output_location = "s3://${aws_s3_bucket.athena_results.bucket}/results/"

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
  }
}

# Example queries, saved in the workgroup. The SQL lives in infra/athena/.
resource "aws_athena_named_query" "examples" {
  for_each = fileset("${path.module}/athena", "*.sql")

  name      = trimsuffix(each.value, ".sql")
  workgroup = aws_athena_workgroup.payments.name
  database  = aws_glue_catalog_database.bronze.name
  query     = file("${path.module}/athena/${each.value}")
}
