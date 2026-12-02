# Kewajiban pajak & BPJS UMKM Indopack (cetak cup + kemasan plastik B2B) dan kebutuhan ERP — status per November 2026

Konteks: AUDIT_INTEGRASI_ODOO_2026-11.md §14c (G2: belum ada PPh 21/BPJS) dan §14d (X1: belum ada nomor faktur Coretax, PPh 23, PPh Final 0,5%). Sudah ada di app: akun PPN Keluaran 2300, PPN Masukan 1500, DPP, rekap PPN. Bentuk hukum Indopack (orang pribadi / CV / PT / PT perorangan) dan status PKP belum diketahui dari konteks; banyak aturan bergantung ke situ.

Catatan metode: ±18 pencarian/fetch. Sumber primer yang dibaca langsung: artikel pajak.go.id (PP 20/2026). Teks PP/PMK asli (peraturan.go.id / jdih.kemenkeu.go.id) tidak dibuka; sebagian besar angka dari DDTC, Klikpajak, Ortax, MUC, BPJS TK. Beberapa hasil pencarian merangkum isi secara otomatis; poin yang tidak terverifikasi ditandai.

## 1. PPh Final 0,5% UMKM (PP 55/2022 → PP 20/2026)

### Takeaway
BERUBAH 2026: PP 20/2026 (diundangkan dan berlaku 22 April 2026) membatasi PPh Final 0,5% hanya untuk orang pribadi, PT perorangan (1 pendiri), dan koperasi, dengan omzet ≤ Rp4,8 M/tahun. Untuk orang pribadi dan PT perorangan, batas waktu dihapus. CV, firma, dan PT biasa tidak lagi berhak. Mereka hanya boleh memakai sisa jangka waktu PP 55/2022 (PT 3 tahun, CV 4 tahun), lalu wajib pindah ke tarif umum PPh Badan. Rp500 juta omzet bebas pajak tetap berlaku, hanya untuk orang pribadi.

### Cited Findings
- Kronologi: tahun 2024 diumumkan perpanjangan 0,5% untuk OP sampai 2025. Rp500 juta bebas PPh untuk UMKM OP sudah berlaku sejak PP 55/2022 — [Bisnis 16-12-2024](https://ekonomi.bisnis.com/read/20241216/12/1824528/resmi-pph-final-05-umkm-diperpanjang-hingga-2025); [Bisnis](https://ekonomi.bisnis.com/read/20241216/12/1824666/fix-umkm-omzet-di-bawah-rp500-juta-tak-dikenakan-pph)
- Sepanjang 2025 aturan perpanjangan belum terbit. DJP menyatakan tetap mengikuti PP 55/2022. Pada September 2025 pemerintah mengumumkan perpanjangan sampai 2029 — [Kontan](https://nasional.kontan.co.id/news/sudah-pertengahan-2025-aturan-perpanjangan-pph-final-umkm-masih-menggantung); [Bisnis 15-09-2025](https://ekonomi.bisnis.com/read/20250915/259/1911386/pph-final-umkm-dilanjut-hingga-akhir-jabatan-prabowo-airlangga-siapkan-revisi-pp); [Bisnis 17-11-2025 "berlaku permanen"](https://ekonomi.bisnis.com/read/20251117/12/1929556/pph-final-umkm-05-berlaku-permanen)
- PP 20/2026 merevisi Pasal 57 PP 55/2022. Diundangkan 22 April 2026 dan berlaku sejak tanggal pengundangan. Subjek: OP, PT perorangan yang didirikan 1 orang, dan koperasi, dengan peredaran bruto "tidak melebihi Rp4,8 miliar dalam 1 tahun pajak" — [DDTC 30-05-2026](https://news.ddtc.co.id/berita/nasional/1819744/pp-berlaku-pph-final-umkm-kini-bukan-untuk-cv-pt-firma-dan-bumdes)
- Pasal 59 dihapus, sehingga tidak ada batas waktu untuk OP dan PT perorangan. Koperasi dibatasi 4 tahun pajak sejak terdaftar — [DDTC](https://news.ddtc.co.id/berita/nasional/1819737/pp-direvisi-pph-final-umkm-cuma-untuk-op-pt-perorangan-dan-koperasi); [pajak.go.id "berlaku selamanya"](https://www.pajak.go.id/id/artikel/pp-202026-tarif-pph-05-bagi-umkm-orang-pribadi-berlaku-selamanya)
- CV, firma, PT (non-perorangan), dan BUMDes baru "tidak dapat lagi menggunakan tarif PPh Final 0,5% dan wajib menggunakan tarif umum PPh Badan". WP yang sudah memakai fasilitas tetap mendapat masa transisi sampai jangka waktunya berakhir — [pajak.go.id](https://www.pajak.go.id/id/artikel/pp-202026-tarif-pph-05-bagi-umkm-orang-pribadi-berlaku-selamanya). Batas lama PP 55/2022: PT 3 tahun pajak, CV/firma/BUMDes 4 tahun. Contoh: CV terdaftar 20-06-2023 boleh 0,5% sampai TP 2026 — [DDTC](https://news.ddtc.co.id/berita/nasional/1819744/pp-berlaku-pph-final-umkm-kini-bukan-untuk-cv-pt-firma-dan-bumdes)
- KONFLIK: Klikpajak menulis "7 tahun untuk OP; 3 tahun untuk badan termasuk koperasi dan PT perorangan" dan tidak konsisten soal PT perorangan — [Klikpajak](https://klikpajak.id/blog/pajak-umkm-pph-final/). Ini bertentangan dengan DDTC dan pajak.go.id (OP/PT perorangan tanpa batas, koperasi 4 tahun). Ikuti DDTC dan pajak.go.id.
- Rp500 juta bebas (Pasal 60 ayat (2) PP 55/2022) tidak diubah PP 20/2026. Fasilitas ini hanya untuk OP, tidak untuk PT perorangan atau koperasi. Omzet dihitung kumulatif sejak bulan pertama tahun pajak — [pajak.go.id](https://www.pajak.go.id/id/artikel/pp-202026-tarif-pph-05-bagi-umkm-orang-pribadi-berlaku-selamanya)
- BARU: batas Rp4,8 M dihitung dari gabungan omzet OP (dan pasangan) dengan semua PT perorangan yang ia dirikan, termasuk omzet dari luar negeri — [pajak.go.id](https://www.pajak.go.id/id/artikel/pp-202026-tarif-pph-05-bagi-umkm-orang-pribadi-berlaku-selamanya); [IKPI](https://ikpi.or.id/satu-orang-punya-banyak-perseroan-perorangan-omzetnya-kini-dihitung-gabungan/)
- Pelunasan lewat potong/pungut: pembeli badan yang menjadi pemotong memotong 0,5% final bila penjual UMKM memberikan Suket PP 55/2022 (Pasal 7–8 PMK 164/2023). Tanpa Suket, pemotong memakai tarif umum PPh 23. OP dengan omzet ≤ Rp500 juta yang menyerahkan surat pernyataan tidak dipotong, tetapi pemotong tetap membuat bukti potong nihil — [DDTC](https://news.ddtc.co.id/berita/nasional/1816533/pph-final-umkm-dapat-dilunasi-dengan-cara-potput-begini-aturannya); [DDTC](https://news.ddtc.co.id/berita/nasional/1819350/sudah-punya-suket-pp-552022-wp-masih-kena-potong-pph-pasal-23); [DDTC bukti potong nihil](https://news.ddtc.co.id/berita/nasional/1799990/beli-dari-wp-op-umkm-pemotong-pajak-harus-buat-bukti-potong-nihil)
- OP UMKM dengan omzet ≤ Rp500 juta tidak perlu lapor SPT Masa — [DDTC](https://news.ddtc.co.id/berita/nasional/1799747/omzet-tak-lebih-dari-rp-500-juta-wp-op-umkm-tak-perlu-lapor-spt-masa)
- Setelah keluar dari skema 0,5%, CV/PT wajib pembukuan lengkap (laba rugi, neraca) karena PPh Badan dihitung dari laba neto — [Klikpajak](https://klikpajak.id/blog/pajak-umkm-pph-final/)

### Inferences
- Bentuk hukum Indopack menentukan segalanya. Jika OP atau PT perorangan: 0,5% bisa dipakai permanen selama omzet ≤ Rp4,8 M. Jika CV/PT: hitung sisa masa (tahun terdaftar + 3/4 tahun). Setelah itu ERP harus mendukung PPh Badan berbasis laba (Pasal 17/31E, tarif tidak diverifikasi di sini) dan angsuran PPh 25.
- Kebutuhan ERP:
  - Laporan "omzet bruto per bulan" per masa pajak, dihitung 0,5% × omzet.
  - Untuk OP, akumulasi YTD dengan pengurang Rp500 juta (pajak baru terutang di bulan omzet kumulatif melewati Rp500 juta).
  - Indikator dini omzet mendekati Rp4,8 M (memicu kehilangan 0,5% tahun berikutnya dan wajib PKP).
  - Penandaan invoice yang sudah dipotong 0,5% oleh pembeli (dengan nomor bukti potong) supaya tidak disetor dobel.
  - Penyimpanan Suket/surat pernyataan untuk diberikan ke customer badan.
  - Field bentuk badan dan tahun terdaftar NPWP untuk menghitung sisa masa.
- Pengakuan omzet: PP 55/2022 memakai istilah peredaran bruto yang "diterima atau diperoleh". Praktik umum menyebut omzet diakui saat penjualan atau penyerahan, bukan menunggu kas masuk. Ini tidak terverifikasi dari teks resmi (lihat Gaps). Untuk ERP, paling aman menyimpan dua angka: omzet berdasarkan tanggal invoice/kirim dan omzet berdasarkan kas. App sekarang mengakui pendapatan saat barang dikirim (audit L2).

### Gaps
- Teks resmi PP 20/2026 tidak dibuka (peraturan.go.id/JDIH). Tanggal dan isi dikonfirmasi oleh 2 sumber (DDTC dan pajak.go.id).
- Belum ada sumber yang tegas menjawab basis kas atau akrual untuk omzet PPh Final. Konfirmasi ke konsultan.
- Tenggat setor (tanggal 15 bulan berikutnya) dan kode billing (411128-420) tidak terverifikasi dalam riset ini.
- Tarif PPh Badan untuk CV/PT setelah transisi (22%, fasilitas Pasal 31E) tidak diverifikasi.
- Status PMK pelaksana PP 20/2026 (pengganti/perubahan PMK 164/2023) tidak ditemukan.

## 2. PPN: kewajiban PKP, tarif 12% DPP 11/12, saat faktur, kredit pajak masukan, Coretax

### Takeaway
Pengusaha wajib dikukuhkan PKP bila omzet > Rp4,8 M/tahun. Di bawah itu PKP sukarela. Sejak 1 Januari 2025 (PMK 131/2024), barang non-mewah seperti kemasan plastik dan cup dikenai PPN 12% × DPP nilai lain 11/12 dari harga jual, jadi tarif efektifnya 11%, dengan faktur kode 04. Sejak 2025 faktur dibuat di Coretax (atau e-Faktur desktop/PJAP H2H): NPWP/NIK 16 digit, NITKU 22 digit, nomor faktur otomatis dari sistem, impor XML sampai 1.000 faktur per file.

### Cited Findings
- Omzet tahunan di atas Rp4,8 M wajib dikukuhkan PKP. Di bawah itu boleh mengajukan sukarela — [UKM Indonesia](https://ukmindonesia.id/baca-deskripsi-posts/omzet-belum-rp48-miliar-perlu-jadi-pkp); [pajak.go.id KPP Palembang](https://pajak.go.id/id/berita/adakan-kelas-pajak-kpp-palembang-seberang-ulu-kupas-tuntas-kewajiban-pkp)
- PMK 131/2024 Pasal 3: barang/jasa non-mewah dikenai 12% × DPP nilai lain 11/12 dari harga jual, penggantian, atau nilai impor, sehingga tarif efektif 11%. BKP mewah (objek PPnBM) dikenai 12% × harga jual penuh mulai 1 Februari 2025. Faktur dengan DPP 11/12 wajib memakai kode 04 (PER-03/PJ/2022 jo. PER-11/PJ/2022) — [DDTC 02-01-2025](https://news.ddtc.co.id/berita/nasional/1807950/ppn-dihitung-dengan-dpp-1112-dari-harga-jual-djp-kode-fakturnya-04); [pajak.go.id KPP Sidrap](https://www.pajak.go.id/id/berita/penyesuaian-tarif-ppn-pajak-sidrap-jelaskan-perhitungannya)
- Contoh: harga Rp12 juta, DPP Rp11 juta, PPN Rp1,32 juta — [DDTC](https://news.ddtc.co.id/berita/nasional/1808027/hitung-ppn-pakai-dpp-1112-harga-jual-perhatikan-lagi-kode-fakturnya)
- Ada masa transisi: faktur awal 2025 masih boleh mencantumkan tarif 11% — [DDTC](https://news.ddtc.co.id/berita/nasional/1808107/faktur-pajak-masih-boleh-cantumkan-tarif-ppn-11-ada-masa-transisinya). PMK 11/2025 menyelaraskan formula DPP nilai lain dan besaran tertentu di PMK lain — [DDTC](https://news.ddtc.co.id/berita/download-peraturan/1808724/aturan-nilai-lain-dan-besaran-tertentu-sebagai-dpp-ppn-unduh-di-sini)
- PMK 81/2024 (pelaksanaan Coretax) ditetapkan 14-10-2024 dan berlaku 1-1-2025. 42 PMK lama dicabut — [MUC](https://muc.co.id/id/article/pemerintah-rilis-pmk-812024-mengenai-coretax-42-aturan-lama-dicabut); [DDTC](https://news.ddtc.co.id/berita/nasional/1806618/isi-bab-ketentuan-teknis-pelaksanaan-coretax-djp-dalam-pmk-812024)
- Saat pembuatan faktur: saat penyerahan, saat menerima uang muka, atau saat menerima pembayaran termin (Pasal 382 ayat (2) PMK 81/2024). Faktur yang dibuat lebih dari 3 bulan dari saat seharusnya tidak dianggap faktur pajak (Pasal 384). Sumber ini sekunder dan perlu dicek ke teks PMK — dirangkum dari [Ortax](https://ortax.org/ini-5-hal-baru-terkait-administrasi-faktur-pajak-era-coretax) / [IZINTAX](https://izin.co.id/blog/cara-membuat-faktur-pajak-di-coretax/)
- Isi faktur era Coretax (Pasal 385 ayat (1) PMK 81/2024):
  - NIK/NPWP 16 digit dan NITKU 22 digit.
  - Nominal dibulatkan 2 desimal, tanggal berformat yyyy-mm-dd.
  - Pembeli OP tanpa NPWP diisi '0000000000000000' dengan ID "National ID".
  — [DDTC](https://news.ddtc.co.id/review/konsultasi-coretax/1810134/faktur-pajak-masukan-tidak-muncul-di-coretax-wp-op-apa-solusinya)
- Kode barang/jasa 6 digit dicantumkan per baris faktur — [DDTC](https://news.ddtc.co.id/berita/nasional/1807234/coretax-pkp-bisa-cantumkan-kode-barangjasa-6-digit-ke-faktur-pajak)
- Impor XML Coretax: sampai 1.000 faktur per file — [DDTC](https://news.ddtc.co.id/berita/nasional/1808220/coretax-diperbarui-pkp-bisa-unggah-1000-faktur-pajak-per-file-xml); [DDTC](https://news.ddtc.co.id/berita/nasional/1808242/pkp-kini-bisa-upload-1000-faktur-dalam-1-file-xml-djp-beri-imbauan)
- Cara membuat faktur DPP nilai lain di Coretax — [DDTC konsultasi](https://news.ddtc.co.id/review/konsultasi-coretax/1808042/bagaimana-cara-membuat-faktur-pajak-dengan-dpp-nilai-lain-di-coretax)
- Saluran penerbitan: Coretax, e-Faktur Client Desktop, atau H2H via PJAP. Awal 2025 DJP sempat mengizinkan kembali e-Faktur desktop karena Coretax eror — [Bisnis 20-01-2025](https://ekonomi.bisnis.com/read/20250120/259/1833080/imbas-eror-coretax-pembuatan-faktur-pajak-balik-ke-aplikasi-e-faktur). KONFLIK: satu sumber menyebut semua PKP wajib penuh Coretax pada akhir 2025 — [fiscal-requirements](https://www.fiscal-requirements.com/news/4767-indonesia-coretax-e-invoicing-mandatory-for-all-vat-registered-taxpayers-by-end-of-2025). Status per November 2026 tidak terverifikasi.

### Inferences
- Bila Indopack PKP, ERP perlu:
  - Master customer: NPWP/NIK 16 digit, NITKU 22 digit, nama dan alamat sesuai Coretax, serta tipe ID (TIN/National ID).
  - Master produk: kode barang 6 digit dan satuan.
  - Per invoice: kode transaksi (04 untuk DPP 11/12; 01 dan lainnya jika berlaku), DPP nilai lain = 11/12 × harga setelah diskon, PPN = 12% × DPP.
  - Nomor faktur dari Coretax disimpan balik ke invoice (nomor tidak dibuat ERP; NSFP lama tidak ada lagi di Coretax).
  - Ekspor XML batch.
  - Faktur uang muka/termin saat DP diterima, lalu faktur pelunasan.
  - Peringatan bila faktur belum dibuat mendekati 3 bulan.
  - Status faktur: draft / approved / diganti / batal.
- Rumus app sekarang ("DPP", "harga termasuk/belum PPN") perlu dicek. Harga termasuk PPN Rp X dengan tarif efektif 11% memberi DPP nilai lain = X × 11/12 ÷ 1,11 dan PPN = X − X/1,11. Ini perlu diuji dengan contoh DDTC.
- Pajak masukan: kreditkan hanya faktur supplier yang muncul atau di-approve di Coretax, pada masa yang sama atau paling lambat 3 masa berikutnya. Aturan 3 masa berasal dari UU PPN dan tidak diverifikasi di sini. ERP perlu menyimpan nomor faktur supplier, masa pengkreditan, dan status "sudah dikreditkan".
- Bila bukan PKP: ERP tidak boleh memungut atau mencetak PPN di invoice. Fitur PPN cukup bisa dimatikan. Pantau omzet mendekati Rp4,8 M karena di atas itu wajib PKP.

### Gaps
- Teks Pasal 382–385 PMK 81/2024 tidak dibaca langsung.
- Aturan kredit pajak masukan di PMK 81/2024 (jangka waktu, faktur yang tidak dapat dikreditkan) tidak diverifikasi.
- Status e-Faktur desktop vs Coretax wajib pada November 2026 tidak dikonfirmasi.
- Tenggat SPT Masa PPN (akhir bulan berikutnya) dan perubahan Coretax-nya tidak diverifikasi.
- Apakah kode faktur 04 tetap dipakai di Coretax 2026 atau sudah berubah tidak diverifikasi.

## 3. PPh 21 dengan TER (PP 58/2023, PMK 168/2023)

### Takeaway
Sejak 1 Januari 2024, pemberi kerja (termasuk usaha kecil) memotong PPh 21 bulanan pegawai tetap dengan TER bulanan kategori A/B/C sesuai status PTKP. Pada masa Desember (atau bulan terakhir bekerja) dihitung ulang setahun dengan tarif Pasal 17. Pegawai harian dan borongan memakai TER harian: 0% sampai Rp450.000/hari, 0,5% untuk >Rp450.000–Rp2,5 juta/hari, dan Pasal 17 di atas Rp2,5 juta/hari.

### Cited Findings
- Kategori TER: A = TK/0, TK/1, K/0; B = TK/2, TK/3, K/1, K/2; C = K/3. Dasarnya status PTKP awal tahun — [MUC](https://muc.co.id/id/article/berlaku-1-januari-2024-aturan-penggunaan-tarif-efektif-pph-21-dirilis); [DDTC](https://news.ddtc.co.id/berita/nasional/1820449/mengenal-perbedaan-ter-a-b-c-dan-ter-harian-di-penghitungan-pph-21); [pajak.com](https://www.pajak.com/pajak/cara-menentukan-kategori-ter-pascapemberlakuan-pmk-168-2023/)
- PTKP setahun: TK/0 Rp54 juta; TK/1 dan K/0 Rp58,5 juta; TK/2 dan K/1 Rp63 juta; TK/3 dan K/2 Rp67,5 juta; K/3 Rp72 juta — [MUC](https://muc.co.id/id/article/berlaku-1-januari-2024-aturan-penggunaan-tarif-efektif-pph-21-dirilis)
- Lampiran PP 58/2023 memuat 44 tarif kategori A, 40 kategori B, 41 kategori C, dan 2 tarif TER harian — [pajak.go.id](https://www.pajak.go.id/id/node/104522); [DDTC](https://news.ddtc.co.id/literasi/kelas-pajak/1808635/ketentuan-tarif-pph-pasal-21-pasca-tarif-efektif-rata-rata-ter)
- Masa Desember: penghasilan bruto setahun dikurangi biaya jabatan, iuran pensiun/JHT/JP yang dibayar pegawai, zakat, dan PTKP, lalu dikali tarif Pasal 17. PPh Desember = PPh setahun − PPh Januari–November — [pajak.go.id](https://www.pajak.go.id/id/node/104522); [DDTC](https://news.ddtc.co.id/literasi/kelas-pajak/1808635/ketentuan-tarif-pph-pasal-21-pasca-tarif-efektif-rata-rata-ter)
- Pegawai tidak tetap (harian, mingguan, borongan): TER harian 0% sampai Rp450.000/hari dan 0,5% untuk >Rp450.000–Rp2,5 juta/hari. Di atas Rp2,5 juta/hari memakai Pasal 17 (Pasal 16(2)(c) PMK 168/2023). Ada perlakuan khusus bila upah harian diakumulasi dan dibayar bulanan — [DDTC](https://news.ddtc.co.id/berita/nasional/1821744/buruh-harian-lepas-kena-pph-21-ini-ketentuan-dan-cara-hitungnya); [DDTC](https://news.ddtc.co.id/berita/nasional/1816737/penghitungan-pph-pasal-21-atas-pegawai-tidak-tetap-dengan-upah-harian); [Gadjian](https://www.gadjian.com/blog/2025/06/04/pph-21-karyawan-borongan-aturan-dan-cara-menghitungnya/); [Ortax](https://ortax.org/penghitungan-pph-21-atas-upah-tenaga-kerja-lepas)
- KONFLIK kecil: sebagian panduan menyebut aturan kumulatif bulanan Rp4,5 juta dengan pengurang PTKP untuk pegawai tidak tetap yang dibayar bulanan, dan sebagian tidak. Cek teks PMK 168/2023.

### Inferences
- Kewajiban memotong tidak bergantung pada ukuran usaha. Setiap pemberi kerja adalah pemotong PPh 21, walau hasilnya Rp0 bila gaji di bawah ambang TER. Pemberi kerja tetap wajib membuat bukti potong (BPMP bulanan; BP A1 tahunan atau saat keluar) dan lapor SPT Masa PPh 21/26 di Coretax. Detail format Coretax tidak diverifikasi, lihat Gaps.
- Kebutuhan ERP (melengkapi §14c):
  - Master karyawan: NIK 16 digit, status PTKP per 1 Januari, jenis pegawai (tetap / tidak tetap harian / borongan), tanggal masuk dan keluar.
  - Tabel TER A/B/C dan harian yang disimpan sebagai data dan bisa diperbarui.
  - Bruto bulanan = gaji pokok + tunjangan + lembur + bonus + iuran JKK/JKM/BPJS Kesehatan yang dibayar perusahaan (natura dan iuran pemberi kerja termasuk penghasilan; ini tidak diverifikasi di sini).
  - Rekonsiliasi Desember dengan Pasal 17.
  - Jurnal: Dr Beban gaji (bruto) / Cr Utang PPh 21 / Cr Utang BPJS / Cr Piutang kasbon / Cr Kas (neto). Ini sejalan dengan perbaikan G1.
  - Daftar setor bulanan dan ekspor bukti potong.

### Gaps
- Tabel TER lengkap tidak disalin. Ambil dari lampiran PP 58/2023 (peraturan.go.id).
- Format BPMP/BPA1 dan impor XML e-Bupot PPh 21 di Coretax tidak diverifikasi.
- Insentif PPh 21 DTP 2025–2026 (PMK 10/2025 untuk sektor padat karya) tidak diriset. Tidak jelas apakah KBLI kemasan plastik termasuk; kemungkinan tidak.
- Tenggat setor (tanggal 15) dan lapor (tanggal 20) era Coretax tidak diverifikasi.

## 4. PPh 23 atas jasa (mis. jasa sablon/maklon pihak ketiga)

### Takeaway
Jasa maklon (pekerjaan barang yang disubkontrakkan) adalah objek PPh 23 sebesar 2% dari bruto tanpa PPN (PMK 141/2015). Pemotongnya badan dan OP tertentu yang ditunjuk. Bila vendor jasa adalah orang pribadi, yang berlaku PPh 21, bukan PPh 23. Bila vendor UMKM memegang Suket PP 55/2022, pembeli memotong PPh final 0,5%, bukan 2%.

### Cited Findings
- Jasa maklon termasuk jasa lain objek PPh 23 (Pasal 1 ayat (6) huruf ab PMK 141/2015), didefinisikan di Pasal 2 ayat (4). Tarif 2% dari bruto tanpa PPN. Jika bahan disediakan pemberi jasa tanpa kontrak terpisah, DPP = seluruh pembayaran — [DDTC](https://news.ddtc.co.id/berita/nasional/1805077/jasa-maklon-dikenai-pph-pasal-23-begini-ketentuannya); [pajak.go.id](https://www.pajak.go.id/id/artikel/aspek-perpajakan-jasa-maklon-di-tengah-geger-gedhen-owner-skincare); [Pajakku](https://pajakku.com/artikel/mengenal-ketentuan-perpajakan-jasa-maklon)
- Vendor jasa OP dikenai PPh 21, bukan PPh 23 — [Ortax](https://ortax.org/mengenali-aspek-pajak-atas-jasa-maklon); [katadata](https://katadata.co.id/amp/ekonopedia/istilah-ekonomi/626598f51dcc3/jasa-maklon-pengertian-ciri-ciri-dan-aspek-perpajakannya/)
- Vendor UMKM dengan Suket: dipotong 0,5% final. Tanpa Suket: tarif umum PPh 23 — [DDTC](https://news.ddtc.co.id/berita/nasional/1819350/sudah-punya-suket-pp-552022-wp-masih-kena-potong-pph-pasal-23); [DDTC konsultasi](https://news.ddtc.co.id/review/konsultasi/1803421/transaksi-dengan-wajib-pajak-umkm-perlu-potong-pph)
- Banyak perusahaan tidak memotong dan vendor UMKM menyetor sendiri. DJP menyebut praktik ini tidak sesuai PMK 164/2023 — [Ortax](https://ortax.org/bertransaksi-dengan-vendor-umkm-tetap-wajib-potong-pajak-final)

### Inferences
- Dua arah yang relevan untuk Indopack:
  - (a) Indopack membeli jasa sablon/maklon. Bila Indopack badan (CV/PT), Indopack wajib memotong 2% (atau 0,5% bila vendor punya Suket). Jika vendornya OP, yang dipotong PPh 21. Bila Indopack OP, umumnya bukan pemotong PPh 23 kecuali ditunjuk (tidak diverifikasi).
  - (b) Indopack menjual. Penjualan barang (cup dan kemasan) bukan objek PPh 23. Jika ada invoice "jasa cetak/sablon" atas barang milik customer (maklon), customer badan bisa memotong 2% atau 0,5% dari pembayaran Indopack. Bukti potong itu menjadi kredit pajak atau pelunasan PPh final.
- Kebutuhan ERP:
  - Hutang/PO jasa: flag "objek PPh 23", tarif (2% / 0,5% Suket / 0%), DPP tanpa PPN.
  - Pembayaran ke vendor = tagihan − PPh dipotong. Jurnal Cr Utang PPh 23.
  - Nomor bukti potong e-Bupot Unifikasi.
  - Piutang: field "dipotong customer" dengan nomor bukti potong, supaya pelunasan piutang tidak tercatat kurang bayar.
  - Pisahkan baris barang dan jasa di invoice.

### Gaps
- Daftar resmi pemotong PPh 23 OP (ditunjuk DJP) tidak diverifikasi.
- Format e-Bupot Unifikasi di Coretax (BPPU) tidak diverifikasi.
- Apakah "jasa sablon" atas cup milik customer otomatis dianggap maklon belum pasti. Tergantung kontrak dan bahan.

## 5. BPJS Ketenagakerjaan dan Kesehatan untuk pemberi kerja kecil

### Takeaway
Iuran wajib (persen upah):
- JHT 5,7% (3,7% perusahaan + 2% pekerja).
- JP 3% (2% + 1%), dengan batas upah sekitar Rp10,5 juta/bulan (angka 2026 berbeda antar sumber).
- JKK 0,24–1,74% sesuai tingkat risiko, dibayar perusahaan.
- JKM 0,3%, dibayar perusahaan.
- BPJS Kesehatan 5% (4% perusahaan + 1% pekerja), dengan batas upah dilaporkan Rp12 juta.

### Cited Findings
- Besaran JHT, JKK, JKM, JP, JKP dari situs resmi — [BPJS Ketenagakerjaan](https://www.bpjsketenagakerjaan.go.id/artikel/18913/artikel-berapa-besaran-iuran-jht,-jkk,-jkm,-dan-jp-berapa-18913); dicek silang dengan [CNN Indonesia](https://www.cnnindonesia.com/edukasi/20250205162651-561-1194991/berapa-persen-potongan-gaji-untuk-bpjs-ketenagakerjaan-ini-rinciannya) dan [Dealls](https://dealls.com/pengembangan-karir/potongan-bpjs-ketenagakerjaan)
- Batas upah JP: BPJS TK menyebut Rp10.547.000/bulan, Dealls Rp10.547.400, KantorKu Rp10.158.000, Richify Rp9.077.600 (indikatif). KONFLIK; batas ini disesuaikan tiap tahun — [BPJS TK](https://www.bpjsketenagakerjaan.go.id/artikel/18913/artikel-berapa-besaran-iuran-jht,-jkk,-jkm,-dan-jp-berapa-18913); [KantorKu](https://kantorku.id/blog/harga-bpjs-karyawan-per-bulan); [Dealls](https://dealls.com/pengembangan-karir/potongan-bpjs-ketenagakerjaan)
- BPJS Kesehatan 5% (4% + 1%), batas upah Rp12 juta (sumber sekunder) — [KantorKu](https://kantorku.id/blog/harga-bpjs-karyawan-per-bulan); [industry.co.id](https://www.industry.co.id/read/151430/perbedaan-bpjs-kesehatan-dan-bpjs-ketenagakerjaan-panduan-lengkap-2026)
- Peserta bukan penerima upah memakai iuran nominal tetap — [BPJS TK BPU](https://www.bpjsketenagakerjaan.go.id/artikel/18963/artikel-besaran-iuran-bpjs-ketenagakerjaan-untuk-peserta-bukan-penerima-upah-bpu.bpjs)

### Inferences
- ERP perlu:
  - Per karyawan: nomor KPJ dan nomor BPJS Kesehatan, upah dasar iuran, kelas risiko JKK perusahaan.
  - Tabel tarif dan batas upah (JP, Kesehatan) yang bisa diubah tiap tahun.
  - Potongan pekerja (2% + 1% + 1%) dan beban perusahaan.
  - Utang iuran per bulan dan rekap tagihan (SIPP / EDABU).
  - Iuran perusahaan JKK, JKM, dan Kesehatan masuk bruto PPh 21.

### Gaps
- Dasar hukum terbaru (PP 44/2015 jo. perubahan; Perpres 82/2018 jo. 64/2020 untuk JKN) tidak dibuka. Iuran JKP (rekomposisi) tidak diverifikasi.
- Ambang wajib daftar untuk usaha mikro/kecil (program minimum JKK dan JKM untuk usaha mikro) tidak diverifikasi.
- Batas upah resmi JP 2026 dan BPJS Kesehatan 2026 dari bpjs-kesehatan.go.id tidak dikonfirmasi.
- Status kebijakan kelas rawat inap standar (KRIS) dan dampaknya ke iuran 2026 tidak diriset.

## 6. Pembukuan vs NPPN, retensi 10 tahun, e-Bupot

### Takeaway
OP dengan omzet < Rp4,8 M boleh memakai NPPN (cukup pencatatan) bila memberi tahu DJP dalam 3 bulan pertama tahun pajak. Jika tidak memberi tahu, OP dianggap memilih pembukuan. Badan (CV/PT) wajib pembukuan. Pengguna PPh Final 0,5% cukup pencatatan omzet (PMK 81/2024 Pasal 448–454). Dokumen dasar pembukuan/pencatatan wajib disimpan 10 tahun di Indonesia (Pasal 28 ayat (11) UU KUP).

### Cited Findings
- OP pengguna NPPN dengan bruto setahun < Rp4,8 M dikecualikan dari pembukuan dan cukup pencatatan (Pasal 448–454 PMK 81/2024). Batas dihitung dari bruto tahun sebelumnya — [DDTC](https://news.ddtc.co.id/berita/nasional/1818214/begini-ketentuan-pencatatan-untuk-tujuan-perpajakan); [DDTC](https://news.ddtc.co.id/berita/nasional/1812920/3-pihak-ini-boleh-tak-lakukan-pembukuan-tapi-wajib-pencatatan)
- Pemberitahuan NPPN disampaikan dalam 3 bulan pertama tahun pajak. Jika tidak, WP dianggap memilih pembukuan dan wajib melampirkan laporan keuangan — [IKPI](https://ikpi.or.id/tak-sampaikan-nppn-wajib-pajak-op-usaha-wajib-pembukuan-dan-lampirkan-laporan-keuangan/); [pajak.go.id](https://www.pajak.go.id/en/node/108343); [Pajakku](https://pajakku.com/artikel/nppn-syarat-besaran-hingga-cara-hitung)
- Retensi: buku, catatan, dan dokumen dasar disimpan 10 tahun di Indonesia (Pasal 28 ayat (11) UU KUP) — [DDTC](https://news.ddtc.co.id/kewajiban-pembukuan-dan-pencatatan-16241); [MUC](https://muc.co.id/id/article/hitung-pajak-tidak-semua-pengusaha-wajib-siapkan-laporan-keuangan)
- WP yang sudah menyelenggarakan pembukuan tidak dapat kembali ke NPPN (perlu diverifikasi) — [IKPI](https://ikpi.or.id/tak-sampaikan-nppn-wajib-pajak-op-usaha-wajib-pembukuan-dan-lampirkan-laporan-keuangan/)
- PP 20/2026: WP yang sudah memilih tarif umum (pembukuan) tidak bisa kembali ke 0,5% — [Klikpajak](https://klikpajak.id/blog/pajak-umkm-pph-final/)

### Inferences
- ERP Indopack sudah membuat jurnal double-entry, jadi sudah melebihi syarat pencatatan. Yang perlu ditambah:
  - Kunci periode (lock) setelah lapor.
  - Larangan hapus fisik transaksi lebih dari 10 tahun; arsip foto nota dan faktur juga ikut disimpan.
  - Ekspor laporan per tahun pajak (laba rugi, neraca, daftar omzet bulanan, rekap PPN, rekap PPh 21/23).
  - Jejak audit (siapa mengubah apa).
- Kebijakan hapus data uji/backup harus menjamin data produksi tetap tersedia 10 tahun. Backup terenkripsi yang ada sudah membantu; tambahkan uji restore.
- e-Bupot (PPh 21 BPMP/A1 dan PPh 23 BPPU unifikasi) dibuat di Coretax. ERP cukup menyiapkan data dan ekspor XML/Excel sesuai template Coretax. Template tidak diverifikasi.

### Gaps
- Template impor XML e-Bupot Coretax dan e-Faktur (skema kolom) tidak diambil. Unduh dari pajak.go.id/Coretax.
- Ayat Pasal 28 KUP (ayat (11)) hanya dikonfirmasi sumber sekunder.
- Kewajiban pencatatan khusus pengguna 0,5% setelah PP 20/2026 (PMK pelaksana baru) tidak ditemukan.
