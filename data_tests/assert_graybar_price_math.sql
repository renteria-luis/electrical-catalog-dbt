{{ config(tags = ['full_data']) }}

-- Contract price = list price x (1 - category discount) x (1 - deeper discount). The
-- discounts are printed with two decimals, so allow 1 cent plus 0.01% of the list price.
-- The parser already rejects rows that break this; the test keeps the rule in dbt too.
select
    graybar_stock_number,
    list_price,
    category_discount,
    deeper_discount,
    contract_price
from {{ ref('stg_graybar__price_list') }}
-- (cast to a wider decimal: three decimals multiplied overflow 18 digits)
where abs(
    contract_price
    - cast(list_price as decimal(38, 2)) * (1 - category_discount) * (1 - deeper_discount)
) > 0.01 + list_price * 0.0001
