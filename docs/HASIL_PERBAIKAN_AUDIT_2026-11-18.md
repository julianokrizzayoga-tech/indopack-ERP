# Perbaikan hasil audit Indopack · 18 November 2026

Pekerjaan mengikuti [audit gabungan](AUDIT_MENYELURUH_INDOPACK_2026-11-18.md). Verifikasi menggunakan fixture lokal, APK debug, Web Admin staging lokal, dan Firestore Emulator. Daftar perubahan dan status di bawah memakai hasil yang sudah diamati selama sesi ini.

## Perubahan dan batasnya

| Area | Perubahan | Batas verifikasi |
|---|---|---|
| Izin customer tanpa DP | Form dapat dipakai Owner dan Admin. Penyimpanan izin mengantrekan invoice yang sudah disetujui dan sebelumnya menunggu DP. Rules mengizinkan akun Admin yang terdaftar dan terverifikasi. | Persetujuan per invoice dan persetujuan margin/MOQ memiliki alur sendiri. Backend VPS aktif tidak memakai aturan Firestore ini. |
| Batas tiga pembayaran | Validasi slot yang sama dipakai pada pembayaran manual dan COD. COD ditolak sebelum perubahan surat jalan dan kas jika slot habis. | Validasinya di repository aplikasi. Transaksi atomik dan idempotensi lintas perangkat membutuhkan kontrak API server. Kebijakan pembayaran setelah refund saat slot habis masih memerlukan alur bisnis yang jelas. |
| Akses dan periode | Rules melindungi baca invoice dan kas untuk staf kantor, serta memeriksa periode saat membuat transaksi kas. | Cakupan enam skenario emulator. Izin koleksi terkait dan peran runtime VPS perlu diuji terpisah. |
| Jurnal pembukaan | Fungsi Firebase menghentikan posting penjualan historis untuk invoice beridentitas impor pembukaan. Ledger Flutter tetap menangani saldo pembukaan. | Verifikasi rekonsiliasi jurnal produksi serta penanganan jurnal historis yang terlanjur ditulis masih terbuka. |
| Rekonsiliasi impor | Kartu piutang menunjukkan dasar jumlah baris serta TOTAL Excel dan selisih saat berbeda. | Total yang diimpor tetap Rp21.700.000 dari penjumlahan baris pada fixture. |
| Pesan lagi dan estimasi | Salinan memakai harga kontrak customer yang aktif jika ada. Pemeriksaan jadwal memakai hasil permintaan terbaru dan pembaruan form memeriksa apakah layar masih terbuka. | Skema penggandaan kemasan untuk seluruh variasi pesanan dan perbandingan estimasi dengan aktual masih perlu diperiksa. |

## Fitur yang sudah ada dan perlu didalami

- Dashboard **Perlu tindakan** sudah mengumpulkan status keterlambatan, kekurangan cup, piutang lewat tempo dan selisih pembelian dengan tujuan navigasi. Prioritas per dokumen dan bukti bahwa tiap tujuan membuka dokumen yang tepat masih perlu pengujian tersendiri.
- **Estimasi jadwal produksi** sudah tampil sebelum invoice disimpan. Pengukuran deviasi rencana versus waktu aktual dan janji kirim berdasarkan kapasitas lintas perangkat masih perlu validasi.
- **Laba per pesanan** sudah memakai rincian biaya dan tersedia di detail. Matriks margin estimasi versus aktual perlu menentukan snapshot biaya penawaran yang konsisten, termasuk data lama.
- **Saran Restock** sudah memperhitungkan stok fisik, stok dipesan, PO berjalan, serta lead time. Dukungan verifikasi pemasok dan alur PO → penerimaan → faktur sudah ada sebagai kontrol pembelian. Penguncian pembayaran karena selisih dan uji transaksi atomik pada API VPS masih terbuka.
- **Rekonsiliasi dan backup** tersedia di Flutter. Latihan pemulihan cloud ke lingkungan terpisah, rekonsiliasi stok dan kas lintas perangkat, serta audit kontrol tutup periode menggunakan target backend sesungguhnya masih terbuka.

Render form invoice pada lebar 360 juga memperlihatkan tombol Simpan draft terpotong menjadi “Simpan dr...” dan contoh estimasi lewat tenggat dengan kekurangan ditampilkan sebagai 0 jam. Periksa pembulatan durasi dan label tombol ketika perbaikan estimasi dilanjutkan.

## Temuan yang memerlukan lingkungan server

Server VPS/PostgreSQL dan toko publik tidak tersedia sebagai kode di repo ini. Kontrak transaksi kas/invoice/pembayaran, konflik dua perangkat, antrean offline persisten, rollback dan otorisasi API belum dapat diperbaiki serta disahkan melalui emulator Firestore. Integrasi Turnstile harus ditegakkan di titik autentikasi server dengan konfigurasi Cloudflare yang sah. Pemeriksaan kode menunjukkan alur login masih menilai token di browser. Tidak ada deploy yang dilakukan.

## Bukti verifikasi

- Suite Flutter penuh pada lebar 360 lulus 750 tes dan `flutter analyze --no-pub` bersih. Tes impor mengunci teks selisih pada kartu piutang agar perubahan label tidak menutupi perbedaan total Excel. Pengecekan ADB tidak menemukan perangkat terhubung, sehingga APK debug baru diverifikasi sampai build.
- Firestore Emulator menjalankan ulang enam pengujian dengan rules baru. Enam lulus, termasuk tiga yang gagal pada audit awal.
- Firebase Functions menjalankan 24 tes yang lulus dan 3 skenario placeholder yang dilewati. Tes pembukaan sebelumnya membuktikan fungsi membukukan penjualan historis dan kini lulus dengan perilaku yang diperbaiki.
- Web Admin standar dan staging dibangun ulang. Chrome staging lulus untuk Owner 1440, Admin 1024, dan Operator 360 menggunakan data sintetis. Build APK debug berhasil. Build memberi peringatan kompatibilitas Kotlin mendatang dan aset font Cupertino.
- Chrome membuka build Web Admin standar melalui rute lokal. HTTP 200, tombol Masuk tampil dan tidak ada galat JavaScript pada startup. API produksi diblokir selama tes ini.
- Tes fokus layar impor serta Pesan lagi lulus pada lebar 360. Render memperlihatkan kartu selisih piutang Rp1.420.000 dan harga kontrak Rp1.990 dalam fixture pemesanan ulang.
