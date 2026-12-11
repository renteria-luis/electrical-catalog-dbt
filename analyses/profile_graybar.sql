-- Numbers quoted in docs/findings.md for the Graybar price list.
-- Run with: dbt show --select profile_graybar
with kept as (
    select * from {{ ref('stg_graybar__price_list') }}
),

pages as (
    select
        count(*) as pages,
        sum(lines_read) as lines_read,
        sum(rows_rejected) as rows_rejected
    from {{ source('graybar', 'parse_log') }}
)

select
    pages.pages,
    pages.lines_read,
    pages.rows_rejected,
    (select count(*) from kept) as rows_kept,
    (select count(*) from kept where category_discount = 0.09) as category_discount_9pct,
    (select count(*) from kept where deeper_discount < 0) as negative_deeper_discount,
    -- the "combined" column used as one discount: list x (1 - combined), within 1 cent
    (
        select count(*) from kept
        where abs(contract_price - cast(list_price as decimal(38, 2))
            * (1 - (category_discount + deeper_discount))) <= 0.01
    ) as combined_reproduces_price,
    -- the two discounts applied one after the other, with a flat 1-cent margin
    (
        select count(*) from kept
        where abs(contract_price - cast(list_price as decimal(38, 2))
            * (1 - category_discount) * (1 - deeper_discount)) <= 0.01
    ) as two_discounts_within_1_cent,
    (select count(*) from kept where price_per_quantity = 1) as priced_per_1,
    (select count(*) from kept where price_per_quantity = 100) as priced_per_100,
    (select count(*) from kept where price_per_quantity = 1000) as priced_per_1000,
    (select count(distinct manufacturer_name) from kept) as manufacturer_names,
    (select count(*) from kept where product_category = 'Maintenance/Cleaning') as cut_category,
    -- part numbers that would collide within one manufacturer if punctuation were removed
    (
        select count(*) from (
            select manufacturer_name, regexp_replace(manufacturer_part_number, '[^A-Z0-9]', '', 'g')
            from kept
            group by all
            having count(*) > 1
        )
    ) as collisions_without_punctuation
from pages
