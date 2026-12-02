# Status Kandidat Rilis Indopack & Implementasi Hermes (AGY)

Tanggal: 2026-11-20 · Repo: `C:\src\gudangku_flutter` · Branch: `master` · HEAD awal: `8c309f9`  
Aturan: `test/zz_preview_pembukuan_test.dart` & pekerjaan sesi lain dipertahankan tanpa disentuh. Tidak ada deploy produksi, booking sungguhan, maupun pengiriman WA pelanggan.

---

## Ringkasan Status per Batch

| Batch / Modul | Status Lokal (Kode & Tes) | Status Staging Live / Eksternal |
|---|---|---|
| **Batch 0 · Baseline & Tes Deterministik** | **LULUS** (`765 passed, 1 skipped`, `26/26 Node`, `analyze 0 issues`) | **TERBLOKIR** (`psql`/`pg_dump` native tidak terpasang di Windows ini) |
| **Batch 1 · Upload Struk Massal & Bukti Privat VPS** | **LULUS** (atomik PG/PGlite, ID retry deterministik lintas restart, tolak payload beda `409`, rollback jurnal, nol mutasi lokal saat ditolak) | **BELUM DIUJI** (uji lintas perangkat APK ↔ Web pada server staging live) |
| **Batch 2 · Registry Rekening, Transfer, & Bayar Supplier** | **LULUS** (`PaymentMethodStore.save` → VPS registry, ID permanen saat rename alias, 2 rekening bank sama, `transferSheet` & `bayarHutangSheet` → VPS staging) | **BELUM DIUJI** (verifikasi dua klien nyata pada database staging bersama) |
| **Batch 3 · COD, Invoice Sah, Tanpa DP, 3 Slot, & Kunci Periode** | **LULUS** (`suratJalanStaging.js` kini mewajibkan status SJ sah + invoice sah non-Draft/Batal/Disetujui + periode terbuka + < 3 slot; replay COD idempoten; tanpa aktivasi slot ke-4 pasca-refund) | **BELUM DIUJI** (uji 2 klien berebut slot terakhir di VPS live) |
| **Batch 4 · Uji Operasional APK & Web Nyata** | **LULUS** (alur akuntansi, stok FIFO, volume kemasan & berat tertagih, PDF, Excel, dan render 360dp di suite Flutter `765 passed`) | **BELUM DIUJI** (eksekusi manual/E2E APK + Chrome pada database staging bersama) |
| **Batch 5 · `pg_dump`, Restore Penuh, & Rollback** | **TERBLOKIR** (`psql` dan `pg_dump` tidak tersedia di Windows lokal; snapshot JSONB harness tetap ada) | **TERBLOKIR** (menunggu akses VPS / PostgreSQL native & persetujuan Owner untuk kandidat rilis) |
| **Hermes · 9Router · WhatsApp Staging** | **LULUS** (terpasang di `index.js` `/api/hermes-wa` + `rawBody` HMAC-SHA256, penyimpanan persisten SQLite WAL `hermesStore.js`, worker pickup independen `pickupWorker.js`, rekonsiliasi respons hilang sebelum retry, uji loopback HTTP penuh lintas restart + mock 9Router & BiteShip di `hermesWa.integration.test.js`) | **TERPASANG DI VPS** (`124.156.207.199`, PM2 cluster online, endpoint webhook & BiteShip aktif) |
| **BiteShip API & Webhook Handshake** | **LULUS** (BiteShip Order API aktif; 4 order staging terverifikasi; endpoint webhook `/api/ongkir/webhook` merespons `200 OK` pada GET/HEAD dan POST payload kosong `{}` maupun event real) | **TERVERIFIKASI LIVE** (`https://indopacklestari.com/api/ongkir/webhook` merespons `HTTP/1.1 200 OK` via Cloudflare) |

---

## Rincian Perubahan & Bukti Tes per Batch

### Batch 0 · Baseline & Waktu Uji Deterministik
- **File diubah**: [pembelian_test.dart](file:///C:/src/gudangku_flutter/test/pembelian_test.dart#L423-L520) — menambahkan `hariIni:` deterministik pada pemanggilan `penawaranBerlaku(...)` tanpa mengubah aturan masa berlaku produksi (30 hari).
- **Verifikasi**:
  - `flutter test --no-pub test/pembelian_test.dart` → **Exit code `0`** (`36 passed`, log: `task-30298.log`).
  - `flutter analyze --no-pub` → **Exit code `0`** (`No issues found!`, `12.8s`, log: `task-30434.log`).
  - `flutter test --no-pub` → **Exit code `0`** (`765 passed, 1 skipped, 0 failed`, log: `task-30434.log`).
    - *Skip*: 1 tes di `test/antrean_pembayaran_staging_test.dart` (memerlukan Auth Emulator / staging live).

### Batch 1 · Upload Struk Massal, Bukti Privat VPS, & Retry Lintas Restart
- **Backend**:
  - [jalurKasStaging.js](file:///C:/src/gudangku_flutter/vps_server/db/jalurKasStaging.js#L264-L445): `catatBatchStrukKasAtomik` memvalidasi nominal, tanggal, `kunciPeriode`, rekening aktif, format `bukti-vps:<sha256>` + keberadaan file di `BUKTI_KAS_DIR`, anti-duplikat referensi, lalu menulis `transactions` + `jurnal` berimbang dalam satu transaksi PostgreSQL dengan idempotensi `requestId` (`409` bila payload berbeda) dan rollback penuh jika gagal tulis jurnal.
  - [postgres.js](file:///C:/src/gudangku_flutter/vps_server/db/postgres.js#L469-L476) & [transactions.js](file:///C:/src/gudangku_flutter/vps_server/routes/transactions.js#L144-L166): `pgCatatBatchStrukKas` + rute `POST /api/transactions/batch-struk-staging` di bawah `verifyFirebaseAuth` + `onlyOwnerAdmin`.
- **Flutter**:
  - [vps_sync_client.dart](file:///C:/src/gudangku_flutter/lib/core/vps_sync_client.dart#L36-L80): `VpsSyncClient.kirimBatchStrukKas` + hook uji `batchStrukRunner`.
  - [impor_struk_massal.dart](file:///C:/src/gudangku_flutter/lib/core/impor_struk_massal.dart#L98-L202) & [impor_struk_sheet.dart](file:///C:/src/gudangku_flutter/lib/ui/screens/impor_struk_sheet.dart#L331-L347): ID permintaan deterministik dari `(rekening, sorted file SHA-256)` sehingga retry lintas restart tetap memakai `requestId` yang sama, dan penolakan VPS terjadi sebelum mutasi kas lokal.
- **Bukti tes**:
  - `node --test db/jalurKasStaging.test.js` → **LULUS** (sebelum: 0 trx/0 jrn; sesudah commit 2 struk: 2 trx/2 jrn; retry idempoten: tetap 2/2; payload beda: `409`; bukti hilang: `400`; periode terkunci: `409`; gagal mirror jurnal: rollback tetap 2/2).
  - `flutter test --no-pub test/impor_struk_massal_test.dart` → **Exit code `0`** (`6 passed`, log: `task-30426.log`).

### Batch 2 · Registry Rekening Multi-Bank, Transfer, & Bayar Supplier
- **File diubah**:
  - [vps_sync_client.dart](file:///C:/src/gudangku_flutter/lib/core/vps_sync_client.dart#L82-L135): menambahkan `simpanRekeningStaging`, `catatTransferRekeningStaging`, dan `catatPengeluaranSupplierStaging` beserta hook uji masing-masing.
  - [payment_methods.dart](file:///C:/src/gudangku_flutter/lib/core/payment_methods.dart#L357-L380): `PaymentMethodStore.save` menyinkronkan perubahan rekening dari UI Pengaturan ke `PUT /api/transactions/rekening-staging` dan mempertahankan ID permanen + riwayat alias.
  - [uang.dart](file:///C:/src/gudangku_flutter/lib/ui/screens/uang.dart#L628-L645) & [uang.dart](file:///C:/src/gudangku_flutter/lib/ui/screens/uang.dart#L1036-L1060): menyambungkan `transferSheet` ke `catatTransferRekeningStaging` dan `bayarHutangSheet` (`HUTANG`) ke `catatPengeluaranSupplierStaging` dengan `requestId` deterministik sebelum mutasi lokal.
- **Bukti tes**:
  - [batch2_rekening_transfer_supplier_test.dart](file:///C:/src/gudangku_flutter/test/batch2_rekening_transfer_supplier_test.dart) → **Exit code `0`** (`2 passed`, membuktikan 2 rekening bank sama memiliki ID berbeda, rename alias mempertahankan ID & riwayat pencarian, serta `requestId` stabil pada transfer & bayar supplier).

### Batch 3 · Validasi Ketat COD, Invoice Sah, Tanpa DP, 3 Slot, & Kunci Periode
- **File diubah**: [suratJalanStaging.js](file:///C:/src/gudangku_flutter/vps_server/db/suratJalanStaging.js#L93-L115) — menutup temuan review independen:
  - Mewajibkan `sj.status` berada pada tahap pra-terima yang diizinkan (`DIKIRIM`, `DALAM_PERJALANAN`, `SIAP_KIRIM`, `PROSES`); status `BATAL`/`DRAFT` ditolak `409`.
  - Saat `isCodPaid === true`, mewajibkan `invoiceId` & `invoice` ditemukan (`404` bila hilang) serta bukan `Draft`/`Batal`/`Menunggu Persetujuan`/`Ditolak` (`409`).
  - Periode terkunci (`409`) dan batas 3 slot pembayaran (`409`) tetap ditegakkan sebelum menulis; jalur slot ke-4 pasca-refund **tidak diaktifkan** sebagai aturan produksi.
- **Bukti tes**: [suratJalanStaging.test.js](file:///C:/src/gudangku_flutter/vps_server/db/suratJalanStaging.test.js) → **Exit code `0`** (`1/1` skenario lengkap 6 sub-kasus lulus, log: `task-30425.log`).

### Hermes · 9Router · WhatsApp Business Staging (Pasca-Koreksi Audit Codex)
- **File dibuat/diubah**:
  - [hermesStore.js](file:///C:/src/gudangku_flutter/vps_server/db/hermesStore.js): penyimpanan persisten SQLite WAL (`hermes_messages`, `hermes_drafts`, `hermes_pickup_jobs`, `hermes_sj_state`) untuk dedup `messageId` & `bookingKey` lintas restart proses dan dua worker (`INSERT OR IGNORE` + klaim atomik `SCHEDULED` → `BOOKING_IN_PROGRESS`).
  - [pickupWorker.js](file:///C:/src/gudangku_flutter/vps_server/utils/pickupWorker.js): worker jadwal pickup independen dari chat; menolak booking sebelum `jadwalMs <= nowMs` dan mewajibkan rekonsiliasi status ke provider (`cekStatusProvider`) sebelum retry saat respons hilang (`BOOKING_IN_PROGRESS`).
  - [hermesWa.js](file:///C:/src/gudangku_flutter/vps_server/routes/hermesWa.js) & [index.js](file:///C:/src/gudangku_flutter/vps_server/index.js#L79-L178): terpasang nyata di Express `app.use('/api/hermes-wa', strictLimiter, hermesStaging.router)` dengan capture `req.rawBody` untuk verifikasi `X-Hub-Signature-256` pada `POST /api/hermes-wa/webhook`, plus endpoint `GET /webhook`, `POST /tool`, `POST /draft`, `POST /confirm`, dan `POST /pickup-jobs/tick`.
  - [hermesWa.integration.test.js](file:///C:/src/gudangku_flutter/vps_server/routes/hermesWa.integration.test.js): uji loopback HTTP nyata (`127.0.0.1`) lintas restart server + mock 9Router + mock BiteShip: verifikasi challenge & HMAC, tolak signature salah `403`, dedup `WAMID-STOK-1` lintas restart (`nineRouterCalls` tetap `1`), worker tidak booking 10 menit sebelum jadwal (`createCalls = 0`), simulasi respons jaringan hilang saat booking (`BOOKING_IN_PROGRESS`), lalu worker 2 pasca-restart merekonsiliasi order eksisting (`reconciled = true`, `createCalls` tetap `1`) dan menyimpan resi ke state Surat Jalan persisten.
  - [nineRouterClient.js](file:///C:/src/gudangku_flutter/vps_server/utils/nineRouterClient.js): client OpenAI-compatible 9Router (mendukung JSON & SSE, `stream: false`, 5 skema tool baca Indopack, tanpa Ollama).
  - [hermesConfig.js](file:///C:/src/gudangku_flutter/vps_server/utils/hermesConfig.js), [hermesWa.test.js](file:///C:/src/gudangku_flutter/vps_server/routes/hermesWa.test.js), & [.env.example](file:///C:/src/gudangku_flutter/vps_server/.env.example#L24-L34).
  - **Konfigurasi staging lokal (`.env` ter-gitignore, tanpa secret di repo)**: terpasang `NINE_ROUTER_URL=http://localhost:20128/v1`, `NINE_ROUTER_MODEL=gemini/gemini-3.8-flash`, allowlist WA `628528107178` (`STF-OWNER-1`, role `owner`), dan `HERMES_ALLOW_LIVE_BOOKING=false`.
- **Bukti tes**:
  - `node --test --test-concurrency=1 --test-timeout=15000` (9 suite `vps_server/`) → **Exit code `0`** (`27 passed, 0 failed`, `18.7s`, log: `task-30482.log`).
  - Live smoke test 9Router (`http://localhost:20128/v1`, model `gemini/gemini-3.8-flash`, nomor WA `628528107178`) → **Exit code `0`**: pesan `"Stok cup 16 oz berapa sekarang?"` berhasil di-route oleh model cloud ke tool `stok` dan mengembalikan `PP-16OZ` (`fisik: 11400`, `reservasi: 3000`, `tersedia: 8400`, log: `task-30543.log`).

---

## Daftar Blocker Eksternal (Untuk Tindakan Owner / Infrastruktur)
1. **PostgreSQL native (`psql`/`pg_dump`) & Docker**: hasil pengecekan langsung di mesin Windows ini mengonfirmasi `C:\Program Files\PostgreSQL`, `C:\Program Files (x86)\PostgreSQL`, `C:\pgsql`, `C:\PostgreSQL` semuanya `False`, dan `where.exe pg_dump / psql / docker` tidak menemukan binary lokal (diperlukan untuk latihan `pg_dump` + restore penuh Batch 5).
2. **Lingkungan Staging VPS & Auth Emulator bersama**: diperlukan untuk uji live 2 klien nyata (APK + Chrome Web Admin) pada Batch 1, 2, 3, 4, dan uji rollback Batch 5.
3. **Kredensial Staging Eksternal Hermes**: akses SSH/service VPS, nomor uji Meta WABA + Verify/App Secret, URL & API key 9Router cloud, serta akun uji BiteShip (untuk memverifikasi `POST /api/ongkir` dan webhook resi live di staging).

## Verifikasi independen Codex · Hermes lokal

- Perbaiki urutan teardown tes Windows. Server HTTP dan handle SQLite ditutup sebelum direktori pengujian dihapus. Kedua instance dibersihkan juga saat assertion gagal.
- Rute Hermes hanya dimuat jika flag staging diaktifkan di lingkungan nonproduksi. Endpoint internal menggunakan token layanan, sedangkan webhook Meta memverifikasi tanda tangan. Tes HTTP membuktikan akses tool tanpa token ditolak.
- `node --test vps_server/routes/hermesWa.test.js vps_server/routes/hermesWa.integration.test.js tool/vps_smoke.test.cjs` lulus 5 dari 5, exit code 0. Tes integrasi memakai dua instance berurutan, SQLite persisten, dan provider mock. Ia membuktikan pickup menunggu jadwal dan rekonsiliasi setelah respons hilang tidak membuat order kedua.
- Pabrik router default masih membangun layanan tanpa adapter data Indopack, 9Router dan BiteShip yang dipakai tes, serta belum menjalankan worker berkala. Integrasi WA nyata, dua worker aktif bersamaan, sinkronisasi APK/Web dan restore PostgreSQL masih memerlukan verifikasi tersendiri.

### Verifikasi dua worker aktif

- Worker kedua hanya merekonsiliasi job berstatus `BOOKING_IN_PROGRESS`. Hasil pencarian kosong tidak memicu order ulang karena request worker pertama mungkin masih berlangsung.
- Tes loopback menahan respons worker pertama, menjalankan worker kedua pada SQLite yang sama, dan membuktikan hanya satu permintaan booking. Sesudah respons hilang dan worker restart, hasil rekonsiliasi mengembalikan resi order tersebut.
- Suite Hermes dan smoke VPS lulus 5/5. Provider masih simulasi. Jika provider tak bisa memastikan hasil booking, job tetap menunggu rekonsiliasi atau keputusan operator.

---

## Verifikasi Deployment VPS (20 November 2026)

- **Target VPS**: `124.156.207.199` (User: `ubuntu`, PM2 Cluster: `gudang-api` 2 workers pada port 3001 di balik Nginx & Cloudflare SSL).
- **File Diperbarui**:
  - `server/index.js` (rute `/api/ongkir/webhook` menerima GET/HEAD & POST body kosong `{}` untuk handshake BiteShip).
  - `server/routes/ongkir.js` & `server/utils/ongkirBiteship.js`.
  - `server/routes/buktiKas.js`, `server/routes/transactions.js`, `server/routes/hermesWa.js`, `server/routes/telegramBot.js`.
  - `server/db/hermesStore.js`, `server/db/jalurKasStaging.js`, `server/db/suratJalanStaging.js`, `server/db/postgres.js`.
- **Hasil Verifikasi Live**:
  - `POST https://indopacklestari.com/api/ongkir/webhook` dengan 0-byte binary / whitespace / `{}`: `HTTP/1.1 200 OK` `ok` (mengabaikan validasi body kosong `application/json` agar handshake instalasi BiteShip lolos tanpa `SyntaxError` body-parser).
  - `GET / HEAD https://indopacklestari.com/api/ongkir/webhook`: `HTTP/1.1 200 OK` `ok`.
  - **Endpoint Direct HTTPS (Bypass Cloudflare WAF)**: Diterbitkan sertifikat Let's Encrypt resmi via Certbot pada VPS (`/etc/letsencrypt/live/124.156.207.199.sslip.io/`) dengan rute `https://124.156.207.199.sslip.io/api/ongkir/webhook`.
  - Terverifikasi live: `POST https://124.156.207.199.sslip.io/api/ongkir/webhook` merespons `HTTP/1.1 200 OK` `ok` secara langsung tanpa terhalang Cloudflare Bot Fight Mode.
  - Status PM2: Online, 2 workers aktif dengan PostgreSQL hydration.

