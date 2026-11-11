---
trigger: always_on
description: Standar kerja wajib untuk agy di repo Flutter Indopack (gudangku). Dibuat dan dievaluasi oleh Claude Code; dibaca sebelum setiap tugas.
---

# Standar kerja agy — Indopack Lestari (Flutter)

Owner memakai app Flutter ini sebagai ERP (Kotlin sudah tidak dipakai). Kerjamu akan dievaluasi Claude Code
memakai daftar di bawah. Pelanggaran dicatat di bagian "Pelajaran" dan harus tidak terulang.

## Sebelum mulai
1. Baca `CLAUDE.md` dan `.claude/skills/aturan-kode-indopack/SKILL.md` (aturan kode).
2. Baca tugasmu di `docs/TUGAS_AGY_*.md` (yang terbaru) dan rencana di `docs/RENCANA_IMPLEMENTASI_2026-11.md`.
3. Kerjakan HANYA tugas yang tertulis. Jangan menambah fitur, kolom, layar, atau teks yang tidak diminta. Ragu = tulis pertanyaan di laporan, jangan menebak.
4. Jangan sentuh `lib/core/impor_indopack.dart` dan `lib/ui/screens/impor_indopack.dart` (milik sesi lain), juga `test/zz_preview_pembukuan_test.dart`.

## Cara kerja per tugas
- Satu tugas = satu commit (logika + test dulu; layar boleh commit terpisah). Pesan commit Bahasa Indonesia, format `jenis(area): ringkasan`.
- Logika baru di modul `lib/core/<fitur>.dart` sebagai `extension ... on IndopackRepository`. Di `indopack_repository.dart` hanya titik sambung.
- Setiap perilaku baru punya test. Nama test tanpa spasi di bagian depan: `group.nama: penjelasan`.
- Sebelum commit WAJIB hijau, jalankan persis:
  ```
  export PATH="/c/flsdk/bin:$PATH" PUB_CACHE="C:/pubcache"
  flutter analyze
  flutter test
  ```
  Jangan commit kalau ada error/warning analyze atau test gagal. Jangan menyambung commit dengan `| grep … &&`.
- Perubahan layar: jalankan `flutter test test/tampilan_test.dart`, lalu BUKA gambar `build/tampilan/<layar>.png` dan pastikan tampilannya benar di lebar 360. Sebut file png yang kamu lihat di laporan.
- Field baru di entity: ubah 6 tempat di `entities.dart` (field, konstruktor, copyWith param, copyWith isi, toFirestoreMap, fromFirestore) DAN 2 tempat di `entities_json.g.dart` (generatornya tidak ada; edit manual). Data lama tanpa field harus terbaca dengan nilai bawaan.
- Jangan mengubah nilai data yang sudah tersimpan (status, kode) tanpa pembacaan untuk data lama.

## Aturan bisnis yang sering salah (cek sebelum commit)
- Modal/HPP satu sumber: jangan hitung modal dengan rumus baru di layar; pakai fungsi di `lib/core`.
- Jurnal: ongkir pabrik & selisih pembelian lewat akun 2150 (Pembelian belum ditagih). Penjualan dari invoice lewat Piutang Usaha, jangan lewat kas kategori "Penjualan".
- Tanggal kerja: pakai `JadwalProduksi.majuHariKerja` / `mundurHariKerja` (libur & akhir pekan dilewati), bukan tambah hari kalender.
- Dokumen draft/sementara jangan disimpan ke koleksi yang dibaca banyak modul (mis. `suratJalans`).
- Owner = peran admin. Owner tidak mau ACC kas keluar.

## Laporan akhir (wajib)
Tulis `docs/LAPORAN_AGY_<yyyy-mm-dd>.md`:
- tiap tugas: apa yang diubah, hash commit, test yang ditambah;
- hasil `flutter analyze` dan `flutter test` terakhir (salin baris ringkasnya);
- png yang dilihat untuk perubahan layar;
- apa yang TIDAK dikerjakan atau tidak diuji, dan pertanyaan untuk owner.
Jangan menulis "selesai" untuk yang belum diuji.

## Pelajaran dari evaluasi sebelumnya
(diisi Claude setelah setiap evaluasi; patuhi semuanya)
- [Batch 1, 2026-11-10] Perubahan LOGIKA di luar file tugas (contoh: `qtySiapKirim` di repository diubah di dalam
  commit `fix(pdf)`) wajib commit sendiri + test sendiri yang menguji fungsi itu langsung. Jangan sembunyikan
  perubahan perilaku di commit bertema lain.
- [Batch 1] Jangan menulis kode ganda: kalau `toFirestoreMap`/`fromFirestore` sudah memuat field, `toJson`/`fromJson`
  jangan menambah field yang sama lagi. Kalau konstruktor sudah menghitung nilai bawaan, pemanggil jangan menghitung
  ulang dengan rumus yang sama.
- [Batch 1] Satu test = satu perilaku. Jangan satu test raksasa untuk banyak dokumen; pecah per dokumen supaya
  kegagalan langsung menunjuk dokumen yang salah.
- [Batch 2] Sebelum commit jalankan `flutter test` PENUH (bukan `--exclude-tags` atau satu file saja). Test satu file
  boleh untuk iterasi, tapi bukti sebelum commit = suite penuh.
- [Keamanan] Sebelum mengubah aturan akses/peran, cek keputusan owner di `docs/HANDOFF.md` dan memori proyek. K7 memblokir
  operator dari hutang/jurnal padahal owner (2026-11-08) memutuskan operator TETAP boleh, karena HP operator membuat hutang
  jasa sablon, stok, dan jurnal saat tugas selesai. Perubahan itu di-revert. Ragu = tulis pertanyaan, jangan ubah.
- [Batch 3] Sebelum menambah field, cek field yang sudah ada dengan arti sama. `HutangPiutangEntity.supplierId` ditambah
  padahal `pihakId` sudah menyimpan id supplier; dua field berisi sama = data bisa tidak sinkron. Pakai field yang ada.
- [Batch 3] Kait test di kode produksi seminimal mungkin dan bertipe jelas. Jangan `Stream<dynamic>` + `is DocumentSnapshot`
  dengan nilai bawaan diam-diam (`isFromCache=false`); suntik pabrik stream bertipe, atau uji lewat fungsi murni.
- [Batch 4] Jangan menulis ulang file utuh untuk menambah satu baris (`.gitignore` berubah 100 baris karena akhir baris).
  Pertahankan akhir baris file asli; diff harus hanya baris yang ditambah.
- [Batch 4] Tautan dokumen ke sumber harus dari data yang benar-benar dipakai. Retur mencari PO asal dari batch PERTAMA
  yang punya `noPoPabrik`, bukan batch FIFO yang dikeluarkan retur itu; PO bisa salah bila barang dari beberapa PO.
- [Batch 4, wajib tiap commit] Jalankan `git diff --stat --cached` sebelum commit: jumlah baris berubah per file harus
  sesuai yang memang diubah. Untuk setiap tautan dokumen (poId, supplierId, invoiceId) tanya: berasal dari data yang
  dipakai transaksi INI? Kalau dari daftar umum / elemen pertama = salah.
- [Perbaikan B4] Instruksi "jangan menduplikasi logika X" berarti panggil/kembangkan fungsi yang ada. E1 menyalin urutan
  FIFO `ambilStokFifo` ke retur dan menambah cadangan `referensiDoc` yang tidak diminta. Jangan tambah perilaku di luar tugas.
- [Akuntansi] Satu angka jangan dipakai untuk dua arti. Modal FIFO (harga + ongkir) = nilai stok; harga beli/faktur = nilai
  tagihan supplier. Retur, selisih faktur, dan hutang memakai harga tagihan; persediaan dan HPP memakai modal. Selisihnya
  dijurnal ke akun beban/selisih, tidak hilang.
- [Riset 11 Nov] Hampir semua bug P0/P1 lahir dari pengecekan yang hanya ada di SATU jalur (UI saja, jalur bayar saja, dokumen uang
  saja). Gerbang (stok cukup, tutup buku, ACC, DP) ditaruh di repository dan dicek di SEMUA jalur masuk: grep semua penulis data itu.
- [Riset 11 Nov] Test yang membuktikan bug harus GAGAL dulu di kode lama. Test yang langsung lulus berarti bug tidak ada atau test salah.
- [Batch 5] Sebelum mengubah aturan keamanan (rules), baca pola tulis aplikasi yang sebenarnya. F2 memaksa penghitung nomor naik tepat 1,
  padahal app menulis `max(server, urutan HP) + 1`; aturan menolak nomor sah dan penomoran jatuh ke nomor lokal diam-diam. Kalau rencana dan kode
  bertentangan, ikuti kode yang berjalan dan tulis di 'Perlu keputusan owner'.
- [Batch 5] Test yang badannya kosong atau hanya `skip` bukan bukti. Jangan membuat test 'emulator' tanpa isi; tulis 'BELUM DIJALANKAN' di laporan
  dan jangan menghitungnya sebagai lulus.
- [Batch 5] Menyunting file lewat skrip: jaga akhir baris asli (baca dan tulis biner, atau pakai alat edit). Skrip teks yang mengubah CRLF menjadi LF
  membuat diff ribuan baris.
- [Batch 1] Yang sudah benar dan harus dipertahankan: laporan jujur dengan file:baris, png disebut, analyze/test hijau,
  tidak menyentuh file impor, tidak push.
