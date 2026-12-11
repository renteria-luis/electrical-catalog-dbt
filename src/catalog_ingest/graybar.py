"""Parse the Graybar price list PDF, check every row, and load rows, rejects and a page log.

Usage:
    python -m catalog_ingest.graybar                  # download the PDF, then parse and load
    python -m catalog_ingest.graybar --from-file F    # parse a PDF already on disk
"""

import argparse
import json
import os
import re
from decimal import Decimal
from pathlib import Path
from typing import Annotated, Literal

import duckdb
import pdfplumber
import requests
from pydantic import BaseModel, BeforeValidator, ConfigDict, Field, ValidationError, model_validator
from pydantic_core import PydanticCustomError

from catalog_ingest.load_metadata import load, sha256_of

PDF_URL = "https://online.ogs.ny.gov/purchase/spg/pdfdocs/3900022918PL_Graybar.pdf"
RAW_DIR = Path("data/raw")
PDF_FILE = RAW_DIR / "graybar_price_list.pdf"

# Where each column starts on the page, in PDF points, measured on all 577 pages.
# A character belongs to the column its centre falls in. Text that runs past its column
# (a long part number) stays in its own column as long as it stops before the next one.
COLUMNS = [
    ("stock_number", 0),
    ("description", 80),
    ("price_uom", 361),
    ("manufacturer", 400),
    ("part_number", 545),
    ("category", 711),
    ("list_price", 807),
    ("category_discount", 887),
    ("deeper_discount", 922),
    ("combined_discount", 983),
    ("contract_price", 1042.5),
]
# Header words and where they sit; a page without them has a layout this parser doesn't know.
HEADER_WORDS = {"(UOM)": 364.1, "Manufacturer's": 558.0, "Product": 713.6, "List": 816.3}
ROWS_TOP, ROWS_BOTTOM = 215, 670  # between the column headers and the "n of 577" footer
SAME_LINE = 3  # characters whose tops differ by less than this are on one line

# 1 cent for rounding, plus the error from discounts printed with two decimals (0.005% each).
PRICE_TOLERANCE = (Decimal("0.01"), Decimal("0.0001"))


def to_money(value):
    text = str(value).strip()
    if not re.fullmatch(r"\$\s*[0-9,]+\.[0-9]{2}", text):
        raise ValueError(f"not a dollar amount: {text!r}")
    return Decimal(text.replace("$", "").replace(",", "").strip())


def to_share(value):
    text = str(value).strip()
    if not re.fullmatch(r"-?[0-9]+(\.[0-9]+)?%", text):
        raise ValueError(f"not a percentage: {text!r}")
    return Decimal(text[:-1]) / 100


def to_int(value):
    text = str(value).strip()
    return int(text) if text.isdigit() else text


Money = Annotated[Decimal, BeforeValidator(to_money), Field(gt=0)]
Share = Annotated[Decimal, BeforeValidator(to_share)]
Text = Annotated[str, Field(min_length=1)]


class PriceListRow(BaseModel):
    """One line of the price list, as it must look before it can enter the catalog."""

    model_config = ConfigDict(str_strip_whitespace=True, frozen=True)

    page: int
    line: int
    contract_number: Text
    price_list_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    stock_number: str = Field(pattern=r"^\d{8}$")
    description: Text
    price_uom: Annotated[Literal[1, 100, 1000], BeforeValidator(to_int)]
    manufacturer: Text
    part_number: Text
    category: Text
    list_price: Money
    category_discount: Share
    deeper_discount: Share
    combined_discount: Share
    contract_price: Money

    @model_validator(mode="after")
    def prices_agree(self):
        if self.combined_discount != self.category_discount + self.deeper_discount:
            raise PydanticCustomError(
                "combined_discount_mismatch", "combined discount is not the sum of the two"
            )
        if self.contract_price > self.list_price:
            raise PydanticCustomError("price_above_list", "contract price is above list price")
        expected = self.list_price * (1 - self.category_discount) * (1 - self.deeper_discount)
        cents, share = PRICE_TOLERANCE
        if abs(self.contract_price - expected) > cents + self.list_price * share:
            raise PydanticCustomError(
                "price_math", "contract price doesn't follow from list price and discounts"
            )
        return self


def reasons_for(error, raw):
    """Reason codes for a rejected row: missing_<field>, bad_<field>, or a price check's code."""
    reasons = []
    for item in error.errors():
        if item["loc"]:
            field = item["loc"][0]
            reasons.append(
                f"missing_{field}" if not str(raw.get(field, "")).strip() else f"bad_{field}"
            )
        else:
            reasons.append(item["type"])
    return list(dict.fromkeys(reasons))


def check_row(raw):
    """Return (row, None) when the row passes, or (None, reasons) when it doesn't."""
    try:
        return PriceListRow(**raw), None
    except ValidationError as error:
        return None, reasons_for(error, raw)


def group_lines(chars):
    """Group characters into printed lines; baselines on one line drift by a point or so."""
    lines = []
    for char in sorted(chars, key=lambda c: c["top"]):
        if lines and char["top"] - lines[-1][0]["top"] < SAME_LINE:
            lines[-1].append(char)
        else:
            lines.append([char])
    return lines


def split_columns(line):
    """Turn one printed line into {column: text} using the column start positions."""
    texts = {name: "" for name, _ in COLUMNS}
    for char in sorted(line, key=lambda c: c["x0"]):
        centre = (char["x0"] + char["x1"]) / 2
        name = [name for name, start in COLUMNS if centre >= start][-1]
        texts[name] += char["text"]
    # the PDF prints its own space characters, several in a row where a cell is padded
    return {name: " ".join(text.split()) for name, text in texts.items()}


def read_header(words):
    """Contract number and price-list date from the page header, or None if the layout differs."""
    for text, x in HEADER_WORDS.items():
        if not any(w["text"] == text and abs(w["x0"] - x) < 2 for w in words):
            return None
    texts = [w["text"] for w in words]
    try:
        contract = texts[texts.index("#") + 1]
        month, day, year = texts[texts.index("Effective") + 1].split("/")
    except (ValueError, IndexError):
        return None
    return {"contract_number": contract, "price_list_date": f"{year}-{int(month):02}-{int(day):02}"}


def parse_page(number, chars, words):
    """Check every line printed between the header and the footer of one page."""
    header = read_header(words)
    kept, rejected = [], []
    lines = group_lines(c for c in chars if ROWS_TOP < c["top"] < ROWS_BOTTOM)
    for line_number, line in enumerate(lines, start=1):
        raw = {"page": number, "line": line_number, **split_columns(line)}
        if header is None:
            rejected.append({**raw, "reason": "unknown_layout", "all_reasons": "unknown_layout"})
            continue
        row, reasons = check_row({**raw, **header})
        if row:
            kept.append(row.model_dump(mode="json"))
        else:
            rejected.append({**raw, "reason": reasons[0], "all_reasons": ";".join(reasons)})
    log = {
        "page": number,
        "lines_read": len(lines),
        "rows_kept": len(kept),
        "rows_rejected": len(rejected),
    }
    return kept, rejected, log


def parse_pdf(path):
    kept, rejected, logs = [], [], []
    with pdfplumber.open(path) as pdf:
        for number, page in enumerate(pdf.pages, start=1):
            page_kept, page_rejected, log = parse_page(number, page.chars, page.extract_words())
            kept += page_kept
            rejected += page_rejected
            logs.append(log)
            page.close()  # frees the page's cached characters
    return kept, rejected, logs


def download(path=PDF_FILE):
    response = requests.get(PDF_URL, timeout=120)
    response.raise_for_status()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(response.content)
    return path


ROW_COLUMNS = {
    "page": "INTEGER",
    "line": "INTEGER",
    "contract_number": "VARCHAR",
    "price_list_date": "DATE",
    "stock_number": "VARCHAR",
    "description": "VARCHAR",
    "price_uom": "INTEGER",
    "manufacturer": "VARCHAR",
    "part_number": "VARCHAR",
    "category": "VARCHAR",
    "list_price": "DECIMAL(18,2)",
    "category_discount": "DECIMAL(9,4)",
    "deeper_discount": "DECIMAL(9,4)",
    "combined_discount": "DECIMAL(9,4)",
    "contract_price": "DECIMAL(18,2)",
}
# Rejected rows keep every field as printed, so a person can see what was wrong.
REJECT_COLUMNS = {
    "page": "INTEGER",
    "line": "INTEGER",
    **{name: "VARCHAR" for name, _ in COLUMNS},
    "reason": "VARCHAR",
    "all_reasons": "VARCHAR",
}
LOG_COLUMNS = {
    "page": "INTEGER",
    "lines_read": "INTEGER",
    "rows_kept": "INTEGER",
    "rows_rejected": "INTEGER",
}


def save_and_load(con, pdf_path, kept, rejected, logs):
    """Write the three outputs next to the PDF and load them, tagged with the PDF's hash."""
    pdf_sha = sha256_of(pdf_path)
    outputs = [
        ("graybar_price_list", kept, ROW_COLUMNS),
        ("graybar_price_list_rejects", rejected, REJECT_COLUMNS),
        ("graybar_parse_log", logs, LOG_COLUMNS),
    ]
    counts = {}
    for table, rows, columns in outputs:
        path = RAW_DIR / f"{table}.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(rows) + "\n")
        counts[table] = load(con, table, path, "graybar_nys_ogs_pdf", pdf_sha, columns)
    return counts


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--from-file", type=Path, help="parse this PDF instead of downloading it")
    args = parser.parse_args()

    pdf_path = args.from_file or download()
    kept, rejected, logs = parse_pdf(pdf_path)

    db_path = Path(os.environ.get("DUCKDB_PATH", "data/warehouse.duckdb"))
    db_path.parent.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(str(db_path))
    for table, count in save_and_load(con, pdf_path, kept, rejected, logs).items():
        print(f"raw.{table}: {count} rows")
    con.close()


if __name__ == "__main__":
    main()
