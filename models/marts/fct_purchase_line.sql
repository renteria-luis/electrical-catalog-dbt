-- One row per clean purchase line, with its product when one was resolved and its price per
-- base unit: wire bought per foot or per 1,000 feet (MFT) compares per foot, and items bought
-- per hundred (C) compare per each.
-- Every clean line is here: together with austin_po_lines_quarantine it adds up to staging.
with lines as (
    select * from {{ ref('int_austin__po_lines_clean') }}
),

products as (
    select * from {{ ref('int_austin__po_line_products') }}
),

attributes as (
    select line_id, product_type from {{ ref('int_austin__po_line_attributes') }}
),

vendors as (
    select vendor_code, vendor_group_code from {{ ref('dim_vendor') }}
),

units as (
    select * from {{ ref('uom_map') }}
)

select
    lines.line_id,
    cast(md5(products.product_key) as varchar) as product_id,
    products.identity_path,
    products.unresolved_reason,
    attributes.product_type,
    lines.award_date,
    cast(year(lines.award_date) as integer) as award_year,
    lines.purchase_order,
    lines.vendor_code,
    vendors.vendor_group_code,
    lines.commodity_code,
    lines.quantity_source,
    cast(lines.line_quantity as decimal(18, 4)) as quantity,
    lines.unit_code,
    units.base_unit,
    cast(lines.line_quantity * units.multiplier as decimal(18, 4)) as base_quantity,
    cast(lines.line_unit_price as decimal(18, 6)) as unit_price,
    -- a price per 1,000 feet (MFT) divided by 1,000 is a price per foot
    cast(lines.line_unit_price / units.multiplier as decimal(18, 6)) as base_unit_price,
    lines.line_total,
    lines.is_possible_duplicate
from lines
inner join products
    on lines.line_id = products.line_id
inner join attributes
    on lines.line_id = attributes.line_id
inner join vendors
    on lines.vendor_code = vendors.vendor_code
-- blanket lines read from the text have no unit code, so no base unit and no base price
left join units
    on lines.unit_code = units.unit_code
