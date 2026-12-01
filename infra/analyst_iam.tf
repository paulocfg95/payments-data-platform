# Permissions to query the bronze layer with Athena. Separate from the pipeline
# policy, which stays write/read on bronze/* only.
#
# Read only: the Parquet copy of bronze, the Glue tables and the "payments"
# workgroup. Query results can only be written to the results bucket.

data "aws_iam_policy_document" "athena_analyst" {
  statement {
    sid    = "UsePaymentsWorkgroup"
    effect = "Allow"
    actions = [
      "athena:StartQueryExecution",
      "athena:StopQueryExecution",
      "athena:GetQueryExecution",
      "athena:GetQueryResults",
      "athena:BatchGetQueryExecution",
      "athena:ListQueryExecutions",
      "athena:GetWorkGroup",
      "athena:ListNamedQueries",
      "athena:GetNamedQuery",
      "athena:BatchGetNamedQuery",
    ]
    resources = [aws_athena_workgroup.payments.arn]
  }

  statement {
    sid    = "BrowseAthenaConsole"
    effect = "Allow"
    actions = [
      "athena:ListWorkGroups",
      "athena:ListDataCatalogs",
      "athena:ListDatabases",
      "athena:ListTableMetadata",
      "athena:GetTableMetadata",
      "athena:GetDataCatalog",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "ReadBronzeTables"
    effect = "Allow"
    actions = [
      "glue:GetDatabase",
      "glue:GetDatabases",
      "glue:GetTable",
      "glue:GetTables",
      "glue:GetPartition",
      "glue:GetPartitions",
    ]
    resources = [
      "arn:aws:glue:${var.region}:${data.aws_caller_identity.current.account_id}:catalog",
      aws_glue_catalog_database.bronze.arn,
      "arn:aws:glue:${var.region}:${data.aws_caller_identity.current.account_id}:table/${aws_glue_catalog_database.bronze.name}/*",
    ]
  }

  statement {
    sid       = "ReadBronzeParquetFiles"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::${var.bucket_name}/bronze/parquet/*"]
  }

  statement {
    sid       = "LocateBronzeBucket"
    effect    = "Allow"
    actions   = ["s3:GetBucketLocation"]
    resources = ["arn:aws:s3:::${var.bucket_name}"]
  }

  # Athena lists the files of each partition. Listing is allowed only
  # under bronze/parquet/, not in the JSON files or the rest of the bucket.
  statement {
    sid       = "ListBronzeParquetPrefix"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${var.bucket_name}"]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["bronze/parquet/*"]
    }
  }

  statement {
    sid    = "WriteQueryResults"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = [
      aws_s3_bucket.athena_results.arn,
      "${aws_s3_bucket.athena_results.arn}/*",
    ]
  }
}

resource "aws_iam_policy" "athena_analyst" {
  name        = "payments-athena-analyst"
  description = "Read-only Athena queries on the bronze Parquet tables of payments-data-platform"
  policy      = data.aws_iam_policy_document.athena_analyst.json
}

# Attach this policy to the user or role that queries the data lake.
# There is no IAM group on purpose: this account belongs to an AWS managed
# organization whose service control policy (SCP) denies iam:CreateGroup.
