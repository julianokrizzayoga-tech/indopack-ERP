# PRD APK Indopack Lestari

**Status** · Spesifikasi produk dan acuan penerimaan, 19 November 2026  
**Versi APK di checkout** · 4.48.1+66  
**Referensi UI** · [GudangKu · FigCraft test, Figma asli](https://www.figma.com/design/t2k2DsritvX1nQS94l4Cj3/GudangKu-%C2%B7-FigCraft-test?node-id=0-1)

## 1. Tujuan produk

Indopack Lestari memakai APK untuk mengelola pesanan cup sablon, kapasitas produksi, stok, pengiriman, pembelian, piutang/hutang, dan kas. Operator harus tahu tugas berikutnya tanpa melihat informasi finansial yang tidak diperlukan. Admin harus bisa memproses transaksi tanpa memasukkan angka yang sama dua kali. Owner harus dapat menelusuri angka di dashboard sampai dokumen, buku kas dan jurnalnya.

Keberhasilan berarti jumlah stok, saldo rekening, hutang, piutang dan jurnal cocok dari dua klien yang memakai target backend yang sama. Tiap kontrol bekerja sesuai status dan peran, dan percobaan ulang setelah gagal tidak mengulang efek transaksi.

## 2. Lingkup

- APK Flutter adalah deliverable utama. Flutter Web Admin termasuk verifikasi interoperabilitas untuk transaksi bersama. Prototipe web hanya referensi sampai target deploy-nya dipastikan.
- Gunakan Figma asli untuk arah visual frame yang ada. Pertahankan kemampuan dari aplikasi aktif, termasuk tombol ikon, akselerator, mode edit, detail, sheet, dialog, dan kondisi khusus. Varian visual tidak dihitung sebagai fitur baru.
- Layout PDF dan workbook Excel yang disetujui diperlakukan sebagai kontrak ekspor. Perubahan gaya layar tidak mengubah rumus, format laporan, aturan status, peran, atau data.
- Pengujian dan migrasi berjalan dengan data dummy atau fixture yang sudah diizinkan di staging terpisah. Rilis produksi dan migrasi histori memerlukan persetujuan tersendiri.

## 3. Pengguna dan izin

| Peran | Pekerjaan utama | Penerimaan |
|---|---|---|
| Owner | Pengawasan, approval tanpa DP, kas, tutup periode, impor pembukaan, kontrol eksternal | Tindakan sensitif memiliki jejak pelaku, waktu dan dokumen. Akses mengikuti izin server. |
| Admin biasa | Buat invoice/PO, restock, surat jalan, pembayaran, rekonsiliasi, approval tanpa DP | Bisa menyetujui tanpa DP sesuai keputusan Owner. Tidak mewarisi aksi Owner-only seperti impor pembukaan. |
| Operator | Tugas, produksi, jadwal dan QC sesuai izin | Hanya melihat data yang diperlukan. Harga, buku kas, bukti transfer dan laporan keuangan terlindungi pada UI serta backend. |

## 4. Peta Figma ke APK

| Frame Figma | Tujuan APK | Keputusan |
|---|---|---|
| Dashboard lama di deretan atas | Beranda lama | Di luar permintaan nomor 1–4. |
| 1 · Buku Kas | `cashflow` | Pakai layar Cashflow. Saldo, rekening, riwayat, catat kas dan ekspor tersedia. |
| 2 · Tagihan & Piutang | `hutang_piutang`, `umur_piutang` | Pakai modul Hutang Piutang dan umur piutang. Satu sumber angka outstanding. |
| 3 · Rekonsiliasi Bank | `rekonsiliasi` | Pakai layar dan pencocokan yang sudah ada. Jaga alur antar rekening. |
| 4 · Analitik | `grafik:arusKas`, Laporan, serta ekspor Buku Kas | Grafik & rekap di Cashflow membuka grafik arus kas existing. Konsep Figma menyatukan beberapa ringkasan dalam satu tab. APK saat ini memisahkan ringkasan itu. Tidak perlu menambah perhitungan atau layar kembar. |
| 12 frame inti di deretan bawah | Beranda shell ditambah 11 rute dan aksi | Acuan prioritas visual, dengan status dibedakan per frame dan kontrol. |

Empat frame atas tidak menambah empat rute unik. Nomor 1–3 sudah terwakili di 12 frame inti. Nomor 4 menggunakan rute grafik yang telah terdaftar dengan parameter arus kas. Jumlah cakupan desain tidak menjadi ukuran implementasi visual. Lacak kondisi awal, subset yang sudah diterapkan, dan bukti render.

## 5. Persyaratan fungsional dan penerimaan

| Modul | Lingkup minimum | Kriteria penerimaan |
|---|---|---|
| Masuk, shell dan onboarding | Login, keluar, akses Owner/Admin/Operator, navigasi sesuai peran, status sinkron, notifikasi, error | Akses dibatasi juga oleh API. Back tidak kehilangan data yang sedang diedit tanpa pemberitahuan. Offline dan gagal sinkron dapat dibedakan. |
| Beranda dan tindakan | Rentang waktu, angka utama, tugas yang perlu tindakan, akses cepat, stok kritis, jadwal, daftar transaksi terkait | Periode angka jelas. Setiap tindakan membuka tujuan yang tepat. Informasi finansial muncul hanya bagi peran yang berhak. |
| Customer, prospek dan supplier | Daftar, filter, tambah/edit/detail, harga kontrak, HPP, penyesuaian harga, riwayat pesanan, tindak lanjut | Nama yang mirip bisa dibandingkan. Harga kontrak dipakai pada invoice sesuai aturan yang sama. Pelunasan menutup tindak lanjut yang terkait. |
| Invoice dan penawaran | Buat, simpan draf, penawaran, pesanan ulang, detail, filter/pencarian, pembayaran, diskon, retur, pembatalan, PDF dan WA | Pencarian nomor dan nama bekerja lintas kapital. Owner dan Admin boleh menyetujui tanpa DP, dengan jejak pelaku. Maksimum tiga pembayaran total. Perhitungan dan nilai sisa konsisten hingga jurnal. |
| Produksi | Daftar/tugas operator, detail, jadwal per mesin, papan, prioritas, kunci slot, pecah tugas, catat selesai/QC/reject, stok sisa sablon | Stok barang sablon keluar saat produksi selesai, tepat satu kali. Status pembayaran terpisah dari status produksi. Perubahan jadwal mempertahankan tugas dan alasan keterlambatan. |
| Barang dan stok | Master, katalog, kemasan, stok awal, mutasi, FIFO, kartu stok, opname, ambang restock, stok lambat dan kelengkapan barang | Hitungan fisik, reservasi dan tersedia dapat dibedakan. Nilai persediaan direkonsiliasi dengan jurnal. Barang lama tanpa dimensi tetap dapat dibaca dan diberi penanda perlu dilengkapi. |
| Restock dan PO | Perbandingan supplier, buat/detail PO, barang masuk, penerimaan sebagian, bukti terima, hutang/faktur pemasok, retur, riwayat | Terima sebagian mengubah stok sesuai jumlah yang diterima. Pengulangan tidak menambah stok dan hutang dua kali. Selisih faktur tercatat pada dokumen yang benar. |
| Surat Jalan dan ongkir | Buat/detail, sebagian, label koli, hitung volume, kombinasi dus/pack, tarif, terima, COD | Volume dan berat tertagih mengikuti dimensi serta pembagi ekspedisi. Konfirmasi COD mensyaratkan invoice sah, tahap kirim yang tepat dan slot pembayaran. Pengiriman tidak mengulang stok keluar produksi. |
| Cashflow dan bukti | Buku kas, filter, saldo awal per rekening, masuk/keluar, transfer internal, lampiran foto/PDF tunggal dan massal | ID rekening tetap saat alias berubah. Simpan kas, bukti dan jurnal konsisten. Jika batch ditolak, tidak ada kas tercatat sebagian. Bukti hanya dapat diambil oleh peran yang berhak. |
| Rekonsiliasi bank | Impor CSV/XLSX, filter rekening, pasangan kas, pembayaran invoice/tagihan, cocok manual, cek saldo | Impor ulang tidak menggandakan mutasi, dan referensi yang sama pada bank lain tetap dipisah. Calon ambigu ditinjau Admin. Struk dan mutasi transfer yang sama ditautkan ke satu transaksi. |
| Hutang, piutang dan modal | Invoice terbuka, tagihan lain, pembayaran pemasok, umur piutang, refund, modal/dividen, beban rutin, PPN, gaji | Outstanding mengikuti tanggal akhir periode. Setelah refund, batas tiga kali berlaku sampai Owner menyetujui pengecualian. Transfer antar rekening dan pembukaan rekening tidak masuk laba. |
| Laporan dan analitik | Arus kas, kategori, laba/rugi, neraca, jurnal, nilai stok, laporan produksi, biaya kirim, analisis customer, PPN dan ekspor | Sumber angka, periode, satuan, dan pilihan filter jelas. Ringkasan dan detail cocok dengan buku kas serta jurnal. Grafik tidak mengarang data saat kosong. |
| Impor pembukaan | Pilih dua template Indopack, pratinjau, status kirim, review nama customer, simpan dan batal batch | Hanya Owner. Pembukaan 5 November 2026, hanya posisi dan transaksi terbuka. Belum diproduksi menahan stok, susulan lain tidak memotong stok ulang. Pembayaran dari kolom Sudah Bayar dihitung sekali. |
| Pengaturan, staf, backup dan legal | Profil, rekening, tema, notifikasi, staf, template WA, aturan produksi, periode, log, syarat, privasi, backup/restore | Peran dan aturan tetap berlaku sesudah sinkronisasi. Restore diuji di target terpisah beserta database dan file bukti. |

## 6. Aturan bisnis yang harus dijaga

- BCA Andriansyah merupakan rekening utama. Rekonsiliasi dan transfer internal dapat memakai banyak rekening independen.
- Owner dan Admin biasa boleh menyetujui tanpa DP. Satu pelunasan penuh valid. Maksimal tiga pembayaran per invoice, termasuk DP bila ada, manual, mutasi dan COD.
- Stok barang sablon diakui keluar pada penyelesaian produksi. Surat jalan mengatur distribusi tanpa pengurangan stok untuk kedua kali.
- Diskon menambah modal menurut aturan Indopack yang berlaku. Piutang dan hutang pada laporan adalah posisi per akhir periode. Uji rekonsiliasi silang pada sampel sebelum hasil ekspor diterima.
- Impor pembukaan memakai stock harian, saldo CASHFLOW per 4 November, dan faktur masih terbuka. Saving ke Mandiri Yudha dan dana GMEI ke BNI GMEI jika terisi. Sheet hitungan bukan sumber transaksi baru.
- Perubahan kebijakan sesudah refund tiga slot, otorisasi produksi, atau perilaku posting historis perlu dicatat sebagai keputusan eksplisit sebelum implementasi.

## 7. Desain, kontrol dan state

Gunakan desain GudangKu FigCraft asli. Merah anggur untuk aksi utama, kartu putih di atas abu muda dingin, garis tipis dan status berlabel. Latar krem dikeluarkan sesuai keputusan Owner. Gunakan ruang dan pengelompokan untuk memisahkan kerja harian, ringkasan dan arsip. Ketika ada data padat, kelompokkan menurut tujuan layar dan pertahankan konten serta tindakan yang tersedia.

- Uji 360 dan 390 dp, teks diperbesar, keyboard terbuka dan nominal/nama yang panjang. Target sentuh 48 dp untuk aksi yang sering dipakai. Tombol ikon punya tooltip dan label aksesibilitas.
- Untuk tiap rute catat peran, layar dasar, state kosong/loading/galat/offline/akses ditolak, tombol, filter dan tautan tujuan. Untuk popup catat pemicu, isi, aksi utama/batal, perubahan yang disimpan dan perilaku tutup.
- Contoh popup prioritas: filter invoice, tambah barang dan sablon, catat bayar, retur/batal, alasan telat/QC, kemasan/volume, terima PO, catat kas, transfer, impor mutasi, upload bukti, tanggal, persetujuan, tutup buku, restore.
- Satu desain dianggap sesuai jika setiap kontrol punya padanan aktual dan arah navigasi benar. Screenshot saja belum membuktikan alur atau izin.

## 8. Kontrak PDF dan Excel

PDF menampilkan invoice penjualan, surat jalan, PO, faktur hutang/piutang, penawaran harga, surat marketing dan label dus dengan data serta layout yang telah disetujui. PO memakai kepala barang kuning, informasi supplier tanpa kotak dan tanda tangan dekat ringkasan. Penawaran mengikuti template invoice Indopack. Faktur Pengakuan Hutang menampilkan rekening tanpa kotak. Slip gaji dibagikan sebagai teks.

Excel mencakup 11 pilihan menu Ekspor dan 8 keluaran tambahan. Uji workbook bisa dibuka, nama dan susunan sheet, format rupiah/tanggal, formula, angka cache serta total. Tiga acuan prioritas adalah Pembukuan Indopack, Stock Cup dan Rekap PPN bulanan. Rekap PPN dipakai untuk pemeriksaan internal. Gunakan data uji untuk berkas pratinjau. Setiap perubahan visual menjaga angka sebelumnya.

## 9. Verifikasi, staging dan gerbang rilis

1. Spesifikasi teknis menyatakan siapa sumber kebenaran untuk invoice, kas, mutasi, pembayaran, stok, jurnal dan bukti. Staging APK/Web memakai database dan endpoint yang sama, dengan role dummy.
2. Uji jalur tanpa DP dari invoice hingga jurnal, satu PO dengan penerimaan sebagian, dan batch bukti kas APK yang dapat dibuka dari Web. Cocokkan saldo dan jumlah record sebelum/sesudah. Ulangi respons hilang dan dua klien berebut slot terakhir.
3. Uji ketahanan 360 dp dan format dokumen. Jalankan `flutter analyze`, suite Flutter, tes backend, build APK/Web dan verifikasi perangkat/emulator serta Chrome. Catat perintah, exit code, versi/commit, hasil, dan skip.
4. Latih `pg_dump` dan pemulihan ke target terpisah bersama folder bukti. Cek checksum, saldo, stok, hutang, piutang dan jurnal. Uji kontrol akses normal sesuai peran.
5. Bukti kas privat sudah punya jalur file di kode. Kontrak transaksi VPS lama masih perlu menyimpan ID bukti dan terbukti lintas perangkat sebelum rilis. Jalur COD dan keputusan refund tiga slot masih perlu validasi. Pisahkan hasil unit test dari penerimaan staging.
6. Rilis setelah temuan pemblokir ditutup, hasil pemulihan diterima, dan Owner menyetujui rilis. Jangan menyatakan berhasil untuk skenario yang belum diuji.

## Lampiran · Inventaris rute APK

Daftar ini berasal dari registry Flutter dan mencakup halaman biasa, halaman berparameter serta aksi yang membuka sheet. Popup yang dibuat secara inline, dialog sistem dan variasi peran diinventaris terpisah dari jumlah rute.

| Tipe | Kunci rute | Handler di checkout |
|---|---|---|
| Layar | `invoices` | `() => const InvoicesScreen()` |
| Layar | `catat_bayar` | `() => const PilihInvoiceBayar()` |
| Layar | `invoice_baru` | `() => const BuatInvoiceScreen()` |
| Layar | `penawaran` | `() => const BuatInvoiceScreen()` |
| Layar | `production` | `() => const ProduksiScreen()` |
| Layar | `tugas_saya` | `() => const TugasSayaScreen()` |
| Layar | `sisa_sablon` | `() => const SisaSablonScreen()` |
| Layar | `stock` | `() => const StokScreen()` |
| Layar | `papan_produksi` | `() => const PapanProduksiScreen()` |
| Layar | `gantt_produksi` | `() => const GanttProduksiScreen()` |
| Layar | `kelengkapan_barang` | `() => const KelengkapanBarangScreen()` |
| Layar | `tindak_lanjut` | `() => const TindakLanjutScreen()` |
| Layar | `etalase` | `() => const EtalaseScreen()` |
| Layar | `opname` | `() => const StokOpnameScreen()` |
| Layar | `master_list` | `() => const MasterListScreen()` |
| Layar | `produk_baru` | `() => const ProdukFormScreen()` |
| Layar | `stock/restock` | `() => const RestockScreen()` |
| Layar | `po_baru` | `() => const POBaruScreen()` |
| Layar | `terima_barang` | `() => const TerimaBarangScreen()` |
| Layar | `barang_masuk` | `() => const BarangMasukScreen()` |
| Layar | `riwayat_restock` | `() => const RiwayatRestockScreen()` |
| Layar | `cocok_pembelian` | `() => const RestockScreen()` |
| Layar | `cashflow` | `() => const CashflowScreen()` |
| Layar | `hutang_piutang` | `() => const HutangPiutangScreen()` |
| Layar | `umur_piutang` | `() => const HutangPiutangScreen(piutang: true)` |
| Layar | `modal` | `() => const ModalDividenScreen()` |
| Layar | `rekonsiliasi` | `() => const RekonsiliasiScreen()` |
| Layar | `kategori_beban` | `() => const KategoriBebanScreen()` |
| Layar | `ppn` | `() => const PpnScreen()` |
| Layar | `beban_rutin` | `() => const BebanRutinScreen()` |
| Layar | `nilai_stok` | `() => const NilaiStokScreen()` |
| Layar | `gaji` | `() => const GajiScreen()` |
| Layar | `tagihan_lain` | `() => const TagihanLainScreen()` |
| Layar | `laporan` | `() => const LaporanScreen()` |
| Layar | `ekspor` | `() => const EksporScreen()` |
| Layar | `laba_rugi` | `() => const LabaRugiScreen()` |
| Layar | `neraca` | `() => const NeracaScreen()` |
| Layar | `jurnal` | `() => const JurnalScreen()` |
| Layar | `laba_pesanan` | `() => const LabaPesananScreen()` |
| Layar | `laporan_ongkir` | `() => const LaporanOngkirScreen()` |
| Layar | `analisis_customer` | `() => const LabaPesananScreen(customer: true)` |
| Layar | `laporan_produksi` | `() => const LaporanProduksiScreen()` |
| Layar | `stok_lambat` | `() => const StokLambatScreen()` |
| Layar | `kunci_periode` | `() => const KunciPeriodeScreen()` |
| Layar | `surat_jalan` | `() => const SuratJalanListScreen()` |
| Layar | `notifikasi` | `() => const NotifikasiScreen()` |
| Layar | `approvals` | `() => const PersetujuanScreen()` |
| Layar | `pengaturan` | `() => const PengaturanScreen()` |
| Layar | `impor_indopack` | `() => const ImporIndopackScreen()` |
| Layar | `profil_usaha` | `() => const ProfilUsahaScreen()` |
| Layar | `rekening` | `() => const RekeningScreen()` |
| Layar | `template_chat` | `() => const TemplateChatScreen()` |
| Layar | `aturan_produksi` | `() => const AturanProduksiScreen()` |
| Layar | `staf` | `() => const StafScreen()` |
| Layar | `log` | `() => const LogScreen()` |
| Layar | `backup` | `() => const BackupScreen()` |
| Layar | `notif_tema` | `() => const NotifTemaScreen()` |
| Layar | `onboarding` | `() => const OnboardingScreen()` |
| Layar | `error_screen` | `() => const ErrorScreen()` |
| Layar | `hpp_customer` | `() => const HppCustomerScreen()` |
| Layar | `penyesuaian_harga` | `() => const PenyesuaianHargaScreen()` |
| Layar | `customers` | `() => const CustomersScreen()` |
| Layar | `customer_baru` | `() => const CustomerFormScreen()` |
| Layar | `prospek` | `() => const ProspekScreen()` |
| Layar | `suppliers` | `() => const SuppliersScreen()` |
| Layar | `supplier_baru` | `() => const SupplierFormScreen()` |
| Aksi/sheet | `tugas_manual` | `tugasManualSheet` |
| Aksi/sheet | `catat_kas` | `catatKasSheet` |
| Aksi/sheet | `transfer` | `transferSheet` |
| Aksi/sheet | `atur_jam` | `(c) => aturJamSheet(c, LocalDate.now())` |
| Berparameter | `order` | `(id) => OrderDetailScreen(id)` |
| Berparameter | `pesan_lagi` | `(id) => BuatInvoiceScreen(dariInvoice: id)` |
| Berparameter | `invoice_untuk` | `(id) => BuatInvoiceScreen(customerId: id)` |
| Berparameter | `tugas` | `(id) => TugasDetailScreen(id)` |
| Berparameter | `produk` | `(id) => ProdukDetailScreen(id)` |
| Berparameter | `po` | `(id) => PODetailScreen(id)` |
| Berparameter | `po_untuk` | `(id) => POBaruScreen(supplierId: id)` |
| Berparameter | `customer` | `(id) => CustomerDetailScreen(id)` |
| Berparameter | `hpp_untuk` | `(id) => HppCustomerScreen(customerId: id)` |
| Berparameter | `customer_edit` | `(id) => CustomerFormScreen(id: id)` |
| Berparameter | `grafik` | `(id) => GrafikScreen(JenisGrafik.values.firstWhere((x) => x.name == id, orElse: () => JenisGrafik.penjualan))` |
| Berparameter | `legal` | `(jenis) => LegalScreen(jenis)` |
| Berparameter | `supplier` | `(id) => SupplierDetailScreen(id)` |
| Berparameter | `supplier_edit` | `(id) => SupplierFormScreen(id: id)` |
| Berparameter | `jurnal` | `(ref) => JurnalScreen(referensi: ref)` |

## Lampiran · Titik masuk dialog dan bottom sheet

Referensi di bawah menunjuk ke lokasi pemanggilan dialog di checkout ini. Satu pemanggilan dapat melayani beberapa kondisi. Dialog yang dibuat melalui pembungkus lain, pemilih bawaan perangkat, dan state menurut peran perlu diperiksa saat menguji alur.

| Berkas UI | Baris pemanggilan |
|---|---|
| lib/ui/bukti.dart | [137](../lib/ui/bukti.dart#L137), [172](../lib/ui/bukti.dart#L172), [190](../lib/ui/bukti.dart#L190), [233](../lib/ui/bukti.dart#L233) |
| lib/ui/kit.dart | [1312](../lib/ui/kit.dart#L1312), [1453](../lib/ui/kit.dart#L1453), [1748](../lib/ui/kit.dart#L1748), [1749](../lib/ui/kit.dart#L1749), [1790](../lib/ui/kit.dart#L1790) |
| lib/ui/screens/aturan_mutasi.dart | [12](../lib/ui/screens/aturan_mutasi.dart#L12), [64](../lib/ui/screens/aturan_mutasi.dart#L64) |
| lib/ui/screens/backup.dart | [126](../lib/ui/screens/backup.dart#L126), [375](../lib/ui/screens/backup.dart#L375) |
| lib/ui/screens/buat_invoice.dart | [827](../lib/ui/screens/buat_invoice.dart#L827), [870](../lib/ui/screens/buat_invoice.dart#L870), [899](../lib/ui/screens/buat_invoice.dart#L899), [913](../lib/ui/screens/buat_invoice.dart#L913), [940](../lib/ui/screens/buat_invoice.dart#L940), [966](../lib/ui/screens/buat_invoice.dart#L966), [1029](../lib/ui/screens/buat_invoice.dart#L1029), [1050](../lib/ui/screens/buat_invoice.dart#L1050), [1103](../lib/ui/screens/buat_invoice.dart#L1103) |
| lib/ui/screens/ekspor.dart | [26](../lib/ui/screens/ekspor.dart#L26) |
| lib/ui/screens/etalase.dart | [671](../lib/ui/screens/etalase.dart#L671), [717](../lib/ui/screens/etalase.dart#L717), [777](../lib/ui/screens/etalase.dart#L777), [1308](../lib/ui/screens/etalase.dart#L1308), [1720](../lib/ui/screens/etalase.dart#L1720) |
| lib/ui/screens/gaji.dart | [80](../lib/ui/screens/gaji.dart#L80), [112](../lib/ui/screens/gaji.dart#L112), [149](../lib/ui/screens/gaji.dart#L149) |
| lib/ui/screens/galat_sinkron.dart | [9](../lib/ui/screens/galat_sinkron.dart#L9) |
| lib/ui/screens/hpp.dart | [25](../lib/ui/screens/hpp.dart#L25) |
| lib/ui/screens/impor_indopack.dart | [82](../lib/ui/screens/impor_indopack.dart#L82), [407](../lib/ui/screens/impor_indopack.dart#L407) |
| lib/ui/screens/impor_struk_sheet.dart | [53](../lib/ui/screens/impor_struk_sheet.dart#L53) |
| lib/ui/screens/invoices.dart | [152](../lib/ui/screens/invoices.dart#L152) |
| lib/ui/screens/kemas_sheet.dart | [18](../lib/ui/screens/kemas_sheet.dart#L18), [100](../lib/ui/screens/kemas_sheet.dart#L100), [154](../lib/ui/screens/kemas_sheet.dart#L154), [202](../lib/ui/screens/kemas_sheet.dart#L202), [242](../lib/ui/screens/kemas_sheet.dart#L242) |
| lib/ui/screens/kemasan_sheet.dart | [17](../lib/ui/screens/kemasan_sheet.dart#L17), [84](../lib/ui/screens/kemasan_sheet.dart#L84), [214](../lib/ui/screens/kemasan_sheet.dart#L214) |
| lib/ui/screens/kontak.dart | [297](../lib/ui/screens/kontak.dart#L297), [546](../lib/ui/screens/kontak.dart#L546), [1098](../lib/ui/screens/kontak.dart#L1098), [1189](../lib/ui/screens/kontak.dart#L1189), [1256](../lib/ui/screens/kontak.dart#L1256) |
| lib/ui/screens/laporan.dart | [341](../lib/ui/screens/laporan.dart#L341) |
| lib/ui/screens/ongkir_sheet.dart | [82](../lib/ui/screens/ongkir_sheet.dart#L82), [133](../lib/ui/screens/ongkir_sheet.dart#L133), [215](../lib/ui/screens/ongkir_sheet.dart#L215) |
| lib/ui/screens/opname_acc.dart | [21](../lib/ui/screens/opname_acc.dart#L21) |
| lib/ui/screens/order_detail.dart | [673](../lib/ui/screens/order_detail.dart#L673), [777](../lib/ui/screens/order_detail.dart#L777), [868](../lib/ui/screens/order_detail.dart#L868) |
| lib/ui/screens/order_sheets.dart | [50](../lib/ui/screens/order_sheets.dart#L50), [256](../lib/ui/screens/order_sheets.dart#L256), [333](../lib/ui/screens/order_sheets.dart#L333), [366](../lib/ui/screens/order_sheets.dart#L366), [446](../lib/ui/screens/order_sheets.dart#L446), [607](../lib/ui/screens/order_sheets.dart#L607), [681](../lib/ui/screens/order_sheets.dart#L681) |
| lib/ui/screens/produksi.dart | [862](../lib/ui/screens/produksi.dart#L862), [890](../lib/ui/screens/produksi.dart#L890), [925](../lib/ui/screens/produksi.dart#L925), [1001](../lib/ui/screens/produksi.dart#L1001), [1037](../lib/ui/screens/produksi.dart#L1037), [1091](../lib/ui/screens/produksi.dart#L1091), [1142](../lib/ui/screens/produksi.dart#L1142), [1224](../lib/ui/screens/produksi.dart#L1224), [1393](../lib/ui/screens/produksi.dart#L1393), [1450](../lib/ui/screens/produksi.dart#L1450), [1476](../lib/ui/screens/produksi.dart#L1476) |
| lib/ui/screens/restock.dart | [403](../lib/ui/screens/restock.dart#L403), [444](../lib/ui/screens/restock.dart#L444), [471](../lib/ui/screens/restock.dart#L471), [1002](../lib/ui/screens/restock.dart#L1002), [1168](../lib/ui/screens/restock.dart#L1168) |
| lib/ui/screens/sistem.dart | [135](../lib/ui/screens/sistem.dart#L135), [268](../lib/ui/screens/sistem.dart#L268), [527](../lib/ui/screens/sistem.dart#L527), [640](../lib/ui/screens/sistem.dart#L640), [809](../lib/ui/screens/sistem.dart#L809), [827](../lib/ui/screens/sistem.dart#L827), [916](../lib/ui/screens/sistem.dart#L916) |
| lib/ui/screens/stok.dart | [181](../lib/ui/screens/stok.dart#L181), [239](../lib/ui/screens/stok.dart#L239), [305](../lib/ui/screens/stok.dart#L305), [342](../lib/ui/screens/stok.dart#L342), [649](../lib/ui/screens/stok.dart#L649), [1278](../lib/ui/screens/stok.dart#L1278), [1732](../lib/ui/screens/stok.dart#L1732) |
| lib/ui/screens/surat_jalan.dart | [208](../lib/ui/screens/surat_jalan.dart#L208), [311](../lib/ui/screens/surat_jalan.dart#L311), [357](../lib/ui/screens/surat_jalan.dart#L357) |
| lib/ui/screens/tindak_lanjut.dart | [102](../lib/ui/screens/tindak_lanjut.dart#L102), [138](../lib/ui/screens/tindak_lanjut.dart#L138) |
| lib/ui/screens/uang.dart | [264](../lib/ui/screens/uang.dart#L264), [364](../lib/ui/screens/uang.dart#L364), [439](../lib/ui/screens/uang.dart#L439), [484](../lib/ui/screens/uang.dart#L484), [559](../lib/ui/screens/uang.dart#L559), [599](../lib/ui/screens/uang.dart#L599), [856](../lib/ui/screens/uang.dart#L856), [895](../lib/ui/screens/uang.dart#L895), [984](../lib/ui/screens/uang.dart#L984), [1083](../lib/ui/screens/uang.dart#L1083), [1129](../lib/ui/screens/uang.dart#L1129), [1214](../lib/ui/screens/uang.dart#L1214), [1531](../lib/ui/screens/uang.dart#L1531), [1626](../lib/ui/screens/uang.dart#L1626), [1864](../lib/ui/screens/uang.dart#L1864) |
| lib/ui/screens/wilayah_sheet.dart | [17](../lib/ui/screens/wilayah_sheet.dart#L17) |
| lib/ui/shell.dart | [144](../lib/ui/shell.dart#L144) |
