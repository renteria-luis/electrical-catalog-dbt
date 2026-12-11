-- Line count and dollar total per vendor code and award year, as computed by the city's API.
-- Only loaded with the full download, so CI on the sample skips it (tag full_data).
{{ config(tags = ['full_data']) }}

with source as (
    select * from {{ source('austin', 'control_totals') }}
),

renamed as (
    select
        nullif(trim(vendor_code), '') as vendor_code,
        cast(award_year as integer) as award_year,
        cast(line_count as integer) as line_count,
        cast(total_amount as decimal(18, 2)) as total_amount
    from source
)

select * from renamed
