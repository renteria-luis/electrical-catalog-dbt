-- Warns on catalog matches nobody has checked by hand yet. New Austin lines can bring new
-- matches; review them in labels/catalog_match_review.csv before quoting a match rate.
{{ config(severity = 'warn', tags = ['full_data']) }}

select matched.product_key, catalog.manufacturer_part_number, matched.match_method
from {{ ref('fct_product_catalog_match') }} as matched
inner join {{ ref('fct_catalog_price') }} as catalog
    on matched.catalog_price_id = catalog.catalog_price_id
left join {{ ref('catalog_match_review') }} as reviews
    on matched.product_key = reviews.product_key
    and catalog.manufacturer_part_number = reviews.catalog_part_number
where reviews.verdict is null
