-- How many of the current catalog matches were checked by hand, and how many were right.
-- A part-number match is right when it is the same item; an attribute match when the catalog
-- item could stand in for what Austin described (same rating, no other maker named).
{{ config(tags = ['full_data']) }}

with matches as (
    select
        matched.product_key,
        matched.match_method,
        catalog.manufacturer_part_number as catalog_part_number
    from {{ ref('fct_product_catalog_match') }} as matched
    inner join {{ ref('fct_catalog_price') }} as catalog
        on matched.catalog_price_id = catalog.catalog_price_id
),

reviews as (
    select * from {{ ref('catalog_match_review') }}
)

select
    matches.match_method,
    cast(count(*) as integer) as matches,
    cast(count(reviews.verdict) as integer) as reviewed,
    cast(count_if(reviews.verdict = 'same_item') as integer) as same_item,
    cast(count_if(reviews.verdict = 'comparable') as integer) as comparable,
    cast(count_if(reviews.verdict = 'different') as integer) as different,
    round(count_if(reviews.verdict in ('same_item', 'comparable'))
        / nullif(count(reviews.verdict), 0), 3) as precision
from matches
left join reviews
    on matches.product_key = reviews.product_key
    and matches.catalog_part_number = reviews.catalog_part_number
group by matches.match_method
order by matches.match_method
