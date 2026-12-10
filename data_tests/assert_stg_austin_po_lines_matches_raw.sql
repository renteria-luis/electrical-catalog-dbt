-- Staging must keep every raw line and every dollar. Returns a row only when they differ.
with raw_lines as (
    select
        count(*) as line_count,
        sum(cast(itm_tot_am as decimal(18, 2))) as dollars
    from {{ source('austin', 'po_lines') }}
),

staged_lines as (
    select
        count(*) as line_count,
        sum(line_total) as dollars
    from {{ ref('stg_austin__po_lines') }}
)

select
    raw_lines.line_count as raw_line_count,
    staged_lines.line_count as staged_line_count,
    raw_lines.dollars as raw_dollars,
    staged_lines.dollars as staged_dollars
from raw_lines
cross join staged_lines
where raw_lines.line_count != staged_lines.line_count
    or raw_lines.dollars != staged_lines.dollars
