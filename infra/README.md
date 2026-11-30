# infra: AWS resources as code (Terraform)

Optional. Only needed for the Amazon S3 mode of the bronze layer ([guide](../docs/aws-s3.md)).
The default local setup uses MinIO and does not need AWS.

| File | Resources |
|---|---|
| `budget.tf` | Billing alert: email when the monthly cost goes above 1 USD |
| `s3.tf` | Bronze bucket: public access blocked, SSE-S3 encryption, files deleted after 90 days |
| `iam.tf` | Pipeline user and its least-privilege policy (`s3:PutObject` and `s3:GetObject` on `bronze/*` only) |
| `imports.tf` | Import blocks: these resources were first created in the console, and Terraform takes them over |

Every resource gets the tags `project = payments-data-platform` and `managed_by = terraform`.

## What stays out of Terraform, on purpose

- **The access key of the pipeline user.** If Terraform created it, the secret would be saved
  in the state file. It is created in the console and goes straight to `.env`.
- **The state file** (`terraform.tfstate`). It is local and ignored by git, because it can hold
  sensitive values. A team would keep it in a remote backend (for example S3 with locking).

## Credentials

Terraform needs an AWS identity that can create S3, IAM and Budgets resources. This is **not**
the pipeline user (it can only read and write bronze files) and **never** the root account keys.
Keep the credentials in an AWS CLI profile (`~/.aws/`), outside the repository.

Least privilege here too: [`docs/aws/terraform-operator-policy.json`](../docs/aws/terraform-operator-policy.json)
only allows changes to this bucket, the pipeline user and policy, and the budgets. Attach it
to a separate IAM user (for example `payments-terraform`) and use it with a CLI profile:

```bash
aws configure --profile payments-terraform
export AWS_PROFILE=payments-terraform     # PowerShell: $env:AWS_PROFILE = "payments-terraform"
```

## Usage

```bash
cd infra
cp terraform.tfvars.example terraform.tfvars   # fill in the bucket name and email
terraform init
terraform plan      # shows what would change; changes nothing
terraform apply     # applies after you type "yes"
```

The first `plan` imports the existing resources and shows the small differences (tags and
the lifecycle rule). `terraform destroy` removes everything (empty the bucket first).

CI runs `terraform fmt -check` and `terraform validate` on every pull request, without AWS
credentials.
