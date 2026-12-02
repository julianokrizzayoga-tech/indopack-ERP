# CRM fundamentals for a micro B2B packaging maker/distributor selling via WhatsApp (Indopack)

Context: audit section 14b (`docs/AUDIT_INTEGRASI_ODOO_2026-11.md`) says the app already has tiered dunning (Pengingat, Lewat tempo, Tagihan tegas, Eskalasi Owner), per-role follow-up tasks, credit limit, WA chat templates, customer prices and activity history. Open items: C1 (dunning queue balance = total − payments only, ignores credit/retur; credit limit uses a different `remainingAmount` formula), C2 (no `dueDate` means due = delivery date, tempo 0), C3 (no lead/quotation pipeline, no RFM, no "stopped ordering" list).

Source quality note: most RFM, churn, dunning and credit-limit thresholds come from vendor/practitioner blogs, not standards or research. Treat numbers as rules of thumb. Meta/WhatsApp, Odoo and ERPNext items are primary docs.

## 1. RFM segmentation for B2B repeat buyers

### Takeaway
Compute R = days since last delivered/approved order, F = order count in a window (e.g. 12 months), M = net revenue in that window; score 1-5 each. Quintiles are the standard, but with a small customer base (tens to low hundreds) fixed bands tied to the business's reorder cycle are easier to explain and more stable. A few segments (Champions, Loyal, New, At risk, Lost) are enough.

### Cited Findings
- Standard method: each customer gets a 1-5 score per dimension; each dimension is split into quintiles computed from the customer base, top quintile = 5. Quintile scoring keeps thresholds relative to your own base; a log-transform of monetary is suggested when revenue is right-skewed — [MetricGate RFM docs](https://metricgate.com/docs/rfm-segmentation/); [count.co RFM](https://count.co/metric/rfm-segmentation); [useamp RFM](https://useamp.com/blog/rfm-analysis/)
- Common 11-segment scheme (Champions, Loyal Customers, Potential Loyalist, New Customers, Promising, Need Attention, About to Sleep, At Risk, Cannot Lose Them, Hibernating, Lost), but exact rules are not standardized across sources — [MetricGate blog](https://metricgate.com/blogs/rfm-segmentation-for-marketing/); [ecosire RFM](https://ecosire.com/blog/customer-rfm-analysis-segmentation-ltv)
- Champions: R, F, M all in top two quintiles (one definition). Benchmarks differ: Champions + Loyal = 15-25% of base vs Champions alone = top 5-15% — [vellir](https://vellir.tech/blog/rfm-analysis-for-shopify); [easyinsights](https://easyinsights.ai/blog/what-is-rfm-segmentation-how-to-analyse-it/)
- At Risk definitions conflict: "low recency but historically high F and M" (common) vs "low on all dimensions" (closer to Lost) — [useamp](https://useamp.com/blog/rfm-analysis/); contradicted by [exchangesolutions glossary](https://exchangesolutions.com/glossary/rfm-analysis/)
- Advice: reward Champions with recognition rather than discounts (discounts erode margin); win-back nudges for At Risk; recompute segments regularly and watch movement between segments (Champions to At Risk = early churn warning) — [useamp](https://useamp.com/blog/rfm-analysis/); [emplicit](https://emplicit.co/rfm-analysis-boosts-customer-lifetime-value/)
- B2B: G2 recommends RFM for B2B product sellers and says keep 2-3 cohorts max, only separating very different customer types, because RFM compares customers against each other — [G2 Learn: RFM for B2B](https://learn.g2.com/rfm-analysis)
- Weighting: for high-value, low-frequency purchases emphasize R and M; for retail emphasize R and F (vendor opinion, not validated) — [CleverTap](https://clevertap.com/blog/rfm-analysis/)
- Academic: B2B RFM is under-covered in literature; a Springer paper applies/extends RFM to OEM industrial service customers — [Springer, J. Manag. Control, doi 10.1007/s10997-018-9447-3](https://link.springer.com/doi/10.1007/s10997-018-9447-3)
- R and M are on different scales (days vs currency); normalize before combining — [Zoho CRM segmentation PDF](https://www.zoho.jp/sites/zweb/images/crm/segment-customers.pdf)

### Inferences
- For Indopack (likely < 200 active customers), quintiles over a tiny base produce jumpy scores; recommend fixed bands, re-evaluated yearly. Example bands (inference, to be tuned on real data):
  - R: 5 = ≤ 30 d, 4 = 31-60, 3 = 61-90, 2 = 91-180, 1 = > 180 (days since last order).
  - F (12 months): 5 = ≥ 12 orders, 4 = 6-11, 3 = 3-5, 2 = 2, 1 = 1.
  - M (12 months, net of retur/credit): quintiles of the actual base are fine here, or rupiah bands set by owner.
- Minimal segments an ERP can implement with simple rules:
  - Baru (New): first order ≤ 60 d ago and F = 1.
  - Champions: R ≥ 4 and F ≥ 4 and M ≥ 4.
  - Loyal: F ≥ 4, R ≥ 3.
  - At risk (Perlu dihubungi): F ≥ 3 or M ≥ 4, and R ≤ 2 — better: overdue vs own reorder interval (section 2).
  - Lost (Tidak aktif): R = 1 (> 180 d), or > 3x own interval.
- Use M net of credit notes/retur and exclude cancelled orders, otherwise the same C1 double-formula problem reappears.
- Custom-printed cups have a reorder cycle driven by stock consumption, so recency relative to each customer's own interval (section 2) is more useful than absolute recency.

### Gaps
- No research found validating specific RFM weights or bands for B2B packaging/distribution; numbers above are inferences.
- No Indonesian-language primary source on RFM for UMKM found in this pass.

## 2. Churn / inactivity detection for B2B reorder businesses

### Takeaway
Per customer, compute the typical gap between orders (median of inter-order intervals over the last 12 months); flag when days since last order > 2x that median, with a minimum order count and a revenue floor. This is a convention used by ERP analytics vendors, not a validated standard.

### Cited Findings
- Rule in vendor docs: median inter-order interval over last 365 days; flag when days-since-last-order > 2x median AND trailing-12-month revenue > a configurable floor (USD 5,000 example) — [Vortex IQ: B2B accounts gone quiet (search snippet; full page fetch did not show the rule)](https://docs.vortexiq.ai/nerve-centre/kpi-cards/adobe-commerce/b2b-accounts-gone-quiet)
- Same 2x rule for ERP customers: `days_since_last_order > 2 × historical_avg_order_interval` AND 12M revenue > USD 100K — [Vortex IQ: Oracle ERP churn signals](https://docs.vortexiq.ai/nerve-centre/kpi-cards/oracle-erp/customer-churn-signals)
- Worked example: customer who orders every 30 d and is at 90 d = 3x cycle = high risk — [ic-htw CLV notes](https://ic-htw.github.io/home/lv/dsml/zzz/q-clv05.html)
- Cadence modelling needs a stable inter-order interval; irregular buyers create noisy alerts — [Vortex IQ churn risk](https://docs.vortexiq.ai/nerve-centre/kpi-cards/adobe-commerce/customer-churn-risk.md)
- Rank alerts by lifetime value rather than a flat list — [marmeto at-risk customers](https://marmeto.com/blogs/elevate/at-risk-customers)
- Other signals: drop in quantity vs last 3 POs, missed reorders; ML on frequency/regularity/volume changes — [factualminds B2B reorder playbook](https://www.factualminds.com/examples/architecture-blog-2026/ecommerce-ai-agents-series/b2b-reorder-attention-playbook.md); [Satalia](https://satalia.com/?p=16667)

### Inferences
- Implementable rule for Indopack:
  - Need ≥ 3 delivered orders (≥ 2 intervals) to compute `intervalNormal` = median gap in days, last 12 months. Fewer orders: fall back to a global default (e.g. 60 d) or owner setting.
  - `rasio = hariSejakOrderTerakhir / intervalNormal`.
  - 1.5x: "Waktunya order ulang" (soft nudge task to sales: chat customer).
  - 2x: "Berisiko berhenti" (task to owner/sales).
  - 3x or > 180 d: "Tidak aktif" (lost list; win-back).
  - Floor: ignore customers below a 12-month revenue floor set by owner to keep the list short.
- Clamp `intervalNormal` with a minimum (e.g. 14 d) so weekly buyers do not alert after a 2-week holiday such as Lebaran; consider pausing alerts during known seasonal closures.
- This also satisfies audit C3's suggested "customer lama yang tidak order > N hari" list: a static N is the fallback when the interval is unknown.
- Surface alerts as tasks in the existing per-role follow-up/activity system (not a new module).

### Gaps
- No academic validation found for the 2x multiplier; it is a vendor convention.
- No data on typical reorder intervals for café packaging buyers in Indonesia.

## 3. Lead → quotation → order pipeline for a 2-5 person WA team

### Takeaway
A full CRM pipeline (stages, probability, forecasting) is overkill for 2-5 people selling via WA. A minimal version is worth it: quotation status (Draft / Terkirim / Diterima / Kalah / Kedaluwarsa), lost reason picklist, optional lead source, and a follow-up date. Odoo's own lost-reason model is simple and optional.

### Cited Findings
- Odoo: mark opportunity Lost via a button, pick or create a lost reason (managed under CRM > Configuration > Lost Reasons), optional closing note; lost records can be restored; reporting is by filtering on Lost and on specific reasons, plus Pipeline Analysis. Filling a reason is optional but recommended for reporting. No default reasons listed in docs — [Odoo 18 docs: Lost opportunities](https://www.odoo.com/documentation/18.0/applications/sales/crm/pipeline/lost_opportunities.html)
- Odoo payment follow-up levels can auto-schedule an activity with a responsible user, type and summary — shows the "activity = task with due date" pattern used across Odoo modules — [Odoo 18 docs: Follow-up on invoices](https://www.odoo.com/documentation/18.0/applications/finance/accounting/payments/follow_up.html)
- WhatsApp 24-hour customer service window: replies without templates are allowed within 24 h of the customer's last message; outside it only approved templates — [WhatsApp Business Messaging Policy (ID)](https://whatsappbusiness.com/id/policy/)

### Inferences
- Since the audit says draft invoice already acts as a quotation, the minimal change is: add `statusPenawaran`, `alasanKalah` (picklist: harga, MOQ terlalu besar, waktu produksi, desain/cetak, pilih supplier lain, tidak ada kabar), `sumber` (WA langsung, referral, Instagram, katalog web, repeat), `berlakuSampai` (validity, e.g. 14 d), and a follow-up task when Terkirim and no answer after N days.
- "Tidak ada kabar" (ghosted) will likely be the largest lost reason for WA sales; auto-expire quotations after validity date into Kedaluwarsa.
- Win rate = Diterima / (Diterima + Kalah + Kedaluwarsa), per source and per reason: the only pipeline metrics worth a dashboard at this size.
- Keep lead records optional: a "calon customer" is just a customer record with no orders yet, which avoids a separate lead table.

### Gaps
- No source found quantifying CRM pipeline ROI for micro teams; recommendation is reasoning, not evidence.
- No HubSpot/Salesforce small-team guidance fetched in this pass.

## 4. Payment follow-up (dunning): levels, timing, payment terms, credit notes

### Takeaway
Base the schedule on each invoice's due date (= invoice/delivery date + customer's term). Common cadence: gentle reminder 1-7 days before due, then roughly +1-7, +14, +30 days overdue, then final notice/escalation. Balance to collect must be net of payments, credit notes and returns, using one shared formula.

### Cited Findings
- Odoo follow-up levels: each level has a number of days relative to due date; negative = before due date ("Set a negative number of days to send a reminder before the invoice due date"); actions per level: email, letter, SMS, auto-scheduled activity; per-customer Automatic or Manual reminders; next reminder date set after processing; filter "Overdue Invoices / Requires Follow-up"; advice to reconcile bank transactions first to avoid reminding for paid invoices — [Odoo 18 docs](https://www.odoo.com/documentation/18.0/applications/finance/accounting/payments/follow_up.html); [Odoo 19 docs](https://www.odoo.com/documentation/19.0/applications/finance/accounting/payments/follow_up.html)
- Example Odoo levels (third-party docs): first reminder email at 15 d overdue, second at 30 d (v15); phone call at 40 d, email+PDF at 50 d, letter at 60 d (v16). Defaults are configurable and differ by version — [Hibou: Follow-up Levels](https://hibou.io/docs/accounting-3/follow-up-levels-1506/ver/15-0-28)
- ERPNext: Dunning Types per stage (first reminder, second, final notice), each with fixed fee, yearly interest rate, letter text; Dunning created from overdue invoice or "Fetch Overdue Payments" per customer (payment schedule rows); statuses Draft / Unresolved / Resolved / Cancelled — [ERPNext docs: Dunning](https://docs.frappe.io/erpnext/dunning); [ERPNext v12 manual](https://docs.frappe.io/erpnext/v12/user/manual/en/accounts/dunning)
- Cadence: pre-due reminder 1-3 d (Chaser) vs 3-7 d vs 7 d (others); overdue: 1-7 d friendly, 14 d second, 30 d third; alternative 7-14 d firm, 30-45 d third; final notice before escalation at ~30 d — [Chaser](https://www.chaserhq.com/blog/how-to-collect-past-due-invoices-in-5-steps-with-templates); [Resolve: B2B dunning templates](https://resolvepay.com/blog/b2b-dunning-letter-templates); [Resolve: overdue templates](https://resolvepay.com/blog/overdue-invoice-email-templates-b2b-collections)
- Stricter schedule for customers with late-payment history; fewer reminders for good payers — [Chaser](https://www.chaserhq.com/blog/how-to-collect-past-due-invoices-in-5-steps-with-templates)
- Each step needs an owner and a clear exit condition — [Invoicera: reminder cadence](https://www.invoicera.com/blog/billing-operations/payment-reminder-cadence-controls/)
- Indonesian guidance: written payment policy upfront, periodic receivables report, reminder a few days before due date — [OnlinePajak: mengelola piutang UMKM](https://www.online-pajak.com/bisnis/mengelola-piutang-usaha-untuk-umkm/); state terms and due date on every invoice and set due-date reminders — [Jurnal.id: syarat pembayaran](https://www.jurnal.id/id/blog/memilih-syarat-pembayaran-yang-tepat/)

### Inferences
- Mapping to existing Indopack levels (days relative to `jatuhTempo`):
  - Pengingat: −3 d (before due), via WA utility template.
  - Lewat tempo: +1 to +7 d.
  - Tagihan tegas: +14 d; optionally put new orders on hold (ties to credit limit).
  - Eskalasi Owner: +30 d; owner phone call, stop shipments.
- Fix C2: `jatuhTempo = tanggalInvoice (or kirim) + termin customer (hari)`; tempo 0 only for COD/CIA customers. Store the term on the customer and copy it onto the invoice at creation so later changes do not rewrite history.
- Fix C1: one shared function `sisaPiutang(invoice) = total − pembayaran − kredit/retur yang dialokasikan`, used by dunning queue, credit limit, aging and RFM M. Unallocated customer credit (credit note not yet matched) should reduce the customer-level balance shown and should block reminders when it covers the overdue amount.
- Dunning fee / interest (ERPNext style) is likely not worth it for café customers; keep it off unless owner wants it.

### Gaps
- Odoo docs fetched do not state how credit notes/unreconciled payments affect follow-up amounts; ERPNext doc does not give the outstanding formula. The net-of-credit rule above is standard AR accounting reasoning, not cited.

## 5. Customer credit limits and terms (tempo) for small B2B in Indonesia

### Takeaway
Common terms: COD/CIA, Net 7/14/30 (tempo 7/14/30 hari), EOM. Set credit limit ≈ expected monthly purchases ÷ 30 × term days (Allianz formula), start new customers low (≈ one month of purchases or what you can afford to lose), raise after ~6 months of on-time payment, and pause shipments when over limit or overdue.

### Cited Findings
- Term types: COD, CIA, N/30 (full payment 30 d after invoice), N/45/60/90, 2/10 N/30 (2% discount if paid in 10 d), EOM; tie terms to cash flow; late-payment penalty and clause to pause shipments until paid; Net 7/14 not covered in that article — [Jurnal.id](https://www.jurnal.id/id/blog/memilih-syarat-pembayaran-yang-tepat/)
- Indonesian SMEs often agree to 30/45/60-day terms requested by corporate buyers — [UKM Indonesia: piutang dagang](https://ukmindonesia.id/baca-deskripsi-posts/piutang-dagang-account-receivable)
- UMKM B2B often short of cash because they carry customer tempo, mostly financed from own capital — [Bisnis.com: Paper.id UMKM B2B](https://teknologi.bisnis.com/read/20240428/266/1761070/paperid-ungkap-perjuangan-bantu-digitalisasi-segmen-umkm-b2b)
- B2B "bayar tempo" products in Indonesia: CrediMart tempo up to 7 days (for small shops) — [Bisnis.com: CrediBook](https://teknologi.bisnis.com/read/20230220/266/1629677/credibook-klaim-transaksi-di-credimart-tembus-rp700-miliar)
- Credit limit = maximum credit to a customer based on creditworthiness, protects against bad debt — [HashMicro ID: credit limit](https://www.hashmicro.com/id/blog/credit-limit/)
- Formula: limit ≈ (annual sales ÷ 360) × term days, or (monthly sales ÷ 30) × term days; example £60k/yr on 30 d = £5k — [Allianz Trade](https://www.allianz-trade.com/en_US/insights/how-to-set-credit-limits-for-customers.html)
- Rules of thumb: 1-2 months of average sales for a reliable Net 30 payer + 10-20% buffer; starter limit = lesser of ~1 month purchases or an amount you could write off without missing payroll; raise toward 2 months after 6 months on-time — [Cleverence/Sage guide](https://www.cleverence.com/articles/sage-documentation/set-a-customers-credit-limit-4827/); [Beancount: B2B credit policy](https://beancount.io/blog/2026/09/25/customer-credit-policy-b2b-credit-limits-payment-terms-guide); 2x monthly sales with good references — [payontime](https://www.payontime.co.uk/how-much-credit-to-allow-your-customers)
- IPB study built an Excel VBA credit-limit + due-date warning system for an UMKM, showing the need is common — [IPB repository](https://repository.ipb.ac.id/handle/123456789/165353?show=full)

### Inferences
- Defaults for Indopack: new customer = DP/CIA (custom print is made-to-order, so DP for production is normal) or COD; after 3 on-time orders offer tempo 7 or 14; tempo 30 only for established Champions.
- Limit check at order approval: `sisaPiutang(customer) + nilaiOrderBaru > batasKredit` OR any invoice > +14 d overdue = hold, owner override with note.
- Custom-printed stock cannot be resold, so production should not start for over-limit customers; this makes DP more important than for stock items.

### Gaps
- No Indonesian regulation or survey found on typical tempo lengths for packaging/F&B suppliers; 7/14/30 practice is from general sources, not industry data.

## 6. WhatsApp Business Platform rules for automated reminders (as of Nov 2026)

### Takeaway
Business-initiated messages (payment reminders, reorder nudges) outside the 24-hour window require an approved template and prior opt-in; honor opt-outs. Payment reminders and order updates qualify as Utility only if purely transactional; any promo turns them into Marketing. Pricing is per delivered message since 1 Jul 2025, and from 1 Oct 2026 utility messages inside the service window are charged too.

### Cited Findings
- Contact only people who gave you their number and opt-in permission "confirming that they wish to receive subsequent messages"; business chooses the opt-in method; best practice: separate opt-in per message category; must honor stop/block requests made inside or outside WhatsApp — [WhatsApp Business Messaging Policy (ID)](https://whatsappbusiness.com/id/policy/)
- Conversations can only be started with an approved template; free-form replies allowed within 24 h of the user's last message; automation allowed in the window — [WhatsApp Business Messaging Policy (ID)](https://whatsappbusiness.com/id/policy/)
- Categories: Utility = non-promotional, triggered by user action/request; examples include payment reminders (Account Alerts) and order confirmations/shipping updates. Mixed utility+marketing content = Marketing. Since 9 Apr 2025 templates judged marketing are approved as marketing by default; WhatsApp may recategorize approved utility templates (normally 1-day notice); repeated misclassification can cause rate limits/restrictions — [Meta: Template categorization](https://developers.facebook.com/documentation/business-messaging/whatsapp/templates/template-categorization)
- Pricing: per-message since 1 Jul 2025; free entry point (Click-to-WhatsApp ads) 7-day window; 1,000 free service messages per number per month; utility messages in the customer service window were free from 1 Jul 2025 but charged from 1 Oct 2026; service messages charged beyond the 1,000 tier from 1 Oct 2026; price changes only on 1 Jan/1 Apr/1 Jul/1 Oct — [Meta: WhatsApp pricing](https://developers.facebook.com/docs/whatsapp/pricing)
- Indonesia rates (third-party, unverified): utility ≈ Rp356.65, marketing ≈ Rp586.33 per message, +11% VAT; other sites give different figures — [ChatMaxima Indonesia](https://chatmaxima.com/whatsapp-api-pricing/indonesia/); [Gupshup IDR rate card PDF, Jul 2025](https://www.gupshup.io/resources/wp-content/uploads/2025/05/IDR_JULY.pdf); contradicted by [BotPenguin IDR](https://botpenguin.com/whatsapp-business-api-pricing/idr)
- Opt-in strictness wording differs between vendors (some say explicit opt-in for all business-initiated templates, others describe an older specific-opt-in rule changing) — [Infobip opt-in guide](https://www.infobip.com/en/blog/how-to-collect-whatsapp-business-opt-ins); primary policy above governs.

### Inferences
- If Indopack keeps using the WhatsApp Business app with manual "click to chat" (`wa.me` link + prefilled text sent by staff), template approval and API pricing do not apply; policy opt-in/opt-out principles still apply in spirit. Automated sending requires the Cloud API via a BSP, approved Utility templates and stored opt-in.
- ERP fields if automation is added: `waOptIn` (bool + date + source, e.g. "setuju di form order"), `waOptOut` date, per-category flags (tagihan, status order, promo); block sends when opted out.
- Keep payment reminder templates strictly factual (invoice no., amount, due date, payment link/account) with no promo line, to stay Utility. Reorder nudges ("stok gelas sudah mau habis?") are likely Marketing.
- Cost is small at this scale: ~100 reminders/month × ~Rp400 ≈ Rp40k/month (inference using unverified third-party rates).

### Gaps
- Official Meta Indonesia rate card values not fetched (only third-party copies); verify before budgeting.
- Indonesia's UU PDP (UU 27/2022) consent requirements for WhatsApp marketing not researched in this pass.
