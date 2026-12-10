-- Blanket lines carry quantity 0 and price 0, with the real quantity or price typed in the
-- text ("QTY (2) - ...", "6 EA ... @ $310.53"). This model reads them back out.
-- Only the first QTY and the first "@ $" count; a line listing several items stays unparsed
-- unless its numbers agree with the line total.
with lines as (
    select * from {{ ref('stg_austin__po_lines') }}
),

extracted as (
    select
        *,
        try_cast(
            replace(regexp_extract(item_description, '(?i)\bQTY\W*([0-9][0-9,]*)', 1), ',', '')
            as decimal(18, 4)
        ) as text_quantity,
        try_cast(
            replace(regexp_extract(item_description, '@\s*\$\s*([0-9,]*\.?[0-9]+)', 1), ',', '')
            as decimal(18, 6)
        ) as text_unit_price
    from lines
),

parsed as (
    select
        *,
        case
            when quantity > 0 then 'field'
            when text_quantity > 0 then 'text_qty'
            when text_unit_price > 0
                and line_total / text_unit_price >= 1
                and abs(line_total / text_unit_price - round(line_total / text_unit_price)) < 0.01
                then 'text_price'
            else 'none'
        end as quantity_source
    from extracted
)

select
    * exclude (text_quantity, text_unit_price),
    case quantity_source
        when 'field' then quantity
        when 'text_qty' then text_quantity
        when 'text_price' then round(line_total / text_unit_price)
    end as line_quantity,
    case quantity_source
        when 'field' then unit_price
        when 'text_qty' then round(line_total / text_quantity, 6)
        when 'text_price' then text_unit_price
    end as line_unit_price
from parsed
