# Laporan Pengerjaan Tugas Batch 3 (C1–C7) — Indopack Lestari

Tanggal: 2026-11-10  
Pelaksana: agy  
Aturan dipatuhi: `.agents/rules/indopack-standar-agy.md`, `CLAUDE.md`, `.claude/skills/aturan-kode-indopack/SKILL.md`.

---

## 1. Rincian Pengerjaan Tiap Tugas

### C1 (T10). Supplier lewat ID
- **Perubahan**:
  - `lib/core/entities.dart` & `lib/core/entities_json.g.dart`: menambahkan field `supplierId` pada `HutangPiutangEntity` dan `PenawaranSupplierEntity` (6 tempat di `entities.dart` dan 2 tempat di `entities_json.g.dart`).
  - `lib/core/indopack_repository.dart`: `recordSupplierDebtOnReceipt` dan pembuatan hutang baru menyimpan `supplierId`.
  - `lib/core/pembelian.dart` & `lib/core/retur_supplier.dart`: fungsi pembacaan data, kalkulasi skor supplier, perbandingan harga, dan termin mengutamakan pencarian berbasis `supplierId` dengan fallback aman ke nama (`idSupplierDari`) untuk data lama.
- **Commit**: `8221521` (`feat(pembelian): tautkan supplier lewat id pada batch, hutang, dan penawaran`)
- **Test**: `test/pembelian_test.dart` (test `pembelian.supplier_id: ganti nama supplier tetap tersambung ke termin, retur, dan riwayat harga`).

### C2 (T17). Pesanan Belum DP = Tentatif di Jadwal
- **Perubahan**:
  - Modul baru `lib/core/jadwal_tentatif.dart` (`extension JadwalTentatif on IndopackRepository`): fungsi `tugasTentatifDariInvoice` menghasilkan tugas tentatif dari pesanan disetujui yang menunggu DP tanpa memengaruhi status data tersimpan.
  - `lib/core/indopack_repository.dart`: memperbarui `urutkanAntrean` agar tugas pasti mendahului tugas tentatif (tugas tentatif tidak mendorong tugas pasti), serta menyertakan tugas tentatif dalam `cekJadwalPesanan`.
  - `lib/ui/screens/gantt_produksi.dart`: menampilkan bar tugas tentatif dengan warna abu-abu pudar (`#94A3B8`) dan menambahkan item legenda `Tentatif (belum DP)`.
- **Commit**: `0620d47` (`feat(produksi): pesanan belum dp tampil tentatif di jadwal dan cek kapasitas`)
- **Test**: `test/jadwal_tentatif_test.dart` (3 test unit logika dan kapasitas). Verifikasi tampilan di `build/tampilan/gantt_produksi.png`.

### C3a (T18 - Logika). Pecah Order Besar (Logika & Peringatan Kapasitas)
- **Perubahan**:
  - Modul baru `lib/core/pecah_tugas.dart` (`extension PecahTugas on IndopackRepository`): fungsi `isOrderBesar` (order > 2 hari kapasitas) dan fungsi `pecahTugasProduksi(ProductionTaskEntity task, List<int> alokasiQty, ...)`.
  - Waktu persiapan screen hanya dibebankan pada lot pertama (lot ke-2 dst. `jamScreen = 0`), seluruh lot tetap menautkan relasi `task_invoice_refs` ke invoice asal.
  - `lib/ui/screens/buat_invoice.dart`: menampilkan banner peringatan kapasitas berwarna oranye/amber ketika total jam pesanan melebihi 2 hari kerja kapasitas mesin.
- **Commit**: `b321bcf` (`feat(produksi): logika pecah tugas produksi besar per lot dan peringatan kapasitas`)
- **Test**: `test/pecah_tugas_test.dart` (4 test unit: jam screen lot pertama, pewarisan relasi invoice, validasi pembagian qty, dan ambang batas kapasitas 2 hari).

### C3b (T18 - Layar). Tombol Pecah Tugas di Detail Tugas Produksi
- **Perubahan**:
  - `lib/ui/screens/produksi.dart`: menambahkan tombol "Pecah tugas" di action bar layar dan di dalam kartu info task detail (`TugasDetailScreen`), serta modal bottom sheet `pecahTugasSheet` untuk input jumlah lot dan pembagian qty per lot.
  - `test/tampilan_test.dart`: menambahkan skenario visual render untuk `pecah tugas`.
- **Commit**: `5cd2149` (`feat(ui): tombol pecah tugas di detail tugas produksi`)
- **Render dilihat**: `build/tampilan/tugas_detail.png` dan `build/tampilan/pecah_tugas.png` (lebar 360px).

### C4 (T24b). Harga Customer Satu Sumber
- **Perubahan**:
  - `lib/core/indopack_repository.dart`: menyatukan penulisan dan pembacaan harga khusus ke entitas `hppCustomers` (field `hargaJual`). Fungsi `saveCustomerSpecialPrice` menyinkronkan data ke `hppCustomers`, dan fungsi `daftarHargaKhususCustomer` membaca dari `hppCustomers` serta menggabungkan data warisan `specialPrices`.
  - `lib/ui/screens/kontak.dart`: tab 'Harga' pada detail customer membaca dari `daftarHargaKhususCustomer`.
  - `lib/ui/screens/stok.dart`: deduplikasi pembacaan harga customer antara `hppCustomers` dan `specialPrices`.
- **Commit**: `56fbd21` (`feat(customer): satukan harga customer ke hpp customer hargaJual`)
- **Test**: `test/harga_customer_test.dart` (4 test unit verifikasi single source of truth, kompatibilitas data lama, dan deduplikasi).

### C5 (T25). Tombol "Lihat Jurnal" di Detail Invoice, PO, dan Kas
- **Perubahan**:
  - `lib/ui/kit.dart`: menambahkan dukungan controller opsional pada `GkSearch`.
  - `lib/ui/screens/laporan.dart`: `JurnalScreen` menerima parameter `referensi`, otomatis mengisi filter pencarian `_q` & `_searchCtrl`, memperluas pencocokan pada `b.pesanan`, serta menyetel periode default ke 'Semua' saat dibuka dengan filter referensi.
  - `lib/ui/routes.dart`: mendaftarkan rute terparameter `'jurnal': (ref) => JurnalScreen(referensi: ref)`.
  - `lib/ui/screens/order_detail.dart`: menambahkan tombol aksi dan opsi menu "Lihat jurnal".
  - `lib/ui/screens/restock.dart`: menambahkan tombol "Lihat jurnal" di action bar dan bagian Biaya & Hutang `PODetailScreen`.
  - `lib/ui/screens/uang.dart`: menambahkan tile menu "Lihat jurnal kas & umum" di daftar transaksi cashflow dan tombol "Lihat jurnal" di sheet detail transaksi.
- **Commit**: `514642e` (`feat(ui): tombol lihat jurnal di detail invoice, po, dan kas`)
- **Render dilihat**: `build/tampilan/order_detail.png`, `build/tampilan/po_detail.png`, `build/tampilan/cashflow.png` (lebar 360px).

### C6. Status "Offline" Macet (Pemulihan Listener Koneksi)
- **Perubahan**:
  - `lib/ui/app.dart`: menambahkan pemulihan listener koneksi otomatis dengan exponential backoff bertahap (mulai 10 detik, berlipat 20s, 40s, hingga maksimal 60 detik) saat listener Firestore stream mengalami error. Delay di-reset kembali ke 10 detik saat data stream normal diterima.
  - Memastikan timer reconnection dibatalkan saat sign out maupun dispose.
- **Commit**: `79ff8c0` (`fix(sync): pasang ulang listener koneksi setelah error dengan jeda`)
- **Test**: `test/koneksi_sync_test.dart` (2 test unit: verifikasi penjadwalan ulang dengan backoff bertahap dan pemulihan reset jeda).

### C7. Notifikasi (Penerima Owner & Batas Waktu Produksi Hari Kirim)
- **Perubahan**:
  - **Repo Kotlin** (`functions/cek.js` & `functions/cek.test.js`):
    - Menambahkan `rafkazrul@gmail.com` ke daftar `OWNER` pada `functions/cek.js`.
    - Menambahkan fungsi `mundurHariKerja` dan menyesuaikan kalkulasi deadline produksi agar memperhitungkan `batasProduksi` (deadline − hari kirim, melewati akhir pekan dan libur).
    - Commit repo Kotlin: `06de2c2` (`feat(notif): tambah rafkazrul ke penerima notifikasi owner dan batas produksi hari kirim`). (TIDAK di-deploy dan TIDAK di-push sesuai aturan).
  - **Repo Flutter** (`lib/core/alert_service.dart` & `test/alert_test.dart`):
    - Menyelaraskan notifikasi "produksi lewat deadline / hari ini" di `lib/core/alert_service.dart` menggunakan `_repo.batasProduksi(t, aturan)` (`deadline − hariKirim` hari kerja via `JadwalProduksi.mundurHariKerja`), sama persis dengan kalkulasi Papan Produksi.
- **Commit Flutter**: `cf8ed7c` (`fix(notif): samakan batas waktu notifikasi produksi dengan hari kirim ekspedisi`)
- **Test**: `test/alert_test.dart` (5 test unit termasuk verifikasi batas produksi hari kirim dan libur akhir pekan).

---

## 2. Hasil Pengujian Terakhir

### `flutter analyze`
```
Analyzing gudangku_flutter...                                   
No issues found! (ran in 7.8s)
```

### `flutter test` (Suite Penuh)
```
01:39 +626: All tests passed!
```
Total 626 test lolos, 0 gagal.

---

## 3. Gambar Layar yang Dilihat (Lebar 360px)
- `build/tampilan/gantt_produksi.png`: Bar tugas tentatif abu-abu pudar (#94A3B8) dan legenda "Tentatif (belum DP)" tampil rapi.
- `build/tampilan/tugas_detail.png`: Tombol "Pecah tugas" terlihat jelas di header dan info kartu tugas.
- `build/tampilan/pecah_tugas.png`: Modal bottom sheet input pembagian lot tugas tampil proporsional tanpa overflow.
- `build/tampilan/order_detail.png`: Tombol "Lihat jurnal" tampil rapi di action bar dan menu detail invoice.
- `build/tampilan/po_detail.png`: Tombol "Lihat jurnal" tampil di header dan section biaya & hutang PO.
- `build/tampilan/cashflow.png`: Menu tile "Lihat jurnal kas & umum" di layar cashflow rapi dan tidak merusak layout header.

---

## 4. Batasan & Pertanyaan untuk Owner
- **Tidak diubah / disentuh**:
  - `lib/core/impor_indopack.dart` dan `lib/ui/screens/impor_indopack.dart` tidak disentuh sama sekali.
  - `test/zz_preview_pembukuan_test.dart` tidak disentuh.
  - Tidak ada git push dan tidak ada deployment Cloud Function yang dijalankan.
- **Pertanyaan untuk Owner**:
  1. Pada Cloud Function `pengingatHarian`, apakah data `company_profile` perlu dibaca langsung dari Firestore untuk mengambil nilai `hariKirim` kustom usaha, atau cukup mempertahankan nilai default 1 hari kerja seperti profil bawaan?
