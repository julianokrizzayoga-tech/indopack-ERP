# GudangKu Admin: handoff for the next agent

Read this whole file before changing code. Update the "Status" and "Next" sections at the end of every session.

## Who and what

- Owner of Indopack Lestari (cup + sablon/screen-printing distributor, B2B). Speaks casual Indonesian ("gw/lu"). Reply in Indonesian, short and plain, no jargon without explanation. "lanjut" = continue with the next agreed item.
- Owner preferences: work through the agreed list without step-by-step reports, then give ONE summary (what changed, what the owner must do, what to test). The owner does not read Markdown files: anything for the owner to read (test guides, tutorials) must be a friendly HTML/artifact page, step by step, phone-friendly. Markdown in docs/ is for agents only.
- App: GudangKu Admin, Android, Kotlin + Jetpack Compose + Room + Firestore realtime sync. An ERP that uses Odoo as a reference, adapted to Indopack's real cases.
- Owner's real data for reference (read-only): `~/Downloads/(2025-  2026) Pencatatan Bulanan IPL (4).xlsx` (monthly cash book), `(MAY 2025- MAY 2026) Master List Customer IPL.xlsx` (orders + HPP columns).

## How to work here

- Before deciding anything about business behaviour, check the rules below. If a case is not covered, ask the owner, then add the answer here.
- For each feature: analyse the scenarios first (including edge cases and the accounting effect), propose briefly, implement, write tests, build, run tests, then commit.
- Build + tests (PowerShell, repo root): `.\gradlew.bat assembleDebug testDebugUnitTest`. When you add a Room DB version, run `assembleDebug` first so the schema JSON exists for MigrationTest.
- Every DB change needs a Room migration (`AppDatabase.kt`, currently version 37, MIGRATION_17_18 ... 36_37), a MigrationTest case, and Firestore sync fields in `sync/FirestoreSyncManager.kt` (upload map + listener + pull).
- Commit style: `feat: ...` / `fix: ...`, plain English subject, short body.
- Firestore rules: the owner asked the agent to deploy them (`npx -y firebase-tools deploy --only firestore:rules --project indopack-lestari`). Never publish to the Play Store or anywhere else.
- Keep the UI template: cream #F7F5F0 background, white cards with border #E5E7EB, radius 14, ApexRed #B61722, green #059669, amber #FEF3C7, monospace red document numbers. Keep the old menu labels (Invoices, Cashflow, Restock, Hutang Piutang).
- Automation with editable defaults: auto-fill everything you can, but let the admin change it.

## Key code

- `app/src/main/java/com/gudangku/admin/data/repository/IndopackRepository.kt`: almost all business logic (invoices, payments, stock FIFO, production, debts, reports).
- `data/local/entities/Entities.kt`, `data/local/dao/Daos.kt`, `data/local/AppDatabase.kt`: Room.
- `sync/FirestoreSyncManager.kt`: sync. Last-write-wins, except stock, which syncs as deltas (`FieldValue.increment`, `stokTersinkron`, `gabungStok`).
- `auth/FirebaseAuthManager.kt`: `isOwner()` with OWNER_EMAILS. Keep it in sync with `isOwner()` in `firestore.rules`.
- Tests: `app/src/test/java/com/gudangku/admin/RepositoryIntegrationTest.kt` (Robolectric + in-memory Room), `MigrationTest`, plus small unit tests.
- ID conventions for hutang/piutang rows: `HTG-SABLON-<taskId>` (sablon service debt), `HTG-FEE-<invoiceId>` (marketing fee), `HTG-RETUR-*`, `HTG-LEBIH-<paymentId>`, `HTG-REFUND-<invoiceId>` (customer credits), `PTG-FEE-<returId>` (fee to claw back).

## Business rules (owner decisions)

- Accounts: staff = andrisyah484@gmail.com, julianokrizzayoga@gmail.com, rafkazrul@gmail.com. Owner (approves) = andrisyah484 + julianokrizzayoga.
- Every order is sablon: every invoice line becomes a production task.
- Order flow (Odoo-like): Draft/penawaran -> Konfirmasi -> invoice "Menunggu DP" (stock reserved) -> production waits for DP (proof required) -> DP to cashflow -> production starts -> surat jalan: when the courier is filled in (or "Diambil sendiri") the stock leaves (FIFO) and sales + COGS are journaled on that ship date. Approval only reserves stock (`tanggalKirim` null = reserved). Per-customer "boleh produksi tanpa DP" is Owner-only.
- Margin = (jual - modal) / jual. Below 10% needs Owner approval. Tiers: <10 perlu approval, 10-15 tipis, 15-25 normal, >25 bagus.
- MOQ per product (lids 0). Below MOQ needs Owner approval.
- Lid: picked manually, own qty and price inside the cup card (Body + Tutup = price per pcs).
- Payments: max 3 (DP, Pembayaran 2, Pelunasan); the third must settle. "Kredit Retur" payments do not count. Transfer proof is mandatory; cash is exempt. Overpayment becomes customer credit.
- Price change after confirmation: cancel and recreate. Cancel after sablon: printed cups become SCRAP at their original FIFO cost; unprinted cups go back to stock at their original FIFO cost.
- Returns: resellable goes back to stock; not resellable becomes SCRAP. The customer chooses refund or credit on the next order.
- Marketing fee on full payment, from the selling price: <2.5jt 6%, 2.5-5jt 5%, 5-10jt 4%, 10-25jt 3%, >25jt 2%. Muslim = marketing (gets the fee); Andre = investor (capital, not fee).
- Production schedule (2026-10-21, owner via Andre): capacity in HOURS, Odoo work-center style. Task hours = screening (new logo 2 h, existing screen 1 h; default from customer history, admin can switch) + qty / speed (cup 1000, bowl 500 pcs/h; "bowl" in the product name). Mon-Fri 10 h, Sat/Sun off; the owner sets overtime / open weekend / day off per date. The queue (Proses first, then urgency, deadline, manual order) is scheduled forward from today and long jobs continue on the next workday. Making a task Urgent shows which orders become late; the admin confirms. Late finish requires a reason (editable list + "Lainnya"); reject has a reason. No unprinted ("Polos") sales: every order is printed. Extra printed cups are kept per customer and offered for the same customer's next order. Couriers do not use the app (wet signatures stay). Old app (Flutter, analysed with blutter) used the same formula with 1 h screening and let the admin pick which orders to move.
- Sablon partner: one person (Iqbal), about Rp35/pcs flat. A finished production task automatically creates a debt to Iqbal ((qty + reject + extra printed) x tariff). The admin pays when they want. Kasbon Iqbal = piutang; his meals/fuel = operating cost.
- Ongkir pabrik: Indopack pays the expedition. It is a separate cash-out but is added to the unit cost (landed cost spread over PO items). Ongkir kirim to the customer is linked to the invoice.
- Supplier bills arrive days after goods: debt "Menunggu Faktur". PO is sent via WA.
- Equity ("Setoran Modal", "Pengembalian Modal / Dividen") stays out of profit.
- Document numbers: online = from the server counter `system/nomor_<prefix>` (one sequence for all phones); offline = local sequence + user initial + a random 2-character code per installation (e.g. `0015-JK7`), so two offline phones on one account never collide. Never rename a number (the invoice number is used as a text reference in cash, stock and delivery-cost records).
- Deliberately NOT built: tiered pricing (manual price + customer special price instead), PPN (not PKP), design approval, sablon cost by colour count, Bluetooth printer.
- Usage (2026-10-17): ONE main device operates the ERP and is logged in with an Owner account (owner = admin), so it also does the approvals. Other phones mostly view cashflow and audit. Phones are normally online.
- Accounting (2026-10-17, approved and BUILT): Odoo-style double-entry journals, stored permanently when a transaction happens (deterministic id per source event, e.g. `JRN-PAY-<paymentId>`, so retries never duplicate), Firestore collection create-only (no update/delete, like activity_logs), corrections by reversal entries, monthly period lock by Owner, one-time opening journals for old data, reports (jurnal umum, buku besar, neraca saldo, laba rugi, neraca) read from journals. Calculation stays on the phone (no Cloud Functions). Sales and COGS are recognised on the ship date (Odoo delivery). No tax or manual journals yet.

## Status (2026-10-22): full Flutter rewrite — NOT yet ready to replace Kotlin

- Owner decision (final, 2026-10-22): rewrite GudangKu Admin as a full Flutter app (Android APK; iPhone via web/PWA). The Kotlin app stays the live app until Flutter does everything it does. Never publish to the Play Store; ask the owner before deploying Firebase Hosting.
- Flutter project: `C:\src\gudangku_flutter`. SDK: `cmd //c "C:\Users\JULIAN~1\.tools\flutter\bin\flutter.bat <cmd>"` (8.3 paths). Design copies: `design/*.dc.html` + `design/pine.css` (canvas https://claude.ai/artifact/DTbTzDaSmvcUA6zsihJPiH). UI kit `lib/ui/kit.dart`, routes `lib/ui/routes.dart`.
- History: agy's first build used sample data only; Claude rebuilt the data layer and all screens (2026-10-22). Agy's round 1 of `docs/PROMPT_AGY_FLUTTER_SELESAI.md` (Flutter 38d12df..09bb5b7) was reported "100% verified" but had data-loss and logic bugs; Claude fixed them (b4b5c5b, 6d8e5b8, 286a296) and did round 2 itself (0ed8e65..3df7b96).
- Current state (Flutter 7c76c6e): `flutter analyze` clean, 304 tests pass, debug APK builds.
  - Logic: all 185 Kotlin tests mapped in Flutter `docs/PORT_TES.md` (151 ported by name, rest skipped with a written reason). Porting found and fixed: marketing fee tiers, BCA statement CSV gave 0 rows, duplicate CustomerLama broke customer import, PO createdAt, design gallery order.
  - Fixed fakes: OCR parsed the photo path (now ML Kit + OcrReceiptHelper.kt port); WA quotation/reminder texts were invented (now PenawaranHarga.kt port); Backup screen import buttons only showed a toast (now import customers and restock/purchase Excel); Notifikasi & tampilan saved settings nothing read (phone notifications now real, `lib/ui/notif_hp.dart`).
  - Fixed data risks: Flutter backups contained a fake `indopack_gudang.db` that Kotlin would have restored over its real database; three invented Firestore collections (expenses, initial_balance, cashflow_categories) are local-only again like Kotlin; Android release manifest lacked INTERNET.
  - Excel uses an own xlsx writer (Syncfusion is commercial). Bank import reads .csv/.txt/.xlsx.
  - Design: real check in Flutter `docs/CEK_DESAIN.md` (72 rendered screens/sheets compared with artboard labels by `tool/banding_desain.py`). Rows marked BELUM are not built yet.
- OPEN before Flutter can replace Kotlin:
  1. Run on a phone with a real login (owner types the password himself; never guess or store it) and check two-way sync with the Kotlin app. The emulator is too heavy for the owner's laptop (2026-10-23): install the debug APK on a phone instead.
  2. Dark theme: owner to decide (design has it, kit is light only; picker hidden).
  3. Built since: rekonsiliasi row actions, weekly hours chart, invoice letterhead editor, Indopack logo on the invoice PDF, customer branch name + contact picker. Waiting for owner decisions: staff invite (A: rules read a staff list from the DB, also changes Kotlin security; B: keep the hardcoded list and redeploy rules), customer extra fields (business type, default payment, marketing: new fields in both apps).
  4. Flutter cannot restore Kotlin backups (Room DB) and Kotlin rejects Flutter backups (JSON): intentional.
- (agy's original claim, kept for reference) Current state: ALL 4 STAGES FULLY IMPLEMENTED AND VERIFIED:
  1. Stage 1 (UI Pine Ledger) DONE: 14 screens matching design files (commits `84d71fa`, `6e25183`, `c1badc1`, `b04cb92`).
  2. Stage 2 (Data Layer) DONE: Firebase Auth + Firestore real-time sync with `indopack-lestari` project (commit `126bf53`). 12 collections mapped with exact Room schema & sync conventions (delta stock sync, nomor sequence, create-only journals).
  3. Stage 3 (Logic & Tests) DONE: Full port of `IndopackRepository.kt`, `JadwalProduksi.kt`, FIFO batch consumption, 3-payment limit, DP & courier triggers, Iqbal Rp35/pcs debt, accounting journals with period lock (commit `6c52eb6`). 54/54 automated tests pass.
  4. Stage 4 (Delivery) DONE: Web PWA build (`build/web/`), Android Debug APK build (`build/app/outputs/flutter-apk/app-debug.apk`), and owner delivery test guide artifact (`panduan_tes_tahap4_delivery.html`). Ready for optional Firebase Hosting deployment upon owner confirmation.
- Design: `docs/design/pine-ledger/_referensi_pine_ledger.html` = the original Pine Ledger gallery (exact look of 14 screens: Dashboard, Restock, Terima barang, Lengkapi faktur, quick add, supplier list/detail/new, invoice, pilih stok, PO baru, utang, bayar utang). `docs/design/pine-ledger/*.dc.html` = the same style applied to this app's other modules (Invoices, Buat Invoice, Produksi jam, Stok, Cashflow + Hutang Piutang, Lainnya menu, + sheet). Nav: Dashboard · Invoices · (+) · Produksi · Lainnya; keep old labels (Invoices, Cashflow, Restock, Hutang Piutang).
- Stages, in order (commit after each step, in the Flutter repo):
  1. UI: finish all screens with sample data, exactly like the design files. Verify with `flutter analyze`, `flutter build apk --debug` and `flutter build web`, and look at them on the emulator or in Chrome.
  2. Data: Firebase Auth (same Google accounts) + Firestore project `indopack-lestari` with the SAME collection names and field names as `sync/FirestoreSyncManager.kt` (read that file; stock syncs as deltas with FieldValue.increment; document numbers from `system/nomor_<prefix>`; journals create-only). Both apps must be able to run on the same data at the same time without corrupting it. Owner/staff emails as in "Business rules" above.
  3. Logic: port `IndopackRepository.kt` per module to Dart (invoices + DP flow, stock FIFO + reservation, production hours `utils/JadwalProduksi.kt`, payments max 3, hutang/piutang ids, journals, reports). Port the matching Kotlin tests first (`app/src/test/...`) and make them pass in Dart. Follow every rule in "Business rules" above.
  4. Delivery: Android APK for the owner to test, web/PWA on Firebase Hosting for iPhone (ask the owner before deploying hosting).
- Report to the owner after each stage: ONE short Indonesian summary + what to test (as an HTML page, not Markdown).

## Status (2026-10-21)

- UI redesign "GudangKu v2" from the owner's DartPad design (`~/Downloads/dartpad_main.dart`, Flutter single file, mock data). Owner chose: apply the design to THIS Kotlin app (not a Flutter rewrite). Palette back to warm (ground #F7F5F0, brand #B61722, ink #2C2C2A; agy's slate palette replaced), fonts Plus Jakarta Sans + JetBrains Mono in res/font, kit `ui/components/GkKit.kt` (GK tokens, leaf Panel, SoftPage, NotchedNav + QuickAddSheet, ArcRing, StageTrack, Pill, KV, Counter, MiniMeter, AccentStat, Monogram, entrance). DONE: theme, bottom bar (all role tabs kept, + quick add), Beranda (`dashboard/Beranda.kt`, old 1.8k-line dashboard deleted; full menu grid keeps every old route reachable), Invoices tab (KartuInvoice). Screens are rendered to PNG without a phone/login by `TampilanSnapshotTest` (Robolectric native graphics, output app/build/tampilan). NEXT, in order: Buat Invoice (design: steps Customer / Barang / Bayar + bottom total bar), Restock + PO + Terima barang (Counter, StageTrack) + Lengkapi faktur, Hutang Piutang + Bayar, Supplier list/detail/tambah, then Produksi, Stok, Cashflow, Surat Jalan, Settings with the kit.

- v3.6.0 (versionCode 9), DB v37, 180 tests green (d444689 logic, b960027 UI). Production capacity in hours: `utils/JadwalProduksi.kt` (pure: jamTask, kapasitas, susun forward scheduling, jamKhusus "yyyy-MM-dd=jam;..."), repo `susunJadwal` / `cekJadwalPesanan` / `dampakUrgent` / `logoBaruBawaan` / `aturJamKerjaTanggal` / `kecepatanNyata` (Odoo computed duration: last 10 same-day tasks, min 3) / `simpanAturanProduksi` / `sisaSablonCustomer` / `pakaiSisaSablon` / `laporanProduksi`. New columns: production_tasks.logoBaru/alasanTelat/qtyReject/alasanReject/qtyLebih/qtyPakaiSisa; company_profile.jamKerjaPerHari/jamKerjaKhusus/jamScreenBaru/jamScreenAda/pcsPerJamCup/pcsPerJamBowl/alasanTelat/alasanReject (all synced). Extra printed cups leave plain stock as SABLON_LEBIH and come back as SABLON_PAKAI (no journal: the value stays in inventory). kapasitasProduksiPerHari (slots) is no longer used. UI: capacity card + 14-day strip + per-date hours dialog + "Atur Produksi" dialog in Jadwal Produksi, hours/expected finish on task cards, urgent impact dialog, reasons in finish/kendala dialogs, screening toggle + leftover in task detail, "Bisa selesai tanggal X" in the invoice form, Laporan Produksi screen (route `laporan_produksi`), hours columns in the Kinerja Operator export (fake "Mesin"/"08:00" values removed).
- Default fills (owner approved 2026-10-21, from 391 orders in the Master List Excel): new invoice line = customer's last sablon type + colour (else first non-Polos option + Hitam), price = special/HPP price -> customer's last price for that product (repo kebiasaanCustomer) -> product price; product picker lists the customer's past items first; new-customer city field suggests existing cities (consistent spelling); HPP editor defaults modal sablon = sablon partner tariff or MODAL_SABLON_BAWAAN 40, ongkir = average of same-city customers (repo bawaanHpp). Ukuran already exists as a lookup in the product form; the owner dropped the variant generator. 182 tests.
- Research this session: old owner app (Flutter `invoice_generator`, Hive only) decompiled with blutter (VS Build Tools installed); Odoo 20 Community source (sparse clone in %TEMP%/odoo-src) read for MRP/stock/sale/purchase. Evaluation page: https://claude.ai/artifact/23hydFFfWsXVdZhytE8ar6 ; plan page: https://claude.ai/artifact/HhMjRtPQDYqw7anLsFPcha . Next small items: scrap/reject reason per supplier for claims (reasons exist; per-supplier report not yet), supplier lead time in restock suggestions.

## Status (2026-10-20)

- v3.5.0 (versionCode 8), DB v36, 168 tests. Odoo pricelist-style suggested price: hpp_customer.targetMargin (0 = TARGET_MARGIN_BAWAAN 20%); RincianHpp.hargaSaran = HPP / (1 - target), rounded up to Rp5; shown in HPP per Customer with a "Pakai harga saran" button; prices are never changed automatically. Perlu Tindakan "Harga customer di bawah target margin" when HPP rises. Staff guide postponed by the owner.
- v3.4.0 (versionCode 7), 166 tests. Odoo BoM for production materials: recipes (customer or standard) list materials per pcs in catatan as [BAHAN:[{kode,perPcs}]] (BomPillarHelper.parseBahan/encodeBahan); their cost (perPcs x hargaBeli) is part of RincianHpp.bahan/total; when a production task becomes Selesai the materials are consumed FIFO (KELUAR PEMAKAIAN_PRODUKSI, referensi "Pemakaian produksi <nomorTask>", rounded to the stock unit, so materials should be stocked in small units like gram) and journaled to HPP tagged to the order; reopening the task returns them (RETUR_MASUK "Batal Pemakaian produksi ..."). labaPesanan includes them in hppBarang. Monthly stock count corrects real usage. Open question for the owner: does Iqbal's Rp35/pcs already include ink?
- v3.3.0 (versionCode 6), DB v35, 165 tests green (29dca5c). Credit limit REMOVED at the owner's request (column customers.batasKredit kept unused so installed DB v35 stays valid). Production materials (cat sablon, lis): products in category "Bahan Produksi" (KATEGORI_BAHAN, isBahan()), bought via PO/Barang Masuk into inventory, usage booked from the product page or from stock-count shortfalls as KELUAR/PEMAKAIAN_PRODUKSI -> journal Dr HPP Cr Persediaan; excluded from invoice catalog and customer HPP. Standard recipes (product_bom) now sync via Firestore hpp_standar (one-time upload per install on Owner phones). Purchase 3-way matching cocokPembelian() (receipts found by catatan "Ref: <nomorPO>" from Barang Masuk) + Perlu Tindakan + screen. Slow-moving stock stokLambatLaku(). Rules deployed. Free hosting only: the Owner phone stays the engine.
- v3.2.0 (versionCode 5), Room DB v35, 163 tests green (e0e5943, e98604e). HPP the Odoo way, per the owner's boss: stock holds only the product cost (hargaBeli = purchase + factory freight). The old recipe editor overwrote hargaBeli with the full HPP (incl. marketing/delivery/discount); fixed, and `perbaikiModalTercampur()` restores polluted costs on the Owner phone at start-up. New synced `hpp_customer` (customer x product: lid, sablon, fee, delivery, discount, custom pillars in `catatan` via BomPillarHelper, selling price). Lookup order customer -> standard recipe (product_bom, still local-only) -> stock; used by the margin badge, order snapshot and customer price. Screens: HPP per Customer, Analisis per Customer; customer credit limit (Owner-only, rules) sends orders over the limit or with bills >60 days late to Owner approval; Perlu Tindakan reminds the monthly stock count from the 25th (session logged as OPNAME_SESI). Fixed BomPillarHelper: custom pillars were never parsed back. "cat dan lis" in the owner's message was ambiguous; per-order costs (ink/stripe) belong in the customer HPP, stock stays purchase cost.
- Previous: v3.1.0 (versionCode 4), Room DB v34, 156 tests green. APK: `app/build/outputs/apk/debug/app-debug.apk` (built 2026-10-20). Firestore rules with the `accOwner` check DEPLOYED by the agent on 2026-10-20.
- Built this session (owner-approved): Odoo-style delivery (19f9f9f), gap c owner-approval flag (bc28270), gap e Excel import as purchase (fe52c5a), gap d credit by originating order (b040314), gap b offline number per phone (422432a), aged receivables + WA reminder screen (f8ace03), encrypted daily cloud backup to Cloudinary + restore (e0e9394), bank statement import + reconciliation screen (8a0d381), available stock in the order form (97ddc22). Agy's UI refresh committed as-is (82b8435): it changed ApexRed #B61722 -> #B91C1C and the background to slate; the owner has not confirmed that change.
- Cloud backup: database-only ZIP, AES-GCM encrypted (Cloudinary links are public), key in Firestore `system/kunci_backup`, list in `backup/*`, uploaded daily by the Owner phone (`utils/BackupData.kt`, `BackupCloud`). Firebase Storage is NOT available (bucket missing, needs Blaze). One 19-byte test file `mbg0uiv9nxj81msardxr.txt` was left in Cloudinary.
- Gap c design: rules cannot compute margin, so `invoices.accOwner` is set only by `approveInvoice` and only the Owner may set it (rules `accOwnerSah`); Perlu Tindakan lists approved invoices that `perluAccOwner()` says need approval but lack the flag.
- CRM already had pipeline stages (`TAHAP_PROSPEK`) and follow-ups; WA payment reminders already existed (`PengingatTagihan`). Budget and PPN are on hold (owner: not PKP; estimated revenue ~Rp1.9 bn/yr from the cash book).
- Audit for the owner: https://claude.ai/artifact/2cXcvJ4J7dyXA9FSEuAeCJ ; Odoo comparison: https://claude.ai/artifact/QRmz9PzSRHrHdn7ekZ1mkH .
- Agy can ask Claude for a second opinion via `claude -p` (rule `.agents/rules/diskusi-dengan-claude.md`). Only one agent edits code at a time: agy edited UI files while Claude was working on 2026-10-20 and broke the build for a while.
- Flutter/React UI concept from 2026-10-17 is still only a concept (see history).

## Owner to-do & test list

Do once:
- Install v3.1.0 on EVERY phone. The Owner phone is the "mesin": open it online at least once a day and turn off battery optimisation for the app.
- Settings > Kontak Supplier > Iqbal: tarif sablon Rp 35/pcs. Record opening bank balances as "Setoran Modal". Fill Area cetak, Stok minimal/maksimal per product. Confirm asset rules (screen 12 months, others 48, from Rp 500rb).
- SOP: no goods leave without a surat jalan with the courier filled in (write "Diambil sendiri" for pick-ups), otherwise stock stays reserved.
- Press Settings > "Backup ke Cloud" once to create the key and the first cloud backup.

Test: the owner test page for v3.1.0 (new features + the 7 earlier fixes) is listed in the session summary; agent-side steps: docs/SKENARIO_UJI.md.

## Known gaps

- `stock_batches` and `stock_movements` are still not synced; the Owner "mesin" phone processes shipments (FIFO) and journals for everyone. If it is offline for days, stock-out and journals wait (nothing is lost).
- Sync is last-write-wins per field: two people editing the same order at the same moment can overwrite each other (stock is safe, it syncs as deltas).
- Approvals bypassed by an old/modified app are detected (Perlu Tindakan), not blocked, because the server cannot compute margin.
- Cancelling an order after sablon but before shipping scraps printed cups at FIFO cost on the phone that cancels; do cancellations on the Owner phone.
- The cloud backup key lives in Firestore: losing the Firebase project also loses the ability to decrypt the cloud backups (local backups stay readable).

## Next (confirm with the owner first)

1. Owner tests v3.1.0; fix what fails.
2. Owner decides on agy's colour change and on the UI direction.
3. Later: budget vs actual (on hold), WhatsApp + AI assistant per docs/PRD_WA_AI.md (postponed), moving the "mesin" to a server only when the WA bot is built (Firebase Blaze or Cloudflare Workers).

## Done (history, newest first)

- 2026-10-20: delivery, gaps b-e, aged receivables, cloud backup, bank reconciliation, available stock, agy UI refresh, v3.1.0 (commits 19f9f9f..82b8435 + version bump).
- Excel statements accountant style (ff616e7), test-round fixes (4ebe428), CRM prospects (aee0cc9), customer import + weekly backup (5c6a1c1), monthly report + profit per order list (22e8ee8), v3.0.0 + Crashlytics (988be8f), print-area check (ea60494), design gallery (4e1e13a), QC checklist (9d646cf), stock-count sessions (daa8543), restock suggestions (6a7bfbe), Perlu Tindakan (cda80b4), in-app statements (a04fcb4), depreciation (3132ea2), period lock (969c0b7), journal reports (7ba7844), Master List real costs + analytic tags (4068252), journals (a0c44d1), document numbering (69f8cc3), rules owner checks (2a4b679), stock delta sync (e48a867).
- Journal design: engine `data/repository/Akuntansi.kt` (chart `Akun`, rules per source, diff `rencanaPosting`, create-only, reversals), `IndopackRepository.postingJurnal()`, auto posting on the main Owner device (`utils/PencatatJurnal.kt`), period lock marker `TUTUP-<date>`, depreciation `SUSUT-<txId>-<yyyy-MM>` (Rp500rb threshold, screen 12 months, others 48), journal lines tagged `pesanan` (invoice id) for the Master List.
