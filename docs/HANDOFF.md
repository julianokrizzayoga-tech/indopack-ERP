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
- Accounting (2026-10-17, approved and BUILT): Odoo-style double-entry journals, stored permanently when a transaction happens (deterministic id per source event, e.g. `JRN-PAY-<paymentId>`, so retries never duplicate), Firestore collection create-only (no update/delete, like activity_logs), corrections by reversal entries, monthly period lock by Owner, one-time opening journals for old data, reports (jurnal umum, buku besar, neraca saldo, laba rugi, neraca) read from journals. Calculation stays on the phone (no Cloud Functions). No tax, bank reconciliation or manual journals yet.

## Status (2026-10-17)

- All agreed batches 1-6 are done, plus the 10 accounting gaps and the Odoo-style journal system. 143 tests green. App versionCode 3 / 3.0.0. Room DB v33.
- Firestore rules are DEPLOYED (owner ran the deploy; re-running `npx firebase-tools deploy --only firestore:rules` said "already up to date"). firebase.json/.firebaserc point to project `indopack-lestari`; the CLI on this PC is logged in as julianokrizzayoga.
- Crashlytics SDK is in the app; reports appear in the Firebase console after v3.0.0 runs. Nothing to enable manually.
- Owner test round 1 (2026-10-17, tutorial page https://claude.ai/artifact/9Dg834vCK83KEJvSjUDe79): 13 passed, 7 failed, 37 not tried. All 7 fixed in 4ebe428 / ff616e7:
  - customer list "+ Baru" pushed off-screen (Prospek/Impor/Ekspor now in a menu)
  - money fields with thousand separators got the text keyboard and stuck at "3.000" (now number keyboard; this also made debt payments too small)
  - debt payments now keep the transfer proof
  - invoice list counted the planned DP as paid; confirmed orders without payment now show "MENUNGGU DP"; Perlu Tindakan refreshes on data changes
  - logo size field shows on every cup line
  - supplier-invoice dialog explains what to fill in
  - Buku Kas export crashed (duplicate "Neraca" sheet), fixed in ff616e7
- Excel financial statements are accountant/Odoo style (`export/LaporanKeuanganExcel.kt`): letterhead, grouped accounts, subtotal lines, double-underlined totals, negatives in parentheses, A4 print setup. Sample: `~/Downloads/Contoh Laporan Keuangan GudangKu.xlsx`.
- Latest APK: `app/build/outputs/apk/debug/app-debug.apk` (rebuild before handing over). An emulator exists (`Medium_Phone_API_36.1`); testing on it needs the owner to log in and writes TES data into the real Firestore, so ask first.
- Flutter example UI (dummy data, separate from this app): `../contoh-flutter-invoice/`. Flutter SDK is not installed on this PC.
- NEW UI concept (2026-10-17, owner asked for a fresh design, red kept as brand): React prototype https://claude.ai/artifact/AKcgXDkspps7nosB34T7BK and the same design in Flutter at `../contoh-flutter-baru/` (lib/main.dart, lib/pesanan.dart, test/pesanan_test.dart; never run, no Flutter SDK). Direction from taste-skill "type-only-statement": Newsreader numbers/headlines + Figtree UI, tone blocks instead of borders/shadows, red #C8102E only for actions and key numbers. Screens: Beranda (tasks as big-number rows), Pesan (type the order like a WA chat, it is parsed into cup + lid + sablon with margin tier/MOQ; this was the agent's own idea for the demo, the owner never asked for it, so it is NOT a planned feature), Stok (ledger, restock suggestion + PO), Laporan (P&L from journals, consistency checks). Waiting for the owner's verdict before touching the real app.
- Agent tooling: Claude Code has 79 extra skills in `~/.claude/skills` (Addy Osmani agent-skills, superpowers, Matt Pocock, Karpathy) with a "one skill per need" routing table in `~/.claude/CLAUDE.md`; hooks from those packs were NOT installed. Antigravity does not see them (it reads `.agents/skills`). graphify graph in `graphify-out/` was refreshed (run `graphify update .` after code edits).

## Owner to-do & test list

Do once:
- Install the latest APK on EVERY phone (stock delta sync, journals, today's fixes). Bump versionCode for every release.
- Settings > Kontak Supplier > Iqbal: tarif sablon Rp 35/pcs.
- Record opening bank balances as "Setoran Modal".
- Every cup product: fill Area cetak maks (cm, e.g. 8x6).
- Every product: fill Stok minimal / Stok maksimal (default min 1000 makes many suggestions, especially lids).
- Confirm asset rules: screen sablon 12 months, other equipment 48, assets only from Rp 500rb (screen at Rp 157-191rb is expensed now).
- Approve invoices only from the main ERP phone (FIFO lives there).

Test: continue the tutorial page above (re-test the 7 fixed steps first). Agent-side copy of the steps: docs/SKENARIO_UJI.md. The Laporan screen is opened from Beranda > card "Ikhtisar Performa Operasional" > "Buka Laporan Lengkap" (owner found it hard to find; a quick-action button was offered, not built).

## Known gaps

- `approveInvoice` deducts stock and consumes FIFO batches on the phone that approves. Batches are not synced. Fine while approvals are done on the main device (owner = admin). Fix only if someone approves from another phone: sync `stock_batches`, or let approval change only the status.
- `stock_batches` and `stock_movements` are not synced between phones, so FIFO-based numbers are computed on the main device; viewers get them through synced journals.
- Two phones on the same account, both offline, can still get the same document number.
- Firestore rules allow a brand-new invoice to be created already "Disetujui" (the server does not check margin).
- Customer credit (kredit retur) is matched by customer name.
- Imported Excel restock rows are journaled as opening stock (equity), not purchases; real purchases must go through Barang Masuk.

## Next (confirm with the owner first)

1. Owner re-tests v3.0.0 with the tutorial page; fix what fails.
2. UI direction is OPEN. Owner wants a nicer UI and asked about Flutter vs React. Recommendation given: redesign screens in Compose first (no rewrite); if iOS is needed, Kotlin Multiplatform + Compose Multiplatform (reuses the tested logic); a Flutter rewrite only after v3 is stable, module by module (Flutter fits this app better than React Native). Owner asked about Google Stitch: the agent cannot operate Stitch; designs can be made in a Claude Design canvas (earlier canvas: https://claude.ai/artifact/3CNfBfgmedHRwwttDqGKsg) or Figma for approval before coding.
3. WhatsApp + AI assistant per docs/PRD_WA_AI.md (bot reads + creates drafts only in the existing Firestore; Claude Haiku; daily chat quota). Test plan: docs/SKENARIO_UJI_WA.md. Owner must prepare a dedicated bot number + Meta Business verification.
4. Sync `stock_batches` + `stock_movements` only if a second device starts doing transactions.

## Done (history, newest first)

- Excel statements accountant style (ff616e7), test-round fixes (4ebe428), CRM prospects (aee0cc9), customer import + weekly backup (5c6a1c1), monthly report + profit per order list (22e8ee8), v3.0.0 + Crashlytics (988be8f), print-area check (ea60494), design gallery (4e1e13a), QC checklist (9d646cf), stock-count sessions (daa8543), restock suggestions (6a7bfbe), Perlu Tindakan (cda80b4), in-app statements (a04fcb4), depreciation (3132ea2), period lock (969c0b7), journal reports (7ba7844), Master List real costs + analytic tags (4068252), journals (a0c44d1), document numbering (69f8cc3), rules owner checks (2a4b679), stock delta sync (e48a867).
- Journal design: engine `data/repository/Akuntansi.kt` (chart `Akun`, rules per source, diff `rencanaPosting`, create-only, reversals), `IndopackRepository.postingJurnal()`, auto posting on the main Owner device (`utils/PencatatJurnal.kt`), period lock marker `TUTUP-<date>`, depreciation `SUSUT-<txId>-<yyyy-MM>` (Rp500rb threshold, screen 12 months, others 48), journal lines tagged `pesanan` (invoice id) for the Master List.
