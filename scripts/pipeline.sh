#!/bin/sh
# Loads the data into DuckDB and runs every dbt model and test, in one command.
#   full    download the Austin data and the Graybar PDF, then dbt build (the default)
#   sample  load the 500 committed Austin lines and skip the models that need the full data
# Anything else runs as a command, for example: dbt show --inline "select * from fct_austin_spend"
set -eu

case "${1:-full}" in
    full)
        python -m catalog_ingest.austin
        python -m catalog_ingest.graybar
        dbt build
        ;;
    sample)
        python -m catalog_ingest.austin --from-file data/fixtures/austin_po_lines_sample.json
        dbt build --exclude tag:full_data
        ;;
    *)
        exec "$@"
        ;;
esac
