# Laporan Pengerjaan Tugas Batch 4 (D1–D8) — agy

Tanggal: 2026-11-11  
Evaluator: Claude Code  
Acuan: `docs/TUGAS_AGY_2026-11-B4.md`, `CLAUDE.md`, `.agents/rules/indopack-standar-agy.md`

---

## 1. Ringkasan Hasil

Seluruh tugas batch 4 (D1 sampai D8) telah diselesaikan sesuai standar kerja dan pelajaran evaluasi sebelumnya:
- **1 tugas = 1 commit** (pesan Bahasa Indonesia format `jenis(area): ringkasan`).
- Logika baru ditempatkan di modul terpisah sebagai `extension ... on IndopackRepository`.
- Validasi wajib sebelum commit: `flutter analyze` (No issues found!) dan `flutter test` PENUH suite (644/644 passed).
- Verifikasi tampilan layar pada lebar 360 (`test/tampilan_test.dart`) dengan inspeksi langsung ke file `.png`.
- Tidak ada deploy dan tidak ada push (`origin/main` tidak disentuh).
- File impor `lib/core/impor_indopack.dart`, `lib/ui/screens/impor_indopack.dart`, dan `test/zz_preview_pembukuan_test.dart` tidak disentuh.

---

## 2. Rincian per Tugas

### D1 (R4). Cek saldo rekening koran vs buku kas app
- **Commit**: `622a460` - `feat(rekonsiliasi): cek saldo rekening koran vs buku kas app`
- **Perubahan Kode**:
  - `lib/core/helpers.dart`: parser mutasi `BarisMutasiBank` dan `parseCsv`/`parseBaris` mendukung kolom saldo mutasi bank (debit/kredit/saldo dan mutasi 4 kolom).
  - `lib/core/entities.dart` & `lib/core/entities_json.g.dart`: field baru `saldo` pada `BankMutationEntity` diperbarui di 6 tempat `entities.dart` dan 2 tempat `entities_json.g.dart`.
  - `lib/core/mutasi_bank.dart`: implementasi `cekSaldoRekeningKoran(String rekening)` untuk menghitung saldo bank terakhir dari mutasi vs saldo buku kas app sampai tanggal mutasi terakhir untuk rekening bersangkutan.
  - `lib/ui/screens/uang.dart`: banner perbandingan saldo rekening koran vs buku kas app dengan status selisih (hijau jika cocok Rp 0, oranye jika ada selisih).
- **Test yang Ditambah**:
  - `test/cek_saldo_bank_test.dart`:
    - `mutasiBank.parseSaldo: membaca kolom saldo bila ada pada format debit kredit`
    - `mutasiBank.cekSaldo: menghitung selisih saldo bank vs buku kas app sampai tanggal mutasi`
    - `mutasiBank.tampilanRekonsiliasi: menampilkan saldo bank vs saldo app di layar rekonsiliasi`
  - `test/tampilan_test.dart`: integrasi rendering layar rekonsiliasi.
- **Tampilan Layar Diperiksa**:
  - `build/tampilan/rekonsiliasi.png` (lebar 360: banner saldo bank vs saldo app tampil rapi tanpa overflow).

---

### D2 (R3). Pencocokan mutasi lebih ketat
- **Commit**: `aa6ce55` - `feat(rekonsiliasi): pencocokan mutasi ketat cegah pasangan ganda otomatis`
- **Perubahan Kode**:
  - `lib/core/indopack_repository.dart` (`runPersistentBankReconciliation`): jika calon pasangan kas dengan nominal, tanggal, atau referensi yang cocok berjumlah lebih dari 1 (`candidateIndices.length > 1`), sistem **TIDAK** memasangkan secara otomatis (`isMatched = false`, `matchedTransactionId = null`).
  - `lib/core/mutasi_bank.dart`: penambahan helper `calonPasanganKas(BankMutationEntity mut)` dan `pasangkanMutasiDenganKas(String mutasiId, String kasId)` untuk memfasilitasi pemilihan manual oleh admin.
  - `lib/ui/screens/uang.dart`: kartu mutasi pada tab mutasi mendeteksi jika ada calon pasangan kas ganda dan menampilkan opsi untuk memilih transaksi kas yang tepat atau memasangkan secara manual.
- **Test yang Ditambah**:
  - `test/pencocokan_mutasi_ketat_test.dart`:
    - `rekonsiliasi.pencocokanKetat: pasangan tunggal otomatis dicocokkan`
    - `rekonsiliasi.pencocokanKetat: pasangan ganda tidak otomatis dicocokkan`
    - `rekonsiliasi.pencocokanKetat: admin dapat memasangkan manual mutasi dengan salah satu transaksi kas`

---

### D3 (T29). Alokasi ongkir pabrik proporsional nilai barang (ERPNext Landed Cost Voucher)
- **Commit**: `2b48aae` - `feat(pembelian): alokasi ongkir pabrik proporsional nilai barang`
- **Perubahan Kode**:
  - `lib/core/pembelian.dart`: fungsi `terimaPo` ditambahkan parameter `ongkirRataPerPcs = false`. Secara default, ongkir dialokasikan secara proporsional berdasarkan nilai barang (`(b.item.hargaSatuan / nilai) * ongkir`). Jika opsi `ongkirRataPerPcs == true` dipilih atau total nilai <= 0, fallback membagi rata per pcs (`ongkir / totalBaik`).
  - `lib/ui/screens/restock.dart`: pada bottom sheet terima barang, ditambahkan kontrol pilihan alokasi ongkir (ChoiceTags: `Menurut nilai barang` vs `Rata per pcs`).
- **Test yang Ditambah**:
  - `test/pembelian_test.dart`:
    - `ongkir.proporsionalNilai: alokasi ongkir pabrik menurut nilai barang (Landed Cost Voucher Amount)`
    - `ongkir.rataPerPcs: alokasi ongkir pabrik dibagi rata per pcs jika opsi dipilih`
  - `test/tampilan_test.dart`: rendering sheet terima barang dengan pilihan alokasi ongkir.
- **Tampilan Layar Diperiksa**:
  - `build/tampilan/terima_barang.png` (lebar 360: pilihan alokasi ongkir tampil proporsional dan jelas).

---

### D4 (T30). Retur supplier sebagai nota kredit tertaut PO
- **Commit**: `923ac39` - `feat(pembelian): retur supplier sebagai nota kredit tertaut po`
- **Perubahan Kode**:
  - `lib/core/retur_supplier.dart`: fungsi `returKeSupplier` kini membuat dokumen kredit `HutangPiutangEntity` dengan prefix `HTG-RETURSUP-` (nominal negatif `-potong`, tipe `HUTANG`, `status = 'Lunas'`, `poId` merujuk ke PO asal barang) alih-alih memotong nominal dokumen hutang lama secara langsung.
  - `lib/core/indopack_repository.dart`: `sisaHutangPiutang` memperhitungkan dokumen kredit supplier (`HTG-RETURSUP-`) yang tertaut pada PO atau referensi hutang bersangkutan.
  - `lib/core/akuntansi.dart`: pemetaan jurnal dokumen `HTG-RETURSUP-` dialirkan ke Debit Akun 2150 (Pembelian Belum Ditagih) / Kredit Akun 2100 (Utang Usaha). Karena nominalnya negatif, efek jurnal membalik menjadi Debit 2100 / Kredit 2150, sehingga mutasi stok retur keluar (Debit 2150 / Kredit 1300) seimbang sempurna di Akun 2100 dan 2150.
- **Test yang Ditambah**:
  - `test/pembelian_test.dart`:
    - `returSupplier.notaKredit: retur membuat dokumen kredit tertaut PO tanpa ubah nominal lama dan saldo 2100/2150 seimbang`
  - Verifikasi kompatibilitas saldo neraca jurnal di `test/repository_kotlin_port_test.dart`.

---

### D5 (T31). terimaPo atomik
- **Commit**: `b833f4b` - `feat(pembelian): validasi atomik terima po cegah stok tanpa hutang`
- **Perubahan Kode**:
  - `lib/core/pembelian.dart`: seluruh validasi dilakukan di muka sebelum proses tulis apa pun:
    1. Periode tutup buku (`pastikanPeriodeTerbuka`).
    2. Keberadaan supplier di database (`db.store.suppliers`).
    3. Pencegahan faktur ganda (`pastikanFakturBelumAda`).
    4. Keberadaan seluruh produk yang diterima di master barang (`db.store.products`).
  - Blok penulisan dibungkus dalam `try/catch` atomik: snapshot state awal (`stockMovements`, `stockBatches`, `products`, `supplierQuotes`, `purchasePriceHistory`, `hutangPiutangs`, `cashflowTransactions`) disimpan terlebih dahulu. Jika terjadi error di tengah proses, seluruh state di-rollback ke snapshot awal secara utuh.
- **Test yang Ditambah**:
  - `test/pembelian_test.dart`:
    - `terimaPo.atomik.barangTidakAda: barang belum terdaftar ditolak sebelum menulis, stok dan hutang tetap nol`
    - `terimaPo.atomik.periodeTutupBuku: tanggal pada periode tutup buku ditolak tanpa meninggalkan stok`
    - `terimaPo.atomik.gagalDiTengah: jika gagal saat pencatatan hutang/kas, stok yang sempat ditulis di-rollback`

---

### D6. Pecah file raksasa lib/core/indopack_repository.dart
- **Commit 6a**: `560bc67` - `refactor(repo): pindahkan perluTindakan ke modul perlu_tindakan.dart`
  - Memindahkan seluruh logika `perluTindakan` (262 baris) ke `lib/core/perlu_tindakan.dart` sebagai extension `PerluTindakanExtension on IndopackRepository`.
  - Diekspor kembali dari `lib/core/indopack_repository.dart` (`export 'perlu_tindakan.dart';`).
- **Commit 6b**: `2081500` - `refactor(repo): pindahkan fungsi mutasi bank ke modul mutasi_bank.dart`
  - Memindahkan seluruh fungsi mutasi bank (`imporMutasiBank`, `getAllBankMutations`, `insertBankMutation`, `saranKategoriMutasi`, `saranPelunasanMutasi`, `saranHutangMutasi`, `catatMutasiKeKas`, `runPersistentBankReconciliation`, dan `kataKunciMutasiBank`) (209 baris) ke `lib/core/mutasi_bank.dart` sebagai extension `MutasiBankExtension on IndopackRepository`.
  - Diekspor kembali dari `lib/core/indopack_repository.dart` (`export 'mutasi_bank.dart';`).
- **Total Pengurangan Baris**: 262 baris (6a) + 209 baris (6b) = **471 baris berkurang** dari `indopack_repository.dart` (melampaui target minimal 400 baris).

---

### D7. Pindahkan file server Firebase ke repo Flutter
- **Commit**: `90b1a40` - `chore(firebase): satukan rules dan cloud functions ke repo flutter`
- **Perubahan Kode**:
  - Menyalin file konfigurasi dan Cloud Functions dari `C:/Users/juliano krizza yoga/.gemini/antigravity/scratch/gudang-admin-native-kotlin/` ke folder `C:/src/gudangku_flutter/firebase/`:
    - `firestore.rules`
    - `firebase.json`
    - `.firebaserc`
    - `functions/` (`.gitignore`, `cek.js`, `cek.test.js`, `index.js`, `package.json`, `package-lock.json`, `tanda_upload.js`, `tanda_upload.test.js`).
  - Menambahkan `firebase/functions/node_modules/` dan `node_modules/` ke `C:/src/gudangku_flutter/.gitignore`.
  - Menambahkan catatan migrasi di `C:/Users/juliano krizza yoga/.gemini/antigravity/scratch/gudang-admin-native-kotlin/docs/HANDOFF.md`.
  - Tidak melakukan `firebase deploy`.
- **Hasil Verifikasi `diff -r`**:
  ```bash
  diff -u '.../firestore.rules' 'firebase/firestore.rules'      # IDENTIK (exit code 0, no output)
  diff -u '.../firebase.json' 'firebase/firebase.json'          # IDENTIK (exit code 0, no output)
  diff -u '.../.firebaserc' 'firebase/.firebaserc'              # IDENTIK (exit code 0, no output)
  diff -r -x node_modules '.../functions' 'firebase/functions'  # IDENTIK (exit code 0, no output)
  ```
  File yang disalin terbukti sama persis dengan aslinya di repo Kotlin.

---

### D8. Rapikan HutangPiutangEntity.supplierId (Pelajaran Batch 3)
- **Commit**: `b0468fd` - `refactor(entities): hapus field ganda supplierId dari HutangPiutangEntity`
- **Perubahan Kode**:
  - `lib/core/entities.dart`: menghapus field ganda `supplierId` dari `HutangPiutangEntity` (definisi field, konstruktor, parameter copyWith, isi copyWith, toFirestoreMap). Di `fromFirestore`, data lama dibaca dengan fallback `data['pihakId'] as String? ?? data['supplierId'] as String?`.
  - `lib/core/entities_json.g.dart`: menghapus `supplierId` dari `toJson`, dan di `fromJson` membaca `m['pihakId'] as String? ?? m['supplierId'] as String?`.
  - Mengubah seluruh pemanggil yang sebelumnya menggunakan `hp.supplierId` atau `supplierId:` pada `HutangPiutangEntity` ke `hp.pihakId` (`lib/core/indopack_repository.dart`, `lib/core/retur_supplier.dart`, `test/pembelian_test.dart`).
- **Test yang Ditambah**:
  - `test/hutang_piutang_entity_test.dart`:
    - `hutangPiutang.supplierIdMigrasi: fromFirestore membaca supplierId lama ke pihakId`
    - `hutangPiutang.supplierIdMigrasi: fromJson membaca supplierId lama ke pihakId`
    - `hutangPiutang.supplierIdMigrasi: pihakId diutamakan jika pihakId dan supplierId ada bersamaan`

---

## 3. Bukti Verifikasi Akhir

### `flutter analyze`
```
Analyzing gudangku_flutter...
No issues found! (ran in 5.0s)
```

### `flutter test` (Suite Lengkap)
```
01:31 +644: (tearDownAll)
01:31 +644: All tests passed!
```

---

## 4. Daftar Commit Batch 4

| Hash | Pesan Commit | Keterangan |
| :--- | :--- | :--- |
| `622a460` | `feat(rekonsiliasi): cek saldo rekening koran vs buku kas app` | D1 (R4) |
| `aa6ce55` | `feat(rekonsiliasi): pencocokan mutasi ketat cegah pasangan ganda otomatis` | D2 (R3) |
| `2b48aae` | `feat(pembelian): alokasi ongkir pabrik proporsional nilai barang` | D3 (T29) |
| `923ac39` | `feat(pembelian): retur supplier sebagai nota kredit tertaut po` | D4 (T30) |
| `b833f4b` | `feat(pembelian): validasi atomik terima po cegah stok tanpa hutang` | D5 (T31) |
| `560bc67` | `refactor(repo): pindahkan perluTindakan ke modul perlu_tindakan.dart` | D6 (Commit 6a) |
| `2081500` | `refactor(repo): pindahkan fungsi mutasi bank ke modul mutasi_bank.dart` | D6 (Commit 6b) |
| `90b1a40` | `chore(firebase): satukan rules dan cloud functions ke repo flutter` | D7 |
| `b0468fd` | `refactor(entities): hapus field ganda supplierId dari HutangPiutangEntity` | D8 |

---

## 5. Yang Tidak Dikerjakan / Pertanyaan untuk Owner

- **Tidak dikerjakan**: `firebase deploy` dan `git push` tidak dijalankan sesuai aturan dan batasan penugasan.
- **Pertanyaan untuk Owner**:
  1. Untuk alokasi ongkir pabrik pada penerimaan barang (D3), bawaannya saat ini adalah proporsional terhadap nilai barang (`Amount`). Apakah Owner menginginkan sistem selalu mengingat pilihan terakhir admin (misalnya jika sebelumnya memilih `Rata per pcs`)?
  2. Terkait file server Firebase di folder `firebase/` (D7), apakah deployment Cloud Functions dan Firestore Rules akan dijadwalkan bersamaan dengan peluncuran APK baru nanti?

---

## 6. Perbaikan Cacat Batch 4 (E1, E2, E3)

Berdasarkan evaluasi Claude Code pada `docs/TUGAS_AGY_2026-11-PERBAIKAN_B4.md`:

### E1. PO asal retur supplier salah (D4)
- **Commit**: `47aaaed` - `fix(pembelian): tautkan nota kredit retur ke po batch fifo yang dikonsumsi`
- **Perubahan Kode**:
  - `lib/core/retur_supplier.dart`: menentukan batch FIFO yang benar-benar dikonsumsi retur (`qtyTersisa > 0`, diurutkan `tanggalMasuk` terkecil/tertua dulu) SEBELUM stok dikurangi oleh `recordReturBarang`.
  - Jika retur mengonsumsi barang dari beberapa PO sekaligus, dokumen kredit ditautkan ke PO dengan akumulasi qty terbesar dan semua PO dicantumkan pada `keterangan`.
  - Urutan cadangan tetap terjaga rapi: `h.poId` → PO batch terpakai → `referensiDoc`.
- **Test Baru yang Ditambah** (`test/pembelian_test.dart`):
  - `returSupplier.poAsal.batchHabis: barang dari PO-A lama sudah habis dan PO-B sisa maka retur tertaut PO-B`
  - `returSupplier.poAsal.tidakUrutTanggal: db stockBatches tidak urut tanggal tetap tertaut PO FIFO yang benar`
  - `returSupplier.poAsal.multiPo: retur memakai lebih dari satu PO tertaut ke PO qty terbesar dan sebut semua PO di keterangan`

### E2. Akhir baris .gitignore dan pembersihan rule (D7)
- **Commit**: `d9f0c67` - `fix(repo): pulihkan akhir baris gitignore dan batasi node_modules fungsi firebase`
- **Perubahan Kode**:
  - `.gitignore`: mengembalikan format akhir baris file asli (LF) seperti pada commit `0925199`.
  - Menghapus baris global `node_modules/` yang tidak diminta; diff terhadap commit `0925199` kini bersih hanya berisi 1 baris: `+firebase/functions/node_modules/`.
  - Verifikasi diff dengan `git diff 0925199 -- .gitignore` membuktikan riwayat blame terpelihara utuh.

### E3. Nota kredit retur memakai harga beli supplier dan selisih dijurnal ke 5300
- **Commit**: `b2e2422` - `fix(pembelian): nota kredit retur pakai harga beli supplier dan selisih dijurnal ke 5300`
- **Kenapa salah & dasar akuntansi**: Supplier hanya mengembalikan harga beli/faktur barang, bukan ongkir ekspedisi yang dibayarkan ke pihak lain. Persediaan keluar sebesar modal FIFO (termasuk ongkir), hutang berkurang sebesar harga beli, dan selisihnya (ongkir barang diretur) adalah kerugian (akun `5300 Kerugian Persediaan`) agar akun kliring `2150 Pembelian Belum Ditagih` tetap nol.
- **Perubahan Kode**:
  - `lib/core/indopack_repository.dart`:
    - Mengembangkan `ambilStokFifo` agar mengembalikan record bertipe yang memuat `List<({StockBatchEntity batch, int qty})> rincian` dari batch yang benar-benar dikonsumsi. Logika pemanggilan FIFO tetap satu sumber dan tidak diduplikasi.
    - `recordReturBarang` mengembalikan hasil FIFO tersebut ke pemanggil `returKeSupplier`.
    - Pada `_rencanaJurnalSemua`, selisih antara modal FIFO keluar (`m.qty * m.hargaSatuan`) dan total nilai nota kredit (`HTG-RETURSUP-` / `PTG-RETURSUP-`) dijurnal menggunakan `jurnalSelisihReturSupplier` (Dr 5300 Kerugian Persediaan / Cr 2150 Pembelian Belum Ditagih). Jurnal mutasi stok keluar (`RETUR_KELUAR`) tidak diubah.
    - Menambahkan perlindungan `RETUR-SELISIH-` pada parameter `janganBalikKalauHilang` di `postingJurnal`.
  - `lib/core/retur_supplier.dart`:
    - Menghapus salinan urutan FIFO manual yang sebelumnya dibuat di E1; memakai `fifo.rincian` dari `recordReturBarang`.
    - Menambahkan fungsi pembantu `_hargaBeliSupplierBatch`: bila ada PO asal, jika hutang sudah berstatus `TERBIT` maka memakai harga faktur (harga PO ditambah selisih faktur bila ada), selain itu memakai `hargaSatuan` item PO; bila tanpa PO memakai modal FIFO batch (`hargaBeliPabrik`).
    - Nilai nota kredit dihitung dari total harga beli supplier per batch yang dikonsumsi, bukan modal FIFO.
    - Cadangan PO asal tetap: `h.poId` → PO batch terpakai → `referensiDoc`.
  - `lib/core/akuntansi.dart`:
    - Menambahkan konstanta `prefixHutangReturSupplier` (`HTG-RETURSUP-`) dan `prefixPiutangReturSupplier` (`PTG-RETURSUP-`).
    - Menambahkan `jurnalSelisihReturSupplier` untuk mendebit `Akun.KERUGIAN_PERSEDIAAN` dan mengkredit `Akun.PEMBELIAN_BELUM_DITAGIH`.
  - `test/akuntansi_alur_test.dart`:
    - Disertakan dan di-commit bersama perbaikan sebagai acuan alur akuntansi penuh tanpa mengubah angka harapannya:
      - `alur.faktur_dulu`: retur sesudah faktur, memverifikasi akun 5300 (5.000), kas (9.800.000), persediaan (420.000), utang (0), kliring 2150 (0), piutang (0), penjualan (750.000), HPP (525.000), dan total aset seimbang (10.220.000).
      - `alur.retur_dulu`: retur sebelum faktur memotong hutang sebesar harga beli (900.000 sisa), kliring 2150 (0), persediaan (945.000).
      - `alur.cek`: seluruh cek konsistensi neraca dan data lulus di akhir alur.
- **Tidak ada test lama yang perlu disesuaikan**: seluruh suite test lama tetap hijau tanpa perubahan toleransi angka.

### Bukti Verifikasi Akhir Perbaikan
- **`flutter analyze`**:
  ```
  Analyzing gudangku_flutter...
  No issues found! (ran in 9.8s)
  ```
- **`flutter test test/akuntansi_alur_test.dart`**:
  ```
  00:00 +0: loading C:/src/gudangku_flutter/test/akuntansi_alur_test.dart
  00:00 +0: alur.faktur_dulu: retur sesudah faktur, angka akhir sama dengan hitungan manual
  00:00 +1: alur.retur_dulu: retur sebelum faktur memotong hutang sebesar harga beli, bukan modal + ongkir
  00:00 +2: alur.cek: semua cek konsistensi laporan lulus di akhir alur
  00:00 +3: All tests passed!
  ```
- **`flutter test` (Suite Lengkap)**:
  ```
  02:35 +650: (tearDownAll)
  02:35 +650: All tests passed!
  ```

