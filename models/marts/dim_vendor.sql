-- One row per city vendor code, with the company it belongs to and its type.
with lines as (
    select
        lines.vendor_code,
        lines.vendor_name,
        lines.award_date,
        coalesce(vendor_merge.vendor_group_code, lines.vendor_code) as vendor_group_code
    from {{ ref('stg_austin__po_lines') }} as lines
    left join {{ ref('vendor_merge') }} as vendor_merge
        on lines.vendor_code = vendor_merge.vendor_code
),

-- the most recent name typed on any line of the group; vendor_name breaks ties on the same day
group_names as (
    select
        vendor_group_code,
        vendor_name as vendor_group_name
    from lines
    qualify row_number() over (
        partition by vendor_group_code
        order by award_date desc, vendor_name
    ) = 1
),

per_code as (
    select
        vendor_code,
        vendor_group_code,
        count(distinct vendor_name) as name_count,
        min(award_date) as first_award_date,
        max(award_date) as last_award_date
    from lines
    group by vendor_code, vendor_group_code
)

select
    per_code.vendor_code,
    per_code.vendor_group_code,
    group_names.vendor_group_name,
    coalesce(vendor_type.vendor_type, 'unclassified') as vendor_type,
    per_code.name_count,
    per_code.first_award_date,
    per_code.last_award_date
from per_code
inner join group_names
    on per_code.vendor_group_code = group_names.vendor_group_code
left join {{ ref('vendor_type') }} as vendor_type
    on per_code.vendor_group_code = vendor_type.vendor_group_code
