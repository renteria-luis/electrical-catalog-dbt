-- Duplicates under two keys: every column, and a looser key without the description
with every_column as (
    select * exclude (_source, _file_sha256, _loaded_at), count(*) as copies
    from {{ source('austin', 'po_lines') }}
    group by all
    having count(*) > 1
),

loose_key as (
    select count(*) as copies
    from {{ source('austin', 'po_lines') }}
    group by commodity, quantity, unit_price, itm_tot_am, purchase_order, vendor_code
    having count(*) > 1
)

select 'every column' as key, count(*) as groups, sum(copies) as lines from every_column
union all
select 'no description', count(*), sum(copies) from loose_key
