-- Every labelled line next to what the rules read, one row per line and field.
-- Product type is compared on the main sample only: the wire and breaker sample was picked by
-- type, so it would flatter the type rules.
{{ config(tags = ['full_data']) }}

{% set numeric_fields = ['kva', 'phase', 'amps', 'poles'] %}
{% set text_fields = ['product_type', 'mount', 'voltage', 'wire_size', 'conductor', 'insulation'] %}

with labels as (
    select 'main' as sample, * from {{ ref('austin_label_sample') }}
    union all
    select 'wire_breakers' as sample, * from {{ ref('austin_label_sample_wire_breakers') }}
),

rules as (
    select * from {{ ref('int_austin__po_line_attributes') }}
),

pairs as (
    {%- for field in numeric_fields + text_fields %}
    select
        labels.sample,
        labels.line_id,
        rules.line_id is not null as line_found,
        '{{ field }}' as field,
        {%- if field in numeric_fields %}
        -- as numbers, so a label of 50 equals a rule value of 50.00
        cast(try_cast(nullif(trim(labels.{{ field }}), '') as double) as varchar) as label_value,
        cast(cast(rules.{{ field }} as double) as varchar) as rule_value
        {%- else %}
        lower(nullif(trim(labels.{{ field }}), '')) as label_value,
        lower(rules.{{ field }}) as rule_value
        {%- endif %}
    from labels
    left join rules
        on labels.line_id = rules.line_id
    {%- if field == 'product_type' %}
    where labels.sample = 'main'
    {%- endif %}
    {% if not loop.last %}union all{% endif %}
    {%- endfor %}
)

select
    *,
    case
        when label_value is null and rule_value is null then 'both_blank'
        when label_value = rule_value then 'correct'
        when label_value is null then 'extra'
        when rule_value is null then 'missed'
        else 'wrong'
    end as outcome
from pairs
