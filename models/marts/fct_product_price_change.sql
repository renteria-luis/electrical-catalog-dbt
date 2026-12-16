-- Each priced purchase of a resolved product next to the purchase before it, with the change
-- in price per base unit. LAG looks one row back among the same product's purchases in the
-- same base unit, ordered by award date (line_id breaks ties on the same day).
with priced as (
    select * from {{ ref('fct_purchase_line') }}
    where product_id is not null
        and base_unit_price > 0
        and base_quantity > 0
),

ordered as (
    select
        line_id,
        product_id,
        base_unit,
        award_date,
        vendor_group_code,
        base_unit_price,
        row_number() over purchases as purchase_number,
        lag(award_date) over purchases as previous_award_date,
        lag(vendor_group_code) over purchases as previous_vendor_group_code,
        lag(base_unit_price) over purchases as previous_base_unit_price
    from priced
    window purchases as (partition by product_id, base_unit order by award_date, line_id)
)

select
    line_id,
    product_id,
    base_unit,
    cast(purchase_number as integer) as purchase_number,
    award_date,
    vendor_group_code,
    base_unit_price,
    previous_award_date,
    previous_vendor_group_code,
    previous_base_unit_price,
    cast(date_diff('day', previous_award_date, award_date) as integer) as days_since_previous,
    cast(base_unit_price - previous_base_unit_price as decimal(18, 6)) as price_change,
    -- 0.25 is 25% more than the previous purchase; NULL on a product's first purchase
    cast((base_unit_price - previous_base_unit_price) / previous_base_unit_price as decimal(10, 4))
        as price_change_pct,
    vendor_group_code != previous_vendor_group_code as vendor_changed
from ordered
