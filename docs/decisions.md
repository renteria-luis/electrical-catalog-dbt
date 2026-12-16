# Decisions

Choices made while building this, with the reason for each. New ones go at the bottom of their section.

## Loading the data

**Raw data is loaded as text** (2026-12-10). Every column from the city API lands as text. A strange value can't break the load or get changed on the way in, and the types are set in staging, where a failure names the column.

**A reload replaces the table** (2026-12-10). Running the download twice gives the same rows, never double. Each row keeps the hash of the file it came from.

**CI runs on 500 real rows** (2026-12-10). The build in CI doesn't depend on the city API being up. Rows with a phone number in the free text were left out of the sample.

## Staging

**Staging keeps every row** (2026-12-10). Zero-value lines, duplicates and odd vendor names are handled in later models, so any row can be traced back to the raw data. A test checks that staging has the same number of lines (19,479) and the same dollar total ($528,471,232.42) as the raw table.

**Types are set with `cast`, not `try_cast`** (2026-12-10). If the city changes how it writes a date or a price, the build fails and someone has to look. `try_cast` would turn the bad value into NULL and nobody would notice.

**A description that is only "." or "-" becomes NULL** (2026-12-10). All 25 of those lines have quantity 0, no unit and no other text, so the character was typed just to fill the field. As NULL they count with the other lines that have no description.

**Vendor names are kept as typed** (2026-12-10). "Priester-Mell" with and without a period both stay in staging. Names get merged later from a reviewed list, so every merge is visible and can be undone.

## Blanket lines

**Quantity and price are read back from the text** (2026-12-10). 3,306 lines arrive with quantity 0 and price 0, often with the real numbers typed in the description ("QTY (2) - ...", "6 EA ... @ $310.53"). The model reads a line only when its text has exactly one `QTY` number, or exactly one `@ $` price that divides the line total into a whole number. That covers 893 of the 3,306 lines. A description listing several items stays unread, because one quantity can't describe it; a first version took the first number on 20 such lines, which cannot be right for a line with several items. Every one of these lines still counts toward spend, since the total is always filled; only price comparisons need the quantity.

## Vendors

**A vendor is its city vendor code** (2026-12-10). The city's own totals are per code, and a code keeps its history when the company name on it changes. Code VC0000100372 reads POWER SUPPLY INC until 2017 and WESCO DISTRIBUTION after, so its whole history shows under the latest name. Every line keeps the name as typed. This one is a question for the people who own the data: did the account pass to WESCO, or did the city reuse the code?

**Two codes merge only when they carry the same legal name** (2026-12-10). Four pairs qualify: WESCO, Elliott Electric Supply, Consolidated Electrical Distributors and Austin Armature Works. They're listed in `seeds/vendor_merge.csv`, where any merge can be undone. Nunn Electric Supply also appears on two codes, but one of them carries the Border States name from 2010 on, so that pair stays apart. So do Border States Electric Supply of Texas and Border States Industries, whose legal names differ.

**Vendor type is set by hand for the larger vendors** (2026-12-10). Each vendor is marked distributor, manufacturer or contractor from its name or its own website, when that's clear. Those 28 vendors cover about 80% of spend. Priester-Mell & Nicholson (13% of spend) stays unclassified until someone confirms what it is.

## Units

**`M` is read as a price per foot** (2026-12-10). The city labels `M` "Thousand", but its 11 lines are wire bought 20 to 2,500 at a time for $0.07 to $1.14 each, which only makes sense per foot. Lines that really are per thousand feet (`MFT`) cost $39 to $2,200. No `M` or `MFT` line costs between $1.14 and $39, so $5 sits well clear of both. A test warns if a future `M` line costs more than $5; a price that high would mean the city used `M` for thousand after all, and the rule needs another look.

## Quarantine

**Lines are held back with a reason, never deleted** (2026-12-10). One model gives each line a reason or nothing; lines with a reason go to `austin_po_lines_quarantine`, the rest to the clean table. A test checks that clean plus held back adds up to staging, in lines and in dollars.

**Exact duplicates are held back; near duplicates are only flagged** (2026-12-10). A second copy of a line with every field the same would count the spend twice. Lines that match on everything but the description are usually the same wire in different colors, so they stay in reports with a flag.

**Quantity times price must give the total, within $0.05 or 1%** (2026-12-10). With an exact match, 10 good lines would fail: 5 because the total is rounded to the cent, and 5 transformer lines bought in fractions such as 1.3613 units, where the total is off by up to $2.07 on $70,648. With the margin, no line fails today, and the rule stays as a guard for future loads.

## Spend

**The spend table is one row per vendor code and award year** (2026-12-10). That's the grain of the city's own totals, so a test compares the two row by row: spend plus held-back lines must equal the city's line count and dollars for every pair. The dashboard adds codes up into companies.

## Labelling

**100 lines are labelled by hand before any attribute rule exists** (2026-12-10). The sample is drawn by NIGP class-item, with seats in proportion to the square root of each group's size, so transformers get 14 seats instead of about 55 and smaller product groups still show up. The file is frozen: the script won't overwrite it. How to label is in [labelling.md](labelling.md).

**Lines with contact details stay out of the repo** (2026-12-10). Some descriptions carry a staff member's phone number or a "Buyer:" or "Requestor:" name. Both the CI sample and the label sample skip those lines.

**The 100 lines are labelled, with the hard cases written into the guide** (2026-12-14). A third of the lines (33) are `other`: relays, receptacles, capacitors, contract numbers, mixed supplies. Only 2 lines are breakers and 5 are wire, and no line states a pole count. That's enough to measure product type and transformer attributes; breaker and wire attributes need more lines before a number means anything.

**50 more lines for wire and breakers** (2026-12-15). The first sample holds 5 wire lines and 2 breakers, too few for a precision figure on wire size or amps to mean anything. A second sample adds 25 wire lines and 25 breaker lines, drawn and labelled before any attribute rule exists. Only 5 of the first 25 lines drawn from the breaker class were breakers (the rest were conduit, boxes and fittings), so the breaker half now keeps only lines that say "breaker". That makes the sample fit for measuring attributes and useless for measuring product type, which the first sample covers.

**Staff names removed from the samples** (2026-12-15). The phone and "Buyer:" filter let five staff names through: one after "ordered for", one after "solicited by" and three typed with no lead-in. The filter now also skips lines with "ordered for", "requested for" or "solicited by". The three it can't catch, and the one already in the frozen first sample, were replaced with "[name removed]" by hand; the line ids still point to the full lines in the warehouse.

## Product type and attributes

**Rules read the description first, then the commodity name** (2026-12-15). Each rule is a regular expression in `int_austin__po_line_attributes`. It runs on the line's description, then on the commodity name, and the description wins when both give a value. Commodity names count only at item level (codes longer than five digits, such as "LAMP FROSTED A19 75W"). Class-level names list several products ("Circuit Breakers, Load Centers, Boxes, and Panelboards"), and one of them, "Bare Cables and Wires: Type ACSR, Bare Copper", would make every aluminum ACSR line copper. When no text names a product, the type comes from `seeds/nigp_product_type.csv`, which maps 56 class-items that hold one kind of product; everything else is `other`.

**The order of the type rules is part of the rule** (2026-12-15). Transformer descriptions end in "WITH TANK MOUNTED ARRESTER", so transformers are tested before the arrester and relay words that mean `other`. Current transformers are tested before transformers, because they are sold for metering. "CORD ... WITH MOULDED PLUG" is a cord, so plug and adapter are tested after wire.

**An attribute is kept only for the types it describes** (2026-12-15). kVA, mount and spec number belong to transformers (mount and spec to switchgear too), wire size, conductor and insulation to wire, and poles to breakers. Without this, a panelboard's "copper bus" became a conductor and "#1 AWG to 300 kcmil" on its lugs became a wire size. Phase, voltage and amps are kept for any type, as the labels have them.

**A part number is the value after a tag, and needs four characters** (2026-12-15). The rules read part numbers only after "Part #", "P/N", "Catalog #" or "Model #", keeping a second group of digits after a space ("Part Number 900 003"). A number of three characters or fewer, such as Elliott's "PN: 324", is too short to tell one maker's item from another's, so it is dropped.

**Measured on the labelled lines** (2026-12-15). `eval_rule_accuracy` compares the rules with the 150 labels. Product type is right on 89 of the 100 main-sample lines. Transformer kVA, phase, mount and voltage are right on all 14 transformers. Over both samples, wire size has precision 0.86 and recall 1.0 (12 labelled), amps 0.93 and 0.93 (15), and poles 1.0 and 1.0 (9). The same person labelled the lines and wrote the rules, after the labels existed, so these figures are an upper bound. A second person labelling the same lines without seeing the rules would make them trustworthy.

**One rule bug and one label fixed after the first run** (2026-12-15). Poles skipped every line that mentioned a panelboard, including "AC circuit breaker, 2 pole ... for 225 amp AC panelboards". Now the exception applies only when a panelboard is named before any breaker; poles recall went from 0.78 to 1.0. The label for a CAT6 patch cable left the conductor blank, though its commodity name says "STRANDED COPPER" and the guide counts commodity names; it now says copper, which moved conductor precision from 0.9 to 1.0. Rules that are wrong for other reasons stay as they are, so the figures above include them: "Cable and Electrical Supplies for SLR Renovation" reads as wire, and a date ("8/4/25 PR") reads as a 4 AWG wire size.

## Products and prices

**A product is a part number or a set of attributes** (2026-12-15). `dim_product` has one row per product key. A line that names a part number ("Part # 3BR1224L125") gets that number as its key. A transformer, wire or breaker line with no part number gets its type and the attributes that define it: transformers by spec, kVA, phase, mount, low-side voltage and condition; wire by size, conductor and insulation; breakers by amps, poles and voltage. A part number wins when a line has both. The two paths are never merged, because nothing in the data says that a part number and a description are the same product.

**Wire needs a size and an insulation type** (2026-12-15). A size and a conductor alone grouped hook-up wire with multi-conductor cable, six times apart in price. Transformers need kVA and phase; breakers need amps and poles. A line without them keeps a reason: `missing_attributes`, or `no_rules_for_type` for types with no identity rules yet (lighting, meters, other).

**Condition is part of the transformer key** (2026-12-15). "TRANSFORMER, USED, ..." and "TRANSFORMER, REFURBISHED, ..." cost a fraction of a new unit, so they are separate products. How this was found is in [debugging](debugging/2026-12-15-same-transformer-22x-price-gap.md).

**Prices compare per base unit** (2026-12-15). `fct_purchase_line` divides each price by the unit's size in `uom_map`, so wire bought per foot or per 1,000 feet (MFT) compares per foot, and items bought per hundred (C) compare per each. Blanket lines whose quantity was read from the text have no unit code, so they have no base price and stay out of the price tables; they still count in spend.

**Vendor prices are compared within a year** (2026-12-15). `fct_product_vendor_price` has one row per product, award year, base unit and vendor group. The price is spend over units, so a 50-unit order weighs more than a single unit. Prices from different years are never compared, since 17 years of inflation would swamp any difference between vendors.

**Price changes look one purchase back** (2026-12-15). `fct_product_price_change` uses LAG over a product's purchases in the same base unit, ordered by award date, with the line id breaking ties. Lines on the same purchase order sit next to each other with no change, so changes over time need `days_since_previous > 0`.

**Some lines get no product key on purpose** (2026-12-15). A line that lists several items ("(1) Breaker Control Panel ... (1) Fuse Block, 2 Pole, 30Amp") would take the attributes of whichever item the rules read, so a $13,605 panel shared a key with an $8.20 breaker. Lines that repeat an item marker ("(1)", "2 EA", "QTY", "@ $") get the reason `several_items` instead (129 lines). Service lines never take the part-number path, because freight quoting the part it ships ("Freight for 1 ea Pump & Motor Assy, PN# M10532") is not that part.

**A tenfold price change is a warning** (2026-12-15). `warn_extreme_price_change` lists any purchase whose price per base unit moved more than tenfold from the previous one. One line trips it today: 600 kcmil THHN wire at $5.65 per foot, then $8,280 "per EA", where EA means a 300-foot cut. The unit code says each on both lines, so the seed cannot tell them apart; the warning keeps it in view until the city's unit is fixed or a rule reads the length from the text.

**The marts that feed reports have enforced contracts** (2026-12-15). `dim_product`, `fct_purchase_line`, `fct_product_vendor_price` and `fct_product_price_change` declare every column and type. If a change to the SQL turns a price into text or drops a column, the build fails before a dashboard reads the table.

**Measured** (2026-12-16). 11,393 of the 19,476 clean lines (58%) resolve to one of 798 products: 10,562 by attributes and 831 by part number. The 105 transformer products resolved by attributes cover 10,449 lines. 74 products were sold by more than one vendor group. Of the 1,085 vendor-year prices for products sold by two or more vendors in a year, 956 are within 10% of the cheapest.

**A range written with the unit twice is still a range** (2026-12-16). "15 AMP TO 60 AMP" read as 15 A, because the range check only knew "15 TO 60 AMP". Found while matching breakers to the catalog; two breaker products lost their amps and now count as missing attributes. A unit test covers it.

## Matching to the Graybar catalog

**Part-number products match on the part number; attribute products on their attributes** (2026-12-16). `fct_product_catalog_match` has one row per Austin product. A product with a part number matches a Graybar item whose manufacturer part number is the same once both are reduced to letters and digits. A product identified by attributes matches breakers on amps, poles and voltage (when both sides state it), and transformers on kVA, phase and mount. A part-number product never falls back to attributes: the number names one maker's item, and another maker's breaker with the same rating is a substitute, not a match. Every product without a match keeps a reason.

**A part number made only of digits needs the maker named** (2026-12-16). Graybar's own list has numbers like 660 and 610 under three or four makers. Two Austin numbers, 5462 (S&C switchgear slugs) and 53410 (a weatherproof box), matched a Leviton receptacle and a Klein auger bit. A digits-only number now matches only when the Austin text names the catalog item's maker, as a whole word and in any of the spellings in `seeds/manufacturer_aliases.csv` (Austin writes "CROUSE" or "CROUSE HINDS", never "EATON CROUSE-HINDS"). A number two makers share needs one of them named (LB37 is both a Crouse-Hinds and a Thomas & Betts conduit body), and two items of one maker that read the same without punctuation (FNM-1/2 and FNM-12) are not matched.

**Graybar's breaker poles come from the Square D catalog number** (2026-12-16). The price list never prints the poles. Square D puts them right after the series letters: QO120 is one pole and 20 A, EDB34080 three poles, 480 V and 80 A. Tandem, main and DIN-rail breakers follow other schemes, so their poles stay blank and they never match.

**Only breakers and dry-type transformers are compared by attributes** (2026-12-16). The Graybar contract list has no building wire and no utility transformers; its transformers are dry-type units of 7.5 kVA or less, and Austin's are pole, pad and network units of 10 kVA and up. Wire products get `type_not_in_catalog` and transformers `no_item_with_same_attributes`.

**When several catalog items fit, the cheapest is kept** (2026-12-16). Fifteen breakers in the list are rated 20 A with one pole. The match keeps the cheapest, so it is the same item on every run, and `candidate_count` says how many fit.

**Every match was checked by hand before any rate was reported** (2026-12-16). `labels/catalog_match_review.csv` holds a verdict for each match: same_item, comparable (same rating, could stand in, no other maker named) or different. The first run made 62 matches. Two digits-only part numbers were different items, and three part-number breakers that fell back to attributes got another maker's breaker; the two rules above came from those five. Of the 57 matches left, all 47 part-number matches are the same item, and 8 of the 10 attribute matches are comparable. The other two name a QO bolt-on and a GE bolt-in breaker, which a Homeline or QO breaker would not replace. The same person reviewed the matches and changed the rules, so these numbers are an upper bound. `warn_catalog_matches_not_reviewed` lists any new match nobody has checked.

**Measured** (2026-12-16). 57 of 798 Austin products (7%) match an item in the Graybar price list, covering 65 purchase lines: 47 of 641 part-number products and 10 of 157 attribute products. Of the part-number misses, 591 numbers are not in the list. Graybar's prices are from its 2019 contract and are never compared with what Austin paid.

## Metrics

**Every number on the dashboard has a written definition** (2026-12-16). `docs/metrics.md` gives each metric its definition, grain, what is in and out, edge cases, checks and open questions. Where a question is still open, the current choice is written next to it: calendar years, spend counted at the award, blanket lines at the total the city recorded.

**The dashboard is a dbt exposure** (2026-12-16). `models/exposures.yml` lists the tables and sources the page reads, so the lineage graph in the dbt docs shows what a change to a model would reach.

**ARR, NRR and product usage are written as specs, with no numbers** (2026-12-16). Public procurement data has no subscriptions, and made-up revenue data would prove nothing. The spec lists the definitions, edge cases and checks to settle before building those tables.

## Running it

**CI runs on every push** (2026-12-16). It used to run only on pull requests and on main, so a branch pushed without a pull request went untested. Now every push to any branch runs lint, pytest, the dbt build on the sample and the Docker build.

**One Docker command runs the whole pipeline** (2026-12-16). `docker compose run --rm pipeline` downloads both sources, loads them into DuckDB and runs `dbt build`; `pipeline sample` does the same on the committed Austin lines with no download. CI builds the image and runs the sample inside it on every push, so the image can't drift from the code.

**The image installs from the lock file and runs as a normal user** (2026-12-16). `uv sync --locked` fails if `uv.lock` is out of date, so the image gets the exact versions CI tested. Dependencies are installed before the code is copied, so a code change rebuilds in seconds, and uv keeps no download cache in the image.

**The DuckDB file lives in a named volume** (2026-12-16). With a bind mount of `./data`, the container's user (id 1000) would have to write into a folder owned by the CI runner's user (id 1001), and dbt could not create the DuckDB file. A new named volume takes the ownership of the image's folder, and it still outlives the container, so a second command can read the tables.

## Dashboard

**A plain static page instead of a BI tool** (2026-12-10). The plan was an Evidence site, but Evidence now runs as a hosted service with a login. The dashboard is one HTML page built by a short Python script from the dbt tables, with charts drawn by Vega-Lite. GitHub Pages hosts it free, and it's rebuilt from the city's API on every push and every Monday.

## Graybar price list

**No part of the PDF is committed** (2026-12-11). The New York State Office of General Services site gives no terms for reusing its documents, and the price list is Graybar's own. The parser downloads it on each run. CI tests the parser on made-up lines laid out like the PDF, and the workflow that builds the dashboard parses all 577 pages and runs every Graybar test.

**Each character goes to a column by where it sits on the page** (2026-12-11). The PDF is a spreadsheet printed to PDF, so long text runs up against the next column. Read as plain text, a manufacturer name and its part number come out as one word ("SPECIFIED TECHNOLOGIESSSP4S"), and on 4 lines the end of a part number lands in the category ("PCElectrical"). The parser puts each character in the column its centre falls in, using column edges measured on all 577 pages. A page whose header words aren't where they should be is rejected whole, with reason `unknown_layout`.

**Every printed line ends up kept or rejected** (2026-12-11). Pydantic checks each line: every field filled, an 8-digit stock number, prices for 1, 100 or 1,000 units, dollar and percent formats, the combined discount equal to the sum of the two discounts, the contract price not above list, and the contract price equal to list × (1 - category discount) × (1 - deeper discount). A line that fails goes to a rejects table with its first failed check as the reason, plus the full list of checks it failed. A page log counts lines read, kept and rejected, and a dbt test checks that they add up and that no page is missing.

**The price check allows 1 cent plus 0.01% of the list price** (2026-12-11). The discounts are printed with two decimals, so each one can be off by half a hundredth of a percent. On a $2,754.95 list price that moves the result by up to about 28 cents. With a flat 1-cent margin, 5,197 good lines would fail. With the wider margin, every kept line passes.

**A price above list is held back** (2026-12-11). One Leviton receptacle lists at $46.88 with a contract price of $360.71, a "deeper discount" of -745.54%. The arithmetic works, so one of the two printed prices must be wrong, and the file doesn't say which. 80 other lines have a smaller negative deeper discount: the price is above list minus the 9% category discount, but still below list. Those are kept, and a dbt test lists them as a warning.

**Lines with no pricing quantity are held back** (2026-12-11). 8 GE LED lamp lines on pages 533 to 535 have an empty UOM column. The price could be for one lamp or for 100, so there's no price per lamp.

**Part numbers keep their punctuation** (2026-12-11). Stripping it would make 4 pairs of different products from the same manufacturer look the same, such as Bussmann FNM-1/2 and FNM-12. Part numbers are only upper-cased.

**Manufacturer names go through a reviewed seed** (2026-12-11). The list prints 54 manufacturer names. `seeds/manufacturer_names.csv` maps each one to a brand: legal endings dropped, names the PDF cut short written out (EATON'S CROUSE HINDS D becomes EATON CROUSE-HINDS), and PANDUIT and PANDUIT CORP merged. Hubbell's two divisions both map to HUBBELL. Brands owned by a bigger company stay apart from it (Square D from Schneider Electric, Crouse-Hinds from Eaton's other divisions), because a part number belongs to the brand. WIRE and CONDUIT sit where the manufacturer goes on 75 lines of generic wire and conduit, so they map to no manufacturer. A name that isn't in the seed fails the build until someone adds it.

**The one cut-off category is fixed in staging** (2026-12-11). "Maintenance/Cleaning" prints as "Maintenance/Cleani" on 316 lines. Staging writes it out in full, and a test fails on any category outside the six known ones.

**One catalog table for every distributor** (2026-12-11). `fct_catalog_price` is the shape any distributor's list lands in: distributor, its item number, manufacturer, part number, description, category, the printed prices with the number of units they cover, and the price for one unit. Wire priced per 1,000 feet gets a price per foot. Each row carries the list's effective date, because these are 2019 prices. A test checks there's one row per manufacturer and part number.
