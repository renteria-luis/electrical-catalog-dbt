-- The shared catalog price table: one row per distributor item per price list. Graybar is the
-- only distributor so far; another distributor's list lands here with the same columns.
{{ config(tags = ['full_data']) }}

with prices as (
    select * from {{ ref('stg_graybar__price_list') }}
),

manufacturers as (
    select * from {{ ref('manufacturer_names') }}
)

select
    md5(concat_ws('|', 'graybar', prices.contract_number, prices.graybar_stock_number))
        as catalog_price_id,
    'Graybar Electric' as distributor,
    prices.graybar_stock_number as distributor_sku,
    manufacturers.manufacturer,
    prices.manufacturer_part_number,
    prices.item_description,
    prices.product_category,
    prices.price_per_quantity,
    prices.list_price,
    prices.contract_price,
    -- dividing decimals gives a double in DuckDB, so cast back to a fixed number of places
    cast(prices.list_price / prices.price_per_quantity as decimal(18, 6)) as unit_list_price,
    cast(prices.contract_price / prices.price_per_quantity as decimal(18, 6))
        as unit_contract_price,
    cast(1 - prices.contract_price / prices.list_price as decimal(9, 4)) as discount_off_list,
    prices.contract_number,
    prices.price_list_date,
    prices.source_page
from prices
left join manufacturers
    on prices.manufacturer_name = manufacturers.manufacturer_name
