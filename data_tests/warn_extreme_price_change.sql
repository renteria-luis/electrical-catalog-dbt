-- Warns on a price that moved more than tenfold from the product's previous purchase. Real
-- prices rarely do; it usually means two products share a key, or a unit means different
-- things on two lines (EA for one foot on one line, EA for a 300-foot cut on another).
{{ config(severity = 'warn') }}

select line_id, product_id, base_unit_price, previous_base_unit_price, price_change_pct
from {{ ref('fct_product_price_change') }}
where price_change_pct > 9 or price_change_pct < -0.9
