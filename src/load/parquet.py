"""Write a Parquet copy of the bronze files, for SQL queries on the data lake (Athena).

The JSON files stay the source of truth: the raw layer loads them. The Parquet copy
has the same rows and the same values, in a columnar and compressed format:

    bronze/parquet/<source>/dt=YYYY-MM-DD/<file>.parquet

Why a separate prefix: a query engine like Athena reads every file under a table
location, so JSON and Parquet files can not share the same folder. The prefix is
still under bronze/, so the pipeline IAM policy and the lifecycle rule cover it.

Each source has a fixed schema. Without it, a day where a column is always null
would get a different type, and queries over many days would fail. The types are
the ones the JSON already has (numbers stay numbers, text stays text): there is no
business transformation here, only a different file format.
"""

from __future__ import annotations

import io
import logging
from datetime import date

import pyarrow as pa
import pyarrow.parquet as pq

logger = logging.getLogger(__name__)

PARQUET_PREFIX = "bronze/parquet"

SCHEMAS: dict[str, pa.Schema] = {
    "bcb_sgs": pa.schema(
        [
            # Not in the JSON rows: it comes from the file name (one file per series).
            ("series_name", pa.string()),
            ("data", pa.string()),  # date as sent by the BCB API (dd/MM/yyyy)
            ("valor", pa.string()),  # value as sent by the BCB API
        ]
    ),
    "customers": pa.schema(
        [
            ("cpf", pa.string()),
            ("name", pa.string()),
            ("email", pa.string()),
            ("state", pa.string()),
            ("city", pa.string()),
            ("created_at", pa.string()),
            ("segment", pa.string()),
            ("updated_at", pa.string()),
        ]
    ),
    "transactions": pa.schema(
        [
            ("transaction_id", pa.string()),
            ("customer_cpf", pa.string()),
            ("transaction_at", pa.string()),
            ("payment_type", pa.string()),
            ("channel", pa.string()),
            ("amount", pa.float64()),
            ("fee", pa.float64()),
            ("status", pa.string()),
        ]
    ),
}


def build_parquet_key(source: str, partition_date: date, name: str) -> str:
    """Return the object key of the Parquet copy of one bronze file."""
    return f"{PARQUET_PREFIX}/{source}/dt={partition_date.isoformat()}/{name}.parquet"


def to_parquet_bytes(source: str, rows: list[dict], extra: dict | None = None) -> bytes:
    """Convert JSON rows to Parquet bytes with the fixed schema of `source`.

    `extra` adds the same values to every row (for example the series name).
    Fields that are not in the schema are ignored; missing fields become null.
    """
    if source not in SCHEMAS:
        raise ValueError(f"No Parquet schema for source {source!r}")
    if extra:
        rows = [{**row, **extra} for row in rows]
    table = pa.Table.from_pylist(rows, schema=SCHEMAS[source])
    buffer = io.BytesIO()
    pq.write_table(table, buffer, compression="snappy")
    return buffer.getvalue()


def write_parquet(
    client,
    bucket: str,
    source: str,
    partition_date: date,
    name: str,
    rows: list[dict],
    extra: dict | None = None,
) -> str:
    """Write the Parquet copy of one bronze file, replacing any old copy.

    Returns the object key. A re-run of the same day writes the same key,
    so it stays idempotent, like the JSON file.
    """
    key = build_parquet_key(source, partition_date, name)
    body = to_parquet_bytes(source, rows, extra)
    client.put_object(
        Bucket=bucket, Key=key, Body=body, ContentType="application/vnd.apache.parquet"
    )
    logger.info("Wrote s3://%s/%s (%d rows, %d bytes)", bucket, key, len(rows), len(body))
    return key


def read_parquet(client, bucket: str, key: str) -> pa.Table:
    """Read a Parquet object from the bucket (used by tests and checks)."""
    body = client.get_object(Bucket=bucket, Key=key)["Body"].read()
    return pq.read_table(io.BytesIO(body))
