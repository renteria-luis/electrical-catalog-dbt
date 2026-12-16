-- What each vendor charged for the same product in the same year, per base unit.
-- One row per product, award year, base unit and vendor group. When two or more vendor groups
-- sold a product in a year, each one's price sits next to the lowest that year.
with priced as (
    select * from {{ ref('fct_purchase_line') }}
    where product_id is not null
        and base_unit_price > 0
        and base_quantity > 0
),

vendor_names as (
    select distinct vendor_group_code, vendor_group_name from {{ ref('dim_vendor') }}
),

per_vendor as (
    select
        product_id,
        award_year,
        base_unit,
        vendor_group_code,
        count(*) as line_count,
        sum(base_quantity) as base_quantity,
        sum(line_total) as spend,
        -- what was paid per unit overall: total spend over total units
        sum(line_total) / sum(base_quantity) as avg_base_unit_price
    from priced
    group by product_id, award_year, base_unit, vendor_group_code
)

select
    per_vendor.product_id,
    per_vendor.award_year,
    per_vendor.base_unit,
    per_vendor.vendor_group_code,
    vendor_names.vendor_group_name,
    cast(per_vendor.line_count as integer) as line_count,
    cast(per_vendor.base_quantity as decimal(18, 4)) as base_quantity,
    cast(per_vendor.spend as decimal(18, 2)) as spend,
    cast(per_vendor.avg_base_unit_price as decimal(18, 6)) as avg_base_unit_price,
    cast(count(*) over same_product_year as integer) as vendor_count,
    cast(min(per_vendor.avg_base_unit_price) over same_product_year as decimal(18, 6))
        as lowest_avg_base_unit_price,
    -- 1.0 for the cheapest vendor that year; 1.25 means 25% above it
    cast(per_vendor.avg_base_unit_price
        / min(per_vendor.avg_base_unit_price) over same_product_year as decimal(10, 4))
        as price_vs_lowest,
    cast(rank() over (
        partition by per_vendor.product_id, per_vendor.award_year, per_vendor.base_unit
        order by per_vendor.avg_base_unit_price
    ) as integer) as price_rank
from per_vendor
inner join vendor_names
    on per_vendor.vendor_group_code = vendor_names.vendor_group_code
window same_product_year as (
    partition by per_vendor.product_id, per_vendor.award_year, per_vendor.base_unit
)
