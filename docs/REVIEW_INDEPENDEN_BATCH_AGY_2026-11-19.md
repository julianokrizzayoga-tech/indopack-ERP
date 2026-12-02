# Review independen Batch AGY Indopack

Ruang lingkup adalah Batch 1–5, gerbang cutover, dan perubahan Faktur pada checkout lokal. Pengujian backend memakai data sintetis dan loopback.

| Batch | Bukti yang terverifikasi | Temuan yang masih terbuka |
|---|---|---|
| 1 · Daftar rekening | Unit test ID, alias, dan urutan serta uji dua worker lulus. Staging memuat daftar bersama saat startup. | Form Pengaturan masih memanggil `gk.rekening.save`. Metode tersebut menyimpan ke Hive dan mencoba Firestore, sementara endpoint penulisan registry VPS belum dipanggil dari form. Perubahan rekening dari layar belum terbukti sampai ke kedua klien. |
| 2 · Surat jalan dan COD | Uji repository dan dua worker membuktikan replay COD setelah respons hilang tanpa kas ganda. | Modul COD memeriksa status `DITERIMA` untuk replay, tetapi belum mewajibkan tahap pengiriman yang tepat atau invoice sah sebelum konfirmasi baru. Jalur `isCodPaid && invoice` juga membolehkan penerimaan dengan penanda COD saat invoice tidak ditemukan. Tambahkan validasi dan regresi sebelum cutover. |
| 3 · Jalur kas | Unit test dan tes HTTP supplier, transfer, refund, serta jurnal lulus. Otorisasi khusus Owner pasca-refund diuji di backend. | Endpoint supplier dan transfer belum dipanggil oleh Flutter. Parameter otorisasi Owner tersedia pada adapter, tetapi aksi Faktur belum meneruskannya. Dokumen handoff menyebut Opsi B sebagai keputusan Owner. Konfirmasikan aturan bisnis ini sebelum diaktifkan karena aturan sebelumnya membatasi pembayaran tiga kali. |
| 4 · Penerimaan | Skenario HTTP dengan Auth Emulator dan dua worker lulus. | Tes menurunkan stok dari 1.000 ke 900 melalui SQL setelah membuat Work Order. Tes tidak mengoperasikan APK dan Web Admin untuk siklus ini, sehingga belum membuktikan pengurangan stok dari tindakan normal aplikasi. |
| 5 · Pemulihan | Snapshot JSONB dan lima mirror relasional pulih ke database terpisah. Latihan rollback sintetis juga lulus. | Nama tes menyebut `pg_dump`, sedangkan implementasinya memakai JSON dan SQL buatan harness. Pengambilan snapshot juga memakai beberapa query tanpa satu transaksi baca konsisten. Uji `pg_dump` dan restore penuh PostgreSQL serta rekonsiliasi histori asli masih terbuka. |

## Urutan perbaikan sebelum cutover

1. Validasi keterkaitan invoice, status pengiriman, dan syarat COD pada server. Hubungkan perubahan rekening di layar ke registry bersama.
2. Terapkan jalur supplier dan transfer pada aksi Flutter yang sesuai. Konfirmasikan kebijakan refund tiga slot dan uji otorisasi di antarmuka jika disetujui.
3. Jalankan siklus penerimaan dari build APK dan Web pada database staging yang sama. Nilai stok harus berubah lewat tindakan normal dan diverifikasi sebelum dan sesudah.
4. Latih mekanisme backup produksi pada lingkungan terpisah memakai `pg_dump` dan restore. Cocokkan struktur, data, jurnal dan saldo. Jadwal cutover menunggu persetujuan Owner.

## Hasil uji backend

- 15 tes Node lulus, mencakup ledger atomik, registry rekening, jalur kas, dan rekonsiliasi.
- Dua skenario integrasi dalam Auth Emulator dengan PostgreSQL native lulus. Empat tes Flutter yang dijalankan melalui harness juga lulus.

## Hasil uji Faktur

- Analyzer bersih dan suite Flutter lulus 754 tes. Tes live yang dilewati suite biasa lulus melalui Auth Emulator.
- Render daftar dan detail pada lebar 360 lulus. Pencarian campuran huruf besar dan kecil menemukan nomor, nama pelanggan, nama usaha, serta produk. Kata kunci tanpa hasil menampilkan **Faktur tidak ditemukan**.
- Build Web Admin staging lulus. Chrome memasukkan nomor invoice dengan huruf kecil, menampilkan kartu yang benar, lalu menampilkan pesan kosong untuk kata kunci yang tidak cocok.
- Ekstraksi dari PDF uji menunjukkan nama barang bersih, nama pelanggan, dan nilai Rp12.500. Label bundling tidak ditemukan. Cetak fisik dan produksi tidak diuji.
