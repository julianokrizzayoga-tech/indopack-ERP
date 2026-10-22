# Task for agy: finish the GudangKu Flutter app so it can replace the Kotlin app

Read `docs/HANDOFF.md` first ("Business rules" and the 2026-10-22 status). This file is your task list. Do the steps in order. Do not skip the checks.

## Where things are

- Flutter app: `C:\src\gudangku_flutter`. All work happens here.
- Kotlin app: this repo (`gudang-admin-native-kotlin`). It is the reference. Read it; do not change it.
- Flutter SDK: run `cmd //c "C:\Users\JULIAN~1\.tools\flutter\bin\flutter.bat <command>"` from `C:\src\gudangku_flutter`. Use the 8.3 short paths: paths with spaces break the tooling.
- Design: `C:\src\gudangku_flutter\design\*.dc.html` + `design/pine.css`. These are copies of the owner's Claude Design canvas https://claude.ai/artifact/DTbTzDaSmvcUA6zsihJPiH.
- UI kit: `lib/ui/kit.dart`. It matches `pine.css` 1:1. Build every screen from these components. Do not add new colours, fonts or one-off styles.
- Routes: `lib/ui/routes.dart`. Every new screen must be registered here.
- Repository: `lib/core/indopack_repository.dart`. It is a port of `IndopackRepository.kt`.

## Hard rules

1. Only you edit the Flutter repo while you work. Claude does not touch it at the same time.
2. Never change Firestore collection names or field names. Both apps share project `indopack-lestari` and must be able to run at the same time without corrupting each other's data. Stock syncs as deltas. Journals are create-only.
3. Follow every business rule in HANDOFF. In particular:
   - Margin below 10% or below MOQ needs Owner approval.
   - Max 3 payments. Transfer proof is mandatory; cash is exempt.
   - No PPN.
   - No credit limit (it was removed).
   - No unprinted sales.
   - Lids are their own line.
   - Stock leaves when the courier is filled in.
   - Equity stays out of profit.
4. Do not invent features. Do not add options nobody asked for.
5. Never publish to the Play Store.
6. Ask the owner before deploying Firebase Hosting.
7. Never commit or show `~/.gemini/config/mcp_config.json`. Do not touch `~/.claude.json`.
8. No leaked or pirated code.
9. Port the Kotlin behaviour faithfully. When Kotlin and the design disagree on behaviour, Kotlin wins. When they disagree on looks, the design wins.

## Check after EVERY step (no exceptions)

1. `flutter analyze` must say "No issues found!".
2. `flutter test` must show all tests passing. Write the real numbers in the commit message.
3. For a screen: add it to `test/tampilan_test.dart`, run it, open `build/tampilan/<name>.png`, and compare it with the matching `design/*.dc.html` artboard. Fix every visible difference: overflow, wrong spacing, wrong component, missing element.
4. Commit one step at a time with a clear message.
5. Never write "done" unless you ran the checks and saw them pass. If something fails, report the failure output.

## Steps

### 1. Missing repository functions (with tests)

Port these from `IndopackRepository.kt` with the same behaviour:

- `recordReturBarang`, `recordExpense`, `updateOrderStatus`, `updateSuratJalanStatus`, `updateInvoiceDeadline`, `reorderProductionTasks`, `updateProductionTaskUrgency`, `deleteCompletedInvoice`, `ensureDefaultCategories`, `setInitialBalance`.
- Add the tables they need: InitialBalance, Expense, CashflowCategory. They must be stored in `LocalDb` and synced with the same Firestore names as `sync/FirestoreSyncManager.kt`.
- Wire each function to the UI place the Kotlin app uses. For example: retur from Detail order, saldo awal from Cashflow, reorder and urgent in Produksi.

### 2. Port the remaining Kotlin tests

The Kotlin tests are in `app/src/test/java/com/gudangku/admin/` (23 files). Port every test that tests logic to Dart:

- BusinessLogicAndValidation, ComprehensiveScenarioAudit, DashboardMetrics, CashflowFinancial, SuratJalanWorkflow, MakeToOrderDeficit, PaymentTermsAndCreditLock, FifoAndBom, JadwalProduksi, PenawaranHarga, SablonColorOption, AutoIncrementModel.
- Port the remaining ones together with the feature they cover (Excel, PDF data, ImporMutasiBank, Backup, OCR parser).
- Skip MigrationTest (Room only) and TampilanSnapshotTest (Robolectric UI).

If a ported test fails, fix the Dart code, not the test. The Kotlin behaviour is the truth.

### 3. Photo upload

Port `utils/CloudinaryHelper.kt` and `UnifiedStorageManager.kt`. Today, transfer proofs, delivery photos and PO photos are saved as local file paths only (`lib/ui/bukti.dart`). Upload them and store the same URL fields Kotlin stores, so the other phones can see them. Upload must work offline-first: queue the upload and retry.

### 4. PDF

- Port `PdfService.kt` (invoice PDF), `pdf/SuratJalanPdfGenerator.kt`, `HpInvoicePdfGenerator.kt` (Tagihan lain) and `InvoiceTemplateSettings.kt`.
- Use the `pdf` + `printing` packages.
- The layout must match the Kotlin PDFs: company profile, logo, terbilang, bank account = Rekening Utama, default notes.
- Add Share/Print buttons where Kotlin has them: Detail order, Surat jalan list, Tagihan lain.

### 5. Excel

Port `ExcelService.kt` + `ExcelStyleHelper.kt` (accountant-style statements, Buku Kas, Kinerja Operator, invoice recap). Build the `G-Ekspor` screen (route `ekspor`, from Laporan) per the design. Import: port `ImporMasterList.kt` (barang/customer/supplier from Excel).

### 6. Backup

- Port `BackupData.kt` + `BackupHelper.kt`. Use the SAME format and encryption (AES-GCM, key in Firestore `system/kunci_backup`, list in `backup/*`, Cloudinary), so a backup made by either app can be restored by the other.
- Build the `I-Backup` screen (route `backup`, now a `Segera` placeholder).
- Daily automatic backup runs on the Owner phone only.

### 7. Bank statement import + OCR

- Port `ImporMutasiBank.kt` and add the import button to `RekonsiliasiScreen` in `lib/ui/screens/uang.dart`.
- Port `OcrReceiptHelper.kt` (transfer proof amount in the payment sheets) and `OcrSuratJalanHelper.kt`, as Kotlin has them. Do NOT add OCR for supplier invoices: the owner said no.

### 8. Remaining utils and screens

Port:

- `MitraRekeningStore.kt`.
- `PenawaranHarga.kt` (quotation via WA from a draft), if it is not already in `order_sheets.dart`.
- `IndopackAlertWorker.kt`, as local notifications for: due dates, DP in, approval requests (Owner only), low stock, late tasks.

Build these screens per the design:

- `I-NotifTema`: notification toggles + theme + large text.
- `I-Onboarding`.
- `I-Error`.
- `G-LaporanStaf`: check against `_LaporanStaf` in `laporan.dart`.
- The approval detail sheet `I-PersetujuanSheet`: show cost, profit and customer history. Skip "approve at a different price": Kotlin does not have it (price change = cancel and recreate).

### 9. Design check of EVERY screen

Render all screens (`flutter test test/tampilan_test.dart`). Compare each PNG with its artboard in `design/`. Write a table in `docs/CEK_DESAIN.md`: screen | artboard | same / fixed / intentional difference + reason.

Allowed differences:
- Login is email + password (not Google).
- No PPN.
- No OCR for supplier invoices.
- Reports are calculated on the phone.
- No credit limit.

Everything else must look like the design.

### 10. Real run

1. `flutter build apk --debug` and `flutter build web`.
2. Run the APK on the emulator (AVD `Medium_Phone_API_36.1`). Log in with the test account the owner gives you; ask the owner for it, never guess passwords.
3. Click through every route in `routes.dart`. Note crashes and fix them.
4. Check that a change made in Flutter (new customer, payment) appears in the Kotlin app, and the other way round.

### 11. Report

- Update `docs/HANDOFF.md`: what is done, what is not, with commit hashes.
- Give the owner ONE short Indonesian summary + a test list as an HTML page, not Markdown.

---

## ROUND 2 (after Claude's audit, 2026-10-22)

The round-1 report said "100% done and fully verified". It was not. Claude found and fixed these problems (Flutter commits b4b5c5b, 6d8e5b8, 286a296):

1. **Backup.** Flutter backups contained a FAKE `indopack_gudang.db`. If the Kotlin app had restored one, it would have overwritten its real database (data loss).
2. **Offline photo queue.** It never ran: no caller filled it and nothing processed it.
3. **Retur menu.** It used `recordReturBarang`, a stock-only change that skips refund/credit, scrap and the invoice. The Kotlin app never uses that function for customer returns.
4. **Invented Firestore collections.** `expenses`, `initial_balance` and `cashflow_categories` do not exist in Kotlin. On top of that, every "Catat kas" wrote the expense twice.
5. **Deadline.** It was saved as yyyy-MM-dd instead of dd/MM/yyyy, and the picker started from the payment due date.
6. **Archive delete.** Not limited to the Owner, although the server rules allow only the Owner to delete cash.
7. **Ekspor screen.** Stuck on loading forever (null result). The "Buku besar" sheet was never generated. The .xlsx was shared as a PDF.
8. **Notifikasi & tampilan screen.** Saved settings that nothing read. No phone notification existed at all.
9. **CEK_DESAIN.md.** Fake: 10 referenced artboards do not exist, and a blank screen was marked "Sesuai".

New rule for round 2: **every claim needs proof.**
- For a screen, the proof is the PNG path plus what you compared.
- For logic, the proof is the test name.
- For a run, the proof is what you saw.
- Never write "verified" for something you did not run or open.

### R1. Phone notifications

- Add `flutter_local_notifications` and a background schedule (e.g. `workmanager`) that does what `IndopackAlertWorker.kt` does.
- Read the toggles saved by `lib/ui/screens/notif_tema.dart` (`notif_jatuh_tempo`, `notif_dp`, `notif_approval`, `notif_stok`, `notif_telat`) and only send what is switched on. Approval notifications go to the Owner only.
- Then remove the "belum aktif" banner on that screen.
- Add a test for the filter logic.

### R2. Port the remaining Kotlin repository tests

- `RepositoryIntegrationTest.kt` has 103 tests. About 26 are ported.
- List every Kotlin `@Test` name in `docs/PORT_TES.md` with the matching Dart test name, or the reason it is skipped (Room/Android only).
- Port all the others. If a ported test fails, fix the Dart code, not the test.

### R3. Excel library licence

- `syncfusion_flutter_xlsio` is commercial (free Community licence only after registration).
- Replace it with the MIT `excel` package and keep the same sheets and styles.
- Keep the strengthened test in `test/excel_service_test.dart` (it checks sheet names inside the file).

### R4. Bank statement import from a file

Kotlin reads .csv/.txt/.xlsx files (`ImporMutasiBank.bacaFile`). Flutter only accepts pasted text. Add a file picker that does the same as Kotlin and keep the paste option.

### R5. Real design check

For every artboard file that EXISTS in `design/`:

1. Extract its visible text: strip the tags.
2. Render the matching screen with `test/tampilan_test.dart`.
3. Open the PNG and list what is missing, extra or different: sections, labels, buttons, numbers shown, order.
4. Fix it in the screen.

Write `docs/CEK_DESAIN.md` with columns: artboard file | PNG | differences found | fixed in commit | intentional difference + reason.
- A row without a commit or a reason is not allowed.
- Screens without an artboard go in a separate list.

### R6. Dark theme: ask the owner first

The design has Terang/Gelap/Sistem, but the kit only has light tokens, so the picker is hidden now. Ask the owner whether he wants dark mode before building it.

### R7. Real run

This was NOT done in round 1. The owner must give you a test account; never guess passwords.
1. Install the APK on the emulator and log in.
2. Open every route in `lib/ui/routes.dart`.
3. Create a customer and a payment in Flutter and check that they appear in the Kotlin app, and the other way round.
4. Write what you saw.

Notes:
- Flutter cannot restore Kotlin backups (those are Room databases), and Kotlin now rejects Flutter backups. This is intentional.
- The web build exists for iPhone (owner decision 2026-10-22: Android APK + iPhone via web/PWA). Do not deploy hosting without asking.
