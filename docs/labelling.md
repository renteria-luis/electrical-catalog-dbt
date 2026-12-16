# Labelling guide

`labels/austin_label_sample.csv` holds 100 Austin purchase lines to label by hand. The labels are the answer key for the rules that read product type and attributes out of the text: each rule's precision and recall is measured against them.

`labels/austin_label_sample_wire_breakers.csv` holds 50 more lines, 25 wire and 25 breaker, because the first sample has only 5 wire lines and 2 breakers. It measures how well wire and breaker attributes are read. It says nothing about product type, since its lines were picked by type.

## How the lines were picked

The sample was drawn once, before any attribute rule existed, so no rule can be tuned to it. `python -m catalog_ingest.label_sample` refuses to overwrite the file.

- Lines are grouped by NIGP class-item (the first five digits of the commodity code). That gives 59 groups.
- Each group gets seats in proportion to the square root of its size. Transformers are over half the lines, and a plain random draw would give them about 55 of the 100 seats; this way they get 14, and wire, meters and breakers still show up.
- Within a group, lines are picked by a hash of their id with a fixed seed, so the same data always gives the same sample.
- Lines with a phone number or a buyer or requestor name in the text were left out.

The main sample was drawn on 2026-12-10. The name filter grew on 2026-12-15, so running the script on today's data would swap the one "ordered for" line for another; the frozen file, with that name removed by hand, is the sample.

The wire and breaker sample is drawn the same way, from lines with a description that are not in the first sample. Wire lines come from the wire class-items, leaving out ties, guy strand and cable accessories. Most lines in the breaker class-item (28514) are conduit, boxes and fittings, so only lines that say "breaker" are kept. `python -m catalog_ingest.label_sample --wire-breakers` draws it, and won't overwrite it either.

## What to fill in

Label only what the line itself says, in `item_description` or `commodity_description`. Leave a field blank when the line doesn't state it, even if you could guess. Use `notes` for anything odd.

| Column | Values | Example from a description |
|---|---|---|
| `product_type` | transformer, wire_cable, breaker_panel, switchgear, meter, lighting, fuse, connector_fitting, motor_generator, tool, service, other | `TRANSFORMER, DISTRIBUTION, ...` → transformer |
| `kva` | number, transformers only | `50KVA` → 50 |
| `phase` | 1 or 3 | `SINGLE PHASE` → 1 |
| `mount` | pole, pad, network, other | `POLE MOUNT` → pole |
| `voltage` | the low-side or rated voltage as written, digits and slashes only | `120/240 VOLT` → 120/240; `480Y/277V` → 480Y/277 |
| `wire_size` | AWG or kcmil as written | `#10` → 10 AWG; `4/0` → 4/0 AWG |
| `conductor` | copper or aluminum | `STRD Copper` → copper |
| `insulation` | the type as written | `THHN` |
| `amps` | number | `20A` → 20 |
| `poles` | number, breakers and switches only | `2P` → 2 |
| `notes` | free text | |

Rules for the hard cases:

- One line, several items: label the first item and write "several items" in `notes`.
- Services, freight and maintenance agreements are `service`, with no attributes.
- A line with no description gets a `product_type` from `commodity_description` only when that names one product; otherwise `other`.
- A description that is only a blank receiving form ("RC LN___ QTY DEL___"), a work order or a contract number counts as no description.
- When the description and the commodity disagree, the description wins and `notes` says so. A ratchet filed under crimp connectors is a `tool`.
- Voltages in kV are written in volts: `15KV` → 15000, `15.5KV` → 15500.
- Read an attribute only from words, never from a part number: `TFJ224224` gives no amps or poles.
- A range is not a value: "15 to 60 amp" leaves `amps` blank, with the range in `notes`.
- `MCM` is kcmil: `600-MCM` → 600 kcmil. Cable ratings such as CMR (riser) are not insulation.
- A panelboard's `amps` is its main rating; `poles` stays blank, because it describes breakers and switches only.

What goes in each type, where it isn't obvious:

- `wire_cable` is wire that carries current, including cords. Guy wire, lashing wire and cable ties are `other`.
- `connector_fitting` covers connectors, lugs, cable terminations, conduit and its fittings, bushings and strut fittings.
- `meter` covers revenue, power-quality and hand-held meters, and current transformers sold for metering. Testers are `tool`.
- `breaker_panel` covers circuit breakers of any voltage, load centers and panelboards.
- `switchgear` covers switchgear, reclosers and interrupters. Relays, contactors, receptacles, capacitors, insulators and ground rods are `other`.
- `lighting` covers lamps, ballasts, fixtures, light poles, flashlights and street-light controls.
