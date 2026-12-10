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

## Status

Started in December 2026. The setup and automated checks are in place, but no data is loaded yet, so there are no results to show.

Built with SQL and dbt on DuckDB, Python (Pydantic, pytest) and GitHub Actions. [How it works](docs/how-it-works.md) has the technical detail, and [Data sources](docs/sources.md) covers where the data comes from and its terms.

<details>
<summary>Run it locally</summary>

You need [uv](https://docs.astral.sh/uv/).

```sh
make setup   # install dependencies and git hooks
make check   # lint, tests and dbt build
```

</details>

The code is under the MIT License; the data belongs to its publishers.
