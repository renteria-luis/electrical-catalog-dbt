from decimal import Decimal

import pytest

from catalog_ingest.graybar import check_row, group_lines, parse_page, split_columns

# A made-up line laid out like the PDF: where each column's text starts, in PDF points.
STARTS = {
    "stock_number": 27.1,
    "description": 94.0,
    "price_uom": 371.1,
    "manufacturer": 410.0,
    "part_number": 545.3,
    "category": 711.7,
    "list_price": 809.0,
    "category_discount": 905.0,
    "deeper_discount": 930.0,
    "combined_discount": 990.0,
    "contract_price": 1050.0,
}
LINE = {
    "stock_number": "12345678",
    "description": "TEST SWITCH 20A",
    "price_uom": "100",
    "manufacturer": "TEST MAKER",
    "part_number": "AB-1/2",
    "category": "Electrical",
    "list_price": "$ 100.00",
    "category_discount": "9%",
    "deeper_discount": "20.00%",
    "combined_discount": "29.00%",
    "contract_price": "$ 72.80",  # 100 x 0.91 x 0.80
}
HEADER = [
    {"text": text, "x0": x}
    for text, x in [
        ("#", 393.4),
        ("PC00000", 410.0),
        ("Effective", 580.2),
        ("2/5/2019", 760.4),
        ("(UOM)", 364.1),
        ("Manufacturer's", 558.0),
        ("Product", 713.6),
        ("List", 816.3),
    ]
]


def chars(text, x, top, width=5.0):
    """Characters as pdfplumber reports them, spaces included (the PDF prints them)."""
    return [
        {"text": ch, "x0": x + i * width, "x1": x + (i + 1) * width, "top": top}
        for i, ch in enumerate(text)
    ]


def printed_line(top=222.4, **changes):
    values = {**LINE, **changes}
    return [c for name, x in STARTS.items() for c in chars(values[name], x, top)]


def row(**changes):
    return {
        "page": 1,
        "line": 1,
        "contract_number": "PC00000",
        "price_list_date": "2019-02-05",
        **LINE,
        **changes,
    }


def test_a_good_row_passes_with_real_types():
    checked, reasons = check_row(row())
    assert reasons is None
    assert checked.price_uom == 100
    assert checked.list_price == Decimal("100.00")
    assert checked.category_discount == Decimal("0.09")


@pytest.mark.parametrize(
    "changes, reason",
    [
        ({"price_uom": ""}, "missing_price_uom"),
        ({"price_uom": "12"}, "bad_price_uom"),
        ({"list_price": "$ 1O0.00"}, "bad_list_price"),
        ({"stock_number": "1234567"}, "bad_stock_number"),
        ({"description": ""}, "missing_description"),
        ({"combined_discount": "30.00%"}, "combined_discount_mismatch"),
        ({"contract_price": "$ 80.00"}, "price_math"),
        # a negative deeper discount that pushes the price above list
        (
            {
                "deeper_discount": "-64.84%",
                "combined_discount": "-55.84%",
                "contract_price": "$ 150.00",
            },
            "price_above_list",
        ),
    ],
)
def test_a_bad_row_gets_a_reason(changes, reason):
    checked, reasons = check_row(row(**changes))
    assert checked is None
    assert reasons[0] == reason


def test_price_math_allows_rounding_of_the_printed_discounts():
    # 2.08 x 0.91 x 0.6736 = 1.27497..., printed as 1.28
    checked, reasons = check_row(
        row(
            list_price="$ 2.08",
            deeper_discount="32.64%",
            combined_discount="41.64%",
            contract_price="$ 1.28",
        )
    )
    assert reasons is None


def test_a_part_number_running_past_its_column_stays_in_it():
    line = printed_line(part_number="FP30-48IN-BLACK-12PC")  # ends right before the category
    columns = split_columns(line)
    assert columns["part_number"] == "FP30-48IN-BLACK-12PC"
    assert columns["category"] == "Electrical"


def test_lines_group_despite_baseline_drift():
    lines = group_lines(
        printed_line(top=222.4)[:5] + printed_line(top=223.8)[5:] + printed_line(top=236.8)
    )
    assert len(lines) == 2


def test_every_line_on_a_page_is_kept_or_rejected():
    chars_on_page = printed_line(top=222.4) + printed_line(top=236.8, price_uom="")
    kept, rejected, log = parse_page(7, chars_on_page, HEADER)
    assert [r["stock_number"] for r in kept] == ["12345678"]
    assert kept[0]["price_list_date"] == "2019-02-05"
    assert rejected[0]["reason"] == "missing_price_uom"
    assert log == {"page": 7, "lines_read": 2, "rows_kept": 1, "rows_rejected": 1}


def test_a_page_with_an_unknown_layout_rejects_every_line():
    kept, rejected, log = parse_page(1, printed_line(), words=[])
    assert kept == []
    assert rejected[0]["reason"] == "unknown_layout"
    assert log["rows_rejected"] == 1
