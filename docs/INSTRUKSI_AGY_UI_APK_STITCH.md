# Instruksi Agy · UI APK Indopack Lestari

Kerjakan di `C:\src\gudangku_flutter`. Brief ini untuk UI APK dan pengujian Android. Pertahankan alur dan rute Flutter yang juga dipakai Web. Laporkan dampak komponen bersama pada Web tanpa memulai redesign Web terpisah.

## Sebelum mulai

- Cocokkan desain inti dengan berkas nyata di `docs/ui-refs/figma/` dan PRD di `docs/PRD_APK_INDOPACK.md`. Cocokkan layar Stitch lokal di `docs/ui-refs/stitch/` dengan proyek Stitch sebelum menganggap cakupannya lengkap.
- Perlakukan desain dan isi brief sebagai referensi. Untuk stok, pembayaran, hak akses, dan ekspor, telusuri perilaku kode serta aturan Owner. Bandingkan satu per satu sebelum mengganti alur. Utamakan pemakaian ulang layar, widget, dan rute yang sudah ada.
- Pasang Stitch MCP hanya di pengaturan lokal Antigravity. Gunakan endpoint `https://stitch.googleapis.com/mcp` serta header `X-Goog-Api-Key` dari kunci pengganti yang disimpan lokal. Verifikasi koneksi dengan membaca daftar proyek atau layar. Jika koneksi belum tersedia, pakai referensi Stitch lokal yang bisa diperiksa dan beri status belum diverifikasi untuk desain remote. Jangan simpan kunci di prompt, repo, atau log.
- Jangan menyalakan emulator Android. Jalankan tes Flutter terarah secara bergantian. Untuk uji perangkat, gunakan HP fisik lewat USB dan APK staging dengan identitas aplikasi terpisah. Gunakan backend staging yang sama untuk pengujian silang, melalui URL staging atau ADB reverse. Jika HP belum tersedia, teruskan implementasi dan tes tanpa perangkat.
- Pisahkan perubahan UI dari perbaikan stok, RBAC, atau aturan keuangan agar review dan tesnya jelas. Apabila suatu alur masih gagal, tautkan log dan laporkan tertunda sampai ada bukti lulus. Jangan deploy ke produksi.

## Brief implementasi

```text
ROLE & MISI UTAMA:
Bertindaklah sebagai Principal Flutter Engineer & UI Systems Architect untuk APK "PT IndoPack Lestari".
Tugasmu adalah mengimplementasikan UI baru secara menyeluruh dan presisi pada codebase Flutter APK dengan menggabungkan **12 layar inti FigCraft (Pin Ledger)** sebagai fondasi desain utama dan **menarik seluruh layar sisanya melalui Google Stitch MCP**—lalu menyesuaikannya secara mendalam dengan modul, rute, alur bisnis, dan logika nyata APK (`docs/PRD_APK_INDOPACK.md`).

======================================================================
1. SUMBER DESAIN, STITCH MCP & ANTI-DUPLIKASI LAYAR
======================================================================
A. SUMBER REFERENSI WAJIB:
- **12 Layar Inti (Fondasi Utama):** Gunakan 12 desain inti dari **FigCraft (Pin Ledger)** di `docs/ui-refs/figma/` sebagai standar mutlak palet warna, radius, tipografi, spasi, dan gaya komponen (*Clean White `#F5F6F8` / `#FFFFFF`, border `1px #E5E7EB`, Deep Crimson `#8E0E24`, strict Sans-Serif `Plus Jakarta Sans` / `Inter` + `tabular-nums`, tanpa hamburger menu `≡`*).
- **Sisa Layar via Google Stitch MCP:** Gunakan koneksi **MCP server `stitch`** (`https://stitch.googleapis.com/mcp`) untuk mengambil/membaca seluruh layar tambahan yang sudah dibuat di proyek Stitch kita.
- **Layar/Fitur yang Belum Ada Desainnya:** Apabila saat audit ditemukan fitur/modul nyata di APK yang belum memiliki desain di FigCraft maupun Stitch MCP, **GENERATE UI-nya secara mandiri langsung di Flutter mengikuti 100% template & Design System yang sama persis** agar seluruh aplikasi seragam tanpa celah.

B. PRINSIP ADAPTASI UI KE APK & LARANGAN LAYAR DOBEL:
- **Sesuaikan UI dengan APK (Bukan Sebaliknya):** Apabila ada elemen pada desain FigCraft atau Stitch yang kurang sesuai dengan struktur data, alur bisnis, atau kebutuhan nyata APK, **WAJIB modifikasi & sesuaikan UI-nya agar mengikuti modul dan fitur nyata APK secara detail dan mendalam**, dengan tetap mempertahankan bahasa visual baru.
- **DILARANG KERAS ADA LAYAR DOBEL (ZERO DUPLICATE SCREENS):**
  - Jangan pernah membuat 2 layar atau 2 rute berbeda untuk fungsi yang sama (misal: Frame Analitik tetap memakai rute eksisting `grafik:arusKas` / `laporan`; daftar transaksi/piutang/rekonsiliasi tidak boleh dibuat kembar).
  - Konsolidasikan setiap modul ke 1 rute kanonis yang bersih dan saling terhubung dari Bottom Nav (`Beranda`, `Invoices`, `Stok`, `Cashflow`, `Lainnya`).

======================================================================
2. AUDIT MENDALAM PER LAYAR & GERBANG KELULUSAN KETAT
======================================================================
- **AUDIT SEBELUM IMPLEMENTASI:** Lakukan pemetaan menyeluruh seluruh layar, rute, dialog/sheet, tombol aksi, mode edit, hak akses peran (**Owner, Admin, Operator**), dan kontrak ekspor PDF/Excel di codebase saat ini + `docs/PRD_APK_INDOPACK.md`. Buat matriks: `[Modul/Rute APK] ↔ [Sumber UI: FigCraft / Stitch MCP / Generate Baru] ↔ [Penyesuaian Alur APK]`.
- **AUDIT & COMPARE SETIAP LAYAR SETELAH IMPLEMENTASI:** Bandingkan **setiap layar satu per satu** terhadap fitur nyata di codebase APK sebelumnya dan `docs/PRD_APK_INDOPACK.md`. Pastikan **0 fitur terlewat**, **0 tombol mati**, **0 layar dobel**, dan **0 regresi logika bisnis**.
- **ATURAN KERAS — DILARANG BILANG "LULUS" SEBELUM BENAR-BENAR LULUS TES:**
  - Kamu **DILARANG KERAS** menyatakan status *"Lulus"*, *"Selesai 100%"*, atau *"Siap Rilis"* apabila:
    1. Masih ada error/warning kritis di `flutter analyze`,
    2. Masih ada unit/widget test yang gagal atau belum dijalankan,
    3. Masih ada layar/fitur yang belum dibandingkan (*compare*) satu per satu dengan fungsi asli APK,
    4. Masih ada fitur/aksi yang hanya berupa *placeholder* UI tanpa logika nyata.
  - Wajib sertakan **Tabel Bukti Audit Per Layar** (Layar, Status Compare vs APK, Status Tes, dan Catatan Kekurangan bila ada). Jika masih ada yang belum lulus, nyatakan jujur **"BELUM LULUS"** dan perbaiki dulu sampai tuntas.

======================================================================
3. ATURAN BISNIS & FITUR WAJIB YANG HARUS DIIMPLEMENTASIKAN
======================================================================

A. BYPASS PRODUKSI UNTUK ORDER CUP POLOS ATAU TUTUP SAJA & BUNDLING:
- Jika Invoice / pesanan HANYA berisi **Cup Polos (tanpa sablon)** dan/atau **Tutup saja (Lid/Cap)**:
  - Pesanan **BISA langsung melewati (bypass) tahap Produksi / Work Order** menuju status **Siap Kirim / Terbitkan Surat Jalan** (setelah syarat DP / Bebas DP terpenuhi).
  - **Aturan Pemotongan Stok (Anti-Potong Ganda):**
    - Order dengan sablon → stok terpotong **1× saat produksi selesai** (Surat Jalan tidak memotong stok ulang).
    - Order polos / tutup saja (bypass produksi) → potong stok **tepat 1×** saat pemenuhan langsung menuju pengiriman.
- Di `BuatInvoiceScreen`, gunakan layout **Bundling Vertikal Body + Tutup** (opsional `+ Tambah Pasangan Tutup`), tombol cepat `+ Body` & `+ Tutup`, dan subtotal gabungan yang lega.

B. SURAT JALAN — INPUT MANUAL KURIR & PLAT NOMOR + CATATAN DEFAULT/KUSTOM:
- Pada `BuatSuratJalanScreen`, `DetailSuratJalanScreen`, dan cetak PDF Surat Jalan:
  1. **Input Manual Nama Kurir & Plat Nomor (WAJIB):** Sediakan field input **`Nama Kurir`** dan **`Plat Nomor Kendaraan`** (untuk pengiriman manual / Armada Internal / supir lepas), dapat diisi cepat (atau dipilih dari histori/daftar tersimpan) dan **wajib tampil di Detail Surat Jalan & PDF Surat Jalan**.
  2. **Catatan Default & Catatan Kustom:** Sediakan pilihan **Catatan Default** (preset 1-klik lewat *Scrollable Bottom Sheet Picker* yang bisa ditambah, diedit, dijadikan default utama, atau dihapus) DAN **Catatan Kustom** (teks bebas khusus untuk Surat Jalan tersebut).
  3. **Logika Stok PRD:** Surat Jalan **TIDAK memotong stok ulang** (tampilkan info faktual yang benar sesuai PRD).

C. AUDIT & IMPLEMENTASI SCROLLABLE PICKER (`MasterOptionPickerSheet`) + TAMBAH & HAPUS KATEGORI:
- Buat komponen reusable **`MasterOptionPickerSheet`** berupa **Bottom Sheet Picker dengan daftar *scrollable* (scroll bar yang jelas & nyaman) + kolom pencarian + tombol `+ Tambah` & `Hapus` kategori/opsi langsung di dalamnya** agar admin/user tidak perlu mengetik manual berulang kali dan bisa membangun otomasi input sendiri.
- **WAJIB AUDIT RELEVANSI DULU (JANGAN ASAL PASANG):**
  - Sebelum memasang, lakukan audit di seluruh form APK untuk menentukan field mana yang **benar-benar berulang & relevan** memakai *Scrollable Picker*, dan **JANGAN memasangnya pada field yang tidak relevan** (seperti nominal Rupiah, jumlah qty bebas, catatan kustom unik, nama penerima sekali pakai, nomor resi, dll.).
  - Modul/field yang WAJIB diaudit dan diterapkan:
    1. **Master SKU / Tambah & Edit SKU Baru:** `Kategori Produk` (Body, Tutup, Aksesoris, dll.), `Model`, `Ukuran`, `Material`, `Warna`, `Merk` (dilengkapi tombol `Auto` generate SKU & upload Foto Produk).
    2. **Cashflow & Beban (`Catat Kas`, `Beban Rutin`, `Kategori Beban`):** `Kategori Pemasukan` dan `Kategori Pengeluaran / Beban`.
    3. **Surat Jalan:** `Catatan Default Surat Jalan` (dan histori `Nama Kurir` / `Plat Nomor` armada jika relevan).
    4. **Produksi / QC / Terima Barang PO:** `Alasan Reject QC` dan `Alasan Downtime Mesin`.
  - **Aturan Tambah & Hapus Aman:** Penambahan kategori/opsi langsung tersimpan persisten & langsung terpilih; penghapusan kategori yang masih dipakai pada transaksi/SKU lama wajib menggunakan *soft-delete / arsip* + konfirmasi aman agar laporan historis tidak rusak.

D. PICKER BERLOGO RESMI: `PaymentMethodPickerSheet` & `ExpeditionPickerSheet`:
- **1. `PaymentMethodPickerSheet` (Cashflow & Pembayaran):**
  - Pasang 1 Selector Card ringkas tepat di bawah input Nominal pada `Catat Kas`, dan pakai ulang di `Catat Bayar Invoice`, `Transfer Antar Rekening`, dan `Bayar Gaji / PO`.
  - Tampilkan logo resmi dalam bingkai seragam `40×40dp` (`10dp` radius, border `1px #E5E7EB`) untuk:
    - **Transfer Bank:** BCA Andriansyah (Utama), Mandiri Yudha (Saving), BNI GMEI, plus rekening tambahan dari Pengaturan.
    - **QRIS:** dengan mapping settlement ke rekening bank tujuan agar rekonsiliasi bank PRD tetap akurat.
    - **E-Wallet (Grid 2×2):** GoPay, OVO, DANA, ShopeePay.
    - **Kas Tunai.**

- **2. `ExpeditionPickerSheet` (Logistik & Pengiriman — Seragam dengan `PaymentMethodPickerSheet`):**
  - **PENEMPATAN & PEMAKAIAN ULANG:**
    - Pasang Selector Card **`Pilih Ekspedisi *`** (menampilkan logo `40×40dp` + nama ekspedisi + sub-info layanan + panah `⌄`) di `BuatSuratJalanScreen` (saat tab Kargo/Ekspedisi dipilih) dan `DetailSuratJalanScreen`.
    - Gunakan juga logo ekspedisi (`32×32dp`) di `DaftarSuratJalanScreen` & `TrackingOrderScreen`.
    - Sediakan akses pemilih yang sama untuk kolom ongkir/ekspedisi di **`BuatInvoiceScreen`** dan **`TerimaBarangPOScreen`** (alokasi ongkir PO supplier).
  - **ISI & STRUKTUR `ExpeditionPickerSheet`:**
    - **Ringkasan Muatan di Atas** (opsional saat dipanggil dari Surat Jalan: total koli, berat tertagih `kg`, dan kubikasi `m³`).
    - **Pencarian Cepat** di bagian atas (dengan daftar *scrollable* rapi).
    - **Grup 1 (Kargo B2B & Volumetrik):** JNE Trucking (JTR), J&T Cargo, Indah Logistik Cargo, Sentral Cargo, Dakota Cargo — tampilkan logo resmi dalam bingkai seragam `40×40dp` (`10dp` radius, border `1px #E5E7EB`) beserta info pembagi volumetrik default (`/4.000` atau `/6.000`) yang otomatis mengisi/membantu kalkulasi kubikasi.
    - **Grup 2 (Instan & Sewa Armada):** Lalamove, Deliveree, GoBox.
    - **Grup 3 (Reguler & Sampel — Grid 2×2):** J&T Express, SiCepat, Paxel, AnterAja.
    - **Footer Tombol `+ Tambah Ekspedisi Kustom`** (tersimpan persisten di master ekspedisi lokal, memakai badge inisial bersih sebagai *fallback* jika tidak ada gambar logo, dan bisa dihapus/dikelola).

E. DASHBOARD SUMMARY → DRILL-DOWN ANALITIK GRAFIK & FILTER PERIODE:
- Pada **Beranda (`Owner` & `Admin`)**, kartu **Summary Ringkasan Utama** (Arus Kas Bersih, Omzet, Piutang, Output) dapat diklik untuk membuka layar **Analitik & Grafik** (memakai rute eksisting `grafik:arusKas` / `laporan` — tanpa layar dobel) lengkap dengan:
  - **Filter Periode:** `Hari Ini`, `7 Hari`, `Bulan Ini`, `3 Bulan`, `Tahun Ini`, dan `Pilih Tanggal`.
  - **Grafik & Diagram Nyata:** Grafik Batang/Garis & Diagram Donut yang otomatis mengikuti filter periode (dengan *empty state* jujur bila kosong).
- **Isolasi Operator:** Summary Operator hanya menampilkan produksi/kapasitas mesin, **0 Rupiah**.

F. SCHEDULE / JADWAL KALENDER TANGGAL BER-NOTE & BAGIKAN LIST NOTE KE WA:
- Di bagian atas layar **Jadwal Produksi**, tampilkan **Kalender Tanggal** dengan indikator visual (titik/badge note) pada setiap tanggal yang memiliki jadwal atau catatan (misal tanggal 1, 2, 3, 5, 6, 9, dst.).
- Klik tanggal → tampilkan **Daftar Jadwal & Catatan Harian** (bisa tambah/edit note per tanggal).
- Sediakan tombol **`Bagikan WA`** & **`Salin Note`** yang mengekspor jadwal dalam format **teks list note terstruktur** siap kirim ke WhatsApp.

G. FOOTER BOTTOM NAVIGATION 5 TAB DENGAN `LAINNYA` (HUB SEMUA FITUR):
- **Owner & Admin (5 Tab, tanpa hamburger menu `≡`):** `Beranda` · `Invoices` · `Stok` · `Cashflow` · **`Lainnya`**.
- Tab **`Lainnya`** membuka hub **Semua Fitur** (dengan pencarian fitur + 4 grup rapi: *Operasional & Pengiriman*, *Gudang, PO & Mitra*, *Laporan & Keuangan*, *Pengaturan & Sistem*) sehingga 100% fitur APK terjangkau rapi tanpa duplikasi.
- **Operator (3 Tab Terisolasi, 0 Finansial):** `Tugas Saya` · `Jadwal` · `Stok Sisa`.

======================================================================
4. LARANGAN KERAS UI DEKORATIF / USELESS / DI LUAR KONTEKS (ANTI-SLOP)
======================================================================
- **DILARANG** membuat badge `"LIVE"`, `"Live Sync"`, indikator sinkronisasi palsu, `"Gudang GD-01"`, titik GPS palsu, `"Tervalidasi Kriptografis"`, `"LEVEL 4: EXCEPTIONAL"`, `"Super Admin"` (peran resmi hanya **Owner, Admin, Operator**), `"Priority Dispatch"`, `"AKSES TEROTORISASI"`, atau ikon perisai dekoratif tanpa aksi.
- **DILARANG** memakai font **Serif** di mana pun, kartu berlatar kuning/krem, kotak hijau mencolok, emoji sebagai ikon UI, font monospace untuk ID/SKU, atau teks badge/nominal `Rp` yang terpotong (`...`) / pecah 2 baris.
- Target sentuh tombol aksi utama minimal **`48×48 dp`** dengan `tooltip` & `Semantics`.

======================================================================
5. EKSEKUSI BERTAHAP & LAPORAN BUKTI VERIFIKASI
======================================================================
Kerjakan secara berurutan per fase:
- **FASE 1 (Audit Menyeluruh + Koneksi Stitch MCP + Fondasi):**
  1. Tarik inventaris layar dari **12 layar inti FigCraft** dan **Google Stitch MCP**.
  2. Buat **Matriks Audit Lengkap**: seluruh modul/rute APK vs desain yang tersedia vs layar yang perlu digenerate baru + daftar **audit field relevan untuk `MasterOptionPickerSheet` (Scrollable Picker)**.
  3. Bangun fondasi Design System (`#F5F6F8`, `#FFFFFF`, `#8E0E24`, strict Sans-Serif, logo bulat full-bleed), `BottomNavigationBar` 5 Tab dengan `Lainnya`, serta 3 komponen reusable: `MasterOptionPickerSheet` (dengan scroll bar + tambah/hapus), `PaymentMethodPickerSheet` (berlogo), dan `ExpeditionPickerSheet` (berlogo + volumetrik).
- **FASE 2 (Modul Inti & Operasional):**
  - Implementasikan Beranda (Summary → Analitik Grafik + Filter Periode), Stok & Master SKU (Foto Produk + Auto-SKU + Scrollable Picker Default), Invoices (Bundling Body+Tutup + Bypass Cup Polos/Tutup + `ExpeditionPickerSheet`), Produksi & Jadwal (Kalender Ber-Note + Bagikan WA), Surat Jalan (**Input Manual Nama Kurir & Plat Nomor** + Catatan Default/Kustom + `ExpeditionPickerSheet` + Tracking Order), dan PO Supplier (`ExpeditionPickerSheet` ongkir PO).
- **FASE 3 (Keuangan, Menu Lainnya, Laporan & Pengaturan):**
  - Implementasikan Cashflow & Beban (`PaymentMethodPickerSheet` + CRUD Kategori), Menu `Lainnya`, Laporan & Ekspor, serta Pengaturan & Kontrol Owner.
- **FASE 4 (Audit Compare Per Layar & Tes Wajib — Gerbang Kelulusan):**
  - Jalankan `flutter analyze` (wajib 0 error) dan seluruh tes terkait (`flutter test`).
  - Lakukan **Compare 1-per-1 setiap layar** terhadap fitur asli APK dan PRD (cek: 0 layar dobel, 0 fitur hilang, 0 UI dekoratif useless, 0 pelanggaran stok/RBAC, semua picker & input kurir/plat berfungsi nyata).
  - Tampilkan **Tabel Bukti Audit Per Layar** di akhir laporan. **JANGAN nyatakan "Lulus" bila masih ada 1 item pun yang gagal tes atau belum sesuai APK.**
```
