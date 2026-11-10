# Audit Integrasi, HPP, PO, dan Perbandingan Odoo — Indopack Lestari

Tanggal: 9 November 2026 · Repo `C:\src\gudangku_flutter` @ `6fd7f50` (4.48.1) · Tidak ada kode yang diubah.

Laporan ini melanjutkan audit 8 November (`side-session-notes/.../AUDIT_ERP_FLUTTER_2026-11-08.md`, 21 temuan). Temuan lama tidak diulang. Kalau temuan lama terkait, ditulis "lihat A-08 no. X".

---

## Ringkasan untuk owner

**Apakah sistem ini sudah layak?** Sudah layak dipakai sehari-hari untuk pabrik 3 orang. Alur jualan, produksi, kirim, tagih, kas, stok FIFO, dan jurnal sudah tersambung otomatis. Jarang ada aplikasi sekecil ini yang punya jurnal otomatis, kunci periode, dan cek kecocokan seperti Odoo.

**Yang belum bisa dipercaya penuh adalah angka laba dan modal.** Ada lima hal yang paling berpengaruh:

1. **Modal tutup di invoice salah.** Kalau customer memilih tutup tapi belum punya HPP khusus, modal tutup dihitung Rp0, sehingga margin terlihat lebih bagus. Sebaliknya, kalau HPP customer mencantumkan tutup tapi pesanan tanpa tutup, modal tutup tetap dihitung. Sudah dibuktikan dengan uji: modal tercatat Rp1.000 padahal seharusnya Rp1.100, dan Rp1.135 padahal seharusnya Rp1.035. Akibatnya ACC margin di bawah 10% bisa tidak muncul.
2. **Ongkir pabrik tercatat dua kali di nilai persediaan (jurnal).** Uji: ongkir Rp50.000 membuat Persediaan di jurnal Rp50.000 lebih besar dari nilai FIFO, dan akun kliring pembelian tidak pernah nol.
3. **Harga beli di master tidak ikut berubah saat barang PO diterima.** HPP di invoice dan ACC margin memakai harga master yang lama, sedangkan jurnal memakai harga FIFO yang baru.
4. **Nett Profit di Pivot 1 Tahun bisa salah.** Sejak 1 November 2026, biaya kelompok "Produksi" (Listrik, Perawatan mesin, Tinta, Bahan kemas) tidak lagi dihitung sebagai biaya operasional. Alasannya, biaya itu dianggap sudah masuk modal per pcs. Kenyataannya hanya tinta dan bahan kemas yang masuk modal, dan itu pun berupa taksiran dari belanja bulan lalu. Jadi listrik dan perawatan mesin hilang dari Nett Profit. Sebelum 1 November, tinta terhitung dua kali.
5. **Ada empat angka "laba" yang berbeda:** Master List, layar Laba per Pesanan, grafik Laba Kotor, dan Laba Rugi jurnal. Belum ada satu laporan yang menjelaskan selisihnya.

**Saran paling berdampak** (daftar lengkap gabungan di bagian 11):

- P0: perbaiki modal tutup di invoice, ongkir pabrik di jurnal, dan definisi Nett Profit.
- P1: harga beli master ikut harga PO atau rata-rata FIFO; tambah laporan rekonsiliasi "Master List vs Jurnal"; supplier ditautkan dengan ID, bukan nama.

Semua saran adalah perubahan baru, jadi owner perlu memilih dulu (aturan CLAUDE.md).

---

## 1. Kondisi kode saat ini

| Pemeriksaan | Hasil |
|---|---|
| `flutter analyze` | **3 isu**, semuanya di `test/tampilan_test.dart` yang belum di-commit (pekerjaan sesi impor Excel): 2 `unused_import` (`impor_indopack.dart`), 1 info import tidak perlu. Kode `lib/` bersih. |
| `flutter test` | **559/559 lulus** (02:56). |
| Uji sementara audit | Dua skenario dijalankan dengan file test sementara, lalu file itu dihapus (lihat temuan H1 dan P1, serta lampiran). |
| Belum diuji | Sinkron dua HP nyata, rules di emulator, data produksi di Firestore, dan layar (hanya dibaca kodenya). |

---

## 2. Peta integrasi antar modul

### 2a. Jalur jual (invoice sampai laporan)

| Langkah | Data yang dibuat | Tersambung ke | Status | Celah (temuan) |
|---|---|---|---|---|
| Buat invoice (`buat_invoice.dart:257`) | invoice + item, cek stok lokal | HPP (`rincianHpp`), ACC Owner | Ya | Modal per baris tidak dikirim dari layar; dihitung ulang di repo dengan aturan lain (H1). Cek stok hanya di HP (A-08 no. 9). |
| Konfirmasi (`repo:2513`) | snapshot modal per baris, status ACC, DP, kas DP | Produksi (`_mulaiProduksiJikaSiap`), fee | Ya | Snapshot modal salah untuk tutup bundel (H1) dan memakai harga master yang usang (H2). |
| Produksi selesai | tugas Selesai, hutang jasa sablon, pemakaian bahan, reject | Hutang (HTG-SABLON), stok bahan, jurnal | Ya | Operator karyawan (borongan) tidak membuat hutang jasa sablon. Master List lalu memakai taksiran, dan gaji juga masuk biaya operasional (H7). |
| Kirim / surat jalan (`repo:2970`) | stok keluar FIFO, `hppFifoPerPcs`, SJ, ongkir | Jurnal penjualan + HPP per SJ | Ya | Kiriman sebagian memakai `diskonPersen` saja, belum `diskonNominal` (I4). |
| Pembayaran | payments, kas, status | Piutang, fee marketing saat lunas | Ya | Status bayar menimpa status proses (A-08 no. 6). |
| Kas → jurnal | `jurnalKas` (`akuntansi.dart:408`) | Buku besar, neraca | Ya | Ongkir pabrik ke akun Persediaan menyebabkan dobel (P1). |
| Jurnal → laporan | L/R, neraca, cek konsistensi | Pivot, Data Summary | Sebagian | Master List tidak dihitung dari jurnal. Pivot mencampur keduanya (H5, H7). Tidak ada cek piutang usaha vs sisa invoice (I1). |

### 2b. Jalur beli (PO sampai jurnal)

| Langkah | Data yang dibuat | Tersambung ke | Status | Celah |
|---|---|---|---|---|
| PO (`repo:7500`) | PO + item, harga dari penawaran / PO terakhir | Perbandingan harga supplier | Ya | Penawaran dan hutang memakai nama supplier sebagai kunci (P5). |
| Terima barang (`pembelian.dart:18`) | mutasi MASUK (harga + ongkir/pcs), batch FIFO, hutang "Menunggu Faktur" atau kas tunai, kas ongkir | Stok, FIFO, hutang, jurnal | Ya | Ongkir dobel di jurnal (P1). Tanggal terima diabaikan untuk mutasi dan batch (P3). Harga master tidak diperbarui (H2). Tidak atomik (P6). |
| Faktur supplier (`repo:4093`) | nomor faktur, jatuh tempo, selisih | Batch, HPP (SELISIH_HARGA) | Ya | Selisih hanya berupa angka gabungan per faktur. Bagian yang sudah terjual masuk HPP jurnal tapi tidak masuk Master List (P4). |
| Bayar supplier | kas "Pembayaran Supplier" | Utang usaha | Ya | — |
| Retur supplier (`retur_supplier.dart:28`) | stok + FIFO keluar, hutang dipotong (terlama), sisa jadi PTG-RETURSUP | Hutang, jurnal | Ya | Nominal hutang lama diubah langsung, tanpa dokumen nota kredit. Yang dipotong hutang terlama, bukan hutang PO asal barang (P7). |

### 2c. Ringkasan integrasi

- **Tersambung otomatis:** invoice → tugas → hutang jasa sablon → stok → SJ → jurnal; PO → stok → batch → hutang → jurnal; pembayaran → kas → jurnal. Jurnal diturunkan dari data sumber dan bisa dibalik (cara Odoo).
- **Data dobel:**
  - harga customer di dua tempat (M2);
  - modal tutup di tiga tempat: HPP standar menyimpan angka, HPP customer menyimpan kode, layar invoice menghitung sendiri (H1, H3);
  - "laba" dengan empat rumus (H6).
- **Bisa berbeda antar modul:** HPP Master List vs HPP jurnal (H5), Persediaan jurnal vs FIFO (P1), harga master vs FIFO (H2).

---

## 3. Temuan HPP, Master List, dan BOM (fokus utama)

Risiko: **TINGGI** = angka laporan/keputusan salah dalam pemakaian normal; **SEDANG** = salah pada kasus tertentu; **RENDAH** = kecil atau kosmetik.

### H1. Modal tutup bundel di invoice tidak mengikuti tutup yang dipilih — TINGGI (terbukti dengan uji)

- **Lokasi:**
  - `buat_invoice.dart:183-189` menghitung `modalTutup` untuk tampilan saja.
  - Item disimpan tanpa modal (`:280-298`).
  - `_confirmInvoiceInTransaction` (`indopack_repository.dart:2520-2536`) lalu mengisi `modalTutup = h.modalTutup` dari `rincianHpp`:
    - HPP customer: harga `kodeTutup` (`:1360`);
    - HPP standar: angka `ProductBomEntity.modalTutup` (`:1385`);
    - tanpa keduanya: 0 (`:1400`).
  - Yang dicek hanya baris tutup terpisah (`tutupTerpisah`). Tutup bundel (`pairedKodeBarang` + `qtyTutup`) tidak dibaca.
- **Skenario (uji sementara, cup Rp1.000, tutup Rp100, jual Rp1.500):**
  - Customer baru memilih tutup bundel. Tersimpan `modalTutup=0`, total Rp1.000; seharusnya Rp1.100.
  - Customer yang HPP-nya punya `kodeTutup` (sablon Rp35) memesan tanpa tutup. Tersimpan `modalTutup=100`, total Rp1.135; seharusnya Rp1.035.
- **Dampak:**
  - ACC margin <10% (`_perluAccOwner`, `:2485`) bisa terlewat atau muncul tanpa alasan.
  - Taksiran di Master List baru dikoreksi sesudah barang dikirim (FIFO tutup), jadi Master List bulan berjalan meleset.
  - `tambahBarangPesanan` (`:2682`) mengulang pola yang sama.
- **Odoo:** biaya baris SO (`sale_margin`, `purchase_price`) dihitung dari produk yang ada di baris itu. Kit tutup+cup memakai BoM `phantom`, sehingga komponennya ikut dihitung.

### H2. Modal cup memakai harga beli master yang tidak ikut harga PO — TINGGI

- **Lokasi:**
  - `rincianHpp` mengambil `products[kode].hargaBeli` (`repo:1342`).
  - `terimaPo` tidak memperbarui `hargaBeli` (`pembelian.dart:43-99`, `markPOReceived` `repo:7531`).
  - `hargaBeli` hanya berubah di "Barang masuk tanpa PO" kalau dicentang (`pembelian.dart:152`), lewat edit master, atau lewat `perbaikiModalTercampur` (`repo:1549`).
- **Skenario:** Supplier menaikkan harga cup dari Rp1.000 ke Rp1.100, dan PO diterima. Invoice baru tetap memakai modal Rp1.000, termasuk untuk ACC margin dan Master List sebelum kirim. Jurnal HPP saat kirim memakai FIFO Rp1.100 (`akuntansi.dart:232`). Laba di layar invoice lebih tinggi Rp100/pcs dari laba di jurnal.
- **Label menyesatkan:** layar HPP menulis "Modal cup (dari stok)" (`hpp.dart:206`), padahal angkanya harga master, bukan nilai stok.
- **Odoo:** dengan FIFO/AVCO, `standard_price` diperbarui otomatis setiap barang masuk (`stock_account/models/product.py` `_run_fifo`; `stock_move.py` `product_price_update_before_done`). `sale_margin` mengambil `standard_price` saat baris SO dibuat.

### H3. Tiga sumber modal tutup — SEDANG

- **Lokasi:**
  - HPP standar menyimpan harga tutup sebagai angka saat disimpan (`hpp.dart:306` → `simpanHppStandar`). Tutup yang dipilih ditebak balik dari harga yang sama (`hpp.dart:152`).
  - HPP customer menyimpan kode tutup dan membaca harganya langsung (`repo:1360`).
- **Akibat:** saat harga tutup naik, HPP standar tetap memakai harga lama, sedangkan HPP customer memakai harga baru. Kalau dua tutup harganya sama, layar bisa menampilkan tutup yang salah.

### H4. Bahan sablon dan bahan kemas bulanan dikenakan tidak konsisten — SEDANG

- **Lokasi:** `biayaBahanBulanan` (`repo:1415-1454`) menghitung belanja bulan lalu berkategori `tinta|cat|sablon` per pcs disablon, dan `kemas|plastik|lakban` per pcs dikirim. Angka ini masuk `RincianHpp.total` untuk **semua** barang (`:229-231`), termasuk sumber "Stok" dan tutup.
- **Ketidakkonsistenan:**
  - Saat konfirmasi, baris tutup terpisah dan baris polos ikut mendapat `modalSablon = bahanSablon` (`:2531`). Saat `tambahBarangPesanan`, baris non-sablon justru dinolkan (`:2683`).
  - Setelah tugas selesai, Master List mengganti `modalSablon`, yang sudah termasuk taksiran tinta, dengan jasa sablon nyata (`laporan_excel.dart:780,791`). Taksiran tinta pun hilang. HPP satu invoice bisa turun sesudah produksi selesai, padahal tidak ada yang berubah.
  - Bahan kemas tidak punya kolom. Kolom O-T Master List tidak sama dengan U (diakui di `laporan_excel.dart:963`), padahal di Excel owner U = jumlah kolom.
  - Layar Laba per Pesanan tidak memakai taksiran ini sama sekali (`repo:4148-4220`).
  - Layar HPP menghitung total tanpa bahan bulanan (`hpp.dart:174`), jadi berbeda dengan HPP yang tersimpan di invoice.
- **Odoo:** biaya overhead masuk lewat work center cost atau landed cost, dengan satu sumber. Tidak ada taksiran bulan lalu yang ditempel ke setiap produk.

### H5. HPP Master List ≠ HPP jurnal (definisi berbeda, belum ada jembatan) — SEDANG

Jawaban untuk pertanyaan owner "apakah HPP di Master List = HPP di jurnal": **tidak, karena definisinya berbeda.**

| Komponen | Master List "Total Modal" (U) | Jurnal |
|---|---|---|
| Cup + tutup | FIFO sesudah kirim; sebelumnya harga master (H2) | 5100 HPP (FIFO, `akuntansi.dart:230-236`) |
| Jasa sablon | nyata per pesanan, dibagi rata per pcs (`akuntansi.dart:748`); sebelumnya taksiran HPP | 5200 Jasa Sablon |
| Fee marketing | nyata sesudah lunas; sebelumnya taksiran per pcs dari HPP/BOM | 6200 |
| Ongkir kirim | nyata dari jurnal; sebelumnya taksiran | 6100 |
| Diskon | biaya (aturan owner) | mengurangi 4100 Penjualan |
| Tinta/kemas | taksiran belanja bulan lalu (H4) | 6300/6500 di bulan beli |
| Bahan resep, biaya lain | taksiran dari catatan BOM | 5100 lewat "Pemakaian produksi" |
| Selisih faktur supplier (bagian yang sudah terjual) | **tidak masuk** (`hppFifoPerPcs` tidak diperbarui) | 5100 (`selisih_faktur.dart:71`) |

Laba bersih kedua laporan bisa sama hanya kalau semua taksiran sudah diganti angka nyata dan selisih faktur nol. Belum ada laporan yang menunjukkan selisihnya per bulan.

### H6. Empat rumus "laba" — SEDANG

| Laporan | Rumus | Beda utama |
|---|---|---|
| Master List (`laporan_excel.dart:775-811`) | omset sebelum diskon − modal (termasuk diskon dan taksiran) | memakai taksiran bahan |
| Laba per Pesanan (`repo:4148`) | DPP − FIFO − bahan resep − jasa sablon − ongkir − fee − kerugian | tanpa taksiran bahan; ongkir yang ditagihkan ke customer (PTG-ONGKIR) tidak dikurangkan |
| Grafik Laba Kotor (`analitik.dart:218-231`) | harga × faktor DPP − `modalAktualPerPcs` | **mengabaikan diskon invoice**; memakai taksiran |
| L/R jurnal | akun 4xxx − 5xxx − 6xxx | sumber resmi |

Odoo hanya punya satu sumber laba resmi (`account.move.line`). Margin di SO hanya informasi.

### H7. Pivot 1 Tahun, Nett Profit: biaya hilang atau dobel — TINGGI

- **Lokasi:**
  - `akunOps` = 6300, 6600, 6700, 6900 (`laporan_excel.dart:1063-1065`). 6500 Beban Produksi sengaja tidak dihitung karena dianggap sudah masuk modal Master List.
  - Kategori bawaan "Produksi" = Tinta & bahan, Bahan kemas, **Listrik**, **Perawatan mesin** (`akuntansi.dart:371-374`). Pengelompokan ini berlaku mulai `MULAI_KELOMPOK_BEBAN = 2026-11-01` (`:340`).
- **Skenario:**
  1. Mulai November, listrik Rp1 juta dicatat sebagai kas "Listrik" dan masuk 6500. Biaya ini tidak masuk Biaya Operasional dan tidak masuk modal Master List. Nett Profit lebih besar Rp1 juta.
  2. Sebelum November, tinta masuk 6300 (Biaya Operasional) dan juga masuk modal per pcs lewat taksiran (H4). Biaya tinta terhitung dua kali.
  3. Kalau tugas dikerjakan operator karyawan (borongan), jasa sablon tidak dicatat (`repo:5968`). Master List memakai taksiran `modalSablon`, sedangkan gaji masuk 6700 (Biaya Operasional). Biayanya terhitung dua kali.
- **Odoo:** Nett profit diambil dari L/R jurnal saja.

### H8. Snapshot fee marketing tidak memakai tabel fee — RENDAH

- **Lokasi:** fee per pcs di snapshot diambil dari angka manual HPP/BOM. Fee nyata dihitung dengan persen bertingkat × subtotal, hanya kalau invoice punya marketing, dan baru dicatat saat lunas (`repo:5833-5862`).
- **Akibat:**
  - Margin ACC saat konfirmasi memakai fee yang salah. Contoh: fee dihitung padahal tidak ada marketing, atau sebaliknya.
  - Master List baru benar setelah invoice lunas.
- **Saran:** snapshot memakai `Formatters.feeMarketingPersen(subtotal)` (`helpers.dart:109`) kalau marketing terisi.

---

## 4. Temuan PO ke supplier

### P1. Ongkir pabrik terdebit dua kali ke Persediaan — TINGGI (terbukti dengan uji)

- **Lokasi:**
  - Mutasi MASUK memakai harga + ongkir/pcs (`pembelian.dart:55`). Jurnalnya Persediaan / 2150 sebesar (harga + ongkir) × qty (`akuntansi.dart:482-485`).
  - Kas "Ongkir Pembelian" (`pembelian.dart:84-98`) dijurnal Persediaan / Kas (`akuntansi.dart:441-442`).
- **Uji** (PO Rp1.000.000, ongkir Rp50.000):
  - Cek "Persediaan vs nilai FIFO": jurnal Rp1.600.000, FIFO Rp1.550.000 (keduanya termasuk stok tutup Rp500.000).
  - Cek "Kliring pembelian": Rp50.000, padahal seharusnya 0.
- **Dampak:** Neraca menunjukkan persediaan dan laba ditahan lebih besar sebesar total ongkir pabrik. Cek konsistensi selalu merah, sehingga selisih lain jadi tidak terlihat.
- **Perbaikan sederhana:** kas "Ongkir Pembelian" dijurnal ke 2150 (kliring), bukan ke Persediaan.
- **Odoo:** landed cost hanya dicatat sekali, lewat `stock.landed.cost` yang membuat valuation layer tambahan (`stock_landed_costs/models/stock_landed_cost.py`, `_create_account_move_line`).

### P2. Ongkir dibagi rata per pcs, cup dan tutup sama — RENDAH

- **Lokasi:** `pembelian.dart:38`.
- **Akibat:** satu PO berisi cup dan tutup membuat tutup yang ringan menanggung ongkir yang sama per pcs dengan cup.
- **Odoo:** metode `by_quantity`, `by_weight`, `by_volume`, `by_current_cost_price`, dan `equal` (konstanta `SPLIT_METHOD`). Data berat per pcs sudah ada (`beratPerPcs`).

### P3. Tanggal terima barang diabaikan untuk stok dan batch — SEDANG

- **Lokasi:** parameter `tanggal` di `restockManual` (`repo:1679-1697`) tidak diteruskan. Mutasi memakai `getCurrentDateTimeStr()` (`:1645`), dan batch memakai `DateTime.now()` (`:1807`). Hutang tetap memakai tanggal yang diisi.
- **Skenario:** barang tiba 31 Oktober, tetapi baru dicatat 2 November dengan tanggal 31/10. Stok masuk ke laporan stok November, jurnal persediaan juga November, sedangkan hutang tercatat Oktober. Urutan FIFO juga ikut tanggal input.

### P4. Selisih faktur: hanya angka gabungan, dan bagian terjual tidak masuk Master List — SEDANG

- **Lokasi:** `completeSupplierInvoice` (`repo:4093`) menerima `biayaTambahan`/`potongan` per faktur. `terapkanSelisihFaktur` (`selisih_faktur.dart:18-73`) membaginya rata per pcs ke semua batch PO itu.
- **Celah:**
  - Tidak ada harga per baris. Kalau harga di faktur berbeda per barang, selisihnya tetap dibagi rata.
  - Bagian yang sudah terjual masuk 5100 HPP, tetapi `hppFifoPerPcs` di invoice tidak diperbarui. Akibatnya Master List dan Laba per Pesanan tidak ikut berubah.
- **Odoo:** vendor bill per baris dicocokkan dengan PO dan penerimaan (3-way matching, `purchase_method = receive`, dokumentasi `purchase/manage_deals/control_bills`). Selisih harga per baris diproses di `purchase_stock/models/account_invoice.py` `_post` → `_apply_price_difference`.

### P5. Supplier ditautkan lewat nama, bukan ID — SEDANG

- **Lokasi:**
  - Batch: `supplierId: supplier` diisi **nama** (`pembelian.dart:57`).
  - Hutang memakai `pihak` (nama). Penawaran memakai `supplier` (nama, `entities.dart:2899`).
  - Termin dicari lewat nama (`repo:4117-4121`). Retur juga mencari hutang lewat nama (`retur_supplier.dart:15-25`).
  - `saveSupplier` (`repo:7301`) tidak meneruskan perubahan nama.
- **Skenario:** "CV Plastik Jaya" diganti menjadi "CV. Plastik Jaya". Akibatnya termin kembali ke 30 hari, retur tidak menemukan hutang (semua jadi piutang), riwayat harga terpecah, dan skor supplier terpecah.
- **Odoo:** semua relasi memakai `partner_id` (Many2one), jadi nama bisa diganti tanpa memutus riwayat.

### P6. Terima barang tidak atomik — RENDAH

- **Lokasi:** `terimaPo` menulis stok per baris, lalu hutang, lalu kas, lalu status PO (`pembelian.dart:43-99`).
- **Akibat:** kalau gagal di tengah (misalnya `completeSupplierInvoice` menolak), stok sudah masuk tetapi hutang atau status PO belum. Komentar di `:36` hanya menangani cek faktur ganda.

### P7. Retur supplier mengubah hutang lama — RENDAH

- **Lokasi:** `retur_supplier.dart:45-50` mengurangi `nominal` hutang terlama, bukan membuat dokumen kredit.
- **Akibat:**
  - Nilai faktur asli tidak tersimpan; jejaknya hanya teks di keterangan.
  - Yang dipotong bisa hutang dari PO lain, bukan PO asal barang.
  - Nilai retur memakai batch FIFO terlama, bukan batch dari supplier itu.
- **Odoo:** dibuat Vendor Credit Note (`move_type = in_refund`) yang di-reconcile dengan bill asal.

### P8. PO berstatus "Diterima" walau qty kurang — RENDAH (sesuai aturan owner)

- **Lokasi:** `markPOReceived` (`repo:7531`) langsung menandai "Diterima".
- **Catatan:** owner menetapkan tanpa backorder, jadi ini sesuai aturan. Odoo memisahkan `receipt_status` (pending/partial/full) dan `invoice_status` (no/to invoice/invoiced). Di app ini status faktur ada di hutang (`statusFaktur`). Itu cukup, asalkan selisih qty PO vs diterima tampil di detail PO.

---

## 5. Temuan data master customer dan supplier

### M1. Batas kredit customer disimpan tapi tidak pernah dicek — SEDANG

- **Lokasi:** `CustomerEntity.batasKredit` (`entities.dart:551`) hanya diisi di `kontak.dart`. Tidak ada perbandingan di invoice atau ACC.
- **Odoo:** `credit_limit` dengan `account_use_credit_limit` memberi peringatan di SO.

### M2. Harga customer di dua tempat; harga bertingkat qty tidak ditemukan — SEDANG

- **Lokasi:** `getCustomerPriceForProduct` (`repo:2228-2235`) membaca `HppCustomer.hargaJual`, lalu `specialPrices` (harga khusus).
- **Akibat:** dua layar bisa menyimpan harga yang berbeda, dan yang dipakai tergantung urutan baca.
- **Fitur hilang:** owner memilih "tiered qty pricing" (memori 16 fitur). Di kode tidak ditemukan model harga per qty untuk penjualan; `minQty` hanya ada di penawaran supplier. Perlu dicek ke owner apakah fitur ini sengaja ditunda.
- **Odoo:** `product.pricelist.item` dengan `min_quantity` dan `compute_price` (`product/models/product_pricelist_item.py`).

### M3. Mitra sablon = supplier pertama yang punya tarif — RENDAH

- **Lokasi:** `repo:5969-5971` memakai `firstOrNull`.
- **Akibat:** kalau nanti ada mitra kedua, hutang jasa sablon bisa masuk ke mitra yang salah. Untuk sekarang sesuai aturan owner (hanya Iqbal).

### Tabel perbandingan: customer vs Odoo `res.partner`

| Odoo `res.partner` | App (`CustomerEntity`, `entities.dart:542`) | Catatan |
|---|---|---|
| `name`, `parent_id` / `child_ids` (perusahaan + kontak) | `namaCustomer`, `namaBisnis`, `kontakLain` (teks) | Kontak tambahan berupa teks bebas, belum terstruktur. |
| `type` = invoice / delivery / other (alamat tagih vs kirim) | `alamat` + `alamatLain` (baris teks); invoice menyimpan `alamatKirim` | Belum ada pembeda alamat tagih dan kirim; cabang belum punya PIC. |
| `vat` (NPWP), `email` | `npwp`, `email` | Setara. |
| `property_payment_term_id` | `terminDefault` | Setara (enum tetap). |
| `user_id` (salesperson) | `marketing` | Setara. |
| `property_product_pricelist` | harga khusus + `HppCustomer.hargaJual` | Dua sumber (M2). |
| `credit_limit` | `batasKredit` | Tidak dicek (M1). |
| `bank_ids` (`res.partner.bank`) | tidak ada untuk customer | Refund atau kredit ke customer tanpa rekening tersimpan. |
| `industry_id` | `jenisUsaha` | Setara. |
| `ref` (kode customer) | `id` | Cukup. |

Sumber Odoo: field `res.partner` diverifikasi dari pemakaiannya di `sale/models/sale_order.py`, `purchase/models/purchase_order.py`, dan `account/models/account_move.py` (17.0). File `base/models/res_partner.py` gagal diambil (404), jadi `type`, `vat`, dan `industry_id` ditulis dari ingatan.

### Tabel perbandingan: supplier vs Odoo `res.partner` + `product.supplierinfo`

| Odoo | App | Catatan |
|---|---|---|
| `partner_id` (relasi ID) | **nama** di hutang, batch, dan penawaran | P5 |
| `property_supplier_payment_term_id` | `terminHari` | Setara, tapi dicari lewat nama. |
| `bank_ids` | `rekening` (teks) + `MitraRekening` | Dua tempat. |
| `vat`, PIC, alamat | `npwp`, `pic`, `alamat`, `kontak`, `email`, `kontakLain` | Lengkap sesuai permintaan owner. |
| `supplierinfo.price`, `min_qty`, `date_start/date_end`, `delay` | `PenawaranSupplierEntity.harga`, `minQty`, `berlakuSampai`, `leadTimeHari` (`entities.dart:2897`) | Hampir setara. Belum ada tanggal mulai. |
| `supplierinfo.product_code` / `product_name` (SKU vendor) | tidak ada | Owner ingin SKU per vendor (Merk). Saat ini dibedakan lewat kode barang yang berbeda per merk. |
| Harga vendor otomatis dari PO (`_add_supplier_to_product`) | hanya lewat pilihan "perbarui penawaran" pada barang masuk tanpa PO (`pembelian.dart:155`) | PO yang diterima tidak memperbarui penawaran maupun `hargaBeli` (H2). |

Sumber: `product/models/product_supplierinfo.py`, `purchase/models/purchase_order.py` (17.0).

---

## 6. Temuan integrasi lain

- **I1. Cek konsistensi belum lengkap — SEDANG.** `laporanJurnal` (`repo:4492-4523`) sudah mengecek kas, utang, persediaan FIFO, dan kliring. Yang belum dicek: **Piutang Usaha (1200) vs sisa tagihan invoice**, dan **qty stok barang vs jumlah qty batch**. Selisih stok tanpa batch (opname naik, impor) diam-diam memakai harga master saat keluar (`ambilStokFifo` "tanpa batch", `repo:1917-1923`).
- **I2. Arti `hargaSatuan` di mutasi KELUAR berbeda-beda — RENDAH.** Untuk penjualan, isinya harga jual (`repo:3246`, `:2907`). Untuk tutup bundel, isinya harga beli (`:2929`). Untuk retur dan opname, isinya modal. Jurnal penjualan tidak memakainya, tetapi laporan yang menjumlah qty × hargaSatuan akan mencampur harga jual dan modal.
- **I3. Kerugian, reject, dan bahan produksi sudah masuk laba per pesanan.** Ini baik, dan lebih rinci dari Odoo standar untuk skala ini.
- **I4. Kiriman sebagian mengabaikan `diskonNominal` — RENDAH.** Lokasi: `repo:2937`. Penjualan per surat jalan dihitung dengan diskon persen saja. Kiriman terakhir menutup selisihnya (`:2940`), jadi totalnya benar, tapi pendapatan bulan kiriman pertama terlalu besar.

---

## 7. Logika bisnis vs aturan owner

| Aturan owner (memori) | Implementasi | Status |
|---|---|---|
| Margin = (jual − modal)/jual; modal = cup + tutup + sablon + marketing + ongkir + diskon | `RincianHpp.total` + taksiran bahan bulanan, biaya lain, dan bahan resep | Rumus sesuai, tapi komponen tutup salah (H1) dan harga cup usang (H2). Ada tambahan bahan yang tidak ada di Excel owner (H4). |
| Tier margin <10% ACC, 10–15 tipis, 15–25 normal, >25 bagus | ACC `Formatters.MARGIN_MIN_PERSEN`; tag Master List <15% "kritis", ≥25 "bagus" | Sesuai. |
| Diskon = biaya (menambah modal) | Master List `dis` + diskon invoice; jurnal mengurangi penjualan | Hasil laba sama, penyajian berbeda (H5). |
| Ongkir pabrik = landed cost, kas keluar terpisah | Batch + kas terpisah | Jurnal dobel (P1). |
| Fee dari harga jual, tabel bertingkat | `feeMarketingPersen(subtotal)` | Sesuai untuk fee nyata; snapshot belum (H8). |
| Iqbal sablon flat per pcs | `tarifSablonPerPcs × (target + reject)` | Sesuai. Operator borongan: lihat H7. |
| Jasa sablon dicatat hari tugas selesai | `repo:5976` | Sesuai (perbaikan A-08 no. 15 sudah masuk). |
| Barang keluar Excel stok = hari produksi selesai | laporan stok | Tidak diaudit ulang. |
| Tutup buku menolak transaksi ≤ tanggal kunci | sudah dikerjakan (e16df9d..) | Tidak diaudit ulang. |
| Tiered qty pricing (16 fitur pilihan) | tidak ditemukan | M2 |
| Vendor lengkap seperti Odoo + barang dan harga terakhir | ada, kecuali SKU vendor dan relasi ID | P5 |

---

## 8. Riset Odoo: ringkasan pembanding

Semua dibaca dari `github.com/odoo/odoo` cabang **17.0** (raw file) dan dokumentasi resmi 17.0. Cabang 18.0 tidak diambil; perbedaan 18 ditulis dari ingatan dan ditandai (ingatan).

| Area | Odoo (sumber) | App ini | Kesenjangan utama |
|---|---|---|---|
| Nilai stok | `stock.valuation.layer` (`quantity`, `unit_cost`, `value`, `remaining_qty`, `remaining_value`, `stock_move_id`, `account_move_id`) — `addons/stock_account/models/stock_valuation_layer.py` | `StockBatchEntity` (qtyMasuk, qtyTersisa, hargaBeliPabrik) + mutasi | Setara secara konsep. Penyesuaian (selisih faktur) di Odoo menjadi layer tertaut (`stock_valuation_layer_id`); di app, harga batch ditimpa. |
| FIFO | `product.product._run_fifo` (`stock_account/models/product.py`): habiskan layer terlama, lalu `standard_price` = remaining_value/remaining_qty | `ambilStokFifo` (`repo:1891`) | App tidak memperbarui `hargaBeli` (H2). Stok negatif: Odoo memakai `_run_fifo_vacuum` untuk koreksi sesudah barang masuk; app memakai harga master tanpa koreksi. |
| AVCO | `stock_move.py` `product_price_update_before_done` | tidak ada | Tidak perlu; FIFO cukup. |
| Landed cost | `stock.landed.cost` + `SPLIT_METHOD` (equal, by_quantity, by_current_cost_price, by_weight, by_volume); hanya FIFO/AVCO; jurnal persediaan / akun biaya sekali (`stock_landed_costs/models/stock_landed_cost.py`) | ongkir/pcs saat terima + kas | Dobel di jurnal (P1); hanya bagi rata (P2). |
| Selisih harga faktur | `purchase_stock/models/account_invoice.py` `_post` → `_apply_price_difference` per baris | angka gabungan per faktur (`selisih_faktur.dart`) | P4 |
| PO | `purchase.order.state` draft/sent/to approve/purchase/done/cancel; `invoice_status`; `receipt_status`; `purchase_method` (ordered/received); persetujuan dua tahap `po_double_validation_amount` (`purchase/models/purchase_order.py`) | Draft/Dikirim Supplier/Diterima; hutang `statusFaktur` MENUNGGU/TERBIT | Cukup untuk skala ini; P8. |
| Retur supplier | Vendor Credit Note `in_refund` + reconcile | ubah nominal hutang | P7 |
| SO | `sale.order.state` draft/sent/sale/cancel + flag `locked` (17 tidak punya state `done`); `invoice_status`; `delivery_status` (`sale_stock`) | statusApproval + statusPesanan (bercampur) | A-08 no. 6. |
| Margin SO | `sale_margin` `purchase_price` = `standard_price` saat produk/uom dipilih, tersimpan dan **tidak ikut berubah** ketika cost berubah; `margin`, `margin_percent` | snapshot `totalModalPerPcs` saat konfirmasi | Konsep sama (snapshot), tapi isi snapshot salah (H1, H2). |
| BoM / kit | `mrp.bom.type` normal / phantom (kit); `explode()` memecah kit (`mrp/models/mrp_bom.py`) | `ProductBomEntity` (pilar biaya) + bahan resep di `catatan` (teks) | Resep disimpan sebagai teks yang di-parse (`BomPillarHelper`). Cup + tutup tidak dimodelkan sebagai kit (H1). |
| Jurnal | `account.move` draft/posted/cancel; entri yang sudah diposting dibalik, bukan dihapus (`_reverse_moves`); `payment_state` not_paid/in_payment/paid/partial/reversed | jurnal turunan dengan versi dan pembalik | Setara, bahkan otomatis. Data sumber: lihat A-08 no. 3. |
| Lock date | `period_lock_date`, `fiscalyear_lock_date`, `tax_lock_date` (`account/models/company.py`); 18: sale/purchase/hard lock (ingatan) | `TUTUP-…` + penolakan transaksi ≤ tanggal kunci | Setara untuk skala ini. |
| Pricelist | `product.pricelist.item` `min_quantity`, `compute_price` fixed/percentage/formula | harga khusus + HPP customer | M2 |
| Supplierinfo | `product.supplierinfo` partner_id, product_code, product_name, min_qty, price, delay, date_start/end | `PenawaranSupplierEntity` | P5, tanpa SKU vendor. |

ERPNext (dari ingatan; halaman doctype tidak berhasil diambil, rujukan `docs.frappe.io/erpnext`): Stock Ledger Entry ≈ valuation layer; **Landed Cost Voucher** ≈ landed cost; Purchase Receipt → Purchase Invoice; Item Price / Price List ≈ pricelist; **Accounts Frozen Till Date** (`acc_frozen_upto`) dan Period Closing Voucher ≈ lock date. Ide ERPNext yang paling relevan: **Stock Ledger dan General Ledger bisa diperiksa per voucher** (tombol "lihat jurnal" dari setiap dokumen) dan laporan **"Stock and Account Value Comparison"**, yaitu satu laporan yang membandingkan nilai stok dengan akun persediaan.

Daftar file Odoo 17.0 yang dibaca (prefix `https://raw.githubusercontent.com/odoo/odoo/17.0/addons/`): `stock_account/models/{stock_valuation_layer,product,stock_move,account_move}.py`, `purchase_stock/models/{account_invoice,purchase_order}.py`, `stock_landed_costs/models/stock_landed_cost.py`, `purchase/models/{purchase_order,product}.py`, `sale/models/sale_order.py`, `sale_stock/models/sale_order.py`, `sale_margin/models/sale_order_line.py`, `mrp/models/mrp_bom.py`, `account/models/{account_move,company}.py` (`account_move.py` sebagian), `product/models/{product_pricelist_item,product_supplierinfo}.py`. Dokumentasi: `odoo.com/documentation/17.0/applications/` → `inventory_and_mrp/purchase/manage_deals/control_bills.html`, `finance/accounting/reporting/year_end.html`, `finance/accounting/customer_invoices/credit_notes.html`, `finance/accounting/get_started/avg_price_valuation.html`.

---

## 9. Penilaian kelayakan ERP

| Modul | Nilai | Alasan singkat |
|---|---|---|
| Penjualan → produksi → kirim | **Baik** | Alur lengkap, ACC Owner, kirim sebagian, reject dan QC. |
| Pembayaran / piutang | Baik | Lihat A-08. |
| Pembelian / hutang | **Cukup** | Alur lengkap, tapi ongkir dobel di jurnal (P1), harga master tidak diperbarui (H2), relasi lewat nama (P5). |
| Persediaan FIFO | Cukup–baik | Batch atomik (increment). Stok tanpa batch memakai harga master (I1). |
| HPP / Master List | **Perlu perbaikan** | Snapshot tutup salah (H1), harga usang (H2), taksiran bahan tidak konsisten (H4), Nett Profit salah (H7). |
| Akuntansi | Baik | Jurnal otomatis, pembalik, kunci periode, cek konsistensi. Perlu cek piutang dan qty (I1). |
| Data master | Cukup | Field mirip Odoo, tapi batas kredit tidak dipakai (M1), harga dua sumber (M2), supplier lewat nama (P5). |
| Kode | Cukup | 559 test lulus. `indopack_repository.dart` 8.734 baris (utang teknis yang sudah diakui). |

**Kesimpulan:** layak sebagai ERP ringan dan sudah terintegrasi end-to-end. Angka operasional (stok, kas, hutang, piutang) bisa dipercaya. **Angka modal dan laba belum bisa dipercaya untuk keputusan harga** sampai H1, H2, H7, dan P1 diperbaiki.

---

## 10. Jadwal produksi, alur harian, dan PO ke supplier (analisa lanjutan 9 Nov)

### 10a. Alur yang dijelaskan owner vs app

| Alur owner | Di app sekarang | Keputusan / status |
|---|---|---|
| Order bisa tanpa DP, langsung produksi | Tanpa DP hanya kalau customer berizin "boleh tanpa DP", atau pesanan di-ACC Owner (`repo:3037-3043`) | Owner: tetap masuk produksi **kalau disetujui**. Jawaban masih ganda (Admin atau Owner), lihat 11e. |
| Estimasi 3 hari, paling lambat 4–5 hari | Deadline bawaan +4 hari **kalender**, Sabtu-Minggu ikut (`buat_invoice.dart:18`) | Diubah jadi target 3 hari kerja, peringatan kalau perkiraan selesai lewat 5 hari kerja. Kapasitas ±1.000 pcs/jam × 7 jam = ±7.000 pcs/hari, dikurangi waktu pasang screen. |
| Masuk jadwal sesuai urgent | Urutan: yang sedang dikerjakan → Urgent manual → sisa waktu paling mepet (`repo:6403-6427`) | Sudah sesuai. |
| Selesai produksi → siap kirim → ekspedisi → diterima → pelunasan | Siap Kirim → surat jalan dibuat saat serah ke kurir → Diterima → pelunasan | Sama. Owner ingin surat jalan terbit saat produksi selesai (J7). |
| PO: buat → disetujui → barang datang → hutang → faktur turun → pelunasan | Dipesan → Dikirim Supplier → Diterima (hutang Menunggu Faktur; langsung terbit kalau faktur ikut; kas kalau tunai) → faktur → pelunasan | Sama. "Disetujui" = sudah deal dengan supplier, setara status "Dikirim Supplier" (labelnya bisa diganti "Deal supplier"). |

### 10b. Temuan jadwal produksi

Yang sudah baik: urutan memakai sisa waktu ke deadline (lebih tepat dari Odoo standar, yang hanya per tanggal dan bintang prioritas), slot yang dikunci, beberapa mesin, gabung tugas berdesain sama, libur nasional, lembur lewat "Atur jam", dan pratinjau pesanan yang jadi telat sebelum menandai Urgent.

| Kode | Temuan | Lokasi | Risiko |
|---|---|---|---|
| S1 | Deadline produksi = tanggal customer butuh barang. Hari kirim ekspedisi (1–3 hari) tidak dikurangkan, jadi jadwal terlihat "tepat waktu" padahal barang sampai terlambat. | `repo:3112`, `deadlineWaktu` `:6381` | TINGGI |
| S2 | Kalau stok cup kurang, tugas otomatis jadi **Urgent** dan ditaruh paling depan, padahal cupnya belum ada. Perkiraan datang PO (`estimasiTerima`) tidak dipakai jadwal. | `repo:3085-3086` | SEDANG |
| S3 | Pesanan yang belum DP belum masuk jadwal, jadi cek kapasitas saat membuat invoice tidak menghitungnya. Kalau beberapa DP masuk bersamaan, jadwal langsung penuh tanpa peringatan. | `repo:3043`, `cekJadwalPesanan` `:6604` | SEDANG |
| S4 | Kecepatan cetak nyata (median 10 tugas terakhir) hanya ditampilkan di pengaturan; jadwal tetap memakai angka tetap. | `repo:6359`, `sistem.dart:769` | RENDAH |
| S5 | Saran restock sudah menghitung stok − dipesan + PO jalan (sama dengan "forecasted" Odoo), tapi tidak tahu **kapan** barang dibutuhkan. | `repo:5158-5199` | SEDANG |
| S6 | Order besar jadi satu tugas yang tidak bisa dipecah. Order 30.000 pcs (±30 jam) bisa menutup jalur 3 hari, dan order kecil yang mepet harus menunggu. | `jamTask` `:6341` | SEDANG |

### 10c. Temuan alur harian dan supplier

| Kode | Temuan | Lokasi |
|---|---|---|
| J1 | Pilihan DP berupa "DP 50%" dan "DP 30%" tetap. Jumlah lain harus lewat "Ubah DP". | `buat_invoice.dart:53-71, 686`, `kontak.dart:412` |
| J2 | Perbandingan supplier memakai harga PO terakhir atau penawaran, ongkir/pcs, reject QC, dan lead time. Belum ada diskon di penawaran, belum ada satu angka "harga bersih", dan belum dicek apakah supplier bisa kirim sebelum tanggal butuh. | `bandingHargaSupplier` `repo:7309`, `penawaranBerlaku` `:4855` |
| J3 | Faktur beda harga atau ada diskon: selisih hanya bisa diisi satu angka per faktur (lihat P4). | `repo:4093`, `selisih_faktur.dart` |
| J4 | Riwayat produksi → kirim → diterima sudah ada di **Papan Produksi** (tahap stok kurang s.d. selesai), tapi tanpa filter tanggal dan dibatasi 150 baris. | `papan_produksi.dart:14-23, 111` |
| J5 | Volume dan stiker ekspedisi **sudah ada**: label dus A6 berisi koli ke-n, ukuran, berat timbang, berat volume, berat ditagih, dan rekap. Syaratnya data kemasan di master barang lengkap (cek menu "Kelengkapan barang"). | `kemas.dart`, `pdf_service.dart:863` |
| J6 | Gabung produksi customer sama **sudah ada** untuk logo sama: saran, lalu admin menekan "Gabung". Logo berbeda tetap harus ganti screen, jadi tidak ada waktu yang dihemat; yang bisa digabung hanya pengirimannya. Owner dulu tidak memilih gabung pengiriman. | `saranGabung` `repo:6718`, `produksi.dart:233-255` |
| J7 | Surat jalan baru dibuat saat diserahkan ke kurir (foto kurir wajib). Status DRAFT sebenarnya sudah ada di data surat jalan. | `repo:2970`, `entities.dart:1173` |

### 10d. Cara Odoo yang dipakai sebagai acuan (source 17.0 yang dibaca)

| Kebutuhan | Cara Odoo | Sumber |
|---|---|---|
| Supplier terbaik otomatis | Saring penawaran: masih berlaku, qty ≥ min qty, supplier/barang cocok; pilih harga **setelah diskon** terendah. Harga, diskon, dan tanggal datang (tanggal PO + lead time) terisi di baris PO. | `product/models/product_product.py` `_select_seller`; `purchase/models/purchase_order_line.py` |
| Bandingkan beberapa penawaran | Satu permintaan ke 2–3 supplier; Odoo menandai total terendah, harga satuan terendah, dan datang tercepat; admin memilih per baris, sisanya dibatalkan. | `purchase_requisition/models/purchase.py` `get_tender_best_lines`, `action_compare_alternative_lines` |
| Kapan harus pesan | Tanggal pesan = tanggal butuh − lead time supplier − hari pengaman. | `purchase_stock/models/stock_rule.py` `_get_lead_days`, `_prepare_purchase_order` |
| Faktur beda harga / diskon | Selisih **per baris**: bagian yang masih di gudang menyesuaikan nilai batch, bagian yang sudah terjual ke HPP; qty tidak melebihi yang diterima. | `purchase_stock/models/account_move_line.py` `_apply_price_difference`, `_generate_price_difference_vals` |
| Produksi menunggu bahan | MO punya status komponen (menunggu / siap) dan tidak dimulai sebelum bahan siap. | (ingatan) `mrp.production.reservation_state` |
| Hari pengaman kirim | Tanggal janji kirim dikurangi beberapa hari pengaman. | (ingatan) `sale_stock`, security lead time |
| Order besar | Work order dan MO bisa dipecah (backorder). ERPNext: Production Plan per tanggal kirim. | (ingatan) |

---

## 11. Rekomendasi gabungan berprioritas

Satu daftar untuk semua temuan di laporan ini (bagian 3–6 dan 10). Diurutkan menurut dampak pada akurasi angka dan ketepatan waktu. Semua perlu persetujuan owner sebelum dikerjakan.

### 11a. P0: angka salah atau berisiko telat dalam pemakaian normal

1. **Modal tutup di invoice dari tutup yang benar-benar dipilih** (H1). Konfirmasi membaca `pairedKodeBarang`/`qtyTutup`; tanpa tutup, `modalTutup` = 0. Cara Odoo: kit (BoM phantom).
2. **Ongkir pabrik sekali saja di jurnal** (P1). Kas "Ongkir Pembelian" ke 2150 (`akuntansi.dart:441`), ditambah test jurnal. Jurnal lama dibalik otomatis oleh mesin versi jurnal; periode yang sudah ditutup bergeser ke sesudah tanggal kunci.
3. **Nett Profit hanya dari satu sumber** (H7). Pilihan paling sederhana: Biaya Operasional di Pivot = semua 6xxx kecuali yang dihitung per pcs di Master List (6100, 6200), dan Master List berhenti memakai taksiran tinta/kemas bulan lalu. Owner perlu memilih.
4. **Batas selesai produksi = tanggal butuh customer − hari kirim ekspedisi** (S1). Hari kirim dari rata-rata ekspedisi yang tercatat (`ongkir.dart:27`) atau angka tetap, misalnya 1 hari. Cara Odoo: security lead time.
5. **Cup kurang = "Menunggu barang", bukan Urgent** (S2). Jadwal mulai sesudah perkiraan datang PO; muncul di Perlu Tindakan dengan tombol **Buat PO** (`buatPoDariSaran`, `repo:5225`). Cara Odoo: status komponen MO.

### 11b. P1: data bisa berbeda antar modul

6. **Faktur supplier diisi harga dan diskon per barang** (P4, J3). Hutang = total faktur. Selisih per barang ke batch barang itu; bagian yang sudah terjual juga memperbarui modal di invoice terkait, supaya Master List = jurnal. Cara Odoo: `_apply_price_difference`.
7. **Harga beli master ikut barang masuk** (H2). Saat PO diterima, `hargaBeli` = harga terbaru atau rata-rata batch yang tersisa. Label layar HPP jadi "harga beli terakhir". Penawaran supplier ikut diperbarui (Odoo `_add_supplier_to_product`).
8. **Supplier lewat ID** (P5). `supplierId` (ID) di batch, hutang, dan penawaran; nama hanya untuk tampilan. Data lama perlu dimigrasi.
9. **Laporan "Master List vs Jurnal" per bulan** (H5, H6). Tabel jembatan: Laba Master List → − taksiran + angka nyata → ± diskon → ± selisih faktur → = Laba L/R. Ide ERPNext "Stock and Account Value Comparison".
10. **Saran restock dengan tanggal "pesan paling lambat"** (S5) = tanggal mulai tugas pertama yang butuh barang − lead time supplier. Cara Odoo: `_get_lead_days`.
11. **Perbandingan supplier memakai harga bersih** (J2): (harga × (1 − diskon) + ongkir/pcs) ÷ (1 − reject%), plus tanggal datang vs tanggal butuh. Penawaran dapat kolom diskon. Cara Odoo: `_select_seller`, `get_tender_best_lines`.
12. **Cek konsistensi tambahan** (I1): Piutang Usaha vs sisa invoice, dan qty stok vs qty batch.

### 11c. P2: alur harian

13. **Pilihan DP tanpa persen tetap** (J1): "DP · Lunas di depan · Tempo 7/14/30"; admin mengisi nominal, persen tampil dari nominal. Tanpa kolom baru (data masih dummy); default lama "DP 50%/30%" dibaca sebagai "DP".
14. **Deadline bawaan 3 hari kerja**, peringatan kalau perkiraan selesai lewat 5 hari kerja (10a).
15. **Pesanan belum DP tampil "tentatif" di jadwal** (S3), supaya kapasitas terlihat tanpa mendorong tugas yang sudah pasti.
16. **Order besar bisa dipecah per lot** (S6), misalnya per 10.000 pcs atau per tanggal kirim, ditambah peringatan kalau satu order memakan lebih dari 2 hari kapasitas (pilihan: lembur, pecah, tawar tanggal).
17. **Surat jalan DRAFT dan label koli terbit saat produksi selesai** (J7, J5). Saat serah ke kurir: isi kurir + foto, status jadi Dalam Pengiriman. Risiko: nomor bolong kalau pesanan batal sesudahnya.
18. **Filter tanggal di Papan Produksi** (J4), bukan halaman baru.
19. **Kecepatan cetak nyata dipakai jadwal** kalau sudah ada minimal 5 tugas, dengan pilihan kembali ke angka tetap (S4).
20. Snapshot fee memakai tabel fee nyata (H8). Bahan bulanan tidak dikenakan ke tutup dan polos (H4).
21. Tanggal terima diteruskan ke mutasi dan batch (P3).
22. Batas kredit diperingatkan di invoice dan ACC (M1). Harga customer satu sumber (M2); harga bertingkat qty dikonfirmasi ke owner.

### 11d. P3: rapikan

23. Pembagian ongkir menurut berat (P2), memakai `beratPerPcs`.
24. Retur supplier sebagai dokumen kredit tertaut ke PO asal (P7).
25. `terimaPo` dalam satu langkah atomik (P6). Arti `hargaSatuan` mutasi disatukan menjadi modal (I2).
26. Bahan resep dari teks `catatan` ke struktur sendiri (Odoo `mrp.bom.line`), saat modul HPP disentuh lagi.

**Yang sengaja tidak disarankan** karena terlalu berat untuk 3 staf: akuntansi Anglo-Saxon penuh (stock input/output account), AVCO, multi-gudang, work center cost MRP, persetujuan PO dua tahap, gabung produksi untuk logo berbeda (tidak menghemat waktu screen).

### 11e. Masih perlu jawaban owner

- ~~Produksi tanpa DP disetujui Admin atau Owner?~~ Dijawab 9 Nov: Owner = peran admin, jadi sama. Sisa pertanyaan: akun ketiga (rafkazrul) ikut boleh menyetujui, atau hanya dua akun Owner?
- ~~Gabung pengiriman?~~ Dijawab 9 Nov: tidak, satu surat jalan per invoice (tetap seperti sekarang).
- Nett Profit (no. 3): pilihan mana?
- Harga bertingkat qty masih diinginkan?
- UI semua layar: ditahan atas permintaan owner (9 Nov).

### 11f. Tambahan dari analisa akuntansi (bagian 12) dan riset multi-sumber (bagian 13)

- **P0:** A1 (status posting jurnal terlihat dan tidak bergantung mutasi stok), A2 (Neraca Excel dan Dashboard dari jurnal).
- **P1:** A3 (laporan posisi per tanggal akhir periode), A4 (cek konsistensi per dokumen, lihat 13 no. 5).
- **P2:** tombol "Lihat jurnal" di detail invoice, PO, dan kas.
- **Perubahan dari riset:** butir 23 (bagi ongkir) lebih sederhana memakai nilai barang daripada berat; butir 19 (kecepatan nyata) memakai persen efisiensi. Lihat bagian 13.

---

## 12. Akuntansi: alur jurnal dan sumber laporan

### 12a. Alur jurnal saat ini

1. Transaksi sumber: invoice, surat jalan, kas, hutang/piutang, mutasi stok, selisih faktur.
2. `_rencanaJurnalSemua` (`repo:4222`) menyusun ulang semua jurnal dari data sumber. Aturan per jenis ada di `jurnalInvoice`, `jurnalKas`, `jurnalHutangPiutang`, `jurnalMutasiStok`, `jurnalPenyusutan` (`akuntansi.dart`).
3. `postingJurnal` (`repo:4372`) membandingkan rencana dengan jurnal yang ada: yang baru diposting, yang berubah dibalik lalu diposting ulang, yang sumbernya hilang dibalik, yang bertanggal sebelum tutup buku digeser ke sesudah tanggal kunci.
4. Pemicu: otomatis hanya di **satu HP pembukuan (HP Owner)**, 3 detik sesudah ada perubahan (`app.dart:192-209`), atau saat tutup buku. HP lain menerima jurnal lewat sinkron.
5. `saldoPerAkun` → `laporanJurnal`, dengan 5 cek konsistensi.

Mirip Odoo (jurnal tidak diedit, tapi dibalik; ada kunci periode). Bedanya, Odoo membuat jurnal saat dokumen divalidasi; app menyusun ulang dari data.

### 12b. Sumber tiap laporan

| Laporan | Sumber |
|---|---|
| Laba Rugi, Neraca, Neraca saldo, Jurnal/Buku besar (layar) | Jurnal |
| Neraca di ekspor Excel dan Dashboard (`repo.neraca()`, `repo:4624`) | Data sumber |
| Pembukuan Excel template owner, Buku Kas, arus kas per bulan | Data kas |
| Master List, Pivot, Laba per Pesanan, Grafik Laba | Data sumber + sebagian jurnal (H5–H7) |
| PPN (`rekapPpn`) | Data sumber, tanggal kirim |

### 12c. Temuan akuntansi

| Kode | Temuan | Risiko |
|---|---|---|
| A1 | Jurnal hanya diposting di HP Owner yang sedang membuka app; kalau jarang dibuka, Laba Rugi dan Neraca di semua HP tertinggal tanpa tanda "terakhir diposting". Posting juga dilewati kalau HP itu belum punya mutasi stok (`app.dart:193`). | TINGGI |
| A2 | **Dua Neraca.** Versi Excel/Dashboard menghitung piutang dari semua invoice disetujui, termasuk yang belum dikirim (jurnal baru mengakui piutang saat kirim). Laba ditahan = sisa hitungan, jadi neraca selalu "seimbang" walau salah. Pemakaian Owner (prive) tidak dikurangkan dari modal. | TINGGI |
| A3 | Neraca versi data selalu per hari ini, tidak bisa per tanggal akhir periode, padahal ikut diekspor bersama laporan periode. | SEDANG |
| A4 | Cek konsistensi belum mencakup Piutang Usaha vs sisa invoice dan PPN jurnal vs `rekapPpn` (lihat juga I1). | SEDANG |
| A5 | Jurnal HP bisa berbeda dengan cloud tanpa peringatan (A-08 no. 14). | SEDANG |
| A6 | Ongkir dobel (P1) membuat cek Persediaan dan Kliring selalu merah, sehingga selisih lain tidak terlihat. | TINGGI (sudah P0) |

---

## 13. Validasi dari berbagai sumber (riset 9 Nov, tahap 2)

Alat REA ([morluto/rea](https://github.com/morluto/rea), paket `rea-agents` 6.8.0) sudah dipasang sebagai skill, tapi tidak dipakai. Aturan skill-nya sendiri: *"For ordinary analysis of a complete source repository, use normal repository tools and do not run REA."* REA untuk software tertutup (APK, binary, Electron); Odoo, ERPNext, OCA, dan Tryton open source, jadi source-nya dibaca langsung. Server MCP REA juga belum bisa dipasang: Node di PC ini 25.9.0, sedangkan REA butuh 22.x, 24.x, atau ≥26.12.1.

| No | Topik | Odoo / OCA | ERPNext v15 | Akibat untuk app |
|---|---|---|---|---|
| 1 | Hari pengaman kirim | `sale_stock/models/res_company.py` `security_lead` ("Sales Safety Days"); `sale_order_line._prepare_procurement_values`: `date_planned = commitment_date − security_lead`. OCA `sale_order_line_date`: tanggal janji per baris. | — | Membenarkan S1 / butir 4. |
| 2 | Produksi menunggu bahan | `mrp_production.py` `reservation_state` (Menunggu / Siap) dan `components_availability_state` (tersedia / diharapkan / **terlambat** kalau tanggal datang bahan > tanggal mulai / tidak tersedia). | Work Order tanpa bahan tidak bisa mulai. | Membenarkan S2 / butir 5. Tambahan: label "terlambat" kalau perkiraan datang PO lewat tanggal mulai produksi. |
| 3 | Urutan antrean | `mrp.production._order = 'priority desc, date_start asc'`; `_get_first_available_slot` mengisi celah kosong kalender sampai 700 hari. | Operasi berurutan; `capacity_planning_for_days` (bawaan 30); `CapacityError` kalau tidak ada slot. | Urutan app (sisa waktu ke deadline) **lebih baik** dari Odoo standar; tidak perlu diubah. Cara isi celah sudah sama. Tambahan opsional: peringatan kalau tidak ada slot dalam 30 hari. |
| 4 | Pecah order besar | `action_split`, `_split_productions` (backorder MO). | Job card dipecah per batch size (`split_qty_based_on_batch_size`). | Membenarkan S6 / butir 16. |
| 5 | Kecepatan nyata | `mrp.workcenter.time_efficiency` (persen, bawaan 100) dan kapasitas per produk. | Durasi diskalakan `qty / batch_size`. | Butir 19 lebih aman sebagai **persen efisiensi** (misal 85%), bukan mengganti angka kecepatan. |
| 6 | Kapan pesan ke supplier | `purchase_stock/stock_rule.py` `_get_lead_days` (lead time vendor + hari pengaman beli + hari proses beli). OCA `mrp_multi_level`: tanggal rilis = tanggal butuh − lead time memakai **kalender hari kerja**; ada aksi "Safety Stock" kalau stok di bawah minimum. | Production Plan: `required_qty = max(0, qty − projected_qty)`, plus safety stock dan MOQ; `schedule_date = hari ini + lead_time_days`. | Membenarkan S5 / butir 10; hitung dengan hari kerja. |
| 7 | Faktur beda harga | `purchase_stock/account_move_line.py` `_apply_price_difference`: per baris; stok tersisa → nilai batch, sudah terjual → HPP; qty ≤ yang diterima. | `purchase_receipt.update_billing_percentage(adjust_incoming_rate)`: kalau setelan "set landed cost based on purchase invoice rate" aktif, selisih rate faktur mengubah nilai penerimaan lalu **repost** ledger ke depan. Tanpa setelan: hanya cek over-billing. | Membenarkan butir 6. ERPNext menjadikannya setelan; untuk Indopack cukup selalu aktif (keputusan owner 8 Nov). |
| 8 | Akun kliring pembelian | Akun interim (stock input / received-not-billed). | Akun **Stock Received But Not Billed** (SRBNB): penerimaan Persediaan/SRBNB, faktur SRBNB/Hutang. | Sama dengan akun 2150 app. Perbaikan P1: kas "Ongkir Pembelian" didebit ke 2150, supaya kliring kembali nol. |
| 9 | Pembagian ongkir | `stock.landed.cost` `SPLIT_METHOD` (equal, by_quantity, by_current_cost_price, by_weight, by_volume). | Landed Cost Voucher: **Qty, Amount, atau Distribute Manually**; selisih pembulatan ke baris terakhir. | Butir 23: pilihan paling sederhana "menurut nilai barang" (tidak butuh data berat), plus manual. |
| 10 | Stok minus | FIFO minus dinilai harga terakhir lalu dikoreksi (`_run_fifo_vacuum`). | `validate_negative_stock`: stok minus **ditolak** kecuali diizinkan di setelan. | App memakai harga master tanpa koreksi (I1). Saran: peringatan kalau stok keluar tanpa batch. |
| 11 | Cek stok vs akun | — | Laporan **Stock and Account Value Comparison**: selisih nilai stok vs akun **per dokumen** (tampil kalau > 0,1), dengan tombol repost. | Cek konsistensi app cukup diperluas: tunjukkan dokumen penyebab selisih, bukan hanya total (A4, I1). |
| 12 | Kunci periode | Lock date (bagian 8). | `acc_frozen_upto` + `check_freezing_date`; Period Closing Voucher menolak posting ≤ tanggal tutup. | Sudah setara di app. Tidak perlu tambahan. |
| 13 | Banding penawaran supplier | `_select_seller` (harga setelah diskon), `get_tender_best_lines` (total, harga satuan, tanggal tercepat). | Supplier Quotation Comparison: termurah per unit; lead time hanya ditampilkan. | Butir 11 (harga bersih + tanggal datang) sudah mencakup keduanya. |
| 14 | Biaya masuk dari harga penerimaan | — | — | Tryton `stock/move.py` `get_cost_price`: modal barang dari harga penerimaan. Sama dengan app. |

Source yang dibaca: ERPNext `version-15` — `stock/stock_ledger.py`, `stock/valuation.py`, `stock/doctype/landed_cost_voucher/landed_cost_voucher.py`, `accounts/doctype/purchase_invoice/purchase_invoice.py`, `stock/doctype/purchase_receipt/purchase_receipt.py`, `manufacturing/doctype/work_order/work_order.py`, `manufacturing/doctype/production_plan/production_plan.py`, `stock/report/stock_and_account_value_comparison/…py`, `accounts/doctype/period_closing_voucher/…py`, `accounts/general_ledger.py`, `buying/report/supplier_quotation_comparison/…py`. Odoo 17.0 — `mrp/models/{mrp_production,mrp_workorder,mrp_workcenter}.py`, `sale_stock/models/{res_company,sale_order_line}.py`, `product/models/product_product.py`, `purchase/models/purchase_order_line.py`, `purchase_requisition/models/purchase.py`, `purchase_stock/models/{stock_rule,account_invoice,account_move_line}.py`. OCA 17.0 — `manufacture/mrp_multi_level/{models/mrp_move,models/mrp_planned_order,wizards/mrp_multi_level}.py`, `sale-workflow/sale_order_line_date/models/sale_order_line.py`. Tryton 7.0 — `modules/{stock/move,purchase/purchase,purchase/invoice}.py`. Gagal (404): OCA `purchase_discount`, Tryton `account_stock_landed_cost`. Bagian `button_plan` dan `_split_productions` Odoo hanya terbaca sebagai ringkasan.

---

## 14. Audit modul tambahan dan uji akuntansi menyeluruh (11 Nov)

Bukti: **T** = terbukti dengan uji, **K** = dibaca di kode, belum diuji.

### 14a. Uji akuntansi satu alur (`test/akuntansi_alur_test.dart`, angka dihitung manual)
Alur: modal 10 jt → PO 1.000 pcs × Rp1.000 + ongkir Rp50.000 → faktur → retur 100 pcs → jual 500 pcs × Rp1.500 →
bayar → kirim → bayar supplier. Hasil: persediaan, HPP, penjualan, kliring 2150, piutang, jurnal seimbang, dan 5 cek
konsistensi **cocok**.
- **A1 (T, TINGGI). Nota kredit retur memakai modal FIFO + ongkir, bukan harga beli.** Hutang terpotong Rp105.000,
  padahal supplier hanya mengembalikan Rp100.000. Sisa hutang Rp895.000 (benar Rp900.000), kas akhir lebih Rp5.000,
  kerugian ongkir Rp5.000 tidak tercatat, laba lebih besar. Dasar: persediaan keluar = nilai layer stok; refund vendor =
  harga di tagihan; selisih ke beban (Odoo: layer valuation vs vendor refund). Ditugaskan ke agy: E3.

### 14b. CRM (Odoo `crm` + `mail.activity` + `account_followup`)
- Sudah ada: penagihan bertingkat (Pengingat, Lewat tempo, Tagihan tegas, Eskalasi Owner) = Payment Follow-up; tugas
  tindak lanjut per peran = Activities; batas kredit; template chat WA; harga khusus customer; riwayat aktivitas.
- **C1 (K, SEDANG). Antrean tagih menghitung sisa = total − pembayaran saja** (`tindak_lanjut.dart` `antreanTagih`).
  Kredit customer / retur customer tidak mengurangi, jadi customer bisa ditagih untuk nilai yang sudah dikreditkan.
  Batas kredit memakai `remainingAmount` (sumber lain): dua rumus sisa piutang.
- **C2 (K, RENDAH). Jatuh tempo tanpa `dueDate` = tanggal kirim** (tempo 0 hari): pengingat langsung "lewat tempo".
  Sebaiknya memakai termin customer bila ada.
- **C3 (gap, keputusan owner).** Belum ada alur calon pembeli: lead → penawaran → order, alasan kalah, sumber lead.
  Draft invoice berperan sebagai penawaran. Belum ada segmentasi customer (RFM: baru/sering/besar) dan daftar customer
  yang berhenti order. Untuk usaha B2B kecil yang ordernya lewat WA, yang paling berguna adalah daftar "customer lama yang
  tidak order > N hari". Lead pipeline penuh tidak perlu kecuali owner menginginkan.

### 14c. SDM dan gaji (Odoo `hr_payroll`)
- Sudah ada: pokok, tunjangan, lembur, bonus, potongan, kasbon dipotong gaji, beban gaji sebagai kas keluar.
- **G1 (K, SEDANG). Gaji dicatat sebagai kas keluar bruto, lalu potongan kasbon sebagai kas MASUK terpisah**
  (`bayarGaji`). Jurnal dan saldo akhir benar, tapi buku kas berisi dua transaksi yang tidak ada di rekening koran (bank
  hanya mencatat satu transfer sebesar gaji bersih). Rekonsiliasi mutasi tidak akan menemukan pasangannya. Sebaiknya
  jurnal Dr Beban gaji (bruto) / Cr Kas (bersih) / Cr Piutang kasbon, tanpa kas masuk palsu.
- **G2 (gap, keputusan owner).** Tidak ada PPh 21 dan BPJS (potongan karyawan dan iuran perusahaan). Kewajiban hukum bila
  karyawan di atas PTKP atau wajib BPJS. Perlu keputusan owner dan sebaiknya konsultan pajak.

### 14d. Pajak
- Sudah ada: PPN Keluaran 2300 (harga termasuk/belum PPN, DPP), PPN Masukan 1500 dari faktur supplier, rekap PPN.
- **X1 (gap).** Tidak ada nomor faktur pajak (e-Faktur/Coretax), tidak ada PPh 23 atas jasa (mis. jasa sablon pihak
  ketiga), tidak ada PPh Final UMKM 0,5% dari omzet. Yang mana berlaku tergantung status PKP owner: keputusan owner.

### 14e. Laporan manajemen (`analitik.dart`)
- **L1 (K, SEDANG). Grafik "Laba kotor" mengabaikan diskon invoice.** Rumus per baris: `hargaSatuan × faktorDpp − modal`;
  diskon persen / nominal di invoice tidak dikurangi. Jurnal memakai `sub × (1 − diskon) × faktorDpp`. Dashboard
  menampilkan laba lebih besar dari Laba Rugi bila ada diskon.
- **L2 (K, RENDAH). Pengakuan pendapatan berbeda:** grafik Penjualan/Laba kotor memakai tanggal invoice disetujui;
  jurnal mengakui saat barang dikirim. Angka bulanan dashboard dan Laba Rugi bisa beda. Beri label jelas atau samakan.
  (Lanjutan H6 "empat rumus laba".)

### 14f. Integritas data
- Sudah benar: stok dan sisa batch dikirim sebagai `FieldValue.increment` (tidak saling menimpa antar HP), nomor dokumen
  lewat transaksi Firestore, jurnal hanya diposting satu "HP pembukuan", backup terenkripsi AES-GCM dengan cegah Zip Slip,
  urutan hapus data uji aman.
- **I1 (K, RENDAH). Dokumen lain (invoice, pembayaran, hutang, PO) memakai `set(merge)` = tulisan terakhir menang.** Dua HP
  yang mengubah field sama pada invoice yang sama saat offline: satu perubahan hilang tanpa peringatan. Risiko kecil
  untuk tim kecil; mitigasi murah = tolak simpan bila `updatedAt` cloud lebih baru dari yang dibaca.

### 14g. Etalase / katalog web
Tidak diaudit mendalam (bukan transaksi keuangan). Cek terbatas: data dibaca dari master produk yang sama.

## Lampiran: uji sementara yang dijalankan

File `test/zz_audit_tmp_test.dart` dibuat, dijalankan, lalu dihapus (tidak di-commit). Hasilnya:

```
CEK Kliring pembelian: jurnal=50000.0 data=0.0
CEK Persediaan vs nilai FIFO: jurnal=1600000.0 data=1550000.0
TUTUP DIPILIH, tanpa HPP customer: modalTutup=0.0 total=1000.0
TANPA TUTUP, HPP customer punya kodeTutup: modalTutup=100.0 total=1135.0
```

Uji ongkir berhenti sesudah baris cek konsistensi. Kemungkinan besar `stockMovements.single` di skrip uji gagal karena ada dua mutasi (stok awal tutup ikut tercatat; nilai FIFO Rp1.550.000 memuat batch tutup Rp500.000). Ini masalah skrip uji, bukan aplikasi. Karena itu cetakan tanggal mutasi dan HPP master tidak keluar. P3 dan H2 dibuktikan dari pembacaan kode (`repo:1645`, `:1807`, `:1342`), bukan dari uji.
