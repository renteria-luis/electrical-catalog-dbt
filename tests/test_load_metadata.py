import hashlib
from datetime import UTC, datetime

import pytest
from pydantic import ValidationError

from catalog_ingest.load_metadata import LoadMetadata, describe_file, sha256_of


def test_hash_matches_hashlib(tmp_path):
    raw = tmp_path / "lines.json"
    raw.write_bytes(b'[{"vendor": "WESCO"}]')
    assert sha256_of(raw) == hashlib.sha256(b'[{"vendor": "WESCO"}]').hexdigest()


def test_same_bytes_give_same_load_key(tmp_path):
    first = tmp_path / "a.json"
    second = tmp_path / "b.json"
    first.write_bytes(b"same content")
    second.write_bytes(b"same content")
    assert sha256_of(first) == sha256_of(second)


def test_one_changed_byte_changes_the_load_key(tmp_path):
    first = tmp_path / "a.json"
    second = tmp_path / "b.json"
    first.write_bytes(b"price 0.1547")
    second.write_bytes(b"price 0.1548")
    assert sha256_of(first) != sha256_of(second)


def test_hash_is_stable_across_chunk_sizes(tmp_path):
    raw = tmp_path / "big.bin"
    raw.write_bytes(bytes(range(256)) * 5000)
    assert sha256_of(raw, chunk_size=7) == sha256_of(raw)


def test_describe_file_records_source_and_utc_time(tmp_path):
    raw = tmp_path / "graybar.pdf"
    raw.write_bytes(b"%PDF-1.4")
    fixed = datetime(2026, 12, 10, 12, 0, tzinfo=UTC)
    meta = describe_file(raw, source="graybar_nys_ogs", row_count=3, now=fixed)
    assert meta.file_name == "graybar.pdf"
    assert meta.source == "graybar_nys_ogs"
    assert meta.row_count == 3
    assert meta.loaded_at == fixed


def test_negative_row_count_is_rejected():
    with pytest.raises(ValidationError):
        LoadMetadata(
            source="austin_po_lines",
            file_name="lines.json",
            file_sha256="0" * 64,
            row_count=-1,
            loaded_at=datetime.now(UTC),
        )


def test_malformed_hash_is_rejected():
    with pytest.raises(ValidationError):
        LoadMetadata(
            source="austin_po_lines",
            file_name="lines.json",
            file_sha256="not-a-hash",
            loaded_at=datetime.now(UTC),
        )
