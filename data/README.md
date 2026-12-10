# data

Raw downloads and the local DuckDB warehouse (`warehouse.duckdb`) are written here and are not committed. The ingest scripts will download each source from its publisher.

`fixtures/` will hold a small sample of real rows from each source, committed so CI can run `dbt build` without downloading anything.
