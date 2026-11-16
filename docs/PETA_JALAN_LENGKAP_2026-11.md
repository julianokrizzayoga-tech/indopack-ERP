# Peta Jalan Lengkap — Indopack ERP Flutter

> Status per 15 November 2026. Sumber utama: `docs/RISET_PETA_MODUL_ERP_2026-11.md` (54 tugas P0–P3),
> `docs/RENCANA_IMPLEMENTASI_2026-11.md` (T1–T33), dan semua `docs/TUGAS_AGY_*.md`.

---

## Ringkasan Status Batch

| Batch | Prioritas | Jumlah Tugas | Status | Dokumen Plan |
|---|---|---|---|---|
| **B1** | Fase 1–4 (campuran) | 10 | ✅ SELESAI | `TUGAS_AGY_2026-11-10.md` |
| **B2** | Fase 1–4 (campuran) | 7 | ✅ SELESAI | `TUGAS_AGY_2026-11-10_B2.md` |
| **B3** | Keamanan | 5 | ✅ SELESAI | `TUGAS_AGY_KEAMANAN_2026-11.md` / `TUGAS_AGY_2026-11-B3.md` |
| **B4** | Fase 2–3 lanjutan | 8 | ✅ SELESAI | `TUGAS_AGY_2026-11-B4.md` |
| **B4-Fix** | Perbaikan B4 | 5 | ✅ SELESAI | `TUGAS_AGY_2026-11-PERBAIKAN_B4.md` |
| **B5** | P0 (keamanan & data) | 10 | ✅ SELESAI | `TUGAS_AGY_2026-11-B5.md` |
| **B6** | P1 (angka penting) | 18 | ✅ SELESAI | `TUGAS_AGY_2026-11-B6.md` |
| **B7** | P2 (perilaku & utang teknis) | 15 | ✅ SELESAI (15/15) | `TUGAS_AGY_2026-11-B7_P2.md` |
| **B8** | P3 (skala & jangka panjang) | 10 | ✅ SELESAI (10/10) | `TUGAS_AGY_2026-11-B8_P3.md` |
| **B9** | Sisa T-tasks (Rencana Nov) | 14 (14/14 selesai) | ✅ SELESAI (14/14 termasuk J7) | `TUGAS_AGY_2026-11-B9_SISA.md` |
| **B10** | Keputusan Owner (K1–K14) | tergantung | ⬜ MENUNGGU OWNER | — |
| **B-WEB** | Dashboard Admin Web App | desain | ⬜ BELUM ADA PLAN | `TUGAS_AGY_UI_2026-11.md` (partial) |

---

## ATURAN KERJA GLOBAL (berlaku semua batch)

> Sumber: `.agents/rules/indopack-standar-agy.md`

1. **Satu tugas = satu commit.** Pesan commit Bahasa Indonesia, format `jenis(area): ringkasan`.
2. **TDD wajib:** Tulis test skenario yang GAGAL dulu membuktikan masalah, lakukan perbaikan, pastikan test lulus.
3. **Sebelum commit wajib:**
   - `flutter analyze` 0 issue / 0 warning.
   - `flutter test` PENUH hijau (bukan hanya satu file).
   - `git diff --stat --cached` diperiksa; pertahankan akhir baris asli (CRLF/LF).
4. **Gerbang di repository/core, bukan hanya di UI.** Grep semua pemanggil yang menulis data terkait.
5. **Keputusan owner ditaati:**
   - Operator tetap boleh menulis hutang jasa sablon, mutasi stok jadi, dan jurnal saat tugas selesai.
   - Owner = admin (satu orang, tiga akun). Owner tidak ingin ada persetujuan kas keluar.
   - **Tidak di-deploy.** Tanpa deploy ke Firebase production langsung; perubahan rules hanya ditulis di file `firebase/firestore.rules`.
6. **Jangan sentuh:** `lib/core/impor_indopack.dart`, `lib/ui/screens/impor_indopack.dart`, `test/zz_preview_pembukuan_test.dart`.
7. **Perubahan entitas (`entities.dart`):** Ubah 6 tempat (field, ctor, copyWith param, copyWith body, toFirestoreMap, fromFirestore) DAN 2 tempat di `entities_json.g.dart`. Data lama tanpa field harus tetap terbaca.
8. **Jangan push ke remote.** Owner yang deploy (`indopacklestari56`).
9. **Pajak/BPJS/QC formal TIDAK dikerjakan** (keputusan owner).
10. **Laporan akhir per batch:** `docs/LAPORAN_AGY_2026-11-B<n>.md` — tiap tugas: apa yang diubah, hash commit, test ditambah, hasil analyze/test, pertanyaan untuk owner.

### Pelajaran Akumulatif (wajib dipatuhi)

- Perubahan logika di luar file tugas → commit sendiri + test sendiri.
- Jangan duplikasi logika; pakai/kembangkan fungsi yang ada.
- Satu test = satu perilaku. Jangan test raksasa.
- `flutter test` penuh sebelum commit (bukan `--exclude-tags` atau satu file).
- Sebelum ubah aturan akses/peran, cek `docs/HANDOFF.md`. Ragu = tulis pertanyaan.
- Sebelum tambah field, cek field yang sudah ada dengan arti sama.
- `git diff --stat --cached` wajib sebelum commit. Jaga akhir baris asli.
- Test yang badannya kosong = bukan bukti. Tulis 'BELUM DIJALANKAN'.
- Bug P0/P1 lahir dari pengecekan yang hanya ada di SATU jalur. Gerbang ditaruh di repository.
- Test pembuktian bug harus GAGAL dulu. Test yang langsung lulus = bug tidak ada atau test salah.
- Rules harus cocok pola tulis app yang sebenarnya (baca kode dulu).

---

## BATCH 7 — P2: Perilaku Tidak Konsisten & Utang Teknis (✅ SELESAI 15/15)

> Plan lengkap: `docs/TUGAS_AGY_2026-11-B7_P2.md`
> Laporan: `docs/LAPORAN_AGY_2026-11-B7.md`

| # | ID | Temuan | Ubah Apa | Status |
|---|---|---|---|---|
| H1 | P2-1 | LB-3 | `approveInvoice` cek ulang stok sebelum ACC | ✅ `6d1d418` |
| H2 | P2-2 | LB-10 | Penyeragaman alur DP vs bayar biasa | ✅ `c7fe92a` |
| H3 | P2-3 | LB-11 | Modal ≤ 0 → alasan ACC "modal belum diisi" | ✅ `e5b3eac` |
| H4 | P2-4 | LB-12 | Fallback kapasitas 7 jam/hari | ✅ `ba98905` |
| H5 | P2-5 | LB-13 | `tambahBarangPesanan` panggil `pastikanStokCukup` di repo | ✅ `b663fd8` |
| H6 | P2-6 | I1-stok | FIFO eksplisit defisit, tanpa-batch hanya impor | ✅ `7b7e6bc` |
| H7 | P2-7 | LP-5 | Field terstruktur `sumberTipe`/`sumberId`/`invoiceId` | ✅ `a5bca91` |
| H8 | P2-8 | LP-5 | Indeks `taskInvoiceRefs` per posting O(N) | ✅ `b35404a` |
| H9 | P2-9 | LP-2 | Largest Remainder Method alokasi ongkir | ✅ `5ad50da` |
| H10 | P2-10 | LP-6 | Galat permanen tidak masuk antrean coba-ulang | ✅ `690e00b` |
| H11 | P2-11 | I1-sinkron | Optimistic locking `versi` di Invoice/HP/PO | ✅ `3f4e632` |
| H12 | P2-12 | KP | Kunci periode tutup buku di server rules | ✅ `5f52e86` |
| H13 | P2-13 | LP-3 | Pembayaran atomik `WriteBatch` | ✅ `d28c822` |
| H14 | P2-14 | Data/Ops | Dokumentasi backup & PITR Firestore | ✅ `298d97e` |
| H15 | P2-15 | C2 | Termin customer → `dueDate` invoice otomatis | ✅ `c056f3a` |

---

## BATCH 8 — P3: Skala & Perawatan Jangka Panjang (✅ SELESAI 10/10)

> Plan lengkap: `docs/TUGAS_AGY_2026-11-B8_P3.md`
> Laporan: `docs/LAPORAN_AGY_2026-11-B8.md`

| # | ID | Ringkasan | Status |
|---|---|---|---|
| I1 | P3-1 | Pecah `LedgerRepository` (`lib/core/ledger_repository.dart`) | ✅ `94455d5`, `a8a2d13`, `4521ddf` |
| I2 | P3-2 | Pecah `StockRepository` (`lib/core/stock_repository.dart`) | ✅ `bbbef93`, `65d89c6`, `cd552f9` |
| I3 | P3-3 | Abstraksi `SyncService` & `MockSyncService` | ✅ `52aac8b` |
| I4 | P3-4 | `postingJurnalInkremental` berbasis `ChangeLog` dirty key | ✅ `ddd6154` |
| I5 | P3-5 | `typedef Rupiah = int` & integrasi `bulatAkun` | ✅ `91eccd7` |
| I6 | P3-6 | Filter listener real-time 12 bulan & `ambilDokumen` arsip | ✅ `475a4b3` |
| I7 | P3-7 | Pilih mitra sablon spesifik via `ProductionTaskEntity.mitraId` | ✅ `be5f3bc` |
| I8 | P3-8 | Invoice `Menunggu Persetujuan` di `JadwalTentatif` & flag `tentatif` | ✅ `a92f7d7` |
| I9 | P3-9 | Tolak `tutupBuku` bila ada mutasi bank belum cocok | ✅ `7fe1d76` |
| I10 | P3-10 | Cloud Function `postingJurnalOtomatis` & tes server | ✅ `321bf31` |

### Aturan Kerja Batch 8

Sama dengan aturan kerja global, ditambah:
1. **Refactor tanpa perubahan perilaku.** Setiap pecah kelas/modul harus menghasilkan test suite yang 100% identik (semua test lama tetap hijau tanpa perubahan test).
2. Karena batch ini banyak menyentuh arsitektur, **commit lebih sering** (per langkah pecah, bukan per kelas).
3. **Migrasi tipe Rupiah** dilakukan bertahap per entitas. Setiap tahap = satu commit terpisah. Typedef `Rupiah = int` diperkenalkan dulu, baru konversi per entitas.
4. Laporan: `docs/LAPORAN_AGY_2026-11-B8.md`.

### Daftar Tugas B8

#### I1 (P3-1, temuan LP-1, usaha L) — Pecah LedgerRepository
- **Ubah:** Pindahkan rencana jurnal, posting, dan tutup buku dari `IndopackRepository` ke `LedgerRepository` sebagai extension terpisah di file baru `lib/core/ledger_repository.dart`. Di `indopack_repository.dart` hanya titik sambung (`this.postingJurnal()` memanggil extension).
- **File:** `lib/core/indopack_repository.dart:4348-4602` → `lib/core/ledger_repository.dart` (baru).
- **Uji penerimaan:** Semua test lulus tanpa perubahan. `flutter analyze` bersih. Tidak ada perubahan perilaku. Test G1 (alur emas buku besar) tetap hijau.

#### I2 (P3-2, temuan LP-1, usaha L) — Pecah StockRepository
- **Ubah:** Pindahkan FIFO, batch, opname dari `IndopackRepository` ke `StockRepository` di `lib/core/stock_repository.dart`.
- **File:** `lib/core/indopack_repository.dart:1726-2142` → `lib/core/stock_repository.dart` (baru).
- **Uji penerimaan:** Sama dengan I1. Semua test lulus. Tidak ada perubahan perilaku.

#### I3 (P3-3, temuan LP-1, usaha M) — SyncService stateless
- **Ubah:** Ekstrak interface `SyncService` dari `FirestoreSyncManager`. Domain bisa jalan tanpa Firebase di test (dependency injection).
- **File:** `lib/core/firestore_sync_manager.dart` → `lib/core/sync_service.dart` (interface baru).
- **Uji penerimaan:** Test repository tanpa `_tryFirestore`. Semua test lulus.

#### I4 (P3-4, temuan LP-5, usaha M) — Posting Inkremental
- **Ubah:** Posting jurnal inkremental dari daftar kunci yang berubah (`change_log.dart`). Hitung ulang penuh tetap tersedia sebagai audit manual.
- **File:** `lib/core/indopack_repository.dart:4515`, `lib/core/change_log.dart` (baru).
- **Uji penerimaan:** Test G1 (alur emas) lulus. Posting inkremental menghasilkan jurnal identik dengan posting penuh.

#### I5 (P3-5, temuan LP-2, usaha L) — Rupiah sebagai bilangan bulat
- **Ubah:** Perkenalkan `typedef Rupiah = int`. Migrasi bertahap per entitas, mulai dari jurnal (`JurnalEntity`), lalu `CashflowTransactionEntity`, lalu `InvoiceEntity`, dst.
- **File:** `lib/core/entities.dart`, `lib/core/akuntansi.dart:131`.
- **Uji penerimaan:** Test G1 (alur emas) lulus di setiap tahap. Data lama `double` dikonversi via `round()` di `fromFirestore`.

#### I6 (P3-6, temuan LP-8, usaha M) — Listener dibatasi per periode
- **Ubah:** Batasi listener Firestore ke 12 bulan terakhir + dokumen terbuka. Dokumen lama tetap bisa dibuka lewat permintaan tunggal.
- **File:** `lib/core/firestore_sync_manager.dart:236-501`.
- **Uji penerimaan:** Test sinkron: dokumen 18 bulan lalu tidak masuk snapshot awal; bisa dibuka lewat `getDoc` saat diminta.

#### I7 (P3-7, temuan LB-14, usaha S) — Jasa sablon ke mitra yang dipilih
- **Ubah:** Hutang jasa sablon ditagihkan ke mitra yang dipilih di tugas produksi, bukan supplier pertama yang punya tarif.
- **File:** `lib/core/indopack_repository.dart:5907-5909`.
- **Uji penerimaan:** Skenario dua mitra sablon → hutang ke mitra yang benar (yang dipilih di tugas).

#### I8 (P3-8, temuan LB-15, usaha S) — Invoice menunggu ACC di jadwal tentatif
- **Ubah:** Invoice yang menunggu ACC tampil di jadwal tentatif (warna pudar, tidak mendorong tugas pasti).
- **File:** `lib/core/jadwal_tentatif.dart:9`.
- **Uji penerimaan:** Test jadwal: invoice `Menunggu Persetujuan` tampil sebagai tentatif.

#### I9 (P3-9, temuan R2R, usaha S) — Tolak tutup buku bila mutasi belum cocok
- **Ubah:** Tutup buku ditolak bila masih ada mutasi bank yang belum cocok di periode itu.
- **File:** `lib/core/indopack_repository.dart:4581`.
- **Uji penerimaan:** Skenario: mutasi belum cocok → tutup buku ditolak dengan pesan.

#### I10 (P3-10, temuan A1-jurnal, usaha L) — Posting jurnal di Cloud Function
- **Ubah:** Posting jurnal dilakukan oleh Cloud Function saat dokumen divalidasi (padanan Odoo: posting saat submit). Jurnal terbit tanpa HP owner membuka app.
- **File:** `firebase/functions/index.js` (baru/perluas).
- **Uji penerimaan:** Setelah invoice dikirim, jurnal terbit otomatis tanpa HP memanggil `postingJurnal`. Test dengan emulator Functions.
- **Catatan:** Ini tugas besar (L). Perlu emulator Firebase Functions + deploy oleh owner.

---

## BATCH 9 — Sisa Tugas Rencana Implementasi November (✅ SELESAI 13/13; J7 menunggu K9)

> Plan lengkap: `docs/TUGAS_AGY_2026-11-B9_SISA.md`
> Laporan: `docs/LAPORAN_AGY_2026-11-B9.md`

| Kode | Sumber | Ringkasan | Status |
|---|---|---|---|
| J1 | T10 | Supplier ditautkan lewat ID saat ganti nama | ✅ `fad917e` |
| J2 | T11 | Jembatan rekonsiliasi laba Master List vs Laba Rugi jurnal + Excel sheet | ✅ `bb1ec76` |
| J3 | T13 | Perbandingan harga bersih supplier + perkiraan tanggal datang vs butuh | ✅ `4343613` |
| J4 | T17 | Bar tentatif pudar pesanan belum DP di Gantt tanpa geser pasti | ✅ `5d6a9a7` |
| J5 | T18a/b | Screen hanya di Lot 1 pecahan & peringatan order > 2 hari kapasitas | ✅ `fa16142` |
| J6 | T25 | Tombol `"Lihat jurnal"` detail invoice, PO & kas ke jurnal terfilter | ✅ `931a9a2` |
| J7 | T24b | Harga customer satu sumber | ⬜ MENUNGGU K9 |
| J8 | T29 | Ongkir pabrik proporsional nilai + opsi manual per baris | ✅ `2381890` |
| J9 | T30 | Retur supplier tertaut PO sebagai nota kredit & jurnal balik | ✅ `547fdfa` |
| J10 | T33 | Field terstruktur `List<ResepBahan>` pada `ProductEntity` | ✅ `52fbaee` |
| J11 | Sisa T9 | Koreksi HPP Master List batch terjual saat selisih faktur supplier | ✅ `55d2ddf` |
| J12 | Sisa T14 | Cek konsistensi `Piutang Usaha vs sisa invoice` + daftar selisih | ✅ `9597022` |
| J13 | R3 | Pencocokan mutasi bank ±3 hari kerja & 1-ke-1 tanpa dobel pasang | ✅ `1d96a62` |
| J14 | R4/R6 | Cek saldo rekening koran + daftar `belumCocok` + sinkron mutasi | ✅ `fcb4cd8` |

### Aturan Kerja Batch 9

Sama dengan aturan kerja global. Beberapa tugas menunggu keputusan owner (K1, K3).
Laporan: `docs/LAPORAN_AGY_2026-11-B9.md`.

### Daftar Tugas B9

#### J1 (T10, temuan P5, usaha M) — Supplier ditautkan lewat ID
- **Ubah:** Batch, hutang, dan penawaran menyimpan ID supplier; nama hanya tampilan. Pembacaan menerima data lama (nama). Termin, retur, skor, dan banding harga mencari lewat ID.
- **File:** `lib/core/pembelian.dart:57`, `lib/core/retur_supplier.dart`, `lib/core/indopack_repository.dart:4117,7301`, entities.
- **Uji penerimaan:** Ganti nama supplier → termin, retur, dan riwayat harga tetap tersambung.
- **Bergantung:** — (T9a sudah selesai)

#### J2 (T11, temuan H5/H6, usaha M) — Jembatan Master List vs Laba Rugi
- **Ubah:** Per bulan: Laba Master List → − taksiran + nyata → ± diskon → ± selisih faktur → = Laba L/R jurnal. Sheet baru di ekspor.
- **File:** `lib/core/rekonsiliasi_laba.dart` (baru), `lib/core/laporan_excel.dart`.
- **Uji penerimaan:** Test rekonsiliasi: angka Master List dan L/R bisa dijembatani tanpa selisih.
- **Bergantung:** T3 sudah selesai (G18), T9a sudah selesai.

#### J3 (T13, temuan J2, usaha M) — Banding supplier dengan harga bersih
- **Ubah:** Kolom diskon (%) di penawaran supplier. Harga bersih = (harga × (1 − diskon) + ongkir/pcs) ÷ (1 − reject%); urutan banding memakai harga bersih.
- **File:** `lib/core/entities.dart:2897`, `lib/core/indopack_repository.dart:7309,4855`, layar supplier.
- **Uji penerimaan:** Test: dua supplier dengan harga berbeda + diskon berbeda → urutan banding benar.
- **Bergantung:** J1 (T10 supplier lewat ID).

#### J4 (T17, temuan S3, usaha M) — Pesanan belum DP tentatif di jadwal
- **Ubah:** Cek kapasitas dan Gantt menghitung pesanan menunggu DP sebagai tentatif (warna pudar), tanpa mendorong tugas pasti.
- **File:** `lib/core/indopack_repository.dart:6604`, `lib/ui/screens/gantt_produksi.dart`.
- **Uji penerimaan:** Test jadwal: pesanan tanpa DP tampil pudar, tidak mendorong tugas pasti.
- **Bergantung:** T6 sudah selesai.

#### J5 (T18a/b, temuan S6, usaha M) — Pecah order besar
- **Ubah:** Tugas bisa dipecah jadi beberapa lot (qty), screen hanya dihitung di lot pertama. Peringatan kalau satu tugas > 2 hari kapasitas.
- **File:** `lib/core/pecah_tugas.dart` (sudah ada), titik sambung jadwal.
- **Uji penerimaan:** Test: tugas 10.000 pcs dipecah 3 lot → screen hanya di lot 1.
- **Bergantung:** T6 sudah selesai.

#### J6 (T25, usaha S) — Tombol "Lihat jurnal" di detail invoice, PO, kas
- **Ubah:** Setiap layar detail (invoice, PO, kas) punya tombol navigasi ke jurnal terkait.
- **File:** `lib/ui/screens/order_detail.dart`, `restock.dart`, `uang.dart`.
- **Uji penerimaan:** Widget test: tombol ada dan navigasi ke layar jurnal yang difilter.
- **Bergantung:** T4 sudah selesai.

#### J7 (T24b, usaha S) — Harga customer satu sumber (Hierarki Odoo Pricelist) ✅
- **Ubah:** Hierarki harga customer: Kontrak/Harga Khusus (hppCustomers/specialPrices) prioritas 1, riwayat transaksi terakhir prioritas 2 bila tanpa kontrak, harga master katalog prioritas 3. Harga promo invoice terakhir tidak menimpa kontrak tetap.
- **File:** `lib/core/indopack_repository.dart` (`hargaBawaanCustomer`), `lib/ui/screens/buat_invoice.dart:180-184`.
- **Uji penerimaan:** Test `test/harga_customer_tetap_test.dart`: Customer dengan harga tetap → harga di invoice baru = harga tetap, bukan harga promo terakhir.
- **Status:** Selesai.

#### J8 (T29, temuan P2, usaha S) — Ongkir pabrik dibagi menurut nilai barang + manual
- **Ubah:** Opsi alokasi ongkir: menurut nilai barang (otomatis) atau manual per baris.
- **File:** `lib/core/pembelian.dart:38`.
- **Uji penerimaan:** Test: ongkir dialokasi proporsional menurut nilai; opsi manual per baris.

#### J9 (T30, temuan P7, usaha M) — Retur supplier sebagai nota kredit tertaut PO
- **Ubah:** Retur supplier menghasilkan nota kredit yang tertaut ke PO asal (bukan standalone).
- **File:** `lib/core/retur_supplier.dart`.
- **Uji penerimaan:** Test: retur → nota kredit terkait PO, sisa hutang PO berkurang.

#### J10 (T33, usaha S) — Bahan resep dari teks ke struktur
- **Ubah:** Bahan resep sablon (tinta, kemas) dari field `catatan` teks ke field terstruktur di entity.
- **File:** `lib/core/entities.dart` (ProductEntity atau BOM).
- **Uji penerimaan:** Data lama teks tetap terbaca; data baru terstruktur.

#### J11 (Sisa T9, usaha M) — Master List untuk batch terjual saat faktur beda harga
- **Ubah:** Master List menampilkan HPP yang sudah dikoreksi untuk batch yang terjual sebelum faktur supplier masuk.
- **File:** `lib/core/laporan_excel.dart`, pemetaan batch → baris invoice.
- **Uji penerimaan:** Test: faktur supplier beda harga → Master List invoice lama ikut dikoreksi.

#### J12 (Sisa T14, usaha M) — Cek konsistensi Piutang Usaha vs sisa invoice
- **Ubah:** Cek konsistensi tambahan: saldo akun 1200 (Piutang) = Σ `sisaPiutang(invoice)`.
- **File:** `lib/core/indopack_repository.dart:4492-4523`.
- **Uji penerimaan:** Test: setelah siklus penuh, cek Piutang hijau. Kalau selisih → tampilkan invoice penyebab.

#### J13 (R3, usaha S) — Pencocokan mutasi bank lebih ketat
- **Ubah:** Pencocokan mutasi bank memprioritaskan nominal + tanggal ± 3 hari dan menolak cocok ganda.
- **File:** `lib/core/mutasi_bank.dart`.
- **Uji penerimaan:** Test: dua mutasi sama nominal, hanya satu yang cocok per invoice.

#### J14 (R4/R6, usaha S) — Cek saldo rekening koran + mutasi sinkron
- **Ubah:** Import rekening koran → cek saldo akhir vs saldo cashflow. Mutasi dari import langsung disinkronkan.
- **File:** `lib/core/mutasi_bank.dart`.
- **Uji penerimaan:** Test: import mutasi → saldo cashflow = saldo rekening koran.

---

## BATCH 10 — Keputusan Owner (K1–K14) — MENUNGGU

> **Tugas-tugas ini TIDAK BOLEH dikerjakan sampai owner menjawab.**

| Kode | Pertanyaan | Tugas Terkait | Status |
|---|---|---|---|
| K1 | rafkazrul boleh ACC? | T26 | ⬜ Menunggu |
| K2 | Nett Profit A/B | T3 | ✅ Dijawab: A → Selesai (G18) |
| K3 | Harga bertingkat qty? | T27 atau T28 | ⬜ Menunggu |
| K4 | Stok < MOQ: blokir atau ACC? | – | ⬜ Menunggu |
| K5 | DP minimum produksi | – | ⬜ Menunggu |
| K6 | Batal sesudah DP: refund/kredit/hangus? | LB-5 versi akhir | ⬜ Menunggu |
| K7 | Klaim cacat sesudah kirim | – | ⬜ Menunggu |
| K8 | Biaya reject: HPP atau 5300? | – | ⬜ Menunggu |
| K9 | Harga bawaan: terakhir atau tetap? | J7 (T24b) | ⬜ Menunggu |
| K10 | Batas kredit: peringatan atau blokir? | – | ⬜ Menunggu |
| K11 | Stok minus offline: izinkan/wajib online? | – | ⬜ Menunggu |
| K12 | Operator boleh tulis hutang/stok? | B5 (sudah diputuskan: boleh) | ✅ |
| K13 | CRM: order ulang saja atau + status penawaran? | – | ⬜ Menunggu |
| K14 | Retur supplier: supplier tanggung ongkir? | – | ⬜ Menunggu |

---

## BATCH WEB — Dashboard Admin Web App (TERAKHIR)

> **HANYA desain web app dashboard.** Tidak mendesain ulang semua layar mobile app.
> Keputusan owner: "cukup desain versi web apk nya aja buat dashboard, jadi gajadi semua layar."

### Aturan Kerja Batch Web

1. **Scope:** Dashboard admin web saja. Bukan redesain semua 84 rute mobile app.
2. **Isi dashboard:** Data dan fitur yang SUDAH ada di app (Beranda/Perlu Tindakan, invoice, produksi, stok, uang, laporan). Bukan fitur baru.
3. **Katalog toko:** Tetap ada (sudah ada di web sekarang).
4. **Platform:** Web responsive (1440 dan 1024). Bukan mobile redesign.
5. **Warna:** ApexRed #B61722 + palet Pine Ledger.
6. **Acuan gaya:**
   - `indopack-fig.fig` — gaya utama
   - Pine Ledger — contoh penerapan
   - `ref4_web_billing_aging.png` — kartu KPI, umur piutang
   - `ref1_dashboard_sit_bki.jpg` — sidebar, kartu KPI, grafik
   - `ref3_dashboard_corehr.jpg` — kartu putih lembut
7. **Teknologi:** Flutter Web (bisa juga standalone React/Next.js — owner decides).
8. **Tidak mengubah:** Kode backend/core Dart. Hanya menambah UI web yang consume API/repository yang sama.

### Instruksi Desain

#### WEB-1. Inventaris Halaman Web
- Sidebar: menu = menu app (Beranda, Invoices, Produksi, Restock/Stok, Cashflow/Uang, Hutang Piutang, Laporan, Kontak, Pengaturan, Katalog).
- Per halaman: daftar konten yang wajib ada (dari fitur app yang sudah ada).

#### WEB-2. Fondasi Desain Web
- Token warna, tipografi, jarak, radius (dari `indopack-fig.fig`).
- Komponen: sidebar, header, kartu KPI, tabel data, grafik, filter, form dialog, breadcrumb.

#### WEB-3. Halaman Beranda + Perlu Tindakan
- Kartu KPI: omzet bulan ini, laba, kas, piutang terbuka, hutang terbuka.
- Grafik: tren penjualan 6 bulan.
- Daftar Perlu Tindakan (dari `perluTindakan`): ACC margin, cup kurang, DP belum masuk, restock, invoice overdue.

#### WEB-4. Halaman Invoice
- Tabel invoice dengan filter status, tanggal, customer.
- Detail invoice: baris barang, pembayaran, status, tombol ACC/batal/cetak.

#### WEB-5. Halaman Produksi
- Papan Kanban: Menunggu → Dikerjakan → Selesai.
- Gantt chart (dari `gantt_produksi.dart` data).
- Detail tugas: mesin, operator, progress.

#### WEB-6. Halaman Stok & Restock
- Daftar produk dengan stok, MOQ, saran restock.
- Detail batch FIFO per produk.
- Daftar PO aktif.

#### WEB-7. Halaman Cashflow/Uang
- Ringkasan kas per rekening.
- Daftar transaksi dengan filter.
- Rekonsiliasi mutasi bank.

#### WEB-8. Halaman Hutang Piutang
- Tab: Piutang (per customer, umur piutang) | Hutang (per supplier).
- Detail per invoice/PO.

#### WEB-9. Halaman Laporan
- Laba Rugi, Neraca, Buku Besar, Master List, Pivot.
- Ekspor Excel.
- Cek konsistensi.

#### WEB-10. Halaman Kontak & Pengaturan
- Daftar customer dan supplier.
- Pengaturan profil usaha, mesin, rekening, pengguna.

#### WEB-11. Halaman Katalog
- Etalase B2B (fitur yang sudah ada di `etalase.dart`).
- Manajemen produk katalog.

---

## URUTAN EKSEKUSI YANG DISARANKAN

```
B7 (P2, ✅ selesai) ──→ B8 (P3, arsitektur) ──→ B9 (sisa T-tasks)
                                                    │
                                              B10 (keputusan owner, paralel)
                                                    │
                                               B-WEB (dashboard web, terakhir)
```

1. **Selesaikan B7** (H1–H15): ✅ **SELESAI** — lihat [`docs/LAPORAN_AGY_2026-11-B7.md`](LAPORAN_AGY_2026-11-B7.md).
2. **B8** (I1–I10): pecah god object, posting inkremental, Rupiah int — fondasi arsitektur sebelum tambah fitur.
3. **B9** (J1–J14): fitur-fitur sisa yang belum dikerjakan dari rencana November.
4. **B10**: tugas yang menunggu keputusan owner — bisa dikerjakan paralel saat B9 kalau owner sudah menjawab.
5. **B-WEB**: desain dan implementasi dashboard web — dikerjakan paling akhir setelah semua backend stabil.

---

## DAFTAR TUGAS YANG SUDAH SELESAI (Referensi)

<details>
<summary>Klik untuk melihat semua tugas selesai (B1–B7)</summary>

### B1 (10 tugas) — Selesai
T1, T2, T4, T5, T6, T7, T8, T15, T16, T20

### B2 (7 tugas) — Selesai
T12, T19, T21, T22, T23, T24a, T32, R1/R2, R5, kategori kas

### B3 Keamanan (5 tugas) — Selesai
Sebagian aturan keamanan Firestore rules

### B4 (8 tugas) — Selesai
T9a/b, T14 (sebagian), T10 (sebagian)

### B4-Fix (5 tugas) — Selesai
Perbaikan dari evaluasi B4

### B5 P0 (10 tugas, F1–F10) — Selesai
F1: system/meta owner-only
F2: penghitung naik (bukan tepat 1, tapi naik)
F3: reset hanya owner
F4: tambah barang tanpa tugas prematur
F5: izinkan tanpa DP tidak auto-ACC semua
F6: stokDipesan + Menunggu Persetujuan
F7: retur cek periode
F8: opname cek periode
F9: selisih faktur cek periode
F10: hapus invoice/customer hanya owner

### B6 P1 (18 tugas, G1–G18) — Selesai
G1: test alur emas buku besar
G2: satu fungsi sisaPiutang
G3: jurnal gaji bersih
G4: assert seimbang per jurnal
G5: tolak penjualan mutasi bank
G6: refund bukan slot
G7: teks dialog batal
G8: buka ulang tugas reset reject
G9: pihakId di kredit retur
G10: retur supplier lewat supplierId
G11: diskon nominal proporsional (tambah barang)
G12: diskon nominal proporsional (kredit retur)
G13: kirimPesanan atomik WriteBatch
G14: terimaPo atomik WriteBatch
G15: idempotensi requestId pembayaran
G16: bedakan permission-denied dari offline
G17: test matriks rules owner/admin/operator
G18: nett profit satu sumber biaya operasional

### B7 (P2, H1–H15) — ✅ Selesai
Seluruh 15 tugas B7 (H1 s/d H15) selesai & diverifikasi; rincian di `docs/LAPORAN_AGY_2026-11-B7.md`.

</details>
