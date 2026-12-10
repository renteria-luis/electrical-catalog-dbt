-- The descriptions that repeat most often (run with --limit)
select left(extended_description, 100) as description, count(*) as lines
from {{ source('austin', 'po_lines') }}
group by all
order by lines desc
