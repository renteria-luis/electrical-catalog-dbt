-- Every Austin product has either a match method or a reason it has none, never both.
{{ config(tags = ['full_data']) }}

select product_id, match_method, catalog_price_id, miss_reason
from {{ ref('fct_product_catalog_match') }}
where (match_method is null) = (miss_reason is null)
    or (match_method is null) != (catalog_price_id is null)
