# Tugas agy — batch 6 (P1: angka meleset dan kontrol bocor)

Dari: Claude Code (rencana perbaikan hasil riset 11 Nov 2026, disetujui owner). Sumber: `docs/RISET_PETA_MODUL_ERP_2026-11.md`
bagian 4-5 (baca bagian 4 untuk alasan tiap temuan). Ikuti `.agents/rules/indopack-standar-agy.md`, termasuk SEMUA Pelajaran.

## Aturan kerja batch ini
1. **Satu tugas = satu commit.** Urutan seperti di bawah. Tiap tugas: tulis test skenario yang GAGAL dulu, perbaiki, test lulus.
2. Sebelum commit: `flutter analyze` bersih + `flutter test` PENUH (bukan satu file), dan `git diff --stat --cached` sesuai yang diubah.
   Jangan menulis ulang file utuh (akhir baris asli dipertahankan).
3. **Gerbang harus ada di repository, bukan hanya di UI, dan di SEMUA jalur masuk.** Hampir semua bug di batch ini lahir dari
   pengecekan yang hanya ada di satu jalur. Sebelum memperbaiki, `grep` semua pemanggil/jalur lain yang menulis data yang sama
   dan sebutkan hasilnya di laporan.
4. **Keputusan owner tidak boleh dilanggar** (lihat Pelajaran K7): operator tetap boleh menulis hutang/jurnal; owner = admin (satu
   orang, tiga akun); produksi tanpa DP butuh ACC; tanpa Owner-ACC untuk kas keluar. Ragu = pilih opsi paling tidak merusak,
   jangan ubah perilaku di luar tugas, dan tulis di laporan bagian "Perlu keputusan owner".
5. **Tidak di-deploy.** Perubahan `firebase/firestore.rules` dan `firebase/functions` hanya ke file; owner yang deploy
   (`--account indopacklestari56`). Jangan push. Jangan menyentuh `lib/core/impor_indopack.dart`.
6. Test rules Firestore (emulator): kalau emulator tidak bisa jalan (butuh Java/firebase-tools), tulis file test-nya, tandai
   "BELUM DIJALANKAN" di laporan. Jangan mengklaim lulus.
7. Jangan menambah fitur atau perilaku yang tidak tertulis di tugas. Pekerjaan lain yang ditemukan: tulis di laporan sebagai saran.
8. Pajak/BPJS/QC formal TIDAK dikerjakan (keputusan owner). Kode PPN yang ada jangan diubah.

9. Nomor baris di tugas dihitung dari HEAD `41dbcb8` dan bisa bergeser (E3 mengubah `indopack_repository.dart`). Cari lewat nama
   fungsi; jangan memakai nomor baris mentah. Temuan LB-* dibaca dari kode dan belum pernah direproduksi: test gagal-dulu
   membuktikannya. Kalau test TIDAK gagal (bug ternyata tidak ada), jangan ubah kode; tulis di laporan.

## Daftar tugas

Laporan: `docs/LAPORAN_AGY_2026-11-B6.md`. Catatan: K2 = A (owner, 11 Nov 2026) jadi P1-18 masuk batch ini sebagai G18. P1-19 adalah cek tanpa kode (Claude yang mengerjakan), TIDAK di batch ini.
P1-1 dikerjakan lebih dulu karena menjadi jaring pengaman untuk tugas sesudahnya.


### G1  (P1-1, temuan LP-9, usaha M)
- **Ubah:** Test skenario buku besar emas: PO → terima → faktur → jual → kirim sebagian → bayar → retur → tutup buku. Assert neraca saldo seimbang, Piutang = sisa invoice, Hutang = hutang terbuka, stok = sisa batch, dan `postingJurnal` kedua kali = 0 jurnal baru
- **File:** `test/akuntansi_alur_test.dart` (baru di file yang sama)
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Test lulus di HEAD (jaring pengaman sebelum P1-2 dan seterusnya)

### G2  (P1-2, temuan C1, sisa T14, usaha M)
- **Ubah:** Satu fungsi `sisaPiutang(invoice)` = total − pembayaran − kredit/retur yang dialokasikan. Pakai di antrean tagih, batas kredit, umur piutang, dan cek Piutang Usaha
- **File:** `lib/core/batas_kredit.dart`, `tindak_lanjut.dart`, `indopack_repository.dart:5443,5512`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: invoice 10 jt, DP 3 jt, kredit retur 1 jt → semua layar menampilkan 6 jt; cek konsistensi Piutang hijau

### G3  (P1-3, temuan G1, usaha M)
- **Ubah:** Jurnal gaji bersih: Dr Beban gaji bruto / Cr Piutang kasbon (1210) / Cr Kas bersih, tanpa kas masuk kasbon
- **File:** `indopack_repository.dart:5214-5240`; `akuntansi.dart:443-445`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: gaji 3 jt, potong kasbon 500 rb → kas keluar 2,5 jt, satu baris kas; saldo 1210 turun 500 rb

### G4  (P1-4, temuan LP-5, usaha S)
- **Ubah:** Assert Σdebit = Σkredit per `JurnalBaru` sebelum disimpan di `postingJurnal`
- **File:** `indopack_repository.dart:4515-4550`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Unit test: jurnal tidak seimbang buatan → `StateError`; P1-1 tetap lulus

### G5  (P1-5, temuan LB-7, usaha S)
- **Ubah:** Kategori "Penjualan" ditolak untuk mutasi bank masuk yang cocok dengan invoice terbuka. Arahkan ke `lunasiDariMutasi`
- **File:** `lib/core/mutasi_bank.dart:127-165`, `lib/core/mutasi_bayar.dart:35`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: mutasi masuk 2 jt, ada invoice terbuka 2 jt → catat massal sebagai Penjualan ditolak dengan pesan

### G6  (P1-6, temuan LB-4, usaha S)
- **Ubah:** Refund (pembayaran negatif) tidak dihitung sebagai slot
- **File:** `indopack_repository.dart:3539-3550`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: DP + refund → masih boleh dua pembayaran lagi

### G7  (P1-7, temuan LB-5, usaha S)
- **Ubah:** Teks dialog batal disamakan dengan kode: "Sudah dibayar → catat refund dulu" (tanpa kata kredit)
- **File:** `lib/ui/screens/order_sheets.dart:488-492`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Widget test: dialog untuk invoice ber-DP tidak memuat kata "kredit"

### G8  (P1-8, temuan LB-6, usaha M)
- **Ubah:** Membuka ulang tugas selesai membalik mutasi REJECT dan qty jasa sablon tugas itu
- **File:** `indopack_repository.dart:5684,5733-5744,5927-5932`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: selesai reject 50 → buka ulang → selesai reject 50 → total REJECT 50, bukan 100

### G9  (P1-9, temuan LB-8, usaha M)
- **Ubah:** Tambah field `pihakId` (customer/supplier) di HutangPiutang. `_kreditReturTerbuka` mencocokkan lewat ID, dengan fallback nama untuk data lama
- **File:** `lib/core/entities.dart:1538`; `indopack_repository.dart:8096-8100`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: kredit retur terbit → customer diganti nama → kredit masih terpakai di invoice berikutnya

### G10  (P1-10, temuan LB-8, usaha S)
- **Ubah:** `returKeSupplier` dan `hutangPembelianTerbuka` menerima `supplierId`
- **File:** `lib/core/retur_supplier.dart:16,37`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario ganti nama supplier: retur tetap memotong hutang supplier itu

### G11  (P1-11, temuan LB-9, usaha S)
- **Ubah:** Tambah barang menerapkan `diskonNominal` secara proporsional
- **File:** `indopack_repository.dart:2793`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: invoice diskon Rp100.000 → baris tambahan mengikuti diskon per rupiah yang sama

### G12  (P1-12, temuan LB-9, usaha S)
- **Ubah:** Nilai kredit retur menerapkan `diskonNominal`
- **File:** `indopack_repository.dart:8035-8039`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: retur 10% barang dari invoice berdiskon nominal → kredit = 10% dari nett

### G13  (P1-13, temuan LP-3, usaha M)
- **Ubah:** `kirimPesanan` menulis surat jalan, stok keluar, dan ongkir dalam satu `WriteBatch`. Mutasi lokal dilakukan sesudah batch tersusun
- **File:** `indopack_repository.dart:3076-3131`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Test kegagalan disuntik di stok keluar → tidak ada surat jalan tersimpan, lokal maupun antrean server

### G14  (P1-14, temuan LP-3, usaha M)
- **Ubah:** `terimaPo` menulis semua entitas lewat satu `WriteBatch` sebagai pengganti rollback memori
- **File:** `lib/core/pembelian.dart:72-192`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Test kegagalan disuntik di tengah → tidak ada stok tanpa hutang di antrean server

### G15  (P1-15, temuan LP-4, usaha S)
- **Ubah:** ID pembayaran dari permintaan form (`PAY-<invoiceId>-<requestId>`), dan tombol simpan dimatikan selama proses
- **File:** `indopack_repository.dart:3556,3667,8165`; `buat_invoice.dart`, `order_detail.dart`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: panggil `recordInvoicePaymentWithProof` dua kali dengan requestId sama → satu pembayaran

### G16  (P1-16, temuan LP-6, usaha S)
- **Ubah:** Penomoran: bedakan `permission-denied` dari offline. Penolakan rules muncul sebagai galat, bukan diam-diam memakai nomor lokal
- **File:** `lib/core/firestore_sync_manager.dart:184-186`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Unit test: exception permission-denied → `catatGalat` terpanggil dan error dilempar

### G17  (P1-17, temuan LP-9, SYS, usaha M)
- **Ubah:** Test rules di emulator untuk matriks owner/admin/operator pada `invoices`, `cashflow_transactions`, `jurnal`, `system`, dan koleksi umum
- **File:** `firebase/` (file test baru di samping `cek.test.js`)
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Suite lulus; semua tugas P0 rules ikut teruji

### G18  (P1-18 = T3 di `docs/RENCANA_IMPLEMENTASI_2026-11.md`, temuan H7/H4/L1/L2, usaha M) — KEPUTUSAN OWNER: pilihan A
- **Ubah:** Nett Profit dari satu sumber. Biaya Operasional di Pivot 1 Tahun = semua akun 6xxx KECUALI 6100, 6200, 6400
  (penyusutan punya kolom sendiri). Taksiran tinta dan bahan kemas bulanan DIKELUARKAN dari modal per pcs di Master List
  (`RincianHpp.total` tanpa `bahanSablon`/`bahanKemas`; snapshot konfirmasi pesanan dan tambah barang tidak lagi menambahkannya).
  Alasan: owner mencatat listrik dan kontrakan sebagai Biaya Operasional di Excel-nya, dan laba bulanan dipakai untuk bagi hasil 25%.
- **File:** `lib/core/indopack_repository.dart` (sekitar `RincianHpp`, snapshot konfirmasi dan tambah barang), `lib/core/laporan_excel.dart` (`akunOps` Pivot, sekitar :1063), test Master List dan Pivot.
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** kas "Listrik" bulan November masuk Biaya Operasional di Pivot;
  kas "Tinta & bahan" tidak terhitung dua kali (tidak di modal per pcs DAN di operasional); modal per pcs Master List sama dengan HPP FIFO
  di jurnal. Tampilkan satu tabel jembatan "laba Master List vs L/R jurnal" di test (angka contoh) supaya selisihnya terlihat.
- Jangan mengubah pembagian kelompok beban (`KELOMPOK_BEBAN`) atau tanggal `MULAI_KELOMPOK_BEBAN`; hanya cara Pivot membaca akun.
