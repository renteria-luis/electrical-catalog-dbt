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
