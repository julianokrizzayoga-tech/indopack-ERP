# Audit aturan pembayaran, kesiapan staging dan Cloudflare

Audit lanjutan untuk Indopack Lestari, 18 November 2026. Dasar penilaian adalah kebutuhan pabrik cup sablon dan hasil audit operasional sebelumnya. Kode bisnis dan pengaturan produksi tidak diubah dalam audit ini.

## Aturan bisnis yang diperiksa

- Pelanggan yang mendapat persetujuan boleh masuk produksi saat pembayaran masih nol. Pelanggan lain mengikuti aturan tunggu DP.
- Tiga pembayaran adalah batas transaksi positif per invoice. Invoice boleh langsung lunas pada pembayaran pertama, atau dibayar bertahap. Implementasi saat ini mewajibkan pembayaran ketiga melunasi sisa. Refund dan pemakaian kredit retur mengikuti aturan slot yang sudah ada.
- Owner mengonfirmasi bahwa Owner dan Admin biasa boleh memberi izin tanpa DP. Halaman kontak dan Firestore saat ini membatasi flag customer ke Owner. Pada detail invoice, Admin biasa mengajukan persetujuan dan produksi belum dimulai. Ini ketidaksesuaian kebijakan lintas UI, API dan rules. Izin tanpa DP adalah wewenang tersendiri dari persetujuan margin, MOQ dan tutup buku.
- Form kontak menyimpan melalui `saveCustomer`. Tes lama yang membuktikan pesanan tertahan langsung masuk antrean memakai `setBolehTanpaDp`, yang tidak dipanggil form. Saat menyatukan approval, uji juga perubahan izin dari layar customer dengan invoice yang sudah telanjur menunggu.

## Temuan dan rekomendasi prioritas

| Prioritas | Temuan | Rekomendasi |
|---|---|---|
| P0 | Pembayaran manual menghitung slot dari data lokal. Penerimaan COD menulis `PaymentEntity` dan kas lewat jalur tersendiri. Tes diagnostik lokal gagal: setelah tiga pembayaran, refund Rp10.000 dan pelunasan COD, tercatat empat pembayaran positif. | Pakai satu pencatatan pembayaran, dengan validasi saldo dan slot di transaksi server. Tetapkan prosedur penagihan pascarefund saat ketiga slot sudah terpakai. Uji pembayaran manual, COD, pembayaran pembukaan, refund, kredit retur dan dua perangkat di staging. |
| P0 | Jalur VPS yang aktif belum membawa semua entitas transaksi. Pada `commitPaymentBatch`, kas dan invoice dikirim sebagai permintaan VPS terpisah dan tidak ada pengiriman record pembayaran melalui metode itu. Antrean gagal belum terbukti persisten, dan jurnal pembukaan berbeda di server Firebase. | Pilih satu sumber data resmi. Uji paritas item, pembayaran, stok, kas, jurnal dan posisi piutang dari APK dan web setelah muat ulang serta gangguan koneksi. |
| P1 | Izin tanpa DP di repo saat ini menjadi hak Owner. Admin tambahan masih menunggu ACC, bertentangan dengan keputusan terbaru. | Beri Owner dan Admin biasa hak ini di server, simpan siapa dan kapan menyetujui, lalu uji Owner, Admin dan Operator untuk persetujuan customer dan persetujuan satu invoice. |
| P1 | Turnstile login Flutter Web hanya memeriksa keberadaan token pada UI. Pemanggilan login Firebase tidak menyertakan token ke validator server yang terlihat di repo. Tes Turnstile saat ini menggunakan widget stub, sehingga tidak membuktikan validasi runtime. | Tegakkan validasi server yang sesuai dengan integrasi login. Ikat hasil validasi ke aksi, gunakan expiry dan penanganan gagal, lalu uji dengan konfigurasi Turnstile staging. |
| P1 | Rules Firestore mengizinkan staf membaca koleksi bisnis tertentu secara umum. Komentar aplikasi menempatkan Operator di produksi saja. Fungsi tanda tangan upload mencatat ketiadaan App Check sebagai peringatan. | Verifikasi matriks hak runtime per endpoint dan koleksi di backend yang dipakai. Audit kebijakan upload di staging sebelum menegakkan App Check, termasuk APK lama yang masih digunakan. |
| P1 | Owner mengonfirmasi staging belum tersedia. Sumber server VPS dan checkout publik tidak tersedia di workspace ini. | Siapkan URL dan akun uji, data sintetik, database dan kunci Turnstile staging yang terpisah dari produksi. Lakukan checkout dan transaksi E2E pada target itu. |

## Audit Cloudflare

- **Batas kepercayaan:** Browser dan APK mengirim input. Firebase mengautentikasi akun. API VPS seharusnya memutuskan izin dan validitas transaksi. Cloudflare melindungi permukaan edge dan bot. Proteksi setiap lapisan perlu bukti tersendiri.
- **Turnstile:** `login.dart` memeriksa token di UI lalu memanggil `gk.signIn(email, password)`. `auth_manager.dart` memakai Firebase Auth. `web/index.html` memuat skrip Cloudflare. Tidak ditemukan `Siteverify` di Flutter, web, atau Firebase Functions pada repo ini. Catatan keamanan lama menyebut Siteverify pada repo toko publik terpisah. Status deploy toko publik belum diverifikasi. Rujukan [Cloudflare Siteverify](https://developers.cloudflare.com/turnstile/get-started/server-side-validation/).
- **WAF dan rate limit:** periksa konfigurasi aktif pada hostname web dan API. Set batas per operasi berdasarkan trafik staging. Login, reset password, unggah dan checkout berbeda karakter dari sinkronisasi APK. Uji dengan akun sintetis agar aktivitas sinkronisasi normal tetap berjalan. Rujukan [Cloudflare rate limiting](https://developers.cloudflare.com/waf/rate-limiting-rules/).
- **TLS dan origin:** verifikasi Full (strict), sertifikat origin dan kontrol akses origin. Cek bahwa cache untuk respons API terautentikasi tidak membagikan data antar pengguna. Rujukan [Cloudflare Full (strict)](https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/full-strict/).
- **Pemeriksaan publik:** satu HEAD ke halaman utama HTTPS memberi status 200, `Server: cloudflare`, `CF-Ray`, `CF-Cache-Status: DYNAMIC`, `X-Content-Type-Options: nosniff` dan `X-Frame-Options: DENY`. HSTS dan CSP tidak terlihat pada respons itu. Hasil hanya berlaku pada halaman dan metode yang diperiksa.
- **Ruang lingkup bukti:** audit ini menilai kode lokal dan dokumentasi. WAF, TLS origin, cache rules, secret aktif, dan log Cloudflare belum diperiksa di akun Cloudflare. Tidak ada perubahan konfigurasi atau pengujian serangan pada layanan live.
- **Dependensi Firebase Functions:** `npm audit --omit=dev --package-lock-only` melaporkan 10 temuan, 9 moderate dan 1 low, termasuk `firebase-admin` dan `firebase-functions` sebagai dependensi langsung. Tinjau advisori dan jalankan ulang tes Functions setelah pembaruan terpisah. Nilai audit dependensi mencakup paket tercatat dalam lockfile dan belum membuktikan dampak pada deployment aktif.

## Apakah setara ERP atau Odoo?

Indopack sudah merupakan ERP khusus pabrik. Dokumen penjualan menggerakkan produksi dan stok, lalu pengiriman, piutang dan jurnal. Penerimaan pembelian membentuk modal FIFO dan hutang. Desain yang sesuai kerja harian mencakup kalkulasi cup dan tutup, approval margin, kerja sablon serta template Excel yang dipakai owner.

Cakupan dan kematangan operasional Odoo lebih luas. Rujukan Odoo menunjukkan termin dengan jadwal angsuran, manufaktur berbasis work center, dan kontrol proses shop floor. Untuk Indopack, pembuktian transaksi lintas perangkat, approval terpusat, runbook pemulihan dan rekonsiliasi adalah peningkatan yang lebih penting dari memperbanyak menu. Multi-gudang, staging QC formal, dan integrasi tambahan layak ditinjau ketika volume atau kebutuhan pabrik membenarkannya. Rujukan [Odoo Manufacturing](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/manufacturing.html) dan [Odoo Payment Terms](https://www.odoo.com/documentation/18.0/applications/finance/accounting/customer_invoices/payment_terms.html).

| Area | Indopack hari ini | Peningkatan yang paling relevan |
|---|---|---|
| Penjualan dan piutang | Penawaran, harga kontrak, MOQ, margin, batas kredit, transaksi pembayaran dan umur piutang | Satukan aturan transaksi di server dan bedakan izin mulai produksi tanpa DP dari termin jatuh tempo. Jika butuh jadwal 2–3 angsuran dengan tanggal berbeda, evaluasi model termin terpisah. |
| Produksi dan gudang | Jadwal sablon, tugas, reject, resep, stok dipesan dan batch FIFO | Pastikan satu lot bisa ditelusuri dari PO sampai invoice dan retur di dua perangkat. Perluas kontrol QC bila penyebab reject belum bisa ditelusuri dari catatan saat ini. |
| Pembelian dan pembukuan | PO, selisih faktur, ongkir masuk modal, hutang, jurnal dan kunci periode | Jadikan saldo awal, pembelian, penjualan, retur dan penutupan periode sebagai satu skenario rekonsiliasi bulanan yang bisa diulang. |
| Android, web, dan pemulihan | App Flutter, penyimpanan lokal, sinkronisasi, build web dan backup | Prioritaskan cakupan sinkronisasi, audit siapa menyetujui, dan latihan restore sebelum menambah fitur lintas gudang atau portal baru. |

## Urutan pengujian staging

1. Buat customer biasa dan customer yang mendapat izin tanpa DP. Pastikan hanya akun yang berwenang dapat menyetujui. Buat invoice tanpa pembayaran. Pastikan invoice customer berizin masuk produksi dan saldo kas tetap nol.
2. Selesaikan sablon dan terbitkan surat jalan. Pastikan stok keluar sekali. Lakukan satu skenario lunas sekali bayar dan satu skenario tiga pembayaran. Pastikan pembayaran ketiga wajib melunasi sesuai perilaku saat ini dan percobaan keempat tidak mengubah uang maupun jurnal.
3. Ulangi dengan COD, percobaan ulang setelah offline, dua perangkat, dan approval saat sesi lain masih menyimpan data lama. Cocokkan laporan per invoice dan per rekening pada APK serta web.
4. Verifikasi izin runtime, validasi Turnstile staging, backup dan restore. Simpan bukti saldo, perubahan stok, status dan audit trail sebelum dan sesudah.

## Hasil verifikasi lokal

- `flutter analyze --no-pub` bersih. Seluruh suite Flutter pada lebar 360 lulus 748, termasuk dua tambahan tes tanpa DP. Satu skenario melunasi tagihan sesudah produksi menggunakan tiga pembayaran, termasuk penolakan pembayaran ketiga yang kurang dan pembayaran keempat. Skenario lain melunasi saat pembayaran pertama.
- Tes diagnostik COD terpisah gagal. Tes ini mengecek aturan maksimum tiga, sementara hasil aktual empat pembayaran positif. Berkas diagnostik ada di `build/audit_cod_test.dart` dan berada di luar suite reguler.
- Suite Node Firebase Functions lulus 23, gagal 0, dan melewati tiga skenario emulator. Login, transaksi lintas APK dan Web, serta aturan Cloudflare runtime belum dapat dinyatakan lulus tanpa staging.
- Build Flutter Web terbaru berhasil. Chrome menampilkan halaman login dari build lokal pada lebar 1440 dan tidak mencatat galat JavaScript saat startup. Pengujian mengizinkan unduhan aset Firebase SDK dan memblokir koneksi API produksi. Tidak ada akun yang dipakai dalam tes browser.
- Build APK debug terbaru berhasil. Gradle memberi peringatan kompatibilitas Kotlin untuk beberapa plugin pada versi Flutter mendatang. Instalasi dan uji transaksi di APK fisik belum dilakukan.
