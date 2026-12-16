# How it works

Python reads the two inputs SQL cannot: the paged Socrata API and the tables inside the PDF. Everything after that is SQL in dbt, running on DuckDB.

1. Ingest. Both sources land in DuckDB with the source name, load time and file hash on every row, so loading the same file twice replaces the first load. The PDF is read character by character: each character goes to the column its position falls in, because long text runs into the next column without a space. The raw data gets profiled before any modelling.
2. Staging. One model per source. Units of measure map through a seed that carries the multiplier (per foot, per 100, per 1,000). Vendors resolve by vendor code, and two codes merge only through a reviewed seed. Duplicates are flagged with a reason and kept.
3. Quarantine. A row that breaks a rule leaves the clean path with a reason code. Pydantic checks PDF rows as they are parsed, and the Austin rules run in dbt. Clean plus quarantined rows must add back to staging in row count and in dollars.
4. Products and prices. The same product is resolved across distributors and years from parsed attributes (kVA, phase and voltage for transformers; gauge and insulation for wire), and its price is tracked over time. Austin products match the Graybar list by manufacturer part number, and breakers with no part number by amps, poles and voltage. A product with no match keeps the reason.
5. Metrics. Spend and price tables, each with a written definition, are checked against totals the Austin API computes itself, and they feed the dashboard.
6. Dashboard. A short Python script reads the spend tables and writes one static HTML page with Vega-Lite charts. A GitHub Actions workflow downloads the live data, runs dbt, builds the page and the dbt docs, and publishes both on GitHub Pages on every push and every Monday.

## Layout

```text
src/catalog_ingest/   Python: ingest, schema checks, dashboard page, label sample
models/staging/       one model per source
models/intermediate/  parsing and matching steps
models/marts/         dimension, fact and metric tables
seeds/                mapping tables: units of measure, vendor merges, vendor types
data_tests/           singular dbt tests
analyses/             profiling queries
tests/                pytest suite
labels/               hand-labelled lines and catalog matches used to measure the rules
```

dbt reads `profiles.yml` from the repository root and writes the warehouse to `data/warehouse.duckdb`. Set `DUCKDB_PATH` to put it somewhere else.

`Dockerfile` and `compose.yaml` run the same steps in a container through `scripts/pipeline.sh`: `full` downloads and builds everything, `sample` uses the committed lines, and any other argument runs as a command inside the image.
