.PHONY: setup lint test build check clean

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
