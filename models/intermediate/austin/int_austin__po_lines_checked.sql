-- Gives every line a quarantine reason, or NULL when it can go into reports.
-- New reasons go here as new WHEN branches, first match wins.
with lines as (
    select * from {{ ref('int_austin__po_lines_flagged') }}
)

select
    *,
    case
        when is_exact_duplicate then 'exact_duplicate'
        -- quantity x price must give the total; cents and fractional quantities round a little
        when quantity > 0
            and abs(quantity * unit_price - line_total) > greatest(0.05, 0.01 * line_total)
            then 'total_mismatch'
    end as quarantine_reason
from lines
