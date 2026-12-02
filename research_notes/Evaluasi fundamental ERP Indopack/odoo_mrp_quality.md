# Odoo 17/18 Manufacturing (mrp, mrp_account, stock) and Quality: source-level benchmark for Indopack

Method: raw source files were downloaded from github.com/odoo/odoo branches 17.0 and 18.0 (2026-11-11) and read directly. Each function name below was checked in that source. Each claim was cross-checked against official docs at odoo.com/documentation/18.0 where a docs page exists. Line numbers refer to the 18.0 files as downloaded. The 17.0 and 18.0 logic is the same unless a note says otherwise. Context: Indopack audit `docs/AUDIT_INTEGRASI_ODOO_2026-11.md` sections 3 (H1–H8), 10 (S1–S6, J1–J7), 11 (priority list).

Source base URLs used below:
- `mrp_account/models/product.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/product.py
- `mrp_account/models/mrp_production.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/mrp_production.py
- `mrp_account/models/stock_move.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/stock_move.py
- `mrp_account/models/mrp_workcenter.py` / `mrp_workorder.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/
- `mrp/models/mrp_bom.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_bom.py
- `mrp/models/mrp_production.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_production.py
- `mrp/models/mrp_workorder.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workorder.py
- `mrp/models/mrp_workcenter.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workcenter.py
- `mrp/models/mrp_routing.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_routing.py
- `mrp/models/stock_rule.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_rule.py
- `mrp/models/stock_move.py`, `mrp/models/stock_scrap.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/
- `mrp/wizard/mrp_production_split.py` — https://github.com/odoo/odoo/blob/18.0/addons/mrp/wizard/mrp_production_split.py
- `stock/models/stock_rule.py`, `stock/models/stock_scrap.py`, `stock/models/stock_warehouse.py` — https://github.com/odoo/odoo/blob/18.0/addons/stock/models/
- `stock_account/models/stock_move.py` — https://github.com/odoo/odoo/blob/18.0/addons/stock_account/models/stock_move.py
- `sale_stock/models/sale_order_line.py` — https://github.com/odoo/odoo/blob/18.0/addons/sale_stock/models/sale_order_line.py

## Q1. BOM: model, by-products, kits/phantom, cost rollup (`_compute_bom_price`, `action_bom_cost`); how to model a printed cup + lid bundle

### Takeaway
Odoo has two BoM types: `normal` (a manufactured product with its own stock) and `phantom` (a kit, exploded into components on every stock move). The BoM cost rollup is a simple sum. Components count at their current `standard_price`. Operations count as expected minutes ÷ 60 × work-center cost per hour. By-product `cost_share` is subtracted. The total is divided by the BoM quantity. For Indopack, the natural model is a two-level design: the printed cup is a `normal` BoM (blank cup + ink, operation "Sablon"), and the cup + lid bundle is a `phantom` kit (printed cup + lid). This kit is the "Cara Odoo" behind audit fix H1: the lid cost comes from the lid actually in the kit.

### Cited Findings
- `mrp.bom.type` is a Selection with two values: `('normal', 'Manufacture this product')` and `('phantom', 'Kit')`. The default is `normal` (`mrp_bom.py` lines 28–31). — [mrp_bom.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_bom.py)
- Other BoM fields:
  - `product_qty` has the help text "the smallest quantity that this product can be produced in". It is enforced `> 0` by the SQL constraint `qty_positive`.
  - `bom_line_ids` (`mrp.bom.line`), `byproduct_ids` (`mrp.bom.byproduct`) and `operation_ids` (`mrp.routing.workcenter`) hold the lines, by-products and operations.
  - `ready_to_produce` takes `all_available` (default) or `asap`. `asap` means "When components for 1st operation are available".
  - `consumption` takes `flexible`, `warning` (default) or `strict`. `strict` means only a manager can close an MO whose consumption differs from the BoM.
  - `produce_delay` is the Manufacturing Lead Time in days. `days_to_prepare_mo` is the number of days the MO is created and confirmed in advance.
  - Source: lines 28–95. — [mrp_bom.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_bom.py)
- By-products carry a `cost_share` percentage. Validation rejects a negative share and a total share above 100 (around line 199). — [mrp_bom.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_bom.py)
- Kit explosion on stock moves: `stock.move.action_explode()` calls `_bom_find(..., bom_type='phantom')`. It computes `factor = qty / bom.product_qty` and calls `bom.explode(...)`. It then creates one move per component (`_generate_all_phantom_moves`) and cancels and unlinks the kit's own move. The function recurses, so nested kits explode too. — [mrp/models/stock_move.py 18.0 `action_explode`](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_move.py)
- Docs, kit behaviour: the kit shows as one line on the sales order, while the delivery lists each component. Stock is managed at component level, and "Stock adjustments cannot be handled at the kit-level". An untracked kit cannot be sold when a required component is out of stock. — [Odoo 18 docs: Kit shipping](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/manufacturing/advanced_configuration/kit_shipping.html)
- Kit COGS: `mrp_account` overrides `product.product._compute_average_price`. For a kit it explodes the phantom BoM. It sums each component line quantity × that component's own `_compute_average_price` over its delivered moves, then divides by `bom.product_qty`. So the invoice COGS of a kit equals the real cost of the components actually delivered. — [mrp_account/models/product.py 18.0 lines 56–80](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/product.py)
- Cost rollup, `product.product._compute_bom_price(bom, boms_to_recompute, byproduct_bom)`:
  - Operations: for each `bom.operation_ids` not skipped, `duration_expected = workcenter._get_expected_duration(product) + op.time_cycle * 100 / workcenter.time_efficiency`, and `total += duration_expected/60 * op._total_cost_per_hour()`.
  - Components: for each BoM line, add `line.product_id.standard_price × line.product_qty` (UoM-converted). If the line has a `child_bom_id` listed in `boms_to_recompute`, the child BoM price is computed recursively instead.
  - By-products: `total *= (1 - sum(cost_share)/100)`.
  - Result: `total / bom.product_qty`.
  - Source: lines 82–120. — [mrp_account/models/product.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/product.py)
- `action_bom_cost()` (list action) searches all BoMs of the selected products and calls `_set_price_from_bom`, which writes `standard_price = _compute_bom_price(bom)`. `button_bom_cost()` does the same for a single product. A product that is only a by-product gets its price from the BoM that produces it, using its cost share. — [mrp_account/models/product.py 18.0 lines 20–54](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/product.py)
- Docs: "Compute Price from BoM" resets the product cost to the expected BoM cost. The reset is not permanent: "the cost keeps averaging with the real costs of future MOs". Component cost is the average purchase cost, and a manually entered cost is overwritten by the next PO. — [Odoo 18 docs: Manufacturing order costs](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/manufacturing/basic_setup/mo_costs.html)
- The rollup operation term ignores quantity: it uses one `time_cycle` per BoM quantity. The MO duration formula instead uses `ceil(qty / capacity)` cycles (see Q3). — source comparison of [mrp_account/models/product.py](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/product.py) vs [mrp_routing.py `_get_duration_expected`](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_routing.py)

### Inferences
- Suggested Indopack model:
  - (a) Product "Cup 16oz sablon <logo>". Normal BoM per 1,000 pcs: 1,000 blank cups (bought), X gram of ink (bought, or monthly estimate, see H4). One operation "Sablon" on work center "Mesin sablon".
  - (b) Product "Paket cup sablon + tutup". Phantom BoM: 1 printed cup + 1 lid of the specific lid SKU (per variant, or a separate kit per lid type).
  - The kit makes the lid a real stock move. Lid stock and lid COGS then follow the lid the customer actually got, which is the H1 fix. There is one source of lid cost (H3) instead of three.
- Copy: the rollup formula (components at current cost + setup/run time × rate − by-product share) ÷ batch size. It is a small pure function and is easy to test.
- Copy: the `consumption` = warning concept: allow extra blank cups (reject) but show the difference at closing.
- Skip: variant-attribute line filtering (`bom_product_template_attribute_value_ids`), multi-BoM `sequence` and `picking_type`-based BoM selection, and by-products. Indopack has no meaningful by-product. Rejected cups are waste, not a saleable by-product, unless "cup reject sold cheaply" is a real flow.
- Kits with a customer-specific logo would need one kit product per logo. A lighter custom ERP can store `pairedKodeBarang`/`qtyTutup` on the order line and explode it in code. That is the same idea without the product explosion.

### Gaps
- The `_total_cost_per_hour()` body on `mrp.routing.workcenter` was not read line by line. The docs say the MO cost uses the work-center "per employee" rate plus any per-workcenter operating rate (mo_costs page). The exact employee-cost field belongs to the HR-linked mrp modules, and it was not verified which edition provides it.

## Q2. Manufacturing orders: states, reservation, consumption (`_post_inventory`, `_cal_price`), scrap and how it is valued and journaled

### Takeaway
The MO `state` is computed from its moves and work orders. Component readiness is a separate `reservation_state`. Closing calls `_post_inventory`: picked component moves are done, unpicked ones are cancelled, and `_cal_price` sets the finished unit cost. That cost is the real consumed component value, plus actual work-center time × cost per hour, plus `extra_cost`, minus by-product share, divided by quantity produced. Extra consumption from rejects therefore raises the unit cost of good cups automatically. A formal `stock.scrap` instead moves value to a scrap/loss account. These are two different accounting treatments.

### Cited Findings
- States: `mrp.production._compute_state` derives them in this order:
  - `draft` when the MO is not yet saved or confirmed.
  - `cancel` when all finished moves are cancelled.
  - `done` when all raw and finished moves are done or cancelled.
  - `to_close` when all work orders are done or cancelled, or, without work orders, when `qty_producing >= product_qty`.
  - `progress` when any work order is in progress or done, or `qty_producing > 0`, or any raw move is `picked`.
  - Otherwise the MO stays `confirmed`.
  - Source: around line 548. — [mrp_production.py 18.0 `_compute_state`](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_production.py)
- Reservation: `_compute_reservation_state` takes the "relevant state" of non-picked, non-zero raw moves (`_get_relevant_state_among_moves`). If that state is `partially_available` and the BoM has operations with `ready_to_produce == 'asap'`, it uses `_get_ready_to_produce_state()` (first-operation components only). Otherwise a partial reservation shows as `confirmed` (waiting). The result is False for draft, done or cancel. — [mrp_production.py 18.0 `_compute_reservation_state` ~line 638](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_production.py)
- The 18.0 MO also has `production_capacity` (`_compute_production_capacity`, ~line 441). It is the quantity producible from on-hand component stock: `min(qty_available / unit_factor)` over the raw moves, capped at `product_qty`. — [mrp_production.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_production.py)
- `_post_inventory(cancel_backorder)` (~line 1815):
  - Raw moves that are `picked` and not done go through `_action_done()`. Unpicked raw moves are `_action_cancel()`-ed.
  - The finished move quantity is set to `qty_producing - qty_produced`.
  - Every work order not done gets a refreshed `duration_expected`. A work order with `duration == 0` gets `duration = duration_expected`, so it is costed even if nobody timed it.
  - Then `order._cal_price(consumed_moves)` runs, and the finished moves are marked picked and done.
  - Finished move lines are linked to consumed lines (`consume_line_ids`) for traceability.
  - Source: [mrp_production.py 18.0 `_post_inventory`](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_production.py)
- `_cal_price` in mrp_account:
  - `total_cost = -sum(consumed_moves.stock_valuation_layer_ids.value) + Σ workorder._cal_cost() + extra_cost × qty`.
  - Each by-product with `cost_share` gets `price_unit = total_cost × share/100 / qty`.
  - The finished move gets `price_unit = total_cost × (1 - Σshare/100) / quantity`.
  - This applies only to products with a `fifo` or `average` cost method. A `standard` cost product keeps its standard price.
  - Source: [mrp_account/models/mrp_production.py 18.0 `_cal_price`](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/mrp_production.py); same code at [17.0](https://github.com/odoo/odoo/blob/17.0/addons/mrp_account/models/mrp_production.py)
- Consumption checks: the BoM `consumption` setting (flexible / warning / strict) is applied through `_get_consumption_issues` when the MO is marked done. — [mrp_bom.py](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_bom.py), [mrp_production.py `_get_consumption_issues`](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_production.py)
- Scrap model (`stock.scrap`):
  - `scrap_location_id` is the company location with `scrap_location=True`.
  - `scrap_reason_tag_ids` holds reason tags.
  - `should_replenish` triggers a replenishment of the scrapped quantity.
  - `do_scrap()` creates and validates a move from `location_id` to `scrap_location_id` (`_prepare_move_values`).
  - Source: [stock/models/stock_scrap.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/stock/models/stock_scrap.py)
- MRP scrap (`mrp/models/stock_scrap.py`):
  - Adds `production_id` and `workorder_id`. The workorder link is informative only.
  - Source location: the MO's `location_src_id` while the MO is not done (component scrap), or `location_dest_id` once done (finished-good scrap).
  - The move is linked as `production_id` when the scrapped product is a finished product of the MO, and as `raw_material_production_id` when it is a component.
  - Kits can be scrapped through `bom_id`.
  - `do_replenish` reuses the MO's procurement group.
  - Source: [mrp/models/stock_scrap.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_scrap.py)
- Scrap journal entry: a scrap is an "out" move. In `stock_account` `_account_entry_move`, an out move posts credit to the stock valuation account and debit to `acc_dest`. `_get_dest_account` returns `location_dest_id.valuation_in_account_id` when the destination usage is `production` or `inventory` (the scrap location type), falling back to the product's `stock_output` account. The amount is the move's SVL value at the product's FIFO/AVCO/standard cost. Only storable products are valued: `is_storable` in 18.0. — [stock_account/models/stock_move.py 18.0 `_account_entry_move`, `_get_dest_account`](https://github.com/odoo/odoo/blob/18.0/addons/stock_account/models/stock_move.py)
- Component consumption in an MO is journaled through the production account. In `mrp_account` `stock.move`:
  - `_get_dest_account` for a move into production uses `location_dest_id.valuation_in_account_id`, else the category `property_stock_account_production_cost_id`, else `stock_output`.
  - `_get_src_account` for a finished move out of production mirrors this.
  - The category field help says workcenter or employee costs "will remain on the account once the production is completed".
  - Source: [mrp_account/models/stock_move.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/stock_move.py), [mrp_account/models/product.py `property_stock_account_production_cost_id`](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/product.py)

### Inferences
- Odoo offers two places to record print reject. Indopack should decide explicitly:
  - (A) Over-consume blank cups on the MO. For example, 1,030 blank cups consumed for 1,000 good cups. `_cal_price` divides the full component value by the good quantity, so the reject cost is absorbed into the printed-cup unit cost. This is what H5 calls the per-pcs HPP that includes reject.
  - (B) Use `stock.scrap` linked to the MO. The value goes Dr scrap-location account / Cr stock, so it is visible as a loss line and does not inflate the unit cost.
  - For a 3-person shop, (A) with the BoM `consumption = warning` style difference report is simplest, plus a "reject qty + reason" field for QC statistics. Use (B) only if the owner wants reject as a separate expense line on the P&L.
- Copy: separate "MO status" from "component readiness" (`reservation_state`). This is the audit S2 fix: cup short means "Menunggu barang" (waiting for stock), not "Urgent".
- Copy: `production_capacity` ("can make N from current stock"). It is one line of code and tells the scheduler how much can start now.
- Copy: the default "duration = expected if not timed". Without it the labour cost would be zero.
- Skip: lots/serials, `consume_line_ids` traceability, unbuild, multi-step pick-before-manufacture.

### Gaps
- The per-line body of `_get_consumption_issues` and the strict-mode manager check were not read in detail. Only the function's existence and the field help were checked.

## Q3. Work centers, capacity, time_efficiency, OEE, working calendar, `_plan_workorders`, MO splitting

### Takeaway
Odoo's duration model is: `setup + cleanup + ceil(qty / capacity) × time_cycle × 100 / time_efficiency`. Odoo plans each work order forward into the first free slot of the work center's `resource.calendar`. It avoids slots already taken by other work orders, which are stored as `resource.calendar.leaves`, and it can try alternative work centers. There is no priority or slack ordering: the first MO planned gets the slot. OEE in Community is only productive time ÷ (productive + blocked) over the last month. Large orders are split with the `mrp.production.split` wizard (`_split_productions`), or automatically at creation through a procurement `batch_size`.

### Cited Findings
- Work center fields (`mrp_workcenter.py`):
  - `time_efficiency` (related to `resource_id.time_efficiency`, default 100).
  - `default_capacity`.
  - `costs_hour` ("Hourly processing cost").
  - `time_start` (Setup Time) and `time_stop` (Cleanup Time).
  - `oee`, computed, "based on the last month".
  - `oee_target`, default 90.
  - `performance`, `workcenter_load`.
  - `resource_calendar_id`, the working hours.
  - Per-product capacity lines (`capacity_ids`), each with its own `capacity`, `time_start` and `time_stop`.
  - Source: lines 30–84, 620–625. — [mrp_workcenter.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workcenter.py)
- Docs: Time Efficiency is "a multiplier for how using this work center affects the normal speed of execution of a work order". Example: old equipment that doubles the time gets 50%. Capacity is the number of products processed at once. Working hours default to "Standard 40 hours/week". Docs give no formula, so the source is authoritative. — [Odoo 18 docs: Work centers](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/manufacturing/advanced_configuration/using_work_centers.html)
- `_get_capacity(product)` returns the product-specific capacity, else `default_capacity`. `_get_expected_duration(product)` returns `time_start + time_stop`, from the product-specific capacity line if one exists. — [mrp_workcenter.py 18.0 ~lines 423–432](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workcenter.py)
- Operation duration, `mrp.routing.workcenter._get_duration_expected(product, quantity)`: `cycle_number = ceil(quantity / capacity)`, and the result is `_get_expected_duration(product) + cycle_number × time_cycle × 100 / time_efficiency`. The work-order version `mrp.workorder._get_duration_expected` has the same formula and rescales it for alternative work centers. — [mrp_routing.py 18.0 line 181](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_routing.py), [mrp_workorder.py 18.0 line 791](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workorder.py)
- Learned cycle time: an operation's `time_mode` can be manual or computed. With computed mode, `_compute_time_cycle` takes the last `time_mode_batch` (default 10) done work orders. It sums their `duration` and divides by the sum of `ceil(qty_produced / capacity)`. This is the "median of last 10 tasks" idea in audit S4, done as a mean per cycle. — [mrp_routing.py 18.0 lines 34–90](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_routing.py)
- OEE: `_compute_oee` reads `mrp.workcenter.productivity` from the last month, grouped by `loss_type`. `oee = productive_time × 100 / (productive_time + blocked_time)`. All non-productive loss types count as blocked: `availability`, `performance` and `quality` exist in `mrp/data/mrp_data.xml`. It is not the textbook Availability × Performance × Quality product. — [mrp_workcenter.py 18.0 line 237](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workcenter.py), [mrp_data.xml 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/data/mrp_data.xml)
- Planning, `mrp.production.button_plan()`: confirms draft MOs, then `_plan_workorders()` for each MO.
  - `_plan_workorders` links work orders and moves, then plans the final work orders (`not needed_by_workorder_ids`). Each recursively plans its predecessors first (`blocked_by_workorder_ids`).
  - MO `date_start` / `date_finished` are set from the min and max of the work-order leave dates.
  - Source: [mrp_production.py 18.0 lines 1618–1660](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_production.py)
- `mrp.workorder._plan_workorder(replan)`:
  - Starts at `max(production.date_start, now)`, after the predecessors.
  - Plans only `pending`, `waiting` or `ready` work orders.
  - Loops over `workcenter | alternative_workcenter_ids`, computes the duration for each, and calls `workcenter._get_first_available_slot(date_start, duration)`.
  - Picks the work center with the earliest finish.
  - Books the slot by creating a `resource.calendar.leaves` record (`time_type='other'`) on that work center's calendar.
  - Raises "Impossible to plan the workorder" if no slot is found.
  - Source: lines 545–600. — [mrp_workorder.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workorder.py)
- `_get_first_available_slot(start, duration, forward=True, ...)`:
  - Walks 14-day windows, up to `mrp.workcenter_max_planning_iterations` (default 50, about 700 days).
  - Intersects the calendar work intervals (`_work_intervals_batch`, which subtracts public-holiday leaves) with existing work-order leaves (`_leave_intervals_batch`, `time_type='other'`).
  - Restarts after any conflict. The work order must fit in contiguous working minutes and can span multiple working intervals.
  - Supports backward scheduling (`forward=False`).
  - Returns `(False, 'No available slot 700 days after the planned start')` on failure.
  - Source: [mrp_workcenter.py 18.0 line 336](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workcenter.py)
- 17.0 vs 18.0: `_plan_workorder` is identical apart from whitespace (diffed). 18.0 `_get_first_available_slot` gained `forward`, `leaves_to_ignore` and `extra_leaves_slots` parameters (signature at 17.0 line 250 vs 18.0 line 336). — [17.0 mrp_workcenter.py](https://github.com/odoo/odoo/blob/17.0/addons/mrp/models/mrp_workcenter.py), [18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workcenter.py)
- Split:
  - The `mrp.production.split` wizard has `counter` (default 2). It proposes `product_qty / counter` per line, and `valid_details` requires the line quantities to sum to `product_qty`.
  - `action_split()` calls `production._split_productions({mo: [q1, q2, ...]})`.
  - `_split_productions` sets the original MO's quantity to the first amount. It creates backorder MOs that copy the original MO and reuse its procurement group, with `backorder_sequence` naming. It splits the raw and finished moves proportionally. It raises "Unable to split with more than the quantity to produce" unless the context sets `allow_more`.
  - Sources: [mrp_production_split.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/wizard/mrp_production_split.py), [mrp_production.py 18.0 `_split_productions` line 1883](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_production.py)
- Docs, split naming: WH/MO/00012 becomes WH/MO/00012-001, -002, -003. Merge is allowed only for the same product and BoM. — [Odoo 18 docs: Split and merge](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/manufacturing/workflows/split_merge.html)
- Automatic split at creation: `stock.rule._run_manufacture` reads `procurement.values['batch_size']` and creates several MOs of at most `batch_size` each. Unless the procurement comes from MPS, it first looks for an existing draft or confirmed MO to merge into (`_make_mo_get_domain`, using `change.production.qty`). — [mrp/models/stock_rule.py 18.0 lines 45–84](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_rule.py)

### Inferences
- Indopack mapping:
  - Work center "Mesin sablon" with the 7-hour/day calendar plus national holidays as calendar leaves.
  - `capacity = 1,000` pcs per cycle, `time_cycle = 60 min`, `time_start` = screen setup minutes, `time_efficiency` = measured %.
  - Duration of 30,000 pcs: setup + 30 × 60 × 100/eff minutes, about 4.3 working days at 7 h/day and 100% efficiency.
  - The audit's own model (±1,000 pcs/h × 7 h minus screen setup) is the same formula. Adding a `ceil(qty/capacity)` cycle and an efficiency % is the whole delta.
- Indopack's current ordering (in progress, then manual Urgent, then least slack to deadline) is already better than Odoo standard. Odoo forward-fills slots in the order MOs are planned and only replans on demand. Keep the Indopack ordering. Copy only the "book the slot" idea and the per-machine calendar.
- Copy: the learned cycle time (`time_mode` computed from the last N done work orders, with a switch back to manual). This is audit S4 / item 19.
- Copy: split into lots with the sum-must-equal-total validation and -001/-002 naming. This is audit S6 / item 16. A lighter alternative is Odoo's `batch_size` auto-split, for example 10,000 pcs per lot.
- Skip: alternative work centers (unless there is a second machine), operation dependencies, the 700-day iterative slot search, and Odoo's simplified OEE. A simple "real vs expected duration %" (Odoo's `performance`) is enough.

### Gaps
- The Gantt planning UI and drag-and-drop rescheduling are Enterprise (`mrp_workorder` / `planning` are not in odoo/odoo). This was not verified on an Enterprise source tree.
- The `_get_ready_to_produce_state` and `production_capacity` behaviour inside the planner (does planning wait for components?) was not traced. As read, the planner does not check component availability.

## Q4. MTO vs MTS routes (stock.rule, route_ids, procurement): how a sales order triggers an MO

### Takeaway
Sale order confirmation calls `sale.order.line._action_launch_stock_rule`. It builds procurements in the order's procurement group and calls `procurement.group.run`, which picks a `stock.rule` from the product/warehouse routes. With "Replenish on Order (MTO)" plus "Manufacture" routes, the delivery move is `make_to_order`. That move triggers the manufacture rule, and `_run_manufacture` creates an MO. The MO dates come from the delivery date minus `produce_delay`, and the MO deadline equals the delivery date. Lead-time stacking (manufacturing lead time, company manufacturing security lead time, days to prepare the MO) is in `_get_lead_days`.

### Cited Findings
- `stock.rule.procure_method` has three values:
  - `make_to_stock` ("Take From Stock").
  - `make_to_order` ("Trigger Another Rule").
  - `mts_else_mto` ("Take From Stock, if unavailable, Trigger Another Rule"). In `_run_pull` this is resolved at run time to MTS when stock covers the quantity.
  - Source: [stock/models/stock_rule.py 18.0 lines 71–74, 286–303](https://github.com/odoo/odoo/blob/18.0/addons/stock/models/stock_rule.py)
- The global MTO route is created by `stock.warehouse` as `mto_pull_id`, named "Replenish on Order (MTO)" (`stock.route_warehouse0_mto`). — [stock/models/stock_warehouse.py 18.0 lines 74, 454–463](https://github.com/odoo/odoo/blob/18.0/addons/stock/models/stock_warehouse.py)
- mrp adds `action = 'manufacture'` to stock.rule (`selection_add`). The warehouse gets `manufacture_pull_id` and `manufacture_steps` (`mrp_one_step` default, up to `pbm_sam` "Pick components, manufacture, then store products (3 steps)"). — [mrp/models/stock_rule.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_rule.py), [mrp/models/stock_warehouse.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_warehouse.py)
- Sales side: `sale_stock` `SaleOrderLine._action_launch_stock_rule` gets or creates `order.procurement_group_id` (`_get_procurement_group`, `_prepare_procurement_group_vals`). It then builds values with `_prepare_procurement_values` and runs the procurements. — [sale_stock/models/sale_order_line.py 18.0 lines 282–415](https://github.com/odoo/odoo/blob/18.0/addons/sale_stock/models/sale_order_line.py)
- `_run_manufacture`:
  - Skips quantities ≤ 0.
  - Finds the BoM with `_get_matching_bom`.
  - Tries to merge into an existing open MO (`_make_mo_get_domain`).
  - Otherwise creates MOs, as superuser because the salesperson may lack MRP rights.
  - Auto-confirms them when `_should_auto_confirm_procurement_mo`.
  - Source: [mrp/models/stock_rule.py 18.0 lines 39–84](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_rule.py)
- Dates: `_get_date_planned` returns `values['date_planned'] - bom.produce_delay` days, minus one more hour if the delay is 0. `_prepare_mo_vals` sets `date_start = date_planned` and `date_deadline = values['date_deadline'] or date_planned + produce_delay`. — [mrp/models/stock_rule.py 18.0 lines 155–197](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_rule.py)
- `_get_lead_days` adds the delays below, and returns a human-readable `delay_description` list (for example "Manufacture Security Lead Time + N day(s)"):
  - `bom.produce_delay` (manufacturing lead time).
  - +365 days if no BoM is found.
  - Pre-production pick rules when `manufacture_steps != mrp_one_step`.
  - `company.manufacturing_lead`, the security lead time, for normal BoMs.
  - `bom.days_to_prepare_mo`.
  - Source: [mrp/models/stock_rule.py 18.0 lines 199–241](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_rule.py); same keys in [17.0](https://github.com/odoo/odoo/blob/17.0/addons/mrp/models/stock_rule.py)

### Inferences
- Indopack is pure make-to-order for printed cups: each invoice or order gets its own production task, and the logo makes stock meaningless. Blank cups and lids are make-to-stock with reorder suggestions. So Indopack needs only the essence of MTO: confirming an order creates one production task linked to the order and the procurement group.
- Copy: the date chain. Production deadline = customer need date − delivery days (security lead) − 0. Planned start = deadline − production duration. This is exactly audit S1 / P0 item 4 and S5 / item 10 ("pesan paling lambat", latest order date = first task start − supplier lead time).
- Copy: the `delay_description` idea, showing why a date was chosen ("−1 hari kirim, −0,5 hari setup").
- Copy: the existing-MO merge (`_make_mo_get_domain`) only for the "same logo" case (audit J6).
- Skip: the generic route/rule engine, multi-step warehouse routes, `mts_else_mto`, and procurement groups as a separate model. A direct `orderId` on the task is enough.

### Gaps
- `_should_auto_confirm_procurement_mo` was not read line by line.
- The `sale_stock` `customer_lead` / `commitment_date` usage in `_prepare_procurement_values` was not read line by line. The audit (section 10d) quotes it from memory only.

## Q5. Manufacturing cost accounting: WIP, labor/overhead via workcenter cost per hour, finished goods value

### Takeaway
Odoo Community has no true WIP balance. Components are credited from stock to a "Production" account (category `property_stock_account_production_cost_id`, else stock output) when the MO is closed, not during work. The finished good is debited at `_cal_price` cost: components + work-center hours × `costs_hour` + `extra_cost`. In 18.0, `_post_labour` then posts a separate entry. It debits the production account and credits the work-center `expense_account_id` (else the product expense account) for the labour amount, which clears the production account. In 17.0 there is no `_post_labour`, so the labour amount stays on the production account. Analytic lines per work center are created live from work-order durations.

### Cited Findings
- `mrp.workorder._cal_cost(date=False)` = Σ `_get_actual_duration(date)` × `workcenter.costs_hour`. `_get_actual_duration` merges overlapping `time_ids` intervals, so two operators timing the same work order are not double-counted. (`_get_actual_duration` uses `sum_intervals(Intervals(...))`; the code docstring says hours.) — [mrp_workorder.py 18.0 lines 600–620](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_workorder.py)
- Finished value: `_cal_price` sets `total_cost = -Σ consumed SVL value + Σ wo._cal_cost() + extra_cost × qty`. `finished_move.price_unit = total_cost × (1 − by-product share) / qty` for FIFO/AVCO products. `extra_cost` ("Extra Unit Cost") is copied to backorders (`_get_backorder_mo_vals`). — [mrp_account/models/mrp_production.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/mrp_production.py)
- `_post_labour` (18.0 only), called from `button_mark_done` for MOs that are done with no `reservation_state`:
  - Applies only when `product.valuation == 'real_time'`. Skips MOs whose time lines are already linked to a move line.
  - Groups `wo._cal_cost()` by `workcenter_id.expense_account_id or product expense`. Adds the negative total on the finished move's src account, which is the production account.
  - Creates an `account.move` in the stock journal with `balance = -amt` per line. Labour is credited to expense and debited to the production account.
  - Writes `account_move_line_id` on `mrp.workcenter.productivity` time lines.
  - Source: [mrp_account/models/mrp_production.py 18.0 `_post_labour`](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/mrp_production.py); not present in [17.0](https://github.com/odoo/odoo/blob/17.0/addons/mrp_account/models/mrp_production.py) (grep found no `_post_labour`)
- The work-center `expense_account_id` field help says "The expense is accounted for when the manufacturing order is marked as done". `mrp.workcenter` also inherits `analytic.mixin` (`analytic_distribution`). — [mrp_account/models/mrp_workcenter.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/mrp_workcenter.py)
- Analytic: `mrp.workorder._create_or_update_analytic_entry` runs on every duration change. It sets `value = -(duration/60) × costs_hour` and distributes it with the work center's `analytic_distribution` (category `manufacturing_order`). — [mrp_account/models/mrp_workorder.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/mrp_workorder.py)
- Account routing: in `mrp_account` `stock.move`, `_ignore_automatic_valuation` returns True for raw-material moves (`raw_material_production_id`). `_should_force_price_unit` is True for `mrp_operation` finished moves. `_get_src_account` / `_get_dest_account` route production moves to location valuation accounts, then the category production account, then stock input/output. — [mrp_account/models/stock_move.py 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp_account/models/stock_move.py)
- Docs: the MO cost uses the work center's per-employee hourly cost. The real cost uses each employee's own hourly cost. The product Cost field averages across completed MOs. Example: a $65 estimate and $70 real cost give $67.50. — [Odoo 18 docs: Manufacturing order costs](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/manufacturing/basic_setup/mo_costs.html). The docs example matches AVCO averaging of `price_unit` from `_cal_price`. That is consistent with source, but the docs do not name the cost method.

### Inferences
- Indopack journal equivalent at "production task done", if owner wants it (perpetual style):
  - Dr Persediaan Cup Sablon (or directly HPP for MTO goods shipped the same week). Cr Persediaan Cup Polos (blank cups), Cr Persediaan Tinta (ink, or monthly estimate).
  - Optionally Cr "Biaya Tenaga Kerja Diserap" (absorbed labour) for hours × rate.
  - This replicates 18.0 `_cal_price` + `_post_labour` without a separate WIP account.
- Because Indopack goods are MTO and ship within days, a simpler and still correct option is to post component cost straight to HPP at delivery or invoice. The audit already recommends skipping work-center cost MRP (section 11, "sengaja tidak disarankan"). The source supports that this is optional machinery. Labour then stays a period expense (6xxx), not capitalized.
- Copy: the formula for the per-order HPP report (H5 bridge): real consumed components (including reject) + optional hours × rate + extra cost, ÷ good quantity.
- Skip: analytic lines per work center, the production valuation account, and real-time vs periodic valuation switches.

### Gaps
- The exact debit/credit of the 17.0 MO entries for labour (where the work-center cost credit lands) was inferred from the account routing code, not observed in a posted entry.
- Employee hourly cost (docs "real cost uses employee Hourly Cost") lives in HR-related mrp code. It was not located in the downloaded Community files.

## Q6. Quality: quality points, checks, alerts (Enterprise) vs what Community offers

### Takeaway
The Quality app (`quality`, `quality_control`, `quality_mrp`) and the shop-floor tablet module (`mrp_workorder`) are not in the Community repository. Quality control points, checks and alerts are Enterprise. Community MRP gives only:
- Scrap with reason tags (linked to an MO or work order).
- The BoM consumption-difference warning.
- Work-center productivity loss types, including a `quality` loss category used in the simplified OEE.
- Lot traceability.

### Cited Findings
- `https://raw.githubusercontent.com/odoo/odoo/18.0/addons/{quality,quality_control,quality_mrp,mrp_workorder,mrp_plm}/__manifest__.py` returned HTTP 404 for all five (checked 2026-11-11). These modules are not in Community odoo/odoo. — [odoo/odoo 18.0 addons](https://github.com/odoo/odoo/tree/18.0/addons)
- Third-party blogs agree that the Quality Check feature is Enterprise-only for inventory operations. One Cybrosys article claims both editions have basic quality checks in manufacturing. That claim contradicts the repository check above unless it means scrap and loss types. — [Cybrosys: Odoo 18 Community vs Enterprise in Inventory](https://www.cybrosys.com/blog/differences-between-odoo-18-community-enterprise-in-inventory); contradicted by [Cybrosys: ... in manufacturing](https://www.images.cybrosys.com/blog/what-are-the-differences-between-odoo-18-community-and-enterprise-in-manufacturing)
- Quality Control Points (Enterprise Quality app, menu Quality ‣ Quality Control ‣ Control Points):
  - Trigger on operation types (Manufacturing, Receipts, Delivery). Products and categories are optional, and a specific work-order operation can be targeted.
  - Control Per: Operation, Product, or Quantity (a percentage, using Partial Transfer Test).
  - Control Frequency: All, Randomly (a percentage), or Periodically (every N days/weeks/months).
  - Check types: Instructions, Take a Picture, Register Production, Pass-Fail, Measure (norm ± tolerance), Worksheet/Spreadsheet.
  - A "Message If Failure" tells the operator what to do, for example create a quality alert. A team and a responsible person own the point.
  - Source: [Odoo 18 docs: Quality control points](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/quality/quality_management/quality_control_points.html); overview [Odoo 18 docs: Quality](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/quality.html)
- Community equivalents:
  - `stock.scrap` with `scrap_reason_tag_ids`, `production_id` and `workorder_id`. — [stock/models/stock_scrap.py](https://github.com/odoo/odoo/blob/18.0/addons/stock/models/stock_scrap.py), [mrp/models/stock_scrap.py](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/stock_scrap.py)
  - Productivity loss types `availability`, `performance`, `quality` and `productive` (`mrp.workcenter.productivity.loss.type`). — [mrp/data/mrp_data.xml 18.0](https://github.com/odoo/odoo/blob/18.0/addons/mrp/data/mrp_data.xml)
  - BoM `consumption` warning or strict mode. — [mrp_bom.py](https://github.com/odoo/odoo/blob/18.0/addons/mrp/models/mrp_bom.py)

### Inferences
- Indopack already records reject QC per supplier (audit J2 uses reject % in supplier comparison). The useful subset of Odoo Quality for a 3-person shop:
  - (1) One "control point" per stage. Receiving blank cups: sample N pcs, pass/fail, reject count with photo. After printing: reject count, reason tag, photo.
  - (2) Frequency "all" or "random %".
  - (3) On fail, create a "quality alert": a follow-up task with an owner, for example a supplier claim or reprint.
- Copy: reason tags on reject/scrap, a photo, pass/fail, a measure with tolerance (optional), and the receipt-check link to supplier reject %.
- Skip: worksheets/spreadsheets, quality teams, periodic frequency, partial-transfer percentage tests, and SPC charts.
- Odoo's OEE puts quality loss in "blocked time", not in a reject-quantity ratio. For Indopack, reject % = reject qty ÷ (good + reject) per task is the more meaningful KPI, and it feeds the HPP (Q2 option A).

### Gaps
- Enterprise source (`quality_control`, `quality_mrp`, `mrp_workorder`) is in the private odoo/enterprise repository. Function-level behaviour of quality checks (for example blocking MO completion until checks pass) could not be read and is reported from docs only.
- The Quality alerts docs page was not fetched. Alert fields (stage, root cause, corrective/preventive action) are not verified here.
