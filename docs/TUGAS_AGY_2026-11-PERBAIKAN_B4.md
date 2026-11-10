# Tugas agy — perbaikan cacat batch 4

Dari: Claude Code (evaluasi batch 4, 2026-11-11). Ikuti `.agents/rules/indopack-standar-agy.md`.
Laporan: tambahkan bagian "Perbaikan" di `docs/LAPORAN_AGY_2026-11-B4.md`.

## E1. PO asal retur supplier salah (commit `923ac39`, D4)

**Lokasi:** `lib/core/retur_supplier.dart`, fungsi `returKeSupplier`, baris ±51–65 (`poAsalId`, `batchesBarang`).

**Cacat:** `poAsalId` diambil dari batch PERTAMA di `db.stockBatches` yang punya `noPoPabrik`, dihitung SESUDAH
`recordReturBarang` mengurangi stok. Batch itu belum tentu batch yang dikeluarkan retur:
- urutan `db.stockBatches` bukan urutan FIFO (FIFO diurutkan `tanggalMasuk` di `ambilStokFifo`, repository ±1940);
- batch yang sudah habis (`qtyTersisa == 0`) tetap ikut dicari;
- kalau barang yang sama datang dari PO-A lalu PO-B, nota kredit bisa tertaut ke PO yang salah.

**Kenapa terjadi:** tautan dibuat dari "data yang kebetulan ada" (daftar batch), bukan dari data yang benar-benar dipakai
transaksi itu. FIFO sudah mengembalikan batch terpakai (`ambilStokFifo(...).asal`, label `PO · supplier · tgl × qty`),
tapi hasil itu dibuang oleh `consumeStockFifo` dan `recordReturBarang`.

**Perbaikan yang diminta (perubahan terkecil):**
1. Ambil PO asal dari batch yang benar-benar dikonsumsi retur ini (pakai hasil `ambilStokFifo`, atau tentukan batch FIFO
   pertama dengan `qtyTersisa > 0` diurutkan `tanggalMasuk` SEBELUM stok dikurangi). Jangan menduplikasi logika FIFO.
2. Kalau retur memakai lebih dari satu PO, tautkan ke PO dengan qty terbesar dan sebut semua PO di `keterangan` nota
   kredit. Jangan buat field baru.
3. Urutan cadangan tetap: `h.poId` → PO batch terpakai → `referensiDoc`.
4. Test baru (satu test = satu perilaku): (a) barang dari PO-A (lama, sudah habis) dan PO-B (sisa) → retur tertaut PO-B;
   (b) `db.stockBatches` diisi tidak urut tanggal → tetap PO FIFO yang benar. Test lama tetap hijau.

## E2. `.gitignore` ditulis ulang 100 baris (commit `90b1a40`, D7)

**Cacat:** untuk menambah 2 baris, seluruh `.gitignore` ditulis ulang sehingga akhir baris berubah (CRLF/LF) dan diff
menjadi 100 baris. Riwayat `git blame` jadi rusak.
**Kenapa terjadi:** file ditulis ulang utuh, bukan diedit di tempat.
**Perbaikan:** kembalikan akhir baris asli `.gitignore` (lihat versi di `0925199`). Diff akhir terhadap `0925199` hanya
boleh berisi baris `firebase/functions/node_modules/` (baris `node_modules/` global tidak diminta: hapus). Cek dengan
`git diff 0925199 -- .gitignore`.

## Supaya tidak terulang
Dua pelajaran ini sudah ada di bagian "Pelajaran" aturan (Batch 4). Sebelum commit, untuk setiap tautan dokumen tanya:
"apakah nilai ini berasal dari data yang dipakai transaksi ini?", dan untuk setiap file yang disentuh cek
`git diff --stat`: jumlah baris berubah harus sesuai yang memang diubah.

Satu cacat = satu commit. `flutter analyze` + `flutter test` PENUH sebelum tiap commit. Jangan deploy, jangan push.
