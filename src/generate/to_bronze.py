"""Job: generate one day of synthetic data and save it to bronze."""

from __future__ import annotations

import logging
from datetime import date

from src.generate.customers import customers_on
from src.generate.transactions import generate_transactions
from src.load.bronze import build_bronze_key, write_json
from src.load.parquet import write_parquet

logger = logging.getLogger(__name__)


def generate_day_to_bronze(day: date, s3_client, bucket: str) -> dict[str, str]:
    """Write the customer snapshot and the transactions of `day` to bronze.

    The customer snapshot is the registry at the end of `day`, with the
    changes of that day (see customers_on).

    Both files go to the daily partition and are replaced on a re-run.
    A Parquet copy of each file is written too, for SQL queries on the data lake.
    Returns the keys of the JSON files (the ones the raw layer loads) by source name.
    """
    customers = customers_on(day)
    transactions = generate_transactions(day, customers)

    keys = {
        "customers": build_bronze_key("customers", day, "customers.json"),
        "transactions": build_bronze_key("transactions", day, "transactions.json"),
    }
    write_json(s3_client, bucket, keys["customers"], customers)
    write_json(s3_client, bucket, keys["transactions"], transactions)
    write_parquet(s3_client, bucket, "customers", day, "customers", customers)
    write_parquet(s3_client, bucket, "transactions", day, "transactions", transactions)

    logger.info("Day %s: %d customers, %d transactions", day, len(customers), len(transactions))
    return keys
