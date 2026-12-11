-- Graybar's price list with clear names. Prices are for price_per_quantity units (1, 100
-- or 1,000), as printed; per-unit prices are worked out in fct_catalog_price.
-- Needs the downloaded PDF, so CI on the sample skips it (tag full_data).
{{ config(tags = ['full_data']) }}

with source as (
    select * from {{ source('graybar', 'price_list') }}
),

renamed as (
    select
        stock_number as graybar_stock_number,
        contract_number,
        price_list_date,
        description as item_description,
        price_uom as price_per_quantity,
        manufacturer as manufacturer_name,
        upper(part_number) as manufacturer_part_number,
        -- the PDF cuts this one category name at the column edge
        case category
            when 'Maintenance/Cleani' then 'Maintenance/Cleaning'
            else category
        end as product_category,
        list_price,
        category_discount,
        deeper_discount,
        contract_price,
        page as source_page,
        line as source_line,
        _file_sha256,
        _loaded_at
    from source
)

select * from renamed
