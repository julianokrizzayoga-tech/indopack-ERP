# Odoo 17/18 Sales + Accounting: exact behavior vs a small custom ERP (Indopack)

Scope: Odoo 18.0 source on github.com/odoo/odoo (raw files read 2026-11-11) plus odoo.com 18.0 docs. 17.0 behavior is assumed the same where not stated; 18.0 changes are flagged. Context: `docs/AUDIT_INTEGRASI_ODOO_2026-11.md` sections 2, 3, 11-14 (Indopack items H1-H7, L1, C1, C2, A1-A6, G1).

## Pricelists, customer special prices, discounts, and sale_margin

### Takeaway
Odoo prices a line from one pricelist per customer. Rules are ordered by specificity (variant, then template, then category, then global), then by highest min_quantity, and the first rule that fits wins. Line discount is a percent field; an order-level discount is a negative line per tax group, never a header field. Margin = `price_subtotal` (after discount, before tax) minus cost × qty. Cost = `standard_price`, or the real stock-move cost when `sale_stock_margin` is installed and the cost method is FIFO/AVCO.

### Cited Findings
- Rule order: `_order = "applied_on, min_quantity desc, categ_id desc, id desc"`. `applied_on` values are `0_product_variant`, `1_product`, `2_product_category`, `3_global`, so the most specific rule sorts first — [product_pricelist_item.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/product/models/product_pricelist_item.py)
- `_compute_price_rule` fetches rules with `_get_applicable_rules` (domain: same pricelist, category `parent_of` the product's category or empty, template/variant or empty, `date_start <= date <= date_end` or empty). It then loops and keeps the **first** rule where `_is_applicable_for(product, qty_in_product_uom)` is true (qty ≥ `min_quantity`, category/product match). `_get_product_price` returns `[product.id][0]` of that result — [product_pricelist.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/product/models/product_pricelist.py)
- Archived pricelists still resolve rules (`active_test=False`). A code comment says this avoids a silent fallback to the sales price — [product_pricelist.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/product/models/product_pricelist.py)
- `compute_price` options: `fixed` (default), `percentage`, `formula`. Formula: `price = base_price - base_price*(price_discount/100)`, then `price_round`, then `+ price_surcharge`, then clamp to `base + price_min_margin` / `base + price_max_margin`. `base` can be `list_price`, `standard_price` (cost, uses `price_markup`) or another `pricelist` (chained) — [product_pricelist_item.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/product/models/product_pricelist_item.py)
- Partner pricelist: `_get_partner_pricelist_multi` uses the partner's specific `property_product_pricelist` if it is active. Otherwise it falls back to a country-group pricelist, then the company default — [product_pricelist.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/product/models/product_pricelist.py)
- Discount shown as a separate line % only if `_show_discount()`: the group `sale.group_discount_per_so_line` is on and the rule is `percentage`. Then `discount = (base_price - pricelist_price) / base_price * 100`. Otherwise the reduced price goes straight into `price_unit` — [product_pricelist_item.py](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/product/models/product_pricelist_item.py); [sale_order_line.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/models/sale_order_line.py)
- Line price: `_get_discounted_price = price_unit * (1 - discount/100)`. `price_subtotal` comes from the tax engine (`raw_total_excluded_currency`), so it is net of discount and excluding tax. `price_tax = price_total - price_subtotal` — [sale_order_line.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/models/sale_order_line.py)
- Order-level discount wizard `sale.order.discount` (`action_open_discount_wizard` on `sale.order`) — [sale_order.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/models/sale_order.py); [sale_order_discount.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/wizard/sale_order_discount.py):
  - `sol_discount`: writes the same `discount` % on every line.
  - `so_discount` (global %): `_create_discount_lines()` groups lines by tax set and creates one negative line per tax group (`price_unit = -amount`), with taxes copied from the group.
  - `amount` (fixed): converts the amount to % = `discount_amount / so_amount`, then makes lines the same way.
  - The product is `company.sale_discount_product_id`. It is auto-created as the service "Discount", policy "order", no taxes.
- Margin (`sale_margin`): `_compute_purchase_price` = `product.uom_id._compute_price(standard_price, line.product_uom)`, converted to the SO currency. The field is stored and editable. `_compute_margin`: `margin = price_subtotal - purchase_price * product_uom_qty`; `margin_percent = margin / price_subtotal` — [sale_margin/models/sale_order_line.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale_margin/models/sale_order_line.py)
- `sale_stock_margin` overrides `_compute_purchase_price`. For non-`standard` cost methods it uses `product._compute_average_price(0, qty, line.move_ids)`, the valued cost of the actual delivery moves. It recomputes on `move_ids.stock_valuation_layer_ids` changes. Standard-cost products keep `standard_price` — [sale_stock_margin/models/sale_order_line.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale_stock_margin/models/sale_order_line.py)

### Inferences
- A line discount reduces margin automatically, because margin uses `price_subtotal`. A global discount line has no cost (a service with standard_price 0), so its negative subtotal lowers order margin. Indopack L1 (dashboard gross profit ignores invoice discount) breaks exactly this rule. Copy: margin = net-of-discount DPP − cost.
- Odoo keeps one price engine. Indopack M2 (customer price stored in two places, no qty tiers) maps to one `hargaKhusus` table keyed (customer, product, min_qty, date range), with "most specific + highest min_qty wins". Skip formula/rounding/chained pricelists and country groups.
- With `sale_stock_margin` + FIFO, final margin is the real delivered FIFO cost, not the quoted cost. That is the same idea as Indopack's `hppFifoPerPcs` per surat jalan (SJ). H2 (stale master purchase price) is the "standard_price" failure mode. Odoo shows the estimated margin before delivery and the real margin after.
- Store the discount the way Odoo does: % per line, plus a global discount as a computed allocation. Indopack I4 (partial SJ uses only `diskonPersen`, not `diskonNominal`) is avoided if a nominal discount is converted to % once, as `sale.order.discount` `amount` does.

### Gaps
- `_is_applicable_for` details for multi-variant templates were not read in full. 17.0 file not diffed against 18.0 (18 added `price_markup` for cost-based rules; not verified for 17).

## Down payments (DP) and invoice policy

### Takeaway
A DP is an ordinary customer invoice (wizard `sale.advance.payment.inv`). It creates a zero-qty SO line `is_downpayment=True` under a "Down Payments" section, split by tax group so PPN is charged on the DP. The final invoice deducts it as a negative line (qty −1) only when `final`/"deduct down payments" is on. Invoice policy `order` bills `product_uom_qty - qty_invoiced`; `delivery` bills `qty_delivered - qty_invoiced`.

### Cited Findings
- Wizard modes `advance_payment_method`: `delivered` (regular), `percentage` (`amount`), `fixed` (`fixed_amount`). `deduct_down_payments` defaults to True. The regular branch calls `sale_orders._create_invoices(final=self.deduct_down_payments, grouped=not self.consolidated_billing)` — [sale_make_invoice_advance.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/wizard/sale_make_invoice_advance.py)
- `_prepare_down_payment_section_values`: `display_type='line_section'`, `is_downpayment=True`. `_prepare_down_payment_lines_values` groups order lines by (taxes, account), with account = `downpayment` account or else `income`. The ratio is `amount/100` or `fixed_amount / amount_total_without_fixed_taxes`. `price_unit` = rounded group subtotal × ratio. The base values are `product_uom_qty 0`, `discount 0`, `is_downpayment True`. A fixed DP corrects any rounding `delta_amount` so the invoice total equals `fixed_amount` exactly — [sale_make_invoice_advance.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/wizard/sale_make_invoice_advance.py)
- Docs: a down payment account can be set on the product category and then takes priority. The DP appears under a "Down Payments" section. A later Regular invoice lists the DP and the remaining amount — [Odoo 18 docs: Down payments](https://www.odoo.com/documentation/18.0/applications/sales/sales/invoicing/down_payment.html)
- `_get_invoiceable_lines(final)` includes negative `qty_to_invoice` only if `final`. DP lines are moved to the end under a DP section. If `final` and the invoice total is < 0, `action_switch_move_type()` turns it into a credit note — [sale_order.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/models/sale_order.py)
- `_compute_qty_to_invoice`: policy `order` → `product_uom_qty - qty_invoiced`; otherwise → `qty_delivered - qty_invoiced`. `_prepare_invoice_line` reuses the account of earlier DP invoice lines for the deduction line — [sale_order_line.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/models/sale_order_line.py)
- Docs: with policy "delivered", the DP cannot be deducted before enough is delivered, because negative invoice totals are not allowed; the product must be delivered first — [Odoo 18 docs: Down payments](https://www.odoo.com/documentation/18.0/applications/sales/sales/invoicing/down_payment.html)

### Inferences
- Deduction mechanics (derived from the two formulas above): the DP SO line has `product_uom_qty=0` and `qty_invoiced=1` after the DP invoice, so `qty_to_invoice = -1`. The final invoice therefore carries −1 × DP price with the same taxes. PPN on the DP is reversed in the same tax group on the final invoice.
- Accounting: by default the DP is revenue, or a "downpayment" account if one is set on the category. Odoo does not book it as a customer-deposit liability unless configured. For Indopack, where DP is received before production (konfirmasi creates "kas DP"), the safer copy is Dr Kas / Cr Uang Muka Penjualan (liability), then at SJ/final invoice Dr Uang Muka / Cr Piutang. Under Indonesian PPN, a DP invoice is itself a tax point (inference about Indonesian tax; verify with a tax consultant).
- Indopack recognises revenue at SJ (delivery). That equals Odoo invoice policy `delivery` with one invoice per SJ. Copy "deduct DP pro-rata or at final SJ" as an explicit owner rule. Odoo deducts the whole DP on the first invoice where `final` is ticked, not pro-rata.

### Gaps
- Not read: where `_prepare_down_payment_section_line` sets the DP section on the invoice. Also not read: 17.0 differences (17.0 used a DP product `sale_down_payment_product_id`; 18.0 code shown uses per-tax-group lines without a DP product). This is from memory, not verified for 17.0.

## Partial deliveries (surat jalan), backorders, and COGS posting

### Takeaway
`qty_delivered` on the SO line = done outgoing moves − done return moves. Changing the ordered qty after confirmation launches a procurement for the difference only. Qty below delivered is blocked ("create a return"). In anglo-saxon mode, COGS is not posted at delivery: delivery posts Stock → Stock Output (interim), and the customer invoice adds a `cogs` line pair that clears the interim account into COGS expense when the invoice posts (sign analysis under Inferences).

### Cited Findings
- `_compute_qty_delivered_method = 'stock_move'` for goods. `_compute_qty_delivered` sums done outgoing moves minus done incoming refund moves, with UoM conversion. `_get_outgoing_incoming_moves` ignores cancelled/scrapped moves — [sale_stock/models/sale_order_line.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale_stock/models/sale_order_line.py)
- `write` on `product_uom_qty` triggers `_action_launch_stock_rule(previous_product_uom_qty=...)`, which creates a procurement for `product_uom_qty - qty_already_procured`. `_update_line_quantity` raises UserError if the new qty is below delivered, telling the user to create a return — [sale_stock/models/sale_order_line.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale_stock/models/sale_order_line.py)
- Anglo-saxon: `account.move._post` calls `_stock_account_prepare_anglo_saxon_out_lines_vals()` for sale documents when `company.anglo_saxon_accounting` is on. For each line passing `_eligible_for_cogs()` (storable, `valuation == 'real_time'`), it creates two `display_type='cogs'` lines: one on `accounts['stock_output']` (interim) with `+price_unit` and one on `accounts['expense']` with `-price_unit`, linked via `cogs_origin_id` — [stock_account/models/account_move.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/stock_account/models/account_move.py)
- Cost per unit = `_stock_account_get_anglo_saxon_price_unit()`. A reversal reuses the original cogs price. After posting, `_stock_account_anglo_saxon_reconcile_valuation()` reconciles the interim account against the delivery valuation entry. `button_draft`/`button_cancel` delete the cogs lines, and they are regenerated on re-post — [stock_account/models/account_move.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/stock_account/models/account_move.py)
- Without anglo-saxon, no cogs lines are made on the invoice (the method `continue`s) — [same file](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/stock_account/models/account_move.py)

### Inferences
- Sign check (from the code, invoice-line convention, where positive `price_unit` on an out_invoice line is a credit): the interim line +price is Cr Stock Output, and the expense line −price is Dr COGS. The net result over delivery + invoice is Dr COGS / Cr Stock. The interim account is cleared by the reconcile step. Indopack books revenue and HPP together per SJ, which matches the end state with no interim account. That is simpler and fine because Indopack invoices per SJ.
- Copy: block a qty decrease below the delivered qty, and handle returns as their own documents. Customer returns should reduce `qty_delivered`, as Odoo does with refund moves. Skip: procurement/route engine.

### Gaps
- Backorder wizard (`stock.backorder.confirmation`) not read; behavior (create backorder vs no backorder) is from general knowledge only.

## Credit limit and warnings

### Takeaway
In 17/18 Community the credit limit is a **warning only**. It needs the company setting `account_use_credit_limit` and a `credit_limit` on the partner. Exposure = posted receivable + confirmed-but-uninvoiced SO amount + the current document. Nothing blocks confirmation.

### Cited Findings
- `res.company.account_use_credit_limit` ("Sales Credit Limit", "Enable the use of credit limit on partners.") — [account/models/company.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/company.py)
- `sale.order.partner_credit_warning` is a computed Text field, shown only for `state in ('draft','sent')` with the company flag on. It calls `account.move._build_credit_warning_message(current_amount=amount_total/currency_rate)`. `_confirmation_error_message()` does not check credit — [sale_order.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/models/sale_order.py)
- `_build_credit_warning_message`: `total_credit = partner.credit + (partner.credit_to_invoice - exclude_amount) + current_amount`. There is no message if there is no limit or the total ≤ limit. Text: "%(partner_name)s has reached its credit limit of: %(credit_limit)s". On invoices it is computed only for draft customer invoices — [account_move.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_move.py)

### Inferences
- Indopack M1 (credit limit stored, never checked) maps to the same warning at invoice confirmation. Exposure = open receivable (after credits/returns, see C1) + approved-not-yet-shipped invoices + this one. Blocking or owner approval is an owner decision. Odoo itself does not block.

### Gaps
- 17.0 credit-limit code not diffed. `credit_to_invoice` compute (in `sale`'s res_partner) not read.

## Payment terms, due dates, residual (incl. credit notes), aged receivable

### Takeaway
A payment term makes one receivable line (`display_type='payment_term'`) per installment, each with its own due date. `amount_residual` on the invoice = sum of the residuals of those lines after reconciliation. A credit note reconciled with the invoice reduces the residual exactly like a payment, and `payment_state` becomes `reversed` if only refunds settled it. Aged receivable buckets the open receivable lines by `date_maturity`. That report lives in Enterprise `account_reports`.

### Cited Findings
- Payment terms 18: due-term lines with value as % or fixed, "After" days, "Days end of the month on", optional early discount. "Defining terms automatically calculates the payments' due date(s)". Each due date gets its own receivable journal item (example: 30%/70% → two receivable lines) — [Odoo 18 docs: Payment terms](https://www.odoo.com/documentation/18.0/applications/finance/accounting/customer_invoices/payment_terms.html)
- `_compute_amount`: `elif line.display_type == 'payment_term': total_residual += line.amount_residual`, then `move.amount_residual = -sign * total_residual_currency`. `_compute_payment_state` values: `not_paid`, `in_payment`, `paid`, `partial`, `reversed` (only refund/reversal counterparts), plus `blocked`/`invoicing_legacy` — [account_move.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_move.py)
- The aged receivable report and Follow-up report are in Enterprise. `account_followup` is not in the Community repo (raw manifest 404 at [odoo/odoo 18.0 addons/account_followup](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account_followup/__manifest__.py)). Vendor blogs say financial reports and assets are Enterprise-only — [deploymonkey](https://deploymonkey.com/blog/odoo-community-vs-enterprise), [technaureus](https://technaureus.com/blog-detail/comparison-between-odoo-community-accounting-and-e). These are vendor claims, cross-checked only against the 404.

### Inferences
- Indopack C1 (dunning queue: remaining = total − payments; credit limit uses `remainingAmount`; two formulas) is the exact thing Odoo avoids. There, residual is one number derived from reconciliation of payments **and** credit notes. Copy: one `sisaPiutang(invoice)` = total − payments − applied credits/returns, used by the dunning queue, credit limit, aged report and the "Piutang Usaha vs sum of open invoices" check (A4/I1).
- Indopack C2 (no dueDate means tempo 0): Odoo always computes `date_maturity` from the payment term. If none is set, the due date equals the invoice date. Copy: default term per customer (e.g. 30 days) stored on the customer, with due date = invoice/SJ date + term.
- Aged receivable for a small ERP: buckets Not due / 1-30 / 31-60 / 61-90 / >90 on remaining per due date. Cheap to build from the single residual function.

### Gaps
- Early-payment discount tax options not read in detail. Aged-report source not readable (Enterprise, closed).

## Follow-up levels (account_followup) and reminders

### Takeaway
Follow-up is Enterprise. Levels are defined by days relative to the due date (negative = before due). Each level has actions (email, letter, SMS, scheduled activity for a responsible user), an "Automatic" flag, and attach-invoices. Each customer has Reminders auto/manual, next reminder date and responsible user.

### Cited Findings
- Level fields: Days ("Set a negative number of days to send a reminder before the invoice due date"), Send Email / Letter / SMS, templates, Automatic, attach overdue invoices, activity with responsible/type/summary. Per customer: Reminders (Automatic/Manual), Next reminder date, Responsible. The docs advise reconciling bank transactions first so paid invoices are not chased — [Odoo 18 docs: Follow-ups](https://www.odoo.com/documentation/18.0/applications/finance/accounting/payments/follow_up.html)
- Module absent from the Community repo — [404 on odoo/odoo 18.0 account_followup](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account_followup/__manifest__.py)

### Inferences
- Indopack already has 4 dunning tiers (Pengingat, Lewat tempo, Tagihan tegas, Eskalasi Owner), per audit 14b. That equals Odoo levels with the activity action. The only gaps vs Odoo: compute from the true residual (C1), use the due date from the payment term (C2), and add a "next reminder date" per customer so the same tier is not resent daily. WhatsApp template = Odoo's email/SMS action. Skip letters/IAP.

### Gaps
- The cron/processing frequency and exact "follow-up status" values are not stated in the docs page, and the source is closed.

## Bank statement import and reconciliation models

### Takeaway
Community 18 keeps statement lines and reconciliation models as data. The full matching widget and automatic rule application are in Enterprise `account_accountant`. Statements are optional checkpoints with a balance chain check: start must equal the previous end, and computed end must equal the bank's end.

### Cited Findings
- `account.reconcile.model.rule_type`: `writeoff_button`, `writeoff_suggestion`, `invoice_matching` — [account_reconcile_model.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_reconcile_model.py)
- Matching conditions — [account_reconcile_model.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_reconcile_model.py):
  - `match_journal_ids`, `match_nature` (received/paid/both), `match_amount` lower/greater/between.
  - `match_label`/`match_note`/`match_transaction_type` (contains / not contains / regex).
  - `match_same_currency`, `match_partner`, `match_partner_ids`, `match_partner_category_ids`.
  - `match_text_location_label/note/reference`, `past_months_limit` (default 18).
  - `allow_payment_tolerance` with `payment_tolerance_type` (percentage / fixed_amount).
  - `auto_reconcile`.
  - Counterpart `line_ids` (account, amount_type fixed/percentage/percentage_st_line/regex, taxes, analytic).
- Partner mapping `account.reconcile.model.partner.mapping`: `partner_id` + `payment_ref_regex` / `narration_regex` (at least one regex required) — [same file](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_reconcile_model.py)
- The rule engine functions (`_apply_rules`, `_get_invoice_matching_amls_candidates`) are **not** in this Community file — [same file](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_reconcile_model.py)
- Statement balance — [account_bank_statement.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_bank_statement.py):
  - `balance_start` = previous statement `balance_end_real` + posted lines in between.
  - `balance_end = balance_start + sum(lines.amount)`; `balance_end_real` = the bank's figure.
  - `is_complete` = has lines and `compare_amounts(balance_end, balance_end_real) == 0`.
  - `is_valid` = `balance_start` equals the previous `balance_end_real` (SQL `LAG` per journal).
  - Lines without a statement are allowed and ignored by validity.
- The lock-date setter refuses to lock while unreconciled statement lines ≤ date exist (`_get_unreconciled_statement_lines_domain`, RedirectWarning) — [company.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/company.py)

### Inferences
- Minimum to copy for Indopack:
  1. Import mutasi CSV (BCA/Mandiri) into statement lines (date, amount, description).
  2. Matching rules in priority order:
     - exact amount + invoice number in the description;
     - partner mapping by regex on the description (e.g. "TRSF E-BANKING ... PT XYZ" → customer);
     - amount within a tolerance (e.g. bank fee Rp 0-6.500, booked as a write-off line to "Biaya admin bank");
     - otherwise manual.
  3. Statement check: opening = last closing, opening + sum = bank closing.
  4. Do not close a period while unmatched bank lines exist.
- G1 (salary posted as gross cash out + kasbon cash in) breaks matching. The bank shows one net transfer, so cash entries must mirror real bank movements. Same for C1-style netting.
- Skip: multi-currency, auto-reconcile without review, OFX/CAMT formats.

### Gaps
- Enterprise matching algorithm (scoring, `invoice_matching` candidate search order) is closed source; not verified. CSV import in Community 18 (`account_bank_statement_import_csv`?) not checked.

## Lock dates, hash, and immutability of posted moves

### Takeaway
18.0 replaced 17.0's `period_lock_date` (non-advisers) + `fiscalyear_lock_date` with soft locks: `fiscalyear_lock_date` (global), `tax_lock_date`, `sale_lock_date`, `purchase_lock_date`. Admins can lift them with logged, time-limited **exceptions** (`account.lock_exception`). A new irreversible `hard_lock_date` can only move forward. Posted moves cannot be deleted, key fields are readonly, and the fix is a reversal or credit note. Entries dated in a soft-locked period are postponed to after the lock.

### Cited Findings
- 18.0 fields and help text — [account/models/company.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/company.py):
  - `fiscalyear_lock_date` ("Any entry up to and including that date will be postponed to a later time").
  - `tax_lock_date` ("automatically set when the tax closing entry is posted").
  - `sale_lock_date`, `purchase_lock_date`.
  - `hard_lock_date` ("irreversible and does not allow any exception").
  - No `period_lock_date`. `SOFT_LOCK_DATE_FIELDS` lists the first four.
- Hard lock rules: "The Hard Lock Date cannot be removed."; "A new Hard Lock Date must be posterior (or equal) to the previous one."; draft entries before it must be posted or deleted. `_get_user_fiscal_lock_date(journal)` = max(fiscal, hard) and then the sale/purchase lock per journal type. `_get_user_lock_date` applies active `account.lock_exception` records (per user or all). The company also has `check_account_audit_trail`, which cannot be disabled once moves exist — [company.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/company.py)
- Docs 18 (Year-end) — [Odoo 18 docs: Year-end closing](https://www.odoo.com/documentation/18.0/applications/finance/accounting/reporting/year_end.html):
  - "Lock Everything" moves the accounting date to the day after the lock.
  - Exceptions need a duration and reason and are logged in chatter.
  - The hard lock "cannot be changed or overridden, regardless of access rights".
  - Year end: allocate "current year's earnings" (single 999999 account) via a misc entry to equity before the hard lock.
- Posted-move protection in `account_move.py` 18.0 — [account_move.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_move.py):
  - "You cannot modify the following readonly fields on a posted move: %s" (e.g. `invoice_date`, `date`, `partner_id`, `currency_id`, `fiscal_position_id`).
  - Hashed: "This document is protected by a hash. Therefore, you cannot edit the following fields".
  - Lock: `_check_fiscal_lock_dates` "You cannot add/modify entries prior to and inclusive of: ...".
  - Delete: "To keep the audit trail, you can not delete journal entries once they have been posted."
  - Reversal copy message: "This entry has been reversed from %s".
- Hash: `_get_integrity_hash_fields()` = `['name','date','journal_id','company_id']` (v2-4). Hashing applies to posted moves in journals with `restrict_mode_hash_table`. `res.company._check_hash_integrity` recomputes the chain by `secure_sequence_number` and reports verified/corrupted — [account_move.py](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_move.py); [company.py](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/company.py)

### Inferences
- Indopack's `postingJurnal` already reverses changed or removed entries and shifts dates after the lock (audit 12a). That equals Odoo's soft lock + reversal. Gaps to copy:
  - a sales vs purchase vs tax lock split (cheap: lock PPN after the monthly PPN report);
  - a logged owner exception with reason and expiry, instead of editing the lock date;
  - refuse the lock while bank lines are unmatched or draft invoices exist.
- Skip: the hash chain (no legal need in Indonesia known; Firestore is not tamper-evident anyway) and multi-company. Year-end: Odoo needs a manual misc entry to move current-year earnings to retained earnings. Indopack can automate it at tutup buku.
- A1 risk (posting only on one phone) has no Odoo analogue: Odoo posts on document validation server-side. A server-side posting function (Cloud Function) is the Odoo-equivalent fix.

### Gaps
- 17.0 `period_lock_date` semantics not re-read from 17.0 source (from memory: "Lock Date for Non-Advisers"). The `account.lock_exception` model file and `_get_accounting_date` not read (page truncated).

## Assets, depreciation, deferred revenue/expense

### Takeaway
Odoo `account_asset` (assets + depreciation boards) and deferred revenue/expense automation are Enterprise. Community users use OCA `account_asset_management` (AGPL-3, 18.0, "Mature"). Deferred revenue in Enterprise is driven by start/end dates on invoice lines, generated on validation or monthly grouped.

### Cited Findings
- OCA `account_asset_management` 18.0.1.1.13, AGPL-3, depends `account`, `report_xlsx_helper`, status Mature — [OCA manifest](https://raw.githubusercontent.com/OCA/account-financial-tools/18.0/account_asset_management/__manifest__.py)
- Deferred revenue — [Odoo 18 docs: Deferred revenues](https://www.odoo.com/documentation/18.0/applications/finance/accounting/customer_invoices/deferred_revenues.html):
  - Configured with a deferral journal and a current-liability account.
  - Each line gets Start/End Date.
  - Modes: "On invoice validation" (an entry moves income to deferred, then monthly back) or "Manually & Grouped" (month-end aggregated entry plus a reversal on day 1).
  - Based on Months / Full Months / Days.
  - The docs do not state the edition.
- Assets/reports Enterprise-only per vendor comparisons — [deploymonkey](https://deploymonkey.com/blog/odoo-community-vs-enterprise); not confirmed from Odoo source (the `account_asset` path was not fetched).

### Inferences
- Indopack has `jurnalPenyusutan` (audit 12a). A straight-line monthly schedule per asset (cost, start, life months, salvage), a disposal entry, and a lock-aware posting are enough. Copy OCA's "depreciation board" concept, skip degressive methods and prorata-temporis options unless the tax rules require them.
- Deferred revenue is rarely needed for printed-cup B2B. Received DPs are a liability (see the DP section), which covers the main case.

### Gaps
- Did not verify `account_asset` absence from odoo/odoo 18.0 directly. Did not verify that deferred entries need `account_accountant` (Enterprise).

## Analytic accounting for per-order profitability

### Takeaway
17/18 use `analytic_distribution` (JSON {analytic_account_id: percent}) on SO lines, carried to invoice lines and filled by distribution models. Profit per order needs revenue and COGS lines to carry the same analytic tag. Odoo has no built-in "profit per SO" report beyond margin on the SO and analytic reports.

### Cited Findings
- `sale.order.line._compute_analytic_distribution` fills from distribution models, with the existing value as fallback. `_set_analytic_distribution` copies `analytic_distribution` to non-display invoice lines — [sale_order_line.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale/models/sale_order_line.py)
- Reconcile-model counterpart lines also inherit `analytic.mixin` — [account_reconcile_model.py 18.0](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/account/models/account_reconcile_model.py)
- SO margin (`sale_margin`) is per line and per order and uses net-of-discount subtotal — [sale_margin](https://raw.githubusercontent.com/odoo/odoo/18.0/addons/sale_margin/models/sale_order_line.py)

### Inferences
- For Indopack, the simplest Odoo-equivalent is to tag every journal line from an order with `invoiceId`: revenue, discount, HPP per SJ, sablon payable, ongkir, marketing fee. "Laba per Pesanan" = sum of journal lines by `invoiceId`. That removes the four profit formulas (H6) and Master List vs journal drift (H5): a single definition, from the journal. Skip analytic plans and percent distributions.
- Whether `cogs` lines from anglo-saxon posting inherit the SO analytic was not verified. In Odoo practice, COGS analytics is a known weak spot (not confirmed here).

### Gaps
- Not read: `account.analytic.line` generation, the `project_account` profitability panel in 18.0, and whether cogs lines get analytic_distribution.

## Cross-cutting: what Indopack should copy or skip (summary of inferences above)

### Takeaway
Copy Odoo's single sources of truth: one price resolver, one residual (payments + credits), margin from net DPP minus delivered FIFO cost, the DP as a liability with an explicit deduction, journals immutable with reverse-only edits, soft locks with logged exceptions, and a statement balance chain. Skip Enterprise-scale machinery: the hash chain, multi-company/currency, procurement routes, the full reconciliation scoring engine, and deferred revenue.

### Cited Findings
- See the per-section citations above; all claims are sourced there.

### Inferences
- Priority mapping to audit items:
  - L1/H6 → margin = `price_subtotal` (net discount) − cost.
  - C1/A4 → single residual function.
  - M1 → credit warning (exposure = receivable + to-invoice + current).
  - M2 → pricelist-like table with specificity + min_qty ordering.
  - C2 → payment term per customer.
  - G1 → cash entries mirror bank movements for reconciliation.
  - A1 → server-side posting on validation.
- Odoo itself only warns on credit limit and only soft-locks by default. Indopack owner rules can be stricter, but that is a choice, not a benchmark requirement.

### Gaps
- No Odoo 17.0 source files were fetched in this pass. 17-vs-18 differences are flagged only where 18.0 code showed new fields (lock dates). All Enterprise behavior (follow-up engine, aged report, reconciliation widget, assets, deferrals) is from docs/vendor pages only, not from source.
