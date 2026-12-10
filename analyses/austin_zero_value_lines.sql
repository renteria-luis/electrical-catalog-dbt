-- Lines with quantity 0, price 0 and no unit, and where their quantity might be hiding
select
    count(*) as zero_lines,
    round(100.0 * count(*) / (select count(*) from {{ source('austin', 'po_lines') }}), 1) as pct,
    count(*) filter (where cast(itm_tot_am as double) <> 0) as with_a_total,
    count(*) filter (where regexp_matches(extended_description, '(?i)\bqty\b')) as text_says_qty,
    count(*) filter (where regexp_matches(extended_description, '@\s*\$')) as text_has_at_price,
    count(*) filter (where extended_description is null) as no_text
from {{ source('austin', 'po_lines') }}
where cast(quantity as double) = 0
  and cast(unit_price as double) = 0
  and unit_of_measure is null
