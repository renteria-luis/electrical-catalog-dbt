-- Gives each clean line a product key through one of two identity paths:
--   part_number: the text names a part number ("Part # 3BR1224L125"), and the key is that number;
--   attributes: the line has the attributes that pin a product down for its type, and the key
--   is the type plus those attributes.
-- A part number wins when a line has both. A line with neither, a service line or a line
-- that lists several items gets a reason instead.
with attributes as (
    select * from {{ ref('int_austin__po_line_attributes') }}
),

paths as (
    select
        *,
        case
            -- one key can't describe a line that lists several items
            when is_several_items then null
            -- freight quoting the part number it ships is not that part
            when part_number_key is not null and product_type != 'service' then 'part_number'
            when product_type = 'transformer' and kva is not null and phase is not null
                then 'attributes'
            -- a size alone can't tell THHN building wire from a DLO cable, so wire needs both
            when product_type = 'wire_cable' and wire_size is not null and insulation is not null
                then 'attributes'
            when product_type = 'breaker_panel' and amps is not null and poles is not null
                then 'attributes'
        end as identity_path
    from attributes
)

select
    line_id,
    identity_path,
    case identity_path
        when 'part_number' then 'pn|' || part_number_key
        -- an empty slot stays in the key, so a transformer with no mount differs from one with
        when 'attributes' then product_type || '|' || case product_type
            when 'transformer' then concat_ws('|',
                coalesce(spec_number, ''), cast(kva as varchar), cast(phase as varchar),
                coalesce(mount, ''), coalesce(voltage, ''), coalesce(item_condition, ''))
            when 'wire_cable' then concat_ws('|',
                wire_size, coalesce(conductor, ''), coalesce(insulation, ''))
            when 'breaker_panel' then concat_ws('|',
                cast(amps as varchar), cast(poles as varchar), coalesce(voltage, ''))
        end
    end as product_key,
    case
        when identity_path is not null then null
        when is_several_items then 'several_items'
        when product_type in ('transformer', 'wire_cable', 'breaker_panel')
            then 'missing_attributes'
        else 'no_rules_for_type'
    end as unresolved_reason
from paths
