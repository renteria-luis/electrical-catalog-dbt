"""Build the one-page dashboard from the dbt tables in DuckDB.

Writes a static HTML file with the numbers inlined, so it can be hosted anywhere
(GitHub Pages here). Charts use Vega-Lite from a CDN.
"""

import argparse
import json
from datetime import date
from pathlib import Path

import duckdb

REPO_URL = "https://github.com/renteria-luis/electrical-catalog-dbt"
DATA_URL = "https://data.austintexas.gov/d/3ebq-e9iz"

QUERIES = {
    "totals": """
        select
            cast(sum(spend) as double) as spend,
            sum(line_count) as lines,
            count(distinct vendor_group_code) as vendors,
            min(award_year) as first_year,
            max(award_year) as last_year
        from fct_austin_spend
    """,
    "by_year": """
        select award_year, vendor_type, cast(sum(spend) as double) as spend
        from fct_austin_spend
        group by all
        order by award_year
    """,
    "top_vendors": """
        select vendor_group_name, vendor_type, cast(sum(spend) as double) as spend
        from fct_austin_spend
        group by all
        order by spend desc
        limit 10
    """,
    "held_back": """
        select quarantine_reason, count(*) as lines, cast(sum(line_total) as double) as dollars
        from austin_po_lines_quarantine
        group by all
        order by lines desc
    """,
    "checks": """
        select
            (select count(*) from stg_austin__po_lines) as lines_in,
            (select sum(line_count) from fct_austin_spend) as lines_clean,
            (select count(*) from austin_po_lines_quarantine) as lines_held_back,
            (select cast(sum(total_amount) as double)
                from stg_austin__control_totals) as city_total,
            (select cast(sum(spend) as double) from fct_austin_spend)
                + (select coalesce(cast(sum(line_total) as double), 0)
                    from austin_po_lines_quarantine) as our_total
    """,
    "blanket": """
        select quantity_source, count(*) as lines
        from int_austin__po_lines_parsed
        group by all
    """,
}

PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Austin electrical purchases</title>
<script src="https://cdn.jsdelivr.net/npm/vega@6"></script>
<script src="https://cdn.jsdelivr.net/npm/vega-lite@6"></script>
<script src="https://cdn.jsdelivr.net/npm/vega-embed@7"></script>
<style>
  body {{ font-family: system-ui, sans-serif; max-width: 960px; margin: 2rem auto;
         padding: 0 1rem; color: #1f2933; line-height: 1.5; }}
  h1 {{ margin-bottom: 0.2rem; }}
  .links a {{ margin-right: 1.2rem; }}
  .tiles {{ display: flex; gap: 1rem; flex-wrap: wrap; margin: 1.5rem 0; }}
  .tile {{ flex: 1; min-width: 150px; border: 1px solid #d9e2ec; border-radius: 8px;
          padding: 0.8rem 1rem; }}
  .tile b {{ display: block; font-size: 1.5rem; }}
  table {{ border-collapse: collapse; margin: 0.5rem 0 1.5rem; }}
  td, th {{ border-bottom: 1px solid #d9e2ec; padding: 0.35rem 0.8rem; text-align: left; }}
  td.num {{ text-align: right; }}
  .note {{ color: #52606d; font-size: 0.9rem; }}
</style>
</head>
<body>
<h1>Austin electrical purchases</h1>
<p class="links"><a href="{repo_url}">Source code</a><a href="dbt-docs/">Model docs (dbt)</a>
<a href="{data_url}">Raw data</a></p>
<p>Electrical supply purchase lines from the City of Austin, cleaned and checked with dbt.
Each number on this page comes from the tables in the repo, rebuilt from the city's API on
every update.</p>

<div class="tiles">
  <div class="tile"><b>{spend}</b>spend, {first_year} to {last_year}</div>
  <div class="tile"><b>{lines}</b>purchase lines</div>
  <div class="tile"><b>{vendors}</b>vendors</div>
</div>

<h2>Spend by year</h2>
<div id="by-year"></div>

<h2>Top 10 vendors</h2>
<div id="top-vendors"></div>
<p class="note">Vendor codes that belong to the same company are merged from a reviewed list.
Vendor type is set by hand for the larger vendors; the rest are unclassified.</p>

<h2>Data checks</h2>
<table>
  <tr><td>Lines loaded from the city</td><td class="num">{lines_in}</td></tr>
  <tr><td>Lines in the spend table</td><td class="num">{lines_clean}</td></tr>
  <tr><td>Lines held back</td><td class="num">{lines_held_back}</td></tr>
  <tr><td>City's own total (from its API)</td><td class="num">{city_total}</td></tr>
  <tr><td>Spend table plus held-back lines</td><td class="num">{our_total}</td></tr>
</table>

<h3>Lines held back, by reason</h3>
<table>
  <tr><th>Reason</th><th>Lines</th><th>Dollars</th></tr>
  {held_back_rows}
</table>

<h3>Blanket lines</h3>
<p>{blanket_text}</p>

<p class="note">Data: City of Austin, Texas, data.austintexas.gov. Built {built}.</p>

<script>
vegaEmbed("#by-year", {by_year_spec}, {{actions: false}});
vegaEmbed("#top-vendors", {top_vendors_spec}, {{actions: false}});
</script>
</body>
</html>
"""


def money(value: float) -> str:
    if value >= 1_000_000:
        return f"${value / 1_000_000:,.1f}M"
    return f"${value:,.0f}"


def fetch(con: duckdb.DuckDBPyConnection, query: str) -> list[dict]:
    rel = con.sql(query)
    return [dict(zip(rel.columns, row, strict=True)) for row in rel.fetchall()]


def chart_spec(rows: list[dict], x: dict, y: dict) -> str:
    spec = {
        "$schema": "https://vega.github.io/schema/vega-lite/v6.json",
        "width": "container",
        "height": 300,
        "data": {"values": rows},
        "mark": "bar",
        "encoding": {
            "x": x,
            "y": y,
            "color": {"field": "vendor_type", "type": "nominal", "title": "Vendor type"},
            "tooltip": [
                {"field": "vendor_type", "title": "Type"},
                {"field": "spend", "format": "$,.0f", "title": "Spend"},
            ],
        },
    }
    return json.dumps(spec).replace("</", "<\\/")


def render(con: duckdb.DuckDBPyConnection) -> str:
    data = {name: fetch(con, query) for name, query in QUERIES.items()}
    totals = data["totals"][0]
    checks = data["checks"][0]
    blanket = {row["quantity_source"]: row["lines"] for row in data["blanket"]}

    held_back_rows = "\n  ".join(
        f"<tr><td>{row['quarantine_reason']}</td><td class='num'>{row['lines']:,}</td>"
        f"<td class='num'>{money(row['dollars'])}</td></tr>"
        for row in data["held_back"]
    )
    zero_lines = sum(blanket.values()) - blanket.get("field", 0)
    read_from_text = blanket.get("text_qty", 0) + blanket.get("text_price", 0)
    blanket_text = (
        f"{zero_lines:,} lines came in with quantity 0 and price 0. For {read_from_text:,} of "
        "them the quantity or unit price was read back out of the free text. The rest still "
        "count toward spend, but not toward price comparisons."
    )

    by_year = chart_spec(
        data["by_year"],
        x={"field": "award_year", "type": "ordinal", "title": None},
        y={"field": "spend", "type": "quantitative", "aggregate": "sum", "title": "Spend ($)"},
    )
    top_vendors = chart_spec(
        data["top_vendors"],
        x={"field": "spend", "type": "quantitative", "title": "Spend ($)"},
        y={"field": "vendor_group_name", "type": "nominal", "sort": "-x", "title": None},
    )

    return PAGE.format(
        repo_url=REPO_URL,
        data_url=DATA_URL,
        spend=money(totals["spend"]),
        first_year=totals["first_year"],
        last_year=totals["last_year"],
        lines=f"{totals['lines']:,}",
        vendors=f"{totals['vendors']:,}",
        lines_in=f"{checks['lines_in']:,}",
        lines_clean=f"{checks['lines_clean']:,}",
        lines_held_back=f"{checks['lines_held_back']:,}",
        city_total=f"${checks['city_total']:,.2f}",
        our_total=f"${checks['our_total']:,.2f}",
        held_back_rows=held_back_rows,
        blanket_text=blanket_text,
        built=date.today().isoformat(),
        by_year_spec=by_year,
        top_vendors_spec=top_vendors,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", default="data/warehouse.duckdb")
    parser.add_argument("--out", default="site/index.html")
    args = parser.parse_args()

    con = duckdb.connect(args.db, read_only=True)
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(render(con))
    print(f"wrote {out}")


if __name__ == "__main__":
    main()
