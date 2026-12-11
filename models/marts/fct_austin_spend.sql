-- Spend per city vendor code and award year, from the clean lines only.
-- This grain matches the city's own totals, so the two can be compared row by row.
with lines as (
    select * from {{ ref('int_austin__po_lines_clean') }}
),

vendors as (
    select * from {{ ref('dim_vendor') }}
)

select
    year(lines.award_date) as award_year,
    lines.vendor_code,
    vendors.vendor_group_code,
    vendors.vendor_group_name,
    vendors.vendor_type,
    count(*) as line_count,
    count(distinct lines.purchase_order) as po_count,
    sum(lines.line_total) as spend
from lines
inner join vendors
    on lines.vendor_code = vendors.vendor_code
group by all
