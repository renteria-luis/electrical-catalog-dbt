-- Lines that passed every check. Reports read from here.
select * exclude (quarantine_reason)
from {{ ref('int_austin__po_lines_checked') }}
where quarantine_reason is null
