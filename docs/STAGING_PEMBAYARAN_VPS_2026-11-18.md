# Pembayaran atomik VPS di staging lokal

Source yang diperiksa berada di `vps_server/` dalam workspace Flutter. Tidak ada database atau kredensial produksi yang dipakai.

## Temuan dari source lengkap

- Handler kas dan impor mutasi lama memakai beberapa penulisan terpisah. Adapter PostgreSQL mengubah cache sebelum database mengonfirmasi commit. Snapshot satu koleksi yang diganti dari cache juga dapat menimpa perubahan worker lain.
- `POST /api/invoices` gaya lama membaca `items`, `status` dan `total` yang dihitung server. Jalur sinkronisasi Flutter saat ini mengirim representasi invoice dengan bentuk berbeda, tanpa membawa item di payload yang sama. Integrasi pembuatan invoice memerlukan pemetaan eksplisit dan tes round-trip.
- Kode produksi sebelumnya bisa menerima permintaan sebagai Owner ketika autentikasi tidak dikonfigurasi. Setelah perbaikan, `NODE_ENV=production` mewajibkan autentikasi. Pastikan pengaturan tersebut benar pada target deployment.
- Endpoint verifikasi Turnstile tersedia. Hubungannya dengan login Firebase masih terbuka. Pengaturan mode autentikasi produksi dan Turnstile perlu ditinjau terpisah.

## Perubahan

`vps_server/db/pembayaranAtomik.js` mengambil kunci baris invoice di PostgreSQL, membaca histori yang tersimpan, dan menulis pembayaran, kas, sisa invoice, jurnal serta mirror relasional melalui satu transaksi. ID permintaan sama mengembalikan hasil sebelumnya. ID sama dengan detail berbeda ditolak. Pembayaran ketiga harus pas melunasi sisa, dan pembayaran keempat ditolak. Invoice lama dengan saldo yang tidak cocok dengan histori ditolak agar histori dapat direkonsiliasi terlebih dahulu.

Route `POST /api/invoices/:id/pembayaran-atomik` khusus staging. Syaratnya `INDOPACK_ATOMIC_PAYMENT_STAGING=1`, `NODE_ENV` selain `production`, PostgreSQL siap, dan akun Owner/Admin yang terautentikasi. Body: `requestId`, `nominal`, `tanggal` ISO, dan `rekening` dari bagan akun kas VPS. Untuk server lokal, tetapkan `HOST=127.0.0.1`.

APK dan Web Admin masih menggunakan jalur lama. Sebelum cutover, migrasikan histori pembayaran dan invoice, validasi pemetaan item, lalu pindahkan pembayaran manual, COD, mutasi bank dan refund ke jalur konsisten. Uji juga kondisi transaksi berjalan bersamaan dengan penguncian periode. Endpoint staging dijaga karena penulisan jalur lama dan baru masih bisa saling memengaruhi bila keduanya diaktifkan pada database yang sama.

## Tes

1. `npm install --prefix build/vps-test --no-audit --no-fund @electric-sql/pglite`
2. `node --test vps_server/db/pembayaranAtomik.test.js`

Enam tes lulus dengan mesin PostgreSQL tertanam PGlite. Yang diperiksa adalah batas tiga slot termasuk setelah refund, pelunasan tepat, idempotensi, konflik dua permintaan pada slot terakhir, invoice lama, periode terkunci, dan rollback saat jurnal atau mirror gagal. PGlite memakai satu instans lokal. Uji PostgreSQL dengan dua koneksi dari dua worker dan Redis lintas worker masih terbuka.

`node --test tool/vps_smoke.test.cjs` lulus. Tes menggunakan paket runtime lokal di `build/vps-smoke/node_modules` untuk menyalin source ke folder uji lalu membuka server pada loopback. Health memberi HTTP 200 dan route invoice terlindungi memberi HTTP 503 saat kredensial autentikasi tidak tersedia, walau `REQUIRE_AUTH=false` disetel pada proses uji. Tes ini berjalan dengan SQLite kosong dan tanpa koneksi ke layanan produksi. `npm ci` seluruh lockfile berhenti karena galat npm. Instalasi paket runtime sesuai versi lockfile di folder uji terpisah selesai dan dipakai untuk smoke test.
