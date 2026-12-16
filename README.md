# electrical-catalog-dbt

Cleans and matches messy electrical supplier data into one catalog.

Contractors buy wire, breakers and transformers from several distributors, and each one writes its data its own way. The same vendor shows up spelled two ways, and wire is priced per foot in one file and per 1,000 feet in another. Until that is cleaned up, nobody can compare prices or trust a spending report.

This project works on two real public sources: electrical supply purchase records from the [City of Austin](https://data.austintexas.gov/d/3ebq-e9iz) (2009 onward) and a [577-page Graybar price list](https://online.ogs.ny.gov/purchase/spg/pdfdocs/3900022918PL_Graybar.pdf) from 2019.

**[See the dashboard](https://renteria-luis.github.io/electrical-catalog-dbt/)**: spend by year and by vendor, plus the data checks for both sources, rebuilt from the live data every week.

## Before and after

Real Austin lines, as published and after cleaning:

| As published | After |
|---|---|
| Quantity 0, price $0, total $185.35, text "QTY 500 FT- XHHW12STWH500 . . CU XHHW #12 STR WHITE 500 '" | 500 feet at $0.3707 a foot, read from the text; product: 12 AWG copper XHHW wire |
| 0.5 MFT of UL1007 18 AWG wire at $46.31 | $0.04631 a foot, so it compares with wire sold by the foot |
| PRIESTER-MELL & NICHOLSON INC. (874 lines) and PRIESTER-MELL & NICHOLSON INC (1,545 lines) | one vendor |
| "TRANSFORMER, DISTRIBUTION, SINGLE PHASE, POLE MOUNT, DOE, 25KVA, 120/240 VOLT, ..." | one product: spec E-1579, 25 kVA, single phase, pole mount, 120/240 V. Six vendors sold it in 2024, four of them for $2,948 to $2,950 |

## Results

- 19,479 Austin lines in: 19,476 clean and 3 exact copies held back with a reason. Clean plus held back matches the city's own totals to the cent for all 1,254 vendor-year pairs.
- 893 of the 3,306 lines with no quantity get their quantity and price back from the free text.
- 11,393 lines (58%) resolve to one of 798 products, by part number or by attributes read from the text. On 150 lines labelled by hand, the rules get the product type right on 89 of 100, and kVA, mount and poles right on every labelled line.
- The Graybar list is read in full: 17,293 of 17,302 lines kept and 9 held back, each with the check it failed.
- 57 Austin products match an item in the Graybar list. All 47 matched by part number were the same item when checked by hand, and 8 of the 10 breakers matched by rating could stand in for what Austin bought. Most of the lines that don't match (10,749 of 11,328) are transformers and wire, and Graybar's contract list has no building wire and no utility transformers.
- 138 dbt data tests, 6 dbt unit tests and 26 pytest tests. GitHub Actions runs pytest and the dbt tests that fit a committed sample of real lines on every push, and every dbt test on the full data on each merge to main and every Monday.

## How it's built

SQL and dbt on DuckDB, Python (requests, pdfplumber, Pydantic, pytest) and GitHub Actions.

```mermaid
flowchart LR
    api[Austin API] --> stg_a[staging] --> parse[read quantities<br/>from text] --> flags[flag duplicates] --> clean[clean lines]
    flags --> quarantine[held back,<br/>with a reason]
    clean --> spend[spend by vendor<br/>and year] --> dash[dashboard]
    clean --> attrs[product attributes] --> products[products and<br/>prices]
    pdf[Graybar PDF] --> pydantic[Pydantic checks] --> catalog[catalog prices]
    products --> match[catalog match]
    catalog --> match
```

[How it works](docs/how-it-works.md) has the technical detail, [Metrics](docs/metrics.md) defines every number on the dashboard, [Data sources](docs/sources.md) covers where the data comes from and its terms, and [Decisions](docs/decisions.md) lists the choices made along the way and why.

<details>
<summary>Run it locally</summary>

With [uv](https://docs.astral.sh/uv/):

```sh
make setup   # install dependencies and git hooks
make ingest  # download the Austin data and the Graybar PDF
make check   # lint, tests and dbt build
```

Or with Docker, in one command:

```sh
docker compose run --rm pipeline          # download, load and dbt build
docker compose run --rm pipeline sample   # the committed sample lines, no download
```

</details>

The code is under the MIT License; the data belongs to its publishers.
