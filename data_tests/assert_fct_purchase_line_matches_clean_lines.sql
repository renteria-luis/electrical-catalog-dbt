-- Every clean line lands in fct_purchase_line exactly once, with its dollars.
-- Returns a row when the line count or the spend differs.
with clean as (
    select count(*) as line_count, sum(line_total) as spend
    from {{ ref('int_austin__po_lines_clean') }}
),

fact as (
    select count(*) as line_count, sum(line_total) as spend
    from {{ ref('fct_purchase_line') }}
)

select clean.*, fact.line_count as fact_line_count, fact.spend as fact_spend
from clean
cross join fact
where clean.line_count != fact.line_count
    or clean.spend != fact.spend
