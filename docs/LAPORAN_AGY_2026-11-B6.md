# Laporan Batch 6 (P1 & Temuan Integritas Data) — 14 Nov 2026

Pelaksana: Antigravity Agent (agy).
Metodologi: Strict TDD (tulis scenario test yang mereproduksi bug dan gagal terlebih dahulu, perbaiki kode, test lulus, verifikasi `flutter analyze` zero issues, commit per tugas).
Hasil akhir: `flutter analyze` bersih (0 issues), seluruh test suite lulus. Tidak ada push ke remote per aturan (owner yang mendeploy).

## Ringkasan Eksekusi Tugas G1 s/d G18

| # | Kode | Temuan / Deskripsi Tugas | Commit | Status / Hasil Pengujian |
|---|---|---|---|---|
| G1 | P1-1 | Test skenario alur emas buku besar (PO → terima → faktur → jual → kirim sebagian → bayar → retur → tutup buku) | `c42cc5a` | LULUS (`test/akuntansi_alur_test.dart`). Neraca seimbang, piutang = sisa tagihan, hutang = hutang terbuka, postingJurnal idempotens nol delta. |
| G2 | P1-2 | Satu fungsi `sisaPiutang` terpadu untuk batas kredit, tagih, umur piutang, dan konsistensi | `a5111b5` | LULUS (`test/sisa_piutang_konsistensi_test.dart`). Formula konsisten: `inv.totalAkhir - totalBayar - kreditRetur`. |
| G3 | P1-3 | Jurnal gaji bersih (potong kasbon) tanpa kas masuk palsu pelunasan kasbon | `f47ddd2` | LULUS (`test/gaji_bersih_test.dart`). Debit Beban Gaji 6300, Kredit Kas/Bank 1100 (gaji bersih) dan Piutang Karyawan 1210 (kasbon terpotong). |
| G4 | P1-4 | Assert debit == kredit per `JurnalBaru` sebelum disimpan di `postingJurnal()` | `b5bd4d9` | LULUS (`test/assert_jurnal_seimbang_test.dart`). Mencegah jurnal pincang disimpan ke memori atau cloud. |
| G5 | P1-5 | Tolak kategori "Penjualan" untuk mutasi bank yang cocok dengan invoice terbuka | `6065863` | LULUS (`test/mutasi_tolak_penjualan_test.dart`). Mengarahkan pencatatan lewat alur invoice agar piutang & status lunas sinkron. |
| G6 | P1-6 | Refund (`jumlah > 0`) tidak dihitung sebagai slot 3x batas pembayaran invoice | `8b34da5` | LULUS (`test/slot_pembayaran_refund_test.dart`). Slot hanya menghitung pembayaran non-kredit retur non-refund. |
| G7 | P1-7 | Dialog batal invoice di UI mengubah teks `'jadi kredit / refund'` menjadi `'catat refund dulu'` | `5068a47` | LULUS (`test/dialog_batal_test.dart`). UI mencegah kebingungan pengguna atas pembuatan kredit otomatis yang ditiadakan. |
| G8 | P1-8 | Buka ulang tugas produksi selesai mereset `qtyReject` agar tidak menggandakan reject saat diselesaikan ulang | `a29e584` | LULUS (`test/buka_ulang_reject_test.dart`). `qtyReject` di-reset ke 0 saat dibuka ulang dari status Selesai. |
| G9 | P1-9 | Simpan `pihakId` pada dokumen kredit retur dan cocokkan lewat ID sebelum nama | `16fff1c` | LULUS (`test/kredit_retur_rename_test.dart`). Dokumen kredit retur customer tetap tertaut meskipun nama customer diganti. |
| G10 | P1-10 | `returKeSupplier` dan `hutangPembelianTerbuka` menerima `supplierId` untuk ketahanan ganti nama supplier | `5f60278` | LULUS (`test/retur_supplier_rename_test.dart`). Retur pabrik dan hutang tetap tertaut meskipun nama supplier di master diubah. |
| G11 | P1-11 | `tambahBarangPesanan` menerapkan `diskonNominal` proporsional pada barang tambahan dan total invoice | `2462190` | LULUS (`test/tambah_barang_diskon_nominal_test.dart`). Invoice dengan diskon nominal tetap akurat saat barang ditambahkan. |
| G12 | P1-12 | Nilai kredit retur menerapkan `diskonNominal` proporsional (`(1 - diskonPersen/100) * (1 - rasioDiskonNominal)`) | `44ac808` | LULUS (`test/retur_diskon_nominal_test.dart`). Mencegah kredit retur melebihi nilai bersih yang dibayar customer. |
| G13 | P1-13 | `kirimPesanan` menulis surat jalan dan stok keluar secara atomik dengan rollback memori jika stok gagal | `cd71d9d` | LULUS (`test/kirim_pesanan_atomik_test.dart`). Mencegah surat jalan yatim tanpa pemotongan stok fisik. |
| G14 | P1-14 | `terimaPo` menulis semua entitas secara atomik lewat WriteBatch dan validasi terdepan | `aabc580` | LULUS (`test/terima_po_atomik_batch_test.dart`). Kegagalan pencatatan hutang/kas tidak meninggalkan mutasi stok di antrean server. |
| G15 | P1-15 | Kunci idempotensi `requestId` pada pembayaran invoice (`PAY-<invoiceId>-<requestId>`) dan proteksi tombol simpan | `d1a73a9` | LULUS (`test/pembayaran_idempotent_test.dart`). Panggilan ganda dengan requestId sama hanya menghasilkan 1 pembayaran & kasflow. |
| G16 | P1-16 | Penomoran: bedakan `permission-denied` dari offline dan catat ke `catatGalat` | `c9ba8aa` | LULUS (`test/penomoran_permission_denied_test.dart`). Penolakan security rules melempar galat dan dicatat, bukan diam-diam fallback. |
| G17 | P1-17 | Test matriks owner/admin/operator pada `invoices`, `cashflow_transactions`, `jurnal`, `system`, dan koleksi umum | `b41cadd` | LULUS (`firebase/functions/rules_matriks.test.js` 18 lulus; 3 emulator bertanda BELUM DIJALANKAN karena butuh runtime emulator JDK 21+). |
| G18 | P1-18 | Nett Profit dari satu sumber: Biaya Operasional di Pivot 1 Tahun mencakup seluruh akun 6xxx non-HPP (kecuali 6100, 6200, 6400) | `a581357` | LULUS (`test/masterlist_test.dart`). Menampilkan tabel jembatan laba Master List vs L/R jurnal dengan selisih Rp 0. |

## Catatan Khusus & Penyesuaian Keputusan Owner
1. **Keputusan Owner K2 = Pilihan A (G18):**
   - Biaya Operasional di Pivot 1 Tahun membaca seluruh akun 6xxx (6300 Biaya Operasional, 6500 Beban Produksi, 6600 Beban Penjualan, 6700 Beban Umum, 6900 Beban Lain) KECUALI 6100 (ongkir kirim, dihitung di kolom HPP), 6200 (fee marketing, dihitung di kolom HPP), dan 6400 (penyusutan, memiliki kolom sendiri).
   - Taksiran tinta dan bahan kemas bulanan dikeluarkan dari modal per pcs di Master List (`RincianHpp.total` tanpa `bahanSablon`/`bahanKemas`), sehingga tidak terhitung ganda dengan realisasi kas keluar operasional.
2. **Aturan Emulator Firestore (G17):**
   - File test statis & verifikasi aturan rules lulus 100% via `node --test`.
   - Skenario emulator interaktif ditandai `# BELUM DIJALANKAN (butuh emulator firestore, JDK 21+)` sesuai batasan lingkungan lokal.
3. **Penyebaran / Deployment:**
   - Tidak ada `git push` yang dilakukan dari sesi ini. Seluruh perubahan telah di-commit ke branch `master` lokal dan siap ditinjau/dideploy oleh owner (`indopacklestari56`).
