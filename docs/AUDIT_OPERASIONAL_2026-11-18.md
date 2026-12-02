# Audit operasional Indopack · 18 November 2026

**Kesimpulan.** Fondasi ERP lokal sudah mencakup kebutuhan utama pabrik cup sablon dan 746 tes Flutter lulus. Kesiapan memakai APK dan web secara bersamaan masih bergantung pada kesamaan data antarperangkat, konsistensi jurnal, dan pengujian izin di lingkungan staging. Dahulukan ketiganya sebelum memperluas dashboard.

Audit mencakup workspace pada commit `8c309f9` beserta perubahan lokal, termasuk kode VPS dan prototipe web. Handoff lama menjelaskan fondasi Firestore dan rencana web. Status saat ini diverifikasi dari kode dan tes. Audit tidak mengirim transaksi atau menjalankan deployment.

## Tujuan dan alur bisnis

| Alur | Hasil yang dibutuhkan owner | Bukti yang tersedia |
|---|---|---|
| Penjualan dan piutang | Harga dan margin sesuai aturan, MOQ atau margin rendah melalui persetujuan, maksimal tiga pembayaran per invoice | Suite invoice, harga kontrak, batas kredit, DP, refund dan idempotensi pembayaran lulus lokal |
| Produksi, stok dan pengiriman | Sablon menahan stok sampai produksi selesai. Barang yang sudah keluar tidak dipotong ulang saat dikirim | Suite jadwal, reject, stok dipesan, FIFO dan pengiriman lulus lokal |
| Pembelian dan hutang | Penerimaan barang mengisi batch FIFO dan hutang. Selisih faktur dan alokasi ongkir tercermin pada modal | Suite PO, selisih faktur, ongkir, hutang dan retur supplier lulus lokal |
| Pembukuan | Kas per rekening, tagihan per akhir periode, jurnal seimbang dan periode terkunci | Suite jurnal, neraca, rekonsiliasi, laporan dan kunci periode lulus lokal |
| Pembukaan 5 November 2026 | Impor saldo awal, stok dan faktur terbuka. Pembayaran lama hanya mengurangi piutang karena kasnya sudah tercakup di saldo awal | Tes dua workbook asli lulus lokal. Piutang Rp21.700.000 sesuai jumlah baris. Rumus TOTAL Excel hanya mencakup Rp20.280.000 |
| Kontak, dokumen dan pengelolaan | Customer dan supplier tetap terhubung ke dokumen. PDF, notifikasi, backup dan peran mengikuti kebutuhan operasional | Suite kontak, PDF, notifikasi, backup dan tampilan lulus lokal. Uji akun nyata dan pemulihan cloud masih terbuka |

## Temuan berdasarkan dampak

### P0 · Sinkronisasi VPS belum mencakup satu transaksi secara utuh

`lib/core/vps_sync_client.dart:11` mengaktifkan VPS secara bawaan. `lib/core/firestore_sync_manager.dart:244` menutup akses helper Firestore dalam mode itu. Pengiriman header invoice memiliki jalur VPS, sedangkan metode `syncInvoiceItem` dan `syncPayment` di baris 943 dan 958 masih bergantung pada helper Firestore. Tarikan VPS mulai baris 1580 memasukkan enam kelompok data, tanpa item invoice dan pembayaran. Jalur hapus generik juga masih memakai Firestore. Dampak yang perlu diuji di staging adalah invoice tampil di perangkat lain tanpa rincian atau tanpa riwayat bayar, serta data hasil pembatalan tetap muncul.

`pushSafe` di `lib/core/vps_sync_client.dart:25` mencatat kegagalan ke debug log. Metode itu tidak memasukkan mutasi ke antrean persisten atau menunggu konfirmasi sebagai bagian dari penyimpanan lokal. Uji offline harus membuktikan pembayaran dan gerakan stok tetap terkirim sekali setelah aplikasi ditutup dan jaringan kembali.

### P0 · Jurnal server berbeda dengan jurnal pembukaan Flutter

Reproduksi lokal memakai invoice sintetis berawalan `IMP-INV-`, total Rp100.000, sisa Rp60.000, dan status sudah dikirim. `firebase/functions/jurnal_server.js:86` menghasilkan piutang Rp100.000 dan kredit penjualan Rp100.000 pada tanggal kirim lama. Flutter mencatat sisa piutang sebagai saldo pembukaan lawan ekuitas. `firebase/functions/index.js:183` memanggil fungsi server untuk invoice terkirim. Dampak produksi bergantung pada trigger yang terpasang dan jalur penulisan yang dipakai. Perlu satu kebijakan posting dan tes paritas sebelum mengaktifkan atau menggabungkan kedua jalur.

### P1 · Bukti pengujian izin runtime masih kurang

Suite Firebase lokal menghasilkan 23 lulus dan 3 dilewati. Ketiga skenario emulator yang dilewati juga masih berisi komentar tanpa assertion. Pengujian teks rules memberi sinyal perubahan pola, sedangkan izin aktual per peran dan per dokumen perlu dibuktikan dengan request yang benar-benar dijalankan di emulator atau staging. Izin API VPS perlu matriks sendiri karena aturan Firestore berlaku pada backend berbeda.

### P1 · Dashboard HTML masih pada tahap prototipe

Repo memiliki Flutter Web di `web/` dan portal prototipe di `web_dashboard/`. Delapan kartu portal membuka delapan iframe yang dimaksud pada lebar 1440 dan 1024. Saat aset eksternal diblokir, konfigurasi Tailwind gagal dengan `tailwind is not defined`. File impor HTML juga menandai interaksinya sebagai feedback demo. Sebelum dipakai operasional, putuskan satu jalur web yang memakai aturan bisnis dan data resmi. Dokumen tugas web memiliki dua cakupan yang bertentangan, yakni dashboard saja dan padanan 37 modul. Rekomendasi audit mengikuti keputusan dashboard saja yang dikutip di dokumen tersebut.

### P2 · Label rekonsiliasi piutang di layar impor terlalu umum

Render 360 memperlihatkan label “Sama dengan Excel” untuk piutang Rp21.700.000. Peringatan di bawah menjelaskan bahwa TOTAL Excel adalah Rp20.280.000. Tampilkan “Sama dengan jumlah baris” dan selisih Rp1.420.000 langsung di kartu piutang agar owner melihat dasar angka sebelum menekan Simpan.

### P2 · Akses langsung dari UI berkurang, repository masih perlu dirapikan bertahap

Pencarian bentuk literal `gk.db.store` menghasilkan tiga titik di UI, yaitu dashboard, Lainnya, dan Restock. Ini ukuran sempit karena akses lewat alias atau wrapper perlu diperiksa saat modulnya disentuh. Mulai dari perhitungan metrik dan kebutuhan tindakan dashboard ketika perbaikannya diperlukan, dengan tes perilaku dan commit terpisah per domain.

## Verifikasi dan batas audit

- `flutter analyze --no-pub` bersih. `flutter test --no-pub --dart-define=LEBAR=360` lulus 746, termasuk layar dan skenario impor dari fixture.
- `flutter build web --no-pub` berhasil. Build memberi catatan aset font Cupertino yang perlu diperiksa pada layar yang menggunakannya.
- `flutter build apk --debug --no-pub` berhasil. Gradle memberi peringatan kompatibilitas Kotlin untuk beberapa plugin pada versi Flutter mendatang.
- Chrome menerima HTTP 200 untuk Flutter Web dan memasang `flutter-view` setelah CanvasKit disajikan dari hasil build lokal. Firebase SDK dari CDN diblokir pada pengujian ini. Login, dashboard terautentikasi dan transaksi di browser belum terverifikasi.
- `node --test` di `firebase/functions` memberi 23 lulus, 0 gagal dan 3 dilewati.
- Pemeriksaan Chrome pada portal HTML mengonfirmasi 16 perpindahan halaman. Koneksi eksternal diblokir selama pengujian lokal.
- Pengujian instalasi dan operasi APK di perangkat, lintas akun nyata, sinkron dua perangkat, retry offline, file picker HP, dan pemulihan backup dengan data staging belum tercakup oleh bukti di atas.

## Urutan rekomendasi

1. Tentukan sumber data yang berwenang. Di staging, buktikan alur buat invoice → DP → produksi → surat jalan → pelunasan → laporan muncul utuh di APK dan web. Ulangi dengan jaringan terputus, dua perangkat, dan pembatalan impor.
2. Samakan kebijakan jurnal pembukaan di klien dan server. Cocokkan saldo tiap rekening, piutang per invoice, hutang per faktur, stok per SKU dan neraca dari satu dataset. Angka lulus harus identik sebelum penutupan periode pertama.
3. Isi tes izin runtime dengan aksi dan assertion nyata. Verifikasi Owner, Admin dan Operator untuk approval, pembayaran, data gaji, pembatalan impor, kunci periode dan akses laporan.
4. Setelah transaksi dan izin stabil, validasi dashboard Flutter Web pada desktop dan tablet. Gunakan prototipe HTML sebagai referensi desain. Uji alur yang paling sering dipakai owner dengan data staging dan rekam hasilnya.
