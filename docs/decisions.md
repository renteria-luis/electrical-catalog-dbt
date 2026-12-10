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

## Still open

**The unit `M`.** The city labels it "Thousand", but its 11 lines are wire bought in 500s at about $0.15, which is a price per foot.
