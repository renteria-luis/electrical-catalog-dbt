# electrical-catalog-dbt

Cleans and matches messy electrical supplier data into one catalog.

Contractors buy wire, breakers and transformers from several distributors, and each one writes its data its own way. The same vendor shows up spelled two ways, and wire is priced per foot in one file and per 100 feet in another. Until that is cleaned up, nobody can compare prices or trust a spending report.

This project works on two real public sources: electrical supply purchase records from the [City of Austin](https://data.austintexas.gov/d/3ebq-e9iz) (2009 onward) and a [577-page Graybar price list](https://online.ogs.ny.gov/purchase/spg/pdfdocs/3900022918PL_Graybar.pdf) from 2019.

## What it will do

- Clean the data: fix vendor names, units and formats, and flag duplicate rows
- Map both sources into one shared catalog
- Hold back bad rows before they reach a report, each with the reason it failed
- Check that the totals still add up after cleaning
- Show spending and price changes by product and distributor in a small dashboard

## What the data looks like

The Austin data is loaded and profiled: 19,479 lines from 2009 to 2026. A few things stood out ([full findings](docs/findings.md)):

- More than half the lines are transformers, described by kVA and voltage and almost never by part number.
- 17% of the lines have no quantity or unit price. Sometimes the quantity is typed into the free text instead.
- One vendor code switches from POWER SUPPLY INC to WESCO in 2017, and WESCO has a second code as well.

## Status

Started in December 2026.

- The Austin data is cleaned and checked: 19,476 lines go into the spend table, 3 exact duplicates are held back with a reason, and the result matches the city's own totals to the cent for every vendor and year.
- The Graybar price list is read in full: 17,293 of its 17,302 lines go into a shared catalog price table, and 9 are held back, each with the check it failed.
- Products are resolved inside the Austin data: 11,393 of the 19,476 lines map to one of 798 products, by part number or by attributes read from the text (a 25 kVA, single-phase, pole-mount transformer to spec E-1579, for example). The same product's price is compared across vendors and over time.
- 57 of those products match an item in the Graybar price list. All 47 matched by part number were the same item when checked by hand, and 8 of the 10 breakers matched by rating could stand in for what Austin bought. Most of the lines that don't match (10,749 of 11,328) are transformers and wire, and Graybar's contract list has no building wire and no utility transformers.

**[See the dashboard](https://renteria-luis.github.io/electrical-catalog-dbt/)**: spend by year and by vendor, plus the data checks for both sources. It's rebuilt from the live data every week.

Built with SQL and dbt on DuckDB, Python (Pydantic, pytest) and GitHub Actions. [How it works](docs/how-it-works.md) has the technical detail, [Data sources](docs/sources.md) covers where the data comes from and its terms, and [Decisions](docs/decisions.md) lists the choices made along the way and why.

<details>
<summary>Run it locally</summary>

You need [uv](https://docs.astral.sh/uv/).

```sh
make setup   # install dependencies and git hooks
make check   # lint, tests and dbt build
```

</details>

The code is under the MIT License; the data belongs to its publishers.
