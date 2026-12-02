# Checklist modul ERP standar untuk manufaktur/distribusi kecil-menengah (konteks Indopack, Indonesia 2026)

Legend for the requirement ratings (these ratings are my inference from the cited sources, not a vendor's label):
- **MUST** = must-have for a small manufacturer/trader (e.g. a packaging printer/distributor like Indopack)
- **NICE** = nice-to-have, adopt when volume grows
- **ENT** = enterprise only (multi-entity, heavy planning, large plants)

Method note: 16 tool calls. Primary sources reached: ERPNext/Frappe docs, Accurate feature page, Mekari Jurnal manufacturing page, Kledo manufacturing page, ERP Research template preview. SAP Business One official feature page returned HTTP 403 and Microsoft Learn page returned 404, so SAP B1 and Business Central facts come from partner/consultant pages (flagged). HashMicro facts come from its own blog and student theses (low independence).

## Finance (GL, AP, AR, cash/bank, recon, assets, budget, cost centre, multi-currency, tax, close, statements, consolidation)

### Takeaway
Every vendor reviewed treats GL, cash & bank, AR/AP, fixed assets with automatic depreciation, and financial reports as the base package; Indonesian vendors add e-Faktur/e-Meterai links and bank-statement import as standard selling points. Consolidation is the item templates tag as a large-company requirement.

### Cited Findings
- Accurate lists Buku Besar (GL with user activity log), Laporan Keuangan (200+ customizable report types), Kas & Bank (real-time cash flow), Aset Tetap (automatic monthly depreciation) as standard features — [Accurate fitur](https://accurate.id/fitur/)
- Accurate "SmartLink e-Banking" imports bank statements and speeds up reconciliation with smart-pairing; "SmartLink e-Payment" sends invoices with payment links — [Accurate fitur](https://accurate.id/fitur/)
- Accurate "SmartLink Tax" integrates with e-Faktur platforms; "E-Meterai" stamps sales documents. PPh is not mentioned on the feature page — [Accurate fitur](https://accurate.id/fitur/)
- Academic studies of Accurate describe its modules as general ledger, cash/bank, inventory, purchase, sales, fixed assets, plus project and manufacturing modules — [UPB Batam journal (Accurate study)](https://ejournal.upbatam.ac.id/index.php/jab/article/view/9929); [IAIN Kediri journal](https://jurnalfebi.iainkediri.ac.id/index.php/Welfare/article/view/2254)
- Kledo markets fixed-asset management with automatic depreciation and payroll with tax and BPJS; it lists e-Stamp (e-Meterai) as an integration. e-Faktur is not mentioned on its manufacturing page — [Kledo simple manufacturing](https://kledo.com/simple-manufacturing/)
- Mekari Jurnal's manufacturing page lists invoice/faktur, a tax module and Mekari Klikpajak for paying tax; it does not name e-Faktur explicitly — [Jurnal aplikasi manufaktur](https://www.jurnal.id/id/aplikasi-manufaktur/)
- HashMicro claims localization for Indonesian regulation, e.g. generating e-Faktur and calculating PPh 25 — [detik inet on HashMicro](https://inet.detik.com/business/d-8173112/kelebihan-software-erp-hashmicro-bisa-tingkatkan-produktivitas-bisnis) (vendor-sponsored press, low independence)
- ERP Research's sample requirements file rates "Multi-entity consolidation" as Phase 1 Must for its sample (manufacturing mid-market) client — [ERP Research manufacturing template](https://www.erpresearch.com/en-us/manufacturing-erp-requirements-template-rfi-rfp)
- Mekari Jurnal advertises standard costing and variance analysis with automatic COGS (HPP) from BOM — [Jurnal aplikasi manufaktur](https://www.jurnal.id/id/aplikasi-manufaktur/)

### Inferences (checklist)
| Requirement | Rating | Notes |
|---|---|---|
| Chart of accounts, GL, automatic journals from sales/purchase/stock/production | MUST | Base of every vendor above |
| AR: invoice, partial payment, aging, customer statement | MUST | |
| AP: supplier bill, partial payment, aging, due-date reminder | MUST | |
| Cash & bank accounts, transfers, petty cash | MUST | |
| Bank reconciliation (manual matching; statement import) | MUST manual / NICE import | Accurate sells statement import as add-on SmartLink |
| Fixed assets register + automatic monthly depreciation (straight-line, declining) | MUST | Accurate, Kledo both list it |
| Financial statements: P&L, balance sheet, cash flow, trial balance | MUST | |
| Period close / lock date (block back-dated edits) | MUST | Inference; not found as a named feature in sources this run |
| Tax: PPN output/input, faktur numbering, export for e-Faktur/Coretax | MUST if PKP | See Gaps on Coretax |
| PPh 21 (payroll), PPh 23 withholding on services | MUST if relevant | HashMicro cites PPh 25 |
| e-Meterai on documents | NICE | Accurate, Kledo list it |
| Cost centres / analytic tags (per product line, per machine) | NICE | |
| Budget vs actual | NICE | Not on Accurate feature page |
| Multi-currency | NICE (MUST only if importing) | Not on Accurate feature page |
| Standard costing + variance | NICE | Jurnal ERP tier |
| Multi-entity consolidation | ENT | Only relevant with several legal entities |

### Gaps
- Could not verify in this run the 2025 move from e-Faktur desktop to DJP Coretax and the current PPN rate mechanics (12% rate, DPP 11/12). Needs a DJP/pajak.go.id source.
- No vendor page reviewed names "period close/lock" explicitly.

## Supply chain (purchasing, inventory, warehouse ops, returns)

### Takeaway
Multi-warehouse stock, stock opname, purchase order through payment, batch/serial tracking and barcode are marketed as standard by Indonesian SME vendors; bin-level locations and fulfillment workflows appear in higher tiers (Jurnal ERP).

### Cited Findings
- Accurate: Pembelian covers purchase order through payment; Persediaan supports stock opname across all warehouse locations; serial/batch and UoM not mentioned on the page — [Accurate fitur](https://accurate.id/fitur/)
- Mekari Jurnal: multi-warehouse tracking of raw materials, WIP and finished goods across warehouses/branches; row/rack/bin placement; barcode scan; batch number, serial number, expiry date and product variants — [Jurnal aplikasi manufaktur](https://www.jurnal.id/id/aplikasi-manufaktur/)
- Jurnal case study: PT Modiva International reports shipping errors cut to 0% and warehouse recording 2x faster with the fulfillment feature (vendor case study) — [Jurnal studi kasus Modiva](https://wp-stg.jurnal.id/id/studi-kasus/pt-modiva-international-minimalkan-kesalahan-pengiriman-dengan-mekari-jurnal/)
- Kledo inventory tracks stock across warehouses — [Kledo simple manufacturing](https://kledo.com/simple-manufacturing/)
- ERP Research sample rates "Lot & serial tracking" as Phase 1 Must — [ERP Research manufacturing template](https://www.erpresearch.com/en-us/manufacturing-erp-requirements-template-rfi-rfp)
- Distribution requirement lists emphasise warehouse management, bin locations and stock expiry dates — [Leveragetech ERP checklist](https://leveragetech.com.au/tag/erp-checklist) (seen via search snippet only)

### Inferences (checklist)
| Requirement | Rating | Notes |
|---|---|---|
| Item master with SKU, category, variants (size/colour/material) | MUST | |
| UoM conversion (e.g. pcs / pack / dus / ball) | MUST | Packaging sells in packs and cartons |
| Multi-warehouse (raw material, WIP, finished goods) | MUST | |
| Stock card / movement ledger per item per warehouse | MUST | |
| Stock opname / cycle count with adjustment journal | MUST | |
| Reorder point / minimum stock alert | MUST | |
| Valuation: moving average (FIFO optional) | MUST average / NICE FIFO | SAP B1 tracks moving average cost ([Vision33 SAP B1 for Manufacturing](https://www.vision33.com/hubfs/SAP%20Business%20One%20for%20Manufacturing.pdf?hsLang=en), via search snippet) |
| Purchase order -> goods receipt -> supplier bill -> payment | MUST | Accurate: PO through payment |
| PO approval by amount | NICE (MUST once staff buy) | Jurnal: multi-level approval |
| Purchase requisition, RFQ / supplier quote comparison | NICE | |
| Supplier evaluation (on-time, reject rate) | NICE | |
| Batch / lot tracking | NICE (MUST for food-contact packaging traceability) | |
| Serial numbers | ENT/not relevant | |
| Bin / rack locations | NICE | Jurnal ERP |
| Picking list, packing, delivery note (surat jalan) | MUST surat jalan / NICE picking | |
| Barcode / QR scan | NICE | |
| Sales return (retur penjualan) with stock + credit note | MUST | |
| Purchase return (retur pembelian) with debit note | MUST | |
| Formal RMA workflow | NICE | |

### Gaps
- Leveragetech, Vision33 and TechTarget templates were not opened; contents rely on search snippets.

## Manufacturing (BOM, routing, MRP, production orders, shop floor, scrap, QC, maintenance, subcontracting, job costing)

### Takeaway
SME-level standard = BOM + production order (work order) + material consumption + cost roll-up to finished goods + production report. Routings/work centres, MRP and capacity planning sit in higher tiers (Jurnal ERP, Business Central Premium, SAP B1). ERPNext includes workstation, job card, production plan, work order and quality inspection in its core manufacturing module.

### Cited Findings
- ERPNext manufacturing module docs cover Bill of Materials, Workstation, Job Card, Production Planning, Work Order, and Quality Inspection — [ERPNext/Frappe Manufacturing docs](https://docs.frappe.io/erpnext/user/manual/en/manufacturing) (the landing page did not itself mention multi-level BOM, variants, routing, subcontracting or scrap; those need sub-pages)
- Kledo: records each production stage from raw materials to finished goods with cost components; raw-to-finished conversion with cost breakdown; production orders; production reports — [Kledo simple manufacturing](https://kledo.com/simple-manufacturing/)
- Mekari Jurnal: custom BOM, work orders with assembly and disassembly, routing for multi-stage production, automatic HPP from BOM, variance analysis, standard costing — [Jurnal aplikasi manufaktur](https://www.jurnal.id/id/aplikasi-manufaktur/)
- Accurate: Manufaktur module records production from start to finish (no further detail on page) — [Accurate fitur](https://accurate.id/fitur/)
- HashMicro manufacturing: material list management, ordering, delivery, purchase invoices, production inventory monitoring; claims reduced machine downtime; has a Cutting sub-module (Cutting Order, Cutting Plan) — [HashMicro blog](https://www.hashmicro.com/id/blog/empat-alasan-bisnis-harus-menggunakan-manufacturing-system-hashmicro/); [UMN thesis on Cutting Plan](https://kc.umn.ac.id/id/eprint/24588/)
- SAP Business One supports standard, phantom, sales, assembly and template BOMs; a production BOM is required for MRP runs and standard production orders — [Praxis Info Solutions](https://praxisinfosolutions.com/blog/types-of-bill-of-materials-in-sap-business-one/); [Vision33 blog](https://blog.vision33.com/4-bills-of-material-types-in-sap-business-one) (partners)
- SAP B1 MRP computes gross requirements from inventory, sales orders, purchase orders, production orders and forecasts; sales orders can trigger production orders and purchasing acts on MRP recommendations — [CloudFactory SAP B1 Production & MRP](https://cloudfactory.co/solutions/sap-business-one/production-and-mrp); [SAP Learning course](https://learning.sap.com/courses/managing-logistics-in-sap-business-one/running-the-production-and-mrp-processes)
- Business Central: most partners say production orders, routings, work centres and capacity need the Premium licence, and all full users in a tenant must hold the same tier — [ArcherPoint](https://archerpoint.com/manufacturing-microsoft-dynamics-365-business-central-choose-between-premium-and-essential-licensing/); [Alphavima](https://alphavima.com/blog/business-central-essentials-vs-premium/). Contradicted by [Dynamics Square](https://www.dynamicssquare.com/blog/dynamics-365-business-central-essentials-vs-premium) which lists production orders under Essentials. Unresolved; Microsoft's own page was not reachable (404).
- Business Central price points cited by partners: Essentials about USD 70/user/month, Premium from about USD 100/user/month — [Dynamics Square](https://www.dynamicssquare.com/blog/dynamics-365-business-central-essentials-vs-premium); [Logan Consulting](https://www.loganconsulting.com/?p=15300)
- ERP Research sample rates "MRP: demand-driven planning" as Phase 2 Should, not Phase 1 — [ERP Research manufacturing template](https://www.erpresearch.com/en-us/manufacturing-erp-requirements-template-rfi-rfp)

### Inferences (checklist)
| Requirement | Rating | Notes |
|---|---|---|
| BOM single-level (bahan + ongkos per unit) | MUST | Every vendor |
| Multi-level BOM (sub-assembly, e.g. printed sheet -> box) | NICE | |
| BOM per variant / template BOM | NICE | SAP B1 template BOM, Jurnal variants |
| Production order / SPK with planned vs actual material | MUST | Kledo, Jurnal, ERPNext |
| Material issue + finished goods receipt with automatic journal to WIP/HPP | MUST | |
| Production cost roll-up (material + labour + overhead) | MUST | Kledo cost components |
| Scrap / reject recording per order (quantity + cost) | MUST | Printing produces misprints |
| Production report (output, yield, reject %) | MUST | Kledo production report |
| Work centres / workstations (screen-printing machine, cutting, sealing) | NICE | ERPNext Workstation |
| Routing / multi-stage operations | NICE | Jurnal ERP, BC Premium |
| Job card / shop-floor time per operator | NICE | ERPNext Job Card |
| Quality inspection at receipt and final output | NICE (MUST if customer demands QC records) | ERPNext Quality Inspection |
| Make-to-order: sales order creates production order | MUST for custom-print packaging | SAP B1 pattern |
| MRP (net requirement -> suggested PO/production) | NICE | Phase 2 in ERP Research sample |
| Capacity planning / finite scheduling | ENT | |
| Preventive maintenance for machines (schedule, log, downtime) | NICE | HashMicro claims downtime reduction; not in Accurate/Kledo pages |
| Subcontracting (send material to outside printer, receive finished) | NICE | |
| Job costing per customer order | NICE (MUST if pricing per custom job) | |
| Standard cost + variance | ENT for small shop | |

### Gaps
- ERPNext sub-pages for multi-level BOM, subcontracting, scrap and downtime not fetched; known to exist in ERPNext but not verified here.
- No Indonesian SME vendor page reviewed lists machine maintenance as a standard feature.

## Sales & CRM (leads, quotation, price lists, SO, credit control, delivery, invoicing, commissions, portal, marketing)

### Takeaway
Quotation -> sales order -> delivery -> invoice is standard everywhere; Indonesian vendors add marketplace/e-commerce sync and reseller portals. CRM leads, commissions and marketing are add-ons or higher tiers.

### Cited Findings
- Accurate Penjualan: quotations, invoices, delivery; "Trade Portal (BETA)" order management for resellers/agents; "SmartLink e-Commerce" imports marketplace sales and records shipping and service fees — [Accurate fitur](https://accurate.id/fitur/)
- Mekari Jurnal: POS and marketplace sync, Open API, webhooks — [Jurnal aplikasi manufaktur](https://www.jurnal.id/id/aplikasi-manufaktur/)
- Kledo Omnichannel System unifies marketplace sales — [Kledo simple manufacturing](https://kledo.com/simple-manufacturing/)
- ERP Research sample rates "CRM: quote-to-cash handoff" as Future / Could — [ERP Research manufacturing template](https://www.erpresearch.com/en-us/manufacturing-erp-requirements-template-rfi-rfp)
- HashMicro sells CRM as a separate integrated module — [detik inet on HashMicro](https://inet.detik.com/business/d-8173112/kelebihan-software-erp-hashmicro-bisa-tingkatkan-produktivitas-bisnis)

### Inferences (checklist)
| Requirement | Rating | Notes |
|---|---|---|
| Customer master with tier/price group, credit limit, payment terms | MUST | |
| Quotation (penawaran) convertible to SO | MUST | |
| Price lists per customer tier, quantity breaks, MOQ | MUST | |
| Discount rules + approval below margin floor | MUST | |
| Sales order with deposit/DP | MUST | |
| Credit control: block SO/delivery over limit or overdue | MUST | |
| Delivery note + partial delivery | MUST | |
| Sales invoice + faktur pajak | MUST | |
| Sales commissions | NICE | |
| Leads / pipeline | NICE | ERP Research: Could |
| Marketplace sync (Tokopedia/Shopee) | NICE | Accurate, Jurnal, Kledo sell it |
| Customer/reseller portal | NICE | Accurate Trade Portal beta |
| Email/WA campaigns | ENT/NICE | |

### Gaps
- No source fetched on WhatsApp Business API invoicing as a standard SME ERP feature beyond Kledo listing a "WhatsApp API" tool.

## HR (employee records, attendance, leave, payroll, loans, tax and social security)

### Takeaway
Indonesian SME vendors bundle or sell payroll with PPh 21 and BPJS as a key localized module; Accurate's core feature page has only employee/branch records.

### Cited Findings
- Kledo payroll automates salary, tax and BPJS — [Kledo simple manufacturing](https://kledo.com/simple-manufacturing/)
- Accurate's feature page has no payroll; its Perusahaan module covers employee and branch management only — [Accurate fitur](https://accurate.id/fitur/)
- HashMicro lists HRM as an integrated module — [detik inet on HashMicro](https://inet.detik.com/business/d-8173112/kelebihan-software-erp-hashmicro-bisa-tingkatkan-produktivitas-bisnis)
- ERP Research's manufacturing template covers HR as one of its modules (per search snippet) — [ERP Research](https://www.erpresearch.com/en-us/manufacturing-erp-requirements-template-rfi-rfp)

### Inferences (checklist)
| Requirement | Rating | Notes |
|---|---|---|
| Employee records, role, wage type (daily/monthly/piece-rate) | MUST | |
| Attendance (clock-in, GPS/selfie optional) | MUST basic / NICE GPS | |
| Leave and permits | NICE | |
| Payroll run with allowances, overtime, deductions | MUST | |
| Piece-rate / per-output pay linked to production | NICE (MUST if borongan) | |
| Kasbon / loans with installment deduction | MUST | Common in Indonesian SMEs |
| PPh 21 calculation (TER method since 2024) and BPJS Kesehatan/Ketenagakerjaan | MUST if formal payroll | TER claim unverified here |
| Payslip distribution | NICE | |
| Recruitment, appraisal, training | ENT | |

### Gaps
- PPh 21 TER (PP 58/2023) and BPJS rate details not fetched in this run.

## Cross-cutting (roles, approvals, audit log, attachments, notifications, reporting, mobile/offline, integrations, import/export, backup)

### Takeaway
Roles + approval chains + audit trail + mobile app + bank/marketplace/tax integrations are what Indonesian SME vendors market; offline mode is rarely marketed.

### Cited Findings
- Mekari Jurnal: custom roles, multi-level approval, audit trail, per-user activity history, Open API, webhooks, custom workflow — [Jurnal aplikasi manufaktur](https://www.jurnal.id/id/aplikasi-manufaktur/)
- Accurate GL keeps a user activity log; Accurate Online is cloud (no server) and has an Android app — [Accurate fitur](https://accurate.id/fitur/); [UHAMKA Solma journal](https://journal.uhamka.ac.id/index.php/solma/article/view/5627)
- Accurate integrations: e-Banking, e-Payment, e-Commerce, Tax, POS — [Accurate fitur](https://accurate.id/fitur/)
- Kledo lists e-Stamp and WhatsApp API tools — [Kledo simple manufacturing](https://kledo.com/simple-manufacturing/)
- HashMicro modules are customizable and integrated across accounting, sales, CRM, HRM, inventory, manufacturing, purchasing; claims 40+ modules for 15+ industries — [UMN thesis BAB I](https://kc.umn.ac.id/id/eprint/24588/2/BAB_I.pdf); [HashMicro produk](https://hashmicro.com/id/produk-erp)
- Studies of Accurate in UMKM report under-use due to feature complexity and owner understanding — [IAIN Kediri journal](https://jurnalfebi.iainkediri.ac.id/index.php/Welfare/article/view/2254); [UPB Batam journal](https://ejournal.upbatam.ac.id/index.php/jab/article/view/9929)

### Inferences (checklist)
| Requirement | Rating | Notes |
|---|---|---|
| Role-based permissions (owner, admin, gudang, produksi, sales, kasir) | MUST | |
| Approval rules (discount, PO amount, cancel, payment) | MUST | |
| Audit log (who changed what, when) | MUST | |
| Document attachments (proof of transfer, PO from customer, design files) | MUST | |
| Notifications (due invoice, low stock, approval pending) | MUST | |
| Dashboards: sales, cash, stock, production KPIs | MUST | |
| Mobile app for field/warehouse | MUST in Indonesia | Accurate Android, Jurnal mobile |
| Offline mode | NICE | Not marketed by vendors reviewed |
| Bank statement import / payment links | NICE | Accurate SmartLink |
| Marketplace sync | NICE | |
| WhatsApp send of invoice/notification | NICE | Kledo WhatsApp API |
| e-Faktur / Coretax export | MUST if PKP | |
| Excel/CSV import and export of masters and transactions | MUST | |
| Automatic backup + restore | MUST | Cloud vendors handle it |
| Open API / webhooks | NICE | Jurnal |
| Multi-branch / multi-company | ENT | |
| Simplicity / training (adoption risk) | MUST | UMKM studies show complexity is the main failure |

### Gaps
- Backup/restore policies of Accurate/Jurnal/Kledo not verified.

## What Indonesian SME ERPs market as standard for "UMKM manufaktur/distribusi"

### Takeaway
Common denominator across Accurate, Jurnal and Kledo: accounting core + multi-warehouse inventory + sales/purchase cycle + simple manufacturing (BOM/production order/cost) + fixed assets + tax/e-Meterai link + marketplace sync + mobile. Jurnal's ERP tier adds routing, bin locations, batch/expiry, standard costing and approval workflows. HashMicro positions as fully customized ERP with Indonesian tax localization.

### Cited Findings
- Accurate: GL, financial reports, cash & bank, fixed assets, inventory with stock opname, manufacturing, sales, purchasing, SmartLink integrations (bank, payment, e-commerce, tax), e-Meterai, POS — [Accurate fitur](https://accurate.id/fitur/)
- Jurnal (manufacturing/ERP): BOM, work order, assembly/disassembly, routing, HPP/standard costing, multi-warehouse, bin, barcode, batch/serial/expiry, roles, approvals, audit, API, marketplace/POS — [Jurnal aplikasi manufaktur](https://www.jurnal.id/id/aplikasi-manufaktur/). Page shows the ERP plan "mulai dari Rp2.999 juta/bulan", which looks like a typo; price unverified.
- Kledo: production stages, raw-to-finished conversion with cost, production orders and reports, payroll with tax/BPJS, fixed assets, multi-warehouse, omnichannel, e-Stamp — [Kledo simple manufacturing](https://kledo.com/simple-manufacturing/)
- Kledo plan prices reported by a third party: Pro about Rp246.000, Elite about Rp430.615, Champion about Rp615.231 per month; may be outdated — [Software Finder on Kledo](https://softwarefinder.com/enterprise-resource-planning-software/kledo)
- HashMicro: e-Faktur, PPh 25, 40+ modules, Cutting sub-module, machine downtime claims — [detik inet](https://inet.detik.com/business/d-8173112/kelebihan-software-erp-hashmicro-bisa-tingkatkan-produktivitas-bisnis); [HashMicro blog](https://www.hashmicro.com/id/blog/empat-alasan-bisnis-harus-menggunakan-manufacturing-system-hashmicro/)

### Inferences
- For a small screen-printing packaging maker/trader, the Indonesian "standard" set maps to the MUST items above; routing, MRP, QC, maintenance and subcontracting are the upgrade path, matching how Jurnal ERP and BC Premium gate them.
- Features where Indonesian vendors go beyond global SME ERPs: e-Meterai, e-Faktur link, BPJS/PPh 21 payroll, marketplace sync, WhatsApp. Global vendors (ERPNext, SAP B1, BC) go deeper on MRP, routing and QC.

### Gaps
- No independent (non-vendor) comparison of Accurate vs Jurnal vs Kledo features found.
- Per-plan feature gating for Accurate and Kledo (which tier includes manufacturing) not verified.
- SAP Business One official feature page blocked (403); Microsoft Learn BC page 404; both covered only through partners.
- Panorama Consulting / TEC requirement templates not reached.
