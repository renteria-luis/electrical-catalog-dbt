-- Size and range of the raw Austin data
select
    count(*) as lines,
    count(distinct vendor_code) as vendor_codes,
    count(distinct lgl_nm) as vendor_names,
    min(award_date) as first_award,
    max(award_date) as last_award,
    sum(cast(itm_tot_am as decimal(18, 2))) as total_dollars
from {{ source('austin', 'po_lines') }}
