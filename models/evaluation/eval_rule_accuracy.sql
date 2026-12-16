-- Precision and recall of each attribute rule on the labelled lines, and of each product type.
-- precision = right values / values the rule gave; recall = right values / values in the labels.
-- A wrong value counts against both.
{{ config(tags = ['full_data']) }}

with comparison as (
    select * from {{ ref('eval_label_comparison') }}
),

attributes as (
    select
        field,
        cast(null as varchar) as product_type,
        cast(count(*) as integer) as lines,
        cast(count(label_value) as integer) as labelled,
        cast(count(rule_value) as integer) as read_by_rule,
        cast(count_if(outcome = 'correct') as integer) as true_positives,
        cast(count_if(outcome in ('extra', 'wrong')) as integer) as false_positives,
        cast(count_if(outcome in ('missed', 'wrong')) as integer) as false_negatives
    from comparison
    -- a labelled line the city has since edited or removed has nothing to compare
    where field != 'product_type' and line_found
    group by field
),

-- for one type: a hit is labelled and read as that type; a false positive is read as it but
-- labelled otherwise; a false negative is labelled as it but read otherwise
types as (
    select distinct label_value as product_type
    from comparison
    where field = 'product_type'
),

per_type as (
    select
        'product_type' as field,
        types.product_type,
        cast(count(*) as integer) as lines,
        cast(count_if(comparison.label_value = types.product_type) as integer) as labelled,
        cast(count_if(comparison.rule_value = types.product_type) as integer) as read_by_rule,
        cast(count_if(comparison.label_value = types.product_type
            and comparison.rule_value = types.product_type) as integer) as true_positives,
        cast(count_if(comparison.label_value != types.product_type
            and comparison.rule_value = types.product_type) as integer) as false_positives,
        cast(count_if(comparison.label_value = types.product_type
            and comparison.rule_value is distinct from types.product_type) as integer) as false_negatives
    from types
    cross join comparison
    where comparison.field = 'product_type' and comparison.line_found
    group by types.product_type
),

combined as (
    select * from attributes
    union all
    select * from per_type
)

select
    *,
    round(true_positives / nullif(true_positives + false_positives, 0), 3) as precision,
    round(true_positives / nullif(true_positives + false_negatives, 0), 3) as recall
from combined
