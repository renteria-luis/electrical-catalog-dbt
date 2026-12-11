{{ config(severity = 'warn', tags = ['full_data']) }}

-- A negative deeper discount means the contract price is above list minus the category
-- discount. The math still adds up, so the row is kept; this lists them for a second look.
select
    graybar_stock_number,
    manufacturer_name,
    manufacturer_part_number,
    list_price,
    category_discount,
    deeper_discount,
    contract_price
from {{ ref('stg_graybar__price_list') }}
where deeper_discount < 0
