# Desain ulang Indopack untuk APK dan Web Admin

## Arah pertama

Empat gambar dari owner menjadi acuan baru. Penerapannya memakai permukaan abu-hijau yang tenang, ringkasan angka dalam satu strip, tabel ringkas, serta panel jadwal grafit. Warna merah menunjukkan masalah yang perlu aksi. Logo mempertahankan identitas Indopack. Pada APK, daftar Perlu Tindakan muncul sebelum jadwal dan navigasi berada di bawah. Desktop menyandingkan jadwal dan daftar keputusan. Desain memakai ukuran 360 untuk APK, 1024 untuk tablet, dan 1440 untuk desktop. Arah Pine Ledger dari catatan lama digantikan.

`Indopack - Konsep UI v2.figcraft` adalah dokumen review saat ini. Halaman Identitas memuat logo dan palet. Halaman Web Admin 1440 dan APK 360 masing-masing memuat Dashboard, Invoices, dan Produksi dengan layer yang bisa diedit. V2 mengambil merah bata dan krem dari logo terbaru serta keterbacaan angka dan pemisah data dari Pine Ledger, dengan susunan operasional dari empat gambar rujukan. File tanpa `v2` dan `index.html` menyimpan eksplorasi sebelumnya. Empat tautan share Threads belum berhasil dibuka oleh alat verifikasi. Implementasi APK dan web menunggu persetujuan owner.

## Gelombang desain

| Sesi desain | Layar dan keadaan yang dimasukkan |
|---|---|
| 1. Fondasi dan dashboard | Login, onboarding, shell desktop/APK, Dashboard Owner/Admin, Tugas Saya Operator, Lainnya, pencarian, notifikasi, offline, kosong dan galat sinkron. |
| 2. Penjualan dan customer | Invoices, penawaran, buat invoice, detail, Pesan lagi, pembayaran, retur, Customer, Prospek, HPP Customer, harga kontrak, Surat Jalan dan ekspedisi. |
| 3. Produksi, stok, dan pembelian | Produksi, detail tugas, Gantt, papan, QC/reject, sisa sablon, Stok, master barang, kemasan, opname, Restock, PO, penerimaan, faktur supplier, Supplier dan Etalase. |
| 4. Keuangan dan laporan | Cashflow, rekening, hutang/piutang, umur piutang, rekonsiliasi, gaji, modal, PPN, beban rutin, jurnal, neraca, laba rugi, laba pesanan, laporan produksi, nilai stok, Master List, ekspor, impor, dan tutup buku. |
| 5. Sistem dan penyelesaian | Pengaturan, profil usaha, staf, approval, log, template chat, aturan produksi, tema, legal, backup, restore, dialog, sheet, validasi, dan keadaan tanpa izin. |

Inventaris rute `lib/ui/routes.dart` dan suite `test/tampilan_test.dart` menjadi daftar pembanding. Setiap rute, aksi berparameter, dan dialog perlu ditandai sebagai punya artboard APK, Web Admin atau keduanya, sesuai hak akses yang berlaku. Daftar di atas mengelompokkan cakupan. Ia belum menyatakan semua artboard sudah dibuat.

## Keputusan bisnis yang dibawa ke UI

- Label menu Invoices, Cashflow, Restock dan Hutang Piutang dari catatan Claude.
- Owner dan Admin biasa bisa mengizinkan customer tanpa DP menurut keputusan terbaru. Izin produksi, termin, dan pencatatan pembayaran ditampilkan sebagai informasi terpisah. Maksimal tiga pembayaran per invoice dan boleh lunas sekali bayar.
- Operator berfokus pada tugas produksi, jadwal dan QC. Harga, nilai invoice, kas serta laporan keuangan tidak muncul pada versi Operator.
- Status penting tidak mengandalkan warna saja. Tampilan pengujian meliputi menunggu DP, tanpa DP disetujui, slot pembayaran habis, stok kurang, transaksi offline, kunci periode, impor dengan selisih dan tidak ada izin.
- Catatan Claude lama menyebut web hanya dashboard dan persetujuan tanpa DP hanya Owner. Arahan terbaru mencakup semua layar Web Admin dan memberi hak tanpa DP kepada Owner serta Admin biasa.
