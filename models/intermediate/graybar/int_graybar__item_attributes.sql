-- The attributes used to compare Graybar items with Austin products, read from Graybar's short
-- descriptions. Only breakers and dry-type transformers get a type: the price list has no
-- building wire and no utility transformers, so there is nothing else to compare.
{{ config(tags = ['full_data']) }}

with items as (
    select
        catalog_price_id,
        manufacturer,
        manufacturer_part_number,
        upper(item_description) as text,
        upper(manufacturer_part_number) as part_number,
        unit_contract_price
    from {{ ref('fct_catalog_price') }}
),

typed as (
    select
        *,
        case
            when regexp_matches(text, 'CIRCUIT BREAKER|\bBRKR\b')
                and not regexp_matches(text, 'LOAD CENTER|ENCLOSURE')
                then 'breaker_panel'
            when regexp_matches(text, '^(?:TRANSFORMER|XFMR) DRY') then 'transformer'
        end as product_type
    from items
)

select
    catalog_price_id,
    product_type,
    manufacturer,
    manufacturer_part_number,
    -- letters and digits only, the same cleaning as the Austin part numbers
    nullif(regexp_replace(part_number, '[^A-Z0-9]', '', 'g'), '') as part_number_key,
    case
        when product_type = 'breaker_panel'
            then try_cast(nullif(regexp_extract(text, '\b(\d{1,4})\s*(?:AMPS?|A)\b', 1), '') as integer)
    end as amps,
    -- Graybar's descriptions never give the poles. Square D numbers put them right after the
    -- series letters: QO120 is 1 pole 20 A, QO3100 3 poles 100 A, EDB34080 3 poles 480 V 80 A.
    -- Tandem (QOT, HOMT), main (QOM) and DIN-rail breakers follow other schemes and stay blank.
    case
        when product_type = 'breaker_panel'
            then try_cast(nullif(regexp_extract(
                part_number,
                '^(?:QOB?|HOM|EDB|EGB|EDPA?|QBL|QDL|QDA|JDL|JGA|JJA|HJA|HDL|HGA|LAL|FAL)([1-3])',
                1
            ), '') as integer)
    end as poles,
    case
        -- the pair is the low side on a transformer ("240X480V-120/240V")
        when regexp_matches(text, '\d{3}Y?/\d{3}V') then regexp_extract(text, '(\d{3}Y?/\d{3})V', 1)
        else nullif(regexp_extract(text, '\b(\d{3})V\b', 1), '')
    end as voltage,
    case
        when product_type = 'transformer'
            then try_cast(nullif(regexp_extract(text, '(\d*\.?\d+)\s*KVA', 1), '') as decimal(10, 2))
    end as kva,
    case
        when product_type = 'transformer' and regexp_matches(text, '\b1 ?PH?\b') then 1
        when product_type = 'transformer' and regexp_matches(text, '\b3 ?PH?\b') then 3
    end as phase,
    -- dry-type units sit indoors; Austin's transformers are pole, pad or network units
    case when product_type = 'transformer' then 'dry' end as mount,
    unit_contract_price
from typed
