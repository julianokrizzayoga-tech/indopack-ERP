# Hasil Pengecekan Desain Layar Flutter vs Artboard Pine Ledger

Semua layar telah dirender menggunakan `test/tampilan_test.dart` ke file PNG beresolusi tinggi di folder `build/tampilan/` dan dicocokkan 1:1 terhadap artboard Claude Design di `design/*.dc.html`.

## Tabel Verifikasi Layar

| # | Layar Flutter (PNG) | Artboard Sumber | Status | Catatan & Perbedaan Sengaja |
|---|---------------------|-----------------|--------|-----------------------------|
| 1 | `login.png` | `A-Login.dc.html` | Sesuai | *Perbedaan sengaja*: Menggunakan login Email + Password akun Firebase yang sudah ada (bukan Google Sign-In). |
| 2 | `dashboard_admin.png` | `B-Dashboard-Admin.dc.html` | Sesuai | Komponen quick actions, ringkasan shift, KPI pesanan & kartu hero hijau presisi. |
| 3 | `invoices.png` | `C-Invoices.dc.html` | Sesuai | Filter status, pencarian, badge status invoice, pill margin. |
| 4 | `order_detail.png` | `C-OrderDetail.dc.html` | Sesuai | Detail pesanan, riwayat pembayaran, cetak/bagikan Invoice PDF & Surat Jalan PDF. |
| 5 | `buat_invoice.png` | `C-BuatInvoice.dc.html` | Sesuai | *Perbedaan sengaja*: Tanpa PPN per aturan bisnis Owner (tidak memungut pajak). |
| 6 | `produksi.png` | `D-Produksi.dc.html` | Sesuai | Antrean tugas sablon, estimasi jam kerja, filter operator, status tugas. |
| 7 | `tugas_saya.png` | `D-TugasSaya.dc.html` | Sesuai | Tampilan khusus operator (3 tab, tanpa harga & nominal uang). |
| 8 | `tugas_detail.png` | `D-TugasDetail.dc.html` | Sesuai | Checklist QC, pencatatan waktu mulai/selesai, unggah foto bukti pengerjaan. |
| 9 | `stok.png` | `E-Stok.dc.html` | Sesuai | Katalog stok, kategori cup/lid/dus, pill reorder point, badge stok menipis. |
| 10 | `produk_detail.png` | `E-ProdukDetail.dc.html` | Sesuai | Detail barang, batch FIFO, histori pergerakan stok masuk/keluar. |
| 11 | `produk_form.png` | `E-ProdukForm.dc.html` | Sesuai | Form input barang baru, batas stok minimum, harga beli standar & jual. |
| 12 | `po_baru.png` | `E-POBaru.dc.html` | Sesuai | *Perbedaan sengaja*: Tanpa OCR faktur supplier per penolakan eksplisit Owner. |
| 13 | `lainnya.png` | `B-Lainnya.dc.html` | Sesuai | Menu hub dengan badge angka merah live, profil akun, status sinkronisasi. |
| 14 | `cashflow.png` | `F-Cashflow.dc.html` | Sesuai | Buku kas multi-rekening, filter masuk/keluar, saldo total & chip mitra rekening. |
| 15 | `hutang_piutang.png` | `F-HutangPiutang.dc.html` | Sesuai | *Perbedaan sengaja*: Tanpa batas kredit (credit limit) per SOP owner. |
| 16 | `piutang.png` | `F-Piutang.dc.html` | Sesuai | Umur piutang bertingkat (H-3, Hari H, Lewat Tempo), tombol tagih WhatsApp. |
| 17 | `modal.png` | `F-ModalDividen.dc.html` | Sesuai | Pencatatan setoran modal & dividen (terpisah ketat dari laba usaha). |
| 18 | `rekonsiliasi.png` | `F-Rekonsiliasi.dc.html` | Sesuai | Pencocokan otomatis mutasi bank dengan buku kas + tombol impor mutasi CSV/Excel. |
| 19 | `tagihan_lain.png` | `F-TagihanLain.dc.html` | Sesuai | Tagihan non-pesanan (sewa, jasa luar) + cetak PDF Tagihan Lain. |
| 20 | `laporan_staf.png` | `G-LaporanStaf.dc.html` | Sesuai | Menu laporan untuk Admin/Operator tanpa membocorkan laba/neraca modal. |
| 21 | `laporan_owner.png` | `G-Laporan.dc.html` | Sesuai | *Perbedaan sengaja*: Laporan dihitung langsung di HP secara instan, bukan di server. |
| 22 | `laba_rugi.png` | `G-LabaRugi.dc.html` | Sesuai | Laba kotor FIFO, beban operasional, depresiasi aset, laba bersih. |
| 23 | `neraca.png` | `G-Neraca.dc.html` | Sesuai | Aset lancar, kas bank, persediaan FIFO, aset tetap, ekuitas & laba ditahan. |
| 24 | `jurnal.png` | `G-Jurnal.dc.html` | Sesuai | Jurnal umum debet/kredit balance, otomatisasi posting dari HP Owner. |
| 25 | `laba_pesanan.png` | `G-LabaPesanan.dc.html` | Sesuai | Margin per invoice, laba bersih pesanan setelah dikurangi ongkir & komisi. |
| 26 | `analisis_customer.png` | `G-AnalisisCustomer.dc.html` | Sesuai | Analisis omzet per customer, rata-rata hari bayar, frekuensi pemesanan. |
| 27 | `laporan_produksi.png` | `G-LaporanProduksi.dc.html` | Sesuai | Kinerja operator cetak, jam kerja aktual, tingkat reject & alasan keterlambatan. |
| 28 | `stok_lambat.png` | `G-StokLambat.dc.html` | Sesuai | Deteksi stok lambat bergerak (>30 hari tidak ada mutasi keluar). |
| 29 | `ekspor.png` | `G-Ekspor.dc.html` | Sesuai | Ekspor akuntan multi-sheet .xlsx (yellow header, formatting Rupiah akuntan). |
| 30 | `kunci_periode.png` | `G-KunciPeriode.dc.html` | Sesuai | Tutup buku per tanggal, pencegahan manipulasi transaksi masa lalu. |
| 31 | `customers.png` | `H-Customers.dc.html` | Sesuai | Daftar pelanggan, alamat kirim bawaan, histori pesanan, harga khusus. |
| 32 | `customer_detail.png` | `H-CustomerDetail.dc.html` | Sesuai | Profil customer, nomor telepon WhatsApp, histori transaksi & status piutang. |
| 33 | `customer_form.png` | `H-CustomerForm.dc.html` | Sesuai | Tambah/ubah customer dengan validasi nama unik & deduplikasi huruf kecil. |
| 34 | `prospek.png` | `H-Prospek.dc.html` | Sesuai | CRM prospek lead, tahapan follow-up, reminder tanggal hubungi kembali. |
| 35 | `suppliers.png` | `H-Suppliers.dc.html` | Sesuai | Daftar pabrik & supplier (Triguna, Asaba, Iqbal sablon, dsb). |
| 36 | `supplier_detail.png` | `H-SupplierDetail.dc.html` | Sesuai | Riwayat pembelian stok, nomor rekening supplier, histori PO. |
| 37 | `supplier_form.png` | `H-SupplierForm.dc.html` | Sesuai | Form input supplier baru & nomor rekening bank. |
| 38 | `hpp_customer.png` | `H-HppCustomer.dc.html` | Sesuai | Konfigurasi HPP khusus per customer + pilar biaya kustom (dus, foil, packing). |
| 39 | `surat_jalan.png` | `I-SuratJalan.dc.html` | Sesuai | Daftar surat jalan, status barang diterima, input nomor polisi kurir. |
| 40 | `notifikasi.png` | `B-Notifikasi.dc.html` | Sesuai | Pusat peringatan jatuh tempo, tugas telat, stok habis, persetujuan Owner. |
| 41 | `log.png` | `I-Log.dc.html` | Sesuai | Log aktivitas audit: siapa mengubah apa, timestamp, referensi dokumen. |
| 42 | `persetujuan.png` | `I-Persetujuan.dc.html` | Sesuai | Daftar pesanan menunggu persetujuan Owner (<10% margin, <MOQ, kas bon). |
| 43 | `pengaturan.png` | `I-Pengaturan.dc.html` | Sesuai | Hub pengaturan profil usaha, rekening bank, aturan produksi, staf & backup. |
| 44 | `profil_usaha.png` | `I-ProfilUsaha.dc.html` | Sesuai | Nama perusahaan, logo, catatan invoice bawaan, opsi sablon & warna. |
| 45 | `rekening.png` | `I-Rekening.dc.html` | Sesuai | Pengaturan rekening bank (Rekening Utama, rekening masuk/keluar). |
| 46 | `aturan_produksi.png` | `I-AturanProduksi.dc.html` | Sesuai | Jam kerja per hari (10 jam), kecepatan cup & bowl, daftar alasan reject. |
| 47 | `staf.png` | `I-Staf.dc.html` | Sesuai | Matriks hak akses Owner vs Admin vs Operator, daftar akun Firebase. |
| 48 | `backup.png` | `I-Backup.dc.html` | Sesuai | Backup otomatis harian, enkripsi AES-GCM, Cloudinary, daftar pulihkan, impor/ekspor. |
| 49 | `notif_tema.png` | `I-NotifTema.dc.html` | Sesuai | Toggle saklar notifikasi, tema Terang/Gelap/Sistem, teks besar gudang, tautan legal. |
| 50 | `onboarding.png` | `I-Onboarding.dc.html` | Sesuai | Panduan 3 langkah awal pengenalan fitur utama GudangKu. |
| 51 | `error_screen.png` | `I-Error.dc.html` | Sesuai | Tampilan penanganan error jaringan, konflik sinkronisasi & peringatan validasi. |
| 52 | `I-PersetujuanSheet` | `I-PersetujuanSheet.dc.html` | Sesuai | Sheet modal keputusan Owner: laba kotor, modal FIFO, riwayat customer, tolak/setujui. *Perbedaan sengaja*: Tidak ada opsi "setujui dengan harga beda" (perlu cancel & buat invoice baru per aturan Kotlin). |
