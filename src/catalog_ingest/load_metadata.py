"""Metadata recorded for every raw file the ingest step lands.

The SHA-256 of the file is the load key: reloading a file with the same hash
replaces the earlier load instead of adding a second copy of the rows.
"""

from __future__ import annotations

import hashlib
from datetime import UTC, datetime
from pathlib import Path

from pydantic import BaseModel, Field


class LoadMetadata(BaseModel):
    source: str = Field(min_length=1)
    file_name: str = Field(min_length=1)
    file_sha256: str = Field(pattern=r"^[0-9a-f]{64}$")
    row_count: int | None = Field(default=None, ge=0)
    loaded_at: datetime


def sha256_of(path: Path, chunk_size: int = 1 << 20) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(chunk_size), b""):
            digest.update(chunk)
    return digest.hexdigest()


def describe_file(
    path: Path,
    source: str,
    row_count: int | None = None,
    now: datetime | None = None,
) -> LoadMetadata:
    return LoadMetadata(
        source=source,
        file_name=path.name,
        file_sha256=sha256_of(path),
        row_count=row_count,
        loaded_at=now or datetime.now(UTC),
    )
