# Fundamental akuntansi untuk ERP Indopack (GudangKu): verifikasi pilihan desain

Konteks app: `docs/AUDIT_INTEGRASI_ODOO_2026-11.md` bagian 11-14. Jurnal disusun ulang dari data sumber (`_rencanaJurnalSemua`), lalu dibandingkan dengan jurnal yang ada. Jurnal yang berubah dibalik dan diposting ulang. Periode tertutup digeser ke sesudah tanggal kunci. Pendapatan dan piutang diakui saat kirim (surat jalan). Akun kliring 2150 = "Pembelian belum ditagih". Persediaan FIFO per batch, ongkir dibagi rata per pcs. Temuan terbuka: A1 (nota kredit retur memakai modal FIFO + ongkir), A2 (dua Neraca), L2 (dashboard memakai tanggal disetujui), G1 (gaji bruto + kas masuk kasbon palsu).

Catatan kualitas sumber: teks resmi PSAK/SAK EMKM/SAK EP dari IAI tidak bisa diambil (dokumen berbayar/PDF terkunci). Sumber yang dipakai: teks resmi IFRS for SMEs Section 13 (dasar adopsi SAK EP), teks UU KUP Pasal 28, dokumentasi resmi Odoo dan ERPNext, ditambah jurnal kampus dan blog akuntansi Indonesia (sumber sekunder).

## 1. Standar yang berlaku untuk Indopack (SAK EMKM / SAK EP / PSAK)

### Takeaway
SAK EP menggantikan SAK ETAP sejak 1 Januari 2025. SAK EP diadopsi dari IFRS for SMEs. Indopack sebagai UMKM tanpa akuntabilitas publik kemungkinan boleh memakai SAK EMKM (paling sederhana) atau SAK EP. PSAK penuh (PSAK 14, PSAK 72) tidak wajib, tapi prinsipnya sama dan dipakai sebagai acuan.

### Cited Findings
- SAK EP berlaku efektif 1 Januari 2025 menggantikan SAK ETAP; disahkan DSAK IAI 30 Juni 2021; penerapan dini boleh — [DDTC kamus SAK EP](https://news.ddtc.co.id/literasi/kamus/1803456/apa-itu-standar-akuntansi-keuangan-entitas-privat-sak-ep); [Fortune IDN](https://www.fortuneidn.com/finance/eko-wahyudi/perbarindo-minta-ojk-tunda-ketentuan-sak-ep-untuk-bpr); [jurnal.id SAK EP](https://www.jurnal.id/id/blog/sak-ep/)
- SAK EP hasil adopsi IFRS for SMEs; 35 bab (SAK ETAP 30 bab) — [DDTC kamus SAK EP](https://news.ddtc.co.id/literasi/kamus/1803456/apa-itu-standar-akuntansi-keuangan-entitas-privat-sak-ep); [jurnal.id SAK EP](https://www.jurnal.id/id/blog/sak-ep/)
- Entitas yang sebelumnya memakai SAK ETAP tidak boleh "turun kelas" ke SAK EMKM saat transisi ke SAK EP — [DDTC berita](https://news.ddtc.co.id/berita/nasional/1802565/sak-ep-bakal-gantikan-sak-etap-tak-boleh-turun-kelas-pakai-sak-emkm)
- Persediaan di SAK EP diatur di Bab 13 — [jurnal Poliban](https://ejurnal.poliban.ac.id/index.php/intekna/article/download/2393/1536/5260)

### Inferences
- Kalau Indopack belum pernah memakai SAK ETAP dan memenuhi kriteria UMKM, SAK EMKM masih pilihan sah. Kalau nanti butuh laporan untuk bank/investor, SAK EP lebih aman.
- Desain app yang mengikuti Odoo/ERPNext (berbasis IFRS) cocok dengan SAK EP dan tidak melanggar SAK EMKM.

### Gaps
- Kriteria persis siapa yang boleh memakai SAK EMKM (batas aset/omzet UU UMKM / PP 7/2021) tidak diverifikasi di sesi ini.
- Status permintaan penundaan SAK EP (diajukan asosiasi BPR Januari 2024) tidak dikonfirmasi; tidak relevan langsung untuk Indopack.

## 2. Pengakuan pendapatan saat kirim (surat jalan) dan uang muka (DP)

### Takeaway
Benar. Di PSAK 72 / IFRS 15, pendapatan diakui saat pengendalian barang beralih ke pelanggan, umumnya saat barang diserahkan, bukan saat invoice disetujui atau DP diterima. DP dicatat sebagai liabilitas kontrak ("uang muka pelanggan") sampai barang dikirim. Jurnal app sudah benar; Neraca Excel/Dashboard (A2) dan grafik penjualan (L2) yang memakai tanggal disetujui tidak sesuai prinsip ini.

### Cited Findings
- PSAK 72 mereklasifikasi uang muka pelanggan menjadi liabilitas kontrak; Dr Kas / Cr Liabilitas kontrak saat DP, dilepas ke pendapatan saat barang diserahkan — [ejournal Pelita Indonesia (BILANCIA)](https://ejournal.pelitaindonesia.ac.id/ojs32/index.php/BILANCIA/article/view/1392); [jurnal.id PSAK 72](https://www.jurnal.id/id/blog/psak-72/)
- Penjualan barang: pendapatan diakui saat barang diserahkan, bukan saat uang muka diterima — [jurnal.id pengakuan pendapatan](https://www.jurnal.id/id/blog/pengakuan-pendapatan-dalam-akuntansi/); [LMS Spada Kemdikbud, materi Pendapatan dari Kontrak dengan Pelanggan](https://lmsspada.kemdikbud.go.id/pluginfile.php/644010/mod_resource/content/1/Minggu%2012-Pendapatan%20dari%20Kontrak%20dengan%20Pelanggan.pdf)
- PSAK 72 diadopsi dari IFRS 15, model lima langkah; disahkan 26 Juli 2017, efektif 1 Januari 2020 — [jurnal.id PSAK 72](https://www.jurnal.id/id/blog/psak-72/); [DDTC PSAK 72 dan pajak](https://news.ddtc.co.id/pengaruh-penerapan-psak-72-terhadap-perpajakan-17279)
- IFRS 15.106: liabilitas kontrak diakui bila pembayaran pelanggan diterima sebelum kewajiban pelaksanaan dipenuhi — [ifrscommunity.com (via search snippet; halaman 403 saat diambil)](https://ifrscommunity.com/knowledge-base/ifrs-15-contract-assets-and-contract-liabilities/); [KPMG IFRS 15 handbook](https://assets.kpmg.com/content/dam/kpmg/be/pdf/IFRS-15-isg-handbook-revenue-update.pdf)
- KPMG: bila kontrak belum memenuhi kriteria Step 1, uang yang diterima dicatat sebagai deposit (liabilitas) — [KPMG handbook 2022](https://assets.kpmg.com/content/dam/kpmgsites/ee/pdf/ifrs/handbook-revenue2022.pdf.coredownload.inline.pdf)
- IFRS for SMEs 13.20: saat persediaan dijual, nilai tercatatnya diakui sebagai beban di periode yang sama dengan pengakuan pendapatan (matching HPP dengan pendapatan) — [IFRS Foundation, Module 13 (2026)](https://www.ifrs.org/content/dam/ifrs/supporting-implementation/smes/2026-modules/module-13.pdf)

### Inferences
- Jurnal yang benar:
  - DP diterima: Dr Kas/Bank / Cr Uang Muka Pelanggan (liabilitas).
  - Surat jalan (kirim): Dr Piutang Usaha (sisa) + Dr Uang Muka Pelanggan (DP) / Cr Penjualan / Cr PPN Keluaran; dan Dr HPP / Cr Persediaan (13.20).
  - Pelunasan: Dr Kas / Cr Piutang Usaha.
- Invoice disetujui tanpa kirim = belum ada piutang. Neraca Excel/Dashboard (A2) yang menghitung piutang dari semua invoice disetujui melanggar prinsip ini. Perbaiki dengan membaca Neraca dari jurnal.
- Kalau barang dikirim lewat ekspedisi, titik "pengendalian beralih" tergantung syarat serah (diambil pelanggan / franco gudang pelanggan). Untuk B2B kecil, tanggal surat jalan cukup sebagai pendekatan, asal konsisten.
- Barang jadi custom (cetak logo pelanggan) yang ditahan di gudang atas permintaan pelanggan = kasus bill-and-hold; tetap belum diakui sebagai pendapatan kecuali kriteria bill-and-hold terpenuhi (KPMG handbook bagian 5.7).
- PPN: saat terutang PPN (penyerahan atau pembayaran di muka) adalah aturan pajak terpisah dari pengakuan pendapatan akuntansi. DP bisa memicu faktur pajak DP walau pendapatan belum diakui.

### Gaps
- Teks resmi PSAK 72 paragraf 38 (indikator perpindahan pengendalian) tidak berhasil diambil. Isi bill-and-hold KPMG 5.7 tidak dibaca.
- Aturan PPN atas uang muka (saat terutang PPN) tidak diverifikasi dengan sumber DJP di sesi ini.
- Ketentuan pendapatan di SAK EMKM (bab pendapatan) tidak ditemukan teksnya.

## 3. Persediaan: FIFO, ongkir masuk biaya perolehan, cara bagi ongkir

### Takeaway
FIFO boleh (PSAK 14, SAK EP Bab 13, SAK EMKM); LIFO dilarang. Ongkir pembelian (freight-in) wajib masuk biaya perolehan persediaan; ongkir penjualan = beban. Standar tidak mengatur cara bagi ongkir antar barang dalam satu kiriman; yang diminta hanya "rasional dan konsisten". Bagi menurut nilai (Odoo `by_current_cost_price`, ERPNext "Amount") dan menurut qty sama-sama diterima. Cup dan tutup harga beda: menurut nilai lebih adil daripada rata per pcs.

### Cited Findings
- IFRS for SMEs 13.6: biaya pembelian = harga beli, bea masuk dan pajak yang tidak dapat dikreditkan, transport, handling, biaya lain yang langsung diatribusikan; diskon dagang dan rabat dikurangkan — [IFRS Foundation Module 13](https://www.ifrs.org/content/dam/ifrs/supporting-implementation/smes/2026-modules/module-13.pdf)
- Contoh kasus Module 13: freight ke gudang bahan baku masuk biaya pembelian; pajak yang dapat dikreditkan (seperti PPN Masukan) tidak masuk biaya persediaan — [IFRS Foundation Module 13](https://www.ifrs.org/content/dam/ifrs/supporting-implementation/smes/2026-modules/module-13.pdf)
- PSAK 14: biaya pengangkutan dan handling termasuk biaya pembelian; perusahaan yang tidak memasukkan biaya angkut dianggap menyimpang dari standar — [jurnal UNIPMA](https://e-journal.unipma.ac.id/index.php/inventory/article/download/4715/2231); [jurnal UNIMA](https://ejurnal.unima.ac.id/index.php/jaim/article/download/1012/525/2831)
- Freight-in dikapitalisasi ke persediaan di GAAP maupun IFRS — [Cleverence](https://www.cleverence.com/articles/for-business/purchased-inventory-on-account-journal-entry-5832/)
- IFRS for SMEs 13.18: FIFO atau rata-rata tertimbang; rumus yang sama untuk persediaan yang sifat dan kegunaannya sama; LIFO tidak diperbolehkan — [IFRS Foundation Module 13](https://www.ifrs.org/content/dam/ifrs/supporting-implementation/smes/2026-modules/module-13.pdf)
- PSAK 14 revisi 2008 (efektif 1 Januari 2009) tidak lagi memperkenankan LIFO — [jurnal UNIPMA](https://e-journal.unipma.ac.id/index.php/inventory/article/download/4715/2231); [jurnal.id FIFO/LIFO/average](https://www.jurnal.id/id/blog/perbedaan-metode-persediaan-fifo-lifo-dan-average/)
- SAK EMKM: persediaan diukur biaya perolehan dengan FIFO atau rata-rata tertimbang; biaya perolehan mencakup pembelian, konversi, dan biaya lain — [jurnal Poliban](https://ejurnal.poliban.ac.id/index.php/intekna/article/download/2393/1536/5260); [Jurnal Bakti Cendana UNIMOR](https://jurnal.unimor.ac.id/index.php/BC/article/view/4939)
- IFRS for SMEs 13.10: biaya bersama dialokasikan "on a rational and consistent basis", misalnya menurut nilai jual relatif (untuk produk bersama) — [IFRS Foundation Module 13](https://www.ifrs.org/content/dam/ifrs/supporting-implementation/smes/2026-modules/module-13.pdf)
- 13.13: biaya penyimpanan, overhead administrasi, dan pemborosan abnormal tidak masuk biaya persediaan — [IFRS Foundation Module 13](https://www.ifrs.org/content/dam/ifrs/supporting-implementation/smes/2026-modules/module-13.pdf)
- Odoo landed cost split: equal, by quantity, by current cost, by weight, by volume; ERPNext Landed Cost Voucher: Qty, Amount, atau manual — [AUDIT dokumen bagian 13 no. 9 (source Odoo 17 / ERPNext v15)](file:///C:/src/gudangku_flutter/docs/AUDIT_INTEGRASI_ODOO_2026-11.md); [Cleverence landed cost Odoo](https://www.cleverence.com/articles/landed-cost-odoo-4927/)

### Inferences
- App sudah sesuai: FIFO per batch + ongkir dikapitalisasi. Masalah P1 (ongkir dobel ke Persediaan) adalah bug, bukan masalah standar.
- Pembagian rata per pcs antara cup (mahal) dan tutup (murah) sah tapi menggeser modal dari cup ke tutup. Saran audit butir 23 (bagi menurut nilai barang) sejalan dengan "rasional dan konsisten" dan tidak butuh data berat. Pilih satu cara dan pakai konsisten.
- PPN Masukan (PKP) tidak boleh masuk modal persediaan. Kalau owner tidak PKP, PPN atas pembelian menjadi bagian biaya perolehan.
- Gap tersisa vs standar: belum ada uji nilai realisasi bersih (NRV, penurunan nilai persediaan rusak/lambat laku; IFRS for SMEs 13.19 merujuk Section 27).

### Gaps
- Teks resmi PSAK 14 paragraf 11 (biaya pembelian) tidak diambil langsung; diwakili IFRS for SMEs 13.6 dan jurnal kampus.
- Tidak ada sumber yang menyatakan cara bagi ongkir mana yang "direkomendasikan"; standar diam soal ini.

## 4. Retur pembelian: nota kredit di harga faktur, ongkir tidak kembali jadi beban

### Takeaway
Temuan A1 benar. Persediaan keluar dinilai sebesar nilai tercatat (layer FIFO = harga + ongkir), sedangkan pengurang hutang (nota kredit supplier) = harga di tagihan supplier. Selisih (ongkir yang tidak dikembalikan) dibebankan. Odoo melakukan hal yang sama dengan akun Price Difference. Tidak ada standar yang menulis contoh persis ini; dasarnya: hutang hanya berkurang sebesar yang disetujui supplier, dan ongkir yang tertanam pada barang yang sudah keluar bukan lagi aset.

### Cited Findings
- Odoo: barang retur ke vendor keluar dari persediaan di nilai internal (contoh: dinilai $12), refund vendor di harga beli asli ($10); "The missing $2 is accounted for in the Price Difference Account" (akun beban di kategori produk) — [Odoo 17 docs, Average price on returned goods](https://www.odoo.com/documentation/17.0/applications/finance/accounting/get_started/avg_price_valuation.html); [Odoo 19 docs](https://www.odoo.com/documentation/19.0/applications/finance/accounting/get_started/avg_price_valuation.html)
- Praktik umum: freight yang dikapitalisasi dikurangi proporsional saat barang dikembalikan ke supplier — [Cleverence inventory returns](https://www.cleverence.com/amp/articles/for-business/inventory-returns-accounting-5842/)
- Retur dan potongan pembelian memengaruhi harga pokok persediaan — [jurnal UNIPMA](https://e-journal.unipma.ac.id/index.php/inventory/article/download/4715/2231)
- Odoo punya bug terkait refund price difference (valuasi tidak kembali setelah bill beda harga lalu refund), jadi implementasi Odoo bukan bukti sempurna — [Odoo mergebot PR 126536](https://mergebot.odoo.com/odoo/odoo/pull/126536)

### Inferences
Contoh: 100 pcs retur, harga Rp1.000 + ongkir Rp50/pcs, modal FIFO Rp1.050/pcs.
- Retur sesudah faktur supplier (hutang sudah ada):
  - Dr Hutang Usaha 100.000 / Dr Beban ongkir pembelian (atau Kerugian retur) 5.000 / Cr Persediaan 105.000.
  - Kalau PKP dan faktur ada PPN: tambah Cr PPN Masukan 11.000 dan Dr Hutang 11.000 (nota retur), sehingga hutang turun 111.000.
- Retur sebelum faktur supplier (barang sudah diterima, belum ditagih):
  - Dr Pembelian belum ditagih (2150) 100.000 / Dr Beban ongkir 5.000 / Cr Persediaan 105.000.
  - Faktur supplier lalu hanya untuk qty bersih (900 pcs): Dr 2150 900.000 / Cr Hutang 900.000. Kliring kembali nol.
- Kalau supplier setuju menanggung ongkir (nota kredit termasuk ongkir), baru pengurang hutang = 105.000. Ini perlu ditandai per retur, bukan default.
- Ongkir kirim balik ke supplier yang dibayar Indopack = beban (bukan persediaan), karena barangnya keluar.
- Angka di uji app (hutang Rp895.000, benar Rp900.000; laba lebih Rp5.000) cocok dengan logika ini.

### Gaps
- Tidak ditemukan paragraf PSAK 14 / SAK EP yang secara eksplisit mengatur ongkir atas barang yang diretur. Kesimpulan di atas adalah penerapan prinsip (biaya perolehan + derecognition + hutang sebesar kewajiban nyata), dikuatkan oleh praktik Odoo.
- Aturan nota retur PPN (dokumen pengurang PPN Masukan) tidak diverifikasi dengan sumber DJP.

## 5. Akun kliring GRNI / "Pembelian belum ditagih" dan selisih harga faktur

### Takeaway
Standar industri. Penerimaan barang: Dr Persediaan / Cr GRNI. Faktur: Dr GRNI / Cr Hutang. Saldo GRNI = barang diterima yang belum ditagih. Kalau harga faktur beda: selisih untuk barang yang masih di stok ke nilai persediaan; untuk yang sudah terjual ke HPP (Odoo `_apply_price_difference`). Akun 2150 app sesuai pola ini.

### Cited Findings
- ERPNext: Purchase Receipt Dr Stock In Hand / Cr Stock Received But Not Billed; Purchase Invoice Dr SRBNB / Cr Accounts Payable; saldo tersisa = barang diterima belum ditagih — [ERPNext docs SRBNB](https://docs.frappe.io/erpnext/stock-received-but-not-billed); [ERPNext purchase cycle ledger impact](https://docs.frappe.io/erpnext/purchase-cycle-ledger-impact)
- ERPNext: biaya kategori "Valuation" dibukukan sebagai beban negatif di akun pajak/biaya supaya tidak dobel — [ERPNext docs SRBNB](https://docs.frappe.io/erpnext/stock-received-but-not-billed)
- Odoo: selisih harga faktur vs standar ke Price Difference account kategori produk; landed cost menambah nilai penerimaan — [Odoo docs avg price valuation](https://www.odoo.com/documentation/master/applications/finance/accounting/get_started/avg_price_valuation.html); [Odoo forum PPV](https://odoo.com/forum/help-1/does-odoo-support-ppv-where-is-it-setup-price-difference-account-or-ppv-89969)
- Odoo `_apply_price_difference` (stok tersisa ke nilai batch, sudah terjual ke HPP) dan ERPNext repost ledger saat setelan "set landed cost based on purchase invoice rate" aktif — [AUDIT dokumen bagian 13 no. 7, source Odoo 17 `purchase_stock/account_move_line.py` dan ERPNext v15](file:///C:/src/gudangku_flutter/docs/AUDIT_INTEGRASI_ODOO_2026-11.md)
- Selisih kurs antara receipt dan invoice dapat membuat SRBNB tidak nol — [Frappe forum](https://discuss.frappe.io/t/incorrect-stock-valuation-due-to-mismatch-in-purchase-invoice-and-purchase-receipt/162727)

### Inferences
- Ongkir dari pihak ketiga (ekspedisi, bukan supplier) yang dikapitalisasi: Dr Persediaan / Cr 2150 saat terima; kas ongkir dibayar Dr 2150 / Cr Kas. Bug P1 (kas ongkir didebit ke Persediaan lagi) melanggar pola ini; perbaikan audit (debit ke 2150) benar.
- Cek bulanan yang sederhana: saldo 2150 harus = nilai PO diterima yang belum difaktur. Saldo tua di 2150 = faktur belum masuk atau selisih yang belum diselesaikan.
- Selisih harga faktur per barang (butir 6 audit) sesuai standar. Selisih gabungan saja (P4) membuat nilai persediaan per batch tidak akurat, tapi total jurnal tetap seimbang.

### Gaps
- Tidak ada sumber Indonesia (SAK) yang mengatur akun GRNI; ini praktik sistem, bukan ketentuan standar.

## 6. Jurnal disusun ulang dari data sumber vs jurnal terposting tidak dapat diubah; tutup buku

### Takeaway
Praktik ERP standar (Odoo, ERPNext): jurnal terposting tidak diedit; koreksi lewat jurnal balik + jurnal baru; periode dikunci. UU KUP mewajibkan pembukuan dengan iktikad baik, mencerminkan keadaan sebenarnya, dan disimpan 10 tahun termasuk yang elektronik. Desain app (susun ulang, lalu balik + posting ulang, geser ke sesudah tanggal kunci) memenuhi bentuk jejak audit selama jurnal lama tidak pernah dihapus dan data sumber periode tertutup tidak bisa diedit diam-diam. Risiko utama: data sumber periode lama masih bisa diubah, sehingga laporan yang sudah diserahkan (SPT) tidak bisa direproduksi.

### Cited Findings
- UU KUP Pasal 28(3): pembukuan diselenggarakan dengan iktikad baik dan mencerminkan keadaan atau kegiatan usaha yang sebenarnya — [pasal.id UU 28/2007 Pasal 28](https://pasal.id/peraturan/uu/uu-no-28-tahun-2007/pasal-28); [UNIKOM bab pembukuan](https://repository.unikom.ac.id/52218/1/BAB%209%20%20%20PEMBUKUAN%20DAN%20PENCATATAN.doc)
- Pasal 28(5): taat asas, stelsel akrual atau kas; perubahan metode/tahun buku butuh persetujuan DJP — [pasal.id](https://pasal.id/peraturan/uu/uu-no-28-tahun-2007/pasal-28); [pajak.com stelsel akrual dan kas](https://www.pajak.com/komunitas/opini-pajak/stelsel-akrual-dan-stelsel-kas-dalam-perpajakan/)
- Pasal 28(7): pembukuan minimal mencatat harta, kewajiban, modal, penghasilan, biaya, penjualan, dan pembelian — [pasal.id](https://pasal.id/peraturan/uu/uu-no-28-tahun-2007/pasal-28)
- Pasal 28(11): buku, catatan, dokumen dasar pembukuan, termasuk hasil pengolahan data dari pembukuan yang dikelola secara elektronik atau program aplikasi on-line, wajib disimpan 10 tahun di Indonesia — [pasal.id](https://pasal.id/peraturan/uu/uu-no-28-tahun-2007/pasal-28); [DDTC alasan dokumen disimpan 10 tahun](https://news.ddtc.co.id/berita/nasional/1805429/alasan-dokumen-dasar-pembukuan-wajib-disimpan-selama-10-tahun)
- Tidak menyimpan buku/dokumen dasar pembukuan dapat dipidana (Pasal 39) dan memicu pemeriksaan bukti permulaan — [DDTC simpan dokumen](https://news.ddtc.co.id/berita/nasional/1802370/djp-ingatkan-wp-untuk-simpan-dokumen-pembukuan-ternyata-ini-alasannya); [DDTC pemeriksaan bukper](https://news.ddtc.co.id/berita/nasional/1798968/tak-simpan-buku-dan-catatan-ini-wp-bisa-kena-pemeriksaan-bukper)
- Odoo: hash SHA-256 berantai per entri terposting; setelah aktif, entri terposting tidak bisa diedit — [Odoo docs Data inalterability](https://www.odoo.com/documentation/master/applications/finance/accounting/reporting/data_inalterability.html); [Odoo 17 docs (nl)](https://www.odoo.com/documentation/17.0/nl/applications/finance/accounting/reporting/data_inalterability.html)
- Odoo: koreksi entri terposting dengan Reverse Entry (pilih tanggal balik); invoice di periode terkunci dikoreksi dengan credit note; entri secured dikoreksi dengan jurnal balik lalu jurnal benar — [Cybrosys Odoo 16 book](https://cybrosys.com/odoo/odoo-books/odoo-book-v16/accounting/journal-entries); [Odoo 18 lock dates FAQ (forum)](https://www.odoo.com/forum/help-1/odoo-18-lock-dates-frequently-asked-questions-263564); [Cybrosys Odoo 19 secure entries](https://www.cybrosys.com/odoo/odoo-books/odoo-19-accounting/accounting-features-and-tools/secure-entries/)
- ERPNext: `acc_frozen_upto` dan Period Closing Voucher menolak posting di tanggal ≤ tanggal tutup — [AUDIT dokumen bagian 13 no. 12, source ERPNext v15](file:///C:/src/gudangku_flutter/docs/AUDIT_INTEGRASI_ODOO_2026-11.md)
- ERPNext repost ledger ke depan bila rate faktur mengubah nilai penerimaan (jadi ERP besar pun menghitung ulang, tapi lewat dokumen dan dalam periode terbuka) — [AUDIT dokumen bagian 13 no. 7](file:///C:/src/gudangku_flutter/docs/AUDIT_INTEGRASI_ODOO_2026-11.md)

### Inferences
- "Susun ulang dari data" sendiri tidak melanggar standar; ERPNext juga repost. Yang wajib: (a) jurnal lama tidak dihapus/diedit, hanya dibalik; (b) periode tertutup tidak berubah; (c) ada jejak siapa mengubah data sumber dan kapan.
- Celah app: koreksi ke data sumber di periode tertutup otomatis jadi jurnal di periode berikutnya. Ini benar secara jurnal, tapi data sumber (invoice lama) ikut berubah, sehingga dokumen dasar pembukuan tidak lagi sama dengan yang dulu. Untuk Pasal 28(3) dan (11), lebih aman: kunci edit dokumen sumber bertanggal ≤ tanggal kunci; koreksi lewat dokumen baru (nota kredit, retur, penyesuaian).
- A1 (posting hanya di HP Owner, tanpa tanda "terakhir diposting") dan A5 (jurnal HP beda dengan cloud) adalah risiko kelengkapan, bukan risiko standar; tetap perlu diperbaiki karena laporan bisa tertinggal.
- Backup 10 tahun: data Firestore + backup terenkripsi harus disimpan minimal 10 tahun; hapus data uji tidak boleh menyentuh data nyata.
- Tutup buku bulanan sederhana: tanggal kunci per bulan setelah rekonsiliasi kas/bank dan cek konsistensi hijau.

### Gaps
- Tidak ditemukan aturan DJP/IAI yang secara eksplisit mewajibkan jurnal "immutable" atau hash; kewajiban yang ada bersifat umum (iktikad baik, keadaan sebenarnya, simpan 10 tahun).
- Teks konsolidasi Pasal 28 sesudah UU 16/2009, UU HPP 7/2021, dan UU Cipta Kerja tidak dicek; nomor ayat bisa bergeser.
- Aturan PMK tentang pembukuan elektronik/penyimpanan di luar negeri (server cloud Firestore di luar Indonesia vs "disimpan di Indonesia") tidak diteliti; ini perlu cek ke konsultan pajak.

## 7. Modal pemilik, prive, saldo awal

### Takeaway
Prive = pengambilan pemilik, pengurang ekuitas (kontra ekuitas), bukan beban laba rugi. Saldo prive ditutup ke modal di akhir periode. Neraca Excel/Dashboard app yang tidak mengurangkan prive dari modal (A2) salah. Saldo awal sebaiknya dimasukkan sebagai satu jurnal pembukaan bertanggal awal pemakaian, dengan selisih ke Modal / Saldo laba awal.

### Cited Findings
- Prive tidak dicatat di laba rugi; pengurang ekuitas pemilik; akun kontra ekuitas — [jurnal.id ekuitas pemilik](https://www.jurnal.id/id/blog/ekuitas-pemilik/); [Accurate prive](https://accurate.id/akuntansi/prive-adalah-berikut-pengertian-lengkap-dan-karakteristik-akun-prive-dalam-akuntansi/)
- Jurnal prive: Dr Prive / Cr Kas; kas dan modal sama-sama turun — [jurnal.id contoh prive](https://www.jurnal.id/id/blog/contoh-prive-dalam-akuntansi); [Ruangguru contoh soal](https://roboguru.ruangguru.com/question/pemilik-perusahaan-mengambil-kas-perusahaan-sebesar-rp1-500-000-00-untuk-keperluan_M6NdKsrsrip)
- Prive akun sementara, ditutup ke modal di akhir periode — [Majoo prive](https://majoo.id/solusi/detail/prive-adalah); [Pegadaian prive](https://pegadaian.co.id/artikel/keuangan/prive-adalah)
- Prive (pengambilan pribadi) bukan biaya pengurang penghasilan pajak — [OnlinePajak mengenal prive](https://www.online-pajak.com/pajak/mengenal-prive/)

### Inferences
- Pemakaian barang dagang untuk pribadi juga prive: Dr Prive / Cr Persediaan (di nilai modal).
- Untuk PT, istilah prive tidak tepat; pengambilan pemegang saham = dividen atau piutang pemegang saham. Perlu tahu bentuk badan usaha Indopack (perorangan/CV/PT).
- Saldo awal: kas, piutang per invoice, persediaan per batch, hutang per faktur, aset tetap (harga perolehan − akumulasi penyusutan); sisa = Modal / Saldo laba. Piutang dan hutang awal harus per dokumen supaya pelunasan bisa dicocokkan.
- Laba ditahan sebagai "angka sisa" supaya neraca seimbang (A2) menyembunyikan kesalahan; modal harus dari jurnal.

### Gaps
- Sumber prive semua blog/sekunder; teks SAK EMKM bab ekuitas tidak ditemukan.
- Tidak ditemukan sumber khusus tentang praktik jurnal saldo awal UMKM; poin di atas adalah inferensi dari praktik ERP umum.

## 8. Gap fundamental lain yang umum di ERP kecil

### Takeaway
Gap yang relevan untuk Indopack: rekonsiliasi bank (G1 membuat buku kas tidak cocok dengan rekening koran), cadangan piutang tak tertagih, penurunan nilai persediaan (NRV), akrual beban (listrik, gaji yang belum dibayar), penyusutan (sudah ada `jurnalPenyusutan`), dan pajak (PPh 21, PPh 23, PPh Final 0,5%).

### Cited Findings
- Pasal 28(5): pembukuan boleh stelsel akrual atau kas, tapi harus taat asas — [pasal.id](https://pasal.id/peraturan/uu/uu-no-28-tahun-2007/pasal-28); [DDTC stelsel akrual dan kas](https://news.ddtc.co.id/apa-itu-stelsel-akrual-dan-stelsel-kas-30557)
- Stelsel akrual: penghasilan diakui saat diperoleh, biaya saat terutang — [DDTC stelsel](https://news.ddtc.co.id/apa-itu-stelsel-akrual-dan-stelsel-kas-30557); [pajak.com](https://www.pajak.com/komunitas/opini-pajak/stelsel-akrual-dan-stelsel-kas-dalam-perpajakan/)
- Penurunan nilai persediaan (Section 27 lewat 13.19) wajib dinilai — [IFRS Foundation Module 13](https://www.ifrs.org/content/dam/ifrs/supporting-implementation/smes/2026-modules/module-13.pdf)
- ERPNext "Stock and Account Value Comparison" mencocokkan nilai stok vs akun per dokumen — [AUDIT dokumen bagian 13 no. 11](file:///C:/src/gudangku_flutter/docs/AUDIT_INTEGRASI_ODOO_2026-11.md)

### Inferences
- Rekonsiliasi bank: tiap transaksi kas di app harus punya pasangan di rekening koran. Gaji: Dr Beban gaji (bruto) / Cr Bank (bersih) / Cr Piutang kasbon (G1 audit). Tanpa ini rekonsiliasi gagal.
- Cadangan piutang: untuk SAK EP, piutang ragu-ragu perlu penurunan nilai; untuk usaha kecil cukup aturan umur piutang (mis. > 90 hari dinilai satu per satu) dan jurnal Dr Beban kerugian piutang / Cr Cadangan. Untuk pajak, penghapusan piutang hanya boleh dibiayakan dengan syarat tertentu.
- Akrual: beban yang sudah terjadi tapi belum dibayar di akhir bulan (listrik, ongkir belum ditagih, gaji) perlu jurnal penyesuaian supaya Laba Rugi bulanan akurat; app yang mencatat beban saat kas keluar = stelsel kas untuk beban.
- Persediaan rusak/reject: biaya reject normal boleh masuk HPP; reject abnormal = beban (13.13).
- Satu sumber laba: L1/L2/H6 (empat rumus laba) bertentangan dengan matching (13.20). Laporan manajemen boleh beda, asal diberi label dan ada tabel jembatan ke Laba Rugi.

### Gaps
- Sumber spesifik SAK EMKM tentang penyusutan, cadangan piutang, dan akrual tidak ditemukan di sesi ini (budget pencarian habis).
- Ketentuan pajak penghapusan piutang (Pasal 6 ayat 1 huruf h UU PPh) dan PPh Final 0,5% (PP 55/2022) tidak diverifikasi.
- Tidak diverifikasi apakah app sudah punya rekonsiliasi bank; dari audit hanya terlihat buku kas.
