# Rencana Implementasi — hasil audit integrasi November 2026

Sumber: `docs/AUDIT_INTEGRASI_ODOO_2026-11.md` (kode temuan H, P, M, I, S, J, A di bawah merujuk ke laporan itu). Dibuat 9 November 2026. Belum ada yang dikerjakan.

## Aturan kerja (dari CLAUDE.md)

- Satu tugas = satu commit. Logika + test dulu, layar di commit terpisah.
- Logika baru masuk modul `lib/core/<fitur>.dart` (extension), bukan ke `indopack_repository.dart`. Di file lama hanya titik sambung.
- Setiap tugas: test baru untuk perilaku baru, lalu `flutter analyze` dan `flutter test` hijau sebelum commit. Perubahan layar dirender di lebar 360 (`test/tampilan_test.dart`).
- Nama test tanpa spasi saat menjalankan satu test: `flutter test --name "a.b"`.
- Menjalankan Flutter: `export PATH="/c/flsdk/bin:$PATH" PUB_CACHE="C:/pubcache"`.
- Redesain UI semua layar **ditahan** (owner, 9 Nov). Tugas di sini hanya menyentuh layar sejauh fiturnya butuh, dengan komponen yang sudah ada.
- Data masih data uji (owner, 9 Nov), jadi migrasi data lama boleh sederhana.

## Keputusan owner yang sudah ada

| Topik | Keputusan |
|---|---|
| Produksi tanpa DP | Masuk produksi kalau disetujui. Owner = peran admin. |
| Surat jalan | Satu surat jalan per invoice (tidak digabung). |
| PO "disetujui" | Sudah deal dengan supplier = status "Dikirim Supplier". |
| Estimasi | Target 3 hari kerja, paling lambat 4–5 hari kerja (±1.000 pcs/jam). |
| DP | Tanpa kolom baru; data masih dummy. |
| Cup kurang | Notifikasi + rekomendasi restock, bukan Urgent. |

## Keputusan yang masih ditunggu (memblok tugas tertentu)

| Kode | Pertanyaan | Memblok |
|---|---|---|
| K1 | Akun ketiga (rafkazrul) boleh memberi ACC, atau hanya dua akun Owner? | T26 |
| K2 | Nett Profit: pilihan A (disarankan) atau B? | T3 — **DIJAWAB: A (owner, 11 Nov 2026)** |
| K3 | Harga bertingkat qty dibuat atau tidak? | T27 atau T28 |

---

## Fase 1 — Angka keuangan yang salah (P0)

### T1. Ongkir pabrik tidak lagi dobel di jurnal (P1) — XS
Kas "Ongkir Pembelian" didebit ke 2150 (kliring), bukan ke Persediaan.
- [ ] `jurnalKas`: kategori `Ongkir Pembelian` → lawan `Akun.PEMBELIAN_BELUM_DITAGIH`.
- [ ] Test: terima PO Rp1.000.000 + ongkir Rp50.000 → cek "Kliring pembelian" = 0 dan "Persediaan vs FIFO" sama.
- File: `lib/core/akuntansi.dart:441`, `test/pembelian_test.dart`.
- Bergantung: —.

### T2. Modal tutup bundel mengikuti tutup yang dipilih (H1) — S
Snapshot modal saat konfirmasi dan tambah barang membaca `pairedKodeBarang`/`qtyTutup`; tanpa tutup, `modalTutup` = 0.
- [ ] Fungsi murni baru (mis. `modalTutupBaris`) di modul `lib/core/hpp_baris.dart`, dipakai `_confirmInvoiceInTransaction` dan `tambahBarangPesanan`.
- [ ] Test dua skenario audit: tutup dipilih tanpa HPP customer → total 1.100; tanpa tutup tapi HPP punya `kodeTutup` → total 1.035.
- [ ] ACC margin <10% ikut angka baru.
- File: `lib/core/hpp_baris.dart` (baru), `lib/core/indopack_repository.dart:2520-2536, 2675-2688`, test baru.
- Bergantung: —.

### T3. Nett Profit dari satu sumber (H7, H4) — M — **K2 = A (11 Nov); dikerjakan sebagai G18 di batch 6**
Pilihan A: Biaya Operasional di Pivot = semua 6xxx kecuali 6100, 6200, 6400 (penyusutan punya kolom sendiri); taksiran tinta/kemas bulanan dikeluarkan dari modal per pcs.
- [ ] `RincianHpp.total` tanpa `bahanSablon`/`bahanKemas`; snapshot konfirmasi dan tambah barang tidak lagi menambahkannya.
- [ ] `akunOps` Pivot memakai semua akun 6xxx kecuali 6100/6200/6400.
- [ ] Test: kas Listrik bulan November masuk Biaya Operasional; kas Tinta tidak terhitung dua kali.
- File: `lib/core/indopack_repository.dart:197-236, 2531, 2683`, `lib/core/laporan_excel.dart:1063-1065`, test Master List/Pivot.
- Bergantung: K2.

### T4. Status posting jurnal terlihat dan tidak bergantung mutasi stok (A1) — M
- [ ] Hapus syarat `db.stockMovements.isEmpty` di `_jadwalJurnal`.
- [ ] Simpan waktu posting terakhir + kode HP (profil usaha), tampil di layar Laporan.
- [ ] Owner punya tombol "Posting sekarang"; posting tertinggal >1 hari muncul di Perlu Tindakan.
- File: `lib/ui/app.dart:192-209`, `lib/core/entities.dart` (profil), `lib/ui/screens/laporan.dart`, Perlu Tindakan, test.
- Bergantung: —. Layar di commit kedua.

### T5. Neraca Excel dan Dashboard dari jurnal, per tanggal akhir periode (A2, A3) — S
- [ ] Sheet Neraca di ekspor dan kartu Dashboard memakai `laporanJurnal(dari, sampai)`, bukan `repo.neraca()`.
- [ ] `repo.neraca()` dihapus kalau tidak dipakai lagi.
- [ ] Test: invoice disetujui yang belum dikirim tidak menambah piutang di Neraca.
- File: `lib/core/laporan_excel.dart:699`, `lib/ui/screens/dashboard.dart:421`, `lib/core/indopack_repository.dart:4624`.
- Bergantung: T1 (supaya angka persediaan sudah benar).

**Checkpoint 1:** analyze + test hijau; ekspor Excel contoh dicek owner (Neraca, Pivot, Master List).

---

## Fase 2 — Jadwal produksi tepat waktu (P0)

### T6. Batas selesai produksi dikurangi hari kirim (S1) — M
- [ ] Setelan "Hari kirim ekspedisi" (bawaan 1 hari kerja) di Aturan produksi.
- [ ] `deadlineWaktu` untuk jadwal = deadline customer − hari kirim (hari kerja, libur dilewati). Deadline customer di invoice tidak berubah.
- [ ] Label Telat/Urgent/Segera memakai batas baru.
- [ ] Test jadwal: pesanan deadline Senin, hari kirim 1 → harus selesai Jumat 17.00.
- File: `lib/core/jadwal_produksi.dart`, `lib/core/indopack_repository.dart:6381`, `lib/ui/screens/sistem.dart`, test jadwal.
- Bergantung: —. Acuan: Odoo `sale_stock` `security_lead`.

### T7. Cup kurang = "Menunggu barang" + saran restock (S2) — M
- [ ] Tugas defisit stok tidak lagi otomatis Urgent (`repo:3085`).
- [ ] Jadwal tugas defisit mulai paling cepat di `estimasiTerima` PO yang memuat barang itu; tanpa PO → di belakang dan berlabel "Menunggu barang".
- [ ] Perlu Tindakan: "Cup kurang untuk PRD-…" dengan tombol Buat PO (`buatPoDariSaran`). Label "terlambat" kalau perkiraan datang PO lewat tanggal mulai.
- [ ] Test: tugas defisit tidak mendahului tugas yang cupnya ada.
- File: `lib/core/indopack_repository.dart:3085, 6403`, `lib/ui/screens/papan_produksi.dart`, Perlu Tindakan, test.
- Bergantung: T6. Acuan: Odoo `reservation_state`, `components_availability_state`.

**Checkpoint 2:** jadwal contoh 10 tugas dicek owner di layar Jadwal/Gantt.

---

## Fase 3 — Data konsisten antar modul (P1)

### T8. Harga beli master ikut barang PO yang diterima (H2) — S
- [ ] `terimaPo` memperbarui `hargaBeli` = harga terima terbaru (+ ongkir/pcs) dan mencatat riwayat harga.
- [ ] Label layar HPP "Modal cup (harga beli terakhir)".
- File: `lib/core/pembelian.dart`, `lib/ui/screens/hpp.dart:206`, `test/pembelian_test.dart`.
- Bergantung: T1.

### T9a. Faktur supplier per barang: logika (P4, J3) — M
- [ ] `completeSupplierInvoice` menerima harga faktur + diskon per baris; hutang = total faktur.
- [ ] Selisih per barang ke batch barang itu; bagian terjual → HPP dan memperbarui `hppFifoPerPcs` baris invoice terkait.
- [ ] Test: faktur diskon 5% untuk satu barang, setengah stok sudah terjual → batch sisa dan HPP invoice ikut turun; Master List = jurnal.
- File: `lib/core/selisih_faktur.dart`, `lib/core/indopack_repository.dart:4093` (titik sambung), test.
- Bergantung: T1. Acuan: Odoo `_apply_price_difference`, ERPNext `adjust_incoming_rate`.

### T9b. Faktur supplier per barang: layar — S
- [ ] Sheet Lengkapi faktur menampilkan baris barang dengan harga PO, kolom harga faktur dan diskon.
- File: layar hutang/faktur di `lib/ui/screens/`.
- Bergantung: T9a.

### T10. Supplier ditautkan lewat ID (P5) — M
- [ ] Batch, hutang, dan penawaran menyimpan ID supplier; nama hanya tampilan. Pembacaan menerima data lama (nama).
- [ ] Termin, retur, skor, dan banding harga mencari lewat ID.
- [ ] Test: ganti nama supplier → termin, retur, dan riwayat harga tetap tersambung.
- File: `lib/core/pembelian.dart:57`, `lib/core/retur_supplier.dart`, `lib/core/indopack_repository.dart:4117, 7301`, entities, test.
- Bergantung: T9a (menyentuh hutang supplier yang sama).

### T11. Laporan jembatan Master List vs Laba Rugi (H5, H6) — M
- [ ] Per bulan: Laba Master List → − taksiran + nyata → ± diskon → ± selisih faktur → = Laba L/R jurnal.
- [ ] Sheet baru di ekspor Master List (atau layar Laporan).
- File: modul baru `lib/core/rekonsiliasi_laba.dart`, `lib/core/laporan_excel.dart`, test.
- Bergantung: T3, T9a.

### T12. Saran restock dengan "pesan paling lambat" (S5) — S
- [ ] Tanggal = tanggal mulai tugas pertama yang butuh barang − lead time supplier (hari kerja).
- [ ] Muncul di Saran Restock dan Perlu Tindakan kalau ≤ hari ini.
- File: `lib/core/indopack_repository.dart:5158` (titik sambung), modul restock, test.
- Bergantung: T7.

### T13. Banding supplier dengan harga bersih (J2) — M
- [ ] Kolom diskon (%) di penawaran supplier.
- [ ] Harga bersih = (harga × (1 − diskon) + ongkir/pcs) ÷ (1 − reject%); urutan banding memakai harga bersih; tampil tanggal datang vs tanggal butuh.
- File: `lib/core/entities.dart:2897`, `lib/core/indopack_repository.dart:7309, 4855`, layar supplier, test.
- Bergantung: T10.

### T14. Cek konsistensi per dokumen (I1, A4) — M
- [ ] Tambah cek Piutang Usaha vs sisa invoice, PPN jurnal vs `rekapPpn`, qty stok vs qty batch.
- [ ] Setiap cek merah menunjukkan dokumen penyebab (acuan ERPNext Stock and Account Value Comparison).
- File: `lib/core/indopack_repository.dart:4492-4523`, layar Laporan, test.
- Bergantung: T1, T5.

**Checkpoint 3:** satu siklus uji penuh (PO → terima → faktur beda harga → jual → kirim → lunas) dengan semua cek konsistensi hijau.

---

## Fase 4 — Alur harian (P2)

### T15. Pilihan DP tanpa persen tetap (J1) — S
- [ ] Pilihan: DP · Lunas di depan · Tempo 7/14/30. DP → isi nominal, persen tampil dari nominal.
- [ ] Default customer lama `dp50`/`dp30` dibaca sebagai DP.
- File: `lib/ui/screens/buat_invoice.dart:53-80, 678-740`, `lib/ui/screens/kontak.dart:260, 349, 412`, test tampilan.
- Bergantung: —.

### T16. Deadline bawaan 3 hari kerja + peringatan >5 hari kerja — S
- [ ] `_deadlineBawaanHari` jadi 3 hari kerja (libur dan akhir pekan dilewati).
- [ ] Kalau perkiraan selesai dari jadwal > 5 hari kerja, tampil peringatan di buat invoice.
- File: `lib/ui/screens/buat_invoice.dart:18, 105, 242`, helper hari kerja di `jadwal_produksi.dart`, test.
- Bergantung: T6.

### T17. Pesanan belum DP tampil "tentatif" di jadwal (S3) — M
- [ ] Cek kapasitas dan Gantt menghitung pesanan menunggu DP sebagai tentatif (warna pudar), tanpa mendorong tugas pasti.
- File: `lib/core/indopack_repository.dart:6604`, `lib/ui/screens/gantt_produksi.dart`, test.
- Bergantung: T6.

### T18a. Pecah order besar: logika (S6) — M
- [ ] Tugas bisa dipecah jadi beberapa lot (qty), screen hanya dihitung di lot pertama.
- [ ] Peringatan kalau satu tugas > 2 hari kapasitas.
- File: modul baru `lib/core/pecah_tugas.dart`, titik sambung jadwal, test.
- Bergantung: T6. Acuan: Odoo `action_split`.

### T18b. Pecah order besar: layar — S
- Bergantung: T18a.

### T19. Surat jalan DRAFT terbit saat produksi selesai (J7, J5) — M
- [ ] Saat semua tugas pesanan selesai: surat jalan status DRAFT (nomor, koli, label siap cetak).
- [ ] Saat serah ke kurir: isi kurir + foto → Dalam Pengiriman; stok keluar dan jurnal tetap di titik ini.
- [ ] Batal sesudah DRAFT: surat jalan ditandai batal (nomor tidak dipakai ulang).
- File: `lib/core/indopack_repository.dart:2970` (titik sambung), modul baru, `lib/ui/screens/surat_jalan.dart`, test.
- Bergantung: —.

### T20. Filter tanggal di Papan Produksi (J4) — S
- [ ] Filter periode seperti layar Invoices; batas 150 baris diganti sesuai periode.
- File: `lib/ui/screens/papan_produksi.dart`, test tampilan.
- Bergantung: —.

### T21. Efisiensi cetak (%) dipakai jadwal (S4) — S
- [ ] Setelan efisiensi (bawaan 100%); saran angka dari `kecepatanAktual` kalau ≥5 tugas.
- File: `lib/core/jadwal_produksi.dart`, `lib/core/indopack_repository.dart:6341`, `lib/ui/screens/sistem.dart:769`, test.
- Bergantung: T6.

### T22. Snapshot fee marketing memakai tabel fee (H8) — XS
- File: `lib/core/hpp_baris.dart` (dari T2), test. Bergantung: T2.

### T23. Tanggal terima barang dipakai mutasi dan batch (P3) — S
- File: `lib/core/indopack_repository.dart:1620-1697, 1793`, test. Bergantung: T1.

### T24. Batas kredit diperingatkan (M1) dan harga customer satu sumber (M2) — S
- File: `lib/core/indopack_repository.dart:2228, 2485`, `buat_invoice.dart`, test. Bergantung: —.

### T25. Tombol "Lihat jurnal" di detail invoice, PO, kas — S
- File: `order_detail.dart`, `restock.dart`, `uang.dart`. Bergantung: T4.

### T26. ACC oleh semua admin — XS — **menunggu K1**
- Kalau K1 = ya: `isOwner`/allowlist rules memasukkan akun ketiga. File: `lib/core/auth_manager.dart:84`, `firestore.rules` (repo Kotlin, owner yang deploy).

**Checkpoint 4:** owner mencoba alur harian di HP: buat invoice DP nominal, tanpa DP, jadwal, surat jalan DRAFT, kirim.

---

## Fase 5 — Rapikan (P3)

- **T27. Harga bertingkat qty** — M — menunggu K3 = ya. Model harga per qty (acuan Odoo `product.pricelist.item.min_quantity`), harga invoice ikut qty.
- **T28. Hapus teks "skema harga bertingkat"** di kebijakan privasi — XS — kalau K3 = tidak. File: `lib/ui/screens/legal.dart:15`.
- **T29.** Ongkir pabrik dibagi menurut nilai barang, plus manual (P2). File: `lib/core/pembelian.dart:38`.
- **T30.** Retur supplier sebagai nota kredit tertaut PO asal (P7). File: `lib/core/retur_supplier.dart`.
- **T31.** `terimaPo` atomik (P6); `hargaSatuan` mutasi KELUAR = modal (I2).
- **T32.** Label status PO "Dikirim Supplier" → "Deal supplier" (nilai data tetap). File: `lib/ui/screens/restock.dart:45`.
- **T33.** Bahan resep dari teks `catatan` ke struktur sendiri (saat modul HPP disentuh lagi).

---

## Urutan dan paralel

```
T1 ─┬─ T5 ── T14
    ├─ T8
    ├─ T9a ─ T9b
    │    └── T10 ── T13
    └─ T23
T2 ── T22
T3 (K2) ─┐
T9a ─────┴─ T11
T6 ─┬─ T7 ── T12
    ├─ T16, T17, T21
    └─ T18a ── T18b
T4 ── T25
T15, T19, T20, T24 berdiri sendiri
```

- Bisa paralel (file berbeda): T1, T2, T6, T15, T19, T20.
- Harus berurutan: T9a → T10 (hutang supplier sama); semua yang menyentuh `indopack_repository.dart` dikerjakan satu per satu.

## Risiko

| Risiko | Dampak | Penanganan |
|---|---|---|
| T1/T9a mengubah jurnal lama → banyak jurnal dibalik sekaligus (batas 25 di `postingJurnal`) | Tinggi | Posting ulang di HP pembukuan sesudah sinkron; data masih uji. |
| T3 mengubah angka Master List yang sudah disetujui owner | Sedang | Tunggu K2; tunjukkan contoh sebelum/sesudah. |
| T6/T7 mengubah urutan jadwal yang sudah dipakai operator | Sedang | Checkpoint 2 bersama owner sebelum lanjut. |
| T10 migrasi ID supplier | Sedang | Baca nama lama tetap didukung; data uji. |
| Sesi impor Excel (`impor_indopack.dart`) jalan paralel | Rendah | Jangan sentuh file itu. |

---

## Status pengerjaan (10 November 2026)

`flutter analyze` bersih, `flutter test` 586/586 lulus di setiap commit.

### Selesai

| Tugas | Commit | Catatan |
|---|---|---|
| T1 ongkir pabrik sekali di jurnal | `c240a30` | |
| T2 modal tutup bundel | `9bd7dd3` | modul `hpp_baris.dart` |
| T4 status posting jurnal | `dfc53e9`, `6a90fee` | tanpa field baru (dari `JurnalEntity.createdAt`) |
| T5 neraca dari jurnal | `36ff912`, `ef54ba5` | ekspor Excel sudah memakai jurnal sejak dulu; yang diubah Dashboard |
| T6 hari kirim ekspedisi | `e9441af`, `e6675c8` | field profil `hariKirim` (bawaan 1) |
| T7 cup kurang = menunggu barang | `0908286` | modul `menunggu_barang.dart` |
| T8 harga beli ikut PO | `d63990d`, `192fa7c` | |
| T9a/b faktur per barang | `26e087e`, `4d76b4c` | bagian terjual masuk HPP jurnal; Master List belum ikut (lihat sisa) |
| T12 pesan paling lambat | `acff83b`, `6c498f9` | saran restock juga menutup kekurangan pesanan walau stok minimum 0 |
| T14 cek konsistensi | `3168bc3` | sebagian: penyebab selisih persediaan per barang |
| T15 DP tanpa persen | `cff37c8` | ikut diperbaiki: Lunas di depan + "sudah dibayar" dulu mencatat Rp0 |
| T16 deadline 3 hari kerja | `6748ac8` | |
| T19 draft surat jalan | `36b8fd3` | PDF bernomor DRAFT, tidak disimpan (aman untuk 58 pembaca surat jalan) |
| T20 filter tanggal Papan Produksi | `c58378b` | |
| T21 efisiensi cetak | `6614844`, `16f12b6` | field profil `efisiensiPersen` (bawaan 100) |
| T22 fee snapshot | `c029f44` | |
| T23 tanggal terima | `ab0b76d` | |
| T24 batas kredit (ACC) | `2151095`, `579129c` | harga customer satu sumber belum |
| T32 label Deal supplier | `a131cc3` | |
| R1/R2 mutasi → pembayaran | `aa9eaa9`, `02c0551` | modul `mutasi_bayar.dart` |
| Kategori sering dipakai + kategori baru | `0a388ea`, `0397023` | modul `kategori_kas.dart` |
| R5 catat massal dicek dulu | `8edeae5` | |

### Belum dikerjakan

- **Menunggu keputusan owner:** T3 (Nett Profit A/B), T11 (bergantung T3), T26 (rafkazrul ACC), T27/T28 (harga bertingkat / teks kebijakan privasi).
- **Belum sempat:** T10 supplier lewat ID, T13 harga bersih supplier + diskon penawaran, T17 pesanan belum DP tentatif di jadwal, T18 pecah order besar, T24b harga customer satu sumber, T25 tombol lihat jurnal, T29 ongkir menurut nilai, T30 retur nota kredit, T31 terimaPo atomik, T33 resep terstruktur, R3 pencocokan mutasi lebih ketat, R4 cek saldo rekening koran, R6 mutasi sinkron.
- **Sisa T9:** Master List untuk bagian yang sudah terjual saat faktur berbeda harga (butuh pemetaan batch → baris invoice).
- **Sisa T14:** cek Piutang Usaha vs sisa invoice (rumus DP/kredit customer/pembukaan perlu dirancang supaya tidak alarm palsu).

### Belum diuji

- Render layar faktur supplier: data contoh `PO-1` di `tampilan_test` belum punya hutang, jadi sheet tidak terbuka saat render.
- Di HP nyata: sinkron field profil baru (`hariKirim`, `efisiensiPersen`) ke HP lain dan app Kotlin; checkpoint 1–4 bersama owner.

