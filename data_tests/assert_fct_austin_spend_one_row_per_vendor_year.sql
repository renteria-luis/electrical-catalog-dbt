-- The spend table has one row per vendor code and award year. Returns the repeated keys.
select vendor_code, award_year, count(*) as row_count
from {{ ref('fct_austin_spend') }}
group by vendor_code, award_year
having count(*) > 1
