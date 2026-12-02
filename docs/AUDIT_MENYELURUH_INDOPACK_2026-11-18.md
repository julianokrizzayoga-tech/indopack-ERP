# Audit menyeluruh dan staging lokal Indopack

Tanggal 18 November 2026. Baseline `8c309f9` beserta perubahan workspace saat audit. Tujuan aplikasi adalah mengelola operasional pabrik cup sablon dari pembukaan 5 November 2026, dengan data transaksi yang bisa ditelusuri sampai stok, kas, piutang, hutang dan jurnal. Keputusan terbaru memberi Owner dan Admin biasa hak mengizinkan customer tanpa DP. Batas pembayaran tetap tiga kali per invoice.

## Keputusan

Indopack sudah merupakan ERP khusus pabrik. Pekerjaan terpenting sebelum menambah fitur adalah memastikan satu transaksi menghasilkan dokumen, jumlah stok, saldo dan jurnal yang sama di APK, Web Admin dan backend. Staging lokal menjalankan UI Flutter dengan data sintetis serta menyiapkan pemeriksaan aturan Firestore terpisah. Otorisasi dan sinkronisasi VPS aktual memerlukan kode server dan lingkungan daring yang terisolasi.

## Cakupan per alur

Inventaris mencakup 65 file Dart di `lib/core`, 37 file layar dan permukaan Flutter, HTML, Android, iOS serta Firebase. Jumlah file menunjukkan cakupan inventaris. Kesimpulan tiap area ditopang oleh tes yang disebutkan dan peninjauan jalur kritis.

| Area | Yang diperiksa | Temuan atau pekerjaan tersisa |
|---|---|---|
| Customer, supplier, CRM dan etalase | Termin, duplikasi kontak pada impor, nama supplier, penawaran, harga kontrak dan prospek | Persetujuan tanpa DP hanya Owner pada implementasi sekarang. Form kontak menyimpan lewat jalur berbeda dari fungsi yang melepas produksi tertahan. Server toko publik berada di luar workspace. |
| Invoice, approval dan kredit | Harga, MOQ, margin, diskon masuk modal, DP, piutang dan batal | Buat hak tanpa DP tersendiri untuk Owner dan Admin. Pertahankan alasan approval margin/MOQ dan audit siapa menyetujui. |
| Produksi, resep, stok dan surat jalan | Jadwal, reject, FIFO, opname, stok dipesan, pembukaan dan pengiriman | Uji no-DP, penyelesaian produksi, kirim dan reservasi di perangkat berbeda. Pelacakan satu batch dari pembelian sampai retur jadi indikator kesiapan. |
| Restock, PO dan hutang | Penerimaan, hutang menunggu faktur, selisih harga, ongkir, retur | Jalur VPS mengirim komponen penerimaan secara terpisah. Perlu bukti transaksi server utuh saat jaringan gagal. |
| Pembayaran, kas, mutasi bank, payroll | Tiga slot, bayar lunas pertama, refund, COD, rekening, kecocokan mutasi dan data gaji | COD terbukti bisa menjadi pembayaran keempat setelah refund. Satu fungsi pembayaran harus berlaku untuk semua jalur. Buktikan peran dan privasi payroll di backend. |
| Jurnal, laporan dan tutup buku | Posting, rekonsiliasi neraca, opname, HPP, piutang akhir periode dan saldo pembukaan | Trigger Firebase berpotensi membukukan penjualan lama dari invoice pembukaan. Perlu satu sumber aturan posting. Cakupan kunci periode pada rules diperiksa dengan emulator. |
| Excel, PDF, backup dan reset | Dua workbook, angka campur, hasil ekspor, backup/restore lokal, PDF operasional | Piutang Rp21.700.000 sesuai jumlah baris. TOTAL Rp20.280.000 berasal dari rentang rumus terpotong. Tampilkan selisih di kartu cek. Transaksi pembatalan impor dan latihan restore lintas server perlu diuji. |
| Sinkronisasi, penyimpanan dan notifikasi | Hive, Firestore, VPS, antrean, pengiriman bukti dan pengingat | VPS diaktifkan pada workspace. Item invoice, pembayaran, pembatalan dan pengiriman ulang tidak punya bukti paritas. Tandai transaksi menunggu konfirmasi server dan catat kegagalan secara persisten. |
| Flutter Web Admin | Build standar, login, staging UI sintetis per peran | Login build standar tampil. Staging UI mensimulasikan peran untuk meninjau menu dan halaman aktual Flutter. Otorisasi API dan transaksi web ke backend tetap diuji terpisah. |
| Prototipe HTML | Delapan kartu portal di Chrome pada 1440 dan 1024 | Navigasi lulus pada audit sebelumnya. Prototipe memakai aset CDN dan interaksi demo. Cakupan desain terpisah dari Web Admin operasional. |
| Android dan iOS | Konfigurasi platform, build debug Android pada audit sebelumnya | Instalasi fisik, file picker, pencetakan dan notifikasi masih perlu perangkat. Build iOS memerlukan lingkungan macOS. |
| Firebase dan Cloudflare | Rules, Functions, edge publik, Turnstile, dependensi | Temuan terdokumentasi pada bagian keamanan. Sumber server VPS dan panel Cloudflare belum tersedia. |

## Temuan yang perlu ditangani

1. **P0 · Pembayaran dan sinkronisasi.** Hasil diagnostik terdahulu menghasilkan empat pembayaran positif melalui COD setelah tiga pembayaran dan satu refund. `commitPaymentBatch` pada mode VPS mengirim kas dan invoice secara terpisah. Metode tersebut tidak mengirim record pembayaran. Satukan jalur bayar manual dan COD, gunakan idempotensi di server, dan tentukan penyelesaian resmi untuk refund ketika slot habis.
2. **P0 · Paritas jurnal pembukaan.** Tes sintetis pada audit sebelumnya membuktikan fungsi Firebase membukukan penjualan Rp100.000 untuk invoice pembukaan dengan sisa Rp60.000. Flutter membukukan sisa piutang terhadap ekuitas pembukaan. Satukan kebijakan posting dan cocokkan angka per invoice, rekening, supplier dan SKU.
3. **P1 · Izin tanpa DP dan hak baca Operator.** User mengizinkan Owner dan Admin. UI dan rules saat ini tetap membatasi pemberian izin kepada Owner. Flutter menyembunyikan harga dan uang dari Operator. Rules menggunakan pemeriksaan staf umum untuk baca invoice. Uji hak baca sesuai mandat setiap peran dan gunakan server sebagai sumber keputusan.
4. **P1 · Tutup buku.** Kunci periode dibaca untuk perubahan dan penghapusan kas, sedangkan aturan pembuatan kas hanya memeriksa staf. Uji perilaku penambahan transaksi pada periode tertutup dan samakan validasi penulisan lintas saluran.
5. **P1 · Proteksi login dan upload.** Token Turnstile hanya diperiksa UI sebelum Firebase Auth. Panggilan validator server tidak ditemukan di repo. Upload mencatat App Check yang hilang dalam masa transisi. Audit dependensi sebelumnya menemukan 9 moderate dan 1 low. HEAD halaman utama sebelumnya mengonfirmasi proxy Cloudflare dan tidak memperlihatkan HSTS/CSP pada respons itu. Verifikasi Siteverify, App Check, WAF, TLS Full (strict), dan aturan cache privat di lingkungan online terpisah. [Cloudflare Siteverify](https://developers.cloudflare.com/turnstile/get-started/server-side-validation/) · [Cloudflare WAF](https://developers.cloudflare.com/waf/rate-limiting-rules/).
6. **P2 · Struktur kode.** Repository pusat masih menjadi titik konsentrasi. Akses literal `gk.db.store` tersisa di Dashboard, Lainnya dan Restock. Prioritaskan perubahan per domain. Pindahkan satu aturan pembayaran ke satu modul dan satu batas transaksi server. Pertahankan tes perilaku selama refactor.

## Rekomendasi dari sistem lain

| Rujukan | Pola yang relevan untuk Indopack | Waktu penerapan |
|---|---|---|
| Odoo Purchase | Cocokkan PO, jumlah diterima dan faktur sebelum pembayaran supplier. Indopack sudah memiliki tiga dokumen ini. Tambahkan pemeriksaan selisih yang terlihat dari faktur. [Odoo Bill Control](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/purchase/manage_deals/control_bills.html) | Setelah alur sinkronisasi pembelian terbukti utuh |
| Odoo Accounting dan Manufacturing | Pisahkan izin produksi dari termin. Tambah tanggal jatuh tempo per angsuran jika kontrak membutuhkannya. Gunakan work center untuk kapasitas mesin dan histori reject. [Termin Odoo](https://www.odoo.com/documentation/18.0/applications/finance/accounting/customer_invoices/payment_terms.html) · [Manufaktur Odoo](https://www.odoo.com/documentation/18.0/applications/inventory_and_mrp/manufacturing.html) | Saat termin dan kapasitas per mesin dipakai secara rutin |
| ERPNext | Gunakan dokumen rekonsiliasi untuk stok pembukaan dan hitung fisik. Hubungkan penyesuaian ke buku stok dan akuntansi agar selisih bisa ditelusuri. [ERPNext Stock Reconciliation](https://docs.frappe.io/erpnext/stock-reconciliation) | Sebelum tutup buku produksi pertama |

Urutan kerja yang disarankan adalah menyelesaikan approval dan pembayaran, menetapkan sumber data online, menyamakan jurnal pembukaan, menegakkan izin backend, lalu menjalankan rekonsiliasi dan latihan restore. Perluasan dashboard mengikuti hasil pengujian alur yang dipakai owner sehari-hari.

## Menjalankan staging lokal

1. `flutter build web --target=tool/staging_indopack.dart --dart-define=INDOPACK_STAGING_LOKAL=true --output=build/staging-web`
2. `python -m http.server 8876 --bind 127.0.0.1 --directory build/staging-web` menyajikan staging lokal. Pilih `http://127.0.0.1:8876/?peran=owner`, `?peran=admin` atau `?peran=operator`. Jalankan `node tool/staging_browser.cjs` untuk tes Chrome dengan koneksi eksternal diblokir. Gunakan origin atau profil browser tersendiri untuk penyimpanan lokal. Target aplikasi utama tetap `lib/main.dart`.
3. `npm install --prefix build/staging-sdk --no-audit --no-fund @firebase/rules-unit-testing firebase`. Jalankan JDK 21 dan Firestore Emulator dengan `--host 127.0.0.1 --port 8787 --project_id demo-indopack-audit --single_project_mode true --rules firebase/firestore.rules`. Jalankan `node --test tool/staging_firestore.test.cjs` dari root repo. Tes ini menyatakan kebijakan yang diharapkan dan akan merah saat rules berbeda.

Audit operasional dan audit Cloudflare terdahulu menjadi bukti pendukung. Temuan yang telah direproduksi, hasil staging lokal, dan batas verifikasi dikonsolidasikan di dokumen ini.

## Hasil pengujian staging

- **Flutter** analyzer bersih. Suite lengkap pada lebar 360 lulus 748. Build staging Flutter Web berhasil dan server loopback mengembalikan HTTP 200.
- **Chrome Web Admin** lulus tiga sesi fixture. Owner 1440 dan Admin 1024 membuka Invoices dan Laporan. Operator 360 tidak mendapatkan menu Invoices dan tab Jadwal dapat diklik. Pengujian memakai halaman operasional aplikasi, dengan autentikasi nyata dan koneksi cloud di luar simulasi. Label sinkronisasi bawaan UI pada fixture tidak mengukur koneksi backend.
- **Firestore Emulator** menjalankan rules repo memakai enam skenario dan data sintetis. Lulus: publik tidak membaca customer, Owner dapat memberi izin tanpa DP, Operator ditolak saat memberi izin tanpa DP dan membaca gaji. Gagal: Admin ditolak saat memberi izin tanpa DP, Operator dapat membaca nilai invoice, dan staf dapat membuat transaksi kas baru bertanggal pada periode yang sudah ditutup. Ketiga kegagalan mencerminkan perbedaan kebijakan yang diharapkan dengan rules saat ini.
- **Siklus tanpa DP lokal** lulus pada dua skenario repository. Skenario pertama membuka invoice, menyelesaikan tugas sablon, membuat pengiriman, membayar tiga kali dan memeriksa piutang di jurnal nol. Skenario kedua lunas pada pembayaran pertama. Keduanya tidak mencatat pembayaran saat invoice dibuka.
- **Firebase Functions** lulus 23, dengan 3 skenario placeholder bawaan dilewati. Hasil emulator baru dicatat terpisah karena memakai skenario dan assertion yang benar-benar dijalankan.
- **Di luar inventaris yang dapat diperiksa** terdapat server VPS/PostgreSQL, server toko publik dan konfigurasi Cloudflare tertutup. Data transaksi produksi tidak dipakai. Pengujian dua perangkat yang berbagi server, user login nyata, webhooks live, pemulihan backup cloud, file picker dan notifikasi perangkat fisik masih terbuka.
