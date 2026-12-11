# Data sources

| Source | Contents | Format |
|---|---|---|
| City of Austin, [Purchase Order Quantity Price detail for Commodity/Goods procurements](https://data.austintexas.gov/d/3ebq-e9iz) | Purchase-order lines since October 2009. The project keeps the lines under NIGP commodity codes 280 (electrical cable and wire) and 285 (electrical equipment and supplies). Austin Energy purchases are not in the dataset. | JSON from the Socrata API |
| Graybar Electric, [NYS OGS contract price list](https://online.ogs.ny.gov/purchase/spg/pdfdocs/3900022918PL_Graybar.pdf) | The price list Graybar filed under New York State contract PC67228, effective 2019-02-05: 577 pages of part numbers, manufacturers, categories, list prices, discounts and contract prices. | PDF |

The Graybar prices are from 2019. They describe that date only, so they are never compared with what Austin paid in other years or read as current prices.

Neither source is stored in this repository; the ingest scripts download them from the publishers. CI runs on a small committed sample of real Austin rows. Nothing from the Graybar PDF is committed: the New York State Office of General Services site gives no terms for reusing its documents, and the list is Graybar's. CI tests the parser on made-up lines, and the workflow that builds the dashboard parses the full list. The Austin portal lists no license for the dataset and credits it to the City of Austin, Texas (data.austintexas.gov).
