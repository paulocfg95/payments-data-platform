# Bronze layer on Amazon S3

By default the bronze layer uses MinIO, a local S3-compatible storage. The code uses boto3
(the AWS SDK), so moving bronze to Amazon S3 is a configuration change. No code changes.

```
S3_ENDPOINT_URL=http://minio:9000   ->  MinIO (local, default)
S3_ENDPOINT_URL=                    ->  Amazon S3
```

## Cost

The bronze files are small (a few KB per day), so storage and requests cost close to zero.
Only Amazon S3 is used. No other paid service is created.

**Create a billing alert before you create anything else** (step 1 below).

## Security choices

| Choice | Why |
|---|---|
| A dedicated IAM user for the pipeline, never the root account | If the key leaks, the damage is limited to this bucket |
| Policy with only `s3:PutObject` and `s3:GetObject` on `bronze/*` | Least privilege: the pipeline only writes and reads bronze files. It cannot list, delete or touch other buckets |
| Block Public Access on | The bucket is never public |
| Default encryption (SSE-S3) | Files are encrypted at rest |
| Keys only in `.env` (ignored by git) | No credentials in the repository |

## Infrastructure as code

The bucket, the IAM policy and user, and the billing alert are also described in Terraform,
in [`infra/`](../infra/README.md). The console steps below show what each resource does;
Terraform creates (or imports) the same resources with one command.

## Step by step (AWS console)

1. **Billing alert.** Billing and Cost Management → Budgets → Create budget → use the
   "Zero spend budget" template, or a monthly cost budget of 1 USD, with your email.
2. **Root account.** Turn on MFA for the root user and do not use it for daily work.
3. **Bucket.** S3 → Create bucket:
   - Name: globally unique, for example `payments-data-platform-bronze-<random>`.
   - Region: `sa-east-1` (São Paulo), so the data stays in Brazil. The bucket gets the
     region selected in the console header, and it can not change later. Some accounts
     work in a single region; then use that one. `AWS_DEFAULT_REGION` must match the bucket.
   - Keep "Block all public access" on, and default encryption SSE-S3.
4. **Policy.** IAM → Policies → Create policy → JSON. Paste
   [`aws/bronze-pipeline-policy.json`](aws/bronze-pipeline-policy.json) and replace
   `YOUR-BUCKET-NAME`. Name it `payments-bronze-pipeline`.
5. **User.** IAM → Users → Create user `payments-pipeline` (no console access) and attach
   only the policy from step 4.
6. **Access key.** On the user → Security credentials → Create access key → "Application
   running outside AWS". Copy the two values to your `.env`. Never commit them.

## Configure the project

In `.env`:

```bash
BRONZE_BUCKET=payments-data-platform-bronze-<random>
S3_ENDPOINT_URL=
AWS_DEFAULT_REGION=sa-east-1
AWS_ACCESS_KEY_ID=<access key of the payments-pipeline user>
AWS_SECRET_ACCESS_KEY=<secret key of the payments-pipeline user>
```

Restart the Airflow containers so they read the new values, then check the connection:

```bash
docker compose up -d
docker compose exec airflow-scheduler python -m src.load.storage_check
```

Expected output:

```
Bronze storage: Amazon S3 (region sa-east-1), bucket 'payments-data-platform-bronze-<random>'
OK: wrote and read s3://payments-data-platform-bronze-<random>/bronze/_storage_check/check.json
```

Then run the DAGs (or a backfill). The files appear in the S3 console under
`bronze/<source>/dt=YYYY-MM-DD/`.

## Go back to MinIO

Set `S3_ENDPOINT_URL=http://minio:9000`, `BRONZE_BUCKET=datalake`, remove the two AWS keys
from `.env` and run `docker compose up -d`.

## Clean up

To stop all costs: delete the objects and the bucket, delete the access key and the IAM user.
