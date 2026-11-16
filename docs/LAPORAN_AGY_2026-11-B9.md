# Laporan Penyelesaian Batch 9 — Sisa T-Tasks & Rekonsiliasi (J1 s/d J14, kecuali J7)

**Tanggal Selesai:** 16 November 2026  
**Sumber Rencana:** [`docs/TUGAS_AGY_2026-11-B9_SISA.md`](TUGAS_AGY_2026-11-B9_SISA.md)  
**Status:** ✅ **SELESAI (13 / 13 tugas siap eksekusi tuntas; J7 menunggu keputusan owner K9)**

---

## Ringkasan Verifikasi Akhir Suite

| Pemeriksaan | Hasil Aktual | Catatan |
|---|---|---|
| `dart analyze lib test` | **0 issues found** (`No issues found!`) | Bersih tanpa warning atau error di seluruh `lib/` dan `test/` |
| `flutter test` (penuh) | **737 / 737 lulus (100% hijau)** | Seluruh suite unit, integrasi, akuntansi, dan widget UI lulus setelah commit `J14` (`fcb4cd8`) |

---

## Rincian Tugas J1 s/d J14

### J1 (T10): Supplier Terhubung Lewat `supplierId` Saat Ganti Nama
- **Commit:** `fad917e` (`fix(supplier): hubungkan PO, hutang, dan ringkasan vendor lewat supplierId saat ganti nama (J1)`)
- **Perubahan:**
  - [`lib/core/indopack_repository.dart`](../lib/core/indopack_repository.dart): memperbarui `getVendorSummary` agar mencocokkan PO dan hutang belum lunas melalui `supplier.id` / `h.pihakId` / `idSupplierDari` serta menghitung sisa menggunakan `sisaHutangPiutang`, dan `leadTimeSupplier()` resolving nama supplier terbaru dari `po.supplierId`.
  - [`lib/core/stock_repository.dart`](../lib/core/stock_repository.dart): meneruskan `supplierId` canonical (`idSupplierDari`) pada `StockMovementEntity` dan `recordIncomingStockBatch` di `processExcelRestockRows`.
- **Test:** [`test/retur_supplier_rename_test.dart`](../test/retur_supplier_rename_test.dart).

### J2 (T11): Jembatan Rekonsiliasi Laba Master List vs Laba Rugi Jurnal
- **Commit:** `bb1ec76` (`feat(laporan): tambah jembatan rekonsiliasi laba Master List vs Laba Rugi jurnal (J2)`)
- **Perubahan:**
  - Membuat [`lib/core/rekonsiliasi_laba.dart`](../lib/core/rekonsiliasi_laba.dart) berisi `RekonsiliasiLabaBulanan` dan `RekonsiliasiLabaExtension.rekonsiliasiLaba(dari, sampai)` yang menguraikan `labaMasterList`, `koreksiBiayaNyata`, `koreksiWaktuDanDiskon`, serta `selisihFakturDanLain` menuju `labaRugiJurnal` (`selisihAkhir == 0`).
  - Mengekspor `rekonsiliasi_laba.dart` di `indopack_repository.dart` dan `main.dart`, serta menambahkan sheet `'Rekonsiliasi Laba'` di [`lib/core/laporan_excel.dart`](../lib/core/laporan_excel.dart).
- **Test:** [`test/rekonsiliasi_laba_test.dart`](../test/rekonsiliasi_laba_test.dart).

### J3 (T13): Perbandingan Harga Bersih Supplier + Tanggal Datang vs Tanggal Butuh
- **Commit:** `4343613` (`feat(pembelian): urutkan perbandingan supplier berdasar harga bersih dan tanggal datang vs butuh (J3)`)
- **Perubahan:** Menambah `supplierId`, `leadTimeHari`, `tanggalDatang`, `tanggalButuh`, dan getter `terlambatDariButuh` pada `HargaSupplierBarang`, serta parameter `{String? tanggalButuh, String? hariIni}` dan perhitungan jadwal kedatangan di `bandingHargaSupplier` ([`lib/core/indopack_repository.dart`](../lib/core/indopack_repository.dart)).
- **Test:** [`test/harga_supplier_test.dart`](../test/harga_supplier_test.dart).

### J4 (T17): Jadwal Tentatif Pesanan Belum DP di `cekKapasitas` & `GanttProduksiScreen`
- **Commit:** `5d6a9a7` (`feat(jadwal): tampilkan bar tentatif pudar di Gantt produksi tanpa menggeser order pasti (J4)`)
- **Perubahan:** Memperbarui [`lib/ui/screens/gantt_produksi.dart`](../lib/ui/screens/gantt_produksi.dart) agar mengenali tugas tentatif lewat `tentatif || status == 'TENTATIF' || id.startsWith('TENTATIF-')`, merender bar berwarna pudar (`withValues(alpha: 0.55)`), dan memberi label `(Tentatif)`.
- **Test:** [`test/jadwal_tentatif_acc_test.dart`](../test/jadwal_tentatif_acc_test.dart) (`cekJadwalPesanan` + widget test `GanttProduksiScreen`).

### J5 (T18a/b): Pecah Tugas Produksi Besar — Screen Hanya di Lot 1 & Peringatan > 2 Hari
- **Commit:** `fa16142` (`fix(produksi): pastikan jam screen lot pecahan tetap nol setelah lot pertama selesai dan beri peringatan order besar (J5)`)
- **Perubahan:**
  - [`lib/core/indopack_repository.dart`](../lib/core/indopack_repository.dart): memastikan `jamTask` tetap mengenali lot pecahan lanjutan (`isLotPecahan`) sehingga `tanpaScreen` tetap `true` walaupun Lot 1 sudah berstatus `'Selesai'`.
  - [`lib/core/pecah_tugas.dart`](../lib/core/pecah_tugas.dart): menambahkan `peringatanOrderBesar(task, [aturan])` ketika jam melebihi kapasitas 2 hari kerja.
- **Test:** [`test/pecah_tugas_test.dart`](../test/pecah_tugas_test.dart).

### J6 (T25): Tombol `"Lihat jurnal"` dari Detail Invoice, PO, dan Kas ke Jurnal Terfilter
- **Commit:** `931a9a2` (`feat(ui): lengkapi filter Lihat jurnal untuk invoice, PO, dan transaksi kas (J6)`)
- **Perubahan:** Memperluas filter `_JurnalScreenState` di [`lib/ui/screens/laporan.dart`](../lib/ui/screens/laporan.dart) untuk mencocokkan ID internal (`inv.id`, `po.id`, `hutangPiutangs.id`, `nomorFaktur`, `jurnal.kunci`, `b.pesanan`) di samping teks nomor dokumen agar semua jurnal terkait tampil saat dibuka dari `OrderDetailScreen`, `PODetailScreen`, maupun detail kas di `CashflowScreen`.
- **Test:** [`test/lihat_jurnal_navigasi_test.dart`](../test/lihat_jurnal_navigasi_test.dart) (3 widget test navigasi end-to-end).

### J7 (T24b): Harga Customer Satu Sumber — **DILEWATI (MENUNGGU KEPUTUSAN OWNER K9)**
- Sesuai instruksi di `docs/TUGAS_AGY_2026-11-B9_SISA.md`, `J7` belum dikerjakan karena menunggu keputusan owner (`K9`).

### J8 (T29): Alokasi Ongkir Pabrik ke HPP Batch (Proporsional Nilai + Opsi Manual Per Baris)
- **Commit:** `2381890` (`feat(pembelian): dukung alokasi ongkir proporsional nilai barang dan manual per baris pada terimaPo (J8)`)
- **Perubahan:** Menambahkan `ongkirManual` pada `BarisTerima` dan dukungan parameter `manual` dengan validasi kesesuaian total ongkir di `alokasiOngkirBaris` ([`lib/core/pembelian.dart`](../lib/core/pembelian.dart)).
- **Test:** [`test/alokasi_ongkir_largest_remainder_test.dart`](../test/alokasi_ongkir_largest_remainder_test.dart).

### J9 (T30): Retur ke Supplier Terhubung ke PO sebagai Nota Kredit & Jurnal Balik
- **Commit:** `547fdfa` (`fix(pembelian): hubungkan nota kredit retur supplier ke sisa hutang PO dan jurnal balik (J9)`)
- **Perubahan:** Menambah parameter opsional `poId` pada `returKeSupplier` di [`lib/core/retur_supplier.dart`](../lib/core/retur_supplier.dart), memprioritaskan pemotongan hutang PO terkait sebelum jatuh ke hutang terlama, dan menyimpan nota kredit melalui `saveHutangPiutang`.
- **Test:** [`test/retur_supplier_rename_test.dart`](../test/retur_supplier_rename_test.dart).

### J10 (T33): Field Terstruktur `List<ResepBahan>` pada `ProductEntity`
- **Commit:** `52fbaee` (`feat(produk): tambah field terstruktur List<ResepBahan> pada ProductEntity dengan fallback catatan lama (J10)`)
- **Perubahan:**
  - [`lib/core/entities.dart`](../lib/core/entities.dart) & [`lib/core/entities_json.g.dart`](../lib/core/entities_json.g.dart): menambah `ResepBahan`, `bacaResepDariCatatan`, dan field `List<ResepBahan> resepBahan` (default `const []`) + `resepDenganCadangan` dengan kompatibilitas penuh data JSON/Firestore lama.
  - [`lib/core/indopack_repository.dart`](../lib/core/indopack_repository.dart): mengintegrasikan `resepBahan` ke `_bahanResepUntuk`.
- **Test:** [`test/resep_bahan_terstruktur_test.dart`](../test/resep_bahan_terstruktur_test.dart).

### J11 (Sisa T9): Koreksi HPP Master List untuk Batch Terjual Saat Selisih Faktur Supplier
- **Commit:** `55d2ddf` (`fix(laporan): perbarui HPP Master List untuk batch yang sudah terjual saat ada selisih faktur supplier (J11)`)
- **Perubahan:** Memperbaiki fallback dasar HPP pada `terapkanSelisihFaktur` ([`lib/core/selisih_faktur.dart`](../lib/core/selisih_faktur.dart)), mengikutsertakan baris `TUTUP` berdiri sendiri di `biayaPerBaris` ([`lib/core/akuntansi.dart`](../lib/core/akuntansi.dart)), serta memakai `nyataCup` / `hppFifoPerPcs` pada `_masterlist` ([`lib/core/laporan_excel.dart`](../lib/core/laporan_excel.dart)) dan `rekonsiliasiLaba` ([`lib/core/rekonsiliasi_laba.dart`](../lib/core/rekonsiliasi_laba.dart)).
- **Test:** [`test/selisih_faktur_test.dart`](../test/selisih_faktur_test.dart).

### J12 (Sisa T14): Cek Konsistensi `Piutang Usaha vs sisa invoice` Beserta Daftar Invoice Selisih
- **Commit:** `9597022` (`feat(akuntansi): tampilkan daftar invoice penyebab selisih pada cek konsistensi Piutang Usaha (J12)`)
- **Perubahan:** Memperluas `laporanJurnal` di [`lib/core/ledger_repository.dart`](../lib/core/ledger_repository.dart) untuk membandingkan saldo akun `1200` per `b.pesanan` terhadap piutang operasional masing-masing invoice, dan mencantumkan nomor invoice penyebab pada catatan `CekKonsistensi`.
- **Test:** [`test/cek_konsistensi_piutang_test.dart`](../test/cek_konsistensi_piutang_test.dart).

### J13 (R3): Pencocokan Mutasi Bank Ketat (Nominal Persis + ±3 Hari Kerja, Tanpa Dobel Pasang)
- **Commit:** `1d96a62` (`feat(rekonsiliasi): dukung toleransi 3 hari kerja dan cegah dobel pasang mutasi bank ke invoice (J13)`)
- **Perubahan:**
  - [`lib/core/mutasi_bank.dart`](../lib/core/mutasi_bank.dart): menambah `selisihHariKerja` dan `_cocokMutasiDanKas` dengan toleransi `±3` hari kerja (Senin–Jumat).
  - [`lib/core/mutasi_bayar.dart`](../lib/core/mutasi_bayar.dart): menambahkan `pasangkanMutasiKeInvoice()` (1-ke-1 tanpa dobel pasang ke invoice yang sama) dan `lunasiOtomatisDariMutasi()`.
- **Test:** [`test/pencocokan_mutasi_ketat_test.dart`](../test/pencocokan_mutasi_ketat_test.dart).

### J14 (R4/R6): Cek Saldo Akhir Rekening Koran + Mutasi `belumCocok` + Sinkronisasi Mutasi
- **Commit:** `fcb4cd8` (`feat(rekonsiliasi): sertakan daftar mutasi belum cocok pada cekSaldoRekeningKoran dan sinkronkan mutasi (J14)`)
- **Perubahan:** Menambah daftar `belumCocok` di `RekonsiliasiSaldoInfo` pada `cekSaldoRekeningKoran` dan menyinkronkan mutasi baru/terpasang ke cloud lewat `syncClient.syncDoc('bank_mutations', ...)` pada [`lib/core/mutasi_bank.dart`](../lib/core/mutasi_bank.dart), serta menampilkan jumlah mutasi belum cocok pada `RekonsiliasiScreen` ([`lib/ui/screens/uang.dart`](../lib/ui/screens/uang.dart)).
- **Test:** [`test/cek_saldo_bank_test.dart`](../test/cek_saldo_bank_test.dart).

---

## Tindak Lanjut untuk Owner

1. **Batch 10 (Keputusan Owner K1–K14, termasuk K9 → J7):** Tugas `J7` (`harga customer satu sumber`) siap dikerjakan segera setelah keputusan `K9` ditetapkan.
2. **Batch Web (`B-WEB`):** Pembuatan/penyelarasan Dashboard Admin Web App siap dilanjutkan setelah `K1–K14` atau sesuai arahan berikutnya.
