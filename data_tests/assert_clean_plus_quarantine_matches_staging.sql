-- Every staging line ends up either clean or held back, never both and never lost.
-- Returns a row only when the lines or dollars do not add up.
with staged as (
    select count(*) as line_count, sum(line_total) as dollars
    from {{ ref('stg_austin__po_lines') }}
),

split as (
    select count(*) as line_count, sum(line_total) as dollars
    from (
        select line_total from {{ ref('int_austin__po_lines_clean') }}
        union all
        select line_total from {{ ref('austin_po_lines_quarantine') }}
    )
)

select
    staged.line_count as staged_line_count,
    split.line_count as split_line_count,
    staged.dollars as staged_dollars,
    split.dollars as split_dollars
from staged
cross join split
where staged.line_count != split.line_count
    or staged.dollars != split.dollars
