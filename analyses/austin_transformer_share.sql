-- How many lines are transformers, and how many of those carry something like a part number
with transformers as (
    select *
    from {{ source('austin', 'po_lines') }}
    where commodity_description ilike '%transformer%'
       or extended_description ilike '%transformer%'
       or contract_name ilike '%transformer%'
)

select
    count(*) as transformer_lines,
    round(100.0 * count(*) / (select count(*) from {{ source('austin', 'po_lines') }}), 1) as pct,
    count(*) filter (
        where regexp_matches(extended_description, '(?i)(PN|P/N|PART|CAT(ALOG)?\s*#)')
    ) as with_part_number_tag
from transformers
