# Laporan Penyelesaian Batch 8 (P3) — Skala & Perawatan Jangka Panjang (I1 s/d I10)

**Tanggal Selesai:** 16 November 2026  
**Sumber Rencana:** [`docs/TUGAS_AGY_2026-11-B8_P3.md`](TUGAS_AGY_2026-11-B8_P3.md)  
**Status:** ✅ **SELESAI (10 / 10 tugas tuntas)**

---

## Ringkasan Verifikasi Akhir Suite

| Pemeriksaan | Hasil Aktual | Catatan |
|---|---|---|
| `dart analyze lib test` | **0 issues found** (`No issues found!`) | Bersih tanpa warning atau error di seluruh `lib/` dan `test/` |
| `flutter test` (penuh) | **720 / 720 lulus (100% hijau)** | Seluruh suite unit, integrasi, akuntansi, dan tampilan lulus setelah commit I10 (`321bf31`) |
| `node --test` (`firebase/functions`) | **23 lulus, 0 gagal, 3 skip** | 4 tes baru `jurnal_server.test.js` + 19 tes eksisting lulus; 3 skenario emulator di-skip (butuh `FIRESTORE_EMULATOR_HOST` / JDK 21+) |
| `node --check index.js` & `jurnal_server.js` | **Valid (exit code 0)** | Sintaks Node.js v25 bersih |

---

## Rincian Tugas I1 s/d I10

### I1 (P3-1): Pecah `LedgerRepository` dari `IndopackRepository`
- **Commit:**
  - I1a: `94455d5` (`refactor(akuntansi): pecah rencanaJurnalSemua dan migrasi sumber jurnal ke LedgerRepository (I1a)`)
  - I1b: `a8a2d13` (`refactor(akuntansi): pindahkan postingJurnal ke LedgerRepository (I1b)`)
  - I1c: `4521ddf` (`refactor(akuntansi): selesaikan pemecahan LedgerRepository dan tes ekstensi (I1c)`)
- **Perubahan:** Memindahkan seluruh operasi jurnal & tutup buku (`biayaTutupBundling`, `rencanaJurnalSemua`, `biayaNyataPerBaris`, `migrasiSumberTransaksiJurnal`, `postingJurnal`, `tanggalTutupBuku`, `tutupSampai`, `cekPeriode`, `tutupBuku`, `laporanJurnal`) ke [`lib/core/ledger_repository.dart`](../lib/core/ledger_repository.dart) (`extension LedgerRepository on IndopackRepository`) yang di-re-export dari [`lib/core/indopack_repository.dart`](../lib/core/indopack_repository.dart), disertai import langsung di [`lib/ui/screens/ekspor.dart`](../lib/ui/screens/ekspor.dart). Perilaku tetap 100% identik dengan test suite sebelumnya.
- **Test:** [`test/ledger_repository_extension_test.dart`](../test/ledger_repository_extension_test.dart).

### I2 (P3-2): Pecah `StockRepository` dari `IndopackRepository`
- **Commit:**
  - I2a: `bbbef93` (`refactor(stok): pecah FIFO dan pengurangan stok invoice ke StockRepository (I2a)`)
  - I2b: `65d89c6` (`refactor(stok): pindahkan mutasi stok dan batch masuk ke StockRepository (I2b)`)
  - I2c: `cd552f9` (`refactor(stok): selesaikan pemecahan StockRepository dan tes ekstensi (I2c)`)
- **Perubahan:** Memindahkan operasi FIFO, batch, mutasi stok manual, restock Excel, impor master barang, dan opname (`syncBatch`, `unggahBatchTertunda`, `selaraskanBatch`, `consumeStockFifo`, `labelBatch`, `pemakaianBatch`, `ambilStokFifo`, `getBatchesForProduct`, `deductStockForInvoice`, `pastikanStokCukup`, `pastikanStokInvoice`, `recordManualStockMovement`, `restockManual`, `processExcelRestockRows`, `importMasterBarang`, `recordIncomingStockBatch`, `performStockOpname`, `catatPemakaianBahan`, `cocokPembelian`, `stokLambatLaku`, `terapkanSesiOpname`) ke [`lib/core/stock_repository.dart`](../lib/core/stock_repository.dart) (`extension StockRepository on IndopackRepository`) dengan re-export di `indopack_repository.dart` dan import di [`lib/ui/screens/backup.dart`](../lib/ui/screens/backup.dart).
- **Test:** [`test/stock_repository_extension_test.dart`](../test/stock_repository_extension_test.dart).

### I3 (P3-3): Abstraksi `SyncService` & `MockSyncService` Tanpa Ketergantungan Firebase
- **Commit:** `52aac8b` (`refactor(sinkron): abstraksi SyncService dan MockSyncService untuk pemisahan domain (I3)`)
- **Perubahan:**
  - [`lib/core/sync_service.dart`](../lib/core/sync_service.dart): mendefinisikan `abstract class SyncService` dan `class MockSyncService implements SyncService` (in-memory, zero import Firebase).
  - [`lib/core/firestore_sync_manager.dart`](../lib/core/firestore_sync_manager.dart): mengimplementasikan `FirestoreSyncService implements SyncService` dan hook `FirestoreSyncManager.serviceOverride`.
  - [`lib/core/indopack_repository.dart`](../lib/core/indopack_repository.dart) & [`lib/main.dart`](../lib/main.dart): menambahkan field opsional `SyncService? sync` serta getter `syncClient`, dan mengekspor `sync_service.dart`.
- **Test:** [`test/sync_service_test.dart`](../test/sync_service_test.dart).

### I4 (P3-4): Posting Jurnal Inkremental Berbasis `ChangeLog` Dirty Key
- **Commit:** `ddd6154` (`perf(akuntansi): posting jurnal inkremental berbasis ChangeLog dirty key (I4)`)
- **Perubahan:**
  - [`lib/core/change_log.dart`](../lib/core/change_log.dart): menambahkan pelacakan `jurnalDirty`, `mutasiStokDirty`, serta `bersihkanJurnalDirty()`.
  - [`lib/core/ledger_repository.dart`](../lib/core/ledger_repository.dart): mengekstrak `_hitungRencanaPerSlot` yang dipakai bersama oleh `rencanaJurnalSemua` dan `postingJurnalInkremental([hariIni])` + getter `jumlahRencanaTerakhir`. Saat bersih langsung mengembalikan `0`; saat hanya entitas transaksi berubah, hanya slot kotor yang dihitung ulang dengan paritas 100% terhadap `postingJurnal` penuh.
- **Test:** [`test/posting_jurnal_inkremental_test.dart`](../test/posting_jurnal_inkremental_test.dart).

### I5 (P3-5): Tipe `Rupiah = int` & Konversi Kompatibel
- **Commit:** `91eccd7` (`refactor(akuntansi): tambah tipe Rupiah berbasis integer dan konversi kompatibel (I5)`)
- **Perubahan:** Menambah [`lib/core/rupiah.dart`](../lib/core/rupiah.dart) berisi `typedef Rupiah = int`, `keRupiah`, `rupiahDariFirestore`, dan `rupiahKeDouble`; mengekspornya lewat [`lib/core/akuntansi.dart`](../lib/core/akuntansi.dart) dan [`lib/main.dart`](../lib/main.dart); serta mengintegrasikan `keRupiah(v).toDouble()` ke `bulatAkun` tanpa mematahkan skema Firestore yang sudah ada.
- **Test:** [`test/rupiah_type_test.dart`](../test/rupiah_type_test.dart).

### I6 (P3-6): Batasi Listener Transaksi 12 Bulan Terakhir + `ambilDokumen` Arsip
- **Commit:** `475a4b3` (`perf(sinkron): batasi listener transaksi 12 bulan terakhir dan ambilDokumen arsip (I6)`)
- **Perubahan:** Menambahkan `bulanJendelaSinkron` (`12`), `batasTanggalSinkron`, `masukJendelaSinkron` (mendukung ISO/dd-MM-yyyy dan mempertahankan status aktif + penanda `TUTUP-BUKU`), serta `ambilDokumen` / `ambilInvoiceLama` pada [`lib/core/firestore_sync_manager.dart`](../lib/core/firestore_sync_manager.dart), lalu menerapkannya pada listener volume tinggi (`invoices`, `surat_jalan`, `cashflow_transactions`, `jurnal`).
- **Test:** [`test/sync_filter_periode_test.dart`](../test/sync_filter_periode_test.dart).

### I7 (P3-7): Pemilihan Mitra Sablon Spesifik per `ProductionTaskEntity` (`mitraId`)
- **Commit:** `be5f3bc` (`feat(produksi): pilih mitra sablon spesifik per ProductionTaskEntity via mitraId (I7)`)
- **Perubahan:** Menambah field `final String? mitraId` pada `ProductionTaskEntity` di [`lib/core/entities.dart`](../lib/core/entities.dart) (6 titik) dan [`lib/core/entities_json.g.dart`](../lib/core/entities_json.g.dart) (2 titik); memperbarui `_catatJasaSablon` di `indopack_repository.dart` agar memakai `task.mitraId` saat valid & bertarif (mengisi `pihakId`) dan fallback ke supplier pertama yang bertarif bila `null`.
- **Test:** [`test/jasa_sablon_mitra_test.dart`](../test/jasa_sablon_mitra_test.dart).

### I8 (P3-8): Invoice `Menunggu Persetujuan` di Jadwal Produksi Tentatif
- **Commit:** `a92f7d7` (`feat(jadwal): masukkan invoice Menunggu Persetujuan ke jadwal produksi tentatif (I8)`)
- **Perubahan:** Menambah `final bool tentatif` (`false` bawaan) pada `ProductionTaskEntity` (`entities.dart`, `entities_json.g.dart`), menambah `invoiceMenungguAcc()` dan memperbarui `tugasTentatif()` di [`lib/core/jadwal_tentatif.dart`](../lib/core/jadwal_tentatif.dart) dengan status `'TENTATIF'`, serta memastikan `urutkanAntrean` di `indopack_repository.dart` selalu mendahulukan tugas pasti sebelum tugas tentatif.
- **Test:** [`test/jadwal_tentatif_acc_test.dart`](../test/jadwal_tentatif_acc_test.dart).

### I9 (P3-9): Tolak `tutupBuku` Bila Masih Ada Mutasi Bank Belum Cocok
- **Commit:** `7fe1d76` (`feat(akuntansi): tolak tutupBuku bila masih ada mutasi bank belum cocok di periode (I9)`)
- **Perubahan:** Menambahkan penjagaan di [`LedgerRepository.tutupBuku`](../lib/core/ledger_repository.dart) untuk memeriksa `db.bankMutations` bertanggal `<= sampai` yang `!m.isMatched`, dan melempar `StateError` dengan jumlah mutasi yang belum dicocokkan sebelum posting/penguncian dijalankan.
- **Test:** [`test/tutup_buku_mutasi_bank_test.dart`](../test/tutup_buku_mutasi_bank_test.dart).

### I10 (P3-10): Cloud Function `postingJurnalOtomatis` (Server-Side Auto-Journal)
- **Commit:** `321bf31` (`feat(functions): tambah Cloud Function postingJurnalOtomatis dan tes jurnal server (I10)`)
- **Perubahan:** Membuat modul logika jurnal server [`firebase/functions/jurnal_server.js`](../firebase/functions/jurnal_server.js) (`AKUN`, `bulatRupiah`, `normalTanggal`, `validasiJurnalSeimbang`, `buatJurnalInvoiceServer`, `buatJurnalKasServer`, `prosesJurnalDokumen`) dan mendaftarkan trigger `postingJurnalOtomatis` (`invoices/{invoiceId}`) serta `postingJurnalKasOtomatis` (`cashflow_transactions/{txId}`) di [`firebase/functions/index.js`](../firebase/functions/index.js) dengan pengecekan tutup buku (`system/tutup_buku`) dan idempotensi `create`.
- **Test:** [`firebase/functions/jurnal_server.test.js`](../firebase/functions/jurnal_server.test.js) (4/4 lulus di Node `--test`).

---

## Catatan & Tindak Lanjut untuk Owner

1. **Deploy Cloud Functions (I10):** Fungsi `postingJurnalOtomatis` dan `postingJurnalKasOtomatis` belum di-deploy ke Firebase production sesuai aturan global; saat siap deploy, jalankan dari folder `firebase/`: `firebase deploy --only functions --project indopack-lestari` (butuh paket Blaze). Disarankan menguji lebih dulu pada emulator Functions saat JDK 21+ tersedia.
2. **Migrasi Lanjutan Field `Rupiah` per Entitas (opsional I5):** Fondasi `typedef Rupiah = int`, konversi aman `rupiahDariFirestore`, dan pembulatan `bulatAkun` sudah terpasang dengan paritas penuh seluruh tes eksisting; migrasi field entity per kelas dapat dilakukan bertahap jika diinginkan di sprint pembersihan berikutnya tanpa memutus data `double` lama.
3. **Batch Selanjutnya:** Batch 9 (`docs/TUGAS_AGY_2026-11-B9_SISA.md`, dengan `J7` menunggu keputusan owner `K9`) dan Batch Web (`dashboard admin web`).
