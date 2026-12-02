# Batch staging Indopack dengan AGY

Kerjakan berurutan di chat AGY **App Logo And Invoice Settings**. Baca `AGENTS.md` dan [catatan staging](SESI_STAGING_INDOPACK_2026-11-19.md) yang relevan. Gunakan data sintetis dan loopback. Pertahankan UI, perilaku produksi, dan perubahan sesi lain. Biarkan `test/zz_preview_pembukuan_test.dart` di tempatnya. Sebelum mengedit, periksa status Git dan catat file yang sudah berubah. Jangan commit, deploy, atau reset repo selama evaluasi.

Untuk setiap batch, laporkan file dan tujuan perubahan, perintah uji dan hasilnya, serta batas yang belum diuji. Codex memeriksa diff, mengulang uji penting secara independen, dan mengirim koreksi dalam chat yang sama jika diperlukan. Batch berikutnya dimulai setelah hasil terverifikasi.

## Batch 1 · Identitas rekening staging

Selidiki sumber daftar rekening staging dan buat satu daftar sintetis bersama untuk APK dan Web. Pertahankan ID rekening yang sudah dipakai. Cegah rekening baru mendapat ID berbeda hanya karena dibuat di dua perangkat. Gunakan konfigurasi staging terisolasi. Pertahankan dukungan banyak bank, pemisahan saldo, dan identitas lama BCA. Hindari penggantian otomatis ID pada mutasi historis yang ambigu.

Lulus bila dua klien membaca konfigurasi rekening yang sama, alias nama yang berubah mempertahankan ID, dan referensi yang sama masih bisa diposting ke dua rekening berbeda. Buktikan impor ulang satu rekening tetap satu pembayaran. Rekomendasinya memakai ID permanen dengan alias tampilan yang dapat berubah. Pemetaan bagan akun produksi menunggu data rekening dan persetujuan cutover.

## Batch 2 · Tanda terima surat jalan

Pindahkan konfirmasi surat jalan staging ke penyimpanan server dan tarik kembali setelah restart. Satu dokumen memakai satu identitas tindakan. Untuk COD, pastikan kegagalan sebagian dan respons hilang dapat dipulihkan tanpa kas ganda atau perubahan saldo tak tercatat. Uji dua klien, satu Worker A dan satu Worker B. Rekomendasinya gunakan identitas surat jalan untuk koordinasi, dengan bukti lokal dummy dalam pengujian.

## Batch 3 · Jalur kas yang belum tercakup

Petakan kredit lebih bayar, refund yang menyisakan tagihan setelah tiga slot, dan mutasi keluar serta hutang. Uji aturan yang sudah ditetapkan Owner secara terpisah. Bedakan pemasukan invoice, pengeluaran supplier, dan perpindahan antarrekening pada pencatatan jurnal. Untuk sisa tagihan setelah tiga slot atau file tanpa referensi yang bisa dibuktikan unik, siapkan pilihan dan dampaknya. Jangan aktifkan slot keempat atau pencocokan berdasar tebakan.

## Batch 4 · Uji penerimaan APK dan Web Admin

Jalankan alur invoice tanpa DP yang disetujui Admin → produksi → surat jalan → pelunasan → jurnal dari dua klien staging aktif pada database yang sama. Uji juga Operator, pembayaran ulang setelah koneksi putus, restart klien, dan penutupan periode. Bandingkan stok, piutang, kas dan jurnal sebelum dan sesudah. Rekomendasinya simpan bukti dari interaksi aplikasi serta query PostgreSQL.

## Batch 5 · Backup, restore dan kesiapan cutover

Latih backup dan restore PostgreSQL lengkap di database sintetis terpisah. Cocokkan JSONB dan mirror relasional, termasuk pembayaran, kas, klaim mutasi, serta jurnal. Siapkan urutan migrasi, titik rollback dan indikator pemantauan. Cutover hanya setelah hasil batch sebelumnya lulus dan Owner menyetujui jadwal. Rekomendasinya latihan rollback dan rekonsiliasi sebelum rilis.
