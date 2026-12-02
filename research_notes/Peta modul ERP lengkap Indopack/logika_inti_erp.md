# Core logic and architecture of ERP systems (vendor-neutral, with Odoo / ERPNext / SAP B1 equivalents)

Research date: 2026-11-11. Method: about 14 web searches and fetches. Sources marked "(page fetched)" were read in full. Sources marked "(search snippet)" were seen only as search-result summaries; check them before quoting.

## 1. Core building blocks: master data, transactional documents, document states, auto-posting

### Takeaway
An ERP has three layers. Master data changes rarely: partners, products with UoM, chart of accounts, warehouses and locations, price lists, taxes. Transactional documents reference that master data. Each document moves through a fixed lifecycle (draft, then posted/submitted, then cancelled/reversed), and posting it writes ledger entries automatically. All the vendors checked work this way: stock documents and invoices post journal entries without anyone keying them in.

### Cited Findings
- Textbook framing: an ERP gives a company-wide environment with a single database shared by all functions, and it is built from modules (Monk & Wagner, *Concepts in ERP*, ch. 2 slides) — [Slideshare ch.2](https://pt.slideshare.net/quangngoc186/chapter-2-the-development-of-enterprise-resource-planning-systems) (search snippet); book listing: [Cengage 4e](https://www.cengage.com/c/concepts-in-enterprise-resource-planning-4e-monk/9781111820398/)
- Chart of accounts: each account has a code and a category (equity, fixed assets, current assets/liabilities, bank and cash, expenses, income). Every transaction is a journal entry whose debits equal its credits. Balance = debit − credit — [Odoo 18 Accounting cheat sheet](https://www.odoo.com/documentation/18.0/applications/finance/accounting/get_started/cheat_sheet.html) (page fetched)
- Warehouse and location master data: "Warehouses represent a physical place, with a physical address"; "Locations refer to specific areas within a warehouse"; each location belongs to one warehouse — [Odoo 17 Inventory management](https://www.odoo.com/documentation/17.0/applications/inventory_and_mrp/inventory/warehouses_storage/inventory_management.html) (page fetched). Locations can be nested (shelf in zone in stock area), and the location type decides how stock moves and valuation behave — [Odoo 18 Use locations](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/warehouses_storage/inventory_management/use_locations.html) (page fetched)
- In ERPNext, each warehouse is linked to an account head. The account balance moves with the stock value held there. Perpetual inventory is on by default — [ERPNext Perpetual Inventory](https://docs.frappe.io/erpnext/user/manual/en/perpetual-inventory) (page fetched)
- Document states in ERPNext/Frappe: docstatus 0 = Draft (editable), 1 = Submitted, 2 = Cancelled. `submit()` moves 0→1 and `cancel()` moves 1→2. "Documents in the submitted and cancelled state cannot be edited"; the only exception is a field explicitly marked allow-on-submit — [Frappe docstatus](https://docs.frappe.io/framework/doctypes/docstatus) (page fetched)
- To correct a submitted document in Frappe: cancel it, then **Amend**. Amend creates a new draft linked through `amended_from`, and its name is derived from the original (e.g. a `-1` suffix) — [Frappe docstatus search results / forum](https://discuss.frappe.io/t/reverting-a-submitted-document-back-to-draft/23461) (search snippet)
- Odoo journal entries start in Draft and are then Posted. A reversal is a new entry that copies the original lines with debit and credit swapped — [Hibou Odoo 14 guide](https://Hibou.io/docs/accounting-3/journal-entries-90/ver/14-0-21) (search snippet; third-party, old version)
- In SAP B1, each sales document is created from the previous one with "Copy To". The base document is then closed, or its open quantity is reduced, and the target keeps a reference to the base. Only the A/R invoice is mandatory; used alone, it does the work of order, delivery and invoice — [SAP Learning: Sales process in SAP B1](https://learning.sap.com/courses/managing-logistics-in-sap-business-one/running-the-sales-process-in-sap-business-one); [SAP B1 help copy matrix](https://help.sap.com/saphelp_sbo900/helpdata/EN/44/fd93ff93202463e10000000a1553f7/content.htm) (search snippets)
- Automatic GL posting from operational documents: ERPNext under perpetual inventory "posts an accounting entry for every stock transaction" — [ERPNext Perpetual Inventory](https://docs.frappe.io/erpnext/user/manual/en/perpetual-inventory). In SAP B1, GL values are posted by the goods issue of the delivery and by the A/R invoice — [SAP Learning](https://learning.sap.com/courses/managing-logistics-in-sap-business-one/running-the-sales-process-in-sap-business-one) (search snippet)

### Inferences
- Rule for a custom ERP: a document that changes stock or money must create (or link to) its ledger lines in the same transaction it is posted in. The vendor patterns above follow this rule: ERPNext's Stock Ledger Entry + GL Entry, Odoo's stock.move + account.move, SAP B1's goods issue posting. Otherwise inventory, AR/AP and the GL drift apart.
- Master data needs stable IDs. Documents point to those IDs instead of copying free text, so reports can join across modules.
- Equivalents: Partner = Odoo `res.partner` / ERPNext Customer + Supplier / SAP B1 Business Partner. Product + UoM = Odoo `product.product` + `uom.uom` / ERPNext Item + UOM conversion. Document state = Odoo `state` (draft/posted/cancel) / ERPNext `docstatus`.

### Gaps
- Did not fetch Odoo developer reference pages (ORM `state` fields, `ir.sequence`). The numbering-sequence details below rest only on the Odoo hash/sequence page.
- Did not find official text for price lists or tax master-data structure in this pass.

## 2. Single source of truth, integrated ledger, posting vs draft, reversal instead of edit, audit trail, numbering

### Takeaway
Subledgers are AR, AP and inventory. Each must equal its GL control account (Receivable, Payable, Stock), so every subledger movement posts a GL line at the same moment. Posted records are immutable. You correct them by cancel/reverse plus a new document, never by editing in place. Numbering is gap-controlled and per journal or series, and it can be hash-chained for tamper evidence.

### Cited Findings
- Temporary clearing accounts tie the subledgers together. ERPNext: Purchase Receipt debits the warehouse (stock) account and credits **Stock Received But Not Billed**; Purchase Invoice debits SRBNB, which clears it — [ERPNext Perpetual Inventory](https://docs.frappe.io/erpnext/user/manual/en/perpetual-inventory). Odoo: goods received debit Inventory and credit Uninvoiced Inventory; the vendor bill debits Uninvoiced Inventory (+ tax + price difference) and credits AP — [Odoo cheat sheet](https://www.odoo.com/documentation/18.0/applications/finance/accounting/get_started/cheat_sheet.html)
- Reconciliation in Odoo links journal items on one account by matching debits and credits. Its main job is marking invoices paid against payments. It runs automatically when a payment is registered on an invoice or when bank matching finds a link — [Odoo cheat sheet](https://www.odoo.com/documentation/18.0/applications/finance/accounting/get_started/cheat_sheet.html)
- Immutability: Frappe submitted and cancelled docs cannot be edited — [Frappe docstatus](https://docs.frappe.io/framework/doctypes/docstatus)
- Audit trail and tamper evidence in Odoo: each secured entry gets a SHA-256 hash chained to the previous one, ordered by sequence prefix and number. Once an entry is posted in a "Secure Posted Entries with Hash" journal, the feature cannot be disabled and secured entries cannot be edited. A data-inalterability check report verifies the chain — [Odoo 18 Data inalterability](https://www.odoo.com/documentation/18.0/applications/finance/accounting/reporting/data_inalterability.html) (search snippet of official page)
- Lock dates in Odoo 18: "Lock Everything" blocks changes to posted entries on or before the date; administrators can grant logged exceptions. "Hard Lock" is irreversible — [Odoo 18 Year-end closing](https://www.odoo.com/documentation/18.0/applications/finance/accounting/reporting/year_end.html) (page fetched)

### Inferences
- In a small custom ERP, the minimum is: (a) a `status` field with draft/posted/cancelled; (b) posting writes stock-ledger rows and GL rows atomically; (c) cancel writes mirror (negative) rows and never deletes; (d) a per-series counter assigned only at posting, so drafts do not burn numbers; (e) a who/when/what log for every state change.
- The test of "single source of truth": the stock valuation report must equal the Stock GL balance, and aged AR must equal the AR control account. If they differ, some document changed one side without the other.

### Gaps
- No official source fetched on draft-vs-posted numbering (Odoo assigns numbers at posting in recent versions; not verified here).
- The ERPNext official "Cancel and Amend" page returned 404. The amend behaviour comes from forum and search snippets only.

## 3. The five end-to-end processes (document chain, states, journal triggers)

### Takeaway
Each process is a chain of documents. Each one is copied from the previous one and keeps a link back. Journal entries fire only at the steps that move physical goods or create or settle a debt. Quotations, orders, requisitions and RFQs are commitments and post nothing.

### Cited Findings
**Order-to-Cash (O2C)**
- SAP B1 chain: Sales Quotation → Sales Order → Delivery (may involve a return) → A/R Invoice (may lead to a credit memo) → Payment. A delivery based on a sales order reduces the order's committed quantity. An A/R Reserve Invoice bills before shipment — [SAP Learning](https://learning.sap.com/courses/managing-logistics-in-sap-business-one/running-the-sales-process-in-sap-business-one); [SAP B1 help](https://help.sap.com/saphelp_sbo900/helpdata/EN/44/fd93ff93202463e10000000a1553f7/content.htm) (search snippets)
- Journals: Delivery → Dr COGS / Cr Inventory, at valuation cost (FIFO, moving average, or serial actual) — [ERPNext Perpetual Inventory](https://docs.frappe.io/erpnext/user/manual/en/perpetual-inventory). Customer invoice $100 + 9% tax → Dr AR 109 / Cr Revenue 100 / Cr Tax 9. Payment → Dr Cash / Cr AR. Then AR is reconciled against the payment — [Odoo cheat sheet](https://www.odoo.com/documentation/18.0/applications/finance/accounting/get_started/cheat_sheet.html)

**Procure-to-Pay (P2P)**
- Receipt → Dr Inventory / Cr GRNI ("Stock Received But Not Billed" / "Uninvoiced Inventory"). Bill → Dr GRNI (+ price difference, + input tax) / Cr AP. Payment → Dr AP / Cr Cash — [ERPNext](https://docs.frappe.io/erpnext/user/manual/en/perpetual-inventory); [Odoo cheat sheet](https://www.odoo.com/documentation/18.0/applications/finance/accounting/get_started/cheat_sheet.html)
- Replenishment trigger in Odoo: a reorder rule on the Buy route creates an **RFQ**; on the Manufacture route it creates an **MO**. Trigger is Auto (daily scheduler, or a sales order pushing the forecast below Min) or Manual (Replenishment dashboard) — [Odoo 18 Reordering rules](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/warehouses_storage/replenishment/reordering_rules.html) (page fetched)
- 3-way match: payment needs the PO, the receipt and the invoice to agree. Services with no receiving report use a 2-way match (PO vs invoice) — [Rockefeller University purchasing](https://www.rockefeller.edu/materials-management/purchasing/two-way-and-three-way-matches/); [University of Windsor KB](https://uwindsor.teamdynamix.com/TDClient/1975/Portal/KB/ArticleDet?ID=97424); a receiver must not be entered before the goods arrive — [St. Petersburg College](https://info.spcollege.edu/BS/Shared%20Documents/matching_purchase_orders.pdf) (search snippets)

**Plan-to-Produce**
- MRP inputs are the BOM, inventory data and the MPS. MRP explodes the BOM, nets against on-hand and on-order stock, and offsets the net requirements by lead time (APICS Dictionary, 10th ed., as quoted) — [midrange.com quoting APICS dictionary](https://archive.midrange.com/bpcs-l/200301/msg00023.html) (search snippet)
- The Odoo Production location is "where components are consumed and manufactured products are created" — [Odoo 17 Inventory management](https://www.odoo.com/documentation/17.0/applications/inventory_and_mrp/inventory/warehouses_storage/inventory_management.html). So an MO is two sets of stock moves: components Stock→Production, finished goods Production→Stock.
- ERPNext Stock Entry types: Material Issue (Cr warehouse, Dr expense), Material Receipt (Dr warehouse), Material Transfer (between warehouse accounts) — [ERPNext Perpetual Inventory](https://docs.frappe.io/erpnext/user/manual/en/perpetual-inventory)

**Record-to-Report (R2R)**
- Odoo 18 year-end checklist: reconcile all bank accounts; make sure no draft invoices or bills remain; validate expenses; clear suspense accounts; book depreciation and deferred revenue; run aged AR/AP; audit balance-sheet accounts (loans, fixed assets); run the tax report. Then move "current year earnings" (account 999999) to retained earnings with a misc entry dated year-end. Check that current year earnings = 0 before setting the Hard Lock — [Odoo 18 Year-end](https://www.odoo.com/documentation/18.0/applications/finance/accounting/reporting/year_end.html)

**Hire-to-Retire (Indonesia payroll specifics)**
- BPJS Ketenagakerjaan, employer share: JHT 3.7%, JP 2%, JKK 0.24–1.74% (by risk class), JKM 0.3%. Employee share: JHT 2% + JP 1% — [Aniday payroll guide 2026](https://aniday.com/en/blog/indonesia-payroll-guide-bpjs-contributions-and-pph-21-tax-3361); [Richify](https://www.richify.ai/id/tools/bpjs-ketenagakerjaan) (search snippets, secondary)
- BPJS Kesehatan: employer 4%, employee 1% — [Aniday](https://aniday.com/en/blog/indonesia-payroll-guide-bpjs-contributions-and-pph-21-tax-3361) (single secondary source)
- The JP wage cap conflicts between sources: Rp 9,077,600 per [Richify](https://www.richify.ai/id/tools/bpjs-ketenagakerjaan) vs Rp 10,042,300 per [Aniday](https://aniday.com/en/blog/indonesia-payroll-guide-bpjs-contributions-and-pph-21-tax-3361). Verify with BPJS before use.
- PPh 21 uses the TER method under PMK 168/2023. Employer-paid JKK and JKM premiums are taxable income for PPh 21. Employer-paid JHT and JP are not taxable income. Employee-paid JHT and JP reduce gross income — [Ortax](https://ortax.org/subjek-pilihan/6/ketentuan-bpjs-ketenagakerjaan-dalam-penghitungan-pph-pasal-21) (search snippet)

### Inferences
- Journal triggers per process (synthesis of the above):
  - O2C: Delivery → COGS/Inventory; Invoice → AR/Revenue/Output tax; Payment → Cash/AR, then reconcile.
  - P2P: Receipt → Inventory/GRNI; Bill → GRNI/AP; Payment → AP/Cash.
  - Production: consumption → WIP or Production/Inventory; FG receipt → Inventory/WIP; the variance goes to a production-variance account.
  - Payroll: Dr salary expense + employer BPJS expense / Cr salary payable, BPJS payable, PPh 21 payable; then pay each payable.
- GRNI acts as a 3-way-match control in the ledger: a non-zero GRNI balance per PO means goods were received but not billed, or billed but not received.

### Gaps
- No official Odoo or ERPNext payroll docs fetched. The Odoo/ERPNext MO costing journals (WIP account, standard-cost variance) were not verified from a primary page.
- Official BPJS and DJP sources were not fetched. All Indonesian rates are from secondary sites.

## 4. Inventory model: stock moves between locations, virtual locations, reservations, valuation layers

### Takeaway
Every stock change is a move of quantity from one location to another. "Virtual" locations (Vendor, Customer, Inventory Loss, Production, Transit) are the other side of each move, so stock is never created or destroyed. It is only moved. Valuation changes only when goods cross the boundary between internal and external locations.

### Cited Findings
- Odoo location types: Vendor (purchased goods start here, not yet in stock); View (hierarchy only, holds no stock); Internal ("accounted for in inventory valuation"); Customer (sold, no longer in stock); Inventory Loss (offsets count differences and scrap); Production; Transit (goods between sites). Virtual locations "do not exist physically, but it is where items that are not in inventory can be placed" — [Odoo 17 Inventory management](https://www.odoo.com/documentation/17.0/applications/inventory_and_mrp/inventory/warehouses_storage/inventory_management.html) (page fetched)
- Count adjustment example: a shortfall of 5 units becomes a move from `WH/Stock` to `Virtual Locations/Inventory Adjustment`. Valuation changes only on internal↔external moves — same page
- A location can be flagged "Is a Scrap Location?" — [Odoo 18 Use locations](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/warehouses_storage/inventory_management/use_locations.html)
- Odoo valuation is set per product category: Automated (perpetual) plus a costing method (FIFO, AVCO; Standard is the third). The "stock valuation" account holds the value of on-hand stock; "stock interim" is a holding account for amounts owed to vendors. The Stock Valuation report supports "Valuation At Date" — [Odoo 18 Using inventory valuation](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/product_management/inventory_valuation/using_inventory_valuation.html) (page fetched)
- ERPNext delivery is valued at buying cost by FIFO, moving average, or serial actual. Example: 5 units × 225 = 1,125 at FIFO — [ERPNext Perpetual Inventory](https://docs.frappe.io/erpnext/user/manual/en/perpetual-inventory)
- Reservation: Odoo MTO ("Replenish on Order") reserves the product for the specific sales order and links the replenishment order to it. The 0/0/1 rule replenishes without reserving — [Odoo 18 Reordering rules](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/warehouses_storage/replenishment/reordering_rules.html). SAP B1 tracks "committed" quantity from sales orders, and the delivery reduces it — [SAP Learning](https://learning.sap.com/courses/managing-logistics-in-sap-business-one/running-the-sales-process-in-sap-business-one) (search snippet)

### Inferences
- Minimal data model: `stock_move(product, qty, uom, from_location, to_location, unit_cost, source_doc, state)`. On-hand at a location = Σ in − Σ out over done moves. Available = on-hand − reserved. Forecast = on-hand + incoming − outgoing over confirmed moves.
- Valuation layers (Odoo `stock.valuation.layer`, ERPNext Stock Ledger Entry with `stock_value_difference`) record qty and value per incoming move, which makes FIFO consumption traceable. Not verified from a primary page this pass.

### Gaps
- The Odoo developer reference for `stock.move`, `stock.quant` and `stock.valuation.layer` was not fetched. The "forecast = on hand + incoming − outgoing" formula is a common definition but was not found verbatim in the fetched Odoo text.

## 5. Planning logic: MRP netting, lead times, reorder points, CRP, MPS

### Takeaway
MPS sets what end items to make and when. MRP explodes the BOM, nets requirements against stock and open orders, and offsets by lead time to get planned order releases. MRP assumes infinite capacity. RCCP checks the MPS against critical resources, and CRP checks the MRP planned orders per work center. Reorder points (min/max) are the simple non-time-phased alternative.

### Cited Findings
- MRP record rows: gross requirements, scheduled receipts, projected on hand, net requirements, planned order receipts, planned order releases. Inputs: MPS, BOM, inventory records — [MIT 2.854 MRP notes (via Scribd mirror)](https://www.scribd.com/doc/172971087/MIT2-854F10-mrp) (search snippet; MIT DSpace link returned 404)
- Net requirements are "derived by applying gross requirements against inventory on hand, scheduled receipts and minimum stock", rounded to lot sizes and offset by lead times — [MYOB Greentree glossary](https://help.myob.com.au/greentree/EducationCentre/help/gtdesktop/latest/desktop/manufacturing/mfgmrpglossaryofterms.htm) (search snippet)
- Safety-stock convention: one common form is Net = max(0, Gross + Safety stock − (Projected on hand of previous period + Scheduled receipts)) — [Cleverence MRP requirement guide](https://www.cleverence.com/articles/for-business/mrp-requirement-6732/) (search snippet). Sources differ on whether safety stock is added to gross or kept as a floor; an Indonesian source also adds allocations — [Dinamika BAB II](https://repository.dinamika.ac.id/id/eprint/1526/4/BAB_II.pdf) (search snippet)
- After netting, requirements are offset backward by lead time to set the release date — [IEEE TechNav MRP](https://technav.ieee.org/topic/materials-requirements-planning/) (search snippet)
- Planning hierarchy: demand management → MPS (with RCCP as a feasibility check on critical resources using a bill of resources) → MRP → CRP (turns planned orders into work-center load using setup, run and move times) — [Slideshare MRP II deck](https://www.slideshare.net/slideshow/manish-13-mrp2-46563471/46563471) (search snippet). Pandey & Hasin argue capacity must be considered earlier to get a feasible MPS — [Inderscience](https://inderscience.com/offers.php?id=62253) (search snippet)
- Odoo reorder rule: below Min → replenish up to Max, rounded to a multiple. Example: Max 20, multiple 3, forecast 7 → order 12 — [Odoo 18 Reordering rules](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/warehouses_storage/replenishment/reordering_rules.html). Odoo also has an MPS module — [Odoo apps: mrp_master_production_schedule](https://apps.odoo.com/apps/modules/16.0/mrp_master_production_schedule) (search snippet)

### Inferences
- For a small make-to-order packaging factory, min/max rules on raw materials plus BOM explosion per confirmed sales order (MTO) usually beat full time-phased MRP. Add a daily-capacity check per machine as a simple CRP.

### Gaps
- The current ASCM Dictionary (16th ed.) definitions were not accessible; the APICS wording is from a quoted 10th edition.
- The Odoo lead-time fields (vendor lead time, days to purchase, visibility days) were not covered in the fetched excerpt.

## 6. Controls: roles, segregation of duties, approvals, lock dates, multi-company and multi-currency

### Takeaway
The key controls are: separate the people who order, receive and pay (and who create vendors); approval thresholds on POs and payments; lock dates to freeze closed periods; and an immutable, hash-chained posted ledger.

### Cited Findings
- Segregation of duties: GAO internal-control standards call for splitting key duties. Purchasing, receiving and paying are the classic three — [Eco support article](https://eco.com/support/en/articles/16895985-three-way-matching-po-receipt-and-invoice) (search snippet). If one person orders, receives and approves the invoice, document matching is ineffective — [ConnectBooks glossary](https://www.connectbooks.com/blog-posts/glossary-three-way-match) (search snippet)
- Odoo lock dates: Lock Everything (admin exceptions logged in chatter) and Hard Lock (irreversible) — [Odoo 18 Year-end](https://www.odoo.com/documentation/18.0/applications/finance/accounting/reporting/year_end.html)
- Odoo restricted journals with a hash chain — [Odoo 18 Data inalterability](https://www.odoo.com/documentation/18.0/applications/finance/accounting/reporting/data_inalterability.html)
- Price difference on the vendor bill is posted to a separate Price Difference account ($52 bill vs $50 PO → $2) — [Odoo cheat sheet](https://www.odoo.com/documentation/18.0/applications/finance/accounting/get_started/cheat_sheet.html). In practice this exposes 3-way-match exceptions.

### Inferences
- In a small firm, the owner can approve payments above a threshold and vendor-master changes. Staff who receive goods should not also record vendor bills or payments.

### Gaps
- Multi-company and multi-currency (exchange-difference journal, revaluation) were not researched in this pass; no sources collected.
- Odoo Approvals and ERPNext Workflow docs were not fetched. The Frappe workflow forum post exists but was not read: [Frappe forum workflow](https://discuss.frappe.io/t/workflow-in-frappe-the-document-approval-lifecycle/157477).

## 7. Reporting and BI: standard reports

### Takeaway
Standard reports come from the same ledgers: trial balance, P&L and balance sheet from GL lines; aged AR/AP from unreconciled partner items; stock valuation from valuation layers or the stock ledger. Margin by product or customer joins invoice lines with COGS.

### Cited Findings
- P&L structure: Revenue − COGS = Gross profit; − operating expenses = operating income; ± other income/expenses (interest, depreciation) = net profit. Balance sheet: current and non-current assets and liabilities, plus equity (stock + retained earnings). Assets = Liabilities + Equity. The balance sheet is a point in time; the P&L covers a period — [Odoo cheat sheet](https://www.odoo.com/documentation/18.0/applications/finance/accounting/get_started/cheat_sheet.html)
- Aged receivables and payables, plus the tax report, are part of the closing checklist — [Odoo 18 Year-end](https://www.odoo.com/documentation/18.0/applications/finance/accounting/reporting/year_end.html)
- Stock Valuation report (Date, Qty, Unit value, Total value; "Valuation At Date") — [Odoo 18 Inventory valuation](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/product_management/inventory_valuation/using_inventory_valuation.html)

### Inferences
- Margin by product or customer is only right if COGS is posted per delivery (perpetual). Under periodic stock it can only be estimated.
- Production efficiency (planned vs actual qty/time, scrap %) needs MO consumption and FG moves plus work-center time logs.

### Gaps
- Cash flow statement method (direct vs indirect) and production-efficiency report definitions were not sourced in this pass.
- No official ERPNext financial-report docs were fetched.
