# GudangKu Admin: handoff for the next agent

Read this whole file before changing code. Update the "Status" and "Next" sections at the end of every session.

## Who and what

- Owner of Indopack Lestari (cup + sablon/screen-printing distributor, B2B). Speaks casual Indonesian ("gw/lu"). Reply in Indonesian, short and plain, no jargon without explanation. "lanjut" = continue with the next agreed item.
- App: GudangKu Admin, Android, Kotlin + Jetpack Compose + Room + Firestore realtime sync. An ERP that uses Odoo as a reference, adapted to Indopack's real cases.
- Owner's real data for reference (read-only): `~/Downloads/(2025-  2026) Pencatatan Bulanan IPL (4).xlsx` (monthly cash book), `(MAY 2025- MAY 2026) Master List Customer IPL.xlsx` (orders + HPP columns).

## How to work here

- Before deciding anything about business behaviour, check the rules below. If a case is not covered, ask the owner, then add the answer here.
- For each feature: analyse the scenarios first (including edge cases and the accounting effect), propose briefly, implement, write tests, build, run tests, then commit.
- Build + tests (PowerShell, repo root): `.\gradlew.bat assembleDebug testDebugUnitTest`. When you add a Room DB version, run `assembleDebug` first so the schema JSON exists for MigrationTest.
- Every DB change needs a Room migration (`AppDatabase.kt`, currently version 33, MIGRATION_17_18 ... 32_33), a MigrationTest case, and Firestore sync fields in `sync/FirestoreSyncManager.kt` (upload map + listener + pull).
- Commit style: `feat: ...` / `fix: ...`, plain English subject, short body.
- Never deploy or publish anything yourself (Firestore rules, Play Store). The owner deploys.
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
- Order flow (Odoo-like): Draft/penawaran -> Konfirmasi -> invoice "Menunggu DP" (stock reserved) -> production waits for DP (proof required) -> DP to cashflow -> production starts. Per-customer "boleh produksi tanpa DP" is Owner-only.
- Margin = (jual - modal) / jual. Below 10% needs Owner approval. Tiers: <10 perlu approval, 10-15 tipis, 15-25 normal, >25 bagus.
- MOQ per product (lids 0). Below MOQ needs Owner approval.
- Lid: picked manually, own qty and price inside the cup card (Body + Tutup = price per pcs).
- Payments: max 3 (DP, Pembayaran 2, Pelunasan); the third must settle. "Kredit Retur" payments do not count. Transfer proof is mandatory; cash is exempt. Overpayment becomes customer credit.
- Price change after confirmation: cancel and recreate. Cancel after sablon: printed cups become SCRAP at their original FIFO cost; unprinted cups go back to stock at their original FIFO cost.
- Returns: resellable goes back to stock; not resellable becomes SCRAP. The customer chooses refund or credit on the next order.
- Marketing fee on full payment, from the selling price: <2.5jt 6%, 2.5-5jt 5%, 5-10jt 4%, 10-25jt 3%, >25jt 2%. Muslim = marketing (gets the fee); Andre = investor (capital, not fee).
- Sablon partner: one person (Iqbal), about Rp35/pcs flat. A finished production task automatically creates a debt to Iqbal ((qty + reject) x tariff). The admin pays when they want. Kasbon Iqbal = piutang; his meals/fuel = operating cost.
- Ongkir pabrik: Indopack pays the expedition. It is a separate cash-out but is added to the unit cost (landed cost spread over PO items). Ongkir kirim to the customer is linked to the invoice.
- Supplier bills arrive days after goods: debt "Menunggu Faktur". PO is sent via WA.
- Equity ("Setoran Modal", "Pengembalian Modal / Dividen") stays out of profit.
- Document numbers: online = from the server counter `system/nomor_<prefix>` (one sequence for all phones); offline = local sequence + user initial (e.g. `0015-J`). Never rename a number (the invoice number is used as a text reference in cash, stock and delivery-cost records).
- Deliberately NOT built: tiered pricing (manual price + customer special price instead), PPN (not PKP), design approval, sablon cost by colour count, Bluetooth printer, bank reconciliation screen.
- Usage (2026-10-17): ONE main device operates the ERP and is logged in with an Owner account (owner = admin), so it also does the approvals. Other phones mostly view cashflow and audit. Phones are normally online.
- Accounting direction (2026-10-17, proposed, waiting for the owner's go): Odoo-style double-entry journals, stored permanently when a transaction happens (deterministic id per source event, e.g. `JRN-PAY-<paymentId>`, so retries never duplicate), Firestore collection create-only (no update/delete, like activity_logs), corrections by reversal entries, monthly period lock by Owner, one-time opening journals for old data, reports (jurnal umum, buku besar, neraca saldo, laba rugi, neraca) read from journals. Calculation stays on the phone (no Cloud Functions). No tax, bank reconciliation or manual journals yet.

## Status (2026-10-17)

- ALL agreed batches 1-6 are done, plus the 10 accounting gaps and the Odoo-style journal system. 142 tests green. Last commits: 69f8cc3 (document numbering), 2a4b679 (Firestore rules owner checks), be3a761 (laba per pesanan + Neraca sheet), 5718e24 (accounting fixes), e48a867 (stock delta sync).
- Owner must still: deploy `firestore.rules`; update the app on every phone (stock delta sync needs all phones on the new version); set Iqbal's tariff to 35; record opening bank balances as "Setoran Modal".
- Flutter example UI (dummy data, separate from this app): `../contoh-flutter-invoice/`. Flutter SDK is not installed on this PC.

## Owner to-do & test list (owner asked to get one summary at the end, test everything at once)

Do once:
- Deploy rules: run `npx firebase-tools login` once on this PC (browser), then `npx firebase-tools deploy --only firestore:rules` (firebase.json + .firebaserc point to project indopack-lestari).
- Update the app on EVERY phone (stock delta sync, journals). App is now versionCode 3 / 3.0.0; bump versionCode for every release.
- Firebase console > Crashlytics: enable it for the app (crash reports start after the first launch of v3.0.0).
- Settings > Kontak Supplier > Iqbal: tarif sablon Rp 35/pcs.
- Record opening bank balances as "Setoran Modal".
- Every cup product: fill Area cetak maks (cm, e.g. 8x6).
- Every product: fill Stok minimal / Stok maksimal (default min 1000 makes many suggestions, especially lids).
- Confirm asset rules: screen sablon 12 months, other equipment 48, assets only from Rp 500rb (screen at Rp 157-191rb is expensed now).
- Approve invoices only from the main ERP phone (FIFO lives there).

Test on the phone (full step-by-step scenarios: docs/SKENARIO_UJI.md):
- Laporan: Tutup Buku card, Laporan Keuangan card (‹ › to change month, laba per pesanan list) + Cek Konsistensi, export Buku Kas (sheets Laba Rugi, Neraca, Neraca Saldo, Jurnal Umum, Buku Besar, Cek Konsistensi), export Master List (one row per cup + lid, real costs).
- Customers > Impor: pick the old Master List xlsx -> new customers added, existing names skipped.
- Customers > Prospek: add a prospect, change stage, Chat WA, Jadikan Customer; past follow-up shows in Perlu Tindakan.
- Beranda: Perlu Tindakan card, each row opens the right menu.
- Restock: Saran Restock card + Buat PO.
- Buat Invoice: sablon item -> Ukuran logo field; bigger than the cup's area shows a red warning; task notes show "Logo 6x4 cm".
- Buat Invoice: pick a customer who ordered before -> thumbnails of old designs, tap to reuse. Customer page shows Galeri Desain.
- Produksi: finish a task -> Selesai is disabled until all 4 QC checks are ticked; notes show "QC lulus (4/4)".
- Stok menu: Sesi Opname (banyak barang): count several products, close and reopen (draft kept), Terapkan.
- Order Detail (Owner): Laba Pesanan card incl. bundled lid cost.
- Two phones: journals appear on the viewer phone; numbering online vs offline (`-J` suffix).

## Known gaps


- `approveInvoice` deducts stock and consumes FIFO batches on the phone that approves. Batches are not synced. Fine while approvals are done on the main device (owner = admin, decided 2026-10-17). If someone approves from another phone, that invoice's HPP is computed from that phone's batches and the main device's batches are not consumed. Fix only if that starts happening: sync `stock_batches`, or let approval change only the status.

- `stock_batches` and `stock_movements` are not synced between phones, so FIFO cost (and Laba Pesanan / Persediaan in the Neraca) can differ per phone. Stock quantity itself is synced.
- The Neraca "Laba Ditahan" is a plug (aset - utang - modal), so missing records stay hidden.
- Two phones on the same account, both offline, can still get the same document number.
- Firestore rules allow a brand-new invoice to be created already "Disetujui" (the server does not check margin).
- Customer credit (kredit retur) is matched by customer name.

## Next (in order, confirm with the owner first)

0. AFTER v3.0.0 passes docs/SKENARIO_UJI.md: WhatsApp + AI assistant per docs/PRD_WA_AI.md (bot reads + creates drafts only in the existing Firestore; no Supabase/Flutter). Owner's earlier PRD v1 is replaced by it.

1. Journals (see "Accounting direction"). DONE: engine in `data/repository/Akuntansi.kt` (chart of accounts `Akun`, rules `jurnalInvoice/jurnalKas/jurnalHutangPiutang/jurnalMutasiStok`, diff `rencanaPosting`), `IndopackRepository.postingJurnal()`, Room v29 tables `jurnal` + `jurnal_baris`, Firestore collection `jurnal` (create-only rule), automatic posting without a switch (`utils/PencatatJurnal.kt`): only an Owner phone that has local stock movements posts (= the main device), 3 s after any change to source tables. Old data is journaled on the first run. Journal lines carry `pesanan` (invoice id, Odoo analytic). Master List export (Laporan) = one row per cup + its lid (`gabungTutupKeCup`), costs from `biayaNyataPerBaris` (FIFO line cost + journals tagged to the order), BOM estimate only where a real cost does not exist yet. Reports from journals DONE: Laporan > Buku Kas export adds sheets Laba Rugi, Neraca, Neraca Saldo, Jurnal Umum, Buku Besar, Cek Konsistensi (`IndopackRepository.laporanJurnal`). Period lock DONE: Laporan screen card "Tutup Buku" (Owner) writes marker journal `TUTUP-<date>` (kunci `TUTUP-BUKU`); journals dated in a closed period are posted the day after the lock; lock cannot move back. Depreciation DONE (defaults, owner did not specify; change in `Akuntansi.kt`): cash KELUAR with kategori containing "Aset" and nominal >= BATAS_ASET Rp500rb -> 1400 Aset Tetap, straight-line monthly `SUSUT-<txId>-<yyyy-MM>` (screen = 12 months, others 48) Dr 6400 / Cr 1410; below Rp500rb -> expense 6300. In-app view DONE: Laporan screen (Owner) shows this month's laba rugi, neraca totals and Cek Konsistensi from journals. TODO: confirm asset lifetimes/threshold with owner; then Batch 4-6. Because one device does all transactions and journals sync to the viewer phones, syncing `stock_batches` is not needed for viewers.
2. Sync `stock_batches` + `stock_movements` only if a second device starts doing transactions.
3. Batch 4: Beranda "Perlu Tindakan" DONE (`IndopackRepository.perluTindakan`, card on Dashboard replaces the approvals banner). Reorder suggestions DONE (products.reorderPoint = min, stokMaks = max (0 = 2x min), `saranRestock`/`buatPoDariSaran`, card on Restock screen, Perlu Tindakan entry). Stock-count sessions DONE (`SesiOpnameDialog`, Stok menu > "Sesi Opname (banyak barang)", draft kept in SharedPreferences until applied, `terapkanSesiOpname`). Batch 4 complete.
4. Batch 5: sablon QC checklist DONE (4 mandatory checks in the Selesai dialog, result appended to task catatan). Customer design library DONE (`ui/components/GaleriDesain.kt`: gallery on Customer page, pick an old design in Buat Invoice). Print-area check DONE (products.areaCetak + invoice_items.ukuranLogo as "LxT" cm, `cekAreaCetak` warning on the invoice item card, logo size in the production task notes). Batch 5 complete.
5. Batch 6 (versionCode 3 / 3.0.0 + Crashlytics DONE; auto backup DONE: `utils/BackupData.kt` weekly zip via existing `BackupHelper` (restorable with the existing Restore button), 8 kept in app folder; in-app monthly report DONE: Laporan card has month arrows + laba per pesanan list via `labaPesananPeriode`; CRM DONE: `prospek` table/collection, `ProspekScreen` (Customers > Prospek), stages Baru/Dihubungi/Penawaran/Deal/Batal, Jadikan Customer, follow-up in Perlu Tindakan; Excel import DONE for customers only: Customers > Impor reads the old Master List (`utils/ImporMasterList.kt`), old orders are NOT turned into invoices): in-app Master List report + monthly P&L like the owner's Excel, CRM prospect pipeline, import the old Excel master list, auto backup, versionCode, Crashlytics.
