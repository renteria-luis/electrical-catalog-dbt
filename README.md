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

Started in December 2026. The Austin data is loaded, profiled and typed, and it still adds up to the same lines and dollars as the source. The cleaning models come next, so there are no results yet.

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
