# Least privilege: the pipeline can only write and read files under bronze/.
# It can not list the bucket, delete files or use other buckets.
data "aws_iam_policy_document" "bronze_pipeline" {
  statement {
    sid     = "ReadWriteBronzeObjects"
    effect  = "Allow"
    actions = ["s3:PutObject", "s3:GetObject"]
    # Built from the bucket name (not the bucket resource), so the policy is
    # known at plan time and the plan shows its real diff.
    resources = ["arn:aws:s3:::${var.bucket_name}/bronze/*"]
  }
}

resource "aws_iam_policy" "bronze_pipeline" {
  name        = "payments-bronze-pipeline"
  description = "Pipeline can only write and read objects under the bronze prefix of the bronze bucket"
  policy      = data.aws_iam_policy_document.bronze_pipeline.json
}

# A user for a program, not a person: no console password.
# The access key is created in the console on purpose: if Terraform created it,
# the secret would be saved in the Terraform state file.
resource "aws_iam_user" "pipeline" {
  name = "payments-pipeline"

  # The console saves the description of each access key as a user tag
  # (key = access key id). Terraform does not manage those tags.
  lifecycle {
    ignore_changes = [tags]
  }
}

resource "aws_iam_user_policy_attachment" "pipeline" {
  user       = aws_iam_user.pipeline.name
  policy_arn = aws_iam_policy.bronze_pipeline.arn
}
