{{ config(tags = ['full_data']) }}

-- Every line printed on every page is a kept row or a rejected one, and no page was skipped.
with pages as (
    select
        count(*) as page_count,
        max(page) as last_page,
        min(lines_read) as fewest_lines,
        sum(lines_read) as lines_read,
        sum(rows_kept) as rows_kept,
        sum(rows_rejected) as rows_rejected
    from {{ source('graybar', 'parse_log') }}
),

kept as (
    select count(*) as row_count from {{ ref('stg_graybar__price_list') }}
),

rejected as (
    select count(*) as row_count from {{ source('graybar', 'price_list_rejects') }}
)

select *
from pages, kept, rejected
where pages.page_count != pages.last_page
    or pages.fewest_lines = 0
    or pages.lines_read != kept.row_count + rejected.row_count
    or pages.rows_kept != kept.row_count
    or pages.rows_rejected != rejected.row_count
