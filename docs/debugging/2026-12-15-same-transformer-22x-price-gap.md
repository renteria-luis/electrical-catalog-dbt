# The same transformer cost 22 times more from one vendor

**Reported** 2026-12-15, while checking `fct_product_vendor_price` after it was first built.

## Symptom

In 2023, one 2000 kVA three-phase network transformer showed an average of $229,425 a unit from one vendor and about $10,000 from another, a `price_vs_lowest` of 22.9. Other transformers showed gaps of 5 to 7 times. Distributors bidding on a city spec don't differ by that much, so the products were probably not the same.

## Diagnostic query

```sql
select f.vendor_group_code, f.quantity, f.unit_price, l.item_description
from fct_purchase_line f
join dim_product p using (product_id)
join int_austin__po_lines_clean l using (line_id)
where p.product_key like 'transformer||2000.00|3%'
  and f.award_year = 2023
order by f.base_unit_price;
```

## Cause

Four ways that different transformers ended up under one product key:

1. Three-digit spec numbers were not read. The rule expected four digits, so "SPECIFICATION E-709" (34.5 kV) and "E-708" (12.47 kV) left the spec blank, and both specs shared one key. 1,105 transformer lines carry a three-digit spec.
2. A spec with no "SPEC" before it was not read. "WITH TANK MOUNTED ARRESTER, E-1579 11May 18." left the spec blank, so the same transformer was split across two keys, one with the spec and one without.
3. Used and refurbished units shared a key with new ones. "TRANSFORMER, USED, DISTRIBUTION, ..." and "TRANSFORMER, REFURBISHED, ..." cost $490 to $1,300 where a new unit cost $4,000 to $5,600. Refurbished is also typed "REFURB" and "REFUBISHED".
4. Wire keyed on size and conductor alone grouped hook-up wire with multi-conductor cable ("16 AWG copper" from two vendors, 6 times apart).

## Fix

In `int_austin__po_line_attributes`: spec numbers of three or four digits, read after "SPEC", "SPECS" or "SPECIFICATION" or as a bare "E-1579", with leading zeros dropped (E-0649 is E-649); a new `item_condition` attribute (used or refurbished, with the misspellings) that is part of the transformer key. In `int_austin__po_line_products`: wire needs a size and an insulation type.

After the fix, the 2000 kVA network transformer to spec E-709 shows $229,425 and $176,042 from two vendors, a gap of 1.3. Of the 1,085 vendor-year prices for products sold by two or more vendors, 956 are within 10% of the cheapest. The widest gaps left are between refurbishers (up to 4.7 times), which is plausible for refurbished units.

## Tests

Unit tests in `models/intermediate/austin/_int_austin__models.yml`: `test_transformer_attributes` rows a4 (three-digit spec), a5 (used), a6 (refurbished, misspelled, with "SPECS E-1579"), a7 ("REFURB") and a2 ("WILL BE USED AS" is not a condition); `test_product_type_comes_from_the_first_text_that_names_one` row t8 (a refurbished unit is still a transformer).
