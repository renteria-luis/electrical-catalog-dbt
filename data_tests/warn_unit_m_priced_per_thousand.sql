{{ config(severity = 'warn') }}

-- M is read as a price per foot (docs/decisions.md). Over $5 a foot, the price looks like
-- a price per thousand feet, so the rule needs a second look. Warns, does not fail.
select
    purchase_order,
    award_date,
    vendor_name,
    item_description,
    quantity,
    unit_price,
    line_total
from {{ ref('stg_austin__po_lines') }}
where unit_code = 'M'
    and unit_price > 5
