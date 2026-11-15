# Tugas agy — batch 7 (P2: perilaku tidak konsisten dan utang teknis berisiko)

Dari: Claude Code & Tim Engineering. Sumber: `docs/RISET_PETA_MODUL_ERP_2026-11.md` bagian 4 & 5 (tabel P2), diselaraskan dengan `.agents/rules/indopack-standar-agy.md` dan `CLAUDE.md`.

Dokumen ini adalah rincian tugas untuk Batch 7 (P2) yang akan dikerjakan setelah Batch 6 selesai.

---

## Aturan kerja batch ini

1. **Satu tugas = satu commit.** Urutan pengerjaan mengikuti nomor di bawah. Tiap tugas: tulis test skenario yang GAGAL dulu membuktikan masalah, lakukan perbaikan, dan pastikan test lulus.
2. Sebelum commit wajib:
   - `flutter analyze` 0 issue / 0 warning.
   - `flutter test` PENUH hijau (bukan hanya satu file).
   - `git diff --stat --cached` diperiksa baris yang berubah; pertahankan akhir baris asli (CRLF/LF).
3. **Gerbang ada di repository/core, bukan hanya di UI.** Periksa seluruh pemanggil yang menulis data terkait (`grep`).
4. **Keputusan owner ditaati:**
   - Operator tetap boleh menulis hutang jasa sablon, mutasi stok jadi, dan jurnal saat tugas selesai.
   - Owner = admin (satu orang, tiga akun). Owner tidak ingin ada persetujuan kas keluar.
   - **Tidak di-deploy.** Tanpa deploy ke Firebase production langsung; perubahan rules hanya ditulis di file `firebase/firestore.rules`.
5. **Jangan sentuh:** `lib/core/impor_indopack.dart`, `lib/ui/screens/impor_indopack.dart`, `test/zz_preview_pembukuan_test.dart`.
6. **Perubahan entitas (`entities.dart`):** Jika menambah field baru, wajib ubah 6 tempat di `entities.dart` (field, ctor, copyWith param, copyWith body, toFirestoreMap, fromFirestore) DAN 2 tempat di `entities_json.g.dart` (manual). Data lama tanpa field harus tetap terbaca aman dengan nilai bawaan (*default value*).
7. **Laporan hasil:** Tulis di `docs/LAPORAN_AGY_2026-11-B7.md`.

---

## Daftar tugas (P2-1 s/d P2-15)

### H1 (P2-1, temuan LB-3, usaha S)
- **Ubah:** `approveInvoice` mengecek ulang ketersediaan stok fisik & terpesan sebelum owner menyetujui. Jika stok berkurang di antara waktu pengajuan dan ACC, berikan peringatan kekurangan stok dan cegah status berubah jika stok fisik tidak mencukupi.
- **File:** `lib/core/indopack_repository.dart:4003-4011`, `lib/ui/screens/order_detail.dart`.
- **Uji penerimaan (test GAGAL dulu):** Skenario: invoice diajukan saat stok 5.000 (butuh 4.000). Sebelum ACC, invoice lain disetujui memakan 3.000 (sisa 2.000). Saat invoice pertama di-ACC $\rightarrow$ repo melempar exception/peringatan stok tidak cukup, status tetap `Menunggu Persetujuan`.

### H2 (P2-2, temuan LB-10, usaha S)
- **Ubah:** Penyeragaman alur DP saat buat invoice vs jalur bayar biasa. DP yang dicatat saat invoice baru dibuat harus melalui validasi dan status akhir yang identik dengan pencatatan pembayaran lewat `recordInvoicePaymentWithProof`.
- **File:** `lib/core/indopack_repository.dart:2647-2702`, `:3530-3533`.
- **Uji penerimaan (test GAGAL dulu):** Skenario: dua invoice ber-DP dicatat via form awal vs via dialog pembayaran sesudah simpan $\rightarrow$ keduanya menghasilkan status pesanan, pembayaran, dan log yang identik.

### H3 (P2-3, temuan LB-11, usaha S)
- **Ubah:** Produk dengan modal $\le$ 0 otomatis menjadi alasan penahanan ACC: *"Modal cup belum diisi"*. Memperluas gerbang ACC yang sudah ada (`perluAcc`).
- **File:** `lib/core/helpers.dart:104`, `lib/core/indopack_repository.dart:2583-2602`.
- **Uji penerimaan (test GAGAL dulu):** Skenario: produk dengan `hargaBeli: 0` dimasukkan ke pesanan $\rightarrow$ invoice otomatis masuk status `Menunggu Persetujuan` dengan alasan penahanan `"Modal barang belum diisi"`.

### H4 (P2-4, temuan LB-12, usaha S)
- **Ubah:** Fallback kapasitas jadwal produksi: jam 09:00–17:00 dengan istirahat 12:00–13:00 (7 jam kerja efektif per hari kerja) bila data `jamKerjaHarian` di profil kosong.
- **File:** `lib/core/entities.dart:2212`, `lib/core/jadwal_produksi.dart:118`, `lib/core/indopack_repository.dart:6105`.
- **Uji penerimaan (test GAGAL dulu):** Unit test jadwal produksi: saat `jamKerjaHarian` null/kosong $\rightarrow$ perhitungan slot kapasitas harian menghitung tepat 7 jam per hari kerja, melewati hari libur.

### H5 (P2-5, temuan LB-13, usaha S)
- **Ubah:** `tambahBarangPesanan` memanggil `pastikanStokCukup` di level repository (bukan hanya di UI).
- **File:** `lib/core/indopack_repository.dart:2769`, `:3383-3392`.
- **Uji penerimaan (test GAGAL dulu):** Skenario pemanggilan repository langsung: tambah barang melebihi stok yang tersedia $\rightarrow$ melempar galat `StokTidakCukupException` dan baris pesanan tidak bertambah.

### H6 (P2-6, temuan I1-stok, LP-7, usaha S)
- **Ubah:** Logika FIFO (`ambilStokFifo`) mengembalikan informasi kekurangan stok secara eksplisit dalam objek hasil (`defisit: int`). Jalur pengambilan stok tanpa batch hanya diizinkan untuk data impor pembukaan.
- **File:** `lib/core/indopack_repository.dart:1940-1980`.
- **Uji penerimaan (test GAGAL dulu):** Skenario: permintaan stok 100 pcs dari batch yang tersisa 80 pcs $\rightarrow$ hasil mutasi mengembalikan 80 pcs teralokasi batch FIFO dan `defisit: 20` dengan flag peringatan; tidak diam-diam menguras harga master tanpa penanda.

### H7 (P2-7, temuan LP-5, usaha M)
- **Ubah:** Migrasi pengenalan sumber transaksi jurnal dari parsing string/awalan ID ke field terstruktur di entitas (`sumberTipe`: 'INVOICE' | 'SURAT_JALAN' | 'PO' | 'RETUR', `sumberId`, `invoiceId`). Sediakan fungsi migrasi satu kali untuk data lama.
- **File:** `lib/core/entities.dart` (`HutangPiutangEntity`, `StockMovementEntity`), `lib/core/indopack_repository.dart:4380-4421`.
- **Uji penerimaan (test GAGAL dulu):** Test posting jurnal: hasil posting sebelum dan sesudah migrasi field terstruktur menghasilkan daftar jurnal yang identik; test P1-1 buku besar tetap hijau.

### H8 (P2-8, temuan LP-5, usaha S)
- **Ubah:** Optimasi posting jurnal: bangun peta indeks `taskInvoiceRefs` per tugas dan hutang per mutasi satu kali di awal proses posting (menghindari pencarian $O(N \times M)$ berulang).
- **File:** `lib/core/indopack_repository.dart:4366-4372`, `:4455-4462`.
- **Uji penerimaan (test GAGAL dulu):** Unit test performa & konsistensi: posting jurnal dengan 500 transaksi berjalan lebih cepat dan menghasilkan entri jurnal yang persis sama.

### H9 (P2-9, temuan LP-2, usaha S)
- **Ubah:** Alokasi ongkir pembelian per baris barang menggunakan algoritma sisa terbesar (*Largest Remainder Method* / Hare-Niemeyer), sehingga $\sum \text{alokasi ongkir baris} = \text{total ongkir PO}$ (tanpa selisih pecahan rupiah/sen).
- **File:** `lib/core/pembelian.dart:85-90`.
- **Uji penerimaan (test GAGAL dulu):** Unit test matematika: ongkir Rp100.000 dibagi ke 3 baris barang dengan proporsi ganjil $\rightarrow$ jumlah alokasi tepat Rp100.000, tidak meleset Rp1 pun.

### H10 (P2-10, temuan LP-6, usaha M)
- **Ubah:** Penanganan galat sinkron: galat permanen (`permission-denied`, `invalid-argument`, `not-found`) ditandai dan memunculkan notifikasi/dialog ke pengguna, serta TIDAK dimasukkan ke dalam antrean coba-ulang tanpa batas (`antreanKirimUlang`).
- **File:** `lib/core/catat_galat.dart:25-57`, `lib/core/firestore_sync_manager.dart`.
- **Uji penerimaan (test GAGAL dulu):** Unit test sinkron: galat `permission-denied` tidak masuk ke `antreanKirimUlang` dan status badge tidak terus-menerus mencoba kirim ulang.

### H11 (P2-11, temuan I1-sinkron, usaha M)
- **Ubah:** Tambahkan field integer `versi` (optimistic locking) pada entitas `InvoiceEntity`, `HutangPiutangEntity`, dan `PurchaseOrderEntity`. Di update Firestore, rules memeriksa `request.resource.data.versi == resource.data.versi + 1`.
- **File:** `lib/core/entities.dart`, `lib/core/entities_json.g.dart`, `firebase/firestore.rules:86-92,155-157`.
- **Uji penerimaan (test GAGAL dulu):** Test: dua pembaruan dengan versi sama $\rightarrow$ pembaruan kedua ditolak karena konflik versi usang (*stale write prevented*).

### H12 (P2-12, temuan KP, usaha M)
- **Ubah:** Penguncian periode tutup buku di level server rules: dokumen transaksi (`invoices`, `jurnals`, `cashflow_transactions`) dengan tanggal $\le$ `tanggalKunci` ditolak untuk diedit/dihapus, membaca dokumen konfigurasi `system/tutup_buku`.
- **File:** `firebase/firestore.rules`, `lib/core/indopack_repository.dart:4581-4602`.
- **Uji penerimaan (test GAGAL dulu):** Test skenario rules: update invoice pada periode yang tanggalnya sudah ditutup buku ditolak oleh security rules.

### H13 (P2-13, temuan LP-3, usaha M)
- **Ubah:** Seluruh alur pembayaran (`recordInvoicePaymentWithProof`, `recordPayment`, `recordHutangPiutangPayment`) diubah memakai satu `WriteBatch` atomik per perintah transaksi.
- **File:** `lib/core/indopack_repository.dart:3509,3622,5570`.
- **Uji penerimaan (test GAGAL dulu):** Test kegagalan transaksi disuntik: simulasi putus koneksi di tengah penyimpanan $\rightarrow$ tidak ada mutasi kas tanpa bukti pembayaran tersimpan di antrean server.

### H14 (P2-14, temuan Data/Operasional, usaha S)
- **Ubah:** Prosedur dan dokumentasi pengaktifan backup otomatis terjadwal Firestore & Point-in-Time Recovery (PITR) 7 hari di konsol GCP/Firebase.
- **File:** `docs/HANDOFF.md`, `docs/PAGAR_BIAYA_GCP_FIREBASE.md`.
- **Uji penerimaan:** Jadwal backup harian dan retensi PITR terdokumentasi lengkap dengan panduan restorasi data bila terjadi bencana (*disaster recovery*).

### H15 (P2-15, temuan C2, usaha S)
- **Ubah:** Termin pembayaran default per customer (`CustomerEntity.defaultPaymentTermDays` / `terminHari`) otomatis disalin menjadi `dueDate` invoice saat customer dipilih di layar buat invoice.
- **File:** `lib/ui/screens/buat_invoice.dart`, `lib/core/entities.dart:542`.
- **Uji penerimaan (test GAGAL dulu):** Skenario UI/Repo: customer dengan termin 14 hari dipilih $\rightarrow$ `dueDate` invoice otomatis terisi tanggal transaksi + 14 hari kerja.
