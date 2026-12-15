"""Draw the samples of Austin lines to label by hand, once each.

The files are frozen: the script refuses to overwrite them, so the rules written later are
measured against labels made before those rules existed. See docs/labelling.md.

The main sample covers every class-item. The wire and breaker sample (--wire-breakers) adds
lines from those classes only, because the main sample holds just 5 wire and 2 breaker lines.
"""

import argparse
import csv
from pathlib import Path

import duckdb

from catalog_ingest.austin import PERSONAL_DETAILS

OUT = Path("labels/austin_label_sample.csv")
WIRE_BREAKER_OUT = Path("labels/austin_label_sample_wire_breakers.csv")

# Class-items for wire that carries current. Ties and anchors (28075), guy strand (28040) and
# cable accessories (28025) are left out: they hold no wire size or insulation to read.
WIRE_STRATA = [
    "28000",
    "28008",
    "28016",
    "28024",
    "28029",
    "28030",
    "28058",
    "28065",
    "28070",
    "28080",
    "28090",
    "28095",
]
BREAKER_STRATA = ["28514"]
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
    where (item_description is null or not regexp_matches(item_description, $personal))
        and (
            len($strata::varchar[]) = 0
            or list_contains($strata::varchar[], left(commodity_code, 5))
        )
        and not list_contains($exclude::varchar[], line_id)
        and (not $described_only or item_description is not null)
        and regexp_matches(coalesce(item_description, ''), $text_pattern)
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


def draw(
    con: duckdb.DuckDBPyConnection,
    size: int = 100,
    seed: str = "42",
    strata: list[str] | None = None,
    exclude: list[str] | None = None,
    described_only: bool = False,
    text_pattern: str = "",
) -> list[dict]:
    """Draw `size` lines; `strata` limits the class-items, `exclude` skips line ids and
    `text_pattern` keeps only lines whose description matches it (an empty one matches all)."""
    rel = con.sql(
        SAMPLE_SQL,
        params={
            "size": size,
            "seed": seed,
            "personal": PERSONAL_DETAILS.pattern,
            "strata": strata or [],
            "exclude": exclude or [],
            "described_only": described_only,
            "text_pattern": text_pattern,
        },
    )
    return [dict(zip(rel.columns, row, strict=True)) for row in rel.fetchall()]


def draw_wire_breakers(con: duckdb.DuckDBPyConnection, exclude: list[str]) -> list[dict]:
    """25 wire lines and 25 breaker lines with a description, none from the main sample.

    Lines with no description are left out: they have no attributes to read, and the main
    sample already measures how rules behave on them. Most lines in the breaker class are
    boxes, conduit and fittings, so the breaker half keeps only lines that say "breaker".
    This sample measures how well attributes are read, never how many breakers are found.
    """
    common = {"exclude": exclude, "described_only": True}
    wire = draw(con, size=25, strata=WIRE_STRATA, **common)
    breakers = draw(con, size=25, strata=BREAKER_STRATA, text_pattern="(?i)breaker", **common)
    return wire + breakers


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
    parser.add_argument("--wire-breakers", action="store_true", help="draw the second sample")
    args = parser.parse_args()

    con = duckdb.connect(args.db, read_only=True)
    if args.wire_breakers:
        with OUT.open() as handle:
            exclude = [row["line_id"] for row in csv.DictReader(handle)]
        rows, out = draw_wire_breakers(con, exclude), WIRE_BREAKER_OUT
    else:
        rows, out = draw(con), OUT
    write(rows, out)
    print(f"wrote {len(rows)} lines to {out}")


if __name__ == "__main__":
    main()
