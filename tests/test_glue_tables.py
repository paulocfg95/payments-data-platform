"""The Glue tables (infra/bronze_tables.json) must match the Parquet schemas.

If they differ, Athena would read the Parquet files with wrong columns or types.
"""

import json
from pathlib import Path

import pyarrow as pa
import pytest

from src.load.parquet import SCHEMAS

TABLES_FILE = Path(__file__).parent.parent / "infra" / "bronze_tables.json"

# Parquet (pyarrow) type -> Glue / Athena type.
GLUE_TYPES = {pa.string(): "string", pa.float64(): "double"}


def _glue_tables() -> dict[str, list[dict]]:
    data = json.loads(TABLES_FILE.read_text(encoding="utf-8"))
    return {name: columns for name, columns in data.items() if not name.startswith("_")}


def test_same_tables_as_parquet_sources():
    assert set(_glue_tables()) == set(SCHEMAS)


@pytest.mark.parametrize("source", sorted(SCHEMAS))
def test_columns_and_types_match_the_parquet_schema(source):
    expected = [{"name": f.name, "type": GLUE_TYPES[f.type]} for f in SCHEMAS[source]]
    assert _glue_tables()[source] == expected
