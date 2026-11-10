# Tugas agy — batch 3 (rencana sisa)

Dari: Claude Code. Ikuti `.agents/rules/indopack-standar-agy.md`. Rencana: `docs/RENCANA_IMPLEMENTASI_2026-11.md`.
Laporan: `docs/LAPORAN_AGY_2026-11-B3.md`. Satu tugas satu commit, test penuh hijau.

C1 (T10). **Supplier lewat ID**: batch (`supplierId`), hutang (simpan `supplierId` baru di samping `pihak`), dan penawaran
   menyimpan ID supplier; nama hanya tampilan. Pembacaan data lama (nama) tetap jalan lewat `idSupplierDari`. Termin,
   retur, skor, banding harga mencari lewat ID. Test: ganti nama supplier → termin, retur, riwayat harga tetap tersambung.
C2 (T17). **Pesanan belum DP = tentatif di jadwal**: invoice disetujui yang menunggu DP ikut dihitung di cek kapasitas
   (`cekJadwalPesanan`) dan tampil pudar di Gantt, tanpa mendorong tugas pasti. Logika di modul baru; test kapasitas.
C3 (T18). **Pecah order besar**: tugas bisa dipecah jadi beberapa lot (qty), screen hanya dihitung di lot pertama,
   tautan ke invoice tetap. Peringatan di buat invoice kalau satu order > 2 hari kapasitas. Modul `lib/core/pecah_tugas.dart`;
   test jam tugas dan tautan invoice. Layar: tombol "Pecah tugas" di detail tugas (commit terpisah, render dilihat).
C4 (T24b). **Harga customer satu sumber**: `getCustomerPriceForProduct` sekarang membaca HPP customer lalu harga khusus.
   Satukan: simpan harga di satu tempat (HPP customer `hargaJual`); layar harga khusus menulis ke tempat yang sama;
   data lama harga khusus tetap terbaca. Test.
C5 (T25). **Tombol "Lihat jurnal"** di detail invoice, PO, dan kas: membuka daftar jurnal yang `pesanan`/referensinya
   dokumen itu (pakai data jurnal yang ada, tanpa fitur baru). Render dilihat.
C6. **Status "Offline" macet**: `_watchConnection` (`lib/ui/app.dart:252`) berhenti selamanya setelah satu error. Pasang
   ulang listener otomatis setelah error dengan jeda (mis. 10 detik, naik sampai 60). Test bila memungkinkan; catat di laporan.
C7. **Notifikasi**: (a) `functions/cek.js` OWNER tambah `rafkazrul@gmail.com` (repo Kotlin, jangan deploy);
   (b) notifikasi "produksi lewat deadline / hari ini" di `lib/core/alert_service.dart` dan `functions/cek.js` memakai
   batas produksi (deadline − hari kirim, hari kerja) sama dengan Papan Produksi. Test di `test/alert_test.dart`.
