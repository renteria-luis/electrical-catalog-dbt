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

## Dashboard

**A plain static page instead of a BI tool** (2026-12-10). The plan was an Evidence site, but Evidence now runs as a hosted service with a login. The dashboard is one HTML page built by a short Python script from the dbt tables, with charts drawn by Vega-Lite. GitHub Pages hosts it free, and it's rebuilt from the city's API on every push and every Monday.
