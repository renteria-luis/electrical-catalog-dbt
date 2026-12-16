-- Reads a product type and its attributes out of each clean line's text, with plain regular
-- expressions. Every rule runs on the line's description first and on the commodity name
-- second; the description wins when both give a value. Accuracy is measured against the
-- hand-labelled lines in models/evaluation (rules for labelling: docs/labelling.md).
with lines as (
    select
        line_id,
        commodity_code,
        left(commodity_code, 5) as class_item,
        -- the class name "(EXCEPT CABLE AND WIRE)" must not read as a cable
        regexp_replace(upper(item_description), 'EXCEPT CABLE AN(D WIRE)?', '', 'g') as item_text,
        regexp_replace(upper(commodity_description), 'EXCEPT CABLE AN(D WIRE)?', '', 'g')
            as commodity_text,
        -- "(1) Breaker Control Panel ... (1) Fuse Block" or "2 EA Cable ... 5 EA Capacitor":
        -- two of the same item marker means the line lists several items
        coalesce(
            len(regexp_extract_all(upper(item_description), '\(\d+\)\s*[A-Z]')) >= 2
            or len(regexp_extract_all(upper(item_description), '\b\d+\s*EA\b')) >= 2
            or len(regexp_extract_all(upper(item_description), '\bQTY\W*\d')) >= 2
            or len(regexp_extract_all(item_description, '@\s*\$')) >= 2,
            false
        ) as is_several_items
    from {{ ref('int_austin__po_lines_clean') }}
),

-- One row per line and text. A commodity name is used only at item level (codes longer than
-- 5 digits, such as "LAMP FROSTED A19 75W"); class-level names list several products.
texts as (
    select line_id, 1 as priority, item_text as text
    from lines
    where item_text is not null
    union all
    select line_id, 2 as priority, commodity_text as text
    from lines
    where length(commodity_code) > 5
),

-- every rule on every text; first match wins inside each CASE, so order matters
readings as (
    select
        line_id,
        priority,
        case
            when regexp_matches(text, 'MAINTENANCE|FREIGHT|SHIPPING|\bLABOR\b|SERVICE (AGREEMENT|CONTRACT|CALL)|\bINSTALLATION\b')
                then 'service'
            -- current transformers are sold for metering, so they come before transformers
            when regexp_matches(text, 'CURRENT TRANSFORMER|TRANSFORMER,? CURRENT|\bCTS\b|\bMETERS?\b|VOLTMETER|AMMETER|MULTIMETER')
                then 'meter'
            when regexp_matches(text, 'TRANSFORMER|\bXFMRS?\b') then 'transformer'
            when regexp_matches(text, 'SWITCHGEAR|RECLOSER|INTERRUPTER|SECTIONALIZER')
                then 'switchgear'
            when regexp_matches(text, 'BREAKER|PANELBOARD|PANEL BOARD|LOAD ?CENTER')
                then 'breaker_panel'
            -- products the guide files under other; after the types above, because a
            -- transformer "WITH TANK MOUNTED ARRESTER" is still a transformer
            when regexp_matches(text, '\bGUY\b|LASHING|\bTIES?\b|TIE WRAPS?|\bMARKERS?\b|\bRELAYS?\b|CONTACTORS?|RECEPTACLES?|\bGFC?I\b|CAPACITORS?|INSULATORS?|GROUND(ING)? RODS?|LIGHTNING|ARRESTERS?')
                then 'other'
            when regexp_matches(text, '\bFUSES?\b|FUSE ?(HOLDER|BLOCK|LINK)') then 'fuse'
            when regexp_matches(text, '\bMOTORS?\b|GENERATOR') then 'motor_generator'
            when regexp_matches(text, '\bLAMPS?\b|LIGHTING|LIGHT FIXTURE|\bFIXTURES?\b|LUMINAIRE|BALLAST|\bLED\b|FLASHLIGHT|STREET ?LIGHT|\bBULBS?\b|PHOTOCELL|PHOTOCONTROL|\bLM\b|LUMENS?')
                then 'lighting'
            when regexp_matches(text, 'RATCHET|WRENCH|PLIERS|SCREWDRIVER|\bTOOLS?\b|TESTERS?\b|CRIMPER|STRIPPER|HOT ?STICK|\bBAGS?\b|LOCATOR')
                then 'tool'
            when regexp_matches(text, 'CONNECTORS?|\bLUGS?\b|SPLICE|TERMINATION|TERMINATOR|POTHEAD|CONDUIT|CONDULET|FITTINGS?|BUSHINGS?|COUPLINGS?|\bSTRUT\b|\bPLATES?\b|WIRE ?NUTS?')
                then 'connector_fitting'
            when regexp_matches(text, '\bCABLES?\b|\bWIRES?\b|\bCORDS?\b|THHN|THWN|XHHW|\bAWG\b|\bMCM\b|KCMIL|\bCAT ?[56]E?\b|\bCOAX|TRIPLEX|DUPLEX|QUADRUPLEX|\bSOOW\b|\bSPT\b')
                then 'wire_cable'
            -- weaker words: "CORD ... WITH MOULDED PLUG" is a cord, so these come after wire
            when regexp_matches(text, '\bPLUGS?\b|ADAPTERS?') then 'connector_fitting'
        end as product_type,

        -- "SPEC 1579", "SPECIFICATION E-709" or a bare "E-1579"; E-0649 is the same spec as E-649
        try_cast(nullif(regexp_extract(text, '(?:\bSPEC(?:S|IFICATION)?\.?\s*(?:NO\.?\s*)?(?:E\s*-?\s*)?|\bE\s*-\s*)(\d{3,4})\b', 1), '') as integer)
            as spec_digits,
        try_cast(nullif(regexp_extract(text, '\b(\d+(?:\.\d+)?)\s*-?\s*KVA\b', 1), '') as decimal(10, 2))
            as kva,
        case
            when regexp_matches(text, 'SINGLE[\s-]*PHASE|\b1[\s-]*(PH|PHASE)\b') then 1
            when regexp_matches(text, 'THREE[\s-]*PHASE|\b3[\s-]*(PH|PHASE)\b') then 3
        end as phase,
        -- "TRANSFORMER, USED, ..." and "..., REFURBISHED" cost a fraction of a new unit;
        -- "WILL BE USED AS" is not a condition, so used needs commas around it
        case
            when regexp_matches(text, ',\s*USED\s*[,.]') then 'used'
            -- also typed "REFURB" and "REFUBISHED"
            when regexp_matches(text, '\bREFU?RB|\bREFUB|RECONDITION') then 'refurbished'
        end as item_condition,
        case
            when regexp_matches(text, 'POLE[\s-]*MOUNT') then 'pole'
            when regexp_matches(text, 'PAD[\s-]*MOUNT') then 'pad'
            when regexp_matches(text, '\bNETWORK\b') then 'network'
        end as mount,

        -- a voltage pair such as 120/240 V or 480Y/277 V is the low side; else the first voltage
        nullif(regexp_extract(text, '\b\d{3}\s*Y?\s*[/-]\s*\d{3}\s*(?:VOLTS?|VAC|V)\b', 0), '')
            as voltage_pair,
        try_cast(nullif(regexp_extract(text, '\b(\d+(?:\.\d+)?)\s*(?:KV|VOLTS?|VAC|VDC|V)\b', 1), '') as double)
            as voltage_number,
        nullif(regexp_extract(text, '\b\d+(?:\.\d+)?\s*(KV|VOLTS?|VAC|VDC|V)\b', 1), '')
            as voltage_unit,

        -- wire size, in the order the patterns are trusted
        coalesce(
            nullif(regexp_extract(text, '\b(\d{3,4})\s*-?\s*(?:MCM|KCMIL)\b', 1), '') || ' kcmil',
            coalesce(
                nullif(regexp_extract(text, '\b([1-4]/0)\b', 1), ''),
                nullif(regexp_extract(text, '#\s*(\d{1,2})\b', 1), ''),
                nullif(regexp_extract(text, '\b(\d{1,2})\s*(?:AWG|GAUGE|GA)\b', 1), ''),
                nullif(regexp_extract(text, '\bNO\.\s*(\d{1,2})\b', 1), ''),
                nullif(regexp_extract(text, '(?:THHN|THWN|XHHW)[\s-]+(\d{1,2})\b', 1), ''),
                -- 14/3 SPT, 24/4PR: size, then the number of conductors or pairs
                nullif(regexp_extract(text, '\b(\d{1,2})/\d{1,2}\s*(?:PR|C|SPT|SJ\w*|SO\w*|ST\w*)\b', 1), ''),
                -- 18 16STR: size, then the number of strands
                nullif(regexp_extract(text, '\b(\d{1,2})\s+\d{1,3}\s*STR\b', 1), '')
            ) || ' AWG'
        ) as wire_size,
        case
            when regexp_matches(text, 'COPPER|\bCU\b|\bCOP\b|\bTNC\b|TINNED') then 'copper'
            when regexp_matches(text, 'ALUMINUM|ALUMINIUM|\bALUM\b|\bAL\b') then 'aluminum'
        end as conductor,
        coalesce(
            nullif(regexp_extract(text, '\b(THHN/THWN-2|THHN/THWN|THHN|THWN-2|THWN|XHHW-2|XHHW|RHW-2|RHH|USE-2|SJEOOW|SJOOW|SJOW|SOOW|SPT-3|SPT-2|SPT-1|DLO|XLPE|XLP|EPR|PVC|TFFN|MTW)\b', 1), ''),
            case when regexp_matches(text, 'CROSS[\s-]*LINKED POLYETHYLENE') then 'XLP' end
        ) as insulation,

        case
            -- "15 TO 60 AMP" and "15 AMP TO 60 AMP" are ranges, not ratings
            when regexp_matches(text, '\d\s*(?:AMPS?\s*)?(?:TO|-)\s*\d+\s*AMP') then null
            else try_cast(replace(nullif(regexp_extract(text, '\b(\d{1,4}(?:,\d{3})?)\s*-?\s*(?:AMPS?|AMPERES?|A)\b', 1), ''), ',', '') as integer)
        end as amps,
        case
            -- a panelboard's "42 SINGLE POLE SPACES" describes its breakers, not itself; the
            -- line is a panelboard when one is named before any breaker
            when regexp_matches(regexp_replace(text, 'BREAKER.*$', ''), 'PANELBOARD|PANEL BOARD|LOAD ?CENTER')
                then null
            when regexp_matches(text, 'SINGLE[\s-]*POLE') then 1
            when regexp_matches(text, '(DOUBLE|TWO)[\s-]*POLE') then 2
            when regexp_matches(text, '(TRIPLE|THREE)[\s-]*POLE') then 3
            else try_cast(coalesce(
                nullif(regexp_extract(text, '\b([1-4])\s*-?\s*POLES?\b', 1), ''),
                nullif(regexp_extract(text, '\b([1-4])P\b', 1), '')
            ) as integer)
        end as poles,

        -- "Part Number 900 003" keeps its second group of digits
        nullif(regexp_extract(text, '(?:PART\s*(?:#|NO\.?|NUMBER|:)|\bP/?N\b|CATALOG\s*(?:#|NO\.?)|\bCAT\.?\s*#|MODEL\s*(?:#|NO\.?))\s*[:#]?\s*([A-Z0-9][A-Z0-9./-]{2,}(?:\s\d{3,}\b)*)', 1), '')
            as part_number
    from texts
),

-- one value per line and rule: the description's, or the commodity name's when it has none
picked as (
    select
        line_id,
        min_by(product_type, priority) filter (where product_type is not null) as text_product_type,
        min(priority) filter (where product_type is not null) as product_type_priority,
        min_by(spec_digits, priority) filter (where spec_digits is not null) as spec_digits,
        min_by(kva, priority) filter (where kva is not null) as kva,
        min_by(phase, priority) filter (where phase is not null) as phase,
        min_by(mount, priority) filter (where mount is not null) as mount,
        min_by(item_condition, priority) filter (where item_condition is not null)
            as item_condition,
        min_by(voltage_pair, priority) filter (where voltage_pair is not null) as voltage_pair,
        min_by(voltage_number, priority) filter (where voltage_number is not null) as voltage_number,
        min_by(voltage_unit, priority) filter (where voltage_number is not null) as voltage_unit,
        min_by(wire_size, priority) filter (where wire_size is not null) as wire_size,
        min_by(conductor, priority) filter (where conductor is not null) as conductor,
        min_by(insulation, priority) filter (where insulation is not null) as insulation,
        min_by(amps, priority) filter (where amps is not null) as amps,
        min_by(poles, priority) filter (where poles is not null) as poles,
        min_by(part_number, priority) filter (where part_number is not null) as part_number
    from readings
    group by line_id
),

typed as (
    select
        lines.line_id,
        lines.is_several_items,
        coalesce(picked.text_product_type, classes.product_type, 'other') as product_type,
        case
            when picked.product_type_priority = 1 then 'description'
            when picked.product_type_priority = 2 then 'commodity_item'
            when classes.product_type is not null then 'commodity_class'
            else 'none'
        end as product_type_source,
        picked.* exclude (line_id, text_product_type, product_type_priority)
    from lines
    left join picked
        on lines.line_id = picked.line_id
    left join {{ ref('nigp_product_type') }} as classes
        on lines.class_item = classes.class_item
)

-- each attribute is kept only for the product types it describes
select
    line_id,
    product_type,
    product_type_source,
    is_several_items,
    case when product_type in ('transformer', 'switchgear') then 'E-' || cast(spec_digits as varchar) end
        as spec_number,
    case when product_type = 'transformer' then kva end as kva,
    phase,
    case when product_type in ('transformer', 'switchgear') then mount end as mount,
    case when product_type = 'transformer' then item_condition end as item_condition,
    coalesce(
        replace(regexp_replace(regexp_replace(voltage_pair, '\s+', '', 'g'), '(VOLTS?|VAC|V)$', ''), '-', '/'),
        cast(cast(round(voltage_number * if(voltage_unit = 'KV', 1000, 1)) as integer) as varchar)
    ) as voltage,
    case when product_type = 'wire_cable' then wire_size end as wire_size,
    case when product_type = 'wire_cable' then conductor end as conductor,
    case when product_type = 'wire_cable' then insulation end as insulation,
    amps,
    case when product_type = 'breaker_panel' then poles end as poles,
    part_number,
    -- letters and digits only, so "3BR-1224" and "3BR1224" match; three characters or fewer
    -- ("PN: 324") are too short to tell one maker's item from another's
    case
        when length(regexp_replace(part_number, '[^A-Z0-9]', '', 'g')) >= 4
            then regexp_replace(part_number, '[^A-Z0-9]', '', 'g')
    end as part_number_key
from typed
