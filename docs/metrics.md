# Metric definitions

Each metric below has a definition, a grain, what is in and out, the edge cases, how the number is checked before anyone sees it, and the questions to settle with whoever owns it. The open questions are the ones to take to product or operations before a dashboard goes live; until they are answered, the current choice is written next to them.

## Spend

`fct_austin_spend`, on the dashboard as spend by year, by vendor and by vendor type.

- Definition: The sum of `line_total` over clean purchase lines, by the calendar year of the award date.
- Grain: One row per city vendor code and award year. That is the grain of the totals the city's API computes itself, so the two can be compared row by row.
- In: Lines under NIGP commodity codes starting 280 or 285 (electrical). Out: Austin Energy, which the publisher leaves out, and lines held back in `austin_po_lines_quarantine` (3 exact copies today).
- Blanket lines: They count at the line total the city recorded. The quantity and price read back from their text never change spend.
- Edge cases: A zero-value line counts as zero. A vendor code that changed owners (POWER SUPPLY INC became WESCO in 2017) stays one code, and two codes become one vendor only through the reviewed `vendor_merge` seed. The year is the award year of the purchase order, not the year of delivery or payment.
- Checks: Clean plus held-back lines add back to staging in rows and dollars. Spend plus held-back dollars equals the city's own total for every vendor-year pair, to the cent. Both are dbt tests that fail the build.
- Open questions:
  - Calendar year or the city's fiscal year (October to September)? Calendar year for now.
  - If the city confirms that two identical lines were two real orders, do they come back into spend? They stay held back for now.
  - Is the award the right moment to count spend, or should it follow invoices? Award, because there is no invoice data.

## Vendor price comparison

`fct_product_vendor_price`.

- Definition: For one product in one award year: each vendor group's spend divided by the quantity it sold, in base units (each or foot), next to the cheapest vendor's price. `price_vs_lowest` of 1.25 means 25% above the cheapest.
- Grain: One row per product, award year, base unit and vendor group.
- In: Lines resolved to a product, with a unit code in `uom_map` and a price and quantity above zero. Out: Blanket lines whose quantity was read from the text, which carry no unit code, and lines with no product.
- Edge cases: "EA" can mean one foot on one line and a 300-foot cut on another; `warn_extreme_price_change` keeps those in view. Refurbished and used transformers are separate products. A product with one vendor in a year shows 1.0, which says nothing, so comparisons filter on `vendor_count > 1`.
- Checks: `fct_purchase_line` adds up to the clean lines in rows and dollars; the grain is tested unique; the table has an enforced contract.
- Open questions:
  - Weight by quantity (now) or give every purchase the same weight?
  - Austin's "M" is read as a foot; `warn_unit_m_priced_per_thousand` lists lines where it looks like 1,000 feet. Who can confirm the city's meaning?
  - Freight billed on its own line is not spread over the items. Should it be?

## Price change

`fct_product_price_change`.

- Definition: Each priced purchase of a product next to the purchase before it, in the same base unit (LAG by award date): the change in price per base unit, in dollars and percent.
- Grain: One row per priced purchase line.
- Edge cases: The first purchase has no previous one. Purchases on the same day, often on the same purchase order, are zero days apart, so their difference is not a change over time; changes over time filter on `days_since_previous > 0`. `vendor_changed` marks a change of seller.
- Open questions: Compare with the previous purchase from anyone (now), or from the same vendor? Adjust for inflation over 17 years?

## Product resolution and catalog match

`fct_purchase_line` and `fct_product_catalog_match`.

- Definitions: Resolution rate: clean lines with a product over all clean lines. Match rate: products with a Graybar match over all products.
- How they are reported: Always with the reason breakdown (`unresolved_reason`, `miss_reason`) and, for matches, the precision from the hand review in `labels/catalog_match_review.csv`. A rate on its own hides whether the misses are a rules problem or a catalog that doesn't sell the product.
- Open questions: Count products, lines or dollars? A rate by dollars would be dominated by transformers, which Graybar doesn't sell.

## Data checks on the dashboard

These numbers show whether the tables can be trusted; they are counts, not business metrics.

- Purchase lines and vendors (the tiles): clean lines in `fct_austin_spend`, and vendor groups after the reviewed merge.
- Lines loaded, in the spend table and held back: rows in `stg_austin__po_lines`, in `fct_austin_spend` and in `austin_po_lines_quarantine`. The first equals the other two added together.
- The city's own total and ours: the sum of the city's yearly totals per vendor, taken from its API when the data is loaded, next to spend plus held-back dollars. They must be equal to the cent, or the build fails before the page is published.
- Lines held back, by reason: count and dollars per `quarantine_reason`.
- Blanket lines: lines by `quantity_source`, that is, whether the quantity came from the quantity field, from "QTY" in the text, from an "@ $" price in the text, or could not be read.
- Graybar: pages read, lines printed, rows kept in `fct_catalog_price`, manufacturers after the reviewed name seed, and lines held back by the check they failed. Pages and printed lines come from the parse log; kept plus held back equals lines printed, which a dbt test checks.

## Subscription metrics (spec only)

The data here is public procurement data, so it has no subscriptions. These are the definitions to bring to a first meeting about a software company's revenue dashboard, with no numbers.

### ARR

- Definition: The yearly value of recurring subscription fees on active contracts at a date: the monthly recurring fee times 12, after recurring discounts.
- Grain: One row per customer account per month end. ARR on any date is then a sum, and the change between two dates can be explained line by line.
- In: Subscription fees for seats and modules. Out: One-time onboarding and implementation fees, hardware, and anything billed once.
- Edge cases:
  - A multi-year contract paid up front counts its yearly value, not the cash received.
  - An upgrade mid-month changes ARR on its effective date.
  - Ramp pricing and free months: count the rate in force each month, or the full rate? Ask.
  - A trial counts once it is paid.
  - Two accounts that merge after an acquisition go through a reviewed mapping table, the same way two vendor codes merge here, so their history moves with them.
  - Customers billed in USD and CAD convert at a fixed planning rate, so exchange rates don't show up as growth.
- Checks: Month-end ARR ties to the billing system's recurring revenue times 12, within a tolerance agreed in advance. Every change between two month ends is classed as new, expansion, contraction, churn or reactivation, and the start plus the changes equals the end, to the cent.

### NRR

- Definition: ARR today from the customers who were active 12 months ago, divided by those customers' ARR 12 months ago. It includes expansion, contraction and churn, and leaves out new customers.
- Grain: One row per customer in the cohort, then one ratio per month.
- Edge cases: A customer that left and came back inside the 12 months: counted as retained or as a reactivation? A price increase: expansion, or shown on its own line? Merged accounts are mapped before the cohort is built.
- Checks: The cohort's starting ARR equals the ARR snapshot from 12 months ago for those customers, and the ending ARR equals the start plus expansion minus contraction and churn.

### Product usage

- Candidate definitions: Active accounts per week (at least one purchase order or requisition created by a person), purchase orders per active account, and the share of order lines that matched a catalog item.
- Grain: One row per account per week.
- Questions: Does logging in count as activity, or only creating or approving an order? Do orders created through an integration count? How are internal, demo and test accounts kept out?

### Questions for product and operations before building any of these

1. Who owns each number, and where does its definition live when it changes?
2. Which system holds contract value: the CRM or billing? When they disagree, which wins?
3. Calendar or fiscal months?
4. Which past number must the new table reproduce, so we can show it matches before anyone relies on it?
