# Tugas agy — batch 5 (P0: keamanan dan data salah/hilang)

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

Laporan: `docs/LAPORAN_AGY_2026-11-B5.md` (per tugas: commit, file:baris, test baru, hasil analyze/test, hasil grep jalur lain, "Perlu keputusan owner").


### F1  (P0-1, temuan SYS, usaha S)
- **Ubah:** Batasi tulis `system/meta` hanya untuk owner. Staf boleh membaca
- **File:** `firebase/firestore.rules:142-144`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Test emulator: akun operator dan admin non-owner gagal menulis `system/meta`; owner berhasil; staf tetap bisa membaca

### F2  (P0-2, temuan SYS, usaha S)
- **Ubah:** Penghitung `system/nomor_*` hanya boleh naik tepat 1 (`request.resource.data.<field> == resource.data.<field> + 1`) dan tidak boleh dihapus
- **File:** `firestore.rules:142-144`; nama field dicek di `firestore_sync_manager.dart:177`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Test emulator: naik +1 diterima; turun atau loncat ditolak

### F3  (P0-3, temuan SYS, usaha S)
- **Ubah:** Di `_terapkanReset`, abaikan sinyal reset bila `resetBy` bukan email owner (pertahanan kedua di sisi klien)
- **File:** `lib/core/firestore_sync_manager.dart:1424-1438`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Unit test lewat `terapkanResetUntukTes`: meta dengan `resetBy` operator tidak memanggil purge

### F4  (P0-4, temuan LB-1, usaha S)
- **Ubah:** Tambah barang hanya membuat tugas bila pesanan **sudah punya tugas**. Kalau belum, biarkan `_mulaiProduksiJikaSiap` membuat semua tugas saat DP/ACC
- **File:** `lib/core/indopack_repository.dart:2806-2825`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: invoice disetujui tanpa bayar → tambah barang → belum ada tugas → catat DP → ada tugas untuk **semua** baris

### F5  (P0-5, temuan LB-2, usaha S)
- **Ubah:** "Izinkan tanpa DP" hanya mengisi `produksiTanpaDp`. `statusApproval` berubah ke Disetujui hanya bila tidak ada alasan ACC lain (margin, MOQ, diskon, kredit)
- **File:** `indopack_repository.dart:3242-3247`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: invoice tertahan karena margin 7% + tanpa DP → owner izinkan tanpa DP → status tetap Menunggu Persetujuan dengan alasan margin tampil

### F6  (P0-6, temuan LB-3, usaha S)
- **Ubah:** `stokDipesan` juga menghitung invoice 'Menunggu Persetujuan'
- **File:** `indopack_repository.dart:3405-3434`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: stok 5.000, dua invoice tertahan masing-masing 4.000 → invoice kedua ditolak `pastikanStokCukup`

### F7  (P0-7, temuan KP, usaha S)
- **Ubah:** `_applyCustomerRetur` memanggil `_cekPeriode(retur.tanggal)`
- **File:** `indopack_repository.dart:7941-8000`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario: tutup buku 31-Okt, retur bertanggal 15-Okt → `StateError`; retur 5-Nov lolos

### F8  (P0-8, temuan KP, usaha S)
- **Ubah:** Penyelesaian opname memanggil `_cekPeriode`
- **File:** `lib/core/opname.dart` (extension `:104`)
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario sama untuk opname

### F9  (P0-9, temuan KP, usaha S)
- **Ubah:** `terapkanSelisihFaktur` memanggil `_cekPeriode` (lewat `cekPeriode` publik, `indopack_repository.dart:8201`)
- **File:** `lib/core/selisih_faktur.dart:67`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Skenario sama untuk faktur supplier

### F10  (P0-10, temuan KP, usaha S)
- **Ubah:** Rules: hapus invoice hanya oleh owner. Hapus customer hanya oleh owner. App memakai status Batal, bukan hapus
- **File:** `firestore.rules:91,105`
- **Uji penerimaan (tulis DULU, harus gagal sebelum perbaikan):** Test emulator: admin non-owner gagal menghapus invoice yang sudah disetujui; owner berhasil
