-- Flags duplicate lines and gives every line a stable id. No row is removed here.
{% set business_columns = [
    'commodity_code', 'commodity_description', 'item_description', 'quantity', 'unit_code',
    'unit_name', 'unit_price', 'line_total', 'master_agreement', 'contract_name',
    'purchase_order', 'award_date', 'vendor_code', 'vendor_name'
] %}

with lines as (
    select * from {{ ref('int_austin__po_lines_parsed') }}
),

counted as (
    select
        *,
        -- 1 for the first copy of a line, 2 for the second identical copy, and so on
        row_number() over (
            partition by {{ business_columns | join(', ') }}
            order by _loaded_at
        ) as duplicate_rank,
        count(*) over (
            partition by {{ business_columns | join(', ') }}
        ) as identical_count,
        -- same purchase, but the description may differ (often the same wire in other colors)
        count(*) over (
            partition by purchase_order, vendor_code, award_date, commodity_code,
                quantity, unit_price, line_total
        ) as same_purchase_count
    from lines
)

select
    -- coalesce keeps each NULL in its place, so two different lines never hash the same
    md5(concat_ws('|',
        {%- for column in business_columns %}
        coalesce(cast({{ column }} as varchar), ''){{ ',' if not loop.last }}
        {%- endfor %}
    )) || '-' || duplicate_rank as line_id,
    * exclude (identical_count, same_purchase_count),
    duplicate_rank > 1 as is_exact_duplicate,
    same_purchase_count > identical_count as is_possible_duplicate
from counted
