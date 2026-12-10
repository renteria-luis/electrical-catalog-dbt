with source as (
    select * from {{ source('austin', 'po_lines') }}
),

renamed as (
    select
        nullif(trim(commodity), '') as commodity_code,
        left(trim(commodity), 3) as nigp_class,
        nullif(trim(commodity_description), '') as commodity_description,
        -- "." and "-" are typed only to fill the field; they mean no text
        case
            when trim(extended_description) in ('', '.', '-') then null
            else trim(extended_description)
        end as item_description,
        cast(quantity as decimal(18, 4)) as quantity,
        upper(nullif(trim(unit_of_measure), '')) as unit_code,
        nullif(trim(unit_of_meas_desc), '') as unit_name,
        cast(unit_price as decimal(18, 6)) as unit_price,
        cast(itm_tot_am as decimal(18, 2)) as line_total,
        nullif(trim(master_agreement), '') as master_agreement,
        nullif(trim(contract_name), '') as contract_name,
        nullif(trim(purchase_order), '') as purchase_order,
        cast(award_date as date) as award_date,
        nullif(trim(vendor_code), '') as vendor_code,
        nullif(trim(lgl_nm), '') as vendor_name,
        cast(data_build_date as date) as data_build_date,
        _file_sha256,
        _loaded_at
    from source
)

select * from renamed
