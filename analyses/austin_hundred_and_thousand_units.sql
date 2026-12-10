-- Lines priced per hundred or per thousand, to check whether the price fits the label
select unit_of_measure, unit_of_meas_desc, quantity, unit_price,
       left(coalesce(extended_description, commodity_description), 60) as description
from {{ source('austin', 'po_lines') }}
where unit_of_measure in ('C', 'M', 'MFT')
order by unit_of_measure
