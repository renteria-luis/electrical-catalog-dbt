import duckdb

from catalog_ingest.dashboard import money, render


def test_money_rounds_to_millions_above_one_million():
    assert money(528_471_232.42) == "$528.5M"
    assert money(950.0) == "$950"


def test_render_fills_every_number():
    con = duckdb.connect()
    con.sql("create table stg_austin__control_totals as select 150.00 as total_amount")
    con.sql("create table stg_austin__po_lines as select range as id from range(3)")
    con.sql("""
        create table fct_austin_spend as
        select 2020 as award_year, 'A1' as vendor_group_code, 'ACME SUPPLY' as vendor_group_name,
            'distributor' as vendor_type, 2 as line_count, 100.00 as spend
    """)
    con.sql("""
        create table austin_po_lines_quarantine as
        select 'exact_duplicate' as quarantine_reason, 50.00 as line_total
    """)
    con.sql("""
        create table int_austin__po_lines_parsed as
        select * from (values ('field'), ('text_qty'), ('none')) as t(quantity_source)
    """)

    page = render(con)

    assert "ACME SUPPLY" in page
    assert "exact_duplicate" in page
    assert "$150.00" in page  # city total and our total both show
    assert "2 lines came in with quantity 0" in page
    assert "{" not in page.split("<body>")[1].split("<script>")[0]  # no unfilled placeholder
