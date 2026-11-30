"""Synthetic customer registry, with changes over time.

All data here is FAKE, generated with Faker (pt_BR locale).
No real person is represented.

- generate_customers(): the base registry. Always the same 500 customers.
- customers_on(day): the registry as it is at the end of `day`. Starting on
  CHANGES_FROM, a few customers change every day (new city and state, or
  individual -> business). These changes feed the SCD type 2 customer
  dimension in dbt.

Both functions are deterministic: the same day always gives the same data,
in any run order. Transactions reference customers by CPF.
"""

from __future__ import annotations

import random
from datetime import date, datetime, time, timedelta

from faker import Faker

CUSTOMER_SEED = 42
CUSTOMER_COUNT = 500

# Every customer is created before the first day of transactions.
CREATED_FROM = datetime(2024, 1, 1)
CREATED_TO = datetime(2026, 9, 30, 23, 59, 59)

SEGMENTS = ["individual", "business"]
SEGMENT_WEIGHTS = [0.85, 0.15]

# Customer changes (for SCD type 2).
CHANGES_FROM = date(2026, 10, 1)
CHANGES_PER_DAY = 3
SEGMENT_CHANGE_RATE = 0.2  # share of changes that are individual -> business


def generate_customers(count: int = CUSTOMER_COUNT, seed: int = CUSTOMER_SEED) -> list[dict]:
    """Return a list of fake customers. Same seed -> same customers."""
    fake = Faker("pt_BR")
    fake.seed_instance(seed)
    rng = random.Random(seed)

    # Dates come from our own random.Random, not from Faker: Faker's date
    # functions use randomness differently on different platforms, which
    # would break determinism between a laptop and the Airflow container.
    span_seconds = int((CREATED_TO - CREATED_FROM).total_seconds())

    customers = []
    for _ in range(count):
        created_at = CREATED_FROM + timedelta(seconds=rng.randrange(span_seconds))
        customers.append(
            {
                "cpf": fake.unique.cpf(),
                "name": fake.name(),
                "email": fake.unique.email(),
                "state": fake.estado_sigla(),
                "city": fake.city(),
                "created_at": created_at.isoformat(timespec="seconds"),
                "segment": rng.choices(SEGMENTS, weights=SEGMENT_WEIGHTS)[0],
            }
        )
    return customers


def customers_on(day: date) -> list[dict]:
    """Return the customer registry as it is at the end of `day`.

    Starts from the base registry and replays the changes of every day from
    CHANGES_FROM to `day`. Each customer has an `updated_at` field: the time of
    its last change, or `created_at` if it never changed.
    """
    customers = generate_customers()
    for customer in customers:
        customer["updated_at"] = customer["created_at"]

    current = CHANGES_FROM
    while current <= day:
        _apply_changes(customers, current)
        current += timedelta(days=1)
    return customers


def _apply_changes(customers: list[dict], day: date) -> None:
    """Change a few customers during `day` (in place)."""
    # A string seed is stable on every platform and does not share a
    # sequence with the transaction generator (which uses YYYYMMDD).
    rng = random.Random(f"customer-changes-{day.isoformat()}")
    seconds = sorted(rng.randrange(24 * 60 * 60) for _ in range(CHANGES_PER_DAY))

    for second in seconds:
        customer = rng.choice(customers)
        if customer["segment"] == "individual" and rng.random() < SEGMENT_CHANGE_RATE:
            customer["segment"] = "business"
        else:
            # Move to the city of another customer, so city and state match.
            other = rng.choice(customers)
            if (other["state"], other["city"]) == (customer["state"], customer["city"]):
                continue
            customer["state"] = other["state"]
            customer["city"] = other["city"]
        changed_at = datetime.combine(day, time()) + timedelta(seconds=second)
        customer["updated_at"] = changed_at.isoformat(timespec="seconds")
