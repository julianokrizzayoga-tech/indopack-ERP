# SPESIFIKASI PERSYARATAN PRODUK (PRODUCT REQUIREMENT DOCUMENT)
# SISTEM ERP TERPADU & APLIKASI OPERASIONAL PT INDOPACK LESTARI

Dokumen Spesifikasi Resmi Sistem Terpadu (Mobile APK & Web Admin)  
Versi Sistem: 4.55.0+74  
Tanggal Rilis Dokumen: 29 November 2026  
Status Dokumen: Disetujui (Official Production Standard)  
Platform Target: Android Mobile APK (Flutter) & Web Admin Desktop (Stitch / Cloudflare / Firebase)  
Penyusun: Tim AI Engineering Antigravity & Manajemen PT IndoPack Lestari  

---

## 1. RINGKASAN EKSEKUTIF & TUJUAN PRODUK

PT IndoPack Lestari adalah badan usaha manufaktur dan distributor kemasan cup plastik sablon rotary berkecepatan tinggi yang melayani ribuan pelanggan bisnis kuliner (F&B) di seluruh Indonesia.

Sistem ERP IndoPack Lestari dibangun untuk menyatukan seluruh siklus hidup operasional pabrik dan bisnis ke dalam satu platform yang terintegrasi secara real-time. Sistem ini menyelesaikan permasalahan laten operasional, antara lain:
- Disparitas pencatatan manual antara nota order, papan antrean sablon di lantai pabrik, dan stok aktual di gudang.
- Keterlambatan verifikasi pembayaran uang muka (DP) dan pelunasan piutang customer sebelum barang dikirim.
- Selisih perhitungan HPP akibat fluktuasi harga bahan baku cup polos dan tinta rotary.
- Kesulitan penelusuran bukti potong PPN, rekonsiliasi mutasi multi-rekening bank, dan pembukuan jurnal ganda (double-entry).

Keberhasilan sistem diukur dari sinkronisasi mutlak (zero-discrepancy) antara aplikasi Mobile APK yang dipegang staf lapangan dengan Web Admin yang diawasi oleh Owner dan jajaran manajemen.

---

## 2. ARSITEKTUR SISTEM & DISTRIBUSI PLATFORM

Sistem dirancang dengan arsitektur hibrida modern yang mengutamakan kecepatan akses, keandalan luring (offline-first capability), dan keamanan tingkat perbankan.

### A. Mobile Application (Android APK)
- Teknologi: Flutter SDK 3.x (Dart) dengan arsitektur state terpadu (Repository + Reactive Live Store).
- Target Pengguna: Staf Operasional Lapangan (Operator Mesin Sablon, Kepala Gudang, Driver/Kurir, Admin Kasir Toko).
- Desain Acuan: Google Stitch Project `projects/6221550835953880945` (92 Layar Khusus Mobile) dan Standar FigCraft.
- Karakteristik: Kontrol sentuh berukuran minimal 48dp, layout responsif satu kolom (resolusi 360–390dp), navigasi Bottom Bar dinamis sesuai hak akses, serta fungsionalitas pemindaian kamera untuk barcode/QR dus kemasan.

### B. Web Admin Desktop Suite
- Teknologi: Flutter Web + HTML5/CSS3 Semantic Dashboard terkompilasi, berjalan di atas infrastruktur Cloudflare Edge Network.
- Target Pengguna: Owner (Direktur Utama), Manajer Keuangan & Akunting, Tim Sales & Marketing, serta Supervisor HR.
- Desain Acuan: Google Stitch Desktop Suite `projects/11915469979408709065` ("IndoPack Lestari ERP Login") dan `projects/4533507683489229376` ("ERP Executive Overview Dashboard").
- Karakteristik: Resolusi kanvas ultrawide desktop (2560×2048 hingga 3148×2746 piksel), tata letak bento multi-kolom, visualisasi grafik interaktif, dan pintasan keyboard audit.

### C. Backend, Database & Keamanan Sinkronisasi
- Penyimpanan Utama: Cloud Firestore dengan Firestore Security Rules bertingkat (Rule H11 Verified).
- Proteksi Jaringan: Cloudflare Turnstile CAPTCHA pada portal otentikasi dan Cloudflare WAF Enterprise Ruleset untuk memblokir botnet jahat.
- Integritas Klien: Firebase App Check terpasang pada APK dan Web untuk menjamin hanya biner sah yang dapat bertransaksi ke server.
- Sinkronisasi Data: Mesin sinkronisasi atomik dengan penanganan kegagalan koneksi jaringan tanpa duplikasi transaksi (idempotency key).

---

## 3. MATRIKS PERAN PENGGUNA & HAK AKSES (RBAC)

Akses sistem diatur ketat berdasarkan prinsip wewenang terkecil (Principle of Least Privilege).

### A. Peran Owner (Direktur Utama / Pemilik Usaha)
- Aksesibilitas: Menyeluruh (Full Unrestricted Access) di APK dan Web Admin.
- Wewenang Spesifik:
  - Melihat angka keuangan menyeluruh: laba bersih, neraca saldo, arus kas riil, dan valuasi aset persediaan.
  - Otorisasi persetujuan khusus: menyetujui invoice jalan tanpa uang muka (Tanpa DP), menghapus data historis dengan PIN otentikasi.
  - Menjalankan fungsi sensitif: Impor Pembukaan Saldo Awal Indopack, Kunci Periode Buku Akuntansi, dan Backup/Restore database.
  - Manajemen staf: mengangkat staf, mengatur hak akses, dan menentukan skema gaji/komisi.

### B. Peran Admin Operasional & Keuangan
- Aksesibilitas: Modul operasional harian, transaksi penjualan, pembelian, kas, dan logistik.
- Wewenang Spesifik:
  - Membuat dan merevisi penawaran harga (Quotation), Invoice penjualan, dan Surat Jalan ekspedisi.
  - Menyetujui proses produksi invoice tanpa DP (apabila diberikan wewenang tertulis oleh Owner).
  - Mencatat penerimaan uang muka, pelunasan bertahap, dan biaya operasional toko/kantor.
  - Mengunggah bukti struk transfer dan melakukan rekonsiliasi mutasi rekening bank harian.
- Batasan Akses: Dilarang melakukan tutup buku periode akuntansi, dilarang mengakses menu impor pembukaan saldo awal, dan tidak dapat mengubah formula master akun laba rugi.

### C. Peran Operator Pabrik & QC Sablon
- Aksesibilitas: Terbatas pada modul "Tugas Saya", "Papan Produksi", dan "Detail QC / Sisa Sablon".
- Wewenang Spesifik:
  - Membaca antrean cetak sablon pada mesin rotary yang ditugaskan kepadanya.
  - Mengubah status pengerjaan: Antrean -> Persiapan Film/Tinta -> Proses Cetak -> Selesai Sablon.
  - Melaporkan hasil inspeksi mutu (Quality Control): jumlah cup lolos, jumlah cup afkir/rusak, dan sisa cup polos yang dikembalikan ke rak bahan baku.
- Batasan Akses: Seluruh informasi harga jual, margin keuntungan, nilai buku kas, dan identitas keuangan customer disembunyikan sepenuhnya dari layar operator.

### D. Peran Driver / Kurir Logistik
- Aksesibilitas: Terbatas pada daftar Surat Jalan siap pickup, rute pengiriman harian, dan lembar serah terima (Proof of Delivery / POD).
- Wewenang Spesifik:
  - Melihat nomor resi pengiriman, alamat gudang penerima, dan catatan khusus bongkar muat.
  - Mengambil foto tanda terima fisik di lokasi customer dan meminta tanda tangan digital penerima pada layar sentuh ponsel.
  - Mencatat setoran kas COD (Cash on Delivery) secara atomik langsung ke sistem.
- Batasan Akses: Tidak dapat melihat pembukuan internal atau membatalkan status invoice.

---

## 4. SPESIFIKASI FUNGSIONAL PER MODUL OPERASIONAL

### 4.1. Modul Autentikasi, Shell Aplikasi & Audit Trail
- Mekanisme Masuk: Login menggunakan email dan kata sandi terenkripsi, dilengkapi proteksi Cloudflare Turnstile anti-brute-force.
- Manajemen Sesi: Token autentikasi tersimpan aman di Keystore/EncryptedSharedPreferences perangkat lokal dengan rotasi token berkala.
- Sinkronisasi Status: Bar indikator koneksi di bagian atas layar menunjukkan status konektivitas: Hijau (Sinkron Terkini), Kuning (Menyimpan Lokal/Offline), dan Merah (Gagal Hubung Server).
- Log Jejak Audit: Setiap aksi penambahan, perubahan, dan pembatalan transaksi secara otomatis mencatat ID pengguna, alamat IP, timestamp hingga milidetik, serta nilai sebelum dan sesudah perubahan.

### 4.2. Modul Dashboard Utama & Pusat Kontrol
- Tampilan Mobile Beranda:
  - Kartu Induk Hero: Menampilkan posisi ekuitas usaha, saldo kas riil, dan laba berjalan (khusus Owner/Admin).
  - Widget Status Antrean: Informasi cepat jumlah invoice perlu approval, pesanan siap cetak, dan surat jalan dalam perjalanan.
  - Tombol Aksi Cepat (Quick Actions): Akses satu ketukan untuk Catat Kas, Buat Invoice, Cek Stok, dan Jadwal Produksi.
- Tampilan Web Admin Executive Overview:
  - Grid Bento Modern: Visualisasi metrik KPI produksi harian, grafik tren omzet bulanan, dan diagram sebaran umur piutang (Aging Piutang 0–30, 31–60, >60 hari).
  - Notifikasi Mengambang: Pengingat otomatis stok bahan baku menipis di bawah ambang batas aman (buffer stock).

### 4.3. Modul Hubungan Pelanggan (Customer CRM) & Harga Kontrak
- Direktori Pelanggan: Pencarian instan berdasarkan nama toko, nama pemilik, nomor WhatsApp, atau kota domisili.
- Skema Harga Kontrak:
  - Sistem mendukung penentuan harga khusus (contract price) per customer untuk produk tertentu (contoh: Cup Oval 16oz Sablon 1 Warna disepakati Rp380 per pcs untuk Customer Loyal).
  - Saat invoice baru dibuat untuk customer tersebut, sistem secara otomatis memasukkan harga kontrak tanpa perlu diinput manual oleh admin.
- Profil Risiko Piutang:
  - Menampilkan total piutang berjalan, riwayat pembayaran masa lalu, dan batas plafon kredit (Credit Limit).
  - Peringatan sistem akan muncul jika pemesanan baru menyebabkan total tagihan melampaui plafon kredit yang disetujui Owner.

### 4.4. Modul Penjualan, Penawaran (Quotation) & Invoice
- Siklus Dokumen Penjualan:
  - Penawaran Harga (Quotation) dapat diterbitkan secara resmi dalam format PDF berlogo PT IndoPack Lestari untuk dikirimkan via WhatsApp ke calon pembeli.
  - Penawaran yang disetujui customer dapat diubah statusnya menjadi Invoice Penjualan aktif dalam satu klik tanpa re-entry data.
- Aturan Validasi Pembayaran (3-Slot Payment Rule):
  - Setiap invoice mendukung pelunasan penuh langsung (1x Lunas) atau pembayaran bertahap dengan batas maksimum 3 kali pembayaran (contoh: Slot 1 DP 50%, Slot 2 Tambahan 25%, Slot 3 Pelunasan saat barang siap kirim).
  - Setiap slot mencatat tanggal pembayaran, akun bank penerima, nomor referensi mutasi, dan foto bukti struk transfer.
- Kebijakan Otorisasi Produksi Tanpa DP:
  - Standar operasional mengharuskan adanya DP minimal untuk meloloskan order ke jadwal sablon.
  - Namun, Owner dan Admin resmi memiliki wewenang menyetujui order berstatus "Tanpa DP" untuk klien korporat bonafide, dengan pencatatan nama otorisator pada audit log.

### 4.5. Modul Penjadwalan & Produksi Sablon Rotary
- Manajemen Jalur Cetak Mesin Rotary:
  - Mendukung pengelolaan multi-mesin sablon rotary (Mesin 01, Mesin 02, Mesin 03, Mesin 04).
  - Penjadwalan berbasis tanggal dan shift operator, dengan tampilan Papan Kanban dan Gantt Chart visual.
- Kontrol Mutu (QC) & Penanganan Afkir:
  - Operator mencatat kuantitas hasil cetak sempurna, kuantitas cacat/afkir akibat setting mesin, dan sisa cup polos yang belum terpakai.
  - Toleransi kelebihan cetak sablon (overrun) atau sisa sablon disimpan pada inventaris "Stok Sisa Sablon" yang dapat dialokasikan pada pesanan ulang customer bersangkutan.
- Aturan Pengurangan Stok Persediaan:
  - Pengurangan stok cup polos dan bahan penolong (tinta sablon) terjadi tepat satu kali saat status order sablon ditandai "Selesai Produksi" oleh operator/supervisor.

### 4.6. Modul Pergudangan, Manajemen Stok FIFO & Opname Fisik
- Penilaian Persediaan Metode FIFO:
  - Setiap barang masuk dicatat dalam batch kedatangan dengan harga perolehan masing-masing.
  - Saat barang terjual atau terpakai produksi, nilai HPP dihitung otomatis berdasarkan batch tertua yang masih tersedia di gudang (First In, First Out).
- Kartu Stok Digital:
  - Menampilkan riwayat transaksi per barang: saldo awal, barang masuk dari PO, barang keluar produksi, penyesuaian opname, dan saldo akhir.
- Stok Opname Fisik:
  - Fitur hitung fisik berkala dengan dukungan pemindaian QR/Barcode dus kemasan.
  - Selisih antara saldo komputer dan fisik gudang dicatat dalam Berita Acara Selisih Opname dan dijurnal ke akun Biaya Selisih Persediaan.

### 4.7. Modul Pengadaan (Procurement) & PO Supplier
- Analisis Perbandingan Harga Supplier:
  - Fitur evaluasi komparatif harga cup polos dari aneka pabrikan (contoh: perbandingan spesifikasi gramatur dan harga per karton antar pabrik mitra).
- Purchase Order (PO):
  - Penerbitan PO resmi ke supplier dengan penomoran berurutan otomatis (contoh: PO/IPL/2611/001).
  - Dokumen PO memuat spesifikasi barang, estimasi tanggal kedatangan, termin pembayaran, dan rekening tujuan.
- Penerimaan Barang Bertahap (Partial Receiving):
  - Mendukung penerimaan pengiriman supplier yang dikirim bertahap dalam beberapa kali kedatangan.
  - Saldo kuantitas terbuka pada PO akan berkurang secara bertahap sampai seluruh barang selesai diterima secara utuh.

### 4.8. Modul Logistik, Surat Jalan, POD & COD
- Pembuatan Dokumen Surat Jalan (Delivery Order):
  - Setiap pengiriman pesanan yang telah selesai diproduksi wajib disertai Surat Jalan resmi ber-QR Code unik.
  - Satu invoice dapat dikirimkan sekaligus atau dipecah menjadi beberapa Surat Jalan (Pengiriman Parsial).
- Kalkulasi Dimensi & Volumetrik:
  - Sistem menghitung otomatis total volume dus (Panjang × Lebar × Tinggi ÷ 5000 / 4000) dan berat aktual kemasan untuk menentukan estimasi tarif ekspedisi kargo (J&T Cargo, Dakota, Indah Logistik, atau Armada Internal).
- Serah Terima Digital (Proof of Delivery / POD):
  - Driver dapat mengunggah foto paket yang telah diterima customer di lokasi dan membubuhkan nama jelas penerima.
- Integrasi Pembayaran COD (Cash on Delivery):
  - Jika pesanan bertransaksi COD, pelunasan sisa tagihan dikonfirmasi langsung saat barang diserahkan, dan sistem secara atomik mengisi slot pembayaran terakhir pada invoice terkait.

### 4.9. Modul Keuangan, Multi-Bank & Rekonsiliasi Mutasi
- Rekening Kas & Bank Utama:
  - BCA Andriansyah (Rekening Operasional Utama Perusahaan).
  - Rekening Operasional Tambahan: Mandiri, BRI, BNI, dan Kas Tunai Kasir.
- Impor & Rekonsiliasi Mutasi Otomatis:
  - Sistem menyediakan fitur unggah rekening koran (format CSV atau Excel dari internet banking).
  - Algoritma pencocokan cerdas membandingkan nominal, tanggal, dan deskripsi mutasi dengan transaksi invoice atau pencatatan kas internal untuk mengeliminasi pencocokan manual.
- Transfer Antar Rekening:
  - Pencatatan pemindahan dana antar bank internal secara aman tanpa memengaruhi laporan laba rugi usaha.

### 4.10. Modul Akuntansi, Jurnal Double-Entry & Kunci Periode
- Otomasi Penjurnalan:
  - Setiap transaksi operasional (penjualan, pembelian, pelunasan piutang, pembayaran beban, dan selisih stok) secara instan membentuk entri debit dan kredit pada buku besar umum.
- Kunci Periode Akuntansi (Period Lock):
  - Fitur perlindungan data di mana Owner dapat mengunci periode buku bulanan (contoh: Periode Oktober 2026 dikunci).
  - Setelah dikunci, tidak ada pengguna yang dapat menambah, mengedit, atau menghapus transaksi pada rentang tanggal tersebut, menjaga integritas pelaporan pajak dan audit.
- Laporan Neraca & Laba Rugi:
  - Menghasilkan laporan Laba Rugi Komprehensif dan Neraca Saldo secara real-time yang bersumber langsung dari saldo akun buku besar.

### 4.11. Modul SDM, Penggajian (Payroll) & Produktivitas
- Skema Gaji Karyawan:
  - Mendukung kombinasi gaji pokok bulanan, tunjangan harian, lembur, dan bonus insentif capaian target per rol sablon bagi operator pabrik.
- Penerbitan Slip Gaji:
  - Rincian gaji dapat dicetak dalam format slip resmi atau dibagikan secara instan dalam format teks pesan privat WhatsApp ke masing-masing karyawan.

### 4.12. Modul Hub Kontrol Owner & Ekosistem Sistem
- Layar "Lainnya" Terstruktur:
  - Mengelompokkan seluruh sub-sistem ke dalam blok fungsional: Keuangan & Pembukuan, Mitra Bisnis & Gudang, serta Pengaturan & Audit Owner.
- Asisten Administrasi AI:
  - Komponen bantuan cerdas untuk memberikan ringkasan status operasional, mendeteksi invoice macet, dan merekomendasikan pembelian bahan baku.

---

## 5. SPESIFIKASI DESAIN, PALET WARNA & REFERENSI UI STITCH

Seluruh antarmuka aplikasi Mobile APK dan Web Admin tunduk pada pedoman desain korporat PT IndoPack Lestari yang telah dibakukan dalam proyek Google Stitch:

### A. Palet Warna Utama & Turunan (Design Tokens)
- Primary Brand Crimson: `#9B0B24` (Crimson Merah Tua Kemasan)
- Deep Crimson Shadow: `#6B0718` (Nuansa Gelap untuk Aksen Tombol & Header)
- Card Background: `#FFFFFF` (Putih Bersih Kontras Tinggi)
- Canvas / Scaffold Background: `#F8F9FB` / `#FAF9F7` (Abu Muda Lembut Bersih)
- Semantic Success (Lunas/Diterima): `#0D8A4E` (Hijau Botol Formal) dengan pastel background `#ECFDF3`
- Semantic Warning (Jalan/Proses): `#B45309` (Amber Tua) dengan pastel background `#FEF3C7`
- Semantic Info (Penawaran/PO): `#1D4ED8` (Biru Royal) dengan pastel background `#EFF6FF`
- Neutral Typography Text: Primary `#111827`, Secondary `#4B5563`, Muted `#6B7280`

### B. Aturan Tipografi
- Font Keluarga Utama: Plus Jakarta Sans untuk Judul Layar, Headline Metrik, dan Penomoran Dokumen.
- Font Sekunder: Inter untuk Teks Paragraf Panjang, Form Input, dan Label Data.
- Font Angka Teknis: JetBrains Mono untuk Nomor Resi Ekspedisi, Barcode ID, dan Entri Jurnal Double-Entry.

### C. Standardisasi Komponen Antarmuka (UI Kit)
- GkAppBar: Menggunakan latar belakang bersih dengan opsi logo korporat adaptif, tombol navigasi kembali berjarak sentuh lega, serta aksi kontekstual.
- TaskCard & GkCard: Menggunakan sudut membulat 16dp (`BorderRadius.circular(16)`), garis tepi halus (hairline border 1px), serta bayangan lembut (`GK.soft`) tanpa efek gradien berlebihan.
- Status Pill: Memakai bentuk pill stadium (radius 999dp) dengan tinggi terstandarisasi dan ikon status tersemat.
- EkspedisiLogoBadge: Komponen khusus berukuran 36dp dengan logo kurir beresolusi tajam (J&T, Dakota, Indah, Ekspedisi Internal) pada kartu pengiriman.

---

## 6. KONTRAK EKSPOR DOKUMEN RESMI (PDF & EXCEL)

Sistem wajib memproduksi 17 format keluaran dokumen resmi yang telah divalidasi presisinya:

### A. Berkas PDF Resmi Perusahaan
1. Invoice Penjualan Standar Sablon (Format INV/IPL/...)
2. Surat Jalan Pengiriman Kargo & Ekspedisi (Format SJ/IPL/...)
3. Purchase Order (PO) Pengadaan Bahan Baku Supplier (Format PO/IPL/...)
4. Faktur Pengakuan Tagihan & Piutang Customer
5. Surat Penawaran Harga Resmi (Official Quotation)
6. Label Dus Koli & QR Code Penelusuran Batch Sablon
7. Surat Penawaran Kerjasama Pemasaran B2B

### B. Berkas Excel (Spreadsheet) Laporan & Analitik
1. Buku Kas & Rekapitulasi Arus Kas Komprehensif
2. Kartu Stok Gudang & Audit Mutasi FIFO
3. Rekapitulasi Pajak PPN Keluaran & Masukan Bulanan
4. Master Katalog Produk, Gramatur & Dimensi Barang
5. Rekapitulasi Mutasi Stok Antar Gudang
6. Masterlist Data Customer, Plafon Kredit & Riwayat HPP
7. Laporan Restock Barang Masuk & Penerimaan PO
8. Lembar Kerja Hasil Stok Opname Fisik
9. Rekapitulasi Kinerja Operator & Produktivitas Sablon
10. Laporan Posisi Laba Rugi Berjalan & Neraca Saldo

---

## 7. ATURAN BISNIS INTI (NON-NEGOTIABLE CORE BUSINESS RULES)

Pemberlakuan logika pemrograman wajib mematuhi aturan baku berikut:
- Aturan Pengurangan Stok Tunggal: Pengurangan stok bahan baku cup dan tinta hanya terjadi saat produksi berstatus selesai. Penerbitan Surat Jalan tidak boleh memotong stok untuk kedua kalinya.
- Batasan 3-Slot Pembayaran: Jumlah transaksi masuk yang dialokasikan ke satu invoice dibatasi maksimal 3 slot pembayaran.
- Kebijakan Diskon: Potongan harga/diskon khusus yang disetujui Owner dialokasikan sebagai pos beban penyesuaian modal, bukan sekadar pemotongan nilai acak di luar pembukuan.
- Pelunasan COD Terkunci: Status serah terima barang COD hanya dapat dinyatakan selesai setelah uang fisik atau bukti transfer diterima oleh pengemudi dan diverifikasi oleh admin.
- Akun Rekening Utama: Seluruh transaksi default operasional diarahkan ke akun rekening BCA Andriansyah kecuali ditentukan lain oleh pengaturan faktur.

---

## 8. KRITERIA PENERIMAAN (ACCEPTANCE CRITERIA) & QUALITY GATES

Sebelum biner aplikasi dirilis ke lingkungan produksi pengguna akhir, aplikasi wajib memenuhi ambang batas kualitas:
- Pengujian Unit & Widget: Seluruh 141+ pengujian otomatis (tampilan_test.dart, s13_s14_screens_test.dart, s15_s16_s17_screens_test.dart) wajib lulus 100% tanpa kegagalan (exit code 0).
- Analisis Kode Statis: Perintah `flutter analyze --no-pub` wajib menyatakan 0 error dan 0 warning fatal.
- Kompilasi Biner Rilis: Build Android APK release (`assembleRelease`) berhasil dengan ukuran optimal dan seluruh resource aset terintegrasi secara utuh.
- Keamanan Akses: Seluruh aturan Firestore Security Rules dan Cloudflare WAF aktif dan teruji pada lingkungan pengujian penetrasi.

---

## 9. RENCANA IMPLEMENTASI, PEMELIHARAAN & DUKUNGAN

- Tahap 1: Verifikasi Lapangan & Uji Coba Pengguna (Staf Gudang & Kasir Toko).
- Tahap 2: Pelatihan Operator Mesin Sablon pada Penggunaan Tablet Papan Produksi.
- Tahap 3: Pemantauan Rutin Mutasi Rekonsiliasi Bank Harian bersama Tim Keuangan.
- Tahap 4: Penjadwalan Pencadangan Data (Automated Daily Cloud Backup) ke Cold Storage Aman.
