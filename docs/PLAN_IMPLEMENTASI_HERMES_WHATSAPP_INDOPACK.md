# Rencana implementasi WhatsApp dan Hermes Indopack

Tujuannya mengurangi waktu standby dua staf gudang. Dari chat pribadi WhatsApp, staf bisa mengecek stok dan pekerjaan hari ini, menyiapkan dokumen dan bukti bayar, serta menyetujui pickup. VPS Indopack menyimpan jadwal, persetujuan, dan hasil. APK dan web membaca data operasional yang sama.

## Kondisi awal

- APK punya Surat Jalan, pemesanan BiteShip, Saran Restock, estimasi repeat order pelanggan, dan alur bukti kas.
- Rute `POST /api/ongkir` tersedia di kode VPS dan telah diuji lokal. Deployment, akun BiteShip live, serta pembaruan Surat Jalan dari proses sisi server perlu diverifikasi.
- Hermes dan nomor WhatsApp Business belum terhubung. Mulai dengan akses baca. Aktifkan setiap aksi tulis setelah aturan di backend dan uji lintas klien lulus.

## 1. Hubungkan WhatsApp Business ke Hermes di staging

1. Di Meta for Developers, buat aplikasi dengan use case WhatsApp dan tautkan WhatsApp Business Account (WABA) Indopack. Mulai dari nomor uji Meta, lalu tambahkan dan verifikasi nomor HP kedua staf sebagai penerima tes. Gunakan nomor Business khusus bot untuk produksi.
2. Jalankan Hermes sebagai layanan terpisah di VPS. Jalankan `hermes gateway setup`, pilih **WhatsApp Business (Cloud API)**. Masukkan Phone Number ID dari Meta, Access Token, App Secret, dan WABA ID. Buat Verify Token dan masukkan dua nomor staf dalam allowlist. Simpan rahasia di konfigurasi layanan VPS dengan izin terbatas.
3. Jalankan gateway. Buat reverse proxy HTTPS yang hanya meneruskan path webhook ke listener Hermes di loopback. Contoh alamat staging yang perlu disiapkan adalah `https://wa-staging.indopacklestari.com/whatsapp/webhook`. Pertahankan body asli agar Hermes dapat memverifikasi tanda tangan Meta.
4. Di Meta App Dashboard → WhatsApp → Configuration, isi Callback URL dan Verify Token yang sama, verifikasi callback, lalu subscribe event `messages` untuk WABA uji. Uji DM dari dua nomor staf, nomor di luar allowlist, penerimaan foto, dan balasan dokumen. Untuk produksi, gunakan token System User yang memiliki akses aset sesuai kebutuhan, penuhi syarat Meta yang tampil di dashboard, dan siapkan rotasi token.

Hermes memakai DM per staf pada adapter Cloud API saat ini. Balasan bebas bergantung pada jendela layanan 24 jam. Untuk jadwal yang bisa melewati jendela itu, VPS mengirim template yang telah disetujui Meta langsung melalui Cloud API. Dukungan pengiriman template tidak tersedia di adapter Hermes saat dokumentasi diperiksa. Simpan hasil kirim dan status gagal. Jadwal pickup tetap berjalan bila pengiriman notifikasi gagal. [Setup WhatsApp Business di Hermes](https://hermes-agent.nousresearch.com/docs/user-guide/messaging/whatsapp-cloud) · [Webhook Meta](https://developers.facebook.com/docs/graph-api/webhooks/getting-started/)

## 2. Hubungkan Hermes ke API internal Indopack

- Buat pemetaan nomor WhatsApp terverifikasi ke ID staf Indopack. Identitas berasal dari metadata webhook yang sudah diverifikasi. VPS mengecek status staf dan peran setiap kali ada aksi.
- Beri Hermes tool terbatas melalui API internal atau MCP privat. Mulai dari baca stok, daftar Surat Jalan, Saran Restock, repeat order, dan status PO. Kredensial tool terpisah dari akun Owner. Hindari akses langsung ke database dan shell dari profil operasional WhatsApp.
- Untuk tindakan tulis, simpan draf terstruktur dengan ID, staf yang berwenang, isi, versi dokumen dan masa berlaku. Coba tombol konfirmasi interaktif bila adapter mendukung. Sediakan kode konfirmasi sekali pakai sebagai alternatif. VPS menolak draf kedaluwarsa, perubahan yang belum disetujui, dan pengulangan dari ID pesan yang sama. Catat siapa yang menyetujui dan hasil tindakan.
- Tentukan sumber data per modul sebelum membuka aksi tulis. Verifikasi invoice, PO, Surat Jalan, dan lampiran terlihat dari APK serta web melalui sinkronisasi normal. Backend harus menggunakan aturan transaksi yang sama dengan klien.

## 3. Batch pengerjaan dan penerimaan

| Batch | Yang dikerjakan | Bukti penerimaan |
|---|---|---|
| 1. WA staging | Nomor uji Meta, Hermes, webhook HTTPS, dua staf, DM dan media. Siapkan konfigurasi template proaktif. | Kedua staf mendapat balasan, nomor lain tidak bisa membaca data, tanda tangan webhook salah ditolak. |
| 2. Baca dari chat | «Stok cup 16 oz», «PO yang datang hari ini», «Kopi ABC kapan repeat?», dan «Apa yang siap dijemput?». Tampilkan angka dan dokumen rujukan. | Angka stok fisik, reservasi, stok tersedia, dan sisa PO cocok dengan APK. Estimasi repeat diberi label perkiraan. |
| 3. Booking pickup | Admin menyetujui jadwal, kurir, layanan dan batas ongkir. Simpan pekerjaan di VPS. Aktifkan pembuatan order dan sinkronisasi Surat Jalan setelah rute BiteShip live tervalidasi. | Pickup reguler dan kargo diuji. Restart worker atau respons terputus tidak menyebabkan order ganda. Resi masuk ke Surat Jalan dan dikirim ke WA internal. |
| 4. PO dari chat | Tampilkan supplier, item, isi per dus, harga, dan estimasi tiba. Buat PO setelah konfirmasi, lalu kembalikan nomor dan PDF. | PO tampil di APK dan web. Konfirmasi ulang tidak menggandakan PO. Pengiriman PDF ke supplier memerlukan aksi tersendiri. |
| 5. Invoice dari chat | Buat draf dari permintaan atau order terakhir. Periksa harga, stok, tanggal kirim, dan tanpa DP. Balas nomor dan PDF sesudah konfirmasi. | Izin tanpa DP hanya Owner/Admin. Batas tiga pembayaran tetap berlaku. Invoice dan reservasi cocok dengan APK/web. |
| 6. Bukti transaksi | Terima foto atau PDF, unduh media via Meta, simpan lewat penyimpanan bukti privat VPS. Tampilkan calon pasangan berdasarkan nominal, tanggal dan rekening. Admin konfirmasi. | Bukti untuk transaksi lama hanya dilampirkan. Pembayaran baru mengikuti validasi backend. Pesan atau file berulang disaring dan tidak menambah kas. |
| 7. Pilot dua staf | Antrean Hari Ini berisi siap dijemput, PO yang akan tiba, dan pekerjaan perlu keputusan. Uji saat keduanya sibuk, pergantian giliran, dan gateway mati. | Ukur menit standby, pickup melewati batas, kesalahan booking, dan tindakan manual selama pilot. Owner menyetujui kenaikan cakupan setelah hasil diperiksa. |

Pesan baca memakai batch 1 → 2. Batch 3–6 bergantung pada identitas dan konfirmasi dari batch 2, lalu bisa diuji independen per modul. Dahulukan batch 3 karena paling langsung mengurangi standby. Tahan rollout produksi sampai staging, izin dan sinkronisasi lolos.

## 4. Detail booking yang wajib lulus

Contoh Kopi ABC selesai Selasa dan akan dijemput Rabu. Admin memilih apakah Rabu jam 14.00 adalah **target penjemputan** atau **waktu mulai mencari kurir**. Untuk layanan yang mendukung penjemputan terjadwal, gunakan jadwal penyedia. Untuk layanan langsung, VPS meminta booking pada waktu yang disetujui.

- VPS menyimpan surat jalan, versi data packing, jadwal zona Asia/Jakarta, layanan, batas ongkir dan identitas pemberi persetujuan. Estimasi ulang dan cek barang siap sebelum booking. Bila detail atau harga melewati persetujuan, minta keputusan baru.
- Pakai kunci booking dan referensi stabil per upaya yang sah. Bila hasil permintaan tidak diketahui, rekonsiliasi dulu dengan BiteShip. Setelah pembatalan terverifikasi, booking pengganti memerlukan konfirmasi dan referensi upaya baru.
- Catat order ID dan resi di Surat Jalan melalui server. Tangani resi yang baru terbit atau berubah lewat webhook BiteShip, dan sinkronkan status pickup/delivery. Angka stok cup sablon mengikuti produksi selesai. Terbitnya resi tidak memicu mutasi stok.
- Ongkir berasal dari saldo BiteShip. Bila saldo kurang atau tarif melampaui batas, beri pesan tindakan ke admin. Catat biaya yang dilaporkan penyedia dan selisih biaya secara terpisah. Top-up tetap ditangani dari akun BiteShip.
- Gunakan template proaktif yang sudah disetujui untuk status atau pengecualian jika jendela WA tutup. Kirim ke dua nomor internal sesuai aturan shift. Pengiriman ke pelanggan menunggu persetujuan dan pengaturan penerima.
- Uji juga kurir tidak ditemukan, jadwal lewat, worker terhenti dan pulih, webhook duplikat atau datang tak urut, tarif berubah, saldo kurang, resi menyusul, serta pembatalan sebelum dijemput. [BiteShip Orders](https://biteship.com/en/docs/api/orders/create) · [BiteShip Webhooks](https://biteship.com/en/docs/api/webhook/overview)

## 5. Urutan sesi build, deploy, dan rollout

Hermes dan WhatsApp bisa disiapkan serta diuji di staging sebelum APK pengguna dibangun ulang atau web produksi diperbarui. Untuk mengaktifkan endpoint ongkir baru di APK pengguna, deploy dan verifikasi backend terlebih dahulu, lalu distribusikan APK baru. Web produksi perlu diperbarui jika web yang dipakai staf memerlukan perubahan endpoint, tampilan status, atau sinkronisasi. Pastikan target web yang aktif sebelum memilih artefak Flutter Web atau Web Admin.

| Sesi | Pekerjaan | Syarat lulus sebelum lanjut |
|---|---|---|
| 0. Bekukan kandidat | Inventaris perubahan workspace, pilih patch yang masuk kandidat, identifikasi paket Android, entry point web, target hosting, VPS dan sumber data per modul. Catat versi dan rollback. | Daftar perubahan disepakati. Target APK, web dan backend tercatat. Perintah build dibuktikan pada checkout yang sama. |
| 1. VPS staging | Deploy kandidat backend ke layanan terpisah dengan database dan akun uji. Aktifkan rute ongkir, API internal dan kredensial uji. | Health, role Owner/Admin/Operator dan kontrak BiteShip diverifikasi. Tidak ada data maupun saldo produksi yang terpakai. |
| 2. APK dan web staging | Build APK uji serta web staging. Arahkan keduanya ke target staging yang sama dan verifikasi konfigurasi ongkir. | APK terpasang di perangkat atau emulator. Web berjalan di browser. Login, stok, Surat Jalan dan sinkronisasi diuji. |
| 3. Hermes, 9Router, WA | Jalankan Hermes di VPS, atur 9Router sebagai endpoint model, hubungkan nomor uji Meta dan petakan dua staf. | Dua staf bisa chat dan memanggil tool baca. Nomor tak terdaftar ditolak. Uji batas kuota model dan input foto sesuai dukungan rute model. |
| 4. Pickup dan resi | Terapkan antrean jadwal sisi server, persetujuan admin, booking, rekonsiliasi, dan notifikasi. | Kopi ABC selesai Selasa dan dijadwalkan Rabu pada data uji. Satu order per persetujuan, resi sinkron ke APK/web dan WA. Uji kedaluwarsa jendela WA, restart worker dan respons hilang. |
| 5. PO, invoice, bukti | Rilis per modul. Mulai dengan draf, lalu konfirmasi, PDF dan penyimpanan bukti privat. | Aturan tanpa DP dan tiga pembayaran terbukti. Bukti ulang, konfirmasi ulang dan dua klien tidak menggandakan data atau kas. |
| 6. Kandidat rilis | Jalankan analisis, suite Flutter dan backend, build APK release, build target web, E2E staging, dan latihan rollback. | Laporan memuat versi, artefak, exit code, tes gagal atau dilewati, dan hasil pemulihan. Owner menyetujui cutover. |
| 7. Cutover dan pilot | Backup dan deploy VPS dahulu. Smoke test backend lama dan baru. Deploy web jika termasuk rilis, distribusikan APK, lalu aktifkan WA baca-saja. Aktifkan pickup dan modul tulis bertahap sesudah pilot. | Operasi yang sudah ada lolos smoke test. Dua staf bisa bekerja di kandidat produksi. Kalau ada regresi, nonaktifkan aksi chat dan pulihkan artefak yang diketahui sehat sesuai rencana rollback. |

### Akses dan keputusan

- **Untuk mulai staging:** target SSH atau mekanisme deploy VPS, cara autentikasi yang sudah disetujui, izin operasional untuk service dan reverse proxy staging, serta akses Meta Business. Owner menyelesaikan login, OTP dan verifikasi yang hanya tersedia bagi pemilik akun. Gunakan nomor uji Meta dan dua akun staf staging.
- **Untuk 9Router:** URL yang bisa dijangkau dari VPS dan ID model yang disetujui. Simpan token di konfigurasi layanan. Uji tool calling, batas kuota dan biaya provider. Uji dukungan gambar hanya jika rute itu akan dipakai untuk membaca struk.
- **Untuk transaksi:** akun uji BiteShip, data sintetis untuk invoice, PO, stok, dan Surat Jalan, serta akses akun staging sesuai peran. Pilih lokasi penyimpanan bukti privat dan mekanisme sinkronisasi yang dipakai versi produksi.
- **Untuk rilis:** konfirmasi target hosting web, akses signing Android yang sebelumnya digunakan agar APK bisa memperbarui instalasi lama, metode distribusi internal, nomor WA Business produksi, serta persetujuan waktu cutover. Rahasia, signing key dan OTP tetap di sistem yang sesuai. Deploy Firebase Hosting memerlukan konfirmasi Owner sesuai handoff. [Aturan deploy repo](HANDOFF.md)

## Prasyarat untuk mulai

Sediakan akses pengelolaan Meta Business/WABA, nomor uji dan dua nomor staf, akses deployment dan reverse proxy VPS, serta konfigurasi kredensial uji BiteShip dan akun staging dengan peran nyata. Gunakan pengelola rahasia atau input langsung di VPS. Nomor produksi, template, dan aktivasi pemesanan asli diputuskan saat pilot siap. Dokumen ini adalah rencana kerja. Setup Meta, deploy, dan tes live belum dijalankan dari pekerjaan penyusunan ini.
