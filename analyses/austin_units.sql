-- Units of measure as they appear
select unit_of_measure, unit_of_meas_desc, count(*) as lines
from {{ source('austin', 'po_lines') }}
group by all
order by lines desc
