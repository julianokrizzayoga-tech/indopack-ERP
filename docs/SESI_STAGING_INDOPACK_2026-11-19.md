# Pembagian sesi staging Indopack · 19 November 2026

Tujuannya membuktikan alur invoice tanpa DP sampai jurnal pada APK dan Web Admin yang berbagi backend. Setiap sesi menyimpan bukti tes dan statusnya. Data uji sintetis memakai lingkungan terpisah dari produksi.

| Sesi | Pekerjaan | Bukti lulus sebelum lanjut |
|---|---|---|
| 1 · PostgreSQL dan dua worker | Jalankan PostgreSQL lokal dan dua proses Node yang menuju database yang sama. Uji berebut slot terakhir, ulang request ke worker lain, baca saldo dan jejak kas/jurnal, serta hak Operator dengan peran sintetis. | PostgreSQL menunjukkan kedua koneksi menunggu kunci. Satu request berhasil dan satu ditolak. Keduanya membaca hasil sama dan hitungan pembayaran, kas, jurnal tetap konsisten. |
| 2 · Staging autentikasi dan peran | Siapkan Firebase Auth staging atau emulator, akun uji Owner/Admin/Operator, PostgreSQL terpisah, konfigurasi endpoint aplikasi dan kunci Turnstile staging. Gunakan token sungguhan dari lingkungan uji. | APK dan web login ke target yang sama. Admin boleh memberi izin customer tanpa DP, Operator ditolak oleh API ke data keuangan. Bukti terpisah untuk identitas, role dan Turnstile. |
| 3 · Kontrak invoice dan histori lama | Petakan ID invoice, item, total, saldo, slot, kredit dan refund Flutter ke model server. Tambahkan rekonsiliasi yang bisa dijalankan ulang dan daftar invoice bermasalah. | Invoice dengan histori lengkap cocok, transaksi lama tidak digandakan, dan invoice yang selisih dipisahkan untuk keputusan owner. |
| 4 · Wire APK dan Web Admin | Alihkan pembayaran manual dan COD ke API atomik pada staging. Simpan ID permintaan di antrean lokal sebelum dikirim, lalu pakai ID yang sama pada retry. | Uji koneksi putus, respons hilang sesudah commit, restart aplikasi, retry dua perangkat dan pengiriman ulang tanpa duplikasi. |
| 5 · Mutasi bank, refund, dan periode | Pakai aturan slot dan satu transaksi untuk kas, saldo serta jurnal pada semua jalur. Putuskan cara menyelesaikan sisa setelah refund ketika tiga slot sudah terpakai. Uji penguncian periode yang terjadi bersamaan dengan pembayaran. | Semua jalur menghormati batas, penolakan meninggalkan saldo utuh, dan rekonsiliasi bank/jurnal cocok. |
| 6 · Uji penerimaan, keamanan dan pemulihan | Jalankan invoice tanpa DP → produksi → surat jalan → pelunasan → jurnal dari APK dan web. Uji dua perangkat, backup/restore, aturan Cloudflare dan audit trail. | Kas, stok, piutang dan jurnal cocok dari kedua perangkat. Pemulihan terbukti di database terpisah. Semua status kegagalan tertangani dan dilaporkan. |
| 7 · Cutover dan pemantauan | Siapkan backup, urutan migrasi, mekanisme rollback, persetujuan owner dan pemantauan awal. | Bukti sesi 1–6 lengkap, rollback sudah dilatih, serta owner menyetujui jadwal sebelum menyentuh produksi. |

Sesi 3 bisa dipersiapkan sambil menyiapkan akun uji sesi 2. Sesi 4 memakai hasil sesi 2 dan 3. Sesi 6 memberi keputusan kesiapan rilis setelah semua jalur transaksi sudah masuk satu model.

## Hasil sesi 1

- PostgreSQL native 18.6 dan dua proses Node dengan PID berbeda memakai database sintetis yang sama. Query `pg_stat_activity` menunjukkan dua koneksi menunggu kunci invoice sebelum dilepas.
- Owner dan Admin sintetis dapat menggunakan route staging, Operator mendapat HTTP 403. Percobaan pembayaran terakhir dari dua worker memberi HTTP 200 dan 409. Ulang request yang berhasil ke worker lain mengembalikan respons yang sama. Kedua worker membaca sisa Rp0, dengan tepat tiga record pembayaran, tiga kas masuk, dan tiga jurnal. Mirror relasional juga menunjukkan sisa Rp0.
- Constraint uji sengaja membuat penulisan jurnal gagal. API mengembalikan HTTP 500, worker lain membaca sisa tagihan awal dan nol record pembayaran, kas maupun jurnal untuk invoice itu.
- Snapshot route staging membaca PostgreSQL langsung. Endpoint lama dan cache Redis belum termasuk bukti konsistensi ini. Identitas uji dibuat di harness loopback untuk menguji `requireRole`; verifikasi token Firebase asli akan dikerjakan pada sesi 2.

Untuk mengulang, pasang binary lokal dengan `npm install --prefix build/vps-native --ignore-scripts --no-audit --no-fund @embedded-postgres/windows-x64@18.6.0-beta.19`. Paket runtime server tetap memakai folder `build/vps-smoke/node_modules` sebagaimana [catatan staging sebelumnya](STAGING_PEMBAYARAN_VPS_2026-11-18.md). Jalankan `node --test tool/vps_dua_worker.test.cjs` dari root. Harness mengikat seluruh server ke loopback dan membuat database sintetis baru di folder build setiap kali dijalankan.

## Sesi 2 · Autentikasi backend lokal

- Firebase Auth Emulator berjalan di `127.0.0.1:19099` dengan project `demo-indopack-staging`. Harness membuat Owner, Admin, Operator, dan sebuah akun tanpa role terdaftar. Token berasal dari emulator.
- Pengujian awal menemukan worker yang belum memuat daftar pengguna dapat mengangkat akun menjadi Owner. VPS sekarang menanyakan role langsung ke PostgreSQL dan memerlukan konfigurasi `OWNER_EMAILS`, claim terkelola, atau record Owner untuk menetapkan Owner.
- Admin dapat memberi izin tanpa DP. Route customer mencatat email dari token sebagai pelaku. Jalur customer lama masih menyimpan perubahan dan log secara terpisah.
- Dua proses menjalankan entry point VPS yang sama dengan aplikasi. `/api/me` mengenali ketiga peran, route keuangan menolak Operator dan akun tanpa role terdaftar, serta percobaan bersamaan dan rollback jurnal tetap lolos dengan token emulator.
- Enam uji aturan Firestore lulus di emulator terpisah. Kasus mencakup Owner dan Admin yang menetapkan izin tanpa DP, Operator yang ditolak untuk izin dan data keuangan, akses publik yang ditolak, serta periode terkunci.
- Permintaan Siteverify dengan kunci uji publik berhasil mencakup sukses, penolakan, dan respons token duplikat. Widget klien dan kebijakan zona produksi masih perlu diuji. [Dokumentasi kunci uji Cloudflare](https://developers.cloudflare.com/turnstile/troubleshooting/testing/)
- Staging APK dan Web Admin masih memakai harness UI lokal yang terpisah. Login kedua klien ke satu backend dan alur ujung ke ujung masih diperlukan.

Ulangi dari root dengan `firebase.cmd emulators:exec --config tool/staging_auth.firebase.json --project demo-indopack-staging --only auth "node --test tool/vps_dua_worker.test.cjs"`. Gunakan data sintetis. Firebase Admin menolak mode emulator jika host, project demo, alamat database, atau pengaturan wajib autentikasi tidak sesuai.

## Sesi 3 · Pemeriksaan histori

Jalankan `node tool/rekonsiliasi_invoice_staging.mjs snapshot.json` untuk memeriksa snapshot yang berisi array `invoices` dan `payments`. Pemeriksaan menghasilkan daftar invoice berselisih, invoice yang memakai lebih dari tiga slot, nomor invoice yang bertabrakan, pembayaran ganda, dan pembayaran tanpa invoice. Perintah membaca file dan dapat diulang.

Untuk snapshot sintetis yang lolos, jalankan `node vps_server/impor_histori_staging.mjs snapshot.json` dari workspace dengan dependensi VPS terpasang. Perintah memerlukan `NODE_ENV=test` dan `DATABASE_URL` PostgreSQL di `127.0.0.1` dengan nama database `indopack_histori_staging`. Siapkan database tersebut, lalu impor sebelum menjalankan worker agar cache awal memuat hasil impor.

Snapshot juga dapat memuat array `invoice_items` dari Flutter. Impor mempertahankan ID invoice, item, dan pembayaran. Baris item dihubungkan melalui `invoiceId` dan mendapat alias untuk pembaca VPS. Penulisan invoice, item dan histori serta mirror invoice berada di satu transaksi. Mengimpor ulang snapshot yang sama tidak menambah record. Histori yang berbeda atau dua sumber item untuk invoice yang sama ditolak. Impor menyalin histori pembayaran tanpa mencatat ulang kas, jurnal atau stok. Snapshot operasional tetap memerlukan rekonsiliasi dan sumber bukti sebelum migrasi.

Uji dua worker memasukkan dua invoice dan satu pembayaran dari snapshot sintetis. Impor kedua menambah nol record. Snapshot dengan nama barang yang berbeda ditolak. Simulasi kegagalan saat menulis mirror invoice kedua berhasil diikuti impor lengkap pada database yang sama, membuktikan rollback penulisan sebelumnya. Invoice lama dapat dilunasi dari worker lain pada slot kedua. Setelah perubahan ini, delapan tes Node dan uji integrasi dengan Firebase Auth Emulator lulus.

| Field | Flutter | VPS lama |
|---|---|---|
| Identitas | `invoices.id`, `nomorInvoice` | POST lama menciptakan ID baru meski nomor invoice sudah dikirim |
| Total dan sisa | `totalAkhir`, `remainingAmount` | `total`, `sisaTagihan` |
| Baris invoice | `invoice_items` mengacu ke `invoiceId`, memakai `kodeBarang`, `namaBarang`, `hargaSatuan` | Item tertanam di header dengan `kode`, `keterangan`, `price` |
| Histori pembayaran | `payments.id`, `invoiceId`, `jumlah`, `metode` | Push batch lama mengirim kas dan header ke endpoint terpisah. Payment yang hilang perlu sumber histori |

Migrasi perlu mengaitkan dokumen dengan ID yang dipertahankan dan mengarantina benturan nomor. Kredit retur terbuka yang tersimpan sebagai hutang di Flutter memerlukan rekonsiliasi tersendiri karena perhitungan sisa setempat juga menguranginya. Nilai kredit tidak boleh diperkirakan dari selisih header.

## Sesi 4 · Antrean pembayaran klien

Modul Flutter `AntreanPembayaranStaging` menyimpan permintaan di Hive sebelum mengirimkannya. Antrean dibatasi per akun, tujuan API, dan invoice. Pembukaan ulang penyimpanan melanjutkan nominal, tanggal, rekening, dan `requestId` yang sama. Respons sukses disimpan sampai pemanggil menerapkan hasil dan mengakuinya. Uji pembayaran hidup memakai token Admin dari Auth Emulator. Tes sengaja membuang respons sukses worker pertama, membuka ulang Hive, lalu mengirim ulang ke worker kedua. PostgreSQL menunjukkan dua pembayaran termasuk satu histori impor, serta tepat satu kas masuk dan satu jurnal dari pembayaran baru.

Untuk mengulang, set `INDOPACK_FLUTTER_STAGING=1` sebelum menjalankan perintah Auth Emulator pada sesi 2. Harness menyuntikkan token uji sementara ke proses Flutter. Pembayaran manual dan COD melalui entry point repository Flutter memakai antrean atomik saat target staging diaktifkan. Jalur kas lama dilewati pada cabang tersebut. Hasil server diterapkan ke Hive menggunakan ID pembayaran dan kas dari PostgreSQL. COD sebagian ditolak, konfirmasi COD berulang tidak menambah kas atau jurnal, dan bukti foto disimpan lokal pada target staging.

Setelah penambahan antrean, `flutter analyze --no-pub` bersih dan suite Flutter lulus 751 tes. Skenario live dilewati pada suite biasa dan lulus saat dijalankan melalui harness dengan Auth Emulator.

Verifikasi IndexedDB di Chrome masih terbuka. Flutter Test Browser Host berhasil dibuka, tetapi runner tertahan saat mengambil aset CanvasKit dan tidak mengembalikan hasil, termasuk setelah percobaan menunjuk aset SDK lokal.

Build Web Admin staging di `build/staging-auth/web-pembayaran` lulus smoke test Chrome. Browser masuk lewat Firebase Auth Emulator, mendapat role Admin dari `/api/me`, membaca snapshot invoice dan membuka daftar invoice. Smoke test menggunakan build aplikasi dan aset CanvasKit lokal. Cakupan ini belum mencakup pembayaran dari klik browser atau restart IndexedDB.

APK debug staging lulus smoke test pada emulator Android read-only. Setelah autentikasi dan pembacaan fixture dari VPS lokal, dashboard merender tiga invoice demo. Percobaan pertama dihentikan oleh timeout `am start -W`; percobaan ulang menunggu layar ter-render dan lulus. Uji repository dengan backend sungguhan memverifikasi aksi manual dan COD. Pada staging, pembayaran di atas sisa tagihan masih ditolak dan belum mengikuti alur kredit lebih bayar.

Untuk membuat build lokal, targetkan `tool/staging_indopack.dart` dengan `INDOPACK_STAGING_LOKAL=true`, `INDOPACK_STAGING_PAYMENT_PORT=3001`, `INDOPACK_STAGING_DEMO_EMAIL=admin@staging.invalid`, dan `INDOPACK_STAGING_DEMO_PASSWORD=local-demo-only` melalui `--dart-define`. Nilai itu khusus akun sintetis karena tercantum dalam artefak build. Untuk smoke test, aktifkan `INDOPACK_WEB_STAGING=1` atau `INDOPACK_ANDROID_STAGING=1` dalam shell sebelum menjalankan perintah Auth Emulator pada sesi 2. Android debug mengakses host melalui `10.0.2.2`. Tanda terima surat jalan tetap tersimpan lokal. Pengujian lintas dua perangkat secara bersamaan masih diperlukan sebelum cutover.

## Sesi 5 · Kunci periode staging

Pembayaran atomik mengambil advisory lock bersama, sedangkan perubahan kunci periode di VPS staging mengambil lock eksklusif dengan namespace yang sama. Kedua lock dilepas setelah transaksi berakhir. Uji memakai dua worker PostgreSQL dan meminta penutupan periode lebih dulu, lalu pembayaran dari worker lain. PostgreSQL memperlihatkan keduanya menunggu sebelum dilepas. Setelah penutupan tercatat, pembayaran ditolak dengan HTTP 409 dan saldo, kas, histori, serta jurnal tetap sama. Operator dan Admin tidak berwenang menutup periode.

### Refund dan referensi mutasi bank

- Refund melalui antrean Flutter staging menyimpan pembayaran negatif, satu kas keluar, jurnal debit Piutang Usaha dan kredit rekening kas, serta saldo tagihan baru dalam transaksi yang sama. Refund hanya dapat mengembalikan pembayaran kas atau transfer yang masih tercatat. Refund tidak membuka slot keempat. Aturan pelunasan sisa setelah ketiga slot digunakan masih perlu diputuskan sebelum rilis.
- Endpoint atomik staging menerima `mutasiBankId` untuk mutasi masuk dengan referensi tetap. Klaim referensi, pembayaran, kas, dan jurnal memakai satu transaksi. Nomor yang sama dapat dipakai pada rekening berbeda. Transfer yang sama pada rekening yang sama tidak dapat dipakai pada invoice lain. Endpoint impor mutasi lama ditutup pada mode atomik staging.
- Parser Flutter mengenali kolom seperti `Nomor Referensi` atau `Reference Number`. ID rekening dari pilihan pengguna dan referensi bank menghasilkan identitas yang konsisten antarperangkat. ID lama BCA utama tetap dikenali. Untuk rekening tambahan, staging memakai nama rekening yang dipilih pada kas dan jurnal. Pemetaan rekening tambahan ke bagan akun produksi belum diterapkan.
- Daftar rekening staging perlu memakai ID yang sama di semua perangkat dan nama yang berbeda untuk setiap rekening. Pengujian mencakup satu referensi pada BCA dan CIMB, impor ulang setelah nama CIMB berubah, serta pemisahan saldo CIMB pada ringkasan VPS.
- File tanpa referensi tetap dapat dibaca. Baris tanpa referensi, mutasi keluar, transfer antarrekening, dan pencocokan hutang belum dapat diposting melalui alur ini.
- Uji dengan data sintetis menjalankan refund COD dan rekonsiliasi CSV BCA melalui repository Flutter. Impor ulang menambah nol record, dua database Flutter menghasilkan ID mutasi yang sama, dan pencocokan terlihat di kas. Pada uji dua worker, satu referensi yang dipakai bersamaan untuk dua invoice menghasilkan satu HTTP 200 dan satu HTTP 409, dengan satu klaim, satu pembayaran, dan satu kas masuk.

## Sesi 6 · Pemulihan data sintetis

Harness membuat snapshot semua baris `erp_records` setelah pengujian pembayaran, menulisnya menjadi JSON, lalu memulihkan snapshot ke database `uji_pulih`. Perbandingan baris, ID, dan seluruh isi JSON lulus, termasuk jurnal. Latihan ini mencakup pemulihan record JSONB. Cadangan fisik, mirror relasional dan pemulihan konfigurasi produksi masih perlu diuji.

## Status gerbang rilis

- `flutter analyze --no-pub` bersih dan `flutter test --no-pub --reporter expanded` lulus 750 tes. Enam tes pembayaran Node dan dua tes rekonsiliasi lulus, ditambah pengujian integrasi dua proses VPS.
- Build Web dan APK debug berhasil. Build Web melaporkan peringatan font CupertinoIcons. Build APK melaporkan peringatan migrasi Kotlin Gradle Plugin. Hasil build belum membuktikan alur operasional pada perangkat.
- Migrasi histori, antrean pembayaran lintas perangkat, serta jalur COD dan mutasi bank masih perlu diverifikasi bersama. Uji penguncian periode saat ini mencakup pembayaran atomik VPS staging. Pembatasan tiga slot tetap berlaku setelah refund. Jika sisa muncul setelah tiga slot, perlakuan pelunasannya masih perlu ditetapkan.
- Sebelum cutover, jalankan satu siklus penuh dari APK dan Web Admin, cocokkan jurnal dengan kas dan stok, simpan bukti backup dan restore penuh, lalu tetapkan jadwal dengan Owner. Lingkungan produksi belum disentuh.
