import duckdb
import pytest

from catalog_ingest.label_sample import draw, write


def make_lines(con):
    # 300 lines in class-item 28586 and 30 in 28012; one line carries a phone number
    con.sql("""
        create table int_austin__po_lines_clean as
        select
            'L' || range as line_id,
            case when range < 300 then '28586' else '28012' end as commodity_code,
            'desc' as commodity_description,
            case when range = 5 then 'call 512-555-0100' else 'item ' || range end
                as item_description,
            1 as quantity, 'EA' as unit_code, 1.0 as unit_price, 1.0 as line_total,
            'ACME' as vendor_name, date '2020-01-01' as award_date
        from range(330)
    """)


def test_draw_is_exact_size_repeatable_and_spread_across_strata():
    con = duckdb.connect()
    make_lines(con)

    first = draw(con, size=20)
    second = draw(con, size=20)

    assert len(first) == 20
    assert first == second
    assert {row["stratum"] for row in first} == {"28586", "28012"}
    assert all("512-555" not in row["item_description"] for row in first)


def test_write_refuses_to_overwrite(tmp_path):
    path = tmp_path / "sample.csv"
    write([{"line_id": "L1"}], path)
    with pytest.raises(SystemExit):
        write([{"line_id": "L2"}], path)


def test_draw_can_keep_some_strata_and_skip_lines_already_drawn():
    con = duckdb.connect()
    make_lines(con)

    rows = draw(con, size=10, strata=["28012"], exclude=["L311"], text_pattern="item 31")

    # class-item 28012 holds L300 to L329; "item 31" keeps L310 to L319, minus the excluded one
    assert {row["line_id"] for row in rows} == {f"L31{i}" for i in range(10)} - {"L311"}


def test_draw_can_keep_only_lines_with_a_description():
    con = duckdb.connect()
    make_lines(con)
    con.sql("update int_austin__po_lines_clean set item_description = null where line_id = 'L320'")

    every_line = draw(con, size=30, strata=["28012"])
    described = draw(con, size=30, strata=["28012"], described_only=True)

    assert "L320" in {row["line_id"] for row in every_line}
    assert "L320" not in {row["line_id"] for row in described}
