# Implementasi UI APK Indopack

| Area | Referensi lokal | Titik masuk Flutter | Status |
|---|---|---|---|
| Kerangka Owner dan Admin | FigCraft 01, 02, 04, 08 dan Stitch S09 | HomeShell, DashboardScreen, StokScreen, CashflowScreen, LainnyaScreen | Lima tab APK terpasang pada rute yang ada. |
| Login dan Operator | Stitch S01–S03 | Gate, LoginScreen, TugasSayaScreen, ProduksiScreen, AkunScreen | Audit layar dan pembatasan akses Operator masih terbuka. |
| Penjualan dan pembayaran | FigCraft 04–06 & 11, Stitch S10 dan S16 | InvoicesScreen, BuatInvoiceScreen, OrderDetailScreen, PersetujuanScreen | Pemetaan awal. Bundling, izin tanpa DP, dan alur tiga pembayaran perlu dibandingkan. |
| Gudang, SKU, PO dan opname | FigCraft 02–03, Stitch S04–S05 dan S13–S14 | StokScreen, ProdukDetailScreen, ProdukFormScreen, RestockScreen, POBaruScreen dan TerimaBarangScreen | Tab Stok terpasang. Audit form, picker dan detail PO masih terbuka. |
| Produksi dan jadwal | Stitch S03 dan S12 | ProduksiScreen, GanttProduksiScreen, PapanProduksiScreen, TugasDetailScreen | Akses tetap tersedia dari Beranda dan Lainnya. Audit jadwal dan alur stok masih terbuka. |
| Pengiriman | FigCraft 07 dan Stitch S15 | Surat Jalan, detail pesanan, dokumen PDF | Perlu audit kurir, plat, preset catatan, ekspedisi dan COD. |
| Keuangan dan laporan | FigCraft 08–12 dan Stitch S07–S08, S11, S16–S17 | CashflowScreen, LaporanScreen, GrafikScreen, RekonsiliasiScreen, EksporScreen | Tab Cashflow terpasang. Audit angka, dialog dan ekspor masih terbuka. |
| Pelanggan dan pengaturan | Stitch S06, S09, S11 dan S17 | CustomersScreen, CustomerDetailScreen, HppCustomerScreen, Pengaturan dan BackupScreen | Pemetaan awal. Audit visual dan interaksi masih terbuka. |

Referensi tersedia di docs/ui-refs/figma dan docs/ui-refs/stitch. Matriks ini mendokumentasikan pemetaan awal per area. Audit per dialog, tombol dan peran masih perlu dilakukan. Daftar proyek dan layar Stitch remote berhasil dibaca. Pemetaan ini memakai judul entri dan belum membuktikan kesetaraan visual.

### Inventaris proyek Stitch utama

| Entri | Area APK | Status |
|---|---|---|
| IndoPack Lestari - Laporan Laba Rugi & Analitik | laba_rugi | S07 disesuaikan: kartu periode dan tren pendapatan/laba; tes render lulus |
| IndoPack Lestari - Modal Lacak Order Kargo JNE JTR | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Stok Gudang (Foto Produk & Filter) | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Detail Peristiwa Log & Verifikasi Hash | Lainnya dan Pengaturan | Belum dibandingkan per frame |
| IndoPack Lestari - Operator Workspace (Tugas Saya) | TugasSayaScreen | S02 disesuaikan sebagian |
| IndoPack Lestari - Pusat Notifikasi & Alarm Produksi | Lainnya dan Pengaturan | Belum dibandingkan per frame |
| IndoPack Lestari - Impor Pembukaan Indopack | impor_indopack | S11 disesuaikan dan tes widget lulus |
| IndoPack Lestari - Rekening Bank Resmi Bersih | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| 4 · Analitik & Cashflow (FigCraft).png | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Pilih Rekening & Metode Bayar | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| Gemini_Generated_Image_ewtry5ewtry5ewtr.jpeg | Referensi dan aset | Referensi |
| IndoPack Lestari - Daftar PO Supplier | suppliers dan PO | Belum dibandingkan per frame |
| 2 · Tagihan & Piutang (FigCraft).png | hutang_piutang | Belum dibandingkan per frame |
| 08 · Cashflow · Buku Kas.png | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Detail Tugas QC & Sisa Sablon | tugas:id | S12: progres cetak dan batas tarif untuk Operator; tes widget lulus |
| IndoPack Lestari - Form Tambah Customer Baru | customers dan prospek | Belum dibandingkan per frame |
| IndoPack Lestari - Daftar Surat Jalan (Tab Resmi) | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Menu Pengaturan & Kontrol Owner | pengaturan | S09 disesuaikan |
| IndoPack Lestari - Terbitkan Surat Jalan Bundling | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Stok Sisa Sablon (Over-Print) | Produksi dan Jadwal | Belum dibandingkan per frame |
| 03 · Restock Barang Masuk.png | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Detail Produk (Hero Foto & Tutup Kompatibel) | Perlu pemetaan | Belum dibandingkan |
| IndoPack Lestari - Detail Customer & Riwayat Transaksi | customers dan prospek | Belum dibandingkan per frame |
| IndoPack Lestari - Gaji Karyawan & Slip Teks | gaji | S08: ringkasan belum dibayar dan pratinjau slip; tes widget lulus |
| IndoPack Lestari - Lacak GPS Armada Kurir Dodi Bintaro | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Tambah Rekening Bank Baru | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Tambah Item SKU Baru | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Buat Invoice Bundling Body & Tutup | invoices dan invoice_baru | Belum dibandingkan per frame |
| 01 · Beranda (Dashboard).png | Beranda | Belum dibandingkan per frame |
| 04 · Invoices.png | invoices dan invoice_baru | Belum dibandingkan per frame |
| IndoPack Lestari - Buat Invoice Bundling Vertikal Refined | invoices dan invoice_baru | Belum dibandingkan per frame |
| 3 · Rekonsiliasi Bank (FigCraft).png | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Log Aktivitas & Audit Staf | Lainnya dan Pengaturan | Belum dibandingkan per frame |
| IndoPack Lestari - Customer & Harga Kontrak | customers dan hpp_untuk | S06 disesuaikan: total piutang, pelanggan aktif, dan tautan harga kontrak; tes widget lulus |
| IndoPack Lestari - Detail Supplier & Riwayat PO | suppliers dan PO | Belum dibandingkan per frame |
| 06 · Buat Invoice.png | invoices dan invoice_baru | Belum dibandingkan per frame |
| IndoPack Lestari - Analitik Output Produksi & Reject QC | Produksi dan Jadwal | Belum dibandingkan per frame |
| 02 · Stok Gudang.png | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Buat Surat Jalan (Kargo JNE Trucking) | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Beranda Executive Dashboard | Beranda | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Konfirmasi POD Serah Terima | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Resep HPP & Dimensi Barang | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Buat Invoice Bundling Vertikal | invoices dan invoice_baru | Belum dibandingkan per frame |
| IndoPack Lestari - Form Tambah Staf Baru | Lainnya dan Pengaturan | Belum dibandingkan per frame |
| 11 · Tagihan & Piutang.png | hutang_piutang | Belum dibandingkan per frame |
| IndoPack Lestari - Daftar Surat Jalan (Tab Selesai) | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Detail PO Supplier & Status Penerimaan | suppliers dan PO | Belum dibandingkan per frame |
| 05 · Detail Invoice.png | invoices dan invoice_baru | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Tambah Jurnal Manual | laporan dan keuangan | Belum dibandingkan per frame |
| IndoPack Lestari - Detail Surat Jalan & POD COD | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| indopack_lestari_mobile_design_system_stitch_lock_apk.md | Referensi dan aset | Referensi |
| IndoPack Lestari - Daftar Surat Jalan (Tab Di Jalan) | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| pecahan_prompt_stitch_mobile_dari_prd_gap_screens.md | Referensi dan aset | Referensi |
| 09 · Tambah Transaksi Kas.png | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Pilih Ekspedisi & Kargo | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Daftar Surat Jalan (Tab Siap Kirim) | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| 01 · Beranda (Dashboard).png | Beranda | Belum dibandingkan per frame |
| IndoPack Lestari - Buat Invoice Bundling Keduanya Terpasang Tutup | invoices dan invoice_baru | Belum dibandingkan per frame |
| IndoPack Lestari - Jadwal & Papan Produksi | production, gantt_produksi, papan_produksi | S03 disesuaikan: tanggal, catatan lokal, salin/bagikan; tes widget lulus |
| IndoPack Lestari - Modal Tambah SKU Barang PO | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Jadwal & Papan Gantt Mesin | Produksi dan Jadwal | Belum dibandingkan per frame |
| IndoPack Lestari - Analitik Omzet & Tren Penjualan | laporan dan keuangan | Belum dibandingkan per frame |
| Pratinjau Surat Jalan Resmi Siap Cetak | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Backup & Restore Database Postgres | Lainnya dan Pengaturan | Belum dibandingkan per frame |
| IndoPack Lestari - Tab Jurnal Umum Lengkap | laporan dan keuangan | Belum dibandingkan per frame |
| 12 · Cashflow · Rekonsiliasi Bank.png | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Upload Banyak Struk & Bayar 3 Slot | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Analitik Arus Kas & 4 Rekening Bank | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Form Tambah Prospek Baru | customers dan prospek | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Tambah Slot Mesin | Produksi dan Jadwal | Belum dibandingkan per frame |
| IndoPack Lestari - Jadwal Otomatis Backup Cloud | Produksi dan Jadwal | Belum dibandingkan per frame |
| IndoPack Lestari - Buat Surat Jalan Kopi Kenangan Senja | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Detail Surat Jalan (Selesai Diterima) | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Buat PO & Bandingkan Supplier | suppliers dan PO | Belum dibandingkan per frame |
| IndoPack Lestari - Template Pesan WhatsApp Resmi | Lainnya dan Pengaturan | Belum dibandingkan per frame |
| IndoPack Lestari - Mobile Login | LoginScreen | S01 disesuaikan |
| IndoPack Lestari - Prospek & Tindak Lanjut Customer | customers dan prospek | Belum dibandingkan per frame |
| 1 · Buku Kas & Mutasi (FigCraft).png | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Stok Opname Fisik | opname | Ringkasan dan pencarian disesuaikan |
| IndoPack Lestari - Modal Salin Resep HPP | laporan dan keuangan | Belum dibandingkan per frame |
| 10 · Transfer Antar Rekening.png | cashflow dan dialog pembayaran | Belum dibandingkan per frame |
| IndoPack Lestari - Daftar Invoices (Tagihan & Faktur) | invoices dan invoice_baru | Belum dibandingkan per frame |
| IndoPack Lestari - Kelengkapan Dimensi Barang | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Detail Surat Jalan Terbit (Resi JTR Aktif) | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Neraca, Jurnal, Kunci Periode & Backup | Lainnya dan Pengaturan | Belum dibandingkan per frame |
| IndoPack Lestari - Daftar Supplier | suppliers dan PO | Belum dibandingkan per frame |
| 07 · Surat Jalan.png | surat_jalan dan dialog pengiriman | Belum dibandingkan per frame |
| IndoPack Lestari - Analitik Dashboard Bersih | Beranda | Belum dibandingkan per frame |
| IndoPack Lestari - Staf & Hak Akses (RBAC) | Lainnya dan Pengaturan | Belum dibandingkan per frame |
| IndoPack Lestari - Tambah SKU Baru Full Screen | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Terima Barang PO (Parsial) | terima_barang | Ringkasan penerimaan disesuaikan |
| IndoPack Lestari - Modal Tambah Dus SKU Baru | stock dan dialog gudang | Belum dibandingkan per frame |
| IndoPack Lestari - Modal Pilih Pasangan Tutup | invoices dan invoice_baru | Belum dibandingkan per frame |
| IndoPack Lestari - Persetujuan Tertunda | approvals | S10 disesuaikan dan tes widget lulus |


### Evaluasi UX pengaturan, persetujuan, dan impor

- S09 menempatkan persetujuan, kunci periode, dan impor pembukaan dalam satu grup khusus Owner. Rute dan pemeriksaan izin yang sudah ada dipakai kembali.
- S10 menampilkan kondisi kosong sesuai filter aktif. Jumlah badge dan daftar memakai transaksi dari aplikasi. Arus persetujuan dan peran tidak diubah.
- S11 mengikuti urutan pilih dua berkas, cek data, lalu simpan. Pratinjau menunjukkan nama berkas sumber dan membuka kembali pemilihan bila Owner perlu menggantinya. Rekonsiliasi, peringatan dan hak Owner tetap memakai aturan impor asli.
