# The whole pipeline in one image: load the data into DuckDB, then dbt build.
FROM python:3.12-slim

COPY --from=ghcr.io/astral-sh/uv:0.13.7 /uv /usr/local/bin/uv

WORKDIR /app
ENV UV_PROJECT_ENVIRONMENT=/opt/venv \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_NO_CACHE=1 \
    PATH="/opt/venv/bin:$PATH" \
    DBT_PROFILES_DIR=/app \
    DUCKDB_PATH=/app/warehouse/warehouse.duckdb

# Dependencies first, so a change to the code doesn't reinstall them
COPY pyproject.toml uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

COPY README.md ./
COPY src ./src
RUN uv sync --locked --no-dev

COPY dbt_project.yml profiles.yml ./
COPY models ./models
COPY seeds ./seeds
COPY labels ./labels
COPY data_tests ./data_tests
COPY analyses ./analyses
COPY data/fixtures ./data/fixtures
COPY scripts/pipeline.sh ./scripts/pipeline.sh

# Run as a normal user; dbt writes target/ and logs/ next to the project
RUN useradd --create-home pipeline \
    && mkdir -p /app/warehouse \
    && chown -R pipeline /app
USER pipeline

ENTRYPOINT ["sh", "scripts/pipeline.sh"]
CMD ["full"]
