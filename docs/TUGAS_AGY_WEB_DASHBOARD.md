# Tugas agy — Batch Web: Dashboard Admin Web App

Dari: Peta Jalan Lengkap `docs/PETA_JALAN_LENGKAP_2026-11.md`. Dikerjakan PALING AKHIR setelah semua batch backend (B7–B9) selesai.

> **Scope:** HANYA dashboard admin web. TIDAK mendesain ulang semua 84 rute mobile app.
> Keputusan owner: "cukup desain versi web apk nya aja buat dashboard, jadi gajadi semua layar."

---

## Aturan kerja batch ini

1. **Scope:** HANYA dashboard admin web (desktop 1440px dan tablet 1024px). TIDAK mendesain ulang semua layar mobile app.
2. **Web app dashboard admin** yang consume repository/API yang sama dengan mobile app. Isi = fitur yang SUDAH ada di app mobile. Tidak menambah fitur baru backend.
3. **Satu tugas = satu commit.** Urutan pengerjaan mengikuti nomor. Untuk implementasi kode: tulis test skenario yang GAGAL dulu (widget test/unit test), lakukan perbaikan, dan pastikan test lulus.
4. Sebelum commit kode wajib:
   - `flutter analyze` 0 issue / 0 warning.
   - `flutter test` PENUH hijau (bukan hanya satu file).
   - `git diff --stat --cached` diperiksa baris yang berubah; pertahankan akhir baris asli (CRLF/LF).
   Jangan menulis ulang file utuh (akhir baris asli dipertahankan).
5. **Keputusan owner ditaati:**
   - Owner = admin (satu orang, tiga akun).
   - **Tidak di-deploy.** Tanpa deploy ke Firebase production langsung; perubahan rules hanya ditulis di file `firebase/firestore.rules`. Owner deploy.
   - Jangan push ke remote (`origin/main`).
6. **Jangan sentuh:** `lib/core/impor_indopack.dart`, `lib/ui/screens/impor_indopack.dart`, `test/zz_preview_pembukuan_test.dart`.
7. **Perubahan entitas (`entities.dart`):** Jika menambah field baru, wajib ubah 6 tempat di `entities.dart` (field, ctor, copyWith param, copyWith body, toFirestoreMap, fromFirestore) DAN 2 tempat di `entities_json.g.dart` (manual). Data lama tanpa field harus tetap terbaca aman dengan nilai bawaan (*default value*).
8. **Platform:** Flutter Web (atau standalone React/Next.js — menunggu keputusan owner).
9. **Warna merek:** ApexRed #B61722 + palet Pine Ledger.
10. **Gaya utama:** Mengikuti `indopack-fig.fig`, Pine Ledger sebagai contoh penerapan.
11. **Referensi visual:**
   - `ref1_dashboard_sit_bki.jpg` — sidebar, kartu KPI, grafik
   - `ref3_dashboard_corehr.jpg` — kartu putih lembut, angka besar, chip
   - `ref4_web_billing_aging.png` — kartu KPI satu baris, umur piutang 4 kolom
12. **Laporan hasil:** Tulis di `docs/LAPORAN_AGY_WEB_2026-11.md`.

---

## Langkah pengerjaan

### Tahap 1: Desain (Figma/FigCraft)

#### WEB-D1. Inventaris halaman web
- Tulis daftar halaman + konten wajib per halaman.
- Sidebar: Beranda, Invoices, Produksi, Restock/Stok, Cashflow, Hutang Piutang, Laporan, Kontak, Pengaturan, Katalog.

#### WEB-D2. Fondasi desain web
- Token warna (dari `indopack-fig.fig`): primary #B61722, neutral, success, warning, error, background.
- Tipografi: font, size scale (heading, body, caption).
- Spacing scale: 4, 8, 12, 16, 24, 32, 48, 64.
- Komponen dasar: sidebar, top bar, kartu KPI, data table, chart container, form dialog, breadcrumb, chip/badge, empty state, loading skeleton.

#### WEB-D3. Desain per halaman (Figma)
- Halaman Beranda + Perlu Tindakan
- Halaman Invoice (list + detail)
- Halaman Produksi (kanban + Gantt + detail)
- Halaman Stok & Restock (list + PO)
- Halaman Cashflow (rekening + transaksi + rekonsiliasi)
- Halaman Hutang Piutang (piutang + hutang + umur)
- Halaman Laporan (L/R + neraca + buku besar + Master List + cek konsistensi)
- Halaman Kontak (customer + supplier)
- Halaman Pengaturan (profil, mesin, rekening, pengguna)
- Halaman Katalog (etalase B2B)

### Tahap 2: Implementasi

#### WEB-I1. Setup proyek web
- Flutter Web setup (atau standalone framework — keputusan owner).
- Routing web: sidebar-based navigation.
- Auth: Firebase Auth (sama dengan mobile).
- Shared repository: import `lib/core/` yang sama.

#### WEB-I2. Halaman Beranda + Perlu Tindakan
- **Konten:**
  - Kartu KPI 1 baris: Omzet Bulan Ini, Laba Kotor, Kas Tersedia, Piutang Terbuka, Hutang Terbuka.
  - Grafik tren penjualan 6 bulan (dari data invoice per bulan).
  - Daftar Perlu Tindakan: ACC margin/MOQ/kredit, cup kurang, DP belum masuk, saran restock, invoice overdue.
- **Sumber data:** `perluTindakan()`, `dashboardData()`, `laporanJurnal()`.

#### WEB-I3. Halaman Invoice
- **List:** Tabel invoice dengan kolom: Nomor, Customer, Tanggal, Total, Sisa, Status Bayar, Status Approval.
  - Filter: status, tanggal range, customer.
  - Sort: tanggal, total, customer.
  - Pagination server-side.
- **Detail:** Baris barang, riwayat pembayaran, status produksi, surat jalan, tombol ACC/Batal/Cetak.
- **Sumber data:** `db.store.invoices`, `db.store.invoiceItems`, `db.store.payments`, `sisaPiutang()`.

#### WEB-I4. Halaman Produksi
- **Kanban:** Kolom Menunggu → Dikerjakan → Selesai. Kartu: nama produk, qty, mesin, deadline.
- **Gantt chart:** Timeline tugas per mesin (data dari `jadwalProduksi`).
- **Detail tugas:** Mesin, operator, progress, reject, catatan QC.
- **Sumber data:** `db.store.productionTasks`, `jadwalProduksi()`.

#### WEB-I5. Halaman Stok & Restock
- **Daftar produk:** Kode, Nama, Stok, MOQ, Harga Beli, Saran Restock.
  - Filter: kategori, stok rendah.
  - Tombol: Buat PO dari saran.
- **Detail produk:** Batch FIFO (qty, harga, tanggal masuk), riwayat mutasi.
- **Daftar PO:** Nomor, Supplier, Status, Tanggal, Total.
- **Sumber data:** `db.store.products`, `db.store.stockMovements`, `db.store.purchaseOrders`, `saranRestock()`.

#### WEB-I6. Halaman Cashflow
- **Ringkasan kas:** Kartu per rekening (BCA, Mandiri, Kas Tunai) dengan saldo.
- **Daftar transaksi:** Tanggal, Keterangan, Masuk, Keluar, Saldo.
  - Filter: rekening, tanggal range, kategori.
- **Rekonsiliasi:** Mutasi bank vs cashflow.
- **Sumber data:** `db.store.cashflowTransactions`, `rekonsiliasiBankData()`.

#### WEB-I7. Halaman Hutang Piutang
- **Tab Piutang:**
  - Per customer: nama, total piutang, umur piutang (current / 30 / 60 / 90+ hari).
  - Detail per invoice: sisa tagihan, jatuh tempo, status.
- **Tab Hutang:**
  - Per supplier: nama, total hutang, jatuh tempo.
  - Detail per PO/faktur.
- **Sumber data:** `sisaPiutang()`, `umurPiutang()`, `db.store.hutangPiutangs`.

#### WEB-I8. Halaman Laporan
- **Laba Rugi:** Pendapatan − HPP − Biaya Operasional = Laba Bersih. Filter periode.
- **Neraca:** Aset / Kewajiban / Ekuitas per tanggal.
- **Buku Besar:** Filter per akun dan periode.
- **Master List:** Invoice + HPP + margin per baris.
- **Cek konsistensi:** Daftar cek (Piutang, Persediaan, dll) dengan status hijau/merah.
- **Ekspor:** Tombol download Excel untuk setiap laporan.
- **Sumber data:** `laporanJurnal()`, `laporanMasterList()`, `cekKonsistensi()`.

#### WEB-I9. Halaman Kontak
- **Customer:** Daftar + detail (nama, alamat, batas kredit, termin, riwayat order).
- **Supplier:** Daftar + detail (nama, penawaran, skor, riwayat PO).
- **Sumber data:** `db.store.customers`, `db.store.suppliers`.

#### WEB-I10. Halaman Pengaturan
- **Profil usaha:** Nama, alamat, NPWP, logo, jam kerja, hari libur.
- **Mesin:** Daftar mesin + kapasitas.
- **Rekening:** Daftar rekening bank.
- **Pengguna:** Daftar user + role (Owner/Admin/Operator).
- **Sumber data:** `db.store.companyProfile`, `db.store.machines`, `db.store.rekening`.

#### WEB-I11. Halaman Katalog
- **Etalase B2B:** Produk yang ditampilkan di web publik.
- **Manajemen:** Tambah/edit/hapus produk katalog, atur harga etalase.
- **Sumber data:** `db.store.products` (subset untuk etalase).

---

## Kriteria selesai

- [ ] Semua halaman web berfungsi dan menampilkan data yang SAMA dengan mobile app.
- [ ] Responsive di 1440px dan 1024px.
- [ ] Auth: hanya Owner/Admin bisa akses dashboard.
- [ ] Kontras ≥ 4.5:1, warna sesuai merek.
- [ ] Tidak ada fitur baru di backend.
- [ ] Laporan `docs/LAPORAN_AGY_WEB_2026-11.md` lengkap.

---

## Catatan

- Kalau owner memilih framework selain Flutter Web (misalnya React/Next.js), arsitektur berubah: perlu API layer (Cloud Functions atau REST) di antara web frontend dan Firestore. Tugas tambahan: buat API endpoints.
- Kalau Flutter Web: bisa langsung import `lib/core/` dan `lib/core/entities.dart`. Hanya perlu UI baru di `lib/ui/web/`.
