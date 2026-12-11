-- Lines held back from reports, each with the reason. Nothing is deleted: a line is either
-- here or in int_austin__po_lines_clean.
select *
from {{ ref('int_austin__po_lines_checked') }}
where quarantine_reason is not null
