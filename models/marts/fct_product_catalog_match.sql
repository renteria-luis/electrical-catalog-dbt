-- Austin products matched to items in the Graybar price list. One row per Austin product.
-- Products with a part number are matched by it; products identified by their attributes are
-- matched on those (breakers and transformers; Graybar sells no building wire). A product with
-- no match keeps the reason.
-- Graybar's prices are from its 2019 contract and are never compared with what Austin paid.
{{ config(tags = ['full_data']) }}

with products as (
    select * from {{ ref('dim_product') }}
),

catalog as (
    select * from {{ ref('int_graybar__item_attributes') }}
),

product_text as (
    -- every description a product was bought under, to look for a maker's name
    select
        purchases.product_id,
        string_agg(distinct upper(clean.item_description), ' | ') as texts
    from {{ ref('fct_purchase_line') }} as purchases
    inner join {{ ref('int_austin__po_lines_clean') }} as clean
        on purchases.line_id = clean.line_id
    where purchases.product_id is not null
    group by purchases.product_id
),

brand_names as (
    -- each brand under its own name and the other ways purchase lines write it
    select distinct manufacturer, manufacturer as alias
    from catalog
    where manufacturer is not null
    union
    select manufacturer, alias from {{ ref('manufacturer_aliases') }}
),

maker_mentions as (
    -- the brands a product's text names, as whole words ("GE" is not in "GENERAL")
    select distinct
        product_text.product_id,
        brand_names.manufacturer
    from product_text
    inner join brand_names
        on regexp_matches(product_text.texts, '\b' || regexp_escape(brand_names.alias) || '\b')
),

part_number_candidates as (
    select
        products.product_id,
        catalog.catalog_price_id,
        catalog.manufacturer,
        catalog.manufacturer_part_number,
        catalog.unit_contract_price,
        maker_mentions.manufacturer is not null as maker_named,
        -- numbers like 5462 are reused by several makers, so they need the maker named
        regexp_matches(catalog.part_number_key, '^[0-9]+$') as digits_only
    from products
    inner join catalog
        on products.identity_path = 'part_number'
        and catalog.part_number_key = substr(products.product_key, 4)
    left join maker_mentions
        on products.product_id = maker_mentions.product_id
        and catalog.manufacturer = maker_mentions.manufacturer
),

part_number_counted as (
    select
        *,
        -- 75 catalog rows have no maker; each counts as one unknown maker
        count(distinct coalesce(manufacturer, 'unknown')) over (partition by product_id)
            as maker_count,
        count(distinct manufacturer) filter (where maker_named)
            over (partition by product_id) as named_maker_count
    from part_number_candidates
),

part_number_eligible as (
    select
        *,
        -- one maker, or the one maker the Austin text names
        (maker_count = 1 and (not digits_only or maker_named))
        or (maker_count > 1 and named_maker_count = 1 and maker_named) as is_eligible
    from part_number_counted
),

part_number_picked as (
    select
        product_id,
        count(*) as candidate_count,
        -- FNM-1/2 and FNM-12 are both FNM12 without punctuation: two items, so no match
        count(distinct manufacturer_part_number) filter (where is_eligible) as eligible_items,
        arg_min(catalog_price_id, (unit_contract_price, catalog_price_id))
            filter (where is_eligible) as eligible_pick,
        max(maker_count) as maker_count
    from part_number_eligible
    group by product_id
),

part_number_result as (
    select
        product_id,
        candidate_count,
        case when eligible_items = 1 then eligible_pick end as catalog_price_id,
        case
            when eligible_items > 1 then 'several_catalog_items'
            when maker_count > 1 then 'several_makers'
            else 'digits_only_maker_not_named'
        end as reason_if_unmatched
    from part_number_picked
),

attribute_candidates as (
    select
        products.product_id,
        catalog.catalog_price_id,
        catalog.unit_contract_price
    from products
    -- only products identified by attributes: a part number names one maker's item, and another
    -- maker's breaker with the same rating is a substitute, not a match
    inner join catalog
        on products.identity_path = 'attributes'
        and products.product_type = catalog.product_type
        and (
            (
                products.product_type = 'breaker_panel'
                and products.amps = catalog.amps
                and products.poles = catalog.poles
                -- compare the voltage only when both sides state it
                and (products.voltage is null or catalog.voltage is null
                    or products.voltage = catalog.voltage)
            )
            or (
                products.product_type = 'transformer'
                and products.kva = catalog.kva
                and products.phase = catalog.phase
                and products.mount = catalog.mount
            )
        )
),

attribute_picked as (
    select
        product_id,
        count(*) as candidate_count,
        -- several items can share the attributes (QO120 and HOM120); keep the cheapest, so the
        -- pick is the same on every run
        arg_min(catalog_price_id, (unit_contract_price, catalog_price_id)) as catalog_price_id
    from attribute_candidates
    group by product_id
),

catalog_types as (
    select distinct product_type from catalog where product_type is not null
)

select
    products.product_id,
    products.product_key,
    products.identity_path,
    products.product_type,
    case
        when part_number_result.catalog_price_id is not null then 'part_number'
        when attribute_picked.catalog_price_id is not null then 'attributes'
    end as match_method,
    coalesce(part_number_result.catalog_price_id, attribute_picked.catalog_price_id)
        as catalog_price_id,
    cast(case
        when part_number_result.catalog_price_id is not null then part_number_result.candidate_count
        when attribute_picked.catalog_price_id is not null then attribute_picked.candidate_count
    end as integer) as candidate_count,
    case
        when coalesce(part_number_result.catalog_price_id, attribute_picked.catalog_price_id)
            is not null then null
        when products.identity_path = 'part_number'
            then coalesce(part_number_result.reason_if_unmatched, 'part_number_not_in_catalog')
        when catalog_types.product_type is null then 'type_not_in_catalog'
        else 'no_item_with_same_attributes'
    end as miss_reason,
    cast(products.line_count as integer) as line_count
from products
left join part_number_result
    on products.product_id = part_number_result.product_id
left join attribute_picked
    on products.product_id = attribute_picked.product_id
left join catalog_types
    on products.product_type = catalog_types.product_type
