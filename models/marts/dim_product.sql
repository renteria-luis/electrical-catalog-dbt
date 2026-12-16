-- One row per product resolved from the purchase lines. The grain is the product key: a part
-- number, or a type plus the attributes that define it (int_austin__po_line_products).
-- The two paths are never merged, so a breaker bought once by part number and once by
-- description is two products here.
with lines as (
    select
        products.product_key,
        products.identity_path,
        attributes.* exclude (line_id),
        clean.award_date,
        vendors.vendor_group_code
    from {{ ref('int_austin__po_line_products') }} as products
    inner join {{ ref('int_austin__po_line_attributes') }} as attributes
        on products.line_id = attributes.line_id
    inner join {{ ref('int_austin__po_lines_clean') }} as clean
        on products.line_id = clean.line_id
    inner join {{ ref('dim_vendor') }} as vendors
        on clean.vendor_code = vendors.vendor_code
    where products.product_key is not null
)

select
    cast(md5(product_key) as varchar) as product_id,
    product_key,
    any_value(identity_path) as identity_path,
    -- attribute products share their key attributes by construction; for the rest, and for
    -- part-number products, the most common value across their lines is kept
    mode(product_type) as product_type,
    mode(part_number) as part_number,
    mode(spec_number) as spec_number,
    cast(mode(kva) as decimal(10, 2)) as kva,
    cast(mode(phase) as integer) as phase,
    mode(mount) as mount,
    mode(item_condition) as item_condition,
    mode(voltage) as voltage,
    mode(wire_size) as wire_size,
    mode(conductor) as conductor,
    mode(insulation) as insulation,
    cast(mode(amps) as integer) as amps,
    cast(mode(poles) as integer) as poles,
    cast(count(*) as integer) as line_count,
    cast(count(distinct vendor_group_code) as integer) as vendor_count,
    min(award_date) as first_award_date,
    max(award_date) as last_award_date
from lines
group by product_key
