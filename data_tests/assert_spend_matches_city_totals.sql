-- The spend table plus the held-back lines must match the city's own totals, computed by its
-- API at download time, for every vendor code and award year. Needs the full download.
{{ config(tags = ['full_data']) }}

with city as (
    select vendor_code, award_year, line_count, total_amount
    from {{ ref('stg_austin__control_totals') }}
),

ours as (
    select
        vendor_code,
        award_year,
        sum(line_count) as line_count,
        sum(dollars) as total_amount
    from (
        select vendor_code, award_year, line_count, spend as dollars
        from {{ ref('fct_austin_spend') }}
        union all
        select vendor_code, year(award_date) as award_year, 1 as line_count, line_total as dollars
        from {{ ref('austin_po_lines_quarantine') }}
    )
    group by vendor_code, award_year
)

select
    coalesce(city.vendor_code, ours.vendor_code) as vendor_code,
    coalesce(city.award_year, ours.award_year) as award_year,
    city.line_count as city_line_count,
    ours.line_count as our_line_count,
    city.total_amount as city_total,
    ours.total_amount as our_total
from city
full outer join ours
    on city.vendor_code = ours.vendor_code
    and city.award_year = ours.award_year
where city.line_count is distinct from ours.line_count
    or city.total_amount is distinct from ours.total_amount
