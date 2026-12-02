# Logika bisnis ERP Flutter Indopack: benar dan lengkap?

Scope: read-only review of `C:\src\gudangku_flutter` (HEAD `41dbcb8`, 2026-11-11). It checks the business rules against owner decisions and common industry practice. Code refs are `file:line` at that HEAD. `repo` = `lib/core/indopack_repository.dart`. Owner decisions come from these sources:
- memory file `indopack-business-rules.md` (MEM)
- `docs/AUDIT_INTEGRASI_ODOO_2026-11.md` §7 and §10 (AUD)
- `docs/RENCANA_IMPLEMENTASI_2026-11.md` (REN)
- `.agents/rules/indopack-standar-agy.md` (STD)

Note: the Flutter `docs/HANDOFF.md` has no "Aturan bisnis" section; it is only a build/rewrite handoff. The rules live in MEM, AUD and REN. No builds or tests were run. Every finding comes from reading the code.

## 1. Owner decisions vs code (verification table)

### Takeaway
Most owner decisions are implemented where the docs say. Six conflict with the code or with each other:
- MOQ blocks picking a product, which conflicts with "below MOQ allowed with ACC".
- The cancel dialog promises "kredit / refund", but the code forces a refund first.
- All three staff are hard-coded as owner, so ACC is self-approval.
- Invoices waiting for ACC do not reserve stock.
- `tambahBarangPesanan` creates production tasks without the DP gate.
- The 07-Nov rule ("can't invoice beyond stock") and the 09-Nov rule ("menunggu barang") overlap.

### Cited Findings
Each item below gives the rule, its source, where it is in code, and a verdict. Owner sources: MEM, AUD and REN as listed in the scope; there is no web source for owner rules.

**Margin and approvals**
- **Margin formula.** Rule: margin = (jual − modal)/jual; ACC below 10%; tiers 10–15 tipis, 15–25 normal, >25 bagus.
  - Code: `Formatters.marginPersen` at `lib/core/helpers.dart:103`, `MARGIN_MIN_PERSEN = 10` at `helpers.dart:20`, ACC check at `repo:2583-2602`, badge at `lib/ui/kit.dart:705-719`.
  - Verdict: matches.
  - Gap: `marginPersen` returns null when modal ≤ 0 (`helpers.dart:104`). A product with no hargaBeli/HPP therefore never triggers the low-margin ACC.
- **MOQ per product.** Rule: MOQ is set per product; below MOQ needs Owner ACC (MEM).
  - ACC part: `repo:2594-2597`, reason text at `repo:3722-3727`, UI banner at `buat_invoice.dart:585`. This matches.
  - Conflict: `alasanBarangTidakBisaDipilih` (`helpers.dart:12-17`) makes a product unselectable when available stock < MOQ. That follows the owner's 07-Nov rule.
  - Effect: a real 500-pcs order (MOQ 1,000) cannot be entered while 800 pcs are in stock. Yet the owner allows below-MOQ orders with ACC.
  - Also: the function named `_validateMoq` (`repo:2495`) only checks qty > 0. The name is misleading.
- **Discount ACC.** Rule: big discount needs ACC (MEM).
  - Code: threshold `thresholdApprovalDiskonPersen` (default 15) at `repo:2584-2601`. Effective % = max(diskonPersen, diskonNominal/subtotal) at `lib/core/diskon.dart:8`.
  - Verdict: matches.
- **Credit limit ACC.** Rule: credit limit is checked (REN T24).
  - Code: `melewatiBatasKredit` at `repo:2600`, UI at `buat_invoice.dart:148`.
  - Verdict: matches.
- **Who may approve.** Rule: Owner = admin role; K1 (may rafkazrul approve?) was still open in REN.
  - Code: `ownerEmails` holds all 3 staff incl. rafkazrul (`lib/core/auth_manager.dart:44-48`). Rules `isOwner()` has the same 3 (`firebase/firestore.rules:32-38`).
  - Verdict: K1 is answered "yes" in code, so every admin is Owner.
  - Effect: the ACC gates are a second confirmation click, not segregation of duties.
  - `approveInvoice` (`repo:4002`) has no role check in the repo. Only the UI gates it.

**DP and production start**
- **Invoice before DP.** Rule: an invoice may be issued before DP; DP is recorded later; production is held until DP (MEM 2026-10-16).
  - Code: `_mulaiProduksiJikaSiap` returns when there is no payment, no `bolehTanpaDp` and no `produksiTanpaDp` (`repo:3146-3149`). DP recorded later re-triggers it (`repo:3576`).
  - Verdict: matches.
- **No fixed DP %.** Rule: admin types the nominal; % is shown (REN T15).
  - Code: `buat_invoice.dart:138-139, 716`. Legacy dp50/dp30 are read as DP (`:58-59`).
  - Verdict: matches.
  - Gap: any payment > 0 starts production (`repo:3142-3146`). A Rp1 "DP" releases a 30,000-pcs job. No minimum or warning exists.
- **Production without DP.** Rule: allowed per customer (`bolehTanpaDp`) or per invoice with ACC (AUD §10a).
  - Code: `izinProduksiTanpaDp` at `repo:3242-3251`. Per-customer flag at `repo:3310`. Tempo terms auto-tick "tanpa DP" (`buat_invoice.dart:701-702`).
  - Verdict: matches.
  - Bug: when the Owner grants no-DP, the code sets `statusApproval: 'Disetujui'` outright (`repo:3246`). If the invoice was also pending for margin < 10% or MOQ, those reasons are approved silently.

**Payments**
- **Max 3 payment slots.** Rule: DP, Pembayaran 2, Pelunasan; the 3rd must settle the balance.
  - Code: `MAKS_PEMBAYARAN_INVOICE = 3` (`helpers.dart:857`), enforced at `repo:3539-3550`.
  - Verdict: matches.
  - Gap: refunds are stored as negative payments and are NOT excluded from the slot count. Only `METODE_KREDIT_RETUR` is excluded (`repo:3541`). DP + a refund leaves one slot, which must settle the full balance.
- **Transfer proof.** Rule: mandatory for transfers, not for cash.
  - Code: `_requireBuktiTransfer` at `repo:2604-2611`, UI at `buat_invoice.dart:268`.
  - Verdict: matches. Bank-mutation payments use the mutation itself as the proof (`lib/core/mutasi_bayar.dart:42-49`).

**Lids**
- **Lid toggle.** Rule: lid defaults OFF; lid is picked manually; lid cost follows the lid actually chosen (MEM, REN T2).
  - Code: `pairedKodeBarang`/`qtyTutup` at `buat_invoice.dart:313-316`. Modal from the chosen lid via `modalTutupPerPcs` (`repo:2624-2627`, `lib/core/hpp_baris.dart`).
  - Verdict: matches since T2 (`9bd7dd3`).
  - Edge: a bundled lid always has qty = cup qty (`buat_invoice.dart:316`). Only a separate TUTUP line can have a different qty.

**Changing a running order**
- **Changing qty/price after confirmation.** Rule (MEM): cancel and recreate. Later rule (08-Nov): "Tambah barang" to a running order stays.
  - Code: `tambahBarangPesanan` at `repo:2769-2829`. There is no edit/revision of existing lines.
  - Verdict: matches.
  - Bug A: the added line creates a task immediately via `simpanTugasManual` (`repo:2806-2827`). It ignores DP status and approval status. If the invoice is still waiting for DP, `taskInvoiceRefs` now has one entry. When the DP is paid, `_mulaiProduksiJikaSiap` stops at `repo:3141`, so the ORIGINAL lines never get production tasks.
  - Bug B: there is no stock check in the repo. The UI checks at `order_detail.dart:785`.
  - Bug C: the added amount applies only `diskonPersen` (`repo:2793`), not `diskonNominal`.

**Cancel, reject and returns**
- **Cancel after sablon.** Rule: ask at cancel time. Not printed: stock returns. Printed: scrap/loss. The default comes from task status (MEM).
  - Code: dialog default `sudah = isProduksiDimulai` (`lib/ui/screens/order_sheets.dart:438-442`). Scrap with FIFO modal at `repo:3782-3806`.
  - Verdict: matches.
  - Mismatch: the dialog says "Sudah dibayar … jadi kredit / refund" (`order_sheets.dart:488-492`). But `cancelInvoice` throws if any net payment remains (`repo:3757-3764`, "Catat refund dulu"). So the "kredit" option does not exist on cancel.
- **Sablon reject.** Rule: operator enters reject qty at finish; extra cups are deducted from stock; reject cost is shown (MEM).
  - Code: `updateProductionTaskStatus` (`repo:5684-5744`) and `_recordProductionReject` (`repo:5973-5994`, REJECT movement at FIFO). Reject report at `repo:7215-7247`. Jasa sablon is charged on target + reject (`repo:5913`).
  - Verdict: matches.
  - Edge: reopening a finished task does not reverse the REJECT movement. Finishing it again with a reject qty adds another one (`repo:5684`, `:5733`).
- **Customer credit from returns.** Rule: admin chooses refund or offset to the next invoice (MEM).
  - Code: overpaid becomes HUTANG `HTG-RETUR-*` (`repo:8051-8064`). Offset via `pakaiKreditRetur` (`repo:8137`).
  - Verdict: matches.
  - Edges: open credits are matched by customer NAME (`_kreditReturTerbuka`, `repo:8096-8100`), so renaming a customer orphans them. The credit amount applies only `diskonPersen` (`repo:8035-8039`).
- **Cancel after full shipping.** Rule: still auto-returns stock (MEM 08-Nov).
  - Code: `repo:3766-3775`.
  - Verdict: matches.
- **Marketing fee on cancel.** Rule: if the fee was already paid, it becomes PTG-FEE piutang to marketing (MEM).
  - Code: `repo:3866-3874`, `_koreksiFeeMarketing` at `repo:8070-8093`.
  - Verdict: matches.
- **Fee table.** Rule: fee is taken from harga jual: <2.5jt 6%, 2.5–5jt 5%, 5–10jt 4%, 10–25jt 3%, >25jt 2%.
  - Code: `helpers.dart:108-115`. Fee is created only when the invoice is fully paid (`repo:5777-5780`).
  - Verdict: matches.
  - Edge: the tier uses `inv.subtotal` before discount, not the net sale.

**Production cost and stock**
- **Jasa sablon mitra.** Rule: Iqbal flat Rp35/pcs, dated on the task finish day (MEM).
  - Code: `_catatJasaSablon` at `repo:5904-5925`. It is skipped when the operator is an employee (borongan via payroll).
  - Verdict: matches.
  - Edge: it picks the FIRST supplier with `tarifSablonPerPcs > 0` (`repo:5907-5909`). A second partner would get random attribution. The owner says there is one partner "for now".
- **MTO deficit.** Rule: finishing a task with a stock deficit does NOT create cup stock (MEM 08-Nov).
  - Code: `_applyMtoProductionStock` at `repo:5996-6008`.
  - Verdict: matches.

**Scheduling**
- **Deadline default.** Rule: 3 working days; warn past 5 (REN T16).
  - Code: `_deadlineBawaanHari = 3, _deadlinePalingLambatHari = 5` (`buat_invoice.dart:21`). It uses `majuHariKerja` (`:109`); the warning is at `:665-683`.
  - Verdict: matches.
- **Capacity.** Rule: ~1,000 pcs/h cup, 500 bowl; screen 2 h new, 1 h existing; hours 09–17 with 12–13 lunch (MEM 10-21, 10-28).
  - Code: defaults at `lib/core/jadwal_produksi.dart:118-128`. Profile read at `repo:6092-6108`; `jamTask` at `repo:6281-6295` (colours × runs, efficiency %).
  - Verdict: matches when `jamKerjaHarian` is set.
  - Edge: the fallback `jamKerjaPerHari` default is still 10 h (`entities.dart:2212`, `jadwal_produksi.dart:118`), and the istirahat fallback is 0 (`repo:6105`). A profile without `jamKerjaHarian` overstates capacity by ~3 h/day.
- **Shipping days.** Rule: hariKirim default 1 (REN T6).
  - Code: `entities.dart:2224` (=1). The `JadwalAturan` own default is 0 (`jadwal_produksi.dart:127`); it is used only if built without a profile.
  - Verdict: matches in normal use.
- **Tentative orders without DP.** Rule: they appear in the schedule as tentative (REN T17).
  - Code: `lib/core/jadwal_tentatif.dart:7-20`.
  - Verdict: done.
  - Gap: invoices in 'Menunggu Persetujuan' are excluded (`:9`), so pending-ACC orders are invisible to capacity.
- **Split large orders.** Rule: split into lots and warn when over 2 days (REN T18).
  - Code: `lib/core/pecah_tugas.dart:7-40`.
  - Verdict: done. The split is manual; the warning is at 2 × `jamKerjaPerHari`.

**Stock and purchasing**
- **Stock rules.** Rule (07-Nov): stock out or below MOQ means the item can't be picked and an invoice can't exceed stock. Rule (09-Nov): short cup = "menunggu barang" + restock suggestion, not Urgent.
  - Code: `pastikanStokCukup` (`repo:3383-3392`) is called only from the UI (`buat_invoice.dart:280`, `order_detail.dart:591, 785`). `menunggu_barang.dart:9-50` schedules deficit tasks from the PO `estimasiTerima`.
  - Verdict: partly overlapping rules. Deficits can arise only through bypass paths: two phones, `tambahBarang`, or reservations not counted for pending invoices.
- **PO "Deal supplier".** Rule: "disetujui" = deal with supplier (REN T32).
  - Code: label at `lib/ui/screens/restock.dart:33-47` (data value still 'Dikirim Supplier'). Stages are Dibuat / Deal / Diterima / Faktur (`:161`).
  - Verdict: matches.
- **Supplier invoice differences.** Rule: price/discount may differ per item (REN T9).
  - Code: `selisihPerBarang` at `lib/core/selisih_faktur.dart:148`, `terapkanSelisihFaktur` at `:67`, `perbaruiHargaBeliDariFaktur` at `:168`.
  - Verdict: done (per REN status). The sold portion does not yet flow into the Master List (REN "Sisa T9").
- **Return to supplier.** Rule: cuts that supplier's open debts oldest first; excess becomes PTG-RETURSUP (MEM).
  - Code: `lib/core/retur_supplier.dart:16-60`.
  - Verdict: matches.
  - Edge: the API is still keyed by supplier NAME (`hutangPembelianTerbuka(String supplier)`, `:16`), even though T10 linked suppliers by ID (`8221521`).

**Cash**
- **Period lock (tutup buku).** Rule: rejects cash, payment, refund, transfer and debt-payment entries dated ≤ lock date (MEM 08-Nov).
  - Code: `pastikanPeriodeTerbuka` (`lib/core/tutup_buku.dart:7-12`) via `_cekPeriode`. It is called at:
    - `repo:3535` (payment)
    - `:3660` (refund)
    - `:3898/3900` (manual cash)
    - `:3980` (transfer)
    - `:4124`
    - `:5591` (debt payment)
    - bank import (`mutasi_bank.dart:133-142`)
  - Verdict: matches for money.
  - Gap: it is NOT called in customer retur (`retur.tanggal` is user-dated, `repo:7967-7971`), stock opname, PO receipt, or supplier-invoice price difference. Those can still post into a closed period through the journal engine.
- **Cash-out approval.** Rule: no Owner ACC for cash-out or refund (MEM 08-Nov, STD).
  - Code: `recordManualCashflow` keeps any status passed in, else 'Disetujui' (`repo:3901-3907`). Refunds are written 'Disetujui' (`repo:3685`).
  - Verdict: matches.
- **Bank-mutation import.** Rule: bulk cash entry; frequent categories become the default; new categories can be added (MEM 11-09).
  - Code: `catatMutasiKeKas` at `mutasi_bank.dart:127-165`, `kategori_kas.dart:7-34`. Linking a mutation to an invoice or debt goes through `lunasiDariMutasi` (`mutasi_bayar.dart:35`).
  - Verdict: matches.
  - Risk: a customer transfer can be bulk-recorded under the category "Penjualan" instead of being linked to its invoice. The receivable then stays open while cash is counted. STD says sales must go through Piutang, not the "Penjualan" cash category. The category picker does not block this.

**Design approval**
- Rule: design approval (ACC desain) was NOT selected (MEM; reconfirmed 10-28).
- Code: only `desainPath` storage plus the customer design library (`helpers.dart:687-737`). There is no approval state.
- Verdict: matches the owner's choice. Industry practice differs (see §6).

### Inferences
- The owner's ACC rules cover all decisions listed in MEM. With all 3 accounts as owners, they act as warnings, not controls. The real control is the activity log.
- Two owner rules overlap: no-invoice-beyond-stock (07-Nov) and menunggu-barang (09-Nov). The code keeps both, so "menunggu barang" is mostly a safety net for race and bypass paths.

### Gaps
- Firestore rules for invoice field writes were not audited. Server-side enforcement of ACC is unknown.
- `selisih_faktur.dart` and `pembelian.dart` internals were checked only at function level. I relied on REN status for T9 and T31 (`terimaPo` atomic).

## 2. Order lifecycle (draft → ACC → DP → production → delivery → settlement)

### Takeaway
The chain is complete and Odoo-like:
- Draft (`saveDraftInvoice`) → Konfirmasi (`confirmDraftInvoice` / `createInvoiceAtomic`)
- → `Disetujui` or `Menunggu Persetujuan` → DP → tasks → `Siap Kirim` → surat jalan (full or partial) → payments → fee.

The weak points are state mixing and the order of checks:
- Payment status overwrites `statusPesanan`. The code compensates by computing `siapDikirim`.
- Some checks exist only in the UI.

### Cited Findings
- Draft does not cut stock. Confirm moves it to 'Diproses' and computes the modal snapshot per line (`repo:2506-2550, 2613-2643`).
- Snapshot cost is frozen on the line at confirmation (`totalModalPerPcs`). This matches Odoo `sale_margin`, where `purchase_price` is stored and not updated (AUD §8). A price change after approval therefore does not move the margin of existing orders.
- DP at creation is written to payment + cash even when the invoice goes to 'Menunggu Persetujuan' (`repo:2647-2702`). `recordInvoicePaymentWithProof` refuses payments while pending (`repo:3530-3533`). The same DP is accepted on one path and refused on the other.
- **Price selection:**
  - Order: customer price (HppCustomer.hargaJual → legacy specialPrices) → that customer's last price → list price (`buat_invoice.dart:179-188`; `repo:2281-2289`).
  - Risk: the last price silently carries a one-time discount forward to the next order.
  - Tiered qty pricing (one of the owner's 16 features) is not implemented. K3 is still open (REN).
- Approve (`repo:4002-4055`) starts production and fee. Reject (`repo:4058-4076`) turns paid DP into HUTANG for refund/offset. Stock reservation counts only 'Disetujui' (`stokDipesan`, `repo:3405-3434`). The UI toast "stok direservasi" (`order_detail.dart:594`) is therefore false while the invoice waits for ACC.
- **Partial delivery and short-close:**
  - `kirimSebagian` (`repo:2953`) and `tutupSisaPesanan` (`repo:2831-2893`, Odoo "no backorder") handle partial delivery. Printed-but-unsent goods become customer leftover; overpayment becomes credit.
  - "One surat jalan per invoice" means no combining invoices. Partial deliveries still create several SJ per invoice, which is consistent.
  - Draft SJ is a PDF only and is not saved (REN T19).
- Cancel needs net payment = 0 and no partial shipment (`repo:3746-3764`). It reduces task targets by `qtyDefisit` and deletes tasks that reach 0 (`repo:3847-3863`).

### Inferences
- An order edited after DP can only grow (tambah barang). Lowering qty or price means cancel → refund → recreate. That also forces the DP out of the books and back in.
- Forfeiting a DP on customer cancellation (common practice, see §6) is impossible without a workaround: refund, then record cash-in "Pendapatan lain".

### Gaps
- PPN paths (OFF until PKP) were not traced.

## 3. Production

### Takeaway
Scheduling is above what small shops typically have:
- slack-based order
- working-day calendar
- screen setup time
- per-machine colours
- tentative jobs
- lot splitting
- waiting-for-goods

Gaps:
- The QC "checklist" is free text.
- There is no reprint workflow for defects found after delivery.
- Reject handling assumes reprint happens inside the same task.

### Cited Findings
- **Queue order:** in-progress first, then manual Urgent, then smallest slack (`repo:6346-6349`). Deadline = customer date − hariKirim (T6, `e9441af`). Short-cup tasks are no longer auto-Urgent (`repo:3216`; `menunggu_barang.dart`).
- **Task fields:**
  - Urgency is 'Tinggi' only when the deadline equals the invoice date (`repo:3217-3220`).
  - `isAutoMTO` marks a deficit (`repo:3231`).
  - `logoBaru` comes from customer history (`repo:3165`). It drives the 2 h vs 1 h screen time.
- **Reject:** reject pcs are extra cups consumed (stock −, REJECT movement at FIFO cost) and are added to jasa-sablon qty (`repo:5973-5994, 5913`). `qtyTarget` stays as ordered, so the shop absorbs the reject (no customer charge). This matches common "shop error = shop reprints" policies (§6).
- **QC:** `hasilQc` is appended to the task note as text (`repo:5688-5692`). There is no structured pass/fail gate before 'Siap Kirim'.
- Actual print speed (median of the last 10 tasks) feeds an efficiency % (`repo:6299-6320`; T21).

### Inferences
- A defect found by the customer after delivery has a path: customer retur `bisaDijual=false` → SCRAP (`repo:7956-7982`) plus a credit against the invoice. But there is no "reprint" action linking a new zero-price task to the original invoice. Admin must create a manual task or a new invoice, so the reprint cost is not tied to the original order's profit.

### Gaps
- Behaviour of `pecahTugasProduksi` with `cancelInvoice` (refs copied per lot, `qtyDefisit` subtraction) was not tested. There is a possible double reduction.

## 4. Purchasing

### Takeaway
PO flow: Dipesan → Deal supplier → Diterima, with debt "Menunggu Faktur" or cash → faktur with per-line differences → payment. This matches the owner flow (AUD §10a). Supplier offers and lead time feed restock "pesan paling lambat".

### Cited Findings
- **PO stages** at `restock.dart:33-47`. Lead time comes from history or offers (`restock.dart:219`). `estimasiTerima` is stored (`:258`) and drives the menunggu-barang start date (`menunggu_barang.dart:10-19`).
- **Order-by date** = date needed by production − supplier lead time (`menunggu_barang.dart:39-42`; Odoo `_get_lead_days`, AUD §10d). The code itself flags this shortcut: lead time in calendar days is treated as working days.
- **Ongkir pabrik** is landed cost, spread by item value (`2b48aae`). It is journaled once via 2150 (T1, `c240a30`).
- **Net-price supplier comparison** (T13) has a helper `lib/core/harga_supplier.dart:2` (`hargaBersih`). Whether it is used for ranking is not verified.
- **Return to supplier** is a credit note linked to the PO of the FIFO batch actually consumed (`47aaaed`; STD lesson Batch 4).

### Gaps
- Partial PO receipt (rare per owner) and over-receipt were not traced.

## 5. Cash

### Takeaway
Cash rules match the owner's decisions:
- no cash-out ACC
- bulk mutation import with frequent categories
- saldo awal as opening entry
- period lock that rejects money entries

The remaining holes are non-money documents (retur, opname, receipt) with past dates, and miscategorising customer transfers.

### Cited Findings
- Lock: see the §1 period-lock item. Bank import pre-checks all rows so it cannot stop half-way (`mutasi_bank.dart:128-142`, audit R5).
- Pending/rejected cash is excluded from balances (`lib/ui/screens/uang.dart:32`; `repo:1458`).
- Overpayment: the cash row records the full transfer, the payment row is capped at the balance, and the excess goes to HUTANG (`repo:3553-3575, 3578-3593`).

### Gaps
- Journal posting of retur/opname into closed periods was not traced inside `akuntansi.dart`. Whether the journal engine re-checks the lock is unknown.

## 6. Industry practice for custom-printed cups/packaging vs the app

### Takeaway
Typical custom-print terms have four parts:
- written proof/mock-up approval before printing
- a deposit (often 50%, often non-refundable once production starts)
- turnaround counted from proof + payment
- reprint only for shop-caused defects reported within a short window, with a stated spoilage/overs tolerance

The app follows the deposit-gates-production pattern and the working-day turnaround. It deliberately lacks proof approval (owner choice). It lacks DP forfeiture, a defect-claim window, a reprint link, and an overs/unders tolerance.

### Cited Findings
- **Proof before print**: "All Custom Orders will be provided with a digital mock up/proof for your approval before being printed" — [Good Start Packaging](https://www.goodstartpackaging.com/custom-cold-cups/). Mock-ups must be approved by email, and changes after approval may cost more — [Oregon Screen Impressions](https://oregonscreen.com/terms-conditions/). The approved proof becomes the production reference — [Palmetto Blended](https://palmettoblended.com/pages/terms-and-policies-faq).
- **Deposit**: 50% non-refundable deposit for first-time customers, balance before shipping — [Oregon Screen](https://oregonscreen.com/terms-conditions/). Other shops require payment in full before production — [Palmetto Blended](https://palmettoblended.com/pages/terms-and-policies-faq). A custom-cup maker's deposit is non-refundable and only credited to the print order — [Custom Cup Factory (via search snippet)](https://newplacestobe.com/Custom-Print-Plastic-Deli-Containers-Custom-Cup-Factory-3419-118838.html); this is a secondary page.
- **Cancellation**: 20% restocking fee plus work already done; no cancellation once production starts — [Oregon Screen](https://oregonscreen.com/terms-conditions/). No cancellation after proof approval + payment — [Palmetto Blended](https://palmettoblended.com/pages/terms-and-policies-faq).
- **Defect/reprint**: report within 72 h; items printed differently from the approved mock-up are reprinted, not refunded — [Oregon Screen](https://oregonscreen.com/terms-conditions/). Report within 72 h with photos; the remedy may be reprint, replacement or credit — [Palmetto Blended](https://palmettoblended.com/pages/terms-and-policies-faq).
- **Spoilage allowance** 3–5% — [Palmetto Blended](https://palmettoblended.com/pages/terms-and-policies-faq). Overs/unders of ±10% is described as printing trade custom — [Acutrack](https://support.acutrack.com/hc/en-us/articles/360058311373-Printing-overruns-and-underuns-explained), [Sheridan](https://www.sheridan.com/insights/magazines-understanding-overs-and-unders/). These are secondary descriptions; I did not read the PIA trade-customs text itself.
- **Turnaround** counts from approved artwork + payment: 10–15 business days (apparel) — [Oregon Screen](https://oregonscreen.com/terms-conditions/); 7–14 business days — [Palmetto Blended](https://palmettoblended.com/pages/terms-and-policies-faq). Mass-produced printed cups take 6–24 weeks with a 10k minimum — [Good Start](https://www.goodstartpackaging.com/custom-cold-cups/). Promo cups take about 2 weeks — [Custom Ink](https://www.customink.com/custom/custom-cups). Indopack's 3 working days is fast because it prints blanks in-house.
- **Indonesian marketplace MOQ** for sablon cups: 500 or 1,000 pcs — [Tokopedia search](https://www.tokopedia.com/find/sablon-cup-plastik). A Semarang maker lists a 200-pcs minimum for blank 16 oz cups — [Indotrading KJPPACK](https://en.indotrading.com/kjpcup/plastic-cup-16-p510951.aspx). This fits the owner's real 400–500-pcs orders.
- I found no reliable Indonesian source stating a standard DP % or lead time for sablon cups. Searches returned marketplace listings only.

### Inferences
- **Proof approval**: the app stores `desainPath` but records no customer "ACC desain" (approver, date, version). The owner declined this twice. Without it, a misprint dispute has no approval evidence, and the WA chat is the only record. The smallest fit with existing data would be a timestamp + who approved on the invoice. That would be new work and needs an owner decision.
- **DP forfeiture**: practice treats the deposit as non-refundable once production starts. The app forces a full refund before cancel, which contradicts the cancel dialog text. An owner rule is needed.
- **Reprint on defect**: in-run rejects are covered (reject qty). Post-delivery defects are not linked to a reprint task, and there is no claim window.
- **Overs/unders**: `qtyLebih` handles overs as customer leftover stock (`repo:5686`, `_catatSablonLebih`). Unders handling is "kirim sebagian + tutup sisa", with no tolerance rule for billing actual qty.

### Gaps
- No primary Indonesian B2B packaging terms were found. The DP 50% norm in Indonesia is unverified.

## 7. Edge cases that break the logic (concrete scenarios)

### Takeaway
The highest-impact breaks:
- (a) Tambah barang before DP orphans the original lines from production.
- (b) Pending-ACC invoices don't reserve stock, so two invoices can sell the same cups.
- (c) The Owner's no-DP click silently approves margin/MOQ reasons.
- (d) A Rp1 DP starts production.
- (e) A refund consumes a payment slot.
- (f) The cancel dialog promises credit, but the code demands a refund.

### Cited Findings
1. **Tambah barang while waiting for DP.**
   - Scenario: INV-A of 3,000 cups is approved with no payment, so it has no tasks. Admin adds 500 lids or a second printed cup → `simpanTugasManual` links one task (`repo:2806-2827`). The customer then pays the DP → `_mulaiProduksiJikaSiap` stops because refs exist (`repo:3141`).
   - Result: the 3,000 cups are never scheduled. Also the added task was produced before DP.
2. **Two invoices waiting for ACC.**
   - Scenario: stock is 5,000. Invoice X (4,000, margin 8%) and invoice Y (4,000, below MOQ) both pass `pastikanStokCukup`, because `stokDipesan` skips non-'Disetujui' (`repo:3405-3411`). The Owner approves both.
   - Result: −3,000 deficit and tasks become "menunggu barang". `approveInvoice` does not re-check stock (`repo:4002-4011`).
3. **Stock negative across phones.**
   - The check is local (`pastikanStokCukup` reads `db.store`). Stock sync is a delta increment (HANDOFF "stock sync sebagai delta").
   - Result: two offline phones can each issue an invoice for the last 2,000 cups. Stock goes negative after sync, and there is no server-side guard. The owner treats negative stock as an opname signal (MEM 08-Nov).
4. **Owner no-DP click approves other reasons.**
   - Scenario: an invoice is pending for margin 7% and produksiTanpaDp. The Owner taps "Izinkan produksi tanpa DP" → `statusApproval: 'Disetujui'` (`repo:3246`).
   - Result: the margin reason is never shown as approved or declined.
5. **Token DP.**
   - Scenario: admin records Rp10,000 as DP on a Rp30 jt order.
   - Result: production starts (`repo:3142-3149`). There is no minimum DP % or warning, even though the owner's default invoice note says "DP confirmed first".
6. **Payment slots and refunds.**
   - Scenario: DP Rp5 jt, then the customer overpaid and admin refunds Rp1 jt (negative payment).
   - Result: 2 of 3 slots are used, so the next payment must clear everything (`repo:3541-3550`).
7. **Cancel with DP.**
   - The dialog shows "Sudah dibayar → jadi kredit / refund" (`order_sheets.dart:488-492`). The code throws "Catat refund dulu" (`repo:3761-3764`).
   - Result: the customer credit or forfeit path is blocked.
8. **Price change after approval.**
   - The modal snapshot is frozen at confirmation (correct, as in Odoo). But `tambahBarangPesanan` computes the margin with the current `rincianHpp` for the new line only (`repo:2776-2791`). Mixed-vintage costs in one invoice are acceptable, but the ACC uses the blended margin.
   - The last-price default (`buat_invoice.dart:184-185`) can carry an old promo price forward.
9. **Product with no cost.**
   - Scenario: a new SKU has hargaBeli 0 and no HPP.
   - Result: `marginPersen` returns null and there is no low-margin ACC (`helpers.dart:104`).
10. **MOQ vs small orders.**
    - Scenario: MOQ 1,000, stock 800, customer wants 500.
    - Result: the item can't be picked (`helpers.dart:15`), although below-MOQ-with-ACC is an owner rule.
11. **Rename customer.**
    - Return credits (`repo:8096-8100`) and some hutang `pihak` fields store the name, so they detach.
    - The same applies to rename supplier in `returKeSupplier(supplier: name)` (`retur_supplier.dart:16, 37`).
12. **Backdated non-cash documents.**
    - Scenario: a customer retur dated last month after tutup buku.
    - Result: there is no `_cekPeriode` in `_applyCustomerRetur` (`repo:7941-8000`).
13. **Reopen a finished task.**
    - The reject is not reversed. Finishing again with a reject qty duplicates the REJECT movement and the jasa-sablon qty (`repo:5684, 5733-5744`; jasa sablon is removed/recreated only if unpaid, `repo:5927-5932`).
14. **Second sablon partner.**
    - `_catatJasaSablon` bills whichever partner happens to be first (`repo:5907`).
15. **Capacity default.**
    - A profile without `jamKerjaHarian` schedules 10 h/day with no lunch (`entities.dart:2212`; `repo:6105`). The owner's 09–17 day is 7 h.
16. **Bank import as "Penjualan".**
    - A customer transfer is bulk-recorded under the Penjualan category, not matched to its invoice (`mutasi_bank.dart:127-165`).
    - Result: the invoice still shows as unpaid while revenue/cash is counted. This is a double count against STD's rule.

### Inferences
- Items 1, 2, 4 and 7 are logic bugs, not policy gaps. Each needs a small fix plus a scenario test before the owner relies on the ACC and DP gates.
- Items 5, 9, 10 and §6 (proof, forfeit, reprint, claim window) are policy questions for the owner. Per MEM "Ask, never add", they must be asked, not built.

### Gaps
- No tests were run, so none of the 16 scenarios has been reproduced. They come from reading code paths. Each should be confirmed with a scenario test (`test/`), as the project rules require.
- Firestore server-side validation (rules / Cloud Functions in `firebase/functions`) was not read. Some client-only checks might be duplicated server-side.
