# Logika pemrograman & kualitas arsitektur — Flutter ERP Indopack (C:\src\gudangku_flutter)

Scope: read-only review of `lib/core`, `lib/ui`, `test`, `firebase/firestore.rules` at commit HEAD (master, 2026-11-11). Line numbers are from that snapshot. No builds or tests were run.

Size facts (measured with `wc -l` / `grep -c`):
- `lib/core/indopack_repository.dart` = 8,551 lines, one class `IndopackRepository` starting at line 1053, about 191 `Future<` methods.
- `lib/core` total = 28,811 lines in 57 files. `lib/ui` = 50 files, 26,041 lines (largest: `kit.dart` 2,175, `screens/etalase.dart` 2,391, `screens/uang.dart` 1,875).
- 18 `extension X on IndopackRepository` modules in other files (e.g. `aturan_mutasi.dart:41`, `batas_kredit.dart:5`, `impor_indopack.dart:665`, `mutasi_bank.dart:42`, `neraca_jurnal.dart:21`, `opname.dart:104`, `retur_supplier.dart:14`, `selisih_faktur.dart:63`, `status_jurnal.dart:28`, `tindak_lanjut.dart:135`).
- `test/` = 49 `*_test.dart` files, about 525 `test(` calls. The largest file is `repository_kotlin_port_test.dart` with 172 tests.
- 378 commits in total; 379 since 2026-10-01 per `git log --since` (the whole history is recent).

## 1. Architecture: is `IndopackRepository` a god object? Layering vs Flutter's recommended architecture

### Takeaway
Yes. `IndopackRepository` combines domain rules, use-case orchestration, persistence, Firestore sync calls, reporting and audit logging in one 8.5k-line class. The 18 Dart extensions split the file, but not the responsibilities: every extension can reach `db.store` and the private sync helpers. The app has two real layers, UI → "repository-as-everything", plus a separate static `FirestoreSyncManager`. Flutter's guide calls for UI (view/view-model) → repositories (one per data domain, unaware of each other) → stateless services, with a use-case layer only for cross-repository logic.

### Cited Findings
- Flutter's guide: the app "should split into two broad layers, the UI layer and the Data layer". Repositories are "the source of truth for your model data". Repositories "should never be aware of each other". Services "hold no state", one service per data source — [Flutter app architecture guide](https://docs.flutter.dev/app-architecture/guide)
- The same guide says to add use-cases (domain layer) when logic "merges data from multiple repositories", is "exceedingly complex", or is reused across view models, and to add them "only when needed" — [Flutter app architecture guide](https://docs.flutter.dev/app-architecture/guide)
- It also says views "shouldn't contain any business logic", and view models expose commands with a one-to-one view↔view-model relation — [Flutter app architecture guide](https://docs.flutter.dev/app-architecture/guide)
- DDD aggregate: "a cluster of domain objects that can be treated as a single unit". Outside code references only the root. "Transactions should not cross aggregate boundaries" — [Fowler, DDD_Aggregate](https://martinfowler.com/bliki/DDD_Aggregate.html)
- Code evidence, one class owning everything:
  - Stock FIFO: `ambilStokFifo`, `indopack_repository.dart:1940`.
  - Order delivery: `kirimPesanan` at `:3076` and `kirimSebagian` around `:2950`.
  - Payments: `recordInvoicePaymentWithProof` `:3509`, `recordPayment` `:3622`, `recordHutangPiutangPayment` `:5570`.
  - Payroll: `bayarGaji` `:5214`. Shipping costs: `bayarOngkirSj` `:6776`.
  - Journal derivation `_rencanaJurnalSemua` `:4348` and posting `postingJurnal` `:4515`.
  - Field-level audit tracking `_fieldDilacak` around `:1068`.
  - About 15 result/DTO classes declared at the top of the same file (`RestockResult` `:38` … `RejectSupplier` `:362`).
- The repository calls the static sync layer directly inside domain code, for example `FirestoreSyncManager.syncJurnal(...)` in `postingJurnal` (`:4548`) and `_syncBatch(batch.id)` inside the FIFO loop (`:1957`). The domain therefore cannot run without the Firebase side effects unless `_tryFirestore()` returns null (`firestore_sync_manager.dart:172`).
- Use-cases also live as free functions taking the repository as a parameter, e.g. `terimaPo(IndopackRepository r, …)` at `lib/core/pembelian.dart:26`. Three styles coexist: methods, extensions and free functions.
- Positive: the core accounting math is pure, separately testable functions in `lib/core/akuntansi.dart`:
  - `jurnalDua` `:150`
  - `bulatAkun` `:131`
  - `rencanaPosting` `:575`
  - `sidikJari` around `:560`.
  This is the strongest-layered part of the codebase.
- UI coupling: UI files reference the repository directly. 18 references to `IndopackRepository` in `lib/ui`. Mutations are invoked inline from widgets, e.g. `gk.act(context, (r) => r.postingJurnal(), …)` at `lib/ui/screens/laporan.dart:174`.
- Four UI files touch `FirebaseFirestore.instance` directly, bypassing the repository: `lib/ui/app.dart`, `notif_latar.dart`, `push_hp.dart`, `screens/sistem.dart`.
- `uang.dart` alone has 27 `setState(` calls. No view-model layer (ChangeNotifier/Riverpod/Bloc) was found by grep.

### Inferences
- The god-object risk is real: one class, ~191 async methods, plus 18 extensions sharing mutable `db.store` maps. Any method can mutate any table, so invariants cannot be localized to an aggregate root (Fowler/DDD).
- Behavior-preserving split that matches the Flutter guide:
  - Per-domain repositories: Stock/Batch, Order+Delivery, Payment/AR-AP, Ledger/Journal, Purchasing.
  - A thin `SyncService` (stateless) behind an interface.
  - A few use-cases for the true cross-domain flows (`kirimPesanan`, `terimaPo`, `postingJurnal`).
  - View models for the 5–6 largest screens.

### Gaps
- No dependency graph was computed. `graphify-out/` exists in the sibling Kotlin project, not verified here. Exact fan-in per method is unknown.

## 2. Domain invariants: money type, single-place enforcement, validation at boundaries

### Takeaway
Money is `double` everywhere, rounded ad hoc to 2 decimals by `bulatAkun` or to whole units by `roundToDouble()`. Rupiah has no practical minor unit, so integer rupiah (or a `Money` value type) would remove a class of drift bugs. Invariants are checked mostly as pre-conditions inside each use-case (good, many `throw ArgumentError/StateError`), and some after the fact by reports. They are not enforced by types or in one place. Stock can be consumed beyond batch quantity: the FIFO fallback takes "tanpa batch" units at master cost instead of failing.

### Cited Findings
- Fowler, Money pattern: "Monetary calculations are often rounded to the smallest currency unit". "It's easy to lose pennies … because of rounding errors". Recommended fix: "creating a Money class that handles them" — [Fowler, Money (PoEAA)](https://martinfowler.com/eaaCatalog/money.html)
- Money as `double`:
  - `entities.dart:16` `final double harga;`
  - `:21–22` `hargaBeli`, `hargaJual`
  - `:283` `hargaSatuan`
  - `:692` `totalAkhir`
  - `:1399`, `:1543`, `:2543` `nominal`.
- Rounding is mixed:
  - `bulatAkun(double v) => (v * 100).round() / 100.0` at `akuntansi.dart:131`. This is 2-decimal rounding on a currency without cents in practice.
  - `roundToDouble()` (whole units) for PPN at `akuntansi.dart:218` and FIFO cost at `indopack_repository.dart:4465`.
  - Epsilon guards: `n.abs() < 0.01` at `akuntansi.dart:162`, `totalKredit > 0.005` at `indopack_repository.dart:4463`, and `math.max(0.5, i.hargaSatuan * 0.01)` at `:2107`.
- Landed-cost allocation divides by quantity without remainder distribution: `ongkir / totalBaik` and `(hargaSatuan / nilai) * ongkir` at `pembelian.dart:85–90`. Fractional rupiah land in per-pcs cost, so the sum of allocations can differ from `ongkir` after rounding.
- Journal balance by construction: `jurnalDua` always emits one debit and one credit of the same `absVal` (`akuntansi.dart:150–175`). `pisahPpn` splits a line into two lines that sum to the original (`:180–190`).
- Balance is otherwise checked only as a report. The `CekKonsistensi('Jurnal seimbang (debit = kredit)', …)` total at `indopack_repository.dart:4646` compares total debit vs total credit over all accounts. No per-journal assert was found at posting time.
- Other reconciliation checks in the same block:
  - Kas & Bank vs cashflow (`:4652`).
  - AP vs open debts (`:4658`).
  - Stock vs batch remainder (`stokBeda`, `:4640–4643`).
  These are good detective controls, but detective, not preventive.
- Stock not-negative: `ambilStokFifo` (`:1940–1980`) consumes batches, then, if `remainingToConsume > 0`, books the rest at `prod?.hargaBeli` with label "tanpa batch". There is no throw. Callers pre-check availability in some flows (`kirimSebagian` throws "melebihi yang siap dikirim", around `:2975`; shortage list at `:3389`). Many read paths clamp with `math.max(0, …)` (`:1889`, `:2760`, `:2943`), which hides negative stock rather than preventing it.
- Boundary validation exists in use-cases:
  - `recordInvoicePaymentWithProof`: amount > 0, not cancelled, several `StateError` (`:3519–3550`).
  - `terimaPo` validates closing period, supplier, duplicate invoice and product master "SEBELUM menulis apa pun" (`pembelian.dart:46–67`).
  - `kirimSebagian` requires an approved order, a courier name and a courier photo.
- Server-side rules cannot validate business math. The rules file itself states the server "tidak bisa menghitung margin" (`firestore.rules` comment near line 79).

### Inferences
- With IDR and amounts up to ~10^10, `double` is exact for integers below 2^53. The risk comes from the mixed 2-decimal / whole-unit rounding and from fractional allocations, not from the magnitude. Concrete fix: store integer rupiah in entities and journals, round at one boundary (allocation with largest-remainder), and keep `double` only for UI ratios.
- Add a preventive `assert sum(debit)==sum(kredit)` per `JurnalBaru` before it is saved in `postingJurnal`. Cheap, and it turns the report check into an invariant.

### Gaps
- No evidence was gathered on whether any invoice header total is re-derived from lines (`totalAkhir` vs sum of `InvoiceItemEntity`). This needs a targeted read of invoice create/edit.

## 3. Transactions, atomicity, idempotency, offline sync

### Takeaway
Multi-step operations are not atomic on the server. Each entity is written individually through the sync manager. `terimaPo` has a manual local-memory rollback, but it cannot undo Firestore writes already sent. `kirimPesanan` has no rollback. Firestore transactions are used only for document-number counters and opname close (`firestore_sync_manager.dart:177`, `:1216`; `opname_bersama.dart:50`), and they fail offline, which the counter handles by falling back to local numbers. Batched writes, which do work offline and are atomic, are used only for bulk/reset paths (`:1467`, `:1485`). Idempotency is weak: payment IDs are `PAY-<ms>-<seq>` (`indopack_repository.dart:3556`), so a double submit creates two payments. Journal IDs are deterministic (`JRN-<kunci>-v<n>`, `BLK-<id>`), which is good.

### Cited Findings
- Firestore: transactions and batches are atomic, "either all of the operations succeed, or none of them are applied". "Transactions will fail when the client is offline". "Batched writes execute even when the user's device is offline" — [Firebase: Transactions and batched writes](https://firebase.google.com/docs/firestore/manage-data/transactions)
- Firestore offline: "Write operations are queued until network access is re-enabled". On conflicting writes to the same document, "it's last write wins" — [Firebase: Access data offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline)
- DDD: "Transactions should not cross aggregate boundaries" — [Fowler, DDD_Aggregate](https://martinfowler.com/bliki/DDD_Aggregate.html). `terimaPo` touches stock, batches, prices, supplier offers, AP debt, cashflow and PO status in one flow (`pembelian.dart:72–170`). That is the opposite of a single-aggregate transaction; it needs either a server-side atomic write or an outbox/saga.
- `terimaPo` rollback (`pembelian.dart:171–192`) truncates in-memory lists and restores maps, then `rethrow`s. The writes made earlier through `r.restockManual(...)` call `_syncProductByKodeSafely` and batch sync, and those are not reverted remotely. Result: a "stock without debt" state is possible on the server after a mid-flow failure. That is the exact case the comment "tidak ada stok tanpa hutang" (`:172`) tries to prevent.
- `kirimPesanan` (`indopack_repository.dart:3076–3131`):
  1. Writes the delivery note to the store (`:3121`).
  2. Sets automatic shipping cost (`_ongkirOtomatis`, `:3122`).
  3. Awaits `keluarkanStokTerkirim` (`:3123`).
  4. Logs.
  There is no try/rollback. A failure in step 3 leaves the delivery note "DALAM_PENGIRIMAN" without stock out.
- FIFO consumption writes each batch to Firestore inside the loop (`_syncBatch`, `:1957`) before the caller has finished its own validation and writes.
- Stock merge uses delta semantics: `gabungStok = remote + (lokal - lokalTersinkron)` (`firestore_sync_manager.dart:18–24`). This avoids last-write-wins loss on `stockQty` across devices. It is a good, deliberate design.
- ID schemes:
  - Stock movements: local int `max+1` (`indopack_repository.dart:1043–1044`, "supaya id tidak terulang setelah app dibuka ulang"). Uploaded with a device-scoped uid `'$kodePerangkat-${m.id}-${m.timestamp}'` (`:4865`). Cross-device collision is avoided on the server; local int IDs are not global.
  - Batches: `BATCH-<ms>-<seq>` (`:1852`).
  - Payments: `PAY-<ms>-<seq>` (`:3556`).
  - `_seq` is a static counter restarting at 100 per process (`:1055–1056`).
  - Delivery notes: deterministic `SJ-$invoiceId` / `SJ-$invoiceId-K$ke` (`:3108`, around `:3048`). These are idempotent per order.
- Document numbers come from a server transaction with a 5 s timeout. On any error the code silently returns `null` (`catch (_) { return null; }`, `firestore_sync_manager.dart:184–186`) and the caller uses the local number. Offline numbering can produce duplicate human-visible numbers across devices.
- Failed writes are not silently lost: `kirimBaris`/`catatGalat` put rejected rows into `antreanKirimUlang` for retry, and stock deltas are restored (`catat_galat.dart:25–55`). `galatSementara` treats offline as non-failure, because Firestore retries it (`:57`).

### Inferences
- The highest-value fix is to make each business command produce one `WriteBatch` (works offline, atomic). Collect all entity writes of `terimaPo` / `kirimPesanan` / payment into a batch committed once. Keep local mutation only after the batch is created.
- For idempotency, derive IDs from the command, e.g. `PAY-<invoiceId>-<clientRequestId>`, or disable the button during in-flight submit. Then a retry becomes an overwrite, not a duplicate.

### Gaps
- Not verified whether `syncDoc` uses `set` with merge or a full overwrite per field. This affects last-write-wins on non-stock fields (invoice status, payments). Needs reading `firestore_sync_manager.dart` around `:800–1000`.

## 4. Derived journals: `_rencanaJurnalSemua` → `postingJurnal`

### Takeaway
The ledger follows a "derive-from-source, then post diff as append-only reversal + new version" model. This is Fowler's Reversal Adjustment. Each source document has a stable key (`kunci`) and a content fingerprint (`sidikJari`). Only changed keys get a reversal `BLK-…` plus `JRN-<kunci>-v<n+1>`, and the server rules make `jurnal` append-only. Determinism is good, but correctness depends on string-prefix ID parsing, and every posting recomputes the whole ledger plan from every invoice, cash transaction, debt and stock movement: O(N) in all history, with rows held in memory.

### Cited Findings
- Fowler, accounting patterns:
  - Reversal Adjustment leaves incorrect transactions, posts opposite entries, then the correct ones. It "keeps history" but "leads to lots of entries that just cancel each other out".
  - Replacement Adjustment deletes entries and loses history.
  - Difference Adjustment posts only differences.
  — [Fowler, Patterns for Accounting](https://martinfowler.com/eaaDev/AccountingNarrative.html)
- Fowler, event sourcing: state can be rebuilt "by re-running the events". Temporal queries work. Snapshots are "a faster alternative" to full replay. Reversal works best when events record differences — [Fowler, Event Sourcing](https://martinfowler.com/eaaDev/EventSourcing.html)
- Code:
  - `_rencanaJurnalSemua(hariIni)` (`indopack_repository.dart:4348–4479`) iterates all `invoices`, all `cashflowTransactions`, all `hutangPiutangs` and all `stockMovements`. It builds lookup maps each call (`hargaBeli`, `itemsPerInvoice`, `invoicePerTask`, etc.).
  - `invoicePerTask` is built with a nested `.where` over `taskInvoiceRefs` per task (`:4366–4372`). That is O(tasks × refs).
  - The retur loop scans all `hpPerId.values` for every return movement (`:4455–4462`). That is O(movements × debts).
- Source linkage relies on string prefixes of IDs: `HTG-SABLON-`, `HTG-FEE-`, `HTG-REFUND-`, `HTG-RETUR-`, `PTG-FEE-BATAL-`, `PTG-FEE-`, `PTG-ONGKIR-`, `HTG-LEBIH-` (`:4380–4405`).
  - Free text is used too: `'Reject Produksi '`, `'Batal '`, `'Pemakaian produksi '` parsed out of `m.referensi` (`:4408–4421`).
  - Order matters: `PTG-FEE-BATAL-` must be tested before `PTG-FEE-`. This is fragile when a new prefix is added or a reference string is localized or edited.
- `rencanaPosting` (`akuntansi.dart:575–690`):
  - Picks the active version per `kunci` and skips if the fingerprint is equal.
  - Otherwise emits reversal `BLK-${aktif.id}` with swapped debit/credit, then a new `JRN-$kunci-v$versi`.
  - Moves the date after the closing date (`bukaSetelahKunci`) with the note "periode sudah tutup buku".
  This is a correct reversal-adjustment implementation with period lock.
- Safety valve: if more than 25 sources "vanish" at once, posting aborts with `StateError` "cek sinkron data dulu" (`indopack_repository.dart:4537–4541`). Stock (`STK-`) and `RETUR-SELISIH-` keys are never auto-reversed when missing (`:4532`). This guards against partial sync wiping the ledger.
- Server rule: `match /jurnal/{id}` has `allow update: if false;`. Create is staff-only, and `TUTUP-*` only for owner (`firestore.rules` around `:71–77`). This enforces append-only at the server, matching Fowler's history-preserving adjustments.
- Persistence: each new journal is written with `syncJurnal` in a per-journal `try/catch` that only `catatGalat`s (`indopack_repository.dart:4545–4550`). The local store already contains the journal, so local and server can diverge until retry.
- Posting is triggered at app start (`lib/ui/app.dart:229` `await repo.postingJurnal();`) and by a manual button (`laporan.dart:174`). Two devices posting the same change produce the same deterministic id `JRN-<kunci>-v<n>`. The second create becomes an update and is denied by the rule. That is safe, but surfaces as an error. If the two devices saw different source data, the versions diverge.

### Inferences
- The model is closer to "derived projection with diff-posting" than to event sourcing: sources are mutable documents, and the journal is a recomputed projection. That is acceptable for a small ERP and is deterministic given identical data. Its weakness: a ledger entry exists because a document currently looks a certain way, not because an immutable business event happened.
- Upgrade path, behavior-preserving:
  1. Replace prefix parsing with explicit foreign keys (`sumberTipe`, `sumberId`, `invoiceId`) on `HutangPiutang` / `StockMovement`.
  2. Make posting incremental: recompute only keys whose source changed since the last posting (dirty set from `change_log.dart` / `db.log.onUbah`), with a full recompute as a periodic consistency check.
  3. Optionally emit journal plans at command time (post on event) and keep the full recompute only as an audit.
- Scale: at about 10k invoices plus 50k movements, the O(N) and O(N×M) loops run on the UI isolate at startup (`app.dart:229`). Consider `compute()`/isolate or the incremental approach.

### Gaps
- No timing data. Startup posting cost was not measured, because builds and tests were not allowed.

## 5. Error handling: `catatGalat`, silent catches, data-loss risk

### Takeaway
The project replaced empty catches with `catatGalat`. The comment at `catat_galat.dart:1` says rejected server data must not disappear silently, and failures surface in `daftarGalat` (a `ValueNotifier` the UI can show) plus a retry queue. That is a good pattern. Residual risks: 112 `catatGalat` call sites often wrap the server write of an already-applied local change, and about 25 `catch (_)` sites remain. Concentrations: `ui/screens/etalase.dart` 5, `auth_manager.dart` 3, `ui/app.dart` 2, the repository 2, the sync manager 2.

### Cited Findings
- `catat_galat.dart`:
  - `GalatTercatat` list capped at `_batasGalat = 50` (`:44`).
  - `BarisGagal` retry queue `antreanKirimUlang` (`:39`).
  - `kirimBaris` zone tagging (`:49–50`).
  - `galatSementara` classifies offline/unavailable as transient (`:57`).
- Pattern "mutate local, then sync, catch-and-log": `postingJurnal` at `indopack_repository.dart:4544–4550`.
- `catch (_) { return null; }` in `ambilUrutanNomor` (`firestore_sync_manager.dart:184`) hides permission or rule errors as "offline".
- Firebase: clients are not responsible for security, and "Firebase Security Rules are the only safeguard blocking access for malicious users" — [Firebase Security Rules basics](https://firebase.google.com/docs/rules/basics). A rule denial therefore must surface as a user-visible failure, not as a logged background error.

### Inferences
- Since the UI already showed the write as done, a rule denial that only goes to `daftarGalat` means the user believes it was saved. Only the retry queue prevents loss, and a permanent denial will loop. Recommend: distinguish permanent errors (`permission-denied`, `invalid-argument`) and revert local state or raise a blocking dialog.

### Gaps
- Did not inspect each of the ~25 `catch (_)` sites individually to classify them as benign or harmful.

## 6. State management, UI coupling, performance

### Takeaway
State is a single in-memory `AppDatabase.store` of maps and lists, persisted locally by `LocalDb` (`local_db.dart`, a table registry around `:84–147`) and fed by unbounded Firestore `snapshots()` listeners on whole collections. Screens use `setState` and call the repository directly. Simple, but memory and startup grow linearly with all history.

### Cited Findings
- Full-collection listeners with no limit or date filter (`firestore_sync_manager.dart`):
  - `products` `:236`, `invoices` `:254`, `invoice_items` `:281`, `payments` `:302`, `surat_jalan` `:318`
  - `cashflow_transactions` `:334`, `customers` `:352`, `debts` `:368`, `suppliers` `:390`
  - `production_tasks` `:410`, `retur_barang` `:432`, `stock_batches` `:467`
  - a generic loop over more collections including `stock_movements` and `jurnal` (`:496–501`, list at `:1450`).
  - Only `activity_logs` is bounded: `.limit(300)` at `:452`.
- Local persistence dumps and loads entire tables as JSON lists (`local_db.dart:84–147`, `_list` and map helpers).
- `jurnalBaris` is a flat list (`local_db.dart:101`). `biayaNyataPerBaris` scans all journal lines and all invoice items per call (`indopack_repository.dart:4490–4510`).
- Flutter guide: repositories handle "caching, error handling, retry logic, refreshing"; view models hold UI state; views have no business logic — [Flutter app architecture guide](https://docs.flutter.dev/app-architecture/guide)

### Inferences
- Read cost scales as well: each snapshot listener on full collections re-downloads deltas but holds all documents, and Firestore bills reads per document on initial load. Paging or windowing by period (e.g. last 12 months plus open documents) is the usual fix. Closed periods can be served from journal snapshots (Fowler's event-sourcing "snapshots" idea).

### Gaps
- No device memory or startup profiling, and no document counts from production Firestore (read-only constraint; no MCP query performed).

## 7. Testing shape

### Takeaway
About 525 tests in 49 files, overwhelmingly pure-Dart unit and repository-in-memory tests. That is a healthy base of the pyramid and fits the Flutter and Fowler guidance. There are 4 widget-test files (`cek_saldo_bank_test.dart`, `etalase_test.dart`, `koneksi_sync_test.dart`, `tampilan_test.dart`), no golden or screenshot tests, and no `integration_test/` against Firestore or rules. End-to-end accounting coverage is thin: `akuntansi_alur_test.dart` has 3 tests and `neraca_jurnal_test.dart` has 2.

### Cited Findings
- Flutter: "a well-tested app has many unit and widget tests, tracked by code coverage, plus enough integration tests to cover all the important use cases" — [Flutter testing overview](https://docs.flutter.dev/testing/overview)
- Fowler test pyramid: "The more high-level you get the fewer tests you should have". Unit tests act as "a safety net for code changes". Reduce E2E "to a bare minimum" and focus on key journeys — [Fowler, Practical Test Pyramid](https://martinfowler.com/articles/practical-test-pyramid.html)
- Counts per file (`grep -c "test("`):
  - `repository_kotlin_port_test.dart` 172
  - `pembelian_test.dart` 36
  - `domain_logic_test.dart` 33
  - `repository_integration_test.dart` 27
  - `kotlin_logic_ported_test.dart` 24
  - `akuntansi_alur_test.dart` 3
  - `neraca_jurnal_test.dart` 2
- Firebase functions have their own JS tests (`firebase/functions/cek.test.js`, `tanda_upload.test.js`). No Firestore-rules emulator test file was found in `firebase/`.

### Inferences
- Missing tests, by value:
  1. Golden-ledger property tests: for a scripted scenario, PO → receive → sell → partial ship → pay → return → close book, assert trial balance, AR/AP vs subledger, stock vs batch, and idempotency of `postingJurnal` (running it twice yields 0 new).
  2. Firestore rules unit tests with the emulator for owner/operator/admin matrices.
  3. Failure-injection tests for `terimaPo` / `kirimPesanan` mid-flow errors.
- Coverage percent is unknown, because tests were not run.

### Gaps
- Coverage numbers and current pass/fail status were not checked (no test run allowed).

## 8. Security in code: client-side roles vs Firestore rules, secrets

### Takeaway
Roles are enforced server-side by email allowlists in `firestore.rules`. `isStaff()` (`:15–28`) uses hardcoded emails plus `staf/daftar` with `email_verified`. `isOwner()` (`:32–37`) uses hardcoded emails. Journals and activity logs are append-only, and approvals are guarded by owner checks. The client duplicates the lists (comment: "Samakan dengan OWNER_EMAILS"). Owner-only and staff-wide mutations are mostly enforced. But because business math cannot run in rules, a staff client can write any `nominal` or stock value the rules shape allows.

### Cited Findings
- Firebase: "Firebase Security Rules are the only safeguard blocking access for malicious users". Roles can "limit access based on roles or specific groups of users" — [Firebase Security Rules basics](https://firebase.google.com/docs/rules/basics)
- Rules:
  - `jurnal` create staff / `TUTUP-*` owner / update false.
  - `activity_logs` update false.
  - Delete of cash entries is owner-only (`firestore.rules:91–97`).
  - `bolehTanpaDp` create guard (`:102–103`).
  - Owner-only writes at `:131`, `:137`.
  - `system` docs readable/writable by staff except `kunci_backup` owner-only (`:143`).
  - The file is 160 lines. Role emails are duplicated in rules and client (`firestore.rules:21–36`).
- Client UI role checks: 48 grep hits for `isOwner`/`role ==`/`peran ==` in `lib/ui`. These are UX gating only.
- Secrets: no API secret strings were found in `lib` outside `firebase_options.dart`. The Firebase client config is public by design. `backup_service.dart:47–68` does AES-GCM-like encryption with a key from a `system/kunci_backup` doc that only the owner can read.
- Recent commits show the security work in flight: `c70c6ad` callable `tandaUpload` Cloudinary, `9f0fb5b` callable `buatAkunStafAdmin`, `2c33e13` / revert `789e563` operator access to journal/debt.

### Inferences
- `system/*` is staff-writable (`:143`). That includes `nomor_<kunci>` counters and `meta` used by `_terapkanReset` (`firestore_sync_manager.dart:228`), so any staff account can tamper with numbering or trigger reset metadata. Worth tightening per document.
- Moving the few money-critical commands (payment approval, closing the books, staff creation) into callable Cloud Functions using the Admin SDK and transactions gives both server validation and atomicity. The project has already started this path.

### Gaps
- The full rules file was not reviewed line by line for every collection (e.g. `stock_movements`, `stock_batches`, `payments` field validation).

## 9. Top 10 refactor / robustness priorities (behavior-preserving)

Effort: S < 1 day, M = 1–3 days, L > 3 days.

1. **Atomic command writes (M–L).** Wrap each multi-entity command (`terimaPo` `pembelian.dart:26`, `kirimPesanan` `indopack_repository.dart:3076`, `kirimSebagian`, the payment recorders `:3509/:3622/:5570`) in a single Firestore `WriteBatch`. Batches are atomic and work offline. Defer local mutation until the batch is built. This removes the "local rollback but remote partial" hole at `pembelian.dart:171–192`. Sources: [Firebase transactions/batches](https://firebase.google.com/docs/firestore/manage-data/transactions), [Fowler DDD_Aggregate](https://martinfowler.com/bliki/DDD_Aggregate.html).
2. **Idempotent IDs for user commands (S).** Payments `PAY-<ms>-<seq>` (`:3556`) and batches (`:1852`) should take a client request id generated once per form, plus a disabled submit while in flight.
3. **Integer rupiah / Money type (L, staged).** Introduce `typedef Rupiah = int` or a small `Money` class. Convert at entity boundaries. Single rounding plus largest-remainder allocation for landed cost (`pembelian.dart:85–90`) and PPN (`akuntansi.dart:218`). Source: [Fowler Money](https://martinfowler.com/eaaCatalog/money.html).
4. **Per-journal balance assert at posting (S).** In `postingJurnal` (`:4515`), reject any `JurnalBaru` whose Σdebit ≠ Σkredit (after `bulatAkun`). Keep the report check at `:4646`.
5. **Explicit source references instead of ID-prefix and free-text parsing (M).** Replace `pesananHp`/`pesananMutasi` (`:4380–4421`) with stored `sumberTipe`/`sumberId`/`invoiceId` fields, and backfill once.
6. **Incremental posting plus indexing (M).** Precompute `taskInvoiceRefs` by task and debts by movement once (`:4366`, `:4455`). Then post only dirty keys from the change log. Keep a full recompute as a nightly or manual audit. Source: [Fowler Event Sourcing — snapshots](https://martinfowler.com/eaaDev/EventSourcing.html).
7. **FIFO must not silently over-consume (S).** In `ambilStokFifo` (`:1972–1978`), either throw when stock is short or return an explicit shortage that callers must handle. Keep the "tanpa batch" path only behind an explicit flag (opening import).
8. **Split the god object (L, incremental).** Extract a `LedgerRepository` (journal plan, posting, closing), `StockRepository` (FIFO, batches, opname), `OrderService` (delivery, payments), and a stateless `SyncService` interface wrapping `FirestoreSyncManager`. One extension at a time, tests green per step. Source: [Flutter architecture guide](https://docs.flutter.dev/app-architecture/guide).
9. **Error taxonomy (S–M).** Separate permanent Firestore errors (`permission-denied`, `invalid-argument`) from transient ones in `catatGalat`/`galatSementara` (`catat_galat.dart:57`). Revert local state or block the UI on permanent errors. Stop `catch (_) { return null; }` masking rule errors in `ambilUrutanNomor` (`firestore_sync_manager.dart:184`).
10. **Test gaps (M).** Add scenario ledger tests (trial balance, subledger reconciliation, `postingJurnal` idempotency), failure-injection tests for the atomic commands, and a Firestore rules emulator suite. Bound the snapshot listeners or window them by period (`firestore_sync_manager.dart:236–501`) after the tests exist. Sources: [Flutter testing overview](https://docs.flutter.dev/testing/overview), [Fowler test pyramid](https://martinfowler.com/articles/practical-test-pyramid.html).

### Gaps
- Effort estimates are judgment-based, from code size and coupling, not measured.
- The order also assumes the owner's "small modular steps, test before commit" rule from the project memory.
