.PHONY: setup lint test build check clean ingest ingest-fixture profile site

export DBT_PROFILES_DIR := .

setup:
	uv sync
	uv run pre-commit install

lint:
	uv run ruff check .
	uv run ruff format --check .

test:
	uv run pytest

build:
	mkdir -p data
	uv run dbt build

check: lint test build

clean:
	uv run dbt clean

ingest:
	uv run python -m catalog_ingest.austin
	uv run python -m catalog_ingest.graybar

ingest-fixture:
	uv run python -m catalog_ingest.austin --from-file data/fixtures/austin_po_lines_sample.json

profile:
	for f in analyses/*.sql; do uv run dbt show --quiet --select $$(basename $$f .sql) --limit 30; done

site:
	uv run dbt docs generate --static
	uv run python -m catalog_ingest.dashboard --out site/index.html
	mkdir -p site/dbt-docs
	cp target/static_index.html site/dbt-docs/index.html
