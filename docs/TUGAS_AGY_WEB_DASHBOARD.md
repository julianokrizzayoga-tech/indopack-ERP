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

## Pemetaan Lengkap: Seluruh Layar & Fitur APK ke Web (37 Modul)

Setiap layar dan fitur yang ada di APK (`lib/ui/screens/*.dart`) memiliki padanan tampilan desktop di Web App tanpa ada yang dihilangkan:

| No | Modul APK | File Sumber APK | Padanan di Web Dashboard | Fitur Wajib yang Harus Ada di Web |
|:---:|---|---|---|---|
| 1 | **Beranda / Dashboard** | `dashboard.dart` | `/dashboard` | Kartu KPI 1 baris, grafik tren 6 bulan, daftar Perlu Tindakan (ACC margin/MOQ, cup kurang, DP belum masuk, restock, invoice jatuh tempo). |
| 2 | **Daftar Invoices** | `invoices.dart` | `/invoices` | Tabel invoice lengkap dengan filter status bayar, status approval, tanggal, customer, pencarian nomor. |
| 3 | **Buat / Edit Invoice** | `buat_invoice.dart` | `/invoices/baru` | Form buat invoice: multi-item cup, tutup otomatis/manual, harga customer, diskon bertingkat, DP nominal, cek stok real-time, hitung margin otomatis. |
| 4 | **Detail Invoice & Aksi** | `order_detail.dart`, `order_sheets.dart` | `/invoices/:id` | Rincian pesanan, riwayat pembayaran, tombol ACC Owner, dialog pembayaran (+ bukti transfer), batal invoice, catat refund, cetak faktur. |
| 5 | **Surat Jalan & Ekspedisi** | `surat_jalan.dart`, `kemas_sheet.dart`, `ongkir_sheet.dart` | `/surat-jalan` | Daftar surat jalan, form buat surat jalan saat produksi selesai, pembagian koli/dus, input resi ekspedisi & kurir, cetak surat jalan PDF, status kirim. |
| 6 | **Papan Produksi (Kanban)** | `papan_produksi.dart` | `/produksi/kanban` | Kolom antrean sablon (Menunggu → Dikerjakan → Selesai), kartu tugas dengan status mesin, operator, timer pengerjaan, dan filter tanggal. |
| 7 | **Gantt Chart Jadwal** | `gantt_produksi.dart` | `/produksi/jadwal` | Timeline Gantt per mesin, alokasi jam kerja (7 jam efektif + istirahat), visualisasi slack, tugas tentatif (pesanan belum DP), deteksi bentrok jadwal. |
| 8 | **Detail Tugas Produksi & QC** | `produksi.dart` | `/produksi/:id` | Rincian pengerjaan tugas, input qty reject & alasan cacat, foto bukti reject, catat hutang jasa sablon mitra (Rp35/pcs), tombol buka ulang tugas. |
| 9 | **Stok & FIFO Batches** | `stok.dart` | `/stok` | Tabel master produk, stok fisik vs dipesan, daftar batch FIFO per barang (tanggal masuk, modal + ongkir, sisa qty), kartu mutasi stok (11 tipe). |
| 10 | **Stok Opname & ACC Selisih** | `opname_acc.dart` | `/stok/opname` | Sesi hitung fisik berkala/multi-user, kalkulasi selisih fisik vs buku, persetujuan Owner untuk selisih, otomatis jurnal penyesuaian (akun 5300). |
| 11 | **Restock & Purchase Orders** | `restock.dart` | `/pembelian` | Saran restock otomatis ("pesan paling lambat"), buat PO ke supplier, status PO (Dipesan → Deal supplier → Diterima), terima PO atomik, alokasi ongkir pabrik (Largest Remainder). |
| 12 | **Faktur Supplier & Selisih** | `restock.dart`, `selisih_faktur.dart` | `/pembelian/faktur` | Pencatatan faktur supplier per baris barang, penyesuaian harga faktur vs PO, selisih masuk ke modal batch dan HPP invoice yang sudah terjual. |
| 13 | **Retur Supplier** | `retur_supplier.dart` | `/pembelian/retur` | Form retur barang cacat ke supplier, nota kredit tertaut PO asal, pemotongan hutang supplier via supplierId, jurnal balik persediaan. |
| 14 | **Kas & Cashflow** | `uang.dart` | `/cashflow` | Ringkasan saldo per rekening (BCA, Mandiri, Kas Tunai), tabel transaksi masuk/keluar, filter kategori & tanggal, dialog kas masuk/keluar tanpa approval. |
| 15 | **Rekonsiliasi Bank & Mutasi** | `mutasi_bank.dart`, `aturan_mutasi.dart` | `/cashflow/rekonsiliasi` | Impor rekening koran bank, aturan pencocokan otomatis (tanggal ±3 hari, nominal tepat), deteksi pembayaran invoice otomatis, tolak kategori Penjualan tanpa invoice. |
| 16 | **Piutang & Umur Piutang** | `tindak_lanjut.dart` | `/hutang-piutang/piutang` | Analisis umur piutang (Current, 1-30, 31-60, 61-90, >90 hari), batas kredit customer, sisa piutang satu sumber (dikurangi DP & retur), template WA penagihan. |
| 17 | **Hutang Usaha & Mitra** | `uang.dart` | `/hutang-piutang/hutang` | Daftar hutang pembelian supplier per jatuh tempo, daftar hutang jasa sablon mitra (HTG-SABLON), pencatatan pelunasan hutang. |
| 18 | **Retur Customer & Kredit** | `order_sheets.dart` | `/invoices/retur` | Penerimaan retur barang dari customer, kalkulasi kredit retur proporsional diskon nominal, pengembalian stok ke karantina/afkir, alokasi kredit ke invoice berikutnya. |
| 19 | **Karyawan & Payroll (Gaji)** | `gaji.dart` | `/karyawan/gaji` | Master data karyawan (skema tetap, harian, borongan sablon), pencatatan kehadiran/lembur, potongan kasbon karyawan, jurnal gaji bersih (tanpa kas masuk palsu), cetak slip gaji teks/PDF. |
| 20 | **Kasbon Karyawan** | `gaji.dart` | `/karyawan/kasbon` | Riwayat pinjaman/kasbon per karyawan, sisa saldo akun 1210 (Piutang Karyawan), pencatatan kasbon baru dan pelunasan otomatis saat gajian. |
| 21 | **Rincian HPP & Modal Produk** | `hpp.dart` | `/master/hpp` | Breakdown HPP per produk: modal cup (harga beli terakhir), modal tutup bundel/terpisah, modal sablon tinta/kemas, tarif fee marketing bertingkat, target margin minimal 10%. |
| 22 | **Laporan Laba Rugi** | `laporan.dart` | `/laporan/laba-rugi` | L/R komparatif periodik: Penjualan netto, HPP riil FIFO, Beban operasional (akun 6xxx non-HPP), Laba Bersih sesuai Pilihan A (G18). |
| 23 | **Laporan Neraca** | `laporan.dart` | `/laporan/neraca` | Neraca dari jurnal per tanggal akhir periode: Aset Lancar (Kas, Piutang, Persediaan), Aset Tetap & Akumulasi Penyusutan, Kewajiban (Hutang, Kredit Customer), Ekuitas. |
| 24 | **Laporan Buku Besar** | `laporan.dart` | `/laporan/buku-besar` | Kartu mutasi debit/kredit per akun (COA 27 akun standar), filter tanggal & akun, verifikasi keseimbangan saldo debit = kredit. |
| 25 | **Laporan Master List & Margin** | `laporan.dart`, `laporan_excel.dart` | `/laporan/master-list` | Tabel performa invoice per baris: omzet, HPP modal, fee marketing, profit bersih, persentase margin per pesanan. |
| 26 | **Tutup Buku & Lock Date** | `laporan.dart` | `/laporan/tutup-buku` | Fitur tutup buku bulanan, penguncian transaksi tanggal mundur di level Firestore rules, penanda jurnal TUTUP-tgl. |
| 27 | **Cek Konsistensi Data** | `laporan.dart` | `/laporan/konsistensi` | Audit integritas: Piutang vs sisa invoice, Hutang vs PO belum lunas, Nilai Persediaan vs batch FIFO, Kas vs Saldo bank koran. Indikator hijau/merah. |
| 28 | **Grafik & Analitik Visual** | `grafik.dart` | `/laporan/grafik` | Visualisasi tren omzet bulanan, produk terlaris (Pareto), utilisasi mesin sablon, rasio reject sablon. |
| 29 | **Ekspor Laporan (Excel/PDF)** | `ekspor.dart` | `/laporan/ekspor` | Download file Excel pembukuan standar: Master List, Stock Cup FIFO, Pivot Biaya Ops, L/R, dan Neraca. |
| 30 | **Data Customer & CRM** | `kontak.dart` | `/kontak/customer` | Database customer, riwayat transaksi, pengaturan termin jatuh tempo (bawaan ke invoice), batas kredit maksimal, status boleh tanpa DP. |
| 31 | **Data Supplier & Penawaran** | `kontak.dart` | `/kontak/supplier` | Database supplier, katalog penawaran harga & diskon, lead time kirim, skor rating ketepatan supplier. |
| 32 | **Mesin & Kalender Kerja** | `sistem.dart` | `/pengaturan/mesin` | Master mesin sablon, kapasitas cetak (pcs/jam), setelan jam kerja (09.00-17.00 istirahat 12.00-13.00), kalender hari libur nasional & pabrik. |
| 33 | **Akun Bank & Rekening** | `sistem.dart` | `/pengaturan/rekening` | Daftar rekening bank operasional (BCA, Mandiri, Kas Tunai), nomor rekening, saldo awal. |
| 34 | **Profil Usaha & Peran User** | `sistem.dart` | `/pengaturan/profil` | Identitas CV Indopack Lestari, threshold diskon approval (15%), batas margin minimal (10%), manajemen pengguna & hak akses role (Owner/Admin/Operator). |
| 35 | **Template Pesan WhatsApp** | `template_chat.dart` | `/pengaturan/template-wa` | Template teks otomatis wa.me: konfirmasi pesanan, invoice penagihan, pemberitahuan pengiriman surat jalan, slip gaji karyawan. |
| 36 | **Status Sinkron & Antrean Offline** | `galat_sinkron.dart` | `/sistem/sinkron` | Monitor koneksi Firestore, daftar antrean kirim offline, penanganan galat permanen (`permission-denied`), log reset sistem. |
| 37 | **Katalog Publik B2B (Etalase)** | `etalase.dart` | `/katalog` | Etalase web publik untuk calon customer melihat varian cup polos/sablon, ukuran, MOQ, dan link chat WA pemesanan. |

---

## Langkah Pengerjaan Web Dashboard (Tahap demi Tahap)

### Tahap 1: Desain Desktop (Figma / FigCraft)
- **WEB-D1. Desain Fondasi Web (Desktop Layout)**:
  - Sidebar navigasi tetap (kiri), Topbar (profil, status koneksi/sinkron, notifikasi Perlu Tindakan), Content Area responsif (1440px / 1024px).
  - Sistem token: ApexRed `#B61722`, Neutral White/Gray, typography scale desktop, data-density compact untuk tabel ERP.
- **WEB-D2. Desain Master Layout & Komponen Web**:
  - Komponen tabel data lebar (dengan sorting, filtering chip, multi-select, pagination).
  - Komponen form modal/drawer untuk input cepat (buat invoice, catat bayar, tambah produk).
  - Komponen Kanban board & Gantt timeline untuk produksi sablon.
- **WEB-D3. Desain Seluruh Layar (Modul 1 s/d 37)** mengikuti tabel pemetaan di atas.

### Tahap 2: Implementasi Kode Web
- **WEB-I1. Setup Shell & Navigasi**: Framework Flutter Web (import langsung `lib/core/` shared repository). Sidebar terstruktur dengan grup menu:
  1. *Dashboard & Penjualan*: Beranda, Invoices, Surat Jalan, Etalase.
  2. *Produksi & Logistik*: Kanban Produksi, Gantt Jadwal, Stok FIFO, Opname, Restock PO.
  3. *Keuangan & Akuntansi*: Kas & Bank, Rekonsiliasi, Piutang & Hutang, Retur, Penggajian.
  4. *Laporan & Analitik*: Laba Rugi, Neraca, Buku Besar, Master List, Grafik, Ekspor.
  5. *Pengaturan*: Customer & Supplier, Mesin & Jam Kerja, Profil, Template WA, Sistem Sinkron.
- **WEB-I2 s/d WEB-I37. Implementasi modul 1 s/d 37** secara bertahap dan teruji.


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
