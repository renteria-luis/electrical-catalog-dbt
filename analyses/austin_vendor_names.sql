-- Vendor codes that carry more than one legal name
select
    vendor_code,
    string_agg(distinct lgl_nm, ' | ') as names,
    min(award_date) as first_award,
    max(award_date) as last_award,
    count(*) as lines
from {{ source('austin', 'po_lines') }}
group by vendor_code
having count(distinct lgl_nm) > 1
order by lines desc
