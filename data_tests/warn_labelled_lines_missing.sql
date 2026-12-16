-- Warns when a labelled line is no longer in the clean data (the city edited or removed it,
-- or it was quarantined). eval_rule_accuracy leaves it out, so the sample shrinks.
{{ config(severity = 'warn', tags = ['full_data']) }}

select sample, line_id
from {{ ref('eval_label_comparison') }}
where not line_found
group by sample, line_id
