# These resources were first created in the AWS console. The import blocks tell
# Terraform to manage the existing resources instead of creating new ones.
# After the first apply they do nothing and can be removed.

locals {
  account_id = data.aws_caller_identity.current.account_id
  policy_arn = "arn:aws:iam::${local.account_id}:policy/payments-bronze-pipeline"
}

import {
  to = aws_budgets_budget.zero_spend
  id = "${local.account_id}:My Zero-Spend Budget"
}

import {
  to = aws_s3_bucket.bronze
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_public_access_block.bronze
  id = var.bucket_name
}

import {
  to = aws_s3_bucket_server_side_encryption_configuration.bronze
  id = var.bucket_name
}

import {
  to = aws_iam_policy.bronze_pipeline
  id = local.policy_arn
}

import {
  to = aws_iam_user.pipeline
  id = "payments-pipeline"
}

import {
  to = aws_iam_user_policy_attachment.pipeline
  id = "payments-pipeline/${local.policy_arn}"
}
