# Fitur app Indopack (gudangku_flutter) dipetakan ke modul ERP

Sumber: kode di C:\src\gudangku_flutter (dibaca, tidak dijalankan). Sitasi berupa `file:baris`. Path relatif ke root repo.
Catatan metode: sebagian besar bukti dari grep kerangka fungsi + baca bagian kunci; isi layar UI tidak dibaca baris per baris.

## 1. Master data dan dokumen/status apa yang ada?

### Takeaway
Master data inti ERP kecil-menengah ada (produk+BOM, customer, supplier, karyawan, prospek, rekening, profil usaha), dan dokumen utama punya status string sederhana (tanpa state machine formal). Tidak ada entitas gudang/lokasi, UoM selain dus→pcs, aset tetap, atau penawaran sebagai dokumen terpisah.

### Cited Findings
Master data (kelas di `lib/core/entities.dart`):
- ProductEntity `entities.dart:6`; konversi satuan hanya `uomDusToPcs` (default 1000) `entities.dart:24,76`.
- PriceHistoryEntity `:352`, ProductBomEntity (resep/BOM) `:372`, StockBatchEntity (batch FIFO) `:451`, StockMovementEntity `:269`.
- CustomerEntity `:542` (ada field `lokasi` `:548`, batasKredit, terminDefault, marketing, npwp — lihat tabel `docs/AUDIT_INTEGRASI_ODOO_2026-11.md:261-272`), CustomerSpecialPriceEntity `:669`, HppCustomerEntity `:2733`.
- SupplierEntity `:1880`, PenawaranSupplierEntity (harga, minQty, berlakuSampai, leadTimeHari) `:2917`; audit: supplier ditautkan lewat nama, bukan ID (P5) `docs/AUDIT_INTEGRASI_ODOO_2026-11.md:209,280`.
- KaryawanEntity `:2831` field: peran, skema, siklus, gajiPokok, upahHarian, tarifPcs, tunjangan, tarifLembur, namaOperator, wa, rekening, aktif, email `entities.dart:2831-2860`.
- ProspekEntity (lead CRM) `:2646`, MasterLookupEntity `:2114`, CompanyProfileEntity `:2126` (menyimpan kategoriBeban, anggaranBeban, template chat, dll.), CashflowCategoryEntity `:1524`, InitialBalanceEntity `:1381`.
- AktivitasEntity (tugas/penagihan, peran OWNER/ADMIN/OPERATOR) `lib/core/tindak_lanjut.dart:13`, jenis TUGAS/TAGIH `tindak_lanjut.dart:9-11`.
- Mesin, Kemasan, AturanEkspedisi dipakai repo `indopack_repository.dart:6124,6147,6179,6276`.

Dokumen dan status:
- InvoiceEntity `entities.dart:683`: `statusPesanan` default 'Diproses' `:729`, `statusApproval` default 'Disetujui' `:734`. Nilai yang dipakai di kode: statusPesanan Draft / Diproses / DP / Lunas / Siap Kirim / Dikirim / Selesai / Batal; statusApproval Draft / Menunggu Persetujuan / Disetujui / Ditolak (grep literal di `lib/core/*.dart`). Pembayaran hanya menggeser Diproses→DP→Lunas, tahap kirim dan Batal tidak ditimpa `lib/core/status_pesanan.dart:1-11`.
- InvoiceItemEntity `:905`, PaymentEntity `:1089`, SuratJalanEntity `:1162` (status 'DALAM_PENGIRIMAN', 'TERKIRIM', 'delivered').
- PurchaseOrderEntity `:1982` status: "Dipesan, Dikirim Supplier, Diterima, Batal" `entities.dart:1988`; PurchaseOrderItemEntity `:2075`.
- ProductionTaskEntity `:1655` status "Menunggu, Proses, Selesai, Terkendala", urgency "Urgent, Tinggi, Sedang, Rendah", sumber PESANAN/STOK/SAMPEL/STOK_CUSTOMER, qtyReject, qtyLebih, qtyJadi, slotKunci, mesin, ikutTugas (gabung desain) `entities.dart:1655-1697`. Relasi tugas↔invoice ProductionTaskInvoiceCrossRef `:1868`.
- HutangPiutangEntity `:1538` status default 'Belum Lunas' `:1568` (lalu 'Lunas'); punya `statusFaktur` MENUNGGU/TERBIT untuk faktur supplier; tipe HUTANG/PIUTANG; id berprefiks per asal (HTG-SABLON-, HTG-FEE-, HTG-REFUND-, HTG-RETUR-, PTG-FEE-BATAL-, PTG-ONGKIR-, HTG-LEBIH-, HTG-RETURSUP-, PTG-RETURSUP-, IMP-HTG-) `indopack_repository.dart:4382-4407`, `akuntansi.dart:17-21`.
- CashflowTransactionEntity `:1395` dengan `statusApproval` default 'Disetujui' `:1430`; approve/reject `indopack_repository.dart:4101,4109`.
- ReturBarangEntity `:2469` status default 'Diproses' `:2487`; BankMutationEntity `:2540`; JurnalEntity `:2585`, JurnalBarisEntity `:2628`; ActivityLogEntity `:2417`; ExpenseEntity `:1363`.
- Permintaan opname (ACC Owner untuk selisih besar) `indopack_repository.dart:904`, `lib/core/opname.dart:1-3`.

### Inferences
- Status disimpan sebagai string bebas; transisi dijaga di fungsi repo (mis. `cancelInvoice` menolak bila sudah kirim sebagian atau sudah dibayar `indopack_repository.dart:3746-3760`), bukan oleh enum/state machine.
- statusPesanan mencampur tahap bayar dan tahap kirim dalam satu field (audit A-08 no. 6 menyebut "Status bayar menimpa status proses" `docs/AUDIT_INTEGRASI_ODOO_2026-11.md:51`).

### Gaps
- Tidak dibaca semua nilai status SuratJalan/Retur secara lengkap; daftar di atas dari grep literal saja.

## 2. Layar apa saja dan fungsinya?

### Takeaway
Sekitar 70 layar terdaftar di `lib/ui/routes.dart`, dikelompokkan di file layar per domain: penjualan, produksi, stok/pembelian, uang, laporan, sistem, kontak, etalase web.

### Cited Findings
Rute (`lib/ui/routes.dart`, fungsi `daftarRute`):
- Penjualan: invoices, catat_bayar, invoice_baru, penawaran (sama-sama `BuatInvoiceScreen`), order:id (`OrderDetailScreen`), pesan_lagi:id, invoice_untuk:id, surat_jalan, approvals (`PersetujuanScreen`). File: `screens/buat_invoice.dart` (1250 baris; tombol "Simpan draft lalu kirim penawaran WA" `buat_invoice.dart:377`), `invoices.dart`, `order_detail.dart`, `order_sheets.dart`, `surat_jalan.dart` (SuratJalanListScreen, NotifikasiScreen), `kemas_sheet.dart`, `kemasan_sheet.dart`, `ongkir_sheet.dart`, `wilayah_sheet.dart`.
- Produksi: production, tugas_saya, tugas:id, sisa_sablon (`screens/produksi.dart`), papan_produksi (`papan_produksi.dart`), gantt_produksi (`gantt_produksi.dart`), aturan_produksi (`sistem.dart`), aksi tugas_manual & atur_jam.
- Stok: stock, produk:id, produk_baru, opname, master_list, kelengkapan_barang (`screens/stok.dart`), opname_acc (`opname_acc.dart`).
- Pembelian: stock/restock, cocok_pembelian, po_baru, po:id, po_untuk:id, terima_barang, barang_masuk, riwayat_restock (`screens/restock.dart`).
- Uang: cashflow, hutang_piutang, umur_piutang, modal, rekonsiliasi, kategori_beban, beban_rutin, tagihan_lain (`screens/uang.dart`), aksi catat_kas & transfer; aturan mutasi bank (`screens/aturan_mutasi.dart`); gaji (`screens/gaji.dart`); rekening (`sistem.dart`).
- Laporan: laporan, ppn, laba_rugi, nilai_stok, neraca, jurnal, laba_pesanan, analisis_customer, laporan_produksi, stok_lambat, kunci_periode, laporan_ongkir (`screens/laporan.dart`), grafik:id (`grafik.dart`), ekspor (`ekspor.dart`), dashboard (`dashboard.dart`).
- Kontak/CRM: customers, customer:id, customer_baru, customer_edit:id, prospek, suppliers, supplier:id, supplier_baru (`screens/kontak.dart`), tindak_lanjut (`tindak_lanjut.dart`), template_chat, hpp_customer, hpp_untuk:id, penyesuaian_harga (`hpp.dart`).
- Sistem: pengaturan, profil_usaha, staf, log, backup, notif_tema, onboarding, impor_indopack, legal:jenis, error_screen, login, galat_sinkron.
- Etalase web: etalase (`screens/etalase.dart`, 2391 baris, "Etalase Toko Web ... Modul E-Commerce B2B Cup & Sablon" `etalase.dart:1`; sinkron dari web API dan dari stok `etalase.dart:527,534,552`; atur foto, pasangan tutup, hapus `:670,713,741`).

### Inferences
- "Penawaran" bukan dokumen sendiri: memakai invoice Draft + teks WA (`lib/core/pesan_wa.dart:1-2` "penawaran harga dari Draft (Quotation ala Odoo) ... Tidak mengubah stok, kas, atau status").

### Gaps
- Isi tiap layar tidak ditelusuri per tombol; fungsi layar disimpulkan dari nama kelas dan fungsi repo yang dipanggil.
- Fitur pemesanan/checkout di etalase web (apakah membuat invoice otomatis) tidak diverifikasi.

## 3. Kapabilitas per modul ERP dan statusnya

### Takeaway
Paling kuat: penjualan MTO, produksi sablon terjadwal, stok FIFO, pembelian sederhana, kas/hutang/piutang, dan GL otomatis dari dokumen. Lemah atau tidak ada: aset tetap sebagai register, pajak selain PPN, payroll pajak/BPJS, multi-gudang, UoM, maintenance, QC formal.

### Cited Findings
Finance / GL
- Bagan akun tetap 27 akun (1100 Kas ... 6900 Beban Lain) hard-coded `lib/core/akuntansi.dart:30-89`. Status: partial (tidak bisa tambah akun dari UI; tidak terlihat jurnal manual umum).
- Posting jurnal otomatis dari sumber, idempoten per `kunci`+sidik jari, membuat jurnal balik bila sumber berubah/hilang, batal bila >25 sumber hilang sekaligus `indopack_repository.dart:4515-4563`, `akuntansi.dart:560-575`. Complete.
- Tutup buku / lock date: tanda jurnal `TUTUP-<tgl>`, hanya tanggal lampau, tidak boleh mundur `indopack_repository.dart:4581-4602`; transaksi kas/bayar/refund/transfer bertanggal ≤ tutup ditolak `lib/core/tutup_buku.dart:1-3`, `_cekPeriode` `repo:4579`. Complete.
- Laporan jurnal/buku besar, L/R, neraca `repo:4604,4777`, `saldoPerAkun` `akuntansi.dart:806`, LaporanKeuangan `:835`, CekKonsistensi `:897`; neraca dari saldo jurnal `lib/core/neraca_jurnal.dart:1-3`; status posting per HP `lib/core/status_jurnal.dart:1-3`. Complete (audit: tidak ada cek piutang usaha vs sisa invoice, I1 `docs/AUDIT...:53`).
- Kelompok beban (Produksi/Operasional/Penjualan/Umum) mulai 2026-11-01 `akuntansi.dart:341-351`, layar kategori_beban. Complete.
- Beban rutin (recurring) `repo:5247-5263`, anggaran beban vs realisasi `repo:5281-5285`, `screens/laporan.dart:316-326`. Partial (anggaran hanya per kategori beban per bulan; tidak ada anggaran pendapatan/proyek).
- Multi-mata uang: tidak ada bukti. Absent.

AR (piutang)
- Piutang usaha dari invoice disetujui (jurnal) `akuntansi.dart:201-270`; umur piutang `repo:5443`, ringkasan jatuh tempo `repo:5512`; batas kredit dicek `lib/core/batas_kredit.dart:1`, kunci kredit customer overdue `repo:7763,7776`. Complete.
- Pembayaran dengan bukti transfer, DP, refund, kelebihan bayar (HTG-LEBIH) `repo:3509,3622,3646`; kredit retur customer dipakai `repo:8132,8137`. Complete.
- Penagihan bertingkat (follow-up) + teks WA penagihan `tindak_lanjut.dart:1-3`, `pesan_wa.dart:3`. Complete.
- Piutang lain (PIUTANG_LAIN 1210) via HutangPiutang tipe PIUTANG `akuntansi.dart:272-296`. Complete.

AP (hutang)
- Hutang supplier saat terima barang tempo "Menunggu Faktur" `repo:4173`, `lib/core/pembelian.dart:1-3`; lengkapi faktur supplier `repo:4210`; selisih faktur ubah modal batch atau HPP `lib/core/selisih_faktur.dart:1-3`; bayar hutang `repo:5570`; retur supplier memotong hutang terlama, sisa jadi piutang `lib/core/retur_supplier.dart:1-3`. Partial: tanpa dokumen nota kredit, memotong hutang terlama bukan PO asal (P7), supplier via nama (P5) `docs/AUDIT...:209,224`.
- Hutang otomatis jasa sablon (HTG-SABLON) dan fee marketing (HTG-FEE) `repo:5771,5904`, `akuntansi.dart:283-330`. Complete.

Cash & Bank
- Kas masuk/keluar manual dengan kategori, saldo awal per rekening, transfer internal `repo:3895,3916,3967`; approval kas `repo:4101-4117`; daftar rekening/metode `lib/core/payment_methods.dart:1`, `mitra_rekening.dart`. Complete.
- Rekonsiliasi mutasi bank + cek saldo rekening koran `lib/core/mutasi_bank.dart:1`; aturan otomatis kata kunci→kategori, anti dobel `lib/core/aturan_mutasi.dart:1-3`; kategori kas tersering `kategori_kas.dart:1`. Partial (impor mutasi dari file/teks, tidak ada koneksi API bank — tidak terlihat).
- Modal & dividen/prive (layar `modal`, akun 3100/3200) `akuntansi.dart:441-451` (jurnalKas). Complete.

Fixed assets
- Pembelian kategori berisi "aset" ≥ Rp500.000 masuk 1400 Aset Tetap, di bawahnya biaya `akuntansi.dart:27,460-461`; penyusutan garis lurus bulanan otomatis, umur 12 bulan bila keterangan mengandung "screen", selain itu 48 bulan `akuntansi.dart:914-961`. Partial: tidak ada register aset, pelepasan/penjualan aset, revaluasi, metode lain, atau umur yang bisa diatur.

Tax
- PPN keluaran/masukan dipisah di jurnal (`pisahPpn`) `akuntansi.dart:179,474`; PPN terutang `repo:5318`; layar ppn; setor PPN kategori kas `akuntansi.dart:446`. Partial: tidak ada PPh (21/23/final), e-Faktur/Coretax, nomor seri faktur pajak.

Purchasing
- PO dengan nomor resmi `repo:7412,7447,7470`, status Dipesan→Dikirim Supplier→Diterima/Batal `entities.dart:1988`; terima barang (stok+FIFO+hutang/kas+ongkir landed cost) `pembelian.dart:1-3`, `repo:7504`; saran restock → PO otomatis `repo:5335,5407`; banding harga supplier, skor supplier, penawaran supplier berlaku `repo:7265,4939,4999-5055`; cocok pembelian (selisih) `repo:2067`; ringkasan vendor `repo:7377`. Partial: tidak ada RFQ/purchase requisition dan approval PO; PO "Diterima" walau qty kurang (P8, aturan owner) `docs/AUDIT...:233`; ongkir dobel di jurnal (P1) `docs/AUDIT...:178`.

Inventory
- Mutasi stok bertipe STOK_AWAL, MASUK, PRODUKSI, PRODUKSI_BATAL, RETUR_KELUAR, KELUAR, RETUR_MASUK, REJECT, SCRAP, SELISIH_HARGA, OPNAME `akuntansi.dart:493-525`; FIFO batch `repo:1901,1980`; restock manual/Excel `repo:1726,1748`; opname dengan ACC Owner untuk selisih besar `opname.dart:1-3`; opname berkala (cycle count, 20% terlaris lebih sering) `opname_berkala.dart:1-3`; opname bersama multi-HP `opname_bersama.dart:1-3`; stok lambat laku `repo:2142`; nilai stok (layar); pasangan cup–tutup otomatis/MOQ `repo:2456,2495`; arsip produk `repo:1169,1347`. Complete untuk satu lokasi.
- Multi-gudang/lokasi stok: tidak ada field lokasi di produk/mutasi (hanya `lokasi` di Customer/Prospek `entities.dart:548,2650`). Absent.
- UoM: hanya rasio dus→pcs `entities.dart:24`. Partial.
- Lot/serial, tanggal kedaluwarsa: tidak terlihat. Absent.

Manufacturing / production scheduling
- BOM/resep bahan dan konsumsi bahan saat produksi, dikembalikan saat batal `repo:1624,5803-5847`; HPP rincian per produk/customer `repo:1375,1490-1587`.
- Tugas produksi dari invoice saat siap (DP/izin tanpa DP) `repo:3133,3242`; status Menunggu→Proses→Selesai/Terkendala `repo:5652,5668,8363,8371`; progres sebagian `repo:8379`; urgensi dan reorder `repo:8320,8389`.
- Penjadwal: jam kerja, kapasitas mesin, antrean otomatis, multi-mesin, kunci slot, gabung tugas desain sama, libur nasional, jam kerja per tanggal, cek jadwal pesanan dan dampak urgent `lib/core/jadwal_produksi.dart:1-3`, `repo:6330-6710,6968,7013`; jadwal tentatif untuk invoice menunggu DP `jadwal_tentatif.dart:1-2`; tugas menunggu barang dijadwalkan sejak ETA PO `menunggu_barang.dart:1-2`; Gantt dan papan produksi (layar).
- OEE mesin dan catatan berhenti mesin `repo:6485-6507`; laporan produksi `repo:7172`; sisa sablon customer `repo:7099-7126`.
- Status: complete untuk sablon MTO; partial secara ERP umum (tidak ada work order multi-tahap/routing, MRP formal, subkontrak selain hutang jasa sablon).

Quality / reject
- Saat selesai: qtyReject + alasanReject + hasilQc + foto bukti `repo:5668-5690`; reject dicatat mutasi REJECT → 5300 Kerugian Persediaan `repo:5973`, `akuntansi.dart:516`; koreksi reject QC di harga supplier `lib/core/harga_supplier.dart:1`. Partial: tidak ada rencana QC/inspeksi, NCR, CAPA, atau QC saat barang masuk sebagai dokumen.

Sales / invoicing
- Draft→konfirmasi invoice atomik, nomor resmi, MOQ, diskon persen/nominal, ACC Owner bila margin < batas/diskon besar `repo:2506-2613,3700`, `lib/core/diskon.dart:1-2`; harga khusus customer `repo:2281-2328`; kirim sebagian dan tutup sisa pesanan `repo:2831,2953`; surat jalan, kemas/koli, ekspedisi, ongkir (Biteship via server) `lib/core/kemas.dart:1-3`, `lib/core/ongkir.dart:1-2`, `repo:6736-6841`; konfirmasi terima barang `repo:7789`; retur customer `repo:7917-8064`; batal invoice dengan pengembalian stok/bahan `repo:3746`; laba per pesanan `repo:4274`; PDF invoice/SJ/tagihan lain `lib/core/pdf_service.dart`. Complete.
- Quotation sebagai dokumen + konversi: lewat Draft invoice + WA, tanpa status kedaluwarsa/versi `pesan_wa.dart:1-2`. Partial.
- Sales order terpisah dari invoice: tidak ada (invoice berfungsi sebagai SO). Partial.

CRM / follow-up
- Prospek → customer `repo:2249-2268`; kebiasaan customer (pola pesan) `repo:2348`; analisis customer `repo:4703`; aktivitas/tugas tindak lanjut per peran dan penagihan bertingkat `tindak_lanjut.dart:1-30`; template chat WA yang bisa diubah `template_chat.dart:1`. Partial: tidak ada pipeline tahap prospek, kampanye, atau email.

HR / Payroll
- Karyawan dengan skema gaji tetap/harian/borongan per pcs, tunjangan, lembur `entities.dart:2831-2860`, `repo:5127,5173-5210`; kasbon dan potong gaji `repo:5141-5160,5214-5240`; bayar gaji = kas keluar kategori "Gaji"; slip teks `repo:8534`. Partial: tidak ada PPh 21, BPJS, absensi (hanya input `hariHadir` `repo:5174`), cuti, rekrutmen.

Reporting / BI
- Dashboard metrik `repo:7574`; grafik per kartu dengan periode pembanding `lib/core/analitik.dart:1-3`; Excel buku kerja PEMBUKUAN & STOCK CUP format Indopack `laporan_indopack*.dart`, `laporan_excel.dart`; ekspor; daftar perlu tindakan harian `perlu_tindakan.dart:1`; peringatan HP (deadline, stok, kirim, piutang, persetujuan, DP) `alert_service.dart:1-3`. Complete; audit mencatat 4 rumus laba berbeda (H6) `docs/AUDIT...:144-151`.

Roles & security
- Peran aplikasi: UserRole SUPER_ADMIN atau OPERATOR, ditentukan dari daftar email/staf tambahan, default SUPER_ADMIN `lib/core/auth_manager.dart:12-37,95-97`; peran tugas OWNER/ADMIN/OPERATOR `tindak_lanjut.dart:11`; tag "OwnerTag" di layar. App Check `app_check_helper.dart`. Callable `buatAkunStafAdmin` (Admin SDK) dan `tandaUpload` (Cloudinary bertanda) `firebase/functions/index.js:67,134`. Log aktivitas & riwayat dokumen `repo:1151,7891`. Partial: peran kasar (2 tingkat), fallback ke SUPER_ADMIN, tidak ada matriks izin per modul.

Integrations
- Firestore sinkron + Hive lokal offline, change log `firestore_sync_manager.dart`, `local_db.dart`, `change_log.dart:1-3`; Cloudinary upload bukti `cloudinary_helper.dart:1-4`; WhatsApp via teks/wa.me `pesan_wa.dart`, `etalase.dart:1203`; Biteship ongkir lewat server `ongkir.dart:1-2`; push/notif HP dan latar (`lib/ui/push_hp.dart`, `notif_latar.dart`), pengingat harian terjadwal `functions/index.js:25`; OCR (`lib/ui/ocr.dart`). Tidak ada integrasi bank API, marketplace, atau pajak. Partial.

Data / backup
- Backup terenkripsi AES-GCM 256 tercatat di Firestore `backup` `backup_service.dart:1-3`; impor pembukaan dari Excel Indopack (posisi awal + transaksi terbuka) `impor_indopack.dart:1-2`; impor customer lama `repo:2231`; hapus data uji / purge `repo:959,1005`. Complete.

Web catalog
- Etalase toko web B2B, sinkron produk dari stok/web API, foto, pasangan tutup `etalase.dart:1,527-741`. Partial/tidak diverifikasi: alur order dari web ke invoice tidak dicek.

### Inferences
- Arsitektur "dokumen operasional → jurnal turunan" (jurnal dihitung ulang dari data sumber) membuat GL selalu konsisten dengan dokumen, tapi tidak ada entri jurnal manual umum yang terlihat.

### Gaps
- Tidak diverifikasi apakah ada jurnal penyesuaian manual di UI `JurnalScreen`.
- Rules Firestore tidak dibaca (pembatasan operator ada di commit 2c33e13 lalu di-revert 789e563 per git log).

## 4. Rantai dokumen dan titik jurnal

### Takeaway
Empat rantai tersambung ke jurnal otomatis (order-to-cash, procure-to-pay, plan-to-produce, record-to-report); hire-to-retire hanya sampai bayar gaji lewat kas.

### Cited Findings
Generator jurnal di `_rencanaJurnalSemua` `indopack_repository.dart:4348-4477`, dipanggil `postingJurnal` `:4515` dan `tutupBuku` `:4590`. Sumber yang diiterasi: semua invoice (`jurnalInvoiceAtauPembukaan(jurnalInvoice(...))` `:4428-4438`), semua kas (`jurnalPenyusutan` + `jurnalKas` `:4440-4450`), semua hutang/piutang (`jurnalHutangPiutang` `:4451-4454`), semua mutasi stok (`jurnalMutasiStok` + `jurnalSelisihReturSupplier` `:4455-4475`).

Order-to-cash
- Draft (statusApproval Draft) → Menunggu Persetujuan (ACC Owner bila margin/diskon) → Disetujui / Ditolak `repo:2506-2613,4003,4057`; statusPesanan Diproses → DP → Lunas (bayar) → Siap Kirim (semua tugas selesai `repo:6040`) → Dikirim → Selesai; Batal `repo:3746`.
- Jurnal: invoice hanya bila Disetujui dan bukan batal `akuntansi.dart:224-225`; per surat jalan Dr 1200 Piutang / Cr 4100 Penjualan + 2300 PPN Keluaran, dan Dr 5100 HPP / Cr 1300 Persediaan senilai `hppKirim` FIFO `akuntansi.dart:237-243`; pembayaran = jurnal kas Dr 1100 / Cr 1200 `akuntansi.dart:437-438`; uang muka sebelum kirim di 2200 Kredit Customer (HTG-REFUND/HTG-LEBIH/HTG-RETUR → Kredit Customer `akuntansi.dart:272-296`); fee marketing Dr 6200 / Cr 2100 `akuntansi.dart:290-291`; ongkir kirim Dr 6100 (kas) atau ditagih ke customer PTG-ONGKIR Dr 1210 / Cr 6100 `akuntansi.dart:297-298`; retur customer RETUR_MASUK Dr 1300 / Cr 5100 `akuntansi.dart:514`.
Procure-to-pay
- PO Dipesan → Dikirim Supplier → Diterima (atau Batal); terima barang MASUK Dr 1300 / Cr 2150 Pembelian Belum Ditagih `akuntansi.dart:495-498`; faktur supplier (statusFaktur) Dr 2150 / Cr 2100 Utang Usaha (+PPN Masukan 1500) `akuntansi.dart:315-320,337`; bayar supplier kas Dr 2100 / Cr 1100 `akuntansi.dart:434-436`; tunai "Pembelian Stok / Kulakan" Dr 2150 / Cr 1100 `akuntansi.dart:458-459`; selisih harga SELISIH_HARGA Dr 1300 atau 5100 / Cr 2150 `akuntansi.dart:522`; retur supplier Dr 2150 / Cr 1300 dan selisih modal FIFO vs kredit → 5300/2150 `akuntansi.dart:502,536-555`, `repo:4458-4473`.
Plan-to-produce
- Invoice siap (DP atau izin tanpa DP) → tugas Menunggu → Proses (mulai, pilih mesin) → Selesai (reject/QC/foto) atau Terkendala → lanjut `repo:3133,5652,5668,8363,8371`. Jurnal: pemakaian bahan KELUAR PEMAKAIAN_PRODUKSI Dr 5100 / Cr 1300 `akuntansi.dart:510-511`; REJECT/SCRAP Dr 5300 / Cr 1300 `akuntansi.dart:516-519`; jasa sablon HTG-SABLON Dr 5200 / Cr 2100 `akuntansi.dart:287-288`; produksi stok PRODUKSI/PRODUKSI_BATAL `akuntansi.dart:499-503`.
Record-to-report
- Kas manual → jurnalKas per kategori (Setoran Modal 3100, Dividen/Pemakaian Owner 3200, Setor PPN 2300, Saldo Awal 3300, Kasbon 1210, aset ≥500rb 1400, lainnya beban per kelompok) `akuntansi.dart:419-475`; penyusutan bulanan Dr 6400 / Cr 1410 `akuntansi.dart:922-961`; opname OPNAME selisih ± Dr/Cr 1300 vs 5300 `akuntansi.dart:525-527`; transfer internal tidak dijurnal `akuntansi.dart:425-427`; kas berstatus belum sah (belum disetujui) tidak dijurnal `akuntansi.dart:193,425`; tutup buku mengunci periode `repo:4581`; laporan L/R, neraca, jurnal.
Hire-to-retire
- Karyawan dibuat/edit `repo:5105` → kasbon (kas "Kasbon karyawan" Dr 1210 `akuntansi.dart:443-445`) → hitung gaji → bayar gaji kas "Gaji" (beban via kelompok beban) + potong kasbon `repo:5214-5240`. Tidak ada rekrut, kontrak, absensi, PPh 21/BPJS, atau offboarding.

### Inferences
- Jurnal tidak dibuat saat kejadian, tetapi saat `postingJurnal` dijalankan (di HP pembukuan, menurut `status_jurnal.dart:1-3`); laporan HP lain bisa tertinggal.

### Gaps
- Tidak dibaca isi `jurnalInvoiceAtauPembukaan` (impor pembukaan) secara detail.

## 5. Apa yang jelas belum ada dibanding ERP standar?

### Takeaway
Gap terbesar: aset tetap (register), pajak lengkap (PPh/e-Faktur), payroll pajak/absensi, multi-gudang dan UoM, maintenance mesin, QC formal, RFQ/approval PO, quotation sebagai dokumen, multi-currency, COA yang bisa diubah, dan izin per modul.

### Cited Findings
- Quotation: hanya Draft invoice + WA `pesan_wa.dart:1-2`, rute `penawaran` → `BuatInvoiceScreen` `routes.dart`. Partial.
- Multi-gudang: tidak ada field lokasi stok (grep `gudang|lokasi|warehouse` di entities hanya mengenai Customer/Prospek `entities.dart:548,2650`). Absent.
- UoM: hanya `uomDusToPcs` `entities.dart:24`. Partial.
- Fixed assets: hanya kategori kas + penyusutan otomatis aturan tetap `akuntansi.dart:914-961`. Partial.
- Maintenance mesin: hanya catat berhenti + OEE `repo:6485-6507`; tidak ada jadwal perawatan/preventive. Absent (maintenance) / partial (downtime).
- Budget: anggaran beban per kategori `repo:5281`, `laporan.dart:325`. Partial.
- Payroll tax: grep `pph|bpjs` di repo dan `gaji.dart` tidak menemukan apa pun. Absent.
- COA dapat dikonfigurasi: akun konstanta `akuntansi.dart:30-89`. Absent.
- Peran/izin granular: 2 peran `auth_manager.dart:12-37`. Partial.
- Multi-currency, multi-company, lot/serial, kedaluwarsa, RFQ, purchase requisition, landed cost sebagai dokumen terpisah (ongkir dibagi rata per pcs P2 `docs/AUDIT...:190`), nota kredit supplier (P7): tidak ditemukan.
- Temuan audit terbuka yang mempengaruhi kelengkapan: H1 modal tutup bundel, H2 harga master usang, P1 ongkir dobel, H7 pivot nett profit `docs/AUDIT_INTEGRASI_ODOO_2026-11.md:80,99,155,178` (status perbaikan tidak dicek terhadap commit terbaru).

### Inferences
- Untuk pabrik sablon cup B2B satu lokasi, cakupan sudah setara modul Odoo inti Sales/Purchase/Inventory/MRP-ringan/Accounting; gap lebih ke kepatuhan (pajak, payroll) dan skala (multi-gudang, izin).

### Gaps
- Tidak dicek apakah temuan audit H1/H2/P1 sudah diperbaiki (mis. `hpp_baris.dart:1-2` menyebut perbaikan H1, `batas_kredit.dart:1` perbaikan M1, `neraca_jurnal.dart:1` perbaikan A2, `menunggu_barang.dart:1` S2).
- `docs/RENCANA_IMPLEMENTASI_2026-11.md` dan `graphify-out/GRAPH_REPORT.md` tidak dibaca (batas jumlah panggilan alat).
