# Laporan Penyelesaian Batch 7 (P2) — Perilaku Tidak Konsisten & Utang Teknis (H1 s/d H15)

**Tanggal Selesai:** 16 November 2026  
**Sumber Rencana:** [`docs/TUGAS_AGY_2026-11-B7_P2.md`](TUGAS_AGY_2026-11-B7_P2.md)  
**Status:** ✅ **SELESAI (15 / 15 tugas tuntas)**

---

## Ringkasan Verifikasi Akhir Suite

| Pemeriksaan | Hasil Aktual | Catatan |
|---|---|---|
| `dart analyze lib test` | **0 issues found** (`No issues found!`) | Bersih tanpa warning atau error |
| `flutter test` (penuh) | **707 / 707 lulus (100% hijau)** | Seluruh suite unit, integrasi, akuntansi, dan tampilan lulus setelah commit H15 (`c056f3a`) |
| `node --test rules.test.js rules_matriks.test.js` | **10 lulus, 0 gagal, 3 skip** | 3 skenario interaktif emulator di-skip (butuh `FIRESTORE_EMULATOR_HOST` / JDK 21+) |

---

## Rincian Tugas H1 s/d H15

### H1 (P2-1): Cek Ulang Stok Fisik & Terpesan Saat `approveInvoice`
- **Commit:** `6d1d418` (`perbaikan(invoice): approveInvoice cek ulang stok fisik dan terpesan sebelum menyetujui`)
- **Perubahan:** Memanggil `pastikanStokInvoice(invoiceId)` di `IndopackRepository.approveInvoice` (`lib/core/indopack_repository.dart`) sebelum status diubah ke `Disetujui`.
- **Test:** [`test/approve_invoice_cek_stok_test.dart`](../test/approve_invoice_cek_stok_test.dart) — stok cukup saat pengajuan lalu termakan pesanan lain saat ACC → ditolak dan status tetap `Menunggu Persetujuan`.

### H2 (P2-2): Penyeragaman Alur DP Form Awal vs Jalur Bayar Biasa
- **Commit:** `c7fe92a` (`perbaikan(invoice): penyeragaman alur DP saat buat invoice dengan validasi periode dan status bayar`)
- **Perubahan:** Menyeragamkan validasi bukti transfer, kunci periode `_cekPeriode`, dan kalkulasi `statusSetelahBayar` pada `_confirmInvoiceInTransaction` di `lib/core/indopack_repository.dart`.
- **Test:** [`test/dp_seragam_test.dart`](../test/dp_seragam_test.dart).

### H3 (P2-3): Produk dengan Modal ≤ 0 Otomatis Ditahan untuk ACC Owner
- **Commit:** `e5b3eac` (`perbaikan(invoice): modal nol menahan approval dengan alasan modal barang belum diisi`)
- **Perubahan:** Memperluas `_perluAccOwner` dan `alasanPerluApproval` di `lib/core/indopack_repository.dart` agar produk dengan `totalModalPerPcs <= 0` atau `hargaBeli <= 0` ditahan dengan alasan `"Modal barang belum diisi"`.
- **Test:** [`test/modal_nol_acc_test.dart`](../test/modal_nol_acc_test.dart) + penyesuaian fixture regresi lama pada `a34e6e7` ([`test/repository_integration_test.dart`](../test/repository_integration_test.dart), [`test/menunggu_barang_test.dart`](../test/menunggu_barang_test.dart)).

### H4 (P2-4): Fallback Kapasitas Jadwal Produksi Default 7 Jam Kerja Efektif
- **Commit:** `ba98905` (`perbaikan(jadwal): fallback kapasitas menghitung dari jamKerjaHarian, default 7 jam kerja efektif`)
- **Perubahan:** Memperbarui default `jamKerjaPerHari = 7.0`, parsing `jamKerjaHarian` (`09:00-17:00;12:00-13:00` → 7 jam efektif), dan fallback di `lib/core/entities.dart`, `lib/core/jadwal_produksi.dart`, serta `lib/core/indopack_repository.dart`.
- **Test:** [`test/jadwal_produksi_test.dart`](../test/jadwal_produksi_test.dart) + penyesuaian fixture [`test/kotlin_lain_port_test.dart`](../test/kotlin_lain_port_test.dart) pada `a34e6e7`.

### H5 (P2-5): `tambahBarangPesanan` Cek Stok di Level Repository
- **Commit:** `b663fd8` (`perbaikan(penjualan): tambahBarangPesanan memanggil pastikanStokCukup di level repository`)
- **Perubahan:** Memanggil `await pastikanStokCukup({kodeBarang: qty})` di `IndopackRepository.tambahBarangPesanan` (`lib/core/indopack_repository.dart`) sebelum baris pesanan ditambahkan.
- **Test:** [`test/tambah_barang_stok_test.dart`](../test/tambah_barang_stok_test.dart) + penyesuaian fixture stok [`test/repository_kotlin_port_test.dart`](../test/repository_kotlin_port_test.dart) pada `a34e6e7`.

### H6 (P2-6): `ambilStokFifo` Mengembalikan Informasi Defisit Eksplisit
- **Commit:** `7b7e6bc` (`perbaikan(stok): ambilStokFifo mengembalikan informasi defisit secara eksplisit dan peringatan batch`)
- **Perubahan:** Memperbarui hasil pengambilan FIFO di `lib/core/indopack_repository.dart` agar mengembalikan jumlah defisit dan menandai jika batch tidak mencukupi.
- **Test:** [`test/ambil_stok_fifo_defisit_test.dart`](../test/ambil_stok_fifo_defisit_test.dart).

### H7 (P2-7): Migrasi Pengenalan Sumber Transaksi Jurnal ke Field Terstruktur
- **Commit:** `a5bca91` (`perbaikan(jurnal): migrasi pengenalan sumber transaksi jurnal ke field terstruktur sumberTipe, sumberId, dan invoiceId`)
- **Perubahan:** Menambah `sumberTipe`, `sumberId`, dan `invoiceId` pada `StockMovementEntity` dan `HutangPiutangEntity` (`lib/core/entities.dart`, `lib/core/entities_json.g.dart`) serta `migrasiSumberTransaksiJurnal()` di `lib/core/indopack_repository.dart`.
- **Test:** [`test/sumber_transaksi_terstruktur_test.dart`](../test/sumber_transaksi_terstruktur_test.dart).

### H8 (P2-8): Optimasi Posting Jurnal O(N) dengan Indeks `taskInvoiceRefs` & Retur
- **Commit:** `b35404a` (`perbaikan(jurnal): optimasi indeks taskInvoiceRefs dan retur supplier menjadi O(N) pada posting jurnal`)
- **Perubahan:** Membangun peta indeks satu kali sebelum iterasi posting di `_rencanaJurnalSemua` (`lib/core/indopack_repository.dart`).
- **Test:** [`test/posting_jurnal_performa_test.dart`](../test/posting_jurnal_performa_test.dart).

### H9 (P2-9): Alokasi Ongkir Pembelian Memakai Largest Remainder Method
- **Commit:** `5ad50da` (`perbaikan(pembelian): alokasi ongkir per baris memakai largest remainder method tanpa selisih pembulatan`)
- **Perubahan:** Menambah fungsi `alokasiOngkirBaris` dengan metode Hare-Niemeyer (Largest Remainder Method) di `lib/core/pembelian.dart` dan menerapkannya pada `terimaPo` agar `sum(alokasi) == ongkir` tepat hingga satuan rupiah.
- **Test:** [`test/alokasi_ongkir_largest_remainder_test.dart`](../test/alokasi_ongkir_largest_remainder_test.dart).

### H10 (P2-10): Penanganan Galat Permanen Sinkronisasi (`antreanKirimUlang`)
- **Commit:** `690e00b` (`perbaikan(sinkron): galat permanen ditandai dan tidak masuk antrean kirim ulang tanpa batas`)
- **Perubahan:**
  - `lib/core/catat_galat.dart`: menambah `permanen` pada `GalatTercatat`, fungsi `galatPermanen(Object e)` (`permission-denied`, `invalid-argument`, `not-found`), dan callback `saatGalatPermanen`; galat permanen tetap memanggil `saatBarisGagal` untuk rollback selisih stok lokal tanpa dimasukkan ke `antreanKirimUlang`.
  - `lib/ui/screens/galat_sinkron.dart`: menampilkan label `· ditolak permanen` pada rincian galat.
  - `test/local_db_test.dart`: menyesuaikan kode simulasi retry antrean menjadi `'aborted'`.
- **Test:** [`test/galat_permanen_sync_test.dart`](../test/galat_permanen_sync_test.dart).

### H11 (P2-11): Optimistic Locking (`versi`) di Invoice, HutangPiutang, & PurchaseOrder
- **Commit:** `3f4e632` (`perbaikan(sinkron): tambah optimistic locking versi pada invoice, hutang piutang, dan PO`)
- **Perubahan:**
  - `lib/core/entities.dart` & `lib/core/entities_json.g.dart`: menambahkan `final int versi = 1` di semua 6 titik entitas + 2 titik JSON untuk `InvoiceEntity`, `HutangPiutangEntity`, dan `PurchaseOrderEntity` dengan pembacaan data lama aman (`?? 1`).
  - `lib/core/change_log.dart`: menambahkan hook `saatTimpa` pada `TrackedMap<V>`.
  - `lib/core/indopack_repository.dart`: memasang `_periksaDanNaikkanVersi` (auto-increment `versi` saat update valid, melempar `StateError` jika `baru.versi < lama.versi`), menjaga `upsertInvoice`/`upsertHutangPiutang`/`upsertPurchaseOrder` untuk sinkron remote, serta memperbaiki pembacaan ulang `currentInv` pada `recordInvoicePaymentWithProof` dan rollback `kirimPesanan`.
  - `firebase/firestore.rules` (ditulis via subagent `firestore-rules-author`) & `firebase/functions/rules_matriks.test.js`: menambahkan fungsi `versiSah()`, menerapkannya pada update `/invoices/{id}`, menambahkan blok `/debts/{id}` & `/purchase_orders/{id}`, dan mengecualikannya dari aturan catch-all.
- **Test:** [`test/optimistic_locking_versi_test.dart`](../test/optimistic_locking_versi_test.dart) & `node --test firebase/functions/rules_matriks.test.js`.

### H12 (P2-12): Penguncian Periode Tutup Buku di Server Rules (`system/tutup_buku`)
- **Commit:** `5f52e86` (`perbaikan(akuntansi): kunci periode tutup buku di server rules dan sinkron system/tutup_buku`)
- **Perubahan:**
  - `lib/core/firestore_sync_manager.dart` & `lib/core/indopack_repository.dart`: menambah `FirestoreSyncManager.syncTutupBuku(String tanggalKunci)` yang dipanggil dari `tutupBuku(...)` untuk menulis `system/tutup_buku`.
  - `firebase/firestore.rules` (via subagent `firestore-rules-author`) & `firebase/functions/rules_matriks.test.js`: menambah `tanggalKunciTutupBuku()`, `periodeTerbuka(tgl)`, dan `dokumenPeriodeTerbuka()` pada update/delete `invoices` dan `cashflow_transactions`, serta membatasi penulisan `system/tutup_buku` hanya untuk `isOwner()`.
- **Test:** [`test/tutup_buku_server_lock_test.dart`](../test/tutup_buku_server_lock_test.dart) & `node --test firebase/functions/rules_matriks.test.js`.

### H13 (P2-13): Pembayaran Atomik Memakai `WriteBatch`
- **Commit:** `d28c822` (`perbaikan(pembayaran): tulis pembayaran invoice dan hutang piutang secara atomik lewat WriteBatch`)
- **Perubahan:**
  - `lib/core/firestore_sync_manager.dart`: menambahkan `commitPaymentBatch(...)` untuk menulis `payment`, `cashflow`, `invoice`, `hutangLebihBayar`, dan/atau `hutangPiutang` dalam satu `WriteBatch`.
  - `lib/core/indopack_repository.dart`: mengubah `recordInvoicePaymentWithProof` (sekaligus `recordPayment`) dan `recordHutangPiutangPayment` untuk melakukan commit `WriteBatch` sebelum memutasi `db.store`, serta menghapus entri dari `db.log.upsert` bila `committedToCloud == true` agar tidak terjadi dorongan ganda yang memicu konflik `versiSah()`.
- **Test:** [`test/pembayaran_atomik_batch_test.dart`](../test/pembayaran_atomik_batch_test.dart).

### H14 (P2-14): Prosedur Backup Otomatis Terjadwal Firestore & PITR 7 Hari
- **Commit:** `298d97e` (`docs(operasional): prosedur backup harian terjadwal Firestore, PITR 7 hari, dan pemulihan bencana`)
- **Perubahan:**
  - [`docs/HANDOFF.md`](HANDOFF.md): mendokumentasikan perintah `gcloud` & langkah Console untuk mengaktifkan PITR 7 hari (`--enable-pitr`), jadwal backup harian retensi 14 hari, skenario *Disaster Recovery* (`gcloud firestore export --snapshot-time` dan `gcloud firestore databases restore`), dan checklist verifikasi akuntansi/stok pasca-restorasi.
  - [`docs/PAGAR_BIAYA_GCP_FIREBASE.md`](PAGAR_BIAYA_GCP_FIREBASE.md): menambahkan rincian komponen biaya PITR, jadwal backup retensi 14 hari, dan pagar anggaran.

### H15 (P2-15): Termin Bawaan Customer Otomatis Mengisi `dueDate` Invoice
- **Commit:** `c056f3a` (`perbaikan(invoice): salin termin bawaan customer ke dueDate invoice otomatis dengan hari kerja`)
- **Perubahan:**
  - `lib/core/entities.dart`: menambah parameter opsional `int? terminHari` di constructor `CustomerEntity` serta getter `terminHari`, `defaultPaymentTermDays`, dan `kodeTerminDefault`.
  - `lib/core/indopack_repository.dart`: menambah `hitungDueDateTermin(...)` berbasis `JadwalProduksi.majuHariKerja(...)` serta helper `_terapkanTerminBawaan(...)` di `saveDraftInvoice` dan `_confirmInvoiceInTransaction`.
  - `lib/ui/screens/buat_invoice.dart`: mengisi `_tanpaDp`, menampilkan tanggal `Jatuh tempo bayar` untuk termin tempo, dan mengirim `dueDate` hasil `hitungDueDateTermin` saat menyimpan invoice.
- **Test:** [`test/termin_customer_duedate_test.dart`](../test/termin_customer_duedate_test.dart).

---

## Tindakan & Pertanyaan untuk Owner

1. **Deploy Rules Firestore (H11 & H12)**: Perubahan aturan keamanan di [`firebase/firestore.rules`](../firebase/firestore.rules) belum di-deploy ke server produksi sesuai aturan kerja (`indopacklestari56`). Setelah ditinjau dan (opsional) diuji dengan Firestore Emulator (JDK 21+), Owner dapat menjalankan:
   ```bash
   firebase deploy --only firestore:rules
   ```
2. **Aktivasi Backup Terjadwal & PITR 7 Hari (H14)**: Owner perlu menjalankan perintah `gcloud` (atau mengaktifkan lewat Firebase Console -> Firestore -> Backups) satu kali pada proyek Blaze `indopack-lestari` sesuai panduan di [`docs/HANDOFF.md`](HANDOFF.md).
3. **Konfirmasi Pengerjaan Batch Berikutnya**: Apakah Owner ingin langsung melanjutkan ke **Batch 8 (P3: arsitektur `LedgerRepository`, `StockRepository`, `Rupiah = int`, dll.)**, atau menjawab **daftar pertanyaan K1–K14 (Batch 10)** terlebih dahulu?
