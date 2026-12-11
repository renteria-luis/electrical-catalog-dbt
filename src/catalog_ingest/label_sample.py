"""Draw the sample of Austin lines to label by hand, once.

The file is frozen: the script refuses to overwrite it, so the rules written later are
measured against labels made before those rules existed. See docs/labelling.md.
"""

import argparse
import csv
from pathlib import Path

import duckdb

from catalog_ingest.austin import PERSONAL_DETAILS

OUT = Path("labels/austin_label_sample.csv")
LABEL_COLUMNS = [
    "product_type",
    "kva",
    "phase",
    "mount",
    "voltage",
    "wire_size",
    "conductor",
    "insulation",
    "amps",
    "poles",
    "notes",
]

# Strata are NIGP class-items (first 5 digits of the commodity code). Each stratum gets seats in
# proportion to the square root of its size, so transformers (over half the lines) do not fill
# the whole sample. Seats are rounded by largest remainder so they add up to exactly $size.
SAMPLE_SQL = """
with lines as (
    select
        line_id,
        left(commodity_code, 5) as stratum,
        commodity_code,
        commodity_description,
        item_description,
        quantity,
        unit_code,
        unit_price,
        line_total,
        vendor_name,
        award_date
    from int_austin__po_lines_clean
    where item_description is null or not regexp_matches(item_description, $personal)
),

strata as (
    select stratum, count(*) as line_count, sqrt(count(*)) as weight
    from lines
    group by stratum
),

quotas as (
    select stratum, line_count, $size * weight / sum(weight) over () as exact_seats
    from strata
),

rounded as (
    select
        stratum,
        line_count,
        floor(exact_seats) as base_seats,
        row_number() over (order by exact_seats - floor(exact_seats) desc, stratum)
            as remainder_rank,
        $size - sum(floor(exact_seats)) over () as leftover_seats
    from quotas
),

seats as (
    select
        stratum,
        least(line_count, base_seats + if(remainder_rank <= leftover_seats, 1, 0)) as seats
    from rounded
),

shuffled as (
    select
        *,
        row_number() over (partition by stratum order by md5(line_id || $seed)) as pick
    from lines
)

select shuffled.* exclude (pick)
from shuffled
inner join seats on shuffled.stratum = seats.stratum
where shuffled.pick <= seats.seats
order by shuffled.stratum, shuffled.line_id
"""


def draw(con: duckdb.DuckDBPyConnection, size: int = 100, seed: str = "42") -> list[dict]:
    rel = con.sql(
        SAMPLE_SQL, params={"size": size, "seed": seed, "personal": PERSONAL_DETAILS.pattern}
    )
    return [dict(zip(rel.columns, row, strict=True)) for row in rel.fetchall()]


def write(rows: list[dict], path: Path) -> None:
    if path.exists():
        raise SystemExit(f"{path} already exists and is frozen; delete it by hand to redraw")
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=[*rows[0], *LABEL_COLUMNS], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default="data/warehouse.duckdb")
    parser.add_argument("--out", default=str(OUT))
    args = parser.parse_args()

    rows = draw(duckdb.connect(args.db, read_only=True))
    write(rows, Path(args.out))
    print(f"wrote {len(rows)} lines to {args.out}")


if __name__ == "__main__":
    main()
