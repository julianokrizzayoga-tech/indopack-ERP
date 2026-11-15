# Tugas agy — batch 9 (Sisa T-tasks: fitur & perbaikan dari Rencana November)

Dari: Peta Jalan Lengkap `docs/PETA_JALAN_LENGKAP_2026-11.md`. Sumber: `docs/RENCANA_IMPLEMENTASI_2026-11.md` bagian "Belum dikerjakan". Ikuti `.agents/rules/indopack-standar-agy.md`, termasuk SEMUA Pelajaran.

Dokumen ini adalah rincian tugas untuk Batch 9 yang dikerjakan setelah Batch 8 selesai. Tugas-tugas ini adalah sisa dari Rencana Implementasi November yang belum sempat dikerjakan.

---

## Aturan kerja batch ini

1. **Satu tugas = satu commit.** Urutan pengerjaan mengikuti nomor di bawah. Tiap tugas: tulis test skenario yang GAGAL dulu membuktikan masalah, lakukan perbaikan, dan pastikan test lulus.
2. Sebelum commit wajib:
   - `flutter analyze` 0 issue / 0 warning.
   - `flutter test` PENUH hijau (bukan hanya satu file).
   - `git diff --stat --cached` diperiksa baris yang berubah; pertahankan akhir baris asli (CRLF/LF).
   Jangan menulis ulang file utuh (akhir baris asli dipertahankan).
3. **Gerbang harus ada di repository, bukan hanya di UI, dan di SEMUA jalur masuk.** Sebelum memperbaiki, `grep` semua pemanggil/jalur lain yang menulis data yang sama dan sebutkan hasilnya di laporan.
4. **Keputusan owner tidak boleh dilanggar** (lihat Pelajaran K7): operator tetap boleh menulis hutang/jurnal; owner = admin (satu orang, tiga akun); produksi tanpa DP butuh ACC; tanpa Owner-ACC untuk kas keluar. Ragu = pilih opsi paling tidak merusak, jangan ubah perilaku di luar tugas, dan tulis di laporan bagian "Perlu keputusan owner".
5. **Tidak di-deploy.** Perubahan `firebase/firestore.rules` dan `firebase/functions` hanya ke file; owner yang deploy (`--account indopacklestari56`). Jangan push. Jangan menyentuh `lib/core/impor_indopack.dart`.
6. Test rules Firestore (emulator): kalau emulator tidak bisa jalan (butuh Java/firebase-tools), tulis file test-nya, tandai "BELUM DIJALANKAN" di laporan. Jangan mengklaim lulus.
7. Jangan menambah fitur atau perilaku yang tidak tertulis di tugas. Pekerjaan lain yang ditemukan: tulis di laporan sebagai saran.
8. Pajak/BPJS/QC formal TIDAK dikerjakan (keputusan owner). Kode PPN yang ada jangan diubah.
9. **Jangan sentuh:** `lib/core/impor_indopack.dart`, `lib/ui/screens/impor_indopack.dart`, `test/zz_preview_pembukuan_test.dart`.
10. **Perubahan entitas (`entities.dart`):** Kalau menambah field baru, wajib ubah 6 tempat di `entities.dart` (field, ctor, copyWith param, copyWith body, toFirestoreMap, fromFirestore) DAN 2 tempat di `entities_json.g.dart` (manual). Data lama tanpa field harus tetap terbaca aman dengan nilai bawaan (*default value*).
11. Nomor baris di tugas dihitung dari HEAD saat ini dan bisa bergeser. Cari lewat nama fungsi; jangan memakai nomor baris mentah.
12. Tugas J7 (harga customer) **menunggu keputusan owner K9**. Jangan dikerjakan sebelum K9 dijawab.
13. **Laporan hasil:** Tulis di `docs/LAPORAN_AGY_2026-11-B9.md` (per tugas: commit, file:baris, test baru, hasil analyze/test, hasil grep jalur lain, "Perlu keputusan owner").

---

## Dependensi antar tugas

```
J1 (supplier ID) ── J3 (banding harga bersih)
J2 (rekonsiliasi laba) — berdiri sendiri (T3 & T9a sudah selesai)
J4 (tentatif DP jadwal) — berdiri sendiri (T6 sudah selesai)
J5 (pecah order) — berdiri sendiri (T6 sudah selesai)
J6 (lihat jurnal) — berdiri sendiri (T4 sudah selesai)
J7 (harga customer) — menunggu K9
J8 (ongkir nilai) — berdiri sendiri
J9 (retur nota kredit PO) — berdiri sendiri
J10 (resep terstruktur) — berdiri sendiri
J11 (Master List faktur beda harga) — berdiri sendiri (T9a sudah selesai)
J12 (cek Piutang) — berdiri sendiri (G2 sisaPiutang sudah selesai)
J13 (mutasi ketat) — berdiri sendiri
J14 (saldo rekening koran) — berdiri sendiri
```

Bisa paralel (file berbeda): J2, J4, J5, J6, J8, J10, J12, J13, J14.
Harus berurutan: J1 → J3.

---

## Daftar tugas (J1 s/d J14)

### J1 (T10, temuan P5, usaha M) — Supplier ditautkan lewat ID

- **Ubah:** Batch stok, hutang pembelian, dan penawaran supplier menyimpan `supplierId` (ID). Nama supplier hanya tampilan. Pembacaan menerima data lama (nama, tanpa ID) dengan fallback pencarian nama.
- **File:** `lib/core/pembelian.dart:57`, `lib/core/retur_supplier.dart`, `lib/core/indopack_repository.dart:4117,7301`, `lib/core/entities.dart`.
- **Uji penerimaan (test GAGAL dulu):** Skenario: supplier "PT A" diganti nama jadi "PT A Baru" → semua termin, retur, riwayat harga, dan penawaran tetap tersambung ke supplier yang sama. Pencarian lewat ID, bukan nama.
- **Catatan:** G10 (`returKeSupplier` menerima `supplierId`) sudah dikerjakan di B6. Tugas ini memperluas ke seluruh modul pembelian.

### J2 (T11, temuan H5/H6, usaha M) — Jembatan rekonsiliasi Master List vs Laba Rugi

- **Ubah:** Buat laporan rekonsiliasi per bulan yang menjelaskan perbedaan antara Laba Master List (per invoice) dan Laba Rugi jurnal (per akun). Rumus: Laba Master List → − taksiran bahan + nyata → ± diskon → ± selisih faktur → = Laba L/R.
- **File:** `lib/core/rekonsiliasi_laba.dart` (baru), `lib/core/laporan_excel.dart`.
- **Uji penerimaan (test GAGAL dulu):** Test: buat siklus penuh (PO, terima, faktur beda harga, jual, kirim, bayar) → laporan rekonsiliasi menunjukkan jembatan dari Master List ke L/R dengan selisih 0.
- **Bergantung:** T3 (G18 ✅), T9a (✅).

### J3 (T13, temuan J2, usaha M) — Banding supplier dengan harga bersih

- **Ubah:** Tambah kolom `diskonPersen` di `PenawaranSupplierEntity`. Harga bersih = `(harga × (1 − diskon/100) + ongkir/pcs) ÷ (1 − reject%/100)`. Urutan banding supplier memakai harga bersih. Tampilkan tanggal datang vs tanggal butuh.
- **File:** `lib/core/entities.dart:2897` (`PenawaranSupplierEntity`), `lib/core/indopack_repository.dart:7309,4855`.
- **Uji penerimaan (test GAGAL dulu):** Test: supplier A harga 100 diskon 10% ongkir 5 reject 2%, supplier B harga 95 diskon 0% ongkir 10 reject 5% → harga bersih A < B → A di urutan pertama.
- **Bergantung:** J1 (supplier lewat ID).

### J4 (T17, temuan S3, usaha M) — Pesanan belum DP tentatif di jadwal

- **Ubah:** `cekKapasitas` dan data Gantt memperhitungkan pesanan yang menunggu DP sebagai tentatif. Tugas tentatif tidak mendorong tugas pasti. Di tampilan Gantt: warna pudar + label "Tentatif".
- **File:** `lib/core/indopack_repository.dart:6604`, `lib/ui/screens/gantt_produksi.dart`.
- **Uji penerimaan (test GAGAL dulu):** Test jadwal: 2 pesanan (1 sudah DP, 1 belum DP). Pesanan belum DP tampil pudar dan tidak menggeser deadline pesanan yang sudah DP.
- **Bergantung:** T6 (✅).

### J5 (T18a/b, temuan S6, usaha M) — Pecah order besar

- **Ubah:** Tugas produksi bisa dipecah jadi beberapa lot berdasarkan qty. Screen (setup mesin/sablon) hanya dihitung di lot pertama. Peringatan kalau satu tugas > 2 hari kapasitas.
- **File:** `lib/core/pecah_tugas.dart` (sudah ada, perluas), titik sambung jadwal.
- **Uji penerimaan (test GAGAL dulu):** Test: tugas 10.000 pcs dipecah 3 lot (4000+3000+3000). Screen hanya di lot 1. Total waktu = screen + (10.000 / kecepatan). Peringatan muncul kalau tugas > 2 hari.
- **Bergantung:** T6 (✅).

### J6 (T25, usaha S) — Tombol "Lihat jurnal" di detail invoice, PO, kas

- **Ubah:** Setiap layar detail (invoice, PO, kas) menampilkan tombol/link navigasi ke daftar jurnal yang difilter untuk dokumen itu.
- **File:** `lib/ui/screens/order_detail.dart`, `lib/ui/screens/restock.dart`, `lib/ui/screens/uang.dart`.
- **Uji penerimaan:** Widget test: tombol "Lihat jurnal" ada di layar detail invoice. Tap navigasi ke layar jurnal yang sudah difilter (`invoiceId` atau `kunci`).
- **Bergantung:** T4 (✅).

### J7 (T24b, usaha S) — Harga customer satu sumber — **MENUNGGU K9**

- **Ubah:** Harga bawaan untuk customer berasal dari field `hargaTetap` di `CustomerEntity` (atau entitas baru `HargaCustomer`), bukan dari harga invoice terakhir. Kalau field kosong, fallback ke harga terakhir (backward compatible).
- **File:** `lib/ui/screens/buat_invoice.dart:184-185`, `lib/core/entities.dart`.
- **Uji penerimaan (test GAGAL dulu):** Customer dengan harga tetap 5000 → invoice baru memakai 5000, bukan harga promo 4500 dari order terakhir.
- **Bergantung:** Keputusan owner K9 (harga terakhir vs tetap).
- **Catatan:** Jangan dikerjakan sebelum K9 dijawab.

### J8 (T29, temuan P2, usaha S) — Ongkir pabrik dibagi menurut nilai barang + opsi manual

- **Ubah:** Alokasi ongkir per baris PO punya dua mode: (1) otomatis proporsional menurut nilai barang, (2) manual per baris. Mode otomatis memakai Largest Remainder Method (sudah dikerjakan di H9).
- **File:** `lib/core/pembelian.dart:38`.
- **Uji penerimaan (test GAGAL dulu):** Test mode otomatis: ongkir 100.000, 3 baris nilai 60%, 30%, 10% → alokasi tepat 100.000. Test mode manual: alokasi dihitung dari input user, jumlah = ongkir.

### J9 (T30, temuan P7, usaha M) — Retur supplier sebagai nota kredit tertaut PO

- **Ubah:** Retur supplier menghasilkan nota kredit yang tertaut ke PO asal (lewat `poId`). Sisa hutang PO berkurang sebesar nilai nota kredit. Kalau retur > hutang PO, sisanya jadi piutang ke supplier.
- **File:** `lib/core/retur_supplier.dart`.
- **Uji penerimaan (test GAGAL dulu):** Test: PO 10 juta, retur 2 juta → nota kredit `NOTA-KREDIT-...` dengan `poId`, hutang PO turun ke 8 juta. Jurnal: Dr 2100 / Cr 1300 (harga modal FIFO) + selisih ke 5300.
- **Catatan:** Sebagian logika retur supplier sudah dikerjakan di B4 (`b2e2422`). Tugas ini menambah tautan ke PO.

### J10 (T33, usaha S) — Bahan resep dari teks ke struktur

- **Ubah:** Bahan resep sablon (tinta, kemas, pelarut) dari field teks `catatan` di `ProductEntity` ke field terstruktur (`List<ResepBahan>` atau sub-entity). Data lama teks tetap terbaca via parsing.
- **File:** `lib/core/entities.dart` (`ProductEntity`), `lib/core/entities_json.g.dart`.
- **Uji penerimaan:** Test: produk lama tanpa field resep terbaca normal (default `[]`). Produk baru dengan resep terstruktur bisa disimpan dan dibaca.
- **Catatan:** Ini persiapan untuk perhitungan HPP bahan yang lebih akurat di masa depan.

### J11 (Sisa T9, usaha M) — Master List: koreksi HPP batch terjual saat faktur beda harga

- **Ubah:** Master List menampilkan HPP yang sudah dikoreksi untuk batch barang yang sudah terjual sebelum faktur supplier masuk (selisih faktur). Perlu pemetaan: batch → baris invoice yang memakai batch itu.
- **File:** `lib/core/laporan_excel.dart`, pemetaan batch → baris invoice di `lib/core/selisih_faktur.dart` atau modul baru.
- **Uji penerimaan (test GAGAL dulu):** Test: PO harga 100/pcs, terima, jual 500 pcs, faktur masuk harga 95/pcs → Master List invoice lama menampilkan HPP 95 (bukan 100). Selisih 5 × 500 = 2.500 tercatat.
- **Bergantung:** T9a (✅).

### J12 (Sisa T14, usaha M) — Cek konsistensi Piutang Usaha vs sisa invoice

- **Ubah:** Tambah cek konsistensi: saldo akun 1200 (Piutang Usaha) di buku besar = Σ `sisaPiutang(invoice)` untuk semua invoice aktif. Kalau selisih, tampilkan daftar invoice penyebab.
- **File:** `lib/core/indopack_repository.dart:4492-4523` (atau `ledger_repository.dart` setelah I1).
- **Uji penerimaan (test GAGAL dulu):** Test: setelah siklus penuh (jual, bayar sebagian, retur), cek Piutang hijau (selisih = 0). Kalau ada pembayaran ganda → cek merah dengan invoice yang bermasalah.
- **Bergantung:** G2 (`sisaPiutang` ✅).

### J13 (R3, usaha S) — Pencocokan mutasi bank lebih ketat

- **Ubah:** Pencocokan mutasi bank memprioritaskan nominal tepat + tanggal ± 3 hari kerja. Tolak cocok ganda: satu mutasi hanya bisa dipasangkan ke satu invoice/cashflow, dan sebaliknya.
- **File:** `lib/core/mutasi_bank.dart`.
- **Uji penerimaan (test GAGAL dulu):** Test: dua mutasi masuk sama-sama 2 juta, dua invoice terbuka 2 juta. Mutasi 1 cocok ke invoice 1, mutasi 2 cocok ke invoice 2. Tidak ada cocok ganda.

### J14 (R4/R6, usaha S) — Cek saldo rekening koran + mutasi sinkron

- **Ubah:** Import rekening koran (CSV/Excel) → cek saldo akhir import vs saldo cashflow app per rekening. Selisih ditampilkan dengan daftar mutasi yang belum cocok.
- **File:** `lib/core/mutasi_bank.dart`.
- **Uji penerimaan (test GAGAL dulu):** Test: import 10 mutasi, 8 sudah cocok → saldo selisih = 2 mutasi × nominal. Setelah semua dicocokkan → saldo = 0.
