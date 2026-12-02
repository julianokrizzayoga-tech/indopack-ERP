# Instruksi AGY · Kandidat rilis Indopack Lestari

## Tujuan dan batas

Kerjakan per batch sampai perubahan lolos audit independen. Targetnya satu alur bisnis yang konsisten dari APK dan Flutter Web Admin ke backend VPS, dengan PostgreSQL, lampiran bukti kas privat, dan pemulihan yang sudah dilatih. Gunakan fixture dummy serta staging lokal/terisolasi. Jangan deploy, mengubah data atau konfigurasi produksi, mengunggah dokumen nyata, atau mengirim bukti ke Cloudinary. Jangan mencetak token, kredensial, atau URL akses privat ke log. Audit keamanan secara defensif melalui review konfigurasi dan pengujian kontrol akses normal.

- Repo aplikasi Windows: `C:\src\gudangku_flutter`. Source VPS: `vps_server/`. Web produksi aplikasi berasal dari Flutter; inventarisasi apakah prototipe `web_dashboard/` dipakai sebagai target terpisah sebelum menyatakan cakupannya.
- Baca `AGENTS.md`, `CLAUDE.md`, `docs/HANDOFF.md`, `docs/REVIEW_INDEPENDEN_BATCH_AGY_2026-11-19.md`, dan `docs/SESI_STAGING_INDOPACK_2026-11-19.md`. Gunakan status dan kode saat ini sebagai sumber kebenaran. Temuan lama perlu diperiksa ulang.
- Catat branch, HEAD, dan perubahan lokal sebelum menyentuh kode. Pertahankan pekerjaan sesi lain. File `test/zz_preview_pembukuan_test.dart` milik sesi lain. Jangan hapus, ubah, atau ikut commit. Modul kecil, pakai ulang validator, satu perubahan per commit. Jangan mulai redesign UI. Layout PDF dan template Excel yang sudah disetujui dijaga.
- Flutter Windows memakai SDK `C:/flsdk` dan `PUB_CACHE=C:/pubcache`. Pakai filter regex tanpa spasi, misalnya `--name 'bukti.kas'`. Render layar yang disentuh pada lebar 360. Catat tes dilewati dan alasannya.
- Owner dan Admin biasa boleh menyetujui tanpa DP. Catat pelaku dan waktu. Pembayaran maksimal tiga kali per invoice, mencakup DP bila ada, manual, mutasi, dan COD. Pertahankan batas itu setelah refund sampai Owner memutuskan pengecualian. Jangan mengaktifkan jalur pengecualian staging sebagai aturan produksi.
- Rekening harus mendukung banyak bank, idealnya ID stabil saat alias berubah. BCA Andriansyah adalah rekening utama, sesuai konfigurasi. Saat barang sablon selesai diproduksi stok keluar satu kali. Piutang/hutang laporan dihitung per akhir periode. Diskon menambah modal sesuai aturan Indopack. Impor pembukaan 5 November 2026 hanya posisi dan transaksi terbuka, tanpa pembayaran atau stok ganda. Terapkan aturan usaha dari repository dan fixture.

## Batch 0 · Baseline dan staging

1. Inventarisasi transport aktif untuk invoice, kas, rekening, mutasi bank, lampiran, jurnal, stok, dan COD. Bedakan Firestore, API lama dan PostgreSQL staging. Telusuri dari tombol UI hingga penyimpanan dan sinkronisasi. Jangan mengandalkan nama tes lama sebagai bukti APK/Web.
2. Siapkan database PostgreSQL terpisah, dua worker, folder bukti privat bersama, Firebase Auth Emulator atau project staging, dan akun dummy Owner/Admin/Operator. Pastikan build mengarah hanya ke staging, cek asal dan endpoint aktual tiap klien. Gunakan token emulator untuk uji end-to-end.
3. Jalankan analyzer, suite Flutter, tes Node, dan build APK/Web baseline. Rekam exit code, versi, jumlah lulus/gagal/dilewati, dan log. Bedakan kegagalan lingkungan dari regresi. Jika bootstrap gagal, perbaiki atau laporkan detail yang dapat diulang.

## Batch 1 · Kas dan bukti privat VPS

Kondisi terakhir yang harus diverifikasi: `vps_server/routes/buktiKas.js` menyediakan endpoint upload/baca Owner/Admin. ID file dari SHA-256 dan direferensikan sebagai `bukti-vps:<id>` di Flutter. Endpoint lama `POST /api/transactions` menerima shape berbeda dan belum membawa ID bukti. Flutter saat ini punya jalur kas melalui Hive/Firestore dan pengiriman ke VPS. File sukses diunggah belum membuktikan transaksi lintas klien.

1. Gunakan jalur transaksi PostgreSQL idempoten untuk batch kas; telusuri `vps_server/routes/transactions.js`, modul ledger staging, `lib/core/impor_struk_massal.dart`, `lib/core/vps_sync_client.dart`, `lib/core/local_db.dart`, dan sinkronisasi Flutter. Petakan ID transaksi, tanggal, nominal, arah, kategori, ID rekening, referensi eksternal, ID bukti, dan pelaku. Jangan mem-post dua kali lewat jalur lama dan jalur baru. Jangan menggandakan jurnal antara Flutter dan backend.
2. Validasi seluruh batch dan keberadaan setiap bukti, peran, rekening aktif, periode buka, dan aturan invoice sebelum tulis. Commit semua transaksi, referensi bukti, dan jurnal dalam satu transaksi database. File boleh diunggah lebih dulu dan isi identik dedup, tetapi jangan menganggap upload sebagai commit kas. Tentukan pembersihan file yatim dengan masa tenggang dan verifikasi tidak ada referensi aktif.
3. Simpan operasi dan ID permintaan stabil sebelum request. Retry sesudah timeout/restart ke worker lain harus mengembalikan hasil yang sama. Tolak ID yang sama dengan payload berbeda. Tampilkan status tertunda dan alasan penolakan yang bisa ditindaklanjuti. Pastikan penolakan tidak meninggalkan mutasi kas lokal.
4. Akses unggah dan baca harus memverifikasi token dan role di server. Simpan file di luar web root, tidak dapat diakses dari URL publik. Validasi MIME dari isi, batas 5 MB dan format gambar/PDF. Gunakan folder atau mount yang sama untuk worker yang melayani route. Setel CORS khusus origin staging yang benar dan jangan mencatat isi file di log. Gunakan cache privat tanpa penyimpanan bagi respons file.
5. Uji multi-file dari APK ke Web dan arah sebaliknya. Cek PDF dan foto dapat dibuka setelah refresh pada perangkat kedua. Uji Operator dan pengguna belum login, reupload file yang sama, tanggal salah, periode terkunci, file hilang/ditolak, gagal saat menulis jurnal, dua worker, dan respons putus sesudah commit. Rekam jumlah transaksi kas, bukti, dan pasangan debit/kredit sebelum dan sesudah.

## Batch 2 · Rekonsiliasi bank, banyak rekening dan satu transfer

1. Selaraskan registry rekening di layar Pengaturan dengan registry VPS bersama. Pastikan rename alias menjaga ID, histori, dan pencocokan. Uji dua rekening berbeda, termasuk dua rekening dari bank yang sama. Referensi transfer yang sama pada rekening berbeda tidak dianggap transaksi yang sama.
2. Saat bukti transfer dan rekening koran mewakili transfer yang sama, pasangkan bukti/mutasi ke kas yang sudah ada. Jangan menambah pemasukan kedua. Kandidat tunggal harus cocok dengan rekening, arah dan nominal serta aturan tanggal. Kandidat ambigu meminta pilihan Admin. Pembayaran invoice tetap melalui validator slot. Jangan mengubah data historis yang ambigu.
3. Uji CSV dan XLSX, impor ulang, dua transaksi sah benar-benar identik, beda arah, beda rekening, beda tanggal, koreksi alias, transfer internal, mutasi terlambat, saldo akhir cocok/selisih, dan retry dua worker. Pertahankan jalur rekonsiliasi manual yang sudah dipakai.

## Batch 3 · Invoice tanpa DP, COD, refund dan periode

1. Backend menerima persetujuan tanpa DP dari Owner/Admin biasa dan menyimpan pelaku, waktu, serta jejak yang dapat dilihat. Operator tidak boleh menyetujui. Jalur tanpa DP tetap boleh dilunasi sampai tiga pembayaran.
2. Konfirmasi COD baru wajib punya invoice sah dan surat jalan pada status yang diizinkan oleh state machine existing. Jangan menandai diterima atau lunas jika invoice hilang, draft/batal, periode terkunci, atau slot habis. Replay yang sama harus tetap idempoten. Kegagalan tidak boleh mengubah stok, surat jalan, saldo dan jurnal.
3. Uji invoice tanpa DP sampai jurnal, manual + COD berbagi tiga slot, dua klien berebut slot terakhir, klik ganda, refund parsial/penuh, penguncian periode serentak, dan retry setelah respons hilang. Jika refund meninggalkan sisa dengan tiga slot terpakai, tampilkan alasan serta tindakan manual yang disetujui. Jangan merilis pembayaran keempat.

## Batch 4 · Uji operasional APK dan Web

1. Dari UI asli, jalankan penjualan biasa dan tanpa DP sampai produksi, stok, surat jalan, pembayaran, jurnal. Cek stok keluar pada produksi selesai dan tidak dipotong ulang saat pengiriman. Untuk pembelian, jalankan PO, terima sebagian, periksa stok dan hutang, bayar supplier dan cocokkan kas/jurnal. Jangan mengganti tindakan UI dengan UPDATE SQL.
2. Volume otomatis: dus penuh, sisa pack, pengiriman sebagian, kemasan belum lengkap, dan aturan pembagi ekspedisi. Tampilkan SKU yang datanya belum lengkap dan mencegah permintaan tarif yang tidak valid. Cek angka volume dan berat tertagih dengan hitungan manual.
3. Dokumen: hasil unduh invoice, PO, surat jalan, faktur hutang/piutang, penawaran, marketing dan label dus dari menu yang berlaku. Cek aksen kuning, posisi tanda tangan PO, serta kotak rekening hutang yang sudah dilepas. Cek paket Excel 19 varian yang ada termasuk pembukuan, stok, PPN, masterlist, dan kas. Cocokkan formula/nilai, format, sheet dan data dummy. Cek UX dan APK/Web pada 360 piksel serta ukuran desktop. Tidak perlu redesign.
4. Uji role Owner/Admin/Operator, restart, offline, pembatalan, jaringan putus di titik simpan, dan pembaruan ringan. Laporkan layar atau aplikasi yang belum diuji langsung.

## Batch 5 · Backup, restore dan gerbang rilis

1. Latih `pg_dump` dan restore penuh PostgreSQL ke target terpisah bersama folder bukti. Gunakan titik backup konsisten atau koordinasikan penulisan saat snapshot. Tes harus mengembalikan struktur, data, jurnal, role yang relevan, dan isi file sesuai checksum. Snapshot JSONB harness lama adalah bukti tersendiri.
2. Cocokkan sebelum/sesudah untuk saldo per rekening, stok/FIFO, piutang, hutang, daftar jurnal seimbang, nomor dokumen, dan referensi lampiran. Uji file hilang dan pemulihan ulang. Latih rollback kandidat rilis di staging.
3. Audit konfigurasi Cloudflare/reverse proxy secara defensif: HTTPS, origin staging, batas upload, cache untuk file privat, aturan peran, dan logging. Jalankan suite lengkap, build kandidat APK/Web, dan uji di emulator/perangkat serta Chrome dengan akun dummy. Rilis produksi hanya sesudah persetujuan terpisah dan bukti semua gerbang diterima.

## Format laporan AGY dan siklus pengerjaan ulang

Untuk tiap batch kirim ruang lingkup, file/commit atau diff, keputusan teknis, perintah persis, exit code, jumlah tes dan daftar skip, path log, serta status per skenario **LULUS / GAGAL / BELUM DIUJI / TERBLOKIR**. Untuk transaksi sertakan bukti hitungan sebelum/sesudah, ID sintetis, serta platform/peran yang digunakan. Pisahkan build berhasil dari eksekusi UI berhasil. Jangan bilang berhasil sebelum ada hasil tes atau bukti yang sesuai. Jangan tutup batch ketika hanya unit test yang lulus tetapi kriteria meminta dua klien sungguhan.

Evaluator membaca diff, mengulang tes inti secara independen dan membandingkan bukti dengan kriteria batch. Bila kurang, evaluator mengirim koreksi berisi temuan, dampak, lokasi, dan tes yang harus diulang. AGY memperbaiki lalu kirim bukti baru. Ulangi sampai seluruh kriteria wajib diterima atau ada blocker yang spesifik dengan bukti dan pemilik keputusan. Mulai Batch 0 dan Batch 1 terlebih dahulu. Batch selanjutnya dapat disiapkan sambil menunggu verifikasi, dengan endpoint dan data yang terisolasi.
