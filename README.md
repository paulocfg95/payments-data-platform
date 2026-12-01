# payments-data-platform

[![CI](https://github.com/paulocfg95/payments-data-platform/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/paulocfg95/payments-data-platform/actions/workflows/ci.yml)
[![dbt docs](https://img.shields.io/badge/dbt%20docs-data%20catalog-FF694B)](https://paulocfg95.github.io/payments-data-platform/)
![Python](https://img.shields.io/badge/python-3.12-3776AB)
![Airflow](https://img.shields.io/badge/airflow-3.3-017CEE)
![dbt](https://img.shields.io/badge/dbt-1.11-FF694B)
![PostgreSQL](https://img.shields.io/badge/postgresql-16-4169E1)

**Data catalog and lineage (dbt docs):** https://paulocfg95.github.io/payments-data-platform/

> **Resumo (PT-BR):** Plataforma de dados de pagamentos para portfólio. Coleta indicadores reais do Banco Central (Selic, CDI e dólar PTAX) e gera transações sintéticas. Os dados passam por um data lake (bronze, no MinIO ou no Amazon S3, em JSON e Parquet), um PostgreSQL (raw) e modelos dbt em star schema (silver e gold), com orquestração no Airflow, pseudonimização de dados pessoais (LGPD), testes automatizados com CI no GitHub Actions e catálogo de dados publicado. A parte opcional na AWS (S3, IAM, Glue Catalog e Athena) é criada com Terraform.

## What this project does

A small but complete data platform for the payments domain. It collects real indicators from
the Banco Central do Brasil and generates fake payment transactions, stores the raw data in an
object storage (bronze), loads it into a PostgreSQL warehouse (raw), and models it with dbt as a
star schema (silver and gold). Everything runs locally with `docker compose up`.

**Status:** v1.4. Pipeline, star schema, CI and data catalog done, plus SCD type 2 and an
optional AWS mode (S3, Glue Catalog and Athena, created with Terraform).
See [Roadmap](#roadmap).

## Architecture

```mermaid
flowchart LR
    bcb["Banco Central SGS API<br/>real public data"] --> ingest["ingest_bcb<br/>Airflow DAG"]
    faker["Faker generator<br/>fake data"] --> gen["generate_transactions<br/>Airflow DAG"]
    ingest --> bronze[("bronze<br/>MinIO / S3<br/>JSON + Parquet by day")]
    gen --> bronze
    bronze --> raw[("raw<br/>PostgreSQL<br/>text tables by day")]
    raw -- "Airflow Assets" --> dbt["transform_dbt<br/>Airflow DAG"]
    dbt --> silver[("silver<br/>dbt staging<br/>clean, typed, pseudonymized")]
    silver --> gold[("gold<br/>dbt marts<br/>star schema")]
    gold --> docs["dbt docs<br/>GitHub Pages"]
    bronze -. "Parquet copy" .-> glue["Glue Data Catalog<br/>table definitions"]
    glue --> athena["Amazon Athena<br/>SQL on the data lake"]
```

The dotted path is optional and only runs when bronze is on Amazon S3. The AWS resources
(bucket, IAM, Glue tables, Athena workgroup, billing alert) are Terraform code in [`infra/`](infra/README.md).

| Layer | Where | What |
|---|---|---|
| bronze | MinIO or Amazon S3 (`bronze/<source>/dt=YYYY-MM-DD/<file>.json`) | Data as it came from the source. A Parquet copy goes to `bronze/parquet/<source>/dt=YYYY-MM-DD/` for SQL on the data lake |
| raw | PostgreSQL schema `raw` | Faithful copy of bronze, all columns `text` |
| silver | PostgreSQL schema `staging` (dbt `stg_*`) | Clean, typed, deduplicated, pseudonymized |
| gold | PostgreSQL schema `marts` (dbt) | Star schema ready for analysis |

Each ingestion DAG does three steps per file: **write to bronze → load into raw → check the
row count**. When the check passes, the DAG marks an Airflow Asset (`raw_bcb_sgs`,
`raw_customers`, `raw_transactions`) as updated. `transform_dbt` runs when all three assets
were updated, so dbt runs when new data arrives, not at a fixed time.

## See it running

**Airflow: the three DAGs**, with their schedules and recent runs. `transform_dbt` has no
clock schedule: it waits for the raw assets ("1 of 3 assets updated").

![Airflow DAGs](docs/images/airflow-dags.png)

**Data-aware scheduling:** the two ingestion DAGs produce the raw assets, and the assets
trigger `transform_dbt`.

![Airflow assets](docs/images/airflow-assets.png)

**`ingest_bcb` run:** one mapped task per BCB series (`[3]`), then load into raw and check the
row counts against bronze.

![ingest_bcb graph](docs/images/airflow-ingest-graph.png)

**Bronze layer in MinIO:** one partition per day (`dt=YYYY-MM-DD`). A re-run replaces the
files of that day.

![MinIO bronze](docs/images/minio-bronze.png)

**Bronze layer on Amazon S3:** the same pipeline writing to a real S3 bucket, with only a
config change. The pipeline uses an IAM user that can only write and read under `bronze/`
([guide](docs/aws-s3.md)).

![Amazon S3 bronze](docs/images/s3-bronze.png)

**SQL on the data lake with Athena:** a saved query on the bronze Parquet tables shows the
duplicates and nulls of each day, before the silver layer cleans them. The tables are
partitioned by day (partition projection), and this query read only 145 KB.

![Athena query](docs/images/athena-query.png)

**dbt lineage** (from the [data catalog](https://paulocfg95.github.io/payments-data-platform/)):
raw sources → silver (`stg_*`) → dimensions and facts → daily summary, plus the custom tests.

![dbt lineage](docs/images/dbt-lineage.png)

**Gold layer query:** daily summary by payment type for one day. Pix has the most transactions,
but credit card has the largest approved amount.

![Gold query](docs/images/gold-query.png)

**CI pipeline in GitHub Actions:** lint first, then pytest and `dbt build` in parallel.
It runs on every pull request and push, and all jobs must pass before a merge.

![CI checks](docs/images/ci-checks.png)

## Tech stack

| Tool | Why |
|---|---|
| Python 3.12 | Extraction, generation and load code in small, testable modules |
| Apache Airflow 3.3 | Daily scheduling, retries, backfill, and Assets (data-aware scheduling) |
| MinIO (local S3) / Amazon S3 | Bronze layer. MinIO by default; Amazon S3 with a config change, because the code uses boto3 ([guide](docs/aws-s3.md)) |
| PostgreSQL 16 | Data warehouse (raw, staging, marts) and Airflow metadata |
| dbt 1.11 + dbt_utils | SQL transformations, data tests, documentation and lineage |
| Faker | Fake customers and transactions (`pt_BR` locale) |
| pytest, responses, moto | Unit and integration tests without network or real cloud |
| ruff, sqlfluff | Python and SQL lint and format |
| Terraform | AWS resources as code (buckets, IAM, Glue, Athena, billing alert), reviewed in pull requests like the rest of the code |
| Glue Data Catalog + Athena | SQL directly on the bronze Parquet files in S3, without loading them anywhere. Pay per query, with a limit per query |
| pyarrow | Parquet copy of the bronze files, with a fixed schema per source |
| GitHub Actions | CI on every pull request; publishes the dbt docs |
| GitHub Pages | Hosts the public data catalog |
| Docker Compose | One command to start everything |

## Data sources

**Banco Central do Brasil**, SGS time series API (real public data):

| Series | SGS code | Meaning |
|---|---|---|
| `selic` | 11 | Selic rate, % per day |
| `cdi` | 12 | CDI rate, % per day |
| `usd_brl_ptax` | 1 | USD/BRL exchange rate (sell), daily |

URL: `https://api.bcb.gov.br/dados/serie/bcdata.sgs.{code}/dados?formato=json&dataInicial=dd/MM/yyyy&dataFinal=dd/MM/yyyy`

**Synthetic payments** (fake data, generated with Faker):

| File | Content |
|---|---|
| `bronze/customers/dt=YYYY-MM-DD/customers.json` | Registry of 500 customers at the end of the day (`cpf`, `name`, `email`, `state`, `city`, `created_at`, `segment`, `updated_at`) |
| `bronze/transactions/dt=YYYY-MM-DD/transactions.json` | 800 to 1,500 transactions per day (`transaction_id`, `customer_cpf`, `transaction_at`, `payment_type`, `channel`, `amount`, `fee`, `status`) |

From 2026-10-01, about 3 customers change every day: they move to another city or change
from `individual` to `business`. `updated_at` is the time of the last change. These changes
feed the SCD type 2 customer dimension. The snapshot of a day only depends on that day, so
backfills in any order give the same history.

About 1% of the transactions are duplicated and about 0.5% have a null `customer_cpf` or
`amount`, on purpose. The silver layer cleans them and the data tests check the result.

## Dimensional model (gold)

```mermaid
erDiagram
    dim_customer ||--o{ fact_transactions : customer_sk
    dim_date ||--o{ fact_transactions : date_sk
    dim_payment_type ||--o{ fact_transactions : payment_type_sk
    dim_channel ||--o{ fact_transactions : channel_sk
    dim_date ||--o{ fact_daily_indicators : date_sk
```

`agg_daily_payments` is a summary table built from `fact_transactions` and
`fact_daily_indicators`, ready for dashboards.

| Model | Grain | Notes |
|---|---|---|
| `fact_transactions` | **one row per transaction** | `amount`, `fee`, `status`, `is_approved`. Incremental (unique key `transaction_id`) |
| `fact_daily_indicators` | one row per business day | `selic_rate`, `cdi_rate`, `usd_brl_ptax`. Incremental (unique key `date_sk`) |
| `dim_customer` | **one row per customer version** (SCD type 2) | Pseudonymized: `customer_hash`, `state`, `city`, `segment`, `valid_from`, `valid_to`, `is_current` |
| `dim_date` | one row per day (2024 to the end of next year) | `date_sk` as `YYYYMMDD`, `is_weekend`, quarter, day of week. The end date moves forward on every run |
| `dim_payment_type` | one row per payment type | From a dbt seed, with description |
| `dim_channel` | one row per channel | From a dbt seed, with description |
| `agg_daily_payments` | one row per day, payment type and channel | Counts, approval rate, amount, fee revenue, and the BCB indicators of the day |

Surrogate keys are made with `dbt_utils.generate_surrogate_key` (a hash of the natural key), so
they are the same in every run. This matters for the incremental fact tables.

### Customer history (SCD type 2)

`dim_customer` keeps every version of a customer. When a customer moves to another city, the
old version gets a `valid_to` and a new version starts. `fact_transactions` joins each
transaction to the version that was valid at `transaction_at` (point-in-time join), so a
purchase made before the move keeps the old city.

```sql
-- How a version ends: the start of the next version (window function)
lead(updated_at) over (partition by customer_hash order by updated_at) as valid_to
```

The history is **rebuilt from raw on every run**, not with a dbt snapshot. Raw keeps the full
registry of every day, so the dimension does not depend on the order of the runs: backfills
and full refreshes give the same result, and CI shows the history too. A dbt snapshot would
be the right tool if the source did not keep history.

### Data tests (dbt)

- `unique` and `not_null` on every key.
- `relationships` between each fact and its dimensions.
- `accepted_values` on `payment_type`, `channel`, `status` and `segment`.
- Custom generic test `positive_value` on `amount` and the BCB values; `accepted_range` on `fee`
  and `approval_rate`.
- `assert_stg_transactions_match_raw`: silver has exactly one row per distinct valid transaction in raw.
- `assert_no_personal_data_after_raw`: no column named `cpf`, `email` or `name` exists in silver or gold.
- `assert_dim_customer_scd2_is_valid`: each customer has exactly one current version, and its
  versions have no gaps or overlaps.
- `assert_fact_transactions_use_customer_version_at_time`: each transaction points to the
  customer version valid at `transaction_at`.

## How to run locally

Requirements: Docker Desktop, and Python 3.12+ for the tests.

```bash
# 1. Create your local config (change the passwords and the salt)
cp .env.example .env

# 2. Start everything
docker compose up -d --build
```

| Service | URL |
|---|---|
| Airflow UI | http://localhost:8081 (no login, local only) |
| MinIO console | http://localhost:9001 (user and password from `.env`) |
| Warehouse | `localhost:5433`, database `warehouse` |

Ports can be changed in `.env` (`AIRFLOW_PORT`, `WAREHOUSE_PORT`).

**Bronze on Amazon S3 (optional).** Leave `S3_ENDPOINT_URL` empty and set the bucket, region
and the keys of a least-privilege IAM user in `.env`. Step by step, with the IAM policy:
[docs/aws-s3.md](docs/aws-s3.md). Check the connection with:

```bash
docker compose exec airflow-scheduler python -m src.load.storage_check
```

| DAG | Schedule | Does |
|---|---|---|
| `generate_transactions` | every day at 02:00 (São Paulo), previous day | Faker → bronze → raw |
| `ingest_bcb` | every day at 10:00 (São Paulo), previous day | BCB API → bronze → raw |
| `transform_dbt` | when all raw assets are updated | `dbt deps` and `dbt build` (models + tests) |

To load past days (backfill), run it for both ingestion DAGs. `transform_dbt` starts by itself
when they finish:

```bash
docker compose exec airflow-scheduler \
  airflow backfill create --dag-id generate_transactions --from-date 2026-11-02 --to-date 2026-11-07
docker compose exec airflow-scheduler \
  airflow backfill create --dag-id ingest_bcb --from-date 2026-11-02 --to-date 2026-11-07
```

This creates one run per day from 2026-11-02 to 2026-11-06. Airflow only creates a run when
the whole day is inside the range, so `--to-date` itself is not processed.
Add `--reprocess-behavior completed` to run again days that already ran.

Run dbt by hand (inside the Airflow container, where dbt is installed):

```bash
docker compose exec airflow-scheduler bash /opt/airflow/dbt/run_dbt.sh build
```

Query the gold layer:

```bash
docker compose exec warehouse psql -U warehouse -d warehouse \
  -c "SELECT date, payment_type, transaction_count, approval_rate, approved_amount, selic_rate
      FROM marts.agg_daily_payments WHERE channel = 'app' ORDER BY date, payment_type;"
```

### Tests and lint

```bash
python -m venv .venv
.venv/Scripts/activate        # Windows (Linux/macOS: source .venv/bin/activate)
pip install -r requirements-dev.txt
ruff check .
ruff format --check .
sqlfluff lint dbt/models dbt/tests infra/athena
pytest
```

Tests marked `integration` use the warehouse from Docker Compose (schema `raw_test`, dropped
after each test). If the warehouse is not running, they are skipped. To run only unit tests:
`pytest -m "not integration"`.

### Query the data lake with Athena (optional, AWS)

With bronze on S3, the Parquet copy can be queried with SQL in Amazon Athena, without loading
it anywhere. In the Athena console, choose the workgroup **`payments`** and the database
**`payments_bronze`**. Three example queries are saved in the workgroup (SQL in
[`infra/athena/`](infra/athena/)):

| Query | Shows |
|---|---|
| `daily_payments_by_type` | Daily count and amount by payment type |
| `bronze_quality_checks` | Duplicates and nulls per day, before the silver layer cleans them |
| `approved_amount_and_selic` | Approved amount per day next to the Selic rate of the same day |

## CI (GitHub Actions)

Every pull request and push to `develop` and `main` runs [`.github/workflows/ci.yml`](.github/workflows/ci.yml):

```
lint ──┬──> tests  pytest, with a temporary PostgreSQL, so integration tests run too
       └──> dbt    sample data into raw, then dbt build (models + data tests) and docs check
terraform          fmt and validate of infra/ (runs in parallel, no AWS credentials)
```

| Job | What it checks |
|---|---|
| `lint` | `ruff check`, `ruff format --check` and `sqlfluff lint` (SQL style of the dbt models and the Athena queries) |
| `tests` | All pytest tests, including integration tests against PostgreSQL |
| `terraform` | `terraform fmt -check` and `terraform validate` on `infra/`, without AWS credentials |
| `dbt` | `python -m src.load.sample_data` loads 3 days of sample data, then `dbt build` runs every model and data test, and `dbt docs generate` checks that the catalog builds |

The `dbt` job does not call the BCB API: it uses a small sample of real BCB values saved in the
repository ([`src/load/sample/bcb_sample.json`](src/load/sample/bcb_sample.json)), so CI never fails
because an external service is down. The transactions come from the same deterministic
generator as the real pipeline. Branch protection rules block the merge if any job fails.

## Data catalog (dbt docs)

The catalog is published at **https://paulocfg95.github.io/payments-data-platform/** by
[`.github/workflows/docs.yml`](.github/workflows/docs.yml) on every release (push to `main`).
It shows every table and column with its description, the tests, the SQL of each model, and
the **lineage graph** from the raw sources to the gold tables.

- It is built from the same 3-day sample as CI, so it never touches real or local data.
- The descriptions are also saved as PostgreSQL comments (`persist_docs`), so any SQL tool
  shows them, not only dbt docs.
- The pseudonymization salt is not in the compiled SQL, so the public site does not expose it.

To see the catalog of your local data:

```bash
docker compose exec airflow-scheduler bash /opt/airflow/dbt/run_dbt.sh docs generate --static
```

Then open `dbt/target/static_index.html` in the browser.

## Technical decisions

- **ELT.** Raw data is saved first, as it came from the source. Transformation happens later in dbt.
- **Idempotency, end to end.**
  - The day to process comes from the Airflow data interval, never from the clock.
  - Bronze: each run writes to a fixed key, so a re-run replaces the file.
  - Raw: `DELETE` of the partition and `INSERT` of the new rows in one database transaction.
  - Gold: incremental models with a `unique_key` and the `delete+insert` strategy. They process
    the rows loaded after the last run (`loaded_at`), so a re-run of a day replaces that day.
- **Row count checks.** Bronze vs raw after each load (Airflow task), and raw vs silver
  (dbt test). If the first check fails, the Asset is not updated and dbt does not run.
- **Pseudonymization (LGPD).** In silver, CPF and email become salted SHA-256 hashes, and the
  customer name is dropped (data minimization). The salt comes from an environment variable and
  reaches PostgreSQL as a session setting (`PGOPTIONS`), read with `current_setting()`. So the
  salt never appears in the dbt code, compiled SQL, logs or docs. A dbt test fails if a column
  with personal data exists after the raw layer.
- **SCD type 2 from raw history.** `dim_customer` is rebuilt from the daily snapshots in raw
  with window functions, so the history survives backfills and full refreshes.
- **Parquet copy in bronze.** Each bronze JSON file also gets a Parquet copy (columnar and
  compressed), in its own prefix `bronze/parquet/`, because a query engine reads every file in
  a table folder. The JSON stays the source of truth for the raw layer. Each source has a fixed
  schema, so a day with an all-null column does not change the types. The transactions file is
  about 70% smaller in Parquet; very small files (one BCB row) are larger, because Parquet
  stores the schema in every file.
- **Athena without a crawler.** The Glue tables are Terraform code, and their columns come from
  one file (`infra/bronze_tables.json`) that a pytest test compares with the Parquet schemas.
  Partitions use **partition projection**: Athena computes them from a date rule at query time,
  so a new day can be queried at once, without a Glue Crawler or `MSCK REPAIR TABLE`.
- **Cost control on AWS.** A billing alert at 0.01 USD, a 90-day lifecycle rule on bronze, a
  7-day rule on Athena results, and a 10 MB limit per Athena query (enforced by the workgroup).
- **Raw as text.** The raw layer does not convert types, so a bad value never breaks the load.
- **Deterministic generator.** The random seed is the processing date (`20261105`), so the
  same day always produces the same transactions. A golden test checks that the output is
  identical on every machine (laptop, Airflow container, CI).
- **Data-aware scheduling.** dbt runs on Airflow Assets, after the data arrives and passes the
  checks, instead of at a guessed time.
- **dbt in its own virtual environment** inside the Airflow image, so dbt and Airflow
  dependencies never conflict.
- **Empty days.** On weekends and holidays (for example 2026-11-02) the BCB API returns HTTP 404.
  The client treats this as "no data". `fact_daily_indicators` only has business days.
- **Failure handling.** HTTP timeouts, retries with exponential backoff on network errors,
  HTTP 429 and 5xx, response schema validation, and logs. Airflow also retries the tasks.
- **Testable code.** DAGs are thin. The logic lives in `src/` and is tested with pytest.
- **CI on every pull request.** Lint (Python and SQL), pytest and `dbt build` must pass before
  a merge. Python code, SQL and data are all tested automatically.
- **No secrets in the repo.** All credentials come from `.env` (ignored by git).
- **Infrastructure as code.** The AWS resources live in [`infra/`](infra/README.md) (Terraform).
  The access key and the state file stay out of git on purpose.
- **Least privilege on AWS.** On Amazon S3 the pipeline uses its own IAM user. Its policy only
  allows `s3:PutObject` and `s3:GetObject` on `bronze/*`: it cannot list, delete, or read other
  buckets ([policy](docs/aws/bronze-pipeline-policy.json)).
- **MinIO image.** The official MinIO images are no longer published, so the project uses
  the Chainguard build, pinned by sha256 digest.

## Synthetic data notice

Customer and transaction data are **fictional**, generated with Faker. No real personal data
is used. Even so, they are treated as personal data (pseudonymized) to show the LGPD practice.
BCB indicators are real public data.

## Roadmap

- **Phase 1 (done):** Docker Compose (Airflow, PostgreSQL, MinIO), BCB ingestion DAG, API client tests.
- **Phase 2 (done):** synthetic transaction generator, bronze → raw load, dbt staging and star
  schema, data tests, pseudonymization of CPF and email (LGPD).
- **Phase 3 (done):** GitHub Actions CI (ruff, sqlfluff, pytest, `dbt build`), `dbt docs`
  catalog and lineage on GitHub Pages, diagrams and screenshots.
- **v1.1 (done):** customer changes in the generator and SCD type 2 `dim_customer`, with a
  point-in-time join in `fact_transactions`.
- **v1.2 (done):** bronze layer on Amazon S3, with a least-privilege IAM policy for the pipeline.
  MinIO stays the local default.
- **v1.3 (done):** AWS resources as code with Terraform (bucket, IAM, billing alert), checked in CI.
- **v1.4 (done):** Parquet copy of the bronze files, Glue Data Catalog tables with partition
  projection and an Athena workgroup with a limit per query.

Possible next steps:

- **Holidays in `dim_date`**, from a public holiday calendar.
- **Data freshness checks** with `dbt source freshness`.
- **Bigger volumes** with Spark or Databricks, keeping the same bronze, silver and gold layers.

## Repository layout

```
airflow/dags/        Airflow DAGs (ingest_bcb, generate_transactions, transform_dbt)
src/extract/         BCB API client and ingestion job
src/generate/        Synthetic customer and transaction generator
src/load/            Bronze writer (JSON + Parquet, S3 / MinIO), storage check and raw loader (PostgreSQL)
dbt/models/staging/  Silver layer (stg_*)
dbt/models/marts/    Gold layer (star schema)
dbt/seeds/           Reference data (payment types, channels)
dbt/tests/           Custom dbt tests
tests/               pytest
.github/workflows/   CI (lint, pytest, dbt build) and dbt docs to GitHub Pages
.github/actions/     Shared CI steps (dbt + sample data)
docker/airflow/      Airflow image (with dbt in its own virtual environment)
infra/               Terraform for the optional AWS resources (S3, IAM, Glue, Athena, billing alert)
infra/athena/        Example Athena queries on the bronze Parquet tables
docs/aws-s3.md       How to move bronze to Amazon S3 (with the IAM policy in docs/aws/)
docs/images/         Screenshots used in this README
docker-compose.yml
```

## License

[MIT](LICENSE)
