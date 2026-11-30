"""Tests for the bronze storage check, using a fake S3 (moto)."""

from datetime import UTC, datetime

import boto3
import pytest
from botocore.exceptions import ClientError
from moto import mock_aws

from src.config import StorageConfig
from src.load.storage_check import CHECK_KEY, check_storage, describe_storage

BUCKET = "test-bronze"


@pytest.fixture
def s3(monkeypatch):
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    with mock_aws():
        client = boto3.client("s3", region_name="us-east-1")
        client.create_bucket(Bucket=BUCKET)
        yield client


def test_check_writes_and_reads_the_check_object(s3):
    now = datetime(2026, 12, 1, 12, 0, tzinfo=UTC)
    result = check_storage(s3, BUCKET, now=now)

    assert result == {"check": "ok", "written_at": "2026-12-01T12:00:00+00:00"}
    keys = [o["Key"] for o in s3.list_objects_v2(Bucket=BUCKET)["Contents"]]
    assert keys == [CHECK_KEY]


def test_check_is_idempotent(s3):
    check_storage(s3, BUCKET)
    check_storage(s3, BUCKET)
    assert s3.list_objects_v2(Bucket=BUCKET)["KeyCount"] == 1


def test_check_fails_when_bucket_is_missing(s3):
    with pytest.raises(ClientError):
        check_storage(s3, "bucket-that-does-not-exist")


def test_check_key_is_inside_the_bronze_prefix():
    # The IAM policy only allows bronze/*, so the check must write there too.
    assert CHECK_KEY.startswith("bronze/")


def test_describe_storage():
    minio = StorageConfig(bucket="datalake", endpoint_url="http://minio:9000", region="us-east-1")
    aws = StorageConfig(bucket="my-bucket", endpoint_url=None, region="sa-east-1")
    assert "MinIO" in describe_storage(minio)
    assert describe_storage(aws) == "Amazon S3 (region sa-east-1)"
