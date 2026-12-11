"""Download the City of Austin purchase lines for electrical supplies and load them into DuckDB.

Usage:
    python -m catalog_ingest.austin                  # download from the API, then load
    python -m catalog_ingest.austin --from-file F    # load a saved file (CI uses the fixture)
"""

import argparse
import json
import os
import random
import re
from datetime import UTC, datetime
from pathlib import Path

import duckdb
import requests

from catalog_ingest.load_metadata import sha256_of

API_URL = "https://data.austintexas.gov/resource/3ebq-e9iz.json"
# NIGP class 280 is electrical cable and wire, 285 is electrical equipment and supplies.
ELECTRICAL = "starts_with(commodity, '280') OR starts_with(commodity, '285')"
PAGE_SIZE = 5000

RAW_DIR = Path("data/raw")
LINES_FILE = RAW_DIR / "austin_po_lines.json"
TOTALS_FILE = RAW_DIR / "austin_control_totals.json"
FIXTURE_FILE = Path("data/fixtures/austin_po_lines_sample.json")
# phone numbers (with or without area code) and the words that come before a staff name
PERSONAL_DETAILS = re.compile(
    r"\d{3}[-. )]*\d{3}[-. ]\d{4}|\b\d{3}-\d{4}\b|(?i:\b(?:buyer|requestor|requested by|attn)\b)"
)


def get(params):
    response = requests.get(API_URL, params=params, timeout=60)
    response.raise_for_status()
    return response.json()


def fetch_page(offset, limit=PAGE_SIZE):
    return get({"$where": ELECTRICAL, "$order": ":id", "$limit": limit, "$offset": offset})


def fetch_all(fetch=fetch_page, page_size=PAGE_SIZE):
    rows = []
    offset = 0
    while True:
        page = fetch(offset, page_size)
        rows.extend(page)
        if len(page) < page_size:
            return rows
        offset += page_size


def fetch_control_totals():
    # Totals computed by the API itself, used later to check our own sums.
    return get(
        {
            "$select": "vendor_code, date_extract_y(award_date) as award_year, "
            "count(*) as line_count, sum(itm_tot_am) as total_amount",
            "$where": ELECTRICAL,
            "$group": "vendor_code, award_year",
            "$limit": 50000,
        }
    )


def load(con, table, path, source):
    """Replace the raw table with the file's rows, so loading the same file twice is safe."""
    con.execute("create schema if not exists raw")
    con.execute(
        f"""
        create or replace table raw.{table} as
        select *, ? as _source, ? as _file_sha256, ? as _loaded_at
        from read_json(?, format = 'array')
        """,
        [source, sha256_of(path), datetime.now(UTC), str(path)],
    )
    return con.execute(f"select count(*) from raw.{table}").fetchone()[0]


def make_fixture(rows, size=500, seed=42):
    """A small random sample of real rows for CI, skipping lines with a phone number or a name."""
    candidates = [
        row for row in rows if not PERSONAL_DETAILS.search(row.get("extended_description") or "")
    ]
    return random.Random(seed).sample(candidates, min(size, len(candidates)))


def save(rows, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(rows, indent=1) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--from-file", type=Path, help="load this JSON file instead of the API")
    parser.add_argument("--write-fixture", action="store_true", help="refresh the CI sample")
    args = parser.parse_args()

    if args.from_file:
        lines_path, totals_path = args.from_file, None
    else:
        lines = fetch_all()
        save(lines, LINES_FILE)
        save(fetch_control_totals(), TOTALS_FILE)
        lines_path, totals_path = LINES_FILE, TOTALS_FILE
        if args.write_fixture:
            save(make_fixture(lines), FIXTURE_FILE)

    db_path = Path(os.environ.get("DUCKDB_PATH", "data/warehouse.duckdb"))
    db_path.parent.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(str(db_path))
    count = load(con, "austin_po_lines", lines_path, "austin_open_data")
    print(f"raw.austin_po_lines: {count} rows from {lines_path}")
    if totals_path:
        count = load(con, "austin_control_totals", totals_path, "austin_open_data_soql")
        print(f"raw.austin_control_totals: {count} rows")
    con.close()


if __name__ == "__main__":
    main()
