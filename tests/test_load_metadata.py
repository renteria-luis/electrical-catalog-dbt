import hashlib

from catalog_ingest.load_metadata import sha256_of


def test_hash_matches_hashlib(tmp_path):
    raw = tmp_path / "lines.json"
    raw.write_bytes(b'[{"vendor": "WESCO"}]')
    assert sha256_of(raw) == hashlib.sha256(b'[{"vendor": "WESCO"}]').hexdigest()


def test_one_changed_byte_changes_the_hash(tmp_path):
    first = tmp_path / "a.json"
    second = tmp_path / "b.json"
    first.write_bytes(b"price 0.1547")
    second.write_bytes(b"price 0.1548")
    assert sha256_of(first) != sha256_of(second)
