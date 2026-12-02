# Batch implementasi APK dari Stitch remote

> **Status arsip — implementasi Stitch dibatalkan oleh owner pada 28 November 2026.** File UI yang dilacak sudah dipulihkan ke baseline Git `8c309f9`; catatan di bawah adalah riwayat desain/test dari working tree sebelumnya, bukan status UI APK saat ini.

Sumbernya proyek IndoPack Lestari Mobile Login dengan ID 6221550835953880945. Pemeriksaan ulang 28 November 2026 menemukan 92 entri DESIGN (85 MOBILE, 7 DESKTOP), 18 IMAGE, dan 2 DOCUMENT. Gambar referensi dan dokumen tidak dihitung sebagai desain. Desain duplikat/varian dihitung sebagai entry, bukan rute aplikasi tambahan.

Satu desain dapat berupa rute, dialog, atau keadaan dari rute yang sama. Cocokkan desain dengan rute, hak akses, sumber data, dan aksi yang tersedia sebelum mengubah tampilan. Catat ketidakcocokan desain dengan backend pada batch terkait. Hindari angka contoh dan tombol tanpa fungsi. Pertahankan entry point operasional yang sudah dipakai.

Per batch, uji rute yang normal, status kosong, status gagal, peran yang berwenang, penolakan peran lain, serta render 360 dp. Untuk perubahan transaksi, uji efek datanya di staging. Batch 7 memeriksa semua hasil bersama pada satu build dan tidak menambah desain.

Status pekerjaan. Ini inventaris dan bukti parsial, bukan tanda seluruh desain sudah selesai.

### Bukti audit visual 28 November 2026

| Desain Stitch | Status APK | Temuan / batasan |
|---|---|---|
| Mobile Login | Sudah dibandingkan; perbaikan batch ini | Logo diberi halo putih, opsi “Ingat akun” menyimpan email saja, dan kartu “Verifikasi keamanan aktif” yang tidak ada di desain dihapus. Login tetap memakai email karena autentikasi tidak menerima username. |
| Beranda Executive Dashboard | Sudah dibandingkan secara visual | Komposisi hero, ringkasan, saldo, aksi cepat, tindakan, dan produksi memakai gaya Stitch. Angka serta rekening harus berasal dari data aplikasi; angka contoh dalam desain bukan data produksi. Perlu audit state/peran dan seluruh variasi lanjutan. |
| Tab Lainnya | Sudah dibandingkan; header diperbaiki batch ini | Header kini memakai logo, nama merek, dan subtitle seperti Stitch. Daftar menu lebih panjang karena menampilkan modul yang memang ada dan berizin di APK. |
| Profil Pengguna & Keamanan Akun | Sudah dibandingkan; judul diperbaiki batch ini | Fitur yang nyata: identitas akun, status sinkron, edit profil, dan kirim tautan reset sandi. Form ganti sandi langsung serta daftar perangkat pada desain belum didukung alur backend yang tersedia. |

Perbandingan ini belum membuktikan paritas 92 desain. Varian/state, seluruh dialog, serta semua rute pada batch 2–6 masih harus dicocokkan dan dirender. Komponen lama belum boleh dinyatakan terhapus menyeluruh sebelum seluruh rute aktif dan pemakaiannya dipetakan.

### Batch 2 — Produksi

| Desain Stitch | Status APK | Temuan / batasan |
|---|---|---|
| Operator Workspace (Tugas Saya) | Dibandingkan dan diuji 2 state | Header merek, sapaan operator, kapasitas, filter Semua/Sedang Cetak/Antrean, dan kartu tugas. Test 360 dp mencakup antrean dan tugas Sedang Cetak. |
| Jadwal & Papan Produksi / Jadwal per Mesin | Dibandingkan; slot kosong diperjelas | Jadwal per mesin memuat filter tanggal, ringkasan kapasitas, kartu utilisasi, urutan WO, dan aksi sesuai peran. Slot kosong menjadi kartu kapasitas tersedia. Test shell operator 360 dp lulus. |
| Jadwal & Papan Gantt Mesin | Implementasi Stitch admin ditambahkan | Admin kini mendapat tab Timeline Gantt, Daftar antrean, dan Beban kapasitas; timeline memakai segmen jadwal nyata, mesin, status proses, dan tanda slot terkunci. Test render serta perpindahan tab 360 dp lulus. |
| Detail Tugas QC & Sisa Sablon | Dibandingkan dan dirender | Detail memakai WO, progres cetak, hitungan lolos/reject QC, checklist, sisa sablon customer, riwayat, dan CTA bawah. Test detail operator 360 dp lulus. |
| Modal Tambah Slot Mesin | Belum paritas penuh | Aksi yang ada membuat tugas ke antrean otomatis (`tugasManualSheet`). Pemilihan WO lama, mesin, tanggal dan jam manual pada desain Stitch belum tersedia di logika penjadwalan; UI tidak mengaku bisa mengatur slot manual. |
| Stok Sisa Sablon (Over-Print) | Dibandingkan; keadaan kosong diuji | Daftar menggunakan sisa produksi terhitung dan alokasi hanya ke customer/SKU yang cocok. Input manual serta lokasi rak/asal WO pada mockup tidak ditampilkan karena bukan data/aksi yang didukung. Test keadaan kosong lulus; keadaan berisi belum dirender pada test ini. |
| Analitik Output Produksi & Reject QC | Grafik ditambahkan dari data laporan nyata | Laporan kini menampilkan bar lolos/reject per mesin dan donat alasan reject. Tidak memakai angka contoh Stitch. Test render lulus dan screenshot diperiksa pada 360 dp. |
| Modal Detail Downtime & Reject QC | Alur existing dibandingkan; paritas parsial | Input QC ada di Detail Tugas. Downtime dicatat mulai/selesai untuk menghitung durasi aktual; mockup preset menit dan dampak jadwal otomatis belum setara. |

Implementasi layar Batch 2 memakai kontrol yang benar-benar tersedia. Batas paritas yang masih tercatat: tanggal/jam manual untuk menempatkan WO tidak didukung penjadwal, serta preset durasi dan dampak jadwal pada modal downtime belum menjadi model/alur data aplikasi. Tidak ada tombol palsu untuk dua hal tersebut.

### Batch 3 — Gudang, SKU, HPP, dan supplier (pekerjaan berjalan)

| Desain Stitch | Status APK | Temuan / batasan |
|---|---|---|
| Terima Barang PO (Parsial) | Ringkasan kiriman dan bukti dirapikan; render 360 dp lulus | Menampilkan total PO, kuantitas sudah diterima, sisa, progres, hasil baik/reject saat ini, serta kartu lampiran. Tanggal transaksi, nomor surat jalan supplier, dan preview bukti terpisah seperti pada mockup belum menjadi field penerimaan pada model aplikasi. |
| Stok Opname Fisik | Ringkasan Bento dan identitas SKU ditambahkan; render 360 dp lulus | Operator tetap tidak melihat jumlah sistem maupun selisih; proses hitung bersama, sesi lokal, tab jadwal/belum/selisih/cocok, serta tutup sesi tetap memakai alur lama. |
| Buat PO & Bandingkan Supplier | Sudah ada dan diuji pada 360 dp | Perbandingan harga, scan PI, ongkir, skema bayar, dan CTA simpan/kirim memakai data/aksi aplikasi. |
| Resep HPP & Dimensi Barang | Sudah ada dan diuji | HPP customer, kelengkapan dimensi, dan kalkulasi volume memakai data SKU yang tersedia. |
| Detail Supplier & Riwayat PO | Sudah ada dan diuji pada 360 dp | Tidak ada foto supplier karena entitas supplier tidak menyediakan foto. |
| Daftar Supplier | Sudah ada dan diuji pada 360 dp | Pencarian, kategori supplier, hutang dan detail memakai data supplier nyata. |
| Modal Salin Resep HPP | Sudah ada; render gabungan perlu diverifikasi | — |
| Modal Tambah SKU Barang PO | Sudah ada dalam form PO; render gabungan perlu diverifikasi | — |
| Detail PO Supplier & Status Penerimaan | Sudah ada dan diuji pada 360 dp | Status dan tindakan berdasarkan PO tersimpan. |
| Daftar PO Supplier | Sudah ada; render gabungan perlu diverifikasi | — |
| Kelengkapan Dimensi Barang | Sudah ada dan diuji | Volume divalidasi dari panjang, lebar, tinggi; tidak mengarang foto atau kapasitas yang tidak ada. |
| Modal Tambah Dus SKU Baru | Sudah ada; render gabungan perlu diverifikasi | — |
| Modal Tambah Item SKU Baru | Sudah ada; render gabungan perlu diverifikasi | — |
| Tambah SKU Baru Full Screen | Sudah ada; render gabungan perlu diverifikasi | — |
| Stok Gudang (Foto Produk & Filter) | Ada, render 360 dp sebelumnya tersedia | Katalog memakai SKU, stok fisik/dipesan/tersedia, filter, rekomendasi restock dan FIFO. Foto produk belum tersedia pada ProductEntity. |
| Detail Produk (Hero Foto & Tutup Kompatibel) | Ada; render perlu diverifikasi | Tidak ada field foto atau hubungan kompatibilitas tutup pada entitas produk saat ini. |

### Verifikasi kode terakhir

- Gabungan test render Batch 2–3: **17 lulus** pada 360 dp, termasuk Gantt admin/operator, workspace operator aktif, detail tugas, laporan produksi, sisa sablon, terima PO, opname, PO, supplier, HPP dan form dimensi.
- Screenshot `build/tampilan/stitch_papan_gantt_admin.png`, `build/tampilan/laporan_produksi.png`, `build/tampilan/operator_workspace_active.png`, `build/tampilan/terima_barang.png`, dan `build/tampilan/stok_opname.png` dirender dan diperiksa visual.
- Seluruh `test/tampilan_test.dart`: **134 lulus** secara serial pada 360 dp sebelum perubahan tombol Customer terakhir. Test customer yang ditambahkan setelah perubahan: **1 lulus**, screenshot diperiksa dan label aksi tidak terpotong.
- `flutter analyze --no-pub` pada 6 file Batch 2–3: 0 error/warning, exit code 1 karena 32 temuan level `info` aturan kurung kurawal/null-aware di kode lama. Setelah perubahan customer, analyzer pada 3 file (kontak/stok/restock) juga 0 error/warning; exit code 1 karena 28 temuan level `info` aturan kurung kurawal di bagian lama.
- `git diff --check` lulus untuk seluruh file layar/test yang diedit.
- Suite penuh terakhir sebelum batch ini yang tercatat: 805 lulus, 1 dilewati; suite penuh tersebut belum diulang untuk perubahan terbaru.
- Emulator/perangkat fisik tidak dijalankan. APK release belum dibangun.

### Batch 4 — Customer, invoice, dan pembayaran (audit APK selesai)

Perbandingan pertama pada Daftar Invoices menunjukkan layar sudah memakai kartu invoice dengan status, pencarian nomor/customer/produk, filter tahap dan piutang, ringkasan total belum lunas, serta progress tahap. Test 360 dp untuk daftar invoice dan pencarian sudah lulus dalam suite layout. Stitch menampilkan lima langkah bisnis; aplikasi menampilkan enam karena persetujuan Owner adalah langkah tersendiri untuk mendukung pesanan bebas DP yang disetujui Owner/Admin. Jumlah langkah visual tidak dipakai untuk menghitung slot pembayaran.

Perbandingan Customer & Harga Kontrak menemukan label aksi di kartu tanpa piutang sebelumnya terpotong (`Harga (…)`, `Pesan l…`). Tombol sekarang memakai `Wrap` dengan label penuh; test dan screenshot 360 dp diperiksa, tanpa overflow.

Persetujuan Tertunda kini menampilkan satu ringkasan produk dan kuantitas pada kartu invoice, mengikuti hirarki desain Stitch. Aksi setuju/tolak, total, alasan pertama, margin, serta catatan yang ada dipertahankan; detail produk, histori customer, dan catatan keputusan tetap tersedia saat kartu dibuka. Test owner pada 360 dp lulus dan screenshot diperiksa.

Dialog Upload Banyak Struk kini menyediakan Kamera, Galeri multi-pilih, dan pilih Foto/PDF dari Berkas. Berkas tetap diperiksa format dan batas 5 MB, batch dibatasi 20 item, duplikat hash dilewati, dan alur simpan massal atomik yang sudah ada tetap dipakai. Label tombol galeri disingkat karena versi lengkap terpotong di lebar 360 dp. Render test 360 dp lulus dan screenshot diperiksa.

Detail Customer sebelumnya memotong tiga CTA menjadi “WA…”, “Pena…”, dan “Invoi…”. Ketiganya sekarang memakai label utuh di `Wrap` responsif; test Customer Detail pada 360 dp lulus dan hasil render diperiksa. `kontak.dart` tetap memiliki sembilan temuan `info` lama tentang kurung kurawal, tanpa error analyzer.

Prospek & Pipeline kini bisa dicari berdasarkan nama, nomor WA, lokasi, minat produk, catatan, dan sumber; pencarian tetap mengikuti filter tahap. Tombol kartu membungkus baris agar Chat WA, Penawaran, dan tindakan tahap/customer tidak terpotong. Form prospek dapat menyimpan tahap awal menggunakan enum/status yang sudah dimiliki aplikasi. Stitch menggambarkan jumlah dan estimasi harga kemasan terstruktur serta pengiriman sampel; entitas prospek hanya menyimpan minat sebagai teks bebas dan tidak memiliki field transaksi/ongkir sampel, sehingga bagian tersebut belum dipalsukan di UI.

Test final terkait Batch 4 pada 360 dp: **prospek 3 lulus, detail customer 1 lulus, upload banyak struk 1 lulus, persetujuan Owner 1 lulus**. Screenshot prospek dan form pipeline diperiksa. Analyzer 4 file tidak menemukan error atau warning, tetapi exit code 1 karena **13 info** aturan kurung kurawal di bagian lama `kontak.dart` dan `sistem.dart`. Test suite penuh belum dijalankan.

Analyzer atas `sistem.dart`, `impor_struk_sheet.dart`, dan `tampilan_test.dart` tidak menemukan error/warning; exit code masih 1 karena empat temuan `info` lama pada `sistem.dart` tentang kurung kurawal. Analyzer upload sendiri sudah bersih setelah guard mounted diperbaiki. Test final Batch 4 yang dijalankan pada 360 dp: **persetujuan 1 lulus; upload banyak struk 1 lulus**. Test interaksi pemilih kamera/galeri dan unggah ke VPS belum disimulasikan; keduanya perlu verifikasi di perangkat fisik/staging.

Pemeriksaan Batch 4 diselesaikan dengan membandingkan render APK, test rute/form yang ada, dan setiap alur yang didukung dari daftar desain. Hasilnya, seluruh entri punya padanan halaman, sheet, state, atau aksi di APK; desain duplikat dipetakan ke state yang sama, tidak dibuat rute tiruan. Dua celah produk yang tidak bisa ditutup hanya dengan perubahan UI: data pengiriman sampel/estimasi prospek belum ada di model, dan pembayaran dicatat berurutan maksimal tiga kali, bukan dengan memilih termin invoice secara manual. Keduanya dicatat sebagai perbedaan backend/model, bukan dianggap sudah identik.

Invoice bundling dan Detail Invoice sudah dibandingkan langsung dengan desain Stitch pada 28 November. Form bundling APK memuat customer/kontrak, body dan tutup sebagai item terpisah, kontrol jumlah dan harga, stok, subtotal, jadwal, termin, DP/bebas DP, serta total dan CTA sticky. Pada lebar 360 dp, bagian Body dan Tutup memang ditumpuk agar kontrol tetap mudah disentuh; test `buat invoice bertutup` memilih SKU tutup dan lulus. Desain Stitch lebar 780 dp memakai dua kolom untuk Body/Tutup; APK belum memiliki layout dua kolom adaptif pada layar lebar.

Detail Invoice APK memakai invoice dan riwayat tersimpan: progres pesanan, item, muatan, maksimal tiga pembayaran, rekening, surat jalan/ongkir, laba FIFO, tindak lanjut, dan CTA yang tersedia sesuai status/role. Screenshot Stitch memuat logo placeholder serta nilai, rekening, tanggal, dan instruksi spesifik contoh yang tidak boleh menjadi data produksi. Render `order_detail` dan test yang memeriksa total, progres, ongkir, laba, dan pembayaran pertama/kedua lulus pada 360 dp. Tidak ada perubahan kode pada dua layar ini karena perbandingan tidak menemukan kerusakan tata letak atau fungsi yang membenarkan perubahan.

Test tambahan pada 28 November: `buat.invoice.bertutup` **1 lulus** dan `order.detail` **1 lulus**. Keduanya dijalankan tanpa emulator.

Modal Catat DP Stitch juga dibandingkan dengan sheet Catat Bayar APK. APK menampilkan sisa invoice, slot pembayaran ke-n dari maksimal tiga, rekening yang dapat dipilih, bukti wajib untuk non-tunai, tanggal, dan tombol simpan. UI contoh Stitch memilih Termin 1/Termin 2 secara langsung; APK menyimpan pembayaran berurutan dan tidak memecah pembayaran berdasarkan termin, sesuai model aturan pembayaran yang tersedia. Saya tidak menambahkan pilihan termin palsu. Test `catat bayar` memeriksa urutan nominal sebelum rekening dan lulus; screenshot 360 dp menunjukkan seluruh form dan CTA.

Modal Pilih Rekening & Metode Bayar dan Modal Pilih Pasangan Tutup kini memiliki test render khusus 360 dp. Test pemilih rekening memastikan bagian transfer bank, QRIS/settlement, dan tunai tampil tanpa exception; test pemilih tutup membuka daftar stok dan memastikan SKU fixture yang valid muncul. Form Customer Baru, daftar template WhatsApp, HPP customer, daftar customer dan repeat order sudah dicakup test tampilan lengkap; render customer, template chat, HPP, repeat order, prospek, persetujuan, upload struk, dan customer detail juga tersedia di `build/tampilan/` untuk inspeksi.

Status Batch 4: **SELESAI untuk UI dan alur yang memiliki dukungan data/backend saat ini**. Ini bukan klaim seluruh aplikasi selesai atau semua variasi Stitch sama piksel. Dua perbedaan model di atas tetap harus diselesaikan di domain/backend jika owner menghendaki fitur tersebut kelak.

Verifikasi suite layout terakhir: seluruh **137 test** di `test/tampilan_test.dart` lulus secara serial, tanpa emulator. Dua test tambahan untuk pemilih rekening dan tutup bundling lulus sesudah suite tersebut; test `--name pemilih` juga menjalankan satu test tanggal produksi yang cocok dengan kata filter (total tiga test pada pemanggilan itu). Analyzer `test/tampilan_test.dart` bersih setelah import redundan dibuang. Tidak ada emulator atau perangkat fisik yang dijalankan.

## 1. Akses, beranda, dan pengawasan (10 desain)

- Mobile Login — 6701bc0cd91c4927bd6efbc3cd549fe0
- Menu Pengaturan & Kontrol Owner — f87ac2cdc4924029b134e8b9c34dbd4e
- Staf & Hak Akses (RBAC) — 0dc40d45b57d493891f9ec96e1ea8fbb
- Form Tambah Staf Baru — 47ef79a2734e4d17b5d80f4983a8fc87
- Log Aktivitas & Audit Staf — 0fd717cb34684175ba3020aa6fd79646
- Modal Detail Peristiwa Log & Verifikasi Hash — 2a7c27688fdb4e69911ebce19e76da39
- Pusat Notifikasi & Alarm Produksi — b029b356118e43c0bde5ed5d79f827d3
- Beranda Executive Dashboard — ace2063ccd6b4583b330f1e32178e921
- Tab Lainnya (Hub Kontrol Owner & Admin) — d1cb6a2cc5944c5e8f0b62dd3a31fb61
- Profil Pengguna & Keamanan Akun — e9baf7319f884978924068212e0d2b39

## 2. Produksi dan Operator (8 desain)

- Operator Workspace (Tugas Saya) — 5f785a556a244336a7be199320fdc48f
- Jadwal & Papan Produksi — bde41808f7e641089c6ca3a9e404a855
- Detail Tugas QC & Sisa Sablon — b758fba3f57f4ec88cf60671918616c1
- Jadwal & Papan Gantt Mesin — 1d66c04bcf984f2cb95ee002caf196ac
- Modal Tambah Slot Mesin — 758729f12fb2485eb29011eea1d12e7d
- Stok Sisa Sablon (Over-Print) — 756bd6eea53048a688c2d7d520a8461c
- Analitik Output Produksi & Reject QC — 96e0754bed8e4e7a978cecddad4659cc
- Modal Detail Downtime & Reject QC — e0d22c0fd9034e2a9f38b7e243aca449

## 3. Gudang, SKU, HPP, dan supplier (16 desain)

- Terima Barang PO (Parsial) — 62ee1a0c790742fb9bf96c168bbc20fc
- Stok Opname Fisik — b2e44cc6638a4ebb98a597e6770af978
- Buat PO & Bandingkan Supplier — 2ad9083020684d7cb9927c767d9dc691
- Resep HPP & Dimensi Barang — d4a7a76eeaf5420a94e91aa48d24e4c2
- Detail Supplier & Riwayat PO — b8b9af240b124832a5dcc9ee4a21d0a4
- Daftar Supplier — 765503fb024048bfa206f48933884ba1
- Modal Salin Resep HPP — 1daa378d843a42c18e534af6130b791d
- Modal Tambah SKU Barang PO — 0f49ce86790d4a638c64c351622de2d1
- Detail PO Supplier & Status Penerimaan — 9e9ca3500663433d8954b8a0c16dcb06
- Daftar PO Supplier — 84a4d52840e2435baf75a55e083a026f
- Kelengkapan Dimensi Barang — 262f2ff3b8514f409cfe4fc9c680bc2a
- Modal Tambah Dus SKU Baru — cbaa8dc3aba2468698642abb92e237a1
- Modal Tambah Item SKU Baru — f03700455135449f914e2d1049009a67
- Tambah SKU Baru Full Screen — 1a4c3c588cb747bcad03c6921f24763d
- Stok Gudang (Foto Produk & Filter) — 5750602e07174a7da0e701cc98772248
- Detail Produk (Hero Foto & Tutup Kompatibel) — 363b7af9b7964ba4af8d54cd0f9d5b27

## 4. Pelanggan, invoice, dan pembayaran (22 desain)

- Customer & Harga Kontrak — 1f5bd9b6f1394e6c92b269d4f2f2daef
- Persetujuan Tertunda — 29cb5a8e2b7a46a4aa19f36e6f3c3196
- Upload Banyak Struk & Bayar 3 Slot — 06a93e3e6dfb4d43995068c2b3964197
- Detail Customer & Riwayat Transaksi — 87b78c068186424cb0c143e07b5c8fff
- Prospek & Tindak Lanjut Customer — 662569ff92d042de96db947930047b65
- Form Tambah Prospek Baru — f66738e6a15b4fd8b7e468d15ed02f94
- Buat Invoice Bundling Body & Tutup — 9811f98777a6452b8fc93b73d840dd01
- Buat Invoice Bundling Vertikal — 3bf165d5ed244f69b3a83259ef716c92
- Buat Invoice Bundling Vertikal Refined — 4f4a2da6abab4528a0d18a0e5ef719fc
- Modal Pilih Pasangan Tutup — d201accf0cdf4396bc64f87d69416b35
- Buat Invoice Bundling Keduanya Terpasang Tutup — fd7b36414a2f4d2dbc68109221a9bad3
- Modal Pilih Rekening & Metode Bayar — fe5292cf68d145b0bc6a4246e1e99539
- Form Tambah Customer Baru — adedca2df22742178e77da09f4da3ed7
- Template Pesan WhatsApp Resmi — 74ea0a66fdcc41be9ef213f153a41de8
- Daftar Invoices (Tagihan & Faktur) — 751bf4aa411b445fa36e0bafbad2a0d9
- Detail Invoice IN/IPL/11/26/0012 — 8958e4774d7c44cb98591ca5cd2b8976
- Modal Catat DP Masuk Toko Kopi Jowkowee — a56acdd7f8704b688b3bacd241bc3f32
- List Customer & Harga Kontrak — 2016ed4312a845b2acd55ecb8fc5598c
- List Customer & Harga Kontrak (varian) — 4c90c1f4fa3d4dde9e02d4bebf6e9cac
- Modal Detail Customer & Harga Kontrak — 53f1e5d4e6d6403caefb396edd664296
- Modal Detail Customer & Harga Kontrak (varian) — c074e4d677fd4493b00b9bace8f746a4
- Buat Invoice 1-Klik Repeat Order — e387cc5734964e78b075ea7336e0528b

## 5. Surat jalan dan pengiriman (15 desain)

- Detail Surat Jalan & POD COD — 031e904109334e9fb542b39f2581753f
- Terbitkan Surat Jalan Bundling — 8ecd8e210a8f4237b3ff6ba88a7942d8
- Pratinjau Surat Jalan Resmi Siap Cetak — 1b6e755da08c41668a6d46e0c9a2d295
- Modal Pilih Ekspedisi & Kargo — d78736f845934f2392c44d7b5375cf85
- Buat Surat Jalan (Kargo JNE Trucking) — 8eb691331b384e2fb7bc1f8fd8efc7c4
- Detail Surat Jalan Terbit (Resi JTR Aktif) — caa44bb526574ee7bc63425d49e383a7
- Modal Konfirmasi POD Serah Terima — c306f02faccf4f30a5e81718879a35af
- Detail Surat Jalan (Selesai Diterima) — d204b6440a0345278cf02f5847fe80a2
- Daftar Surat Jalan (Tab Selesai) — 92f05e0f994848599eef4e3055b100a5
- Daftar Surat Jalan (Tab Siap Kirim) — 86966b70dd6849adb05815e38f811ca7
- Buat Surat Jalan Kopi Kenangan Senja — 9bac4f79d6bc42a9931fa95c495b6a1f
- Daftar Surat Jalan (Tab Resmi) — c9a439b059ef459cadc4ef479736e809
- Modal Lacak Order Kargo JNE JTR — 162808d0ceee4f5abb64038ebccbe0c7
- Daftar Surat Jalan (Tab Di Jalan) — 530cdc4243124f8bb6c4b421fee74a9e
- Lacak GPS Armada Kurir Dodi Bintaro — 85b3d29356704a72a71fa0e3489e04f8

## 6. Keuangan, analitik, impor, dan laporan (21 desain)

- Laporan Laba Rugi & Analitik — 8c54a727d94d40e0b4198583677dfc8a
- Gaji Karyawan & Slip Teks — 38085ef2b58c49d3951f5bd812b9e026
- Impor Pembukaan Indopack — ecdaf0ec2aa5498fa5d8e0f056269134
- Neraca, Jurnal, Kunci Periode & Backup — 51d961e51a404a3bac4c410057e265ce
- Tab Jurnal Umum Lengkap — f9d9c542f7fc4e4e9d30ba78e7825e45
- Modal Tambah Jurnal Manual — 84aa7c8a222445ad84c736ce9fe25b7b
- Backup & Restore Database Postgres — a81383c27e3e4da6bb25a8dd57a117bf
- Jadwal Otomatis Backup Cloud — f39cf5bccd804a8a9fe36e9f8aff5966
- Pusat Laporan & Ekspor — 89b630e059534df09da978b94e7fe4db
- Pengaturan Rekening Bank Resmi — e50488e79ff946a1992f70a71484a9f5
- Modal Tambah Rekening Bank Baru — c26bcf38c6a9427c9c70fb0078c0320b
- Analitik Grafik & Diagram Terpadu — eac8f2d8b489473b86b61cb7eebff19e
- Analitik Dashboard Bersih — 4446796cb2474854a3f9c22b64b97f86
- Analitik Arus Kas & 4 Rekening Bank — c1d19ebe2d124c86b113aa2e734270f8
- Analitik Omzet & Tren Penjualan — 8238895498dc4710b03abb308ca17a8a
- Rekening Bank Resmi Bersih — ec83b999b6fd40f28102cffe9f40ebe7
- Beban Rutin Pabrik — 3fb648aca56f49d487f9126dea0d3f39
- Beban Rutin Pabrik (varian) — fae8aa4af463402487209c065746df45
- Modal Tambah Beban Rutin Baru — c001d6d18c944308970293fbd14cfa87
- Rekap Pajak & PPN — e4a7b95b065c436189aad83c4150f23e
- Kunci Periode Tutup Buku — f101698b892f400a89062c51f513b639

## 7. Uji integrasi dan kandidat rilis

Cocokkan seluruh 92 desain dengan bukti render Flutter dan rute aktual. Jangan membuat rute baru untuk duplikat/state dari alur yang sama. Jalankan analyzer, suite penuh, build APK release, lalu simulasi pada HP fisik dengan staging terisolasi. Periksa navigasi per peran, aksi ganda, dan konsistensi stok, pembayaran, serta status pengiriman.
