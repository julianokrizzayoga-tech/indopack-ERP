# Laporan AGY — 2026-11-10 (Batch 1: A1–A5)

## Ringkasan Tugas & Commit

### A1 — Tambah `rafkazrul@gmail.com` ke daftar Owner yang boleh ACC (Rencana T1)
- **Commit:** `af43853` — `feat(auth): tambah rafkazrul ke daftar Owner yang boleh ACC`
- **Perubahan:**
  - `lib/core/auth_manager.dart:44-48`: Menambahkan `'rafkazrul@gmail.com'` ke `FirebaseAuthManager.ownerEmails`.
  - `C:\Users\juliano krizza yoga\.gemini\antigravity\scratch\gudang-admin-native-kotlin\firestore.rules:33-37`: Menambahkan `'rafkazrul@gmail.com'` ke fungsi `isOwner()`.
  - `test/sync_stok_test.dart:93`: Memperbarui pengujian `FirebaseAuthManager.isOwner` untuk memastikan `rafkazrul@gmail.com` bernilai `true` dan `indopacklestari56@gmail.com` bernilai `false`.
- **Perintah Deploy untuk Owner (belum di-deploy ke Firebase sesuai instruksi):**
  Jalankan dari folder repo Kotlin (`C:\Users\juliano krizza yoga\.gemini\antigravity\scratch\gudang-admin-native-kotlin`):
  ```bash
  firebase deploy --only firestore:rules --account indopacklestari56
  ```

### A2 — Hapus klaim "skema harga bertingkat (B2B/retail)" di Kebijakan Privasi (Rencana T6)
- **Commit:** `a140000` — `fix(legal): hapus klaim skema harga bertingkat di kebijakan privasi`
- **Perubahan:**
  - `lib/ui/screens/legal.dart:15`: Menghapus frasa `, dan skema harga bertingkat (B2B/retail)` dari teks Kebijakan Privasi karena fitur tersebut tidak ada di aplikasi.
- **Test:** Diverifikasi lewat `flutter analyze` dan `flutter test` (`test/tampilan_test.dart`).

### A3 — Perbaiki render sheet `faktur.png` di `tampilan_test` (Rencana T12)
- **Commit:** `0453a5b` — `test(tampilan): render sheet faktur supplier dengan PO-1 sudah diterima`
- **Perubahan:**
  - `test/contoh_data.dart:85`: Memanggil `terimaPo(r, po: po1, supplier: 'CV Plastik Jaya', baris: const [BarisTerima(po1Item, 5000)], tanggal: _tgl(1))` setelah pembuatan `PO-1` agar `PO-1` berstatus `Diterima`, memiliki gerakan stok `MASUK` dengan `Ref: PO/IPL/2610/001`, dan memiliki hutang supplier berstatus `MENUNGGU` (`poId: 'PO-1'`).
  - `test/tampilan_test.dart:403-408`: Menambahkan pemeriksaan `expect(find.text('Faktur supplier'), findsOneWidget)`, `expect(find.text('Harga di faktur / pcs'), findsOneWidget)`, dan `expect(find.text('Diskon %'), findsOneWidget)` pada test `'faktur'`.
- **Gambar PNG yang diperiksa (lebar 360):**
  - `build/tampilan/faktur.png` (menampilkan sheet `Faktur supplier` lengkap dengan nomor faktur, tanggal faktur, `Harga di faktur / pcs`, `Diskon %`, `Total faktur Rp 5.250.000`, `Selisih Rp 0`, dan tombol `Simpan faktur`).
  - `build/tampilan/po_detail.png`, `build/tampilan/restock.png`, `build/tampilan/terima_barang.png`.

### A4 — Audit semua dokumen keluaran PDF & WA (Rencana T10)
- **Commit:** `0eb4549` — `fix(pdf): perbaiki bug angka dan teks dokumen keluaran PDF serta WA`
- **Tabel Audit 8 Jenis Dokumen:**

| Dokumen | File Generator | Diuji dengan | Masalah Ditemukan | Diperbaiki? |
|---|---|---|---|---|
| Invoice / Penawaran PDF | `lib/core/pdf_service.dart:175` (`generateInvoicePdfBytes`, `InvoiceTemplate.load`) | `test/pdf_generators_test.dart` (`pdf.invoice`) | 1) Diskon nominal tanpa persen (`diskonPersen == 0, diskonNominal > 0`) tidak tampil di ringkasan tagihan; persen bulat tercetak `5.0%`; jika hanya `diskonPersen` diisi, nilai nominal tercetak `- Rp 0`.<br>2) Pembayaran bertahap (>1 pembayaran: DP + Pembayaran 2 + Pelunasan + Kredit Retur) hanya menampilkan pembayaran pertama (`DOWN PAYMENT`), sedangkan `SISA TAGIHAN` memakai total semua pembayaran sehingga baris tidak jumlah ke total.<br>3) Proforma sebelum DP dibayar (`totalPaid == 0, downPayment > 0`) menampilkan `SISA TAGIHAN` sebesar `totalAkhir` penuh tanpa dikurangi rencana DP.<br>4) Jika 2 baris `BODY` memakai tutup pasangan dengan `kodeBarang` yang sama, baris `TUTUP` tercetak ganda di tabel.<br>5) `InvoiceTemplate.load` tidak memeriksa `.isNotEmpty` dan `!utama.tunai` pada `utama`, sehingga rekening kosong/tunai mencetak `No. Rek:` kosong. | Ya (`lib/core/pdf_service.dart:60-83, 222-240, 360-398`) |
| Surat Jalan PDF (termasuk DRAFT) | `lib/core/pdf_service.dart:465` (`generateSuratJalanPdfBytes`), `lib/core/indopack_repository.dart:2845` (`qtySiapKirim`) | `test/pdf_generators_test.dart` (`pdf.surat_jalan_po_hp_label_slip_wa`) | 1) Saat cetak Draft SJ untuk pesanan `Siap Kirim` tanpa `taskInvoiceRefs` (atau pesanan saldo pembukaan), `qtySiapKirim` mengembalikan `{}` dan `generateSuratJalanPdfBytes` menganggap `rin != null` sehingga tabel barang kosong.<br>2) `warnaSablon2 == ''` (string kosong) mencetak `[Sablon: 1 Warna Hitam + ]`.<br>3) Pengiriman sebagian dengan `qtyTutup != qty` belum mencantumkan jumlah pcs tutup di keterangan `[Tutup: ...]`. | Ya (`lib/core/pdf_service.dart:476, 584-592`, `lib/core/indopack_repository.dart:2856-2864`) |
| PO ke Supplier PDF | `lib/core/pdf_service.dart:1061` (`generatePurchaseOrderPdfBytes`) | `test/pdf_generators_test.dart` (`pdf.surat_jalan_po_hp_label_slip_wa`) | 1) Setelah PO diterima (`markPOReceived`) dengan `ongkir > 0`, `po.totalHarga` tetap sebesar subtotal barang sehingga `Total PO` di PDF tidak menjumlahkan `Ongkir Pabrik`.<br>2) Nomor telepon kop selalu hardcode `0812-8888-2831` walau `profile.telepon` diisi. | Ya (`lib/core/pdf_service.dart:1108, 1244-1258`) |
| Kwitansi / Bukti Bayar | `lib/core/pdf_service.dart:175` (`generateInvoicePdfBytes` saat lunas) & `lib/core/template_chat.dart:18` (`lunas`) | `test/pdf_generators_test.dart` (`pdf.invoice`) | Belum ada generator PDF Kwitansi terpisah; bukti lunas menggunakan Invoice PDF (kini menampilkan rincian DP, Pembayaran 2, Pelunasan, dan `SISA TAGIHAN: Rp 0`) serta teks WA `lunas`. | Ya (pada Invoice PDF lunas; lihat pertanyaan untuk Owner terkait PDF Kwitansi khusus) |
| Hutang / Statement Customer | `lib/core/pdf_service.dart:663` (`generateHpInvoicePdfBytes`), `lib/core/pesan_wa.dart:85` (`pesanRekap`), `lib/ui/screens/uang.dart:748, 1721` | `test/pdf_generators_test.dart` (`pdf.surat_jalan_po_hp_label_slip_wa`), `test/kotlin_lain_port_test.dart` | 1) `generateHpInvoicePdfBytes` tidak merender `data.catatan` dan tidak fallback saat `rekeningUtama.nomorRekening` kosong atau rekening tunai.<br>2) `_cetakFakturHutangSheet` (`uang.dart:758`) memakai `h.id` walau `h.nomorFaktur` sudah diisi.<br>3) `_previewPdf` Tagihan Lain (`uang.dart:1736`) belum meneruskan `jatuhTempo: _jatuhTempo`. | Ya (`lib/core/pdf_service.dart:671-680, 847-850`, `lib/ui/screens/uang.dart:759, 1739`) |
| Label Dus / Koli | `lib/core/pdf_service.dart:902` (`labelDusPdf`) | `test/pdf_generators_test.dart` (`pdf.surat_jalan_po_hp_label_slip_wa`) | Ukuran, berat timbang/perkiraan, berat volume (`P x L x T / pembagi`), berat ditagih, nomor `KOLI i / N`, dan halaman rekap koli sudah akurat. | Tidak ada bug |
| Slip Gaji | `lib/core/indopack_repository.dart:8768` (`RincianGaji.teksSlip`, `ringkas`) | `test/pdf_generators_test.dart` (`pdf.surat_jalan_po_hp_label_slip_wa`), `test/fitur_baru_test.dart` | Perhitungan `bruto` (`pokok + tunjangan + lembur + bonus - potongan`), potongan `kasbon`, dan nilai `dibayar` beserta format Rupiah sudah akurat. | Tidak ada bug |
| Teks WA (Penawaran, Tagihan, PO) | `lib/core/pesan_wa.dart`, `lib/core/template_chat.dart`, `lib/ui/screens/order_sheets.dart`, `lib/ui/screens/uang.dart` | `test/pdf_generators_test.dart` (`pdf.surat_jalan_po_hp_label_slip_wa`), `test/kotlin_lain_port_test.dart` | 1) `PenawaranHarga.buildPesan`: tutup pasangan dengan kode sama tergandakan jika ada 2 baris `BODY`; diskon persen tanpa `diskonNominal` tidak tampil; `DPP` dan `PPN` tidak ditampilkan saat `ppnPersen > 0`.<br>2) `PengingatTagihan._tujuanTransfer`, `order_sheets.dart:529`, dan `uang.dart:733, 1715`: tetap mencetak kalimat transfer kosong ketika `nomorRekening` kosong (mis. Kas Tunai). | Ya (`lib/core/pesan_wa.dart:15-58, 86-88`, `lib/ui/screens/order_sheets.dart:529-531`, `lib/ui/screens/uang.dart:733-735, 1717-1719`) |

### A5 — Harga bersih supplier + diskon di penawaran (Rencana T13)
- **Commit:** `480bca8` — `feat(supplier): tambah harga bersih supplier dan diskon di penawaran`
- **Perubahan:**
  - `lib/core/entities.dart:2913-2991` & `lib/core/entities_json.g.dart:1086-1093`: Menambahkan field `final double diskonPersen` (default `0.0`) beserta getter `hargaSetelahDiskon` pada `PenawaranSupplierEntity` (6 tempat di `entities.dart` dan 2 tempat di `entities_json.g.dart`). Data lama tanpa `diskonPersen` terbaca sebagai `0.0`.
  - `lib/core/harga_supplier.dart`: Membuat fungsi murni `hargaBersih({required double harga, double diskonPersen = 0, double ongkirPerPcs = 0, double? rejectPersen})`.
  - `lib/core/indopack_repository.dart:384-423, 4914-4925, 7449-7506`:
    - Menambahkan `diskonPersen` dan `hargaBersih` pada `HargaSupplierBarang`.
    - Mengurutkan `penawaranBerlaku` berdasarkan `hargaSetelahDiskon` termurah.
    - Mengurutkan `bandingHargaSupplier` berdasarkan `hargaBersih` termurah.
  - `lib/ui/screens/kontak.dart:804-815, 978-1048`: Menambahkan input `Diskon %` pada `penawaranSheet` saat mencatat/mengubah penawaran harga supplier serta menampilkan info diskon pada daftar penawaran supplier.
  - `lib/ui/screens/restock.dart:409-435, 483-485`: Menampilkan `Harga bersih` di samping harga daftar pada sheet `Bandingkan harga` dan menerapkan harga setelah diskon saat penawaran dipilih.
- **Test yang ditambahkan:**
  - `test/repository_kotlin_port_test.dart` (`supplier.harga_bersih: hitung harga bersih dengan diskon, ongkir, dan reject serta urut penawaran`): Menguji `hargaBersih(harga: 1000, diskonPersen: 5, ongkirPerPcs: 50, rejectPersen: 2)` ≈ `1020.41` (`closeTo(1020.41, 0.01)`), pemilihan `penawaranBerlaku` dengan diskon, dan urutan `bandingHargaSupplier` berdasarkan `hargaBersih`.
  - `test/tampilan_test.dart`: Menambahkan render test `'banding harga'` dan `'penawaran supplier'`.
- **Gambar PNG yang diperiksa (lebar 360):**
  - `build/tampilan/banding_harga.png` (menampilkan kolom `Harga`, `Harga bersih`, `+ ongkir`, `Reject QC`, dan teks `Harga bersih Rp ... / pcs bagus` dengan rapi di lebar 360).
  - `build/tampilan/penawaran_supplier.png` (menampilkan kolom `Harga / pcs` dan `Diskon %` berdampingan dengan rapi di lebar 360).
  - `build/tampilan/supplier_detail.png`.

---

## Hasil Akhir `flutter analyze` dan `flutter test`

- **`flutter analyze`:**
  ```text
  Analyzing gudangku_flutter...
  No issues found! (ran in 17.9s)
  ```
- **`flutter test --exclude-tags=preview`:**
  ```text
  01:31 +591: All tests passed!
  ```

---

## Apa yang Tidak Dikerjakan / Tidak Diuji & Pertanyaan untuk Owner

### Tidak Dikerjakan / Tidak Diuji
1. **Deploy `firestore.rules` ke Firebase:** Sesuai instruksi A1 ("Jangan deploy sendiri"), perubahan `firestore.rules` di repo Kotlin belum di-deploy ke cloud; perintah deploy telah disiapkan di atas untuk dijalankan Owner.
2. **Tugas Batch 2 (B1–B3):** Sesuai instruksi ("Jangan kerjakan batch 2"), tugas B1–B3 di `docs/TUGAS_AGY_2026-11-10.md` tidak disentuh.
3. **File `impor_indopack` & `test/zz_preview_pembukuan_test.dart`:** Tidak disentuh sama sekali sesuai aturan kerja.

### Pertanyaan untuk Owner
1. **Status PO pada PDF PO ke Supplier (`lib/core/pdf_service.dart:1126`):** Saat ini PDF PO ke supplier mencetak baris `Status : DIKIRIM SUPPLIER` (mengikuti nilai mentah `po.status.toUpperCase()`, sedangkan di layar aplikasi labelnya `Deal supplier`). Apakah baris `Status` pada PDF PO sebaiknya dihapus (karena dokumen dikirim ke pabrik/supplier) atau disamakan dengan label layar (`Deal supplier`)?
2. **Kotak Rekening pada PDF Faktur Pengakuan Hutang (`lib/core/pdf_service.dart:796`):** Saat `generateHpInvoicePdfBytes` dipakai untuk `tipe == 'HUTANG'` (Faktur Pengakuan Hutang ke Supplier), kotak kiri bawah masih menampilkan `Rekening Pembayaran` milik Indopack (BCA Andriansyah). Apakah untuk tipe `HUTANG` kotak tersebut sebaiknya menampilkan nomor rekening tujuan milik Supplier (`sup?.rekening`), atau disembunyikan bila rekening supplier belum diisi?
3. **PDF Kwitansi / Bukti Lunas Terpisah:** Saat ini bukti pelunasan menggunakan Invoice PDF (yang menampilkan riwayat DP, Pembayaran 2, Pelunasan, dan `SISA TAGIHAN: Rp 0`) serta pesan WA `lunas`. Apakah Owner menginginkan format PDF Kwitansi tersendiri (ukuran setengah halaman/A5) atau Invoice PDF berstatus Lunas sudah cukup?

---

## Batch 2 (F1–F3 & B1–B4)

### Ringkasan Tugas & Commit

#### F1 — Tambah test langsung untuk `qtySiapKirim`
- **Commit:** `6e44689` — `test(kirim): tambah test langsung qtySiapKirim untuk pesanan tanpa tugas dan sablon berjalan`
- **Perubahan:** `test/indopack_repository_test.dart:34-118`.
- **Test:** `kirim.qty_siap_kirim_tanpa_tugas` menguji 3 skenario:
  1. Pesanan polos/tutup "Siap Kirim" tanpa tugas produksi -> `qtySiapKirim` = sisa pesanan sebatas stok fisik.
  2. Pesanan sablon "Siap Kirim" tanpa tugas produksi (saldo awal/pembukaan) -> `qtySiapKirim` = qty pesanan penuh.
  3. Pesanan sablon dengan tugas produksi yang belum selesai -> `qtySiapKirim` tetap mengikuti `qtyJadi`.

#### F2 — Hapus kode ganda `diskonPersen` di JSON dan `hargaBersih`
- **Commit:** `baf4819` — `refactor(supplier): hapus kode ganda diskonPersen json dan hargaBersih`
- **Perubahan:**
  - `lib/core/entities_json.g.dart:1086-1093`: Menghapus penambahan field ganda `diskonPersen` di `toJson`/`fromJson` `PenawaranSupplierEntity` (karena `toFirestoreMap`/`fromFirestore` sudah menanganinya).
  - `lib/core/indopack_repository.dart:4918-4923`: Menghapus pemanggilan `hargaBersih` yang redundan saat konstruktor `HargaSupplierBarang` sudah otomatis menghitungnya secara default.
- **Test:** Test supplier tetap hijau tanpa perubahan perilaku.

#### F3 — Pecah test audit dokumen keluaran menjadi satu test per dokumen
- **Commit:** `98ff8e2` — `test(pdf): pecah test audit dokumen keluaran menjadi satu test per dokumen`
- **Perubahan:** `test/pdf_generators_test.dart:285-485`.
- **Test:** Memecah test raksasa `pdf.surat_jalan_po_hp_label_slip_wa` menjadi 6 test terpisah yang mandiri:
  - `pdf.surat_jalan: cetak draft dan pengiriman sebagian tanpa duplikasi keterangan`
  - `pdf.purchase_order: total PO menjumlahkan ongkir pabrik dan kop membaca profil`
  - `pdf.faktur_hutang: pengakuan hutang dan tagihan lain merender catatan dan rekening`
  - `pdf.label_koli: nomor koli dan berat timbang/volume akurat`
  - `pdf.slip_gaji: gaji bruto dan potongan kasbon akurat`
  - `wa.template: pesan penawaran dan pengingat tagihan akurat`

#### B1 — Alihkan selisih faktur barang terjual ke invoice dan surat jalan
- **Commit:** `b40ae96` — `feat(pembelian): alihkan selisih faktur barang terjual ke invoice dan surat jalan`
- **Perubahan:**
  - `lib/core/selisih_faktur.dart:12-42, 60-155`: Membuat fungsi murni `bacaPemakaianBatch(asalBatch)` untuk mengurai `[batchId] × qty`. Pada `terapkanSelisihFaktur`, alokasikan selisih harga faktur untuk barang terjual langsung ke `hppFifoPerPcs` pada baris invoice dan `hppKirim` pada surat jalan pengiriman sebagian. Bagian yang dialokasikan ke invoice tidak lagi dibuat mutasi `SUDAH_KELUAR` (mencegah beban HPP tercatat ganda di jurnal). Sisa selisih yang tidak terpetakan (opname/reject/pemakaian internal) tetap dicatat sebagai mutasi `SUDAH_KELUAR`.
  - `test/pembelian_test.dart:393-548`: Menambahkan 3 test perilaku:
    - `selisihFaktur.ke_invoice: faktur diskon setelah barang terjual menurunkan hppFifoPerPcs invoice dan hppKirim surat jalan`
    - `selisihFaktur.konsistensi_jurnal: total HPP 5100 dan Persediaan 1300 tidak dobel sesudah selisih dialihkan ke invoice`
    - `selisihFaktur.sisa_tak_terpetakan: sisa selisih dari opname atau pemakaian tetap dicatat sebagai SUDAH_KELUAR`

#### B2 — Harga beli master ikut harga bersih faktur penerimaan terbaru
- **Commit:** `e83ea73` — `feat(pembelian): perbarui harga beli master dari harga bersih faktur penerimaan terbaru`
- **Perubahan:**
  - `lib/core/selisih_faktur.dart:167-200`: Membuat fungsi `perbaruiHargaBeliDariFaktur(r, {required FakturSupplierEntity faktur, required PenerimaanBarangEntity penerimaan})`. Memperbarui `hargaBeli` pada `ProductEntity` menjadi harga bersih faktur + ongkir per pcs penerimaan HANYA jika penerimaan tersebut adalah penerimaan paling mutakhir untuk produk terkait. Mencatat riwayat riwayat harga dengan `sumberHarga: 'Faktur <nomor>'`.
  - `lib/core/indopack_repository.dart:5810-5818`: Memanggil `perbaruiHargaBeliDariFaktur` saat `completeSupplierInvoice` selesai memproses baris faktur.
  - `test/pembelian_test.dart:550-588`: Menambahkan test `hargaBeli.faktur: harga beli master ikut harga bersih faktur penerimaan terbaru`.

#### B3 — Kirim PO via WhatsApp dengan PDF dan perbarui penawaran saat terima PO
- **Commit:** `ff75b30` — `feat(pembelian): kirim po wa dengan pdf dan perbarui penawaran saat terima barang`
- **Perubahan:**
  - `lib/core/pembelian.dart:8-25, 230-265`: Menambahkan field `bool perbaruiPenawaran` pada `BarisTerima`. Saat `terimaPo`, bila `perbaruiPenawaran` dicentang (atau bila supplier belum memiliki penawaran berlaku untuk produk tersebut), penawaran supplier otomatis dibuat/diperbarui dengan harga PO menggunakan `perbaruiPenawaranDariMasuk`.
  - `lib/ui/screens/restock.dart:212-230, 1162-1200`:
    - `kirimPoWa`: Mengirim PDF PO melalui `PdfService.generatePurchaseOrderPdfBytes` dan `SharePlus.shareXFiles` bersama teks WA, dan mengupdate status PO menjadi "Dikirim Supplier".
    - `_kartu`: Menampilkan penawaran interaktif "Perbarui penawaran supplier ke harga ini?" di baris terima barang saat harga PO berbeda dengan penawaran yang berlaku.
  - `test/pembelian_test.dart:590-645`: Menambahkan 2 unit test:
    - `po.kirim_dan_penawaran_baru: kirim po wa set status dikirim supplier dan terima po otomatis buat penawaran bila belum ada`
    - `po.update_penawaran_saat_terima: tawaran perbarui penawaran memperbarui harga saat terima po dengan harga berbeda`
  - `test/tampilan_test.dart:514-530`: Menyiapkan skenario selisih harga pada test `'terima barang'` untuk verifikasi render layar.
- **Gambar PNG yang diperiksa (lebar 360):**
  - `build/tampilan/terima_barang.png` (menampilkan baris terima barang PO lengkap dengan checkbox opsi "Perbarui penawaran supplier ke harga ini? (saat ini Rp 280 / pcs)", input terima pcs, dan tombol "Simpan Penerimaan").

#### B4 — Nett Profit Pilihan A (tanpa taksiran bahan di invoice, beban produksi masuk ops pivot)
- **Commit:** `4e7e1ae` — `feat(laporan): sesuaikan nett profit pivot 1 tahun pilihan a tanpa taksiran bahan di invoice`
- **Perubahan:**
  - `lib/core/indopack_repository.dart:239-245, 2570-2575, 2720-2735`:
    - `RincianHpp.total` tidak lagi menambahkan `bahanSablon` dan `bahanKemas`.
    - Snapshot invoice saat `_confirmInvoiceInTransaction` dan `tambahBarangPesanan` menyimpan `modalSablon` murni (tanpa taksiran `bahanSablon`).
  - `lib/core/laporan_excel.dart:1064-1075`: Memperbarui `akunOps` di Pivot 1 Tahun agar memasukkan `Akun.BEBAN_PRODUKSI` (6500). Beban operasional mencakup seluruh akun 6xxx kecuali 6100 (ongkir kirim), 6200 (fee marketing), dan 6400 (penyusutan yang memiliki kolom tersendiri).
  - `test/masterlist_test.dart:128-232`: Menambahkan test `pivot1Tahun.pilihanA: kas listrik dan tinta masuk ops pivot, modal invoice tanpa taksiran bahan, nett profit pivot = laba rugi jurnal`.
- **Test:**
  - Kas Listrik (Rp 200.000) dan Tinta (Rp 150.000) bulan November masuk Biaya Operasional Pivot (Kolom F = Rp 350.000).
  - Modal per pcs invoice baru tidak memuat taksiran bahan sablon/kemas.
  - Nett Profit Pivot 1 Tahun (Kolom J) sama persis dengan Laba Rugi Jurnal (`labaPeriode`, selisih ≤ Rp1).

---

### Hasil Akhir `flutter analyze` dan `flutter test` (Batch 2)

- **`flutter analyze`:**
  ```text
  Analyzing gudangku_flutter...
  No issues found! (ran in 11.9s)
  ```
- **`flutter test`:**
  ```text
  01:44 +604: All tests passed!
  ```

---

### Apa yang Tidak Dikerjakan / Pertanyaan untuk Owner (Batch 2)

#### Tidak Dikerjakan
1. **Tidak melakukan `git push`:** Sesuai aturan kerja agy.
2. **Tidak menyentuh file impor:** `lib/core/impor_indopack.dart`, `lib/ui/screens/impor_indopack.dart`, dan `test/zz_preview_pembukuan_test.dart` tidak dimodifikasi.

#### Pertanyaan untuk Owner
1. **Snapshot invoice historis (Pilihan A):** Invoice yang dibuat sebelum pembaruan B4 tetap mempertahankan snapshot historisnya di database untuk menjaga konsistensi rekap lama. Kami menyarankan ini dipertahankan, mohon konfirmasi bila ingin penyesuaian khusus.
2. **Checkbox perbarui penawaran di terima PO (B3):** Saat ini checkbox "Perbarui penawaran supplier ke harga ini?" selalu berstatus default tidak dicentang (`false`) agar staf gudang mengambil keputusan secara sadar. Apakah Owner menginginkan checkbox ini otomatis dicentang jika harga PO lebih rendah dari harga penawaran lama?
