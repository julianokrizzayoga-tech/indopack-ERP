# Tugas agy — batch 8 (P3: skala dan perawatan jangka panjang)

Dari: Peta Jalan Lengkap `docs/PETA_JALAN_LENGKAP_2026-11.md`. Sumber: `docs/RISET_PETA_MODUL_ERP_2026-11.md` bagian 4-5 (baca bagian 4 untuk alasan tiap temuan, tabel P3). Ikuti `.agents/rules/indopack-standar-agy.md`, termasuk SEMUA Pelajaran.

Dokumen ini adalah rincian tugas untuk Batch 8 (P3) yang dikerjakan setelah Batch 7 selesai.

---

## Aturan kerja batch ini

1. **Satu tugas = satu commit.** Urutan pengerjaan mengikuti nomor di bawah. Tiap tugas: tulis test skenario yang GAGAL dulu membuktikan masalah, lakukan perbaikan, dan pastikan test lulus.
2. Sebelum commit wajib:
   - `flutter analyze` 0 issue / 0 warning.
   - `flutter test` PENUH hijau (bukan hanya satu file).
   - `git diff --stat --cached` diperiksa baris yang berubah; pertahankan akhir baris asli (CRLF/LF).
   Jangan menulis ulang file utuh (akhir baris asli dipertahankan).
3. **Gerbang harus ada di repository, bukan hanya di UI, dan di SEMUA jalur masuk.** Sebelum memperbaiki, `grep` semua pemanggil/jalur lain yang menulis data yang sama dan sebutkan hasilnya di laporan.
4. **Refactor tanpa perubahan perilaku.** Tugas I1–I6 adalah pecah kelas/migrasi tipe. Semua test lama harus tetap hijau **tanpa perubahan pada file test** (kecuali impor berubah). Kalau test harus diubah, itu tanda ada perubahan perilaku — berhenti dan laporkan.
5. **Commit lebih sering:** Untuk pecah kelas besar (I1, I2), commit per langkah (misalnya: pindahkan 3 method → commit → pindahkan 3 lagi → commit). Bukan 1 commit raksasa.
6. **Keputusan owner tidak boleh dilanggar** (lihat Pelajaran K7): operator tetap boleh menulis hutang/jurnal; owner = admin (satu orang, tiga akun); produksi tanpa DP butuh ACC; tanpa Owner-ACC untuk kas keluar. Ragu = pilih opsi paling tidak merusak, jangan ubah perilaku di luar tugas, dan tulis di laporan bagian "Perlu keputusan owner".
7. **Tidak di-deploy.** Perubahan `firebase/firestore.rules` dan `firebase/functions` hanya ke file; owner yang deploy (`--account indopacklestari56`). Jangan push. Jangan menyentuh `lib/core/impor_indopack.dart`.
8. Test rules Firestore (emulator): kalau emulator tidak bisa jalan (butuh Java/firebase-tools), tulis file test-nya, tandai "BELUM DIJALANKAN" di laporan. Jangan mengklaim lulus.
9. Jangan menambah fitur atau perilaku yang tidak tertulis di tugas. Pekerjaan lain yang ditemukan: tulis di laporan sebagai saran.
10. Pajak/BPJS/QC formal TIDAK dikerjakan (keputusan owner). Kode PPN yang ada jangan diubah.
11. **Jangan sentuh:** `lib/core/impor_indopack.dart`, `lib/ui/screens/impor_indopack.dart`, `test/zz_preview_pembukuan_test.dart`.
12. **Perubahan entitas (`entities.dart`):** Kalau menambah field baru, wajib ubah 6 tempat di `entities.dart` (field, ctor, copyWith param, copyWith body, toFirestoreMap, fromFirestore) DAN 2 tempat di `entities_json.g.dart` (manual). Data lama tanpa field harus tetap terbaca aman dengan nilai bawaan (*default value*).
13. Nomor baris di tugas dihitung dari HEAD saat ini dan bisa bergeser. Cari lewat nama fungsi; jangan memakai nomor baris mentah.
14. **Laporan hasil:** Tulis di `docs/LAPORAN_AGY_2026-11-B8.md` (per tugas: commit, file:baris, test baru, hasil analyze/test, hasil grep jalur lain, "Perlu keputusan owner").

---

## Daftar tugas (I1 s/d I10)

### I1 (P3-1, temuan LP-1, usaha L) — Pecah LedgerRepository

- **Ubah:** Pindahkan rencana jurnal (`_rencanaJurnalSemua`), posting (`postingJurnal`), dan tutup buku (`tutupBuku`) dari `IndopackRepository` ke file baru `lib/core/ledger_repository.dart` sebagai `extension LedgerRepository on IndopackRepository`. Di `indopack_repository.dart` hanya tinggal titik sambung yang memanggil extension.
- **File sumber:** `lib/core/indopack_repository.dart:4348-4602`.
- **File target:** `lib/core/ledger_repository.dart` (baru).
- **Uji penerimaan:** Semua test lulus tanpa perubahan file test (termasuk G1 alur emas buku besar). `flutter analyze` bersih. Tidak ada perubahan perilaku: jurnal yang dihasilkan identik.
- **Catatan:** Lakukan bertahap. Commit 1: pindahkan `_rencanaJurnalSemua` + helper-nya. Commit 2: pindahkan `postingJurnal`. Commit 3: pindahkan `tutupBuku`. Setiap commit = test penuh hijau.

### I2 (P3-2, temuan LP-1, usaha L) — Pecah StockRepository

- **Ubah:** Pindahkan logika FIFO (`ambilStokFifo`, `_deductStockForInvoice`), batch, dan opname dari `IndopackRepository` ke `lib/core/stock_repository.dart` sebagai extension.
- **File sumber:** `lib/core/indopack_repository.dart:1726-2142` dan bagian opname.
- **File target:** `lib/core/stock_repository.dart` (baru).
- **Uji penerimaan:** Sama dengan I1. Semua test lulus tanpa perubahan. Hasil FIFO identik.
- **Catatan:** Bertahap. Commit per kelompok method (FIFO, batch, opname).

### I3 (P3-3, temuan LP-1, usaha M) — SyncService stateless via interface

- **Ubah:** Buat `abstract class SyncService` dengan method-method yang dipakai domain (`kirim`, `ambil`, `dengarkan`). `FirestoreSyncManager` mengimplementasikan interface ini. Di test, bisa diganti dengan `MockSyncService` (tidak butuh Firebase).
- **File:** `lib/core/sync_service.dart` (baru, interface), `lib/core/firestore_sync_manager.dart` (implements).
- **Uji penerimaan:** Test repository berjalan tanpa `_tryFirestore`. Semua test lulus. Domain layer bersih dari Firebase import.

### I4 (P3-4, temuan LP-5, usaha M) — Posting jurnal inkremental

- **Ubah:** Buat `ChangeLog` yang mencatat kunci dokumen yang berubah sejak posting terakhir. `postingJurnal` membaca `ChangeLog` dan hanya menghitung ulang jurnal untuk kunci yang berubah. Mode posting penuh tetap tersedia (untuk audit/rekonsiliasi manual).
- **File:** `lib/core/change_log.dart` (baru), `lib/core/indopack_repository.dart:4515` (atau `ledger_repository.dart` setelah I1).
- **Uji penerimaan (test GAGAL dulu):** Test: buat 500 transaksi, posting penuh, ubah 1 transaksi, posting inkremental → hanya 1 jurnal baru (bukan 500 dihitung ulang). Hasil akhir jurnal identik dengan posting penuh. Test G1 tetap hijau.

### I5 (P3-5, temuan LP-2, usaha L) — Rupiah sebagai bilangan bulat

- **Ubah:** Perkenalkan `typedef Rupiah = int` di file baru `lib/core/rupiah.dart`. Migrasi bertahap per entitas, satu commit per entitas:
  1. `JurnalEntity` (debit, kredit)
  2. `CashflowTransactionEntity` (nominal)
  3. `PaymentEntity` (jumlah)
  4. `InvoiceEntity` (subtotal, totalAkhir, downPayment, remainingAmount)
  5. `HutangPiutangEntity` (nominal)
  6. `PurchaseOrderEntity` dan baris PO
  7. Sisanya
- **File:** `lib/core/rupiah.dart` (baru), `lib/core/entities.dart`, `lib/core/akuntansi.dart:131`.
- **Uji penerimaan:** Test G1 (alur emas) lulus di setiap tahap. Data lama `double` di Firestore dikonversi via `.round()` di `fromFirestore`. Pembulatan di `bulatAkun` otomatis menjadi `toInt()`.
- **Catatan:** Ini tugas paling besar dan paling berisiko di batch ini. Kalau ragu, tunda ke batch selanjutnya.

### I6 (P3-6, temuan LP-8, usaha M) — Listener Firestore dibatasi per periode

- **Ubah:** Snapshot listener hanya menyertakan dokumen 12 bulan terakhir + dokumen yang sedang dibuka (invoice aktif, PO aktif). Dokumen lama bisa diambil satu per satu lewat `getDoc` saat diminta.
- **File:** `lib/core/firestore_sync_manager.dart:236-501`.
- **Uji penerimaan (test GAGAL dulu):** Test sinkron: dokumen bertanggal 18 bulan lalu tidak masuk snapshot awal. Saat user membuka invoice lama → `getDoc` mengambil dari server. Semua test lulus.
- **Catatan:** Perlu hati-hati agar posting jurnal yang menyentuh dokumen lama tetap bisa berjalan (posting membaca semua data lokal).

### I7 (P3-7, temuan LB-14, usaha S) — Jasa sablon ke mitra yang dipilih

- **Ubah:** `_catatHutangJasaSablon` membaca `mitraId` dari tugas produksi, bukan mengambil supplier pertama yang punya tarif. Kalau `mitraId` kosong, fallback ke supplier pertama (backward compatible).
- **File:** `lib/core/indopack_repository.dart:5907-5909`.
- **Uji penerimaan (test GAGAL dulu):** Skenario: dua supplier mitra (A tarif 35, B tarif 40). Tugas dipilih mitra B → hutang ke supplier B senilai qty × 40, bukan ke A.

### I8 (P3-8, temuan LB-15, usaha S) — Invoice Menunggu ACC di jadwal tentatif

- **Ubah:** `jadwalTentatif` memasukkan invoice `statusApproval == 'Menunggu Persetujuan'` sebagai tugas tentatif. Tugas tentatif tidak mendorong tugas pasti dan ditampilkan berbeda (flag `tentatif: true`).
- **File:** `lib/core/jadwal_tentatif.dart:9`.
- **Uji penerimaan (test GAGAL dulu):** Test jadwal: 2 invoice (1 disetujui, 1 menunggu ACC). Jadwal menampilkan keduanya. Invoice menunggu ACC punya `tentatif: true` dan tidak menggeser deadline invoice disetujui.

### I9 (P3-9, temuan R2R, usaha S) — Tolak tutup buku bila mutasi bank belum cocok

- **Ubah:** `tutupBuku` mengecek apakah ada mutasi bank di periode yang belum dicocokkan (`statusCocok == null`). Kalau ada, lempar `StateError` dengan daftar mutasi yang belum cocok.
- **File:** `lib/core/indopack_repository.dart:4581` (atau `ledger_repository.dart` setelah I1).
- **Uji penerimaan (test GAGAL dulu):** Skenario: ada mutasi bank Oktober belum cocok → tutup buku Oktober ditolak dengan pesan yang menyebut jumlah mutasi. Setelah semua dicocokkan → tutup buku berhasil.

### I10 (P3-10, temuan A1-jurnal, usaha L) — Posting jurnal di Cloud Function

- **Ubah:** Buat Cloud Function (`onDocumentWritten` untuk koleksi `invoices`, `cashflow_transactions`, `stock_movements`) yang memanggil logika posting jurnal di server. Jurnal terbit otomatis saat dokumen berubah tanpa HP owner membuka app.
- **File:** `firebase/functions/index.js` (baru atau perluas), `lib/core/akuntansi.dart` (subset logika diport ke JS/TS).
- **Uji penerimaan:** Setelah invoice dikirim via HP operator, jurnal terbit otomatis tanpa HP owner membuka app. Test dengan Firebase Emulator Suite (Functions + Firestore).
- **Catatan:** Ini tugas paling kompleks di batch ini. Perlu:
  - Port logika `_rencanaJurnalSemua` (atau subset) ke TypeScript/JavaScript untuk Cloud Functions.
  - Emulator Firebase Functions harus bisa jalan.
  - Deploy oleh owner (`firebase deploy --only functions`).
  - Mungkin perlu dipecah jadi beberapa sub-commit.
  - **Risiko:** Logika jurnal di dua tempat (Dart + JS) bisa tidak sinkron. Pertimbangkan: posting tetap di Dart, tapi Cloud Function hanya memicu posting via callable function.
