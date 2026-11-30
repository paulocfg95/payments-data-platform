"""Check that the bronze storage (MinIO or Amazon S3) works with the current settings.

Writes a small JSON object and reads it back. It only uses the two S3 actions
the pipeline needs (PutObject and GetObject), so it also checks that the IAM
policy is enough. Re-running it replaces the same object.

Run it with:
    python -m src.load.storage_check
or inside the Airflow container:
    docker compose exec airflow-scheduler python -m src.load.storage_check
"""

from __future__ import annotations

import logging
import sys
from datetime import UTC, datetime

from botocore.exceptions import BotoCoreError, ClientError

from src.config import StorageConfig
from src.load.bronze import get_s3_client, read_json, write_json

logger = logging.getLogger(__name__)

CHECK_KEY = "bronze/_storage_check/check.json"


def describe_storage(config: StorageConfig) -> str:
    """Return a short, human readable name of the storage in use."""
    if config.endpoint_url:
        return f"MinIO / S3-compatible at {config.endpoint_url}"
    return f"Amazon S3 (region {config.region})"


def check_storage(client, bucket: str, now: datetime | None = None) -> dict:
    """Write a check object, read it back and return it. Raises on any error."""
    payload = {"check": "ok", "written_at": (now or datetime.now(UTC)).isoformat()}
    write_json(client, bucket, CHECK_KEY, payload)
    read_back = read_json(client, bucket, CHECK_KEY)
    if read_back != payload:
        raise RuntimeError(f"Read a different object than written: {read_back!r}")
    return read_back


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    config = StorageConfig.from_env()
    print(f"Bronze storage: {describe_storage(config)}, bucket '{config.bucket}'")
    try:
        check_storage(get_s3_client(config), config.bucket)
    except (ClientError, BotoCoreError, RuntimeError) as error:
        print(f"FAILED: {error}")
        return 1
    print(f"OK: wrote and read s3://{config.bucket}/{CHECK_KEY}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
