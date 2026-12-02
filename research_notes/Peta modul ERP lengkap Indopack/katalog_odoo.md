# Odoo 18/19 app catalog: logic, integrations, editions, l10n_id, relevance for Indopack

Context: Indopack is a 2-10 person Indonesian business. It buys blank cups and lids, screen-prints them in-house, sells B2B over WhatsApp, and ships by courier.

Main sources used:
- App catalog: [odoo.com/page/all-apps](https://www.odoo.com/page/all-apps)
- Editions page: [odoo.com/page/editions](https://www.odoo.com/page/editions). Its check marks did not render in the fetch, so edition was NOT read from it.
- Docs index: [Odoo 18 applications](https://www.odoo.com/documentation/18.0/applications.html)
- Odoo 19 notes: [Odoo 19 release notes](https://www.odoo.com/odoo-19-release-notes)
- Community code: GitHub `odoo/odoo` addons directory, read via the API for [18.0](https://github.com/odoo/odoo/tree/18.0/addons) and [19.0](https://github.com/odoo/odoo/tree/19.0/addons). 18.0 has 629 entries and 19.0 has 642.

Edition method:
- "Community" means the module folder exists in the public `odoo/odoo/addons` (LGPL) tree.
- "Enterprise" means no such folder exists, so the module ships only in the private enterprise repo.
- This is a code-based cross-check of the editions page.

Doc links below use this base: `https://www.odoo.com/documentation/18.0/applications/...`

## Per app: purpose, core models, key logic, integrations/accounting entries, edition, relevance

### Takeaway
Odoo has about 45-50 user-facing apps on top of one shared data model. The key shared records are:
- `res.partner` (contacts)
- `product.product` and `product.template` (products)
- `account.move` (all invoices, bills and journal entries)
- `stock.move` (every stock movement)
- `mail.thread` (chatter on every record)

Apps "integrate" mainly because they create each other's documents. A sale order creates a delivery and then an invoice. A purchase order creates a receipt and then a bill. A manufacturing order consumes components and produces finished goods. With perpetual valuation, each of these posts journal entries automatically.

For Indopack the high-relevance set is Invoicing/Accounting, Sales, Purchase, Inventory, Manufacturing, Contacts, Discuss, WhatsApp (Enterprise), Spreadsheet/Dashboards and l10n_id + Coretax. Almost everything else rates low or none.

### Cited Findings

**Catalog itself**
- The All Apps page groups apps as follows — [all-apps](https://www.odoo.com/page/all-apps):
  - Website: Website, eCommerce, Blog, Forum, eLearning, Live Chat
  - Sales: CRM, Sales, Point of Sale, Subscriptions, Rental
  - Finance: Accounting, Invoicing, Expenses, Documents, Spreadsheets, Sign, ESG
  - Inventory & Manufacturing: Inventory, Manufacturing, PLM, Purchase, Maintenance, Quality
  - HR: Employees, Recruitment, Time Off, Appraisals, Payroll, Referral, Fleet
  - Marketing: Marketing Automation, Email, SMS, Social, Events, Survey
  - Services: Project, Timesheet, Field Service, Helpdesk, Planning, Appointments
  - Productivity: Discuss, Approvals, IoT, VoIP, Knowledge, AI
  - Customization: Studio
  - The Apps menu also lists WhatsApp and POS Restaurant.
- The editions page adds Payroll under Finance, an Amazon Connector, To-Do and Calendar. It also says "Odoo Community is the core upon which Odoo Enterprise is built." — [editions](https://www.odoo.com/page/editions)
- The docs index also lists these apps — [docs index](https://www.odoo.com/documentation/18.0/applications.html):
  - Barcode, Repairs
  - Frontdesk, Lunch, Members
  - Marketing Card
  - Dashboards, Data Cleaning, To-do, WhatsApp

**Edition evidence from GitHub (18.0/19.0 community addons present)**

These module folders are present in the community tree — [GitHub 18.0](https://github.com/odoo/odoo/tree/18.0/addons), [GitHub 19.0](https://github.com/odoo/odoo/tree/19.0/addons):
- Finance and sales: `account`, `analytic`, `crm`, `sale`, `sale_management`, `sale_stock`, `sale_mrp`, `sale_margin`, `purchase`, `purchase_stock`, `purchase_requisition`, `stock`, `stock_account`, `stock_landed_costs`, `stock_dropshipping`, `stock_picking_batch`, `delivery`, `mrp`, `mrp_account`, `mrp_subcontracting`, `repair`, `maintenance`, `point_of_sale`, `loyalty`
- Websites: `website`, `website_sale`, `website_blog`, `website_forum`, `website_slides` (eLearning), `im_livechat`
- HR: `hr`, `hr_recruitment`, `hr_holidays`, `hr_attendance`, `hr_expense`, `hr_skills`, `hr_timesheet`, `hr_work_entry`, `fleet`, `lunch`
- Marketing: `mass_mailing`, `mass_mailing_sms`, `event`, `survey`, `marketing_card`, `social_media` (links only)
- Services and productivity: `project`, `project_todo`, `mail` (Discuss), `calendar`, `spreadsheet`, `spreadsheet_dashboard`, `base_automation`, `data_recycle`
- Payments: `payment_xendit` (an Indonesian-relevant payment gateway)
- Indonesia: `l10n_id`, `l10n_id_efaktur_coretax`, `l10n_id_pos`
- 18.0 only: `hr_contract`, `membership`
- 19.0 only: `partnership`, `iot_base`, `iot_drivers`, `stock_maintenance`, `pos_repair`, `website_timesheet`

**Edition evidence: Enterprise-only (absent from both community trees)**

These apps have no folder in either community tree — [GitHub 18.0](https://github.com/odoo/odoo/tree/18.0/addons), [GitHub 19.0](https://github.com/odoo/odoo/tree/19.0/addons):
- Full Accounting (`account_accountant`, bank reconciliation widget, financial reports)
- Documents, Sign, Subscriptions (`sale_subscription`), Rental (`sale_renting`)
- PLM (`mrp_plm`), Quality (`quality_control`), Barcode (`stock_barcode`), MPS
- Appraisals, Payroll, Referrals
- Marketing Automation, Social Marketing
- Field Service, Helpdesk, Planning, Appointments
- Approvals, Knowledge, VoIP, Studio, WhatsApp, ESG, Frontdesk

The WhatsApp docs confirm the WhatsApp case directly. They state "WhatsApp is an Odoo Enterprise-only application that does not work in Odoo Community edition" — [WhatsApp doc](https://www.odoo.com/documentation/18.0/applications/productivity/whatsapp.html)

**Inventory valuation / accounting logic (sourced parts)**

All three points below come from the [valuation config doc](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/product_management/inventory_valuation/inventory_valuation_config.html):
- Valuation modes:
  - The default is periodic: "By default, Odoo uses a periodic inventory valuation (also known as manual inventory valuation)".
  - Perpetual (automated) valuation "creates real-time journal entries".
- Costing methods are set per product category: Standard Price, AVCO and FIFO.
- Anglo-Saxon vs Continental:
  - Anglo-Saxon recognizes COGS at sale or delivery.
  - Continental recognizes cost at receipt.

A receipt posts an entry between Stock Interim (Received) and Stock Valuation. "Stock interim is a holding account for money intended to pay vendors for the product" — [using valuation doc](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/product_management/inventory_valuation/using_inventory_valuation.html)

**WhatsApp app logic**

All points below come from the [WhatsApp doc](https://www.odoo.com/documentation/18.0/applications/productivity/whatsapp.html):
- Requirements:
  - A Meta Business account and a Meta developer app with the WhatsApp product.
  - A WhatsApp Business Platform (API) account. Personal accounts and WhatsApp Business App accounts are not compatible.
  - Odoo stores the Phone Number ID, token, App ID and App Secret, and needs webhooks.
- Templates must be pre-approved by Meta. They support variables and are used from:
  - Sales (quotations)
  - POS (receipts and invoices)
  - Events (tickets)
- Conversations open in Discuss:
  - A company-initiated template opens a chat if the customer replies within 15 days.
  - A customer-initiated message opens a channel with the operators.

**Odoo 19 per-app logic hints relevant to the catalog**
- Purchase: alternative RFQs, forecast-based purchasing and RFQs grouped by vendor. The "Done" status was replaced by lock/unlock — [19 notes](https://www.odoo.com/odoo-19-release-notes)
- Manufacturing:
  - Gantt view for MOs, default batch size on BoMs, multiple lots/serials per MO and operation costing.
  - Work center labor cost is used when employees lack an hourly cost, which affects AVCO/FIFO.
  - The BoM manual-consumption option was removed.
  - Source: [19 notes](https://www.odoo.com/odoo-19-release-notes)
- Inventory — [19 notes](https://www.odoo.com/odoo-19-release-notes):
  - Simplified valuation with a closing interface, plus transfer backdating.
  - UoM categories removed, with units and packagings merged.
  - Reordering rules with a 365-day horizon and vendor multiples, plus a Replenish-on-Order (MTO) setting.
  - WhatsApp shipping notifications.
- Accounting — [19 notes](https://www.odoo.com/odoo-19-release-notes):
  - Reworked fiscal positions: tax mappings were removed, and each tax now declares where it applies and what it replaces.
  - Purchase and sales receipts merged into invoices and bills.
  - Duplicate-bill detection, a new Tax Return feature, deferred miscellaneous entries.
  - Light audit trail on by default, and analytic budgets in One App Free.
- Sales: partial and down payments in the portal, Shopee and TikTok integrations, and Gelato print-on-demand — [19 notes](https://www.odoo.com/odoo-19-release-notes)
- POS: global invoice and GoFood/GrabFood integrations — [19 notes](https://www.odoo.com/odoo-19-release-notes)
- Expenses: expense reports removed; individual expenses are now submitted and posted from the list view — [19 notes](https://www.odoo.com/odoo-19-release-notes)

### Compact app table

Notation used in the table:
- Ed = edition (C = Community, E = Enterprise, verified against the GitHub trees above).
- Rel = relevance for Indopack.
- Integration and accounting-entry lines describe standard Odoo behavior from general knowledge, unless a citation in Cited Findings covers them. See Inferences.

**Finance**

| App | Purpose / core models / logic | Integrates with, entries | Ed | Rel | Doc |
|---|---|---|---|---|---|
| Invoicing (`account`) | Customer invoices and vendor bills (`account.move` of type out_invoice/in_invoice), payments (`account.payment`), taxes, journals, chart of accounts. Payment registration reconciles AR/AP. | Sales, Purchase, POS, Expenses, eCommerce all create `account.move`. Invoice: Dr AR / Cr Revenue + Cr VAT Out. Bill: Dr Expense/Stock Interim + Dr VAT In / Cr AP. | C | High | [link](https://www.odoo.com/documentation/18.0/applications/finance/accounting.html) |
| Accounting (`account_accountant`) | Full accounting on top of Invoicing: bank sync and reconciliation widget, P&L, balance sheet, aged reports, lock dates, assets, deferred revenue/expense, budgets, follow-ups. | Consumes every move from all apps. Automated valuation needs the stock accounts here. | E | High (or Invoicing plus a manual GL) | [link](https://www.odoo.com/documentation/18.0/applications/finance/accounting.html) |
| Expenses (`hr_expense`) | Employees log expenses with receipts. Manager approves, then posting creates a journal entry. Reimbursement goes by payment, or the expense is re-invoiced to the customer. In 19 there are no expense reports. | Accounting (Dr Expense / Cr Employee payable or Bank), Sales (re-invoice), Project. | C | Medium (petty cash for ink, screens, courier) | [link](https://www.odoo.com/documentation/18.0/applications/finance/expenses.html) |
| Spreadsheet / Dashboards (`spreadsheet`, `spreadsheet_dashboard`) | Live pivots and charts on any model. Community has the read-only dashboards; editing spreadsheets inside Documents is Enterprise. | Reads all apps; posts no entries. | C (dashboards) / E (editing) | Medium | [link](https://www.odoo.com/documentation/18.0/applications/productivity/spreadsheet.html) |
| Documents | DMS with workspaces. OCR or digitized bills become vendor bills. In 19 a server action creates journal entries from documents. | Accounting, HR, Sign. | E | Low | [link](https://www.odoo.com/documentation/18.0/applications/productivity/documents.html) |
| Sign | E-signature templates and signers, with a certificate of completion. | Sales (signed quotes), HR, Documents. | E | Low | [link](https://www.odoo.com/documentation/18.0/applications/productivity/sign.html) |
| ESG (19) | Carbon footprint and social metrics. | Accounting data. | E | None | [19 notes](https://www.odoo.com/odoo-19-release-notes) |
| Equity (19) | Shares and shareholders, for fiduciaries. | — | E | None | [19 notes](https://www.odoo.com/odoo-19-release-notes) |

**Sales**

| App | Purpose / core models / logic | Integrates with, entries | Ed | Rel | Doc |
|---|---|---|---|---|---|
| CRM (`crm`) | Leads and opportunities (`crm.lead`) in a pipeline with stages, activities, expected revenue, lost reasons. Converts to a quotation. | Sales, Live chat, Website forms, Email/SMS. No entries. | C | Low-Medium (WhatsApp B2B leads) | [link](https://www.odoo.com/documentation/18.0/applications/sales/crm.html) |
| Sales (`sale`, `sale_management`) | Quotation, then sale order (`sale.order`, `sale.order.line`). Pricelists, optional products, down payments, invoicing policy (ordered vs delivered qty). Confirmation triggers routes. | Inventory (delivery picking), Manufacturing (MTO creates an MO), Purchase (MTO/dropship), Invoicing (invoice). The order itself posts no entry. | C | High | [link](https://www.odoo.com/documentation/18.0/applications/sales/sales.html) |
| Point of Sale (`point_of_sale`) | Shop or till sessions (`pos.session`, `pos.order`). The session close posts one summary entry. Has loyalty. | Inventory (pickings), Accounting (Dr Cash/Bank / Cr Sales + VAT on close). `l10n_id_pos` exists. | C | Low (no walk-in shop) | [link](https://www.odoo.com/documentation/18.0/applications/sales/point_of_sale.html) |
| Subscriptions | Recurring sale orders with auto-invoicing, MRR, churn. In 19: prorating and pricelists for recurring products. | Sales, Accounting, Payment. | E | None | [link](https://www.odoo.com/documentation/18.0/applications/sales/subscriptions.html) |
| Rental | Rental orders with pickup/return, late fees, Gantt. | Sales, Inventory, Accounting. | E | None | [link](https://www.odoo.com/documentation/18.0/applications/sales/rental.html) |
| Amazon / Shopee / TikTok connectors (19) | Marketplace order and stock sync. | Sales, Inventory. | E | Low (marketplaces possible later) | [19 notes](https://www.odoo.com/odoo-19-release-notes) |

**Websites**

| App | Purpose / core models / logic | Integrates with, entries | Ed | Rel | Doc |
|---|---|---|---|---|---|
| Website (`website`) | Site builder, forms, SEO. | CRM (forms to leads), all web apps. | C | Low | [all-apps](https://www.odoo.com/page/all-apps) |
| eCommerce (`website_sale`) | Online shop with cart and checkout, creating a `sale.order` plus a payment transaction. In 19: Cash on Delivery for all delivery methods. | Sales, Inventory, Payment (e.g. `payment_xendit`), Accounting. | C | Low (B2B over WhatsApp) | [19 notes](https://www.odoo.com/odoo-19-release-notes) |
| Live Chat (`im_livechat`) | Website chat, chatbots, lead creation. | CRM, Helpdesk, Discuss. | C | Low | [all-apps](https://www.odoo.com/page/all-apps) |
| eLearning (`website_slides`) | Courses, quizzes, certifications. | Website, Sales (paid courses), Surveys. | C | None | [all-apps](https://www.odoo.com/page/all-apps) |
| Blog / Forum | Content and Q&A. | Website. | C | None | [all-apps](https://www.odoo.com/page/all-apps) |

**Supply Chain**

| App | Purpose / core models / logic | Integrates with, entries | Ed | Rel | Doc |
|---|---|---|---|---|---|
| Inventory (`stock`, `stock_account`) | Warehouses and locations, `stock.picking` (receipt/delivery/internal), `stock.move`, `stock.quant`, lots/serials, routes (Buy, Manufacture, MTO, dropship), reorder rules, inventory adjustments, landed costs, batch transfers, delivery carriers (`delivery`). | Sales, Purchase, MRP, POS. With automated valuation: receipt Dr Stock Valuation / Cr Stock Interim Received; delivery Dr Stock Interim Delivered or COGS / Cr Stock Valuation (sourced: receipt accounts). | C | High | [link](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory.html) |
| Manufacturing (`mrp`, `mrp_account`) | BoM (`mrp.bom`: blank cup + ink + screen as components or operations), MO (`mrp.production`) that consumes components and produces finished goods. Work centers/work orders, by-products and scrap, subcontracting. | Inventory (component and finished moves), Sales (MTO), Purchase (component replenish), Accounting (component value Cr Stock / Dr WIP or production, finished Dr Stock; work-center cost through `mrp_account`). | C | High (printing = a 1-step MO turning blank cup into printed cup) | [link](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/manufacturing.html) |
| MPS | Master production schedule with demand forecast. | MRP, Purchase. | E | None | [19 notes](https://www.odoo.com/odoo-19-release-notes) |
| PLM (`mrp_plm`) | Engineering change orders, BoM versions, approvals. | MRP. | E | None-Low (design or artwork versioning is overkill) | [link](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/plm.html) |
| Purchase (`purchase`, `purchase_stock`) | RFQ, then PO (`purchase.order`). Vendor pricelists (`product.supplierinfo`), 3-way match (PO/receipt/bill), purchase agreements/blanket orders (`purchase_requisition`). | Inventory (receipt), Accounting (bill: Dr Stock Interim + VAT In / Cr AP), MRP/Sales (replenishment). | C | High (blank cups, lids, ink) | [link](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/purchase.html) |
| Maintenance (`maintenance`) | Equipment, preventive/corrective requests, calendar. 19 adds `stock_maintenance`. | MRP work centers, HR. | C | Low (screen-print rig) | [link](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/maintenance.html) |
| Quality (`quality_control`) | Quality control points on operations (pass/fail, measure, photo), alerts. | Inventory, MRP. | E | Low (print-defect check can be a simple scrap or reject) | [link](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/quality.html) |
| Barcode (`stock_barcode`) | Mobile scanning for pickings, counts, MO. | Inventory, MRP, Quality. | E (`barcodes` base lib is C) | Low | [link](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/barcode.html) |
| Repairs (`repair`) | Repair orders with parts and operations, under-warranty flag. 19: created from any operation, plus `pos_repair`. | Inventory, Sales, Invoicing. | C | None-Low (product returns go through Inventory returns) | [link](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/repairs.html) |

**Human Resources**

| App | Purpose / core models / logic | Integrates with, entries | Ed | Rel | Doc |
|---|---|---|---|---|---|
| Employees (`hr`) | `hr.employee`, departments, org chart, skills. In 19: employee and contract merged with versioning (`hr_contract` folder gone in 19.0). | All HR apps, Expenses, Timesheets, MRP work orders. | C | Medium (staff list, roles) | [link](https://www.odoo.com/documentation/18.0/applications/hr/employees.html) |
| Recruitment (`hr_recruitment`) | Job positions, applicants pipeline. In 19 a talent pool replaces candidates. | Employees, Surveys, Website. | C | None | [link](https://www.odoo.com/documentation/18.0/applications/hr/recruitment.html) |
| Time Off (`hr_holidays`) | Leave types, allocations, requests, approval. In 19: overlapping and non-uniform leave. | Payroll (work entries), Attendances, Planning. | C | Low-Medium | [link](https://www.odoo.com/documentation/18.0/applications/hr/time_off.html) |
| Attendances (`hr_attendance`) | Check-in/out (kiosk, GPS), overtime. | Payroll, Timesheets. | C | Medium (staff attendance) | [link](https://www.odoo.com/documentation/18.0/applications/hr/attendances.html) |
| Appraisals | Review cycles and goals. | Employees, Surveys. | E | None | [link](https://www.odoo.com/documentation/18.0/applications/hr/appraisals.html) |
| Payroll | Salary structures and rules, payslips. 19 "Pay Runs" post salary journal entries. No Indonesian payroll localization was found in this research. | Accounting (Dr Salary expense / Cr Payable or Bank), Attendances, Time Off. | E | Low (2-10 staff can stay manual) | [link](https://www.odoo.com/documentation/18.0/applications/hr/payroll.html) |
| Fleet (`fleet`) | Vehicles, contracts, fuel/odometer, costs. | Accounting (`account_fleet`), HR. | C | Low (courier is outsourced) | [link](https://www.odoo.com/documentation/18.0/applications/hr/fleet.html) |
| Referrals | Employee referral gamification. | Recruitment. | E | None | [link](https://www.odoo.com/documentation/18.0/applications/hr/referrals.html) |
| Lunch / Frontdesk | Meal orders / visitor check-in. | HR. | C / E | None | [docs index](https://www.odoo.com/documentation/18.0/applications.html) |

**Marketing**

| App | Purpose / core models / logic | Integrates with, entries | Ed | Rel | Doc |
|---|---|---|---|---|---|
| Email Marketing (`mass_mailing`) | Mailing lists, campaigns, A/B tests, UTM. | CRM, Sales, Events. | C | Low | [link](https://www.odoo.com/documentation/18.0/applications/marketing/email_marketing.html) |
| SMS Marketing (`mass_mailing_sms`) | SMS campaigns on IAP credits. | CRM, Contacts. | C | Low | [link](https://www.odoo.com/documentation/18.0/applications/marketing/sms_marketing.html) |
| WhatsApp (`whatsapp`) | Meta-approved templates and two-way chat through Discuss. Sends quotes, receipts, shipping notifications (19). | Sales, POS, Events, Inventory (19), Calendar reminders (19). | E | High (main sales channel) but needs the Meta WhatsApp Business API | [link](https://www.odoo.com/documentation/18.0/applications/productivity/whatsapp.html) |
| Marketing Automation | Workflow campaigns triggered by filters. | Email, SMS, CRM. | E | None | [link](https://www.odoo.com/documentation/18.0/applications/marketing/marketing_automation.html) |
| Social Marketing | Post and schedule to FB/IG/LinkedIn/X/YouTube, inbox. | CRM, Website. | E | Low | [link](https://www.odoo.com/documentation/18.0/applications/marketing/social_marketing.html) |
| Events (`event`) | Events, tickets, registrations, booths. | Sales (paid tickets), Website, WhatsApp. | C | None | [link](https://www.odoo.com/documentation/18.0/applications/marketing/events.html) |
| Surveys (`survey`) | Forms, quizzes, certifications. In 19: lead generation from answers. | CRM, HR, eLearning. | C | Low (customer satisfaction) | [link](https://www.odoo.com/documentation/18.0/applications/marketing/surveys.html) |
| Marketing Card (`marketing_card`) | Personalized share cards. | Events, Marketing. | C | None | [docs index](https://www.odoo.com/documentation/18.0/applications.html) |

**Services**

| App | Purpose / core models / logic | Integrates with, entries | Ed | Rel | Doc |
|---|---|---|---|---|---|
| Project (`project`) | Projects, tasks (`project.task`), stages, Gantt (E). In 19: templates triggered from sale order confirmation. | Sales (service products create tasks), Timesheets, MRP. | C | Low-Medium (could serve as a print-job Kanban, but MRP fits better) | [link](https://www.odoo.com/documentation/18.0/applications/services/project.html) |
| Timesheets (`hr_timesheet`) | Time logged on tasks, giving analytic lines. | Project, Sales (billable time), Payroll. | C | None | [link](https://www.odoo.com/documentation/18.0/applications/services/timesheets.html) |
| Field Service | Onsite tasks, worksheets, materials. | Project, Sales, Inventory. | E | None | [link](https://www.odoo.com/documentation/18.0/applications/services/field_service.html) |
| Helpdesk | Tickets, SLA, teams. Returns, refunds and replacements from tickets. | Sales, Inventory, Accounting (credit note). | E | Low | [link](https://www.odoo.com/documentation/18.0/applications/services/helpdesk.html) |
| Planning | Shift scheduling, Gantt. | Employees, Project, Time Off. | E | Low | [link](https://www.odoo.com/documentation/18.0/applications/services/planning.html) |
| Appointments | Online booking slots. | Calendar, CRM. | E | None | [link](https://www.odoo.com/documentation/18.0/applications/productivity/appointments.html) |

**Productivity**

| App | Purpose / core models / logic | Integrates with, entries | Ed | Rel | Doc |
|---|---|---|---|---|---|
| Discuss (`mail`) | Chat channels, chatter on every record, activities, calls. | Everything; WhatsApp and Live chat land here. | C | High (built-in) | [link](https://www.odoo.com/documentation/18.0/applications/productivity/discuss.html) |
| To-Do (`project_todo`) / Calendar | Personal tasks / meetings. | Discuss, CRM. | C | Medium | [link](https://www.odoo.com/documentation/18.0/applications/productivity/to_do.html) |
| Approvals | Generic approval requests (purchase, payment, leave) with approvers and minimum approvals. | Purchase (creates a PO), Accounting. | E | Low-Medium (owner approves discounts or purchases) | [link](https://www.odoo.com/documentation/18.0/applications/hr/approvals.html) |
| Knowledge | Wiki articles and templates. | All; AI sources (19). | E | Low (SOPs) | [link](https://www.odoo.com/documentation/18.0/applications/productivity/knowledge.html) |
| IoT | IoT box links scales, printers, scanners and payment terminals. In 19 the drivers moved to community (`iot_base`, `iot_drivers`). | POS, MRP, Quality. | E (app) | None | [link](https://www.odoo.com/documentation/18.0/applications/general/iot.html) |
| VoIP / Phone | Softphone through a SIP provider. | CRM, Helpdesk. | E | None | [link](https://www.odoo.com/documentation/18.0/applications/productivity/voip.html) |
| Studio | No-code fields, views, automations, reports. Required for customization on Odoo Online. | All. | E | Medium (if Odoo were adopted) | [link](https://www.odoo.com/documentation/18.0/applications/studio.html) |
| AI (19) | Agents, AI fields, natural-language search, drafting, Livechat AI. | All. | E (via subscription; not verified) | Low | [19 notes](https://www.odoo.com/odoo-19-release-notes) |
| Data Cleaning (`data_recycle`) | Dedupe and recycle rules. | Contacts, Products. | C | Low | [docs index](https://www.odoo.com/documentation/18.0/applications.html) |

### Inferences
- Integration chain for Indopack's flow, as standard Odoo behavior (general knowledge, consistent with the sourced receipt and interim logic):
  1. A Purchase PO for blank cups and lids is confirmed, which creates a Receipt.
  2. Validating the receipt posts Dr Stock Valuation / Cr Stock Interim (Received).
  3. The vendor bill posts Dr Stock Interim (Received) + Dr PPN Masukan / Cr AP.
  4. A Sale Order for printed cups is confirmed. With the MTO + Manufacture route, it creates an MO.
  5. Under the BoM (1 blank cup + ink allowance + lid if bundled), the MO consumes components and produces the finished printed SKU. Value moves from component stock to finished-goods stock, and work-center cost can be added.
  6. The Delivery is created with carrier info. Validating it posts Dr Stock Interim (Delivered)/COGS / Cr Stock Valuation.
  7. The Invoice posts Dr AR / Cr Revenue + Cr PPN Keluaran. Under Anglo-Saxon, COGS is recognized at this point.
  8. The Payment is reconciled with AR.
  - Exact account names per version were not fully verified in the docs: the delivery and MO entries were missing from the fetched pages.
- A 2-10 person company would not use the HR suite (beyond Employees/Attendances), Marketing Automation, Events, eLearning, Subscriptions, Rental, Field Service, Planning, Appointments, PLM, IoT or VoIP.
- WhatsApp in Odoo is Enterprise-only and requires the Meta Cloud API. The free WhatsApp Business phone app cannot connect. This is a real constraint for a business that sells via a normal WhatsApp number.

### Gaps
- Exact debit/credit lines for delivery, MO and Anglo-Saxon COGS in 18 and 19 were not readable in the fetched docs (shown only as images or truncated).
- The editions page check marks did not render. Edition was derived from presence in the GitHub community tree, which is reliable for module code. Some apps split across both editions (e.g. Spreadsheet editing, Gantt views, Barcode).
- Whether the AI app needs an extra fee was not verified.
- No Indonesian payroll localization (`l10n_id_hr_payroll`) was found in community code. The Enterprise repo was not checked.

## Core vs optional apps for a manufacturing/trading SME

### Takeaway
The core set every trading or manufacturing SME needs is the order-to-cash and procure-to-pay chain: Contacts, Sales, Purchase, Inventory, Manufacturing (when converting goods), Invoicing/Accounting and Discuss. All of these except full Accounting are in Community. Everything else is optional.

### Cited Findings
- Sales, Purchase, Inventory, MRP, Invoicing (`account`), Discuss (`mail`) and Contacts are Community modules in both 18.0 and 19.0. The bridge modules `sale_stock`, `sale_mrp`, `purchase_stock`, `stock_account` and `mrp_account` exist, and these are what wire the apps together — [GitHub 18.0](https://github.com/odoo/odoo/tree/18.0/addons), [GitHub 19.0](https://github.com/odoo/odoo/tree/19.0/addons)
- Automated valuation links Inventory to Accounting with real-time entries. Periodic is the default — [valuation config](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/inventory/product_management/inventory_valuation/inventory_valuation_config.html)

### Inferences
- **Core (Indopack):** Contacts, Sales, Purchase, Inventory (with Delivery carriers), Manufacturing (single-step printing BoM), Invoicing plus Accounting reports, l10n_id + Coretax, Discuss, Dashboards.
- **Strong optional:**
  - WhatsApp (E): it is the sales channel.
  - Expenses: petty cash.
  - Attendances/Employees.
  - Studio (E).
  - Approvals (E).
- **Skip:** PLM, Quality, Barcode, MPS, Maintenance (could be useful later), Subscriptions, Rental, POS, eCommerce, the marketing suite, the services suite, Payroll, Recruitment, Appraisals, Referrals, IoT, VoIP.
- **Bridge modules matter more than apps.** `sale_stock` + `sale_mrp` + `purchase_stock` + `stock_account` + `mrp_account` make the "integrated ERP" behavior. The rule to copy for a custom ERP is that each document creates the next document and its journal entry.

### Gaps
- No Odoo source gives an official "SME core set" list. This classification is an inference.

## Indonesian localization (l10n_id, l10n_id_efaktur, Coretax)

### Takeaway
`l10n_id` provides a generic Indonesian chart of accounts (about 114 accounts), PPN taxes at 12% (with luxury and collector variants), and QRIS invoice QR payments. `l10n_id_efaktur_coretax` exports invoices as Coretax XML, applying the DPP 11/12 rule. Odoo does not issue the NSFP: Coretax generates the tax invoice number. In 19.0 the old CSV module `l10n_id_efaktur` is gone from the code. The Odoo 19 doc page still lists it, so the sources conflict.

### Cited Findings
- Modules in 18 — [Odoo 18 ID doc](https://www.odoo.com/documentation/18.0/applications/finance/fiscal_localizations/indonesia.html):
  - `l10n_id` ("default fiscal localization package")
  - `l10n_id_efaktur` ("export invoices as e-Faktur")
  - `l10n_id_efaktur_coretax` ("generation of XML files for the Coretax system")
- `l10n_id` manifest — [manifest 19.0](https://github.com/odoo/odoo/blob/19.0/addons/l10n_id/__manifest__.py):
  - It reads "generic Indonesian chart of accounts" and "tax structure".
  - The author is vitraining.com, the licence is LGPL-3, and it auto-installs with `account`.
- The 19.0 models in `l10n_id` include `qris_transaction.py` and `res_bank.py` — [GitHub l10n_id models](https://github.com/odoo/odoo/tree/19.0/addons/l10n_id/models)
- CoA template has 114 rows — [account.account-id.csv](https://github.com/odoo/odoo/blob/19.0/addons/l10n_id/data/template/account.account-id.csv):
  - e.g. 11110001 Cash, 11120001 Bank, 11210010 Account Receivable, 11210011 AR (PoS)
  - 11210012 VAT Receivable, 11210014 PPh 28A Prepaid, 11210030 VAT Purchase, 11300180 Inventory
- Taxes — [account.tax-id.csv](https://github.com/odoo/odoo/blob/19.0/addons/l10n_id/data/template/account.tax-id.csv):
  - ST4 "Taxable Goods Other Than Luxury Goods" 12% (sale), PT4 12% (purchase)
  - ST3/PT3 Luxury 12%
  - "Sales Tax on Luxury Goods (STLG)" 20%
  - ST5/ST6 12% to collectors
- Coretax module description — [coretax manifest 18.0](https://github.com/odoo/odoo/blob/18.0/addons/l10n_id_efaktur_coretax/__manifest__.py):
  - "As of January 1st 2025, Indonesia is using CoreTax system ... We're changing from CSV files into XML."
  - The DPP rule: "TaxBase (DPP) has to be mulitplied by factor of 11/12 while multiplied to tax of 12% which is resulting to 11%" (typo as in the source).
  - In 18.0 it depends on `l10n_id` and `l10n_id_efaktur`, and auto-installs.
- In 19.0 the coretax manifest depends only on `l10n_id`, is authored by Odoo S.A., and adds `security/ir_rule.xml`. The 19.0 addons tree has `l10n_id`, `l10n_id_efaktur_coretax` and `l10n_id_pos`, and no `l10n_id_efaktur` — [coretax manifest 19.0](https://github.com/odoo/odoo/blob/19.0/addons/l10n_id_efaktur_coretax/__manifest__.py), [GitHub 19.0 addons](https://github.com/odoo/odoo/tree/19.0/addons)
  - This conflicts with the [Odoo 19 ID doc](https://www.odoo.com/documentation/19.0/applications/finance/fiscal_localizations/indonesia.html), which still lists `l10n_id_efaktur`.
- Setup — [Odoo 18 ID doc](https://www.odoo.com/documentation/18.0/applications/finance/fiscal_localizations/indonesia.html):
  - The company NPWP is mandatory ("an e-Faktur cannot be generated from an invoice otherwise").
  - Contacts need Is PKP, NPWP, or NIK when there is no NPWP.
  - Products need an E-Faktur product code (default "000000 - Barang", pre-generated, not editable).
  - UoM categories need an E-Faktur UoM code.
- Workflow — [Odoo 18 ID doc](https://www.odoo.com/documentation/18.0/applications/finance/fiscal_localizations/indonesia.html):
  1. Confirm the invoice.
  2. Under Other Info > Electronic Tax, pick a Kode Transaksi.
  3. Use Actions > Download e-faktur (batch is possible from list view).
  4. Upload the XML to Coretax.
  - "The tax invoice number is generated by the Coretax system, not by Odoo"; a downloaded XML is frozen.
- QRIS — [Odoo 18 ID doc](https://www.odoo.com/documentation/18.0/applications/finance/fiscal_localizations/indonesia.html):
  - The bank account holds the QRIS API Key and Merchant ID.
  - On the invoice, set Payment QR-code = QRIS.
  - "QRIS expires after 30 minutes", so it shows only on the customer portal, not in emailed PDFs.
- `l10n_id_pos` (Indonesia - Point of Sale) depends on `l10n_id` + `point_of_sale` and auto-installs — [l10n_id_pos manifest](https://github.com/odoo/odoo/blob/19.0/addons/l10n_id_pos/__manifest__.py)
- A third-party vendor blog claims e-Faktur is Enterprise and that the Coretax connector is custom. This is contradicted by the LGPL community code above — [ecosire](https://ecosire.com/blog/odoo-indonesia-localization-guide-2026)

### Inferences
- The Indonesian localization is Community (LGPL), so it is free.
- Coretax support is file-based (XML upload), not a direct API link. Users still log in to Coretax to upload and approve.
- There is no e-Bupot/PPh 23 withholding module and no SPT Masa PPN report in the community code reviewed. Only the tax records and accounts exist (e.g. PPh 28A prepaid).

### Gaps
- No Indonesian payroll (BPJS/PPh 21) was found in community code; the Enterprise repo was not inspected.
- Whether Odoo Enterprise has Indonesian tax reports (e.g. a PPN report) was not verified.
- The 19.0 removal of `l10n_id_efaktur` was inferred from an absent folder. Possibly it was merged into coretax; no changelog was found.

## What Odoo 19 changed vs 18

### Takeaway
Odoo 19 was released in September 2025 — [search summary of release](https://www.odoo.com/odoo-19-release-notes). Its biggest changes:
- AI agents and AI fields.
- Simplified inventory valuation and locations, and removal of UoM categories.
- Reworked fiscal positions and taxes.
- Expense reports removed.
- Employee/contract merge.
- New ESG and Equity apps; Membership replaced by Partnership.
- Asian marketplace and food-delivery integrations (Shopee, TikTok, GoFood, GrabFood).

### Cited Findings
All findings in this section come from the [Odoo 19 release notes](https://www.odoo.com/odoo-19-release-notes).
- New apps: Equity and ESG.
- Membership was replaced by Partnership.
- Payroll Batches were renamed Pay Runs.
- Removed:
  - Expense reports
  - The Contacts "Mobile" field
  - The Recruitment candidate system (replaced by a talent pool)
  - The MRP manual-consumption option on BoMs
  - Inventory UoM categories
  - Blocking warnings
  - The Purchase "Done" status (replaced by lock/unlock)
- AI:
  - Agents that learn from documents and perform actions.
  - "Ask AI" natural-language search, AI fields, drafting.
  - AI in server actions and email templates, and a Livechat AI agent.
  - Gemini and ChatGPT 5.0 providers.
- Accounting:
  - Simplified bank reconciliation with partial write-offs.
  - Fiscal-position tax mappings removed.
  - Purchase and sales receipts merged into invoices and bills.
  - Duplicate-bill detection, Tax Return feature, light audit trail by default.
- Inventory:
  - Simplified valuation with a closing interface, and simplified locations.
  - Packages within packages.
  - Reorder rules: 365-day horizon and vendor multiples, plus an MTO setting.
  - Editable on-hand quantity.
  - WhatsApp shipping notifications.
- MRP:
  - Gantt view for MOs, default batch size, and multiple lots per MO.
  - Operation costing, subcontract reception, work-center labor cost in valuation.
  - Shop Floor can close MOs.
- Sales:
  - Shopee and TikTok integrations.
  - Portal partial and down payments.
  - Gelato print-on-demand.
  - Notification to the sales team when invoices are paid.
- POS: global invoice and GoFood/GrabFood integrations.
- Calendar: WhatsApp reminders.
- Sign: WhatsApp sending.
- Time Off: overlapping leaves and non-uniform durations.
- Employees: employee and contract merged with versioning.
- Subscriptions: prorating and pricelists for recurring products.
- Localizations:
  - Highlights cover AU, BE, BR, CO, IN, MX, MY (MyInvois), SA, TR, AE, ES.
  - New localizations: Vietnam, Korea, Cambodia, Sri Lanka and others.
  - No Indonesia-specific item appeared in the fetched release notes text.
- Code evidence for 19.0 — [GitHub 19.0](https://github.com/odoo/odoo/tree/19.0/addons) vs [18.0](https://github.com/odoo/odoo/tree/18.0/addons):
  - New community modules: `partnership`, `iot_base`, `iot_drivers`, `stock_maintenance`, `pos_repair`, `sale_stock_product_expiry`, `html_builder`, `auth_timeout`.
  - Gone from community: `hr_contract`, `membership`, `l10n_id_efaktur`.

### Inferences
- For a new install in late 2026, 19.0 is the sensible baseline. Coretax is cleaner there, and UoM handling is simplified (relevant for cups sold per pcs, per pack or per carton).
- Shopee and TikTok integrations make marketplace expansion possible.
- Odoo's annual cadence suggests version 20 around late 2026. It was not researched, so its existence is unconfirmed.

### Gaps
- Some third-party performance claims (e.g. 40-60% faster list views) were not verified with Odoo and were excluded.
- Whether Odoo 20 was released by November 2026 was not checked.
