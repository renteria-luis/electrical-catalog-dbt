import json

import duckdb

from catalog_ingest.austin import fetch_all, make_fixture
from catalog_ingest.load_metadata import load


def test_fetch_all_pages_until_a_short_page():
    pages = {0: [{"n": 1}, {"n": 2}], 2: [{"n": 3}, {"n": 4}], 4: [{"n": 5}]}
    calls = []

    def fake_fetch(offset, limit):
        calls.append(offset)
        return pages[offset]

    rows = fetch_all(fake_fetch, page_size=2)
    assert [row["n"] for row in rows] == [1, 2, 3, 4, 5]
    assert calls == [0, 2, 4]


def test_fetch_all_stops_on_an_empty_page():
    rows = fetch_all(lambda offset, limit: [{"n": 1}, {"n": 2}] if offset == 0 else [], 2)
    assert len(rows) == 2


def test_loading_the_same_file_twice_keeps_one_copy(tmp_path):
    path = tmp_path / "lines.json"
    path.write_text(
        json.dumps([{"commodity": "28530", "itm_tot_am": "12.5"}, {"commodity": "28010"}])
    )
    con = duckdb.connect()
    assert load(con, "lines", path, "test") == 2
    assert load(con, "lines", path, "test") == 2
    columns = [row[0] for row in con.execute("describe raw.lines").fetchall()]
    assert {"_source", "_file_sha256", "_loaded_at"} <= set(columns)


def test_fixture_skips_lines_with_phone_numbers_or_names_and_is_repeatable():
    rows = [{"extended_description": f"line {i}"} for i in range(50)]
    rows.append({"extended_description": "WO 523180 call 512-438-9766"})
    rows.append({"extended_description": "buyer jane doe @512555-0100"})
    rows.append({"extended_description": "REQUESTOR: JOHN ROE"})
    rows.append({"extended_description": "Buyer: Jane Doe 555-0100"})
    sample = make_fixture(rows, size=60)
    assert len(sample) == 50
    assert make_fixture(rows, size=10) == make_fixture(rows, size=10)
