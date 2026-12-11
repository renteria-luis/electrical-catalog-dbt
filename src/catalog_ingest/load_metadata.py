"""Load a JSON file into a raw DuckDB table, with the source name, file hash and load time."""

import hashlib
from datetime import UTC, datetime
from pathlib import Path


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load(con, table, path, source, file_sha256=None, columns=None):
    """Replace the raw table with the file's rows, so loading the same file twice is safe.

    file_sha256 is the hash of the file the rows came from (the PDF, for parsed rows);
    columns fixes the column types instead of letting DuckDB guess them.
    """
    con.execute("create schema if not exists raw")
    options = ", columns = $columns" if columns else ""
    params = {
        "source": source,
        "sha": file_sha256 or sha256_of(path),
        "loaded_at": datetime.now(UTC),
        "path": str(path),
    }
    if columns:
        params["columns"] = columns
    con.execute(
        f"""
        create or replace table raw.{table} as
        select *, $source as _source, $sha as _file_sha256, $loaded_at as _loaded_at
        from read_json($path, format = 'array'{options})
        """,
        params,
    )
    return con.execute(f"select count(*) from raw.{table}").fetchone()[0]
