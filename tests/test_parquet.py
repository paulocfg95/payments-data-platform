"""Tests for the Parquet copy of the bronze files, using a fake S3 (moto)."""

import io
from datetime import date

import boto3
import pyarrow as pa
import pyarrow.parquet as pq
import pytest
from moto import mock_aws

from src.load.parquet import (
    SCHEMAS,
    build_parquet_key,
    read_parquet,
    to_parquet_bytes,
    write_parquet,
)

BUCKET = "test-datalake"
DAY = date(2026, 11, 5)

TRANSACTION = {
    "transaction_id": "t-1",
    "customer_cpf": "123.456.789-09",
    "transaction_at": "2026-11-05T10:15:00",
    "payment_type": "pix",
    "channel": "app",
    "amount": 150.25,
    "fee": 0.0,
    "status": "approved",
}


def _read_bytes(data: bytes) -> pa.Table:
    return pq.read_table(io.BytesIO(data))


@pytest.fixture
def s3(monkeypatch):
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    with mock_aws():
        client = boto3.client("s3", region_name="us-east-1")
        client.create_bucket(Bucket=BUCKET)
        yield client


def test_parquet_key_is_under_bronze_in_its_own_prefix():
    key = build_parquet_key("transactions", DAY, "transactions")
    assert key == "bronze/parquet/transactions/dt=2026-11-05/transactions.parquet"


def test_rows_round_trip_with_the_fixed_schema(s3):
    key = write_parquet(s3, BUCKET, "transactions", DAY, "transactions", [TRANSACTION])
    table = read_parquet(s3, BUCKET, key)

    assert table.schema.equals(SCHEMAS["transactions"])
    assert table.to_pylist() == [TRANSACTION]


def test_amount_and_fee_are_numbers():
    schema = SCHEMAS["transactions"]
    assert schema.field("amount").type == pa.float64()
    assert schema.field("fee").type == pa.float64()


def test_null_values_keep_the_column_type():
    """A day where a column is always null must keep the same schema."""
    rows = [{**TRANSACTION, "amount": None, "customer_cpf": None}]
    read = _read_bytes(to_parquet_bytes("transactions", rows))
    assert read.schema.equals(SCHEMAS["transactions"])
    assert read.column("amount").to_pylist() == [None]


def test_empty_day_writes_an_empty_file_with_the_schema(s3):
    key = write_parquet(s3, BUCKET, "bcb_sgs", DAY, "selic", [], extra={"series_name": "selic"})
    table = read_parquet(s3, BUCKET, key)
    assert table.num_rows == 0
    assert table.schema.equals(SCHEMAS["bcb_sgs"])


def test_unknown_fields_are_ignored_and_missing_fields_are_null():
    rows = [{"cpf": "1", "name": "Fake", "unexpected": "x"}]
    read = _read_bytes(to_parquet_bytes("customers", rows))
    assert read.column_names == SCHEMAS["customers"].names
    assert read.to_pylist()[0]["email"] is None


def test_rewrite_replaces_the_file(s3):
    write_parquet(s3, BUCKET, "transactions", DAY, "transactions", [TRANSACTION])
    write_parquet(s3, BUCKET, "transactions", DAY, "transactions", [TRANSACTION, TRANSACTION])

    assert s3.list_objects_v2(Bucket=BUCKET)["KeyCount"] == 1
    key = build_parquet_key("transactions", DAY, "transactions")
    assert read_parquet(s3, BUCKET, key).num_rows == 2


def test_unknown_source_is_rejected():
    with pytest.raises(ValueError):
        to_parquet_bytes("payments", [])
