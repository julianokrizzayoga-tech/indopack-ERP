# Odoo 17/18 and ERPNext v15 benchmark: purchase, inventory valuation, payroll, AR, controls

Scope: how Odoo (17.0 source and docs, 18.0 docs) and ERPNext/Frappe HRMS (version-15 source and current docs) implement the flows in sections 8 and 11-14 of `docs/AUDIT_INTEGRASI_ODOO_2026-11.md`. Source files were read through WebFetch summaries of raw GitHub files. Code quotes are short excerpts as the summarizer returned them. hr_payroll and account_followup are Odoo Enterprise, so no public source exists for them, only docs.

## 1. Vendor returns and refunds: value leaving stock vs credit note value

### Takeaway
Odoo and ERPNext both take returned stock out at its **original receipt valuation**: Odoo uses the origin move's layer value, ERPNext the original Stock Ledger Entry `incoming_rate`. Neither uses the current price. The vendor credit note or debit note is valued at the **bill price**. In Odoo the gap is booked as a price difference or expense, not as a smaller payable. So the app's A1 finding (credit note = FIFO cost + freight, payable reduced Rp105.000 instead of Rp100.000) does not match either ERP. The payable must drop by the bill price, and the gap goes to an expense or price-difference account.

### Cited Findings
- Odoo 17 `stock_account/models/stock_move.py` `_get_price_unit`: when the move is a return (`origin_returned_move_id`) and the origin move has valuation layers, the unit cost is the origin layers' value divided by their quantity (`return sum(layers.mapped("value")) / quantity`). `standard_price` is only a fallback. — [odoo 17.0 stock_move.py](https://raw.githubusercontent.com/odoo/odoo/17.0/addons/stock_account/models/stock_move.py)
- Same file: a move to a `supplier` location counts as returned (`_is_returned`). Its accounting entry is **Dr Stock Input (or the location's valuation-out account) / Cr Stock Valuation**, at the same cost on both sides. The return move itself creates no price-difference line. — [odoo 17.0 stock_move.py](https://raw.githubusercontent.com/odoo/odoo/17.0/addons/stock_account/models/stock_move.py)
- Odoo docs (AVCO, Anglo-Saxon) example: 1 table bought at $10 is returned when the average cost is $12. Stock Valuation is credited $12. Stock Input is debited $10, and $2 goes to the **Price Difference account** (expense type, set on the product category). The $10 vendor refund then debits AP and credits Stock Input, so Stock Input nets to zero. The docs say "The internal cost valuation remains unchanged." — [Odoo 17 avg_price_valuation](https://www.odoo.com/documentation/17.0/applications/finance/accounting/get_started/avg_price_valuation.html)
- Odoo 17 `purchase_stock/models/account_move_line.py` `_generate_price_difference_vals`. A refund with `reversed_entry_id` (a credit note against a bill) uses `sign = -1` and cannot reverse more than the original bill booked. A refund **without** a reversed bill (a refund for a stock return) is matched to **outgoing** layers. The valuation reference is always the layer unit cost (`layer._get_layer_price_unit()`), not the PO price. — [odoo 17.0 purchase_stock account_move_line.py](https://raw.githubusercontent.com/odoo/odoo/17.0/addons/purchase_stock/models/account_move_line.py)
- ERPNext: a Purchase Return against a Purchase Receipt uses negative quantities, and "the return is valued at the original receipt rate". GL with perpetual inventory: **Cr Stock In Hand / Dr Stock Received But Not Billed**. The Debit Note (Purchase Invoice `is_return`) reverses the payable. It moves stock only if Update Stock is ticked. Keep Update Stock off when the stock came from a separate receipt, to avoid reversing it twice. — [ERPNext docs: Purchase Return](https://docs.frappe.io/erpnext/user/manual/en/purchase-return)
- ERPNext v15 `controllers/sales_and_purchase_return.py` `get_rate_for_return`: for Purchase Receipt or Invoice returns, `select_field = "incoming_rate"` is read from the original row's Stock Ledger Entry (matched by `voucher_detail_no`). There is no fallback to the item rate for purchase returns. — [erpnext version-15 sales_and_purchase_return.py](https://raw.githubusercontent.com/frappe/erpnext/version-15/erpnext/controllers/sales_and_purchase_return.py)

### Inferences
- **Landed cost is included in the returned value in Odoo (likely, not fully verified).** Landed-cost layers are created per move and linked to the move's first layer (see section 2), and `_get_price_unit` averages the origin move's layers. So the stock that leaves on a return includes landed cost, while the credit note carries only the bill price. The landed-cost share of the returned goods ends up in Stock Input or price difference, which is an expense. This matches the "Rp5.000 freight loss" reading in A1.
- ERPNext: a Landed Cost Voucher reposts the receipt's SLE `incoming_rate`, so a later return at that `incoming_rate` would include landed cost. The Debit Note is at the invoice rate. The residual stays in SRBNB or Expenses Included In Valuation (inference, not read in code).
- For the app: Dr Hutang = bill price × qty returned; Cr Persediaan = FIFO layer value incl. freight; Dr Beban (selisih harga / ongkir hangus) = the difference.

### Gaps
- The summarizer gave a self-contradictory answer on whether a **stock-return refund without a reversed bill** books a price difference in `_generate_price_difference_vals`. It said the code consumes outgoing layers, and in another place said it `continue`s. Reading the function directly is needed.
- I did not read whether `_get_price_unit` includes child layers (`stock_valuation_layer_ids` of the layers, which hold landed-cost and price-difference corrections). That is why the landed-cost inclusion above is marked an inference.
- I did not confirm in ERPNext code that a Landed Cost Voucher changes the SLE `incoming_rate` used for returns.
- I did not read the Odoo 18 changes to returns and price difference.

## 2. Landed cost split methods and defaults

### Takeaway
Odoo has 5 split methods. The cost-line `split_method` is required: the onchange takes the product's `split_method_landed_cost` and falls back to `equal`. Only real-time valued products get journal entries. Quantity already shipped goes to Stock Output, and under Anglo-Saxon on to COGS. ERPNext has 3 options (Qty, Amount, Distribute Manually), and the doctype JSON sets no default.

### Cited Findings
- `SPLIT_METHOD`: `equal`, `by_quantity`, `by_current_cost_price` ("By Current Cost"), `by_weight`, `by_volume`. The cost-line `split_method` is required with no default. `onchange_product_id` takes the product template's `split_method_landed_cost`, else the existing value, else `'equal'`. — [odoo 17.0 stock_landed_cost.py](https://raw.githubusercontent.com/odoo/odoo/17.0/addons/stock_landed_costs/models/stock_landed_cost.py)
- `compute_landed_cost` formulas:
  - by_quantity: `price_unit/total_qty*quantity`
  - by_weight: `price_unit/total_weight*weight`
  - by_volume: the same pattern with volume
  - equal: `price_unit/total_line` (number of lines)
  - by_current_cost_price: `price_unit/total_cost*former_cost`
  - fallback to equal when the denominator is 0
  Each share is rounded HALF-UP, and the remainder goes to one entry (the highest key). — same source
- `button_validate`: `cost_to_add = (remaining_qty/move_qty)*additional_landed_cost` creates a `stock.valuation.layer` linked to the move's first layer, raising its `remaining_value`. FIFO and AVCO products also update `standard_price`. Journal entry: **Dr stock valuation / Cr cost-line account** (fallback: category stock input account). The already-shipped share (`qty_out`) is booked Dr Stock Output / Cr Valuation. With Anglo-Saxon on, a second pair moves it from Stock Output to the expense (COGS) account. — same source
- ERPNext Landed Cost Voucher `distribute_charges_based_on`: Select, required, options **Qty / Amount / Distribute Manually**, no default in the JSON. — [erpnext version-15 landed_cost_voucher.json](https://raw.githubusercontent.com/frappe/erpnext/version-15/erpnext/stock/doctype/landed_cost_voucher/landed_cost_voucher.json)
- Earlier audit reading (section 13 no. 9 of the context file): the ERPNext rounding remainder goes to the last row. — `docs/AUDIT_INTEGRASI_ODOO_2026-11.md` §13 (earlier session, version-15 `landed_cost_voucher.py`)

### Inferences
- Odoo's landed cost is a separate document. The freight is debited to stock **once**, and the credit goes to the cost account or clearing account the vendor bill for freight also hits. That confirms the P1 fix: the freight cash payment should hit clearing account 2150, not inventory a second time.
- "By value" (Odoo `by_current_cost_price`, ERPNext `Amount`) exists in both ERPs. This supports the recommendation for item 23 of the context file.

### Gaps
- I did not read the default `split_method_landed_cost` value on `product.template` in 17.0.
- I did not fetch the ERPNext docs page for the UI default. In practice the form may preselect the first option ("Qty"). That is unverified.

## 3. GRNI / interim accounts and price difference on vendor bills

### Takeaway
Odoo (Anglo-Saxon, automated valuation) posts the receipt Dr Stock Valuation / Cr Stock Input. The bill posts Dr Stock Input / Cr AP. `_apply_price_difference` corrects per line: the in-stock part goes to a linked valuation layer, the already-sold part to expense/COGS. ERPNext uses "Stock Received But Not Billed" the same way.

### Cited Findings
- Odoo example: receipt Dr Stock Valuation 80 / Cr Stock Input 80; bill Dr Stock Input 80 / Cr AP 80, "clearing the holding account". — [Odoo 17 avg_price_valuation](https://www.odoo.com/documentation/17.0/applications/finance/accounting/get_started/avg_price_valuation.html)
- `_apply_price_difference` caps the quantity at what was received: `quantity = po_line.qty_received - (po_line.qty_invoiced - line.quantity)`. It excludes landed-cost child layers (`not svl.stock_valuation_layer_id`). `unit_valuation_difference = aml_price_unit - layer_price_unit`. The part still in stock becomes a new SVL with `stock_valuation_layer_id = corrected_layer.id` and adjusts the parent's `remaining_value`. The part already sold becomes `display_type: 'cogs'` lines to the product expense account, for real-time valuation only. — [odoo 17.0 purchase_stock account_move_line.py](https://raw.githubusercontent.com/odoo/odoo/17.0/addons/purchase_stock/models/account_move_line.py)
- ERPNext Purchase Return GL: Dr SRBNB / Cr Stock In Hand. This is the mirror of the receipt Dr Stock / Cr SRBNB. — [ERPNext docs: Purchase Return](https://docs.frappe.io/erpnext/user/manual/en/purchase-return)
- ERPNext `purchase_receipt.update_billing_percentage(adjust_incoming_rate)`: when the "set landed cost based on purchase invoice rate" setting is on, the bill-rate difference reposts receipt valuation. — context file §13 no. 7 (earlier session). Note: that setting is **not** in `accounts_settings.json` ([source](https://raw.githubusercontent.com/frappe/erpnext/version-15/erpnext/accounts/doctype/accounts_settings/accounts_settings.json)). It probably lives in Buying Settings (unverified).

### Inferences
- The app's single "selisih per faktur" amount (P4) differs from both ERPs, which work per line and split by stock remaining vs sold.

### Gaps
- I did not read the ERPNext docs page for the SRBNB account.

## 4. Revenue at delivery, invoicing policy, down payments

### Takeaway
Odoo invoices by product policy: `order` (ordered quantities) or `delivery` (delivered quantities). Down payments are invoice lines on a down-payment product (Service, "Prepaid/Fixed Price"). That line posts to the product's **income account** by default, and the final invoice deducts it as negative down-payment lines.

### Cited Findings
- `invoice_policy` selection is `'order'` "Ordered quantities" and `'delivery'` "Delivered quantities". `_compute_invoice_policy` sets `'order'` for `consu` products or when the policy is unset. — [odoo 17.0 sale product_template.py](https://raw.githubusercontent.com/odoo/odoo/17.0/addons/sale/models/product_template.py)
- Down payments come from the Create Invoice wizard: "Down payment (percentage)" or "(fixed amount)". The down-payment product is a Service with policy "Prepaid/Fixed Price". The amount posts to that product's Income Account, which can be changed. The final invoice shows the down-payment lines and the remaining balance. With the delivered-quantities policy, the down payment cannot be deducted until delivery. A 100% down payment is not the same as paying in full. — [Odoo 17 down payments](https://www.odoo.com/documentation/17.0/applications/sales/sales/invoicing/down_payment.html)

### Inferences
- Revenue in Odoo is recognised on the posted customer invoice, not on delivery as such. Delivery only gates invoicing when the policy is `delivery`. The app recognises revenue at delivery (jurnal saat kirim) and uses DP as a liability. Both are conservative and defensible. The audit's L2 point stands: dashboards using the approval date differ from the ledger.
- Odoo's default books a DP to income, unless the user sets a liability account on the DP product. The app's DP-as-liability treatment is stricter than Odoo's default.

### Gaps
- I did not read the Odoo 18 change to the down-payment account (a dedicated "Downpayment account" setting is believed to exist in later versions; unverified).

## 5. Journal immutability, lock dates, hash; ERPNext cancel and period closing

### Takeaway
Odoo: posted entries are reversed, not edited. Lock dates block posting on or before the date (17: `fiscalyear_lock_date`, tax lock and others; 18: Lock Everything plus an **irreversible Hard Lock**). An optional SHA-256 hash chain per journal makes tampering detectable. ERPNext: submitted documents are cancelled and amended. `acc_frozen_upto` with a role exception freezes the books. The optional "Enable Immutable Ledger" posts cancellations on the cancellation date. The Period Closing Voucher closes P&L to equity and, per the current docs, does **not** block backdated postings by itself.

### Cited Findings
- Odoo 17 `_check_fiscalyear_lock_date`: `if move.date <= lock_date: raise UserError(...)` with "You cannot add/modify entries prior to and inclusive of the lock date". The reset-to-draft button is hidden when `restrict_mode_hash_table` is set. — [odoo 17.0 account_move.py](https://raw.githubusercontent.com/odoo/odoo/17.0/addons/account/models/account_move.py)
- Odoo 17 inalterability works per journal ("Lock Posted Entries with Hash"). The SHA-256 is computed over name, date, journal, company, debit, credit, account and partner, and chained to the previous hash. The setting cannot be disabled after posting. A report checks the chain. — [Odoo 17 data inalterability](https://www.odoo.com/documentation/17.0/applications/finance/accounting/reporting/data_inalterability.html)
- Odoo 18 "Lock Everything" date prevents changes to posted entries and new posting on or before the date (Odoo moves the date to the next day). Accounting admins can grant exceptions per user or for everyone, with a duration, logged in the chatter. The "Hard Lock date field is irreversible" and cannot be overridden "regardless of access rights". — [Odoo 18 year-end](https://www.odoo.com/documentation/18.0/applications/finance/accounting/reporting/year_end.html)
- ERPNext v15 Accounts Settings fields:
  - `acc_frozen_upto` "Accounts Frozen Till Date"
  - `frozen_accounts_modifier`, the role allowed to edit frozen entries
  - `enable_immutable_ledger` (Check, default 0): cancellation entries posted on the actual cancellation date, and reports include cancelled entries
  - `check_supplier_invoice_uniqueness` (default 0)
  — [erpnext version-15 accounts_settings.json](https://raw.githubusercontent.com/frappe/erpnext/version-15/erpnext/accounts/doctype/accounts_settings/accounts_settings.json)
- ERPNext Period Closing Voucher moves net P&L to a closing equity account. It "does not erase history or stop backdated entries". Use Accounting Period or Accounts Frozen Upto for that. Later postings need another PCV for the remaining balance. Cancel newest first. — [ERPNext docs: Period Closing Voucher](https://docs.frappe.io/erpnext/user/manual/en/period-closing-voucher). **Conflict:** context file §13 no. 12 (earlier source reading) says the PCV rejects posting on or before the closing date. Current docs say it does not block. Treat the freeze date or Accounting Period as the blocking control.

### Inferences
- The app's "reverse, never edit" journal engine plus `TUTUP-…` lock matches Odoo 17 lock dates and ERPNext freeze. It has no hash chain and no irreversible hard lock. Neither is a legal requirement in Indonesia (unverified), so these are optional.

### Gaps
- I did not read the Odoo 18 source for the new lock-date field names (sale/purchase/tax/hard lock fields on `res.company`).
- I did not read the ERPNext Accounting Period doctype.

## 6. Payment follow-up, activities, CRM, credit limit

### Takeaway
Odoo follow-up levels fire by days overdue (negative = before due). They can email, SMS or post a letter, attach invoices, and schedule an activity for a responsible user, automatically or manually. Customers can be excluded or postponed. CRM has optional lost reasons and a closing note, plus restore. ERPNext checks the credit limit per customer and company, then customer group, then company, on SO and SI, with a role allowed to bypass.

### Cited Findings
- Odoo 17 Follow-up Levels: actions by overdue days, "Set a negative number of days to send a reminder before the actual due date". Actions are email, letter or SMS, plus a scheduled activity (type, responsible user, summary). Options include Automatic and Attach Invoices. Per customer: Automatic/Manual, "Exclude from Follow-ups", Next Reminder date, and Good/Normal/Bad Debtor. The docs advise reconciling the bank first so payers are not chased. — [Odoo 17 follow-up](https://www.odoo.com/documentation/17.0/applications/finance/accounting/payments/follow_up.html)
- Odoo 17 CRM: Lost opens a pop-up with a lost reason (configurable under CRM > Configuration > Lost Reasons) and an optional closing note. A red Lost banner shows. Restore or Unarchive brings it back. Leads, when enabled, use the same lost reasons. — [Odoo 17 lost opportunities](https://www.odoo.com/documentation/17.0/applications/sales/crm/pipeline/lost_opportunities.html)
- ERPNext credit limit: lookup order is customer (per company), then customer group, then company. A limit of 0 is not a limit at that level. Sales Order and Sales Invoice are checked. "Bypass credit limit check at Sales Order" moves the check to the invoice. The override role is under Accounts Settings > Credit Limits ("Credit Manager", formerly "Credit Controller"). Payments and returns restore credit. — [ERPNext docs: credit limit](https://docs.frappe.io/erpnext/user/manual/en/credit-limit). The field is `credit_controller` "Role allowed to bypass Credit Limit". — [accounts_settings.json](https://raw.githubusercontent.com/frappe/erpnext/version-15/erpnext/accounts/doctype/accounts_settings/accounts_settings.json)

### Inferences
- The app's tiered dunning plus role tasks matches Odoo follow-up and activities. Its credit limit is stored but not checked (M1). ERPNext's model, warning or block at SO/invoice with a role override, is the closest fit.

### Gaps
- I did not read the Odoo lead to opportunity to quotation conversion page or code (`crm.lead2opportunity.partner`, `sale_crm` "New Quotation").
- I did not read how Odoo follow-up computes the overdue total. The account_followup module is Enterprise, so no source is public.

## 7. Payroll: deductions, loans/advances, journal shape

### Takeaway
Odoo payroll (Enterprise) books payslips through salary rules. Each rule has a Debit and a Credit account, plus a "Not computed in net accountably" flag. Salary attachments are deductions with a monthly and total amount. Frappe HRMS deducts loan repayments inside the salary slip. Net pay = gross − deductions − `total_loan_repayment`. On submit it creates a **Loan Repayment posted against the Payroll Payable account**, not a bank or cash account. Neither system creates a separate cash receipt for an in-salary deduction.

### Cited Findings
- Odoo 17 salary rule Accounting tab: Debit Account, Credit Account, "Not computed in net accountably" (removes the rule from Net Salary). Settings: "Payroll Entries" (post payslips to accounting), "Batch Account Move Lines" (one move line per period; it "disables the generation of single payments"). — [Odoo 17 payroll](https://www.odoo.com/documentation/17.0/applications/hr/payroll.html)
- Odoo 17 salary attachments: defaults are Attachment of Salary, Assignment of Salary and Child Support. Each type has a code used in salary rules. Each has a Monthly Amount and an optional Total Amount, and is Completed when paid off. The docs do not mention loans or advances. — [Odoo 17 salary attachments](https://www.odoo.com/documentation/17.0/applications/hr/payroll/salary_attachments.html)
- HRMS v15 `salary_slip.py`: `set_net_pay` = `gross_pay - (total_deduction + total_loan_repayment)`; "Net Pay cannot be less than 0". On submit `make_loan_repayment_entry(self)`, on cancel `cancel_loan_repayment_entry`. Additional Salary components are pulled by date range. — [hrms version-15 salary_slip.py](https://raw.githubusercontent.com/frappe/hrms/version-15/hrms/payroll/doctype/salary_slip/salary_slip.py)
- HRMS v15 `salary_slip_loan_utils.py`: `create_repayment_entry(loan, employee, company, doc.posting_date, …, payroll_payable_account=payroll_payable_account)`. The account comes from the Payroll Entry or the company `default_payroll_payable_account`. Only loans with `repay_from_salary = 1` are picked. No bank or cash account is passed. — [hrms version-15 salary_slip_loan_utils.py](https://raw.githubusercontent.com/frappe/hrms/version-15/hrms/payroll/doctype/salary_slip/salary_slip_loan_utils.py)

### Inferences
- Typical shape for both ERPs:
  - Payroll entry: Dr Salary Expense (gross) / Cr Payroll Payable (gross − deductions) / Cr deduction liabilities (tax, social security).
  - Loan repayment: Dr Payroll Payable / Cr Employee Loan receivable.
  - Bank payment: Dr Payroll Payable / Cr Bank, for **net** only.
  So the bank shows one net transfer, and the loan is settled by a non-cash journal. This supports G1: the app's "gross cash-out + separate cash-in for kasbon" does not match. Use Dr Beban gaji (gross) / Cr Kas (net) / Cr Piutang kasbon.
- An Odoo salary attachment for a loan would be a deduction rule. Its credit account would be the employee receivable or advance account (inference from the rule debit/credit design).

### Gaps
- I did not read the lending app's `create_repayment_entry` GL. The "Dr Payroll Payable / Cr Loan" posting is inferred from the passed account.
- Odoo payroll journal-entry examples and the standard rule categories (BASIC/ALW/GROSS/DED/NET) are not on the public pages I read. hr_payroll_account is Enterprise.

## 8. AR remaining amount including credit notes (Odoo amount_residual)

### Takeaway
In Odoo, an invoice's `amount_residual` is the sum of `amount_residual` on its **payment-term (receivable) lines**. Any reconciliation reduces it, whether by a payment or by a credit note. So a customer's open AR already nets credit notes once they are reconciled. ERPNext likewise lets sales returns and payments reduce outstanding.

### Cited Findings
- `_compute_amount`: for lines with `display_type == 'payment_term'`, `total_residual += line.amount_residual`; `move.amount_residual = -sign * total_residual_currency`. `_compute_payment_state`: residual 0 gives `paid`, or `reversed` when the counterpart is a reversal. Residual > 0 with reconciliations gives `partial`. Otherwise `not_paid`, with `in_payment` from `_get_invoice_in_payment_state`. — [odoo 17.0 account_move.py](https://raw.githubusercontent.com/odoo/odoo/17.0/addons/account/models/account_move.py)
- ERPNext: submitted Payment Entries and Sales Returns reduce the outstanding balance. — [ERPNext docs: credit limit](https://docs.frappe.io/erpnext/user/manual/en/credit-limit)

### Inferences
- The app's `antreanTagih` (total − payments) ignores customer credits and returns (C1). The Odoo equivalent is one residual: total − payments − reconciled credit notes. Use that one figure for both dunning and the credit limit.

### Gaps
- An unreconciled credit note in Odoo does not lower the invoice residual, but it does lower the partner balance. I did not read how the follow-up report treats it.
