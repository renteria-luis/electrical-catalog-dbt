# What the Austin data looks like

Measured on the full download (19,479 lines, October 2009 to October 2026, $528,471,232.42 in total). Each number comes from a query in `analyses/`; run `make profile` to reproduce them.

## More than half the lines are transformers

10,789 lines (55.4%) mention a transformer in a description field. They are distribution transformers described by their attributes, often with a city spec number:

- `TRANSFORMER, DISTRIBUTION, SINGLE PHASE, POLE MOUNT, DOE, 50KVA, 120/240 VOLT, 3 WIRE, ...`
- `TRANSFORMER, DISTRIBUTION, SINGLE PHASE, PAD MOUNT, 50 KVA, 120/240 VOLT, WITH BAYONET FUSING, PER SPEC E-1581 ...`

Only 169 of them carry anything that looks like a part number, so matching them to a distributor catalog by part number won't get far. They have to be grouped by kVA, phase, mount and voltage instead. The upside is that the same description repeats a lot (the 50 kVA pole-mount unit alone is on 1,624 lines), which makes it easy to follow one product's price over the years.

## 17% of lines have no quantity or price

3,306 lines have quantity 0, unit price 0 and no unit of measure, yet every one of them has a dollar total. The real quantity is sometimes typed into the free-text description, in all kinds of formats:

- `QTY (2000) - PN: XHVWT14GN - 14 AWG XH TIN VW-1 GN GREEN`
- `20 EA P&S SS8 SMOOTH 302SS 1G DUPLEX - Catalog # 78500712910 @ $1.00 = $20.00`
- `PN: B22SH120SS4 - QTY: 50FT - BLTD 1-5/8X120 12GA SS4 SLTD CHNL`

685 of those lines say "QTY" somewhere, 330 have an "@ $" price, and 627 have no text at all. Spend totals are safe either way, but price per unit needs the quantity parsed out of the text first.

## Vendor codes and vendor names don't line up

25 vendor codes carry more than one legal name, and a few vendors have more than one code:

| Vendor code | Names on the lines | Lines |
|---|---|---|
| PRI3766500 | `PRIESTER-MELL & NICHOLSON INC` and `...INC.` (same company, one period apart) | 1,545 + 874 |
| VC0000100372 | `POWER SUPPLY INC` until 2017, then `WESCO DISTRIBUTION, INC.` | 1,214 + 841 |
| WES7035690 | `WESCO DISTRIBUTION INC` (a second WESCO code, 2009 to 2012) | 29 |
| CON1261500 | `CONSOLIDATED ELECTRICAL DISTRIBUTERS INC` (misspelled) until 2013, then spelled right | 15 + 21 |
| V00000916971 | `CONSOLIDATED ELECTRICAL DISTRIBUTORS INC` (a second CED code) | 34 |

So the vendor code can't be trusted as "one company", and neither can the name. Merging codes will go through a reviewed mapping table, not fuzzy matching.

## Exact duplicates are rare, loose ones are misleading

Only 3 groups (6 lines) are identical in every column. Drop the description from the key and 108 groups (300 lines) look like duplicates, but many of them are different items on the same order, such as the same wire bought in green, white and black at the same price. The description has to stay in the duplicate key.

## Units need a multiplier

There are 23 unit codes. Most lines are `EA` (15,665), but wire also comes per foot (`FT`, 254), per hundred (`C`, 6) and per thousand (`MFT` 16, `M` 11). A price per `MFT` is a thousand times a price per foot, so units map through a table that carries the multiplier before any price is compared.

`M` doesn't behave the way its label says. The dataset calls it "Thousand", but the 11 `M` lines are wire bought 20 to 2,500 at a time for $0.07 to $1.14 each, which only makes sense as a price per foot. The `MFT` lines look right: half a unit to two units at $39 to $2,200 each.

## After the first cleaning models

- 893 of the 3,306 zero-quantity lines get a quantity and unit price back from their text. The other 2,413 still count toward spend.
- 296 lines share a purchase with another line that differs only in its description. They're flagged and kept. The 3 exact copies are held back.
- 20 lines sold by the each have a fractional quantity, such as 1.3613 transformers. The total is right; the quantity looks back-calculated from a partial payment. Price comparisons will need to skip or explain them.
- Spend plus the held-back lines matches the city's own totals for all 1,254 vendor and year pairs, to the cent.

## The Graybar price list

Parsed with `python -m catalog_ingest.graybar`; the numbers come from `analyses/profile_graybar.sql`.

- 577 pages and 17,302 printed lines, one item per line. 17,293 pass every check. 9 are held back: 8 GE LED lamps with no pricing quantity, and 1 receptacle priced above its list price.
- Every line has a 9% category discount. The contract price follows from the list price and the two discounts applied one after the other. The "combined discount" column is just the two added together, so it doesn't give the price: used as a single discount, it matches only 457 lines to the cent.
- 80 kept lines have a negative deeper discount, so their price is above list minus 9%.
- Prices cover 1 unit on 10,886 lines, 100 units on 6,198 and 1,000 units on 209, mostly wire priced per 1,000 feet.
- 54 manufacturer names, 50 brands once the seed merges and cleans them. Leviton has the most lines (3,296).
- No manufacturer and part number appears twice, so a part number points to one price.
- Two columns run into their neighbours: manufacturer names are cut off at the part-number column, and on 4 lines the end of a part number spills into the category.
