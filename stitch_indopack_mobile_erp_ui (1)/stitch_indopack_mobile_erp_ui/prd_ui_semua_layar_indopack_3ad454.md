# PRD UI LENGKAP & RINCI: SEMUA LAYAR, FILTER, INPUTAN, NOTE, STATUS & POP-UP
# SISTEM ERP PT INDOPACK LESTARI (MOBILE APK & WEB ADMIN)

Versi Acuan Sistem: 4.55.0+74  
Tanggal Pembaruan: 29 November 2026  
Referensi Desain Mobile: Google Stitch `projects/6221550835953880945` (92 Layar)  
Referensi Desain Web Admin: Google Stitch `projects/11915469979408709065` (Desktop Suite)  
Sumber Kebenaran Kode: `lib/ui/routes.dart`, `lib/ui/shell.dart`, `lib/ui/kit.dart`, `lib/ui/screens/*.dart`

Dokumen ini adalah blueprint mutlak bagi AI Agent maupun Engineer UI. Setiap layar dan pop-up dijabarkan secara eksplisit meliputi **Filter & Tab Status**, **Kolom Inputan & Tipe Data**, **Note / GkBanner / EmptyState**, **Kondisi Selesai / Lunas / Terkunci**, serta **Seluruh Pop-up / Sheet / Dialog**.

---

## BAGIAN 1: STANDAR GLOBAL UI KIT, SHELL & ATURAN UMUM

### 1.1. Token Warna, Tipografi & Komponen Dasar (`lib/ui/kit.dart`)
- Palet Warna:
  - Utama Crimson: `GK.red` (`#9B0B24`), gradasi gelap `GK.redDeep` (`#6B0718`) pada `Tone.red.gradient`.
  - Kanvas & Permukaan: `GK.ground` (`#F8F9FB`), kartu putih `GK.surface` (`#FFFFFF`) dengan bayangan halus `GK.soft`. Dilarang memakai kartu biru elektrik atau gelap pekat.
  - Semantik Pill & Banner: `Soft.ok` (hijau, `#0D8A4E`), `Soft.amber` (kuning/amber, `#B45309`), `Soft.sky` (biru info, `#1D4ED8`), `Soft.red` (merah bahaya, `#B91C1C`), `Soft.gray` (netral), `Soft.white` (putih di atas header merah).
- Tipografi: Plus Jakarta Sans (judul, `Money`, `DocNumber`), Inter (label field, deskripsi, `Note`), JetBrains Mono (kode resi, barcode, jurnal).
- Header (`GkAppBar` / `GkPage`): `showLogo` default `false`. Logo hanya tampil di `DashboardScreen` (`showLogo: true`) dan `LoginScreen`.
- Area Sentuh & Responsivitas: Minimal 48dp untuk setiap tombol ikon (`GkIconButton` wajib punya `label`). Di bawah 900px memakai `NotchedBottomBar`, di atas 900px memakai `NavigationRail`.

### 1.2. Kerangka Shell (`lib/ui/shell.dart`)
- `Gate`: Memeriksa `gk.ready` (tampilkan `CircularProgressIndicator(color: GK.red)` jika belum siap) -> jika `!gk.loggedIn` tampilkan `LoginScreen` -> jika login tampilkan `HomeShell`.
- `HomeShell` Owner/Admin (4 Tab + Tombol `+`):
  - Tab 0: `Dashboard` (`DashboardScreen`)
  - Tab 1: `Invoices` (`InvoicesScreen`)
  - Tengah: Tombol `+` (`showQuickAdd`)
  - Tab 2: `Produksi` (`ProduksiScreen`)
  - Tab 3: `Lainnya` (`LainnyaScreen`, menampilkan badge angka `approval` khusus Owner)
- `HomeShell` Operator (3 Tab tanpa `+`):
  - Tab 0: `Tugas saya` (`TugasSayaScreen`)
  - Tab 1: `Jadwal` (`ProduksiScreen`)
  - Tab 2: `Akun` (`AkunScreen`)
- Pop-up Global `showQuickAdd(context)` (Judul: `Buat baru`):
  - 4 `QuickTile` Grid 2x2: `Invoice` (`invoice_baru`), `Catat bayar` (`catat_bayar`), `Terima barang` (`terima_barang`), `PO supplier` (`po_baru`).
  - 4 `GkTile` List: `Catat kas` (`catat_kas`), `Tugas produksi manual` (`tugas_manual`), `Penawaran via WA` (`penawaran`), `Customer baru` (`customer_baru`).

---

## BAGIAN 2: SPESIFIKASI RINCI SETIAP LAYAR & POP-UP APK

### MODUL A: AUTENTIKASI, ONBOARDING & GALAT

#### 1. `LoginScreen` (`login.dart`)
- Peran: Publik sebelum login.
- Visual & Header: Kontainer gradasi merah `Tone.red.gradient` tinggi 360px berlogo IndoPack dalam lingkaran putih.
- Kolom Inputan:
  - `Email` (`TextField`, keyboard email).
  - `Kata sandi` (`TextField`, obscureText dengan toggle ikon mata).
  - Widget `Cloudflare Turnstile` (khusus Web: wajib tervalidasi sebelum submit).
- Banner / Error: `GkBanner(icon: Icons.error_rounded, soft: Soft.red, text: _error!)` jika input kosong, Turnstile belum dicentang, atau kredensial ditolak.
- Tombol Aksi: `Masuk` (lebar penuh, `busy: _busy`), `Lupa kata sandi` (`BtnKind.text`, kirim email reset password Firebase Auth jika email valid).

#### 2. `OnboardingScreen` (`onboarding.dart`, Rute: `onboarding`)
- Peran: Pengguna baru.
- Konten: 3 kartu pengenalan utama ("Satu tombol + untuk kerja harian", "Jadwal produksi dalam jam", "Owner menyetujui yang berisiko") + tombol lanjut/selesai.

#### 3. `ErrorScreen` (`error_screen.dart`, Rute: `error_screen`) & Pop-up `bukaGalatSinkron` (`galat_sinkron.dart`)
- `ErrorScreen`: `Pill('Offline', soft: Soft.red)`, `EmptyState` ("Laporan belum bisa dimuat"), `GkButton('Coba lagi')`, `GkField` pencarian/diagnostik, dan `GkBanner` info konektivitas.
- Pop-up `bukaGalatSinkron(context)` (Judul: `Gagal sinkron`):
  - Daftar antrean lokal yang gagal tersinkronisasi ke Firestore.
  - Tombol: `Kirim ulang` (ikon sync, lebar penuh), `Lepas antrean` (memicu `confirmDialog` "Lepas antrean?"), `Tandai sudah dilihat`.

---

### MODUL B: BERANDA & HUB KONTROL

#### 4. `DashboardScreen` (`dashboard.dart`, Tab 0 Owner/Admin)
- Header: `showLogo: true`, `title: 'Halo, ${gk.namaPanggil}'`, `StatusSinkron`, ikon notifikasi, `FilterChips<Rentang>` (Hari ini, Minggu ini, Bulan ini, Semua).
- Banner & Note:
  - `GkBanner` offline bila tidak ada internet.
  - `GkBanner` info bila ada produksi telat / butuh alasan.
  - `Note('Kalau semua stok dijual di harga jual: ... Hanya info, tidak ikut dijumlah.')`
  - `Note('Data terakhir tetap bisa dibuka saat memuat', icon: Icons.cloud_sync_rounded)`
- Isi Layar & Status:
  - Hero Card `GkCard` `Tone.red`: Ekuitas & Posisi Usaha / Omzet periode, persentase tren (`Pill` putih naik/turun), uang masuk, laba kotor (khusus Owner).
  - `_ApprovalCard` (khusus Owner jika ada pending): `Tone.red`, jumlah permintaan tanpa DP / kas.
  - `Two(StatCard)`: Kiri `Piutang customer` (footer `Pill` amber jumlah belum lunas, tap -> `grafik:piutang`), Kanan `Stok menipis/habis` (footer `Pill` merah jumlah habis, tap -> `stock`).
  - Seksi `Perlu tindakan`: Daftar kartu tindakan dengan ikon sesuai rute.
  - Seksi `Produksi minggu ini` (Owner) / `Produksi hari ini` (Admin): Kapasitas jam terpakai, tombol `Atur jam` (`atur_jam`), link `Jadwal` -> Tab Produksi.
  - Seksi Khusus Owner: Grafik `ArusChart` 4 minggu (`Cashflow`), `Laba per pesanan` (`OwnerTag`, `MarginBadge`, tap -> `order:id`), `Aktivitas terbaru` (5 log, link `Semua` -> `log`), Kartu `Pembukuan` (tutup buku -> `kunci_periode`).
  - Seksi Umum: `Top customer`, `Item terlaris`, `Pesanan terbaru` (tiap baris menampilkan `Pill(tahapInvoice(inv).label)`), `Kesehatan stok` (`Pill` SKU, link `Buat PO` -> `po_baru`).
- EmptyState: `EmptyState(title: 'Belum ada pesanan', action: GkButton('Buat invoice'))`.

#### 5. `LainnyaScreen` (`lainnya.dart`, Tab 3) & `AkunScreen` (Tab 2 Operator)
- Header: Judul `Lainnya`, subjudul `Semua menu IndoPack Lestari`, ikon `Pengaturan` (`pengaturan`).
- Isi `LainnyaScreen`:
  - `KartuAkun`: Monogram, email, `OwnerTag` / `Pill(gk.peranLabel)`, `StatusSinkron`, tombol `Keluar` (memicu `confirmDialog` "Keluar dari akun?").
  - 4 Grup `SectionHeader` + `MenuGrid`:
    - `Penjualan`: `Customer`, `Prospek` (badge follow-up), `Surat jalan` (badge siap kirim).
    - `Barang & pembelian`: `Stok` (badge kritis), `Etalase Web`, `Restock`, `Supplier`, `Stok opname`, `Master List`, `Sisa sablon`.
    - `Uang & laporan`: `Cashflow`, `Hutang Piutang` (badge lewat tempo), `Tindak lanjut` (badge tagih+tugas), `Laporan`.
    - `Sistem`: `Persetujuan` (khusus Owner + badge), `Log aktivitas`, `Pengaturan`.
- Isi `AkunScreen` (Operator): `KartuAkun` + `Note('Operator melihat tugas & jadwal produksi saja. Harga dan uang hanya untuk Admin & Owner.')`.

---

### MODUL C: PENJUALAN, PENAWARAN & INVOICE

#### 6. `InvoicesScreen` (`invoices.dart`, Tab 1 & Rute `invoices`)
- Header: Judul `Invoices`, subjudul `${_f.label} · ${dasar.length} pesanan`, `StatusSinkron`, ikon `Filter tanggal & ekspor` (`_bukaFilter`), ikon `Surat jalan`.
- Filter & Pencarian:
  - `GkSearch(hint: 'Cari nomor, customer, produk')` (mencocokkan nomor invoice, nama customer, dan nama barang).
  - `FilterChips<Tahap?>`: `Semua`, `Draft`, `Approval`, `Menunggu DP`, `Diproses`, `Siap kirim`, `Dikirim`, `Lunas`, `Batal` (tampil beserta jumlah count per tahap).
  - Pill indikator aktif di bawah chip: `Pill(_f.label)` dan `Pill('Belum lunas ...')`.
- Banner & EmptyState:
  - `GkBanner` offline: "Tidak ada internet. Tetap bisa buat invoice & catat bayar; dikirim otomatis saat online."
  - `EmptyState` + tombol `Buat invoice` (jika daftar pesanan masih kosong).
- Kartu Invoice: `DocNumber`, `Pill(t.label, soft: t.soft, icon: ikon)`, nama customer, ringkasan item, total & sisa bayar. Tap -> `order:id`.
- Pop-up `_bukaFilter` (`showGkSheet`, Judul: `Filter & ekspor`, tombol `Reset`):
  - Pilihan rentang periode tanggal.
  - `SwitchRow('Hanya yang belum lunas')`
  - `SwitchRow('Perlu persetujuan Owner')`
  - Tombol `Ekspor Excel` dan `Tampilkan`.

#### 7. `PilihInvoiceBayar` (`invoices.dart`, Rute `catat_bayar`)
- Header: Judul `Catat bayar`, subjudul `Pilih pesanan yang dibayar`.
- Pencarian: `GkSearch(hint: 'Cari nomor atau customer')`.
- EmptyState: `EmptyState(title: 'Tidak ada tagihan', message: 'Semua pesanan yang dikonfirmasi sudah lunas.')`.
- Aksi: Ketuk invoice -> langsung membuka `catatBayarSheet`.

#### 8. `BuatInvoiceScreen` (`buat_invoice.dart`, Rute `invoice_baru`, `penawaran`, `pesan_lagi:id`, `invoice_untuk:id`)
- Header: Judul dinamis, subjudul `Nomor terbit saat disimpan`.
- Sticky Bottom Bar: `Simpan draft` (`BtnKind.outline`) + `Simpan Invoice / Penawaran` (utama).
- Banner & Note Wajib:
  - `GkBanner` merah jika ada alasan butuh persetujuan Owner (mis. di bawah MOQ atau Tanpa DP).
  - `GkBanner` biru `Soft.sky`: "Diisi dari [sumber]: harga, sablon, termin. Bisa diubah." (jika repeat order).
  - `GkBanner` merah pada item: "Di bawah MOQ ... pcs · konfirmasi butuh persetujuan Owner".
  - `GkBanner` merah pada item: "Stok kurang ... pcs · invoice tidak bisa diterbitkan".
  - `Note('Polos: tidak disablon, tidak masuk antrean produksi. Langsung siap kirim dari stok setelah pesanan disetujui.')`
  - `Note('Customer ini boleh produksi tanpa DP (izin Owner).')`
- Kolom Inputan di Layar:
  - Pemilih Customer (`_PilihCustomer`), Alamat kirim (tombol `Hapus alamat ini` atau tambah alamat baru).
  - Tombol tambah item: `Body` (`_bukaBarang()`) dan `Tutup` (`_bukaBarang(tutup: true)`).
  - Pill spesifikasi per item: `Material`, `Warna`, `Ukuran`, `MOQ`.
  - Pemilihan Warna Sablon per item (tombol `Hapus`, `Warna baru`).
  - Pemilih Termin (`Termin.dp`, `Termin.lunas`, tanpa DP): `SwitchRow('Produksi tanpa DP')`, tombol `Isi nominal DP` / `Ubah DP`.
  - Pemilih `Deadline` (`showDatePicker`, rentang hari ini s/d +365 hari).
  - `SwitchRow` opsi PPN / kirim WA.
  - `GkField(label: 'Catatan khusus (opsional)', lines: 2)`.
- Pop-up di `BuatInvoiceScreen`:
  - Sheet Edit Item (`showGkSheet<bool>`): `Jumlah (pcs)` (number, autofocus), `Harga / pcs` (Rp), `Jumlah tutup (pcs)`, `Harga tutup / pcs` (Rp), tombol `Pakai`.
  - Sheet `Pilih tutup` (`showGkSheet<ProductEntity>`).
  - Sheet `Jumlah DP` (`showGkSheet<bool>`): `DP` (Rp, autofocus), tombol `Pakai`.
  - Sheet `Hapus warna dari daftar` (`showGkSheet<String>`).
  - Sheet `Warna sablon baru` (`showGkSheet<bool>`): `Nama warna (mis. Cokelat Kopi 7533C)`, `Note('Warna disimpan di daftar warna dan bisa dipakai pesanan lain.')`, tombol `Tambah`.
  - Sheet `Sablon & desain` (`showGkSheet<void>`): Tombol `Upload` / `Ganti` gambar desain, `Ukuran logo (cm), mis. 6x5`, `GkBanner` info screening, `Note('Logo baru ... menambah 2 jam screening di jadwal produksi.')`, tombol `Pakai`.
  - Sheet `Alamat kirim baru` (`showGkSheet<bool>`): `Alamat / cabang` (lines: 2), tombol `Simpan ke customer`.
  - Sheet `Pilih customer` (`_PilihCustomer`): `GkSearch(hint: 'Cari nama, usaha, WA')`, tombol `Customer baru`.
  - Sheet `Customer baru` (`_CustomerCepat`): `Nama usaha`, `Nama kontak`, `No. WA` (phone), `Alamat` (lines: 2), `Kota`, tombol `Simpan`.
  - Sheet Pilih Barang (`showGkSheet<List<ProductEntity>>`): `GkSearch(hint: 'Cari nama, kode, ukuran')`, `FilterChips<String?>` per material (`Semua`, dll.), `Note('Tersedia = stok fisik − sudah dipesan pesanan lain yang belum dikirim.')`.

#### 9. `OrderDetailScreen` (`order_detail.dart`, Rute `order:id`) & `order_sheets.dart`
- Header: Nomor invoice, subjudul tanggal dibuat, `Pill` tahap (`Soft.white`), `Pill` jatuh tempo (`Soft.amber`).
- Banner & Note Kontekstual:
  - `GkBanner` menunggu DP: "Produksi menunggu DP. Catat DP dengan bukti transfer untuk mulai." + tombol `Izinkan produksi tanpa DP` (Owner) atau `Minta ACC Owner: produksi tanpa DP` (Admin) via `confirmDialog`.
  - `GkBanner` `Soft.ok`: "Produksi tanpa DP (disetujui Owner). Tagihan ditagih setelah kirim."
  - `GkBanner` `Soft.red`: "Pesanan ini sudah dibatalkan."
  - `GkBanner` `Soft.amber` (kurang dimensi): "Ukuran/berat kardus belum diisi: ... Isi di data barang supaya berat & volume akurat."
  - `Note('Surat jalan dibuat setelah produksi selesai.')`
- Tombol Aksi di Layar & Kondisi Status:
  - `Kirim WA` (`kirimWaSheet`), `Catat bayar` (`catatBayarSheet`, aktif jika `sisa > 0.5`).
  - `Tambah barang` (`tambahBarangSheet`), `Kirim sebagian` (`kirimSebagianSheet`), `Tutup pesanan (sisa tidak jadi)` (via `confirmDialog`).
  - Seksi pengiriman: `Kirim` (`suratJalanSheet`), `Diterima` (`terimaSheet`), `Ekspedisi (opsional)` (`ekspedisiSheet`), `Cetak label dus`, `Retur` (`returSheet`), `Ongkir` (`ongkirSheet`).
  - StickyBar bawah berdasarkan status:
    - Jika `Menunggu Persetujuan` (Admin): `GkBanner` "Menunggu persetujuan Owner."
    - Jika `Menunggu Persetujuan` (Owner): Tombol `Tolak` (`confirmDialog`) & `Setujui`.
    - Jika `Draft`: `Hapus draft` (`confirmDialog`) & `Konfirmasi`.
    - Jika `Selesai / Lunas` (Owner): Opsi `Hapus invoice selesai?` (`confirmDialog`).
- Pop-up di `OrderDetailScreen` & `order_sheets.dart`:
  - Sheet `PDF [nomorInvoice]`: Pilihan `Cetak / Preview Invoice`, `Bagikan Invoice`, `Cetak Penawaran (Quotation)`, `Bagikan Penawaran (Quotation)`, `Pengaturan Template Penawaran`, `Cetak Surat Jalan`, `Bagikan Surat Jalan`.
  - Sheet `Template Penawaran (Quotation)`: Input `Masa berlaku (hari)`, `Bank tujuan`, `Nomor rekening`, `Atas nama rekening`, `Catatan keamanan rekening` (2 baris), `Nama penandatangan`, `Jabatan penandatangan`, isi catatan/syarat (`TextFormField`), tombol `Simpan Template`.
  - Sheet `Tambah barang` (`tambahBarangSheet`): `DropdownButtonFormField` pilih barang (menampilkan nama & stok), `SegmentedTabs` (`Polos (dari stok)` vs `Disablon (produksi)`), `GkField('Warna sablon')` jika disablon, tombol `Tambah ke pesanan`.
  - Sheet `Catat bayar` (`catatBayarSheet`): `GkBanner` merah jika sudah 3 pembayaran ("Pembayaran ke-3 harus melunasi"), `SegmentedTabs` pilih slot/metode, `GkBanner` info "Tunai tidak perlu bukti", `GkField('Jumlah')` (Rp), pemilih tanggal (`showDatePicker`), pemilih rekening bank, tombol `Ambil` / `Ganti` / `Lihat` foto bukti bayar, tombol `Batal` & `Simpan`.
  - Sheet `Kirim pesanan` (`suratJalanSheet`): `SegmentedTabs` (Kurir vs Diambil sendiri), `GkField('Nama kurir')`, tombol `Ambil foto` / `Lihat foto` / `Ganti` foto kurir & barang, tombol `Buat Surat Jalan`.
  - Sheet `Ongkir pesanan` (`ongkirSheet`): `GkField('Ongkir')` (Rp), pemilih kas sumber dana, `Note('Ongkir masuk biaya pesanan ini (mengurangi laba pesanan) dan kas keluar.')`, tombol `Simpan`.
  - Sheet `Retur` (`returSheet`): Daftar item dengan qty retur, alasan retur, `Note('Tagihan berkurang ... selisihnya jadi kredit customer...')`, tombol simpan retur.
  - Dialog `batalDialog` (`showDialog`): Input alasan pembatalan, tombol `Kembali` & `Batalkan`.
  - Sheet `Kirim via WA` (`kirimWaSheet`): `FilterChips<_JenisWa>`, `TextField` isi pesan yang bisa diedit, `Note('Ketuk pesan untuk ubah sebelum dikirim.')`, tombol kirim WA.
  - Sheet `Kirim sebagian` (`kirimSebagianSheet`): Input qty per baris item, `SegmentedTabs` (`Kurir` vs `Diambil sendiri`), `GkField('Nama kurir')`, tombol foto kurir, `GkBanner` info stok keluar sebesar barang yang dikirim.

---

### MODUL D: PRODUKSI SABLON ROTARY & QC

#### 10. `ProduksiScreen` (`produksi.dart`, Tab 2 Owner/Admin, Tab 1 Operator, Rute `production`)
- Header: Judul `Produksi`, subjudul `$jamKerja · jam/hari · Sen–Jum`, ikon pilih tanggal (`DatePickerDialog`), ikon ke Papan Status / Gantt.
- Filter & Tampilan: Toggle `Per mesin` vs `Papan status`, filter mesin, opsi gabung tugas sejenis (`confirmDialog('Apakah desain sama?')` / `Pisahkan`), status mesin berhenti (`Jalan lagi`).
- Status Pill Tugas: `Selesai` (hijau), `Dikerjakan` (`Soft.sky`), `Terkendala` (`Soft.red`), `Lanjut besok` (`Soft.amber`).
- Banner & Aksi Kartu:
  - `GkBanner` kuning/merah jika telat: `Telat: ${t.alasanTelat}`.
  - Tombol kartu: `Urgent` (`urgentDialog`), `Slot` (`pindahSlotSheet`), `Belum selesai` (`progresSheet`), `Telat?` (`alasanTelatSheet`), `Selesai` (`selesaiSheet`), `Mulai` (`mulaiTugas`).
  - Operator tidak melihat harga/nominal uang sama sekali.

#### 11. `TugasSayaScreen` (`produksi.dart`, Tab 0 Operator, Rute `tugas_saya`)
- Header: Judul `Tugas saya`, subjudul `${gk.namaPanggil} · ${gk.peranLabel} · tanggal`.
- Isi Layar:
  - Kartu tugas yang sedang berjalan (`Pill('Sedang jalan', soft: Soft.white)`) dengan tombol `Isi alasan telat` dan `Selesai`.
  - Daftar antrean tugas berikutnya (tombol `Mulai` aktif bila tidak ada tugas yang sedang berjalan).

#### 12. `TugasDetailScreen` (`produksi.dart`, Rute `tugas:id`)
- EmptyState: `Tugas tidak ditemukan`.
- Isi Layar:
  - Stepper tahap (`Antrean`, `Proses`, `Selesai`), spesifikasi sablon (`Pill` printSablon, warnaSablon, `Logo cm`).
  - `SwitchRow` status/opsi, tombol aksi `Mulai` / `Telat` / `Selesai`.
  - Seksi `QC checklist sablon` dengan `Pill` rasio lolos (`Soft.ok` / `Soft.amber`).
  - Kartu hasil selesai: Info hutang jasa sablon (jika makloon), `GkTile` `Pesanan siap kirim` ("Muncul di Surat jalan"), `GkTile` `Cup lebih → sisa sablon`, tombol `Lihat foto hasil`.
  - Tombol `Buka lagi (batal selesai)` dengan `confirmDialog` ("Status kembali ke Proses. Hutang jasa sablon & cup lebih dikoreksi otomatis.").

#### 13. `PapanProduksiScreen` (`papan_produksi.dart`, Rute `papan_produksi`)
- Header: Judul `Papan produksi`, subjudul jumlah tugas aktif.
- Filter & Search: `FilterChips<TahapTugas?>`, `GkField(label: 'Cari customer, barang, no. tugas/invoice')`.
- Kartu Tugas: Menampilkan asal tugas dan `Pill` status (`Telat` merah jika terlambat, atau label tahap).

#### 14. `GanttProduksiScreen` (`gantt_produksi.dart`, Rute `gantt_produksi`)
- Header: Judul `Jadwal per mesin`, subjudul jumlah hari kerja.
- Konten: Timeline horizontal per mesin; `Note('Jam kerja mulai ... jam/hari. Geser ke kanan untuk hari berikutnya.')`. Ketuk tugas -> `pindahSlotSheet` / `urgentDialog`.

#### 15. `SisaSablonScreen` (`produksi.dart`, Rute `sisa_sablon`)
- Header: Judul `Sisa sablon`, subjudul total pcs cup lebih per customer.
- Banner & EmptyState: `GkBanner` info penggunaan sisa sablon, `EmptyState('Belum ada sisa sablon')`.

#### 16. Pop-up Modul Produksi (`produksi.dart`)
- `mesinBerhentiSheet` (Judul: `Mesin berhenti`): Pilih mesin & alasan berhenti, tombol `Catat mesin berhenti`.
- `mulaiTugas` Sheet (Judul: `Mulai [nomorTask]`): Pilih mesin (jika > 1), `GkField('Operator')`, tombol `Mulai sekarang`.
- `selesaiSheet` (Judul: `Selesai · [nomorTask]`): Input hasil cetak bagus, reject/afkir, sisa sablon, tombol `Foto hasil cetak (wajib)` & `Lihat`, tombol `Selesai`.
- `alasanTelatSheet` (Judul: `Kenapa telat?`): Radio `CheckRow` alasan standar + opsi `Lainnya` (`GkField('Tulis alasan', lines: 2)`), `Note('Daftar alasan diatur Owner di Pengaturan → Aturan produksi.')`, tombol `Simpan alasan`.
- `urgentDialog` (`showDialog`): Konfirmasi `Batal` / `Ya, urgent`.
- `aturJamSheet` (Judul: `Atur jam`): Pemilih `Tanggal` (`showDatePicker`), input jam kerja harian, `Note('Jam standar (10 jam, Sen–Jum) diubah di Pengaturan → Aturan produksi. Jadwal disusun ulang otomatis.')`, tombol `Simpan & susun ulang jadwal`.
- `pecahTugasSheet` (Judul: `Pecah tugas [nomorTask]`): Input pembagian qty antar sub-tugas/shift.
- `tugasManualSheet` (Judul: `Tugas manual`): `FilterChips` sumber (`Pesanan`, `Stok Customer`, `Sampel`), `DropdownButtonFormField` pilih invoice/customer/barang, `GkField('Catatan (mis. tutup dome tambahan)')`, `SegmentedTabs` logo (`Baru` vs `Ada`), `CheckRow('Taruh paling depan (urgent)')`, tombol `Tambah ke jadwal`.
- `pindahSlotSheet` (Judul: `Pindah slot`): Pilih tanggal/mesin slot baru atau tombol `Ikut antrean otomatis`.
- `kendalaSheet` (Judul: `Ada kendala`): Radio pilihan kendala + `GkField('Kendala')` jika `Lainnya`, tombol `Simpan`.
- `progresSheet` (Judul: `Belum selesai`): `GkField('Sudah jadi (pcs)', keyboard: number, autofocus: true)`, tombol `Simpan`.

---

### MODUL E: GUDANG, STOK FIFO, KEMASAN & OPNAME

#### 17. `StokScreen` (`stok.dart`, Rute `stock`)
- Header: Judul `Stok`, tombol tambah produk & kelola Excel.
- Filter & Pencarian: `GkSearch(hint: 'Cari barang atau kode')`, `FilterChips<_Saring>` (`Semua`, `Menipis`, `Habis`, `Lambat laku`, `Arsip`, dll.).
- Status Pill Barang: `Habis` (`Soft.red`), `Menipis` (`Soft.amber`), `Lambat laku` (`Soft.gray`), `Aman` (`Soft.ok`).
- EmptyState: `Tidak ada barang` ("Coba ganti filter atau kata kunci.").
- Pop-up Kelola Excel (`Kelola Excel Master & Stok`): `Unduh Template Excel`, `Update harga dari Excel` (sheet konfirmasi dengan `Note` kode tidak dikenal & tombol `Terapkan N harga`), `Impor Master & Stok (.xlsx)` (sheet konfirmasi dengan `Note` error), `Ekspor Katalog Barang (.xlsx)`, `Ekspor Barang Keluar (.xlsx)`.

#### 18. `ProdukDetailScreen` (`stok.dart`, Rute `produk:id`)
- EmptyState: `Barang tidak ditemukan`.
- Konten: Harga jual standar (disembunyikan untuk Operator), `MOQ`, `Min / maks stok`, tab detail / batch FIFO / mutasi kartu stok, `GkBanner` sinkronisasi stok + tombol `Selaraskan barang ini` / `Selaraskan semua barang`.
- Tombol Aksi: `Barang masuk` (`barang_masuk`), `Retur ke supplier` (sheet `Retur ke supplier`: `Jumlah (pcs)`, `Alasan`, `No. dokumen retur (opsional)`, tombol `Catat retur`), `Arsipkan barang` / `Pulihkan dari arsip` (`confirmDialog`), `Ekspor kartu stok (Excel)`, `Tampilkan semua N mutasi`.

#### 19. `ProdukFormScreen` (`stok.dart`, Rute `produk_baru`)
- StickyBar: Tombol `Simpan`.
- Kolom Inputan Lengkap:
  - Kode & `Nama Barang` (otomatis/manual), kategori (`BODY`, `TUTUP`, dll.).
  - `Harga beli / pcs` (Rp), `Harga jual / pcs` (Rp), `Note('Modal di invoice tetap dari batch FIFO; harga beli di sini hanya perkiraan sampai barang masuk.')`.
  - Dimensi cup: `Ø atas (mm)`, `Ø bawah (mm)`, `Tinggi (mm)`, `Gramatur / berat per pcs (gram)`.
  - Dimensi dus: `P (cm)`, `L (cm)`, `T (cm)`, `Berat 1 dus penuh (kg)`.
  - Dimensi pack: `Isi per pack (pcs)`, `Berat 1 pack (gram)`, `P (cm)`, `L (cm)`, `T (cm)`.
  - Batas stok: `Min`, `Maks`, `MOQ`, serta `Area cetak (cm), mis. 7x6` (khusus kategori `BODY`).
  - Konfirmasi salin spesifikasi ke SKU sejenis (`confirmDialog`).

#### 20. `StokOpnameScreen` (`stok.dart`, Rute `opname`) & Pop-up `tutupOpnameSheet` (`opname_acc.dart`)
- Header: Judul `Stok opname`, subjudul sesi bulan berjalan & status hitung bersama.
- StickyBar: `Jeda sesi` (`BtnKind.outline`) & `Tutup & sesuaikan` (`tutupOpnameSheet`).
- Filter & Pencarian: `SegmentedTabs<_TabOpname>` (`Jadwal`, `Belum`, `Selisih`, `Cocok`), `GkSearch(hint: 'Cari barang')`.
- Note Wajib:
  - `Note('Barang laris dihitung tiap ... hari, lainnya tiap ... hari. Boleh menutup sesi walau baru sebagian.')`
  - `Note('Selisih jadi penyesuaian stok saat sesi ditutup. Barang keluar-masuk sesudah dihitung tetap diperhitungkan.')`
- Kartu Hitung: `Pill` status (`Belum`, `Dihitung`, `Cocok`, `Selisih +N / -N`), input `Dus (isi)`, input `Pcs eceran` / `Hasil hitung`, tombol `Simpan` (dengan `confirmDialog` jika sudah dihitung staf lain).
- Pop-up `tutupOpnameSheet` (`Tutup sesi opname`):
  - `GkBanner` amber bila ada selisih di atas batas admin yang butuh ACC Owner.
  - `Note` jumlah barang keluar/masuk sesudah dihitung.
  - Tombol `Tutup sesi` (serta tombol `Tolak` / `Setujui` bagi Owner saat meninjau opname pending).

#### 21. `MasterListScreen` (`master_list`) & `KelengkapanBarangScreen` (`kelengkapan_barang`)
- `MasterListScreen`: Judul `Master List`, subjudul `Kategori & HPP standar per produk`, `Pill('per pcs')`.
- `KelengkapanBarangScreen`: Judul `Kelengkapan data barang`, `Note` dampak data kosong terhadap HPP/berat kirim, tombol `Isi banyak lewat Excel` (`kelolaKemasanSheet`), serta sheet `isiModelSheet` (`Gramatur`, `Ø atas`, `Ø bawah`, `Tinggi`, tombol `Simpan ke N SKU`).

#### 22. `EtalaseScreen` (`etalase.dart`, Rute `etalase`)
- Header: Judul `Etalase Toko Web`, subjudul jumlah produk aktif & logo customer.
- Filter & Pencarian: Tab Switcher `Katalog Produk Cup` vs `Logo Mitra & Klien (Customer)`, `GkSearch` / `TextField('Cari nama atau kode cup...')`.
- EmptyState: `Tidak ada produk etalase`.
- Kartu Produk: `Switch.adaptive` tampil di web, tombol `Detail`, `Foto` (sheet `Foto [nama]` 3 slot + `Note` foto utama), `Pasangan` (sheet `Pasangan [nama]` + `Note` centang tutup cocok + `Simpan pasangan`), `Hapus` (`confirmDialog('Hapus Produk dari Toko?')`).
- Form Brand/Mitra & Detail: `Minimal Order`, `DropdownButton`, `Nama Brand Customer`, `Jenis Usaha`, `Kota`, `URL / Path Logo Customer`.

#### 23. Pop-up Kemasan & Ubah Harga (`kemasan_sheet.dart`, `stok.dart`)
- `kelolaKemasanSheet` (`Kemasan`): Daftar kemasan, tombol `Tambah kemasan`, `Unduh template Excel`, `Impor Excel` (`confirmDialog('Impor kemasan?')`).
- `ubahKemasanSheet`: Input `Nama kemasan`, `Isi per dus (pcs)`, `P/L/T (cm)`, `Berat 1 dus penuh (kg)`, `Dus kosong (kg)`, `Maks 1 dus (kg)`, `Gramatur (gr/pcs)` + tombol `Hitung`, `Isi per pack (pcs)`, `Plastik pack (gr)`, `P/L/T pack (cm)`, tombol `Simpan` & `Pasang ke SKU…`.
- `_pasangSheet` (`Pasang [nama]`): `GkField('Cari SKU')`, `CheckboxListTile` pilih SKU, `GkField('Berat per pcs (gr) ... opsional')`, tombol `Pasang ke N SKU`.
- `ubahHargaSheet` (`Ubah harga sekaligus`): `SegmentedTabs` (`Persen` vs `Rupiah`), `GkField` nominal +/-, tombol `Pilih semua` / `Kosongkan`, tombol `Terapkan`.

---

### MODUL F: PENGADAAN (RESTOCK & PO SUPPLIER)

#### 24. `RestockScreen` (`restock.dart`, Rute `stock/restock`, `cocok_pembelian`)
- Header: Judul `Restock`, subjudul `Purchase order ke supplier`. StickyBar: `PO baru`.
- Filter & Banner: `FilterChips<_FilterPo>`, `GkBanner` saran restock.
- EmptyState: `Belum ada PO`.
- Kartu PO: `DocNumber`, `Pill` status, tombol `Kirim via WA`, `Terima` (`TerimaBarangScreen`), `Faktur` (`fakturSheet`).

#### 25. `POBaruScreen` (`restock.dart`, Rute `po_baru`, `po_untuk:id`)
- Header: Judul `PO baru`, `Pill` total pcs. StickyBar: `Simpan` & `Kirim via WA`.
- Banner & Note: `GkBanner` hijau "Diisi dari saran restock", `Note('Ongkir pabrik diisi saat barang diterima (dibagi ke modal per pcs).')`.
- Konten: Pemilih tanggal `Perkiraan datang`, status stok item (`Habis` merah / `Menipis` amber), tombol `Bandingkan harga`.
- Pop-up di `POBaruScreen`:
  - Sheet `Bandingkan harga` (`HargaSupplierBarang`): Urut dari harga bersih, `Pill('Terbaik')` atau selisih `%`, `Note('Urut dari harga bersih...')`.
  - Sheet `Pilih supplier` (`SupplierEntity`): Daftar supplier + tombol `Supplier baru`.
  - Sheet `Tambah barang` (`ProductEntity`): `GkSearch(hint: 'Cari barang')`.

#### 26. `PODetailScreen` (`restock.dart`, Rute `po:id`)
- EmptyState: `PO tidak ditemukan`.
- Header: Nomor PO, subjudul tanggal dibuat, `Pill` status.
- StickyBar Kontekstual: `Terima barang` atau `Lengkapi faktur supplier` (`fakturSheet`).
- Tombol Aksi: `Cetak` PDF PO, `Bagikan` PDF PO, `Batalkan PO?` (`confirmDialog`), `Hapus PO dibatalkan?` (`confirmDialog`).
- Note: Daftar selisih jika ada ketidaksesuaian faktur vs barang diterima.

#### 27. `TerimaBarangScreen` (`restock.dart`, Rute `terima_barang`) & Pop-up `fakturSheet`
- EmptyState: `Tidak ada PO yang ditunggu` + tombol `PO baru`.
- StickyBar: `Simpan penerimaan` (aktif jika `_totalBaik > 0`).
- Kolom Inputan:
  - `SwitchRow('Tempo (hutang)')`
  - `SwitchRow('Faktur ikut datang?')` -> memunculkan `GkField('No. faktur')`
  - Input qty baik & reject per baris item (`Pill` `Reject`, `Lengkap`, atau `Kurang`).
  - `GkField('Ongkir pabrik (dibagi ke modal per pcs)')` (Rp)
  - `GkField('PPN Masukan di faktur pajak supplier')` (Rp)
  - Tombol wajib upload foto faktur (`Lihat foto`, `Ganti`).
  - `GkBanner` hijau ringkasan batch masuk & nilai rupiah.
- Pop-up `fakturSheet` (`Faktur supplier`):
  - Tombol `Foto faktur (lampiran)`, `Lihat Foto Faktur`, `Ganti`.
  - `GkField('No. faktur')`, pemilih jatuh tempo, `GkField('Total tagihan di faktur')` (Rp), `GkField('Harga di faktur / pcs')` & `Diskon %` per item.
  - `GkBanner` status kecocokan: Hijau (`Cocok`), Amber (`Ditagih kurang`), Merah (ditagih lebih).
  - `GkField('Alasan selisih (wajib)')` jika tidak sama.
  - Tombol `Simpan & cocokkan` (atau `Perlu Owner (ditagih lebih)` jika bukan Owner).

#### 28. `BarangMasukScreen` (`barang_masuk`) & `RiwayatRestockScreen` (`riwayat_restock`)
- `BarangMasukScreen` (Judul: `Barang masuk`, subjudul `Tanpa PO`): `Note` kegunaan non-PO, pilih barang (`Pilih barang` sheet), input qty/harga, `CheckRow('Perbarui harga beli di master barang')`, `CheckRow('Jadikan penawaran terbaru...')`, `GkField('PPN Masukan')`, `GkField('No. surat jalan / referensi (opsional)')`, `Tanggal masuk`, StickyBar `Simpan · Rp...`.
- `RiwayatRestockScreen` (Judul: `Riwayat restock`): Filter periode (`7 hari`, `30 hari`, Semua), `GkSearch(hint: 'Cari supplier, barang, atau no. referensi')`, `Pill('Tanpa foto')` jika belum ada bukti foto.

---

### MODUL G: LOGISTIK, SURAT JALAN, ONGKIR & NOTIFIKASI

#### 29. `SuratJalanListScreen` (`surat_jalan.dart`, Rute `surat_jalan`)
- Header: Judul `Surat jalan`, subjudul jumlah siap kirim & jumlah jalan.
- Tab & Tombol Atas:
  - `SegmentedTabs`: `Siap kirim (N)`, `Jalan (N)`, `Riwayat (N)`.
  - 2 tombol outline: `Rencana muat` (membuka sheet checklist daftar muatan + tombol `Bagikan daftar muat`) & `Hitung muatan` (`bandingkanOngkirSheet`).
- Isi Tab `Siap kirim`:
  - `EmptyState('Belum ada yang siap kirim')`.
  - Kartu invoice siap kirim: `DocNumber`, `Pill('Produksi selesai')` / `Pill('Ambil dari stok')` / `Pill('Sebagian siap')`, tombol `Kirim` / `Kirim sebagian`, `Draft SJ` (PDF).
- Isi Tab `Jalan` & `Riwayat`:
  - `EmptyState('Tidak ada pengiriman berjalan')` / `EmptyState('Belum ada yang diterima')`.
  - Kartu `_KartuSuratJalan` dengan `_SjCardShell` (garis aksen kiri hijau untuk Selesai, amber untuk Jalan/Pickup):
    - `DocNumber`, `Pill` status (`Selesai`, `Dalam pengiriman`, `Siap pickup`), `Pill('Hari Ini')` jika diterima hari ini.
    - Nama customer, kotak abu-abu dengan `EkspedisiLogoBadge` (36dp) + resi + info penerima.
    - Tombol utama `Diterima` (muncul saat status dalam pengiriman -> `terimaSheet`).
    - Baris tombol: `PDF` (cetak/preview/bagikan SJ), `Catat ongkir` / `Ekspedisi` (`ekspedisiSheet`), `Foto kurir` & `Foto TTD` (jika ada).
- Pop-up Logistik (`surat_jalan.dart`, `kemas_sheet.dart`, `ongkir_sheet.dart`):
  - `terimaSheet` (`Barang diterima`): `GkField('Nama penerima', autofocus: true)`, tombol `Foto SJ / screenshot WA` (`Lihat Foto TTD`, `Ganti`), `SwitchRow('COD sudah dibayar')` dengan info sisa tagihan, tombol `Simpan`.
  - `kemasSheet` (`Kemas [nomorSJ]`): Checklist koli untuk `Gabung N koli jadi 1 dus` (membuka sheet gabung dengan input P/L/T, berat dus kosong, berat maks dus + `GkBanner` warning bila kelebihan berat), `Tambah koli` (input Isi, P/L/T, Berat, tombol `Hapus koli`), `Kembalikan usulan`, tombol `Simpan kemas`.
  - `aturanEkspedisiSheet` (`Aturan berat ekspedisi`): Input daftar `Ekspedisi (kata kunci)`, `Pembagi`, `Toleransi kg`, tombol `Tambah aturan` & `Simpan`.
  - `aturanOngkirSheet` (`Aturan ongkir`): Checklist provinsi gratis ongkir, pintasan `Pulau Jawa saja`, tombol `Simpan (N provinsi gratis)`.
  - `bandingkanOngkirSheet` (`Hitung muatan`): Pilih barang, input `Jumlah (pcs)` & `Kode pos tujuan`, tombol `Bandingkan ekspedisi (opsional)`.
  - `_tarifSheet`: Tombol `Kemas (atur dus)`, `Aturan berat`, `Cetak label dus`, input `Kode pos asal` & `Kode pos tujuan`, tombol `Cek tarif ekspedisi` (menampilkan error `GkBanner` bila gagal + daftar tarif), tombol `Tambah tarif manual` (input Ekspedisi & layanan, Harga, Estimasi hari).
  - `ekspedisiSheet`: `GkBanner` hijau jika diambil sendiri, `SwitchListTile`, `GkField` `Ekspedisi`, `Layanan`, `Ongkir` (Rp), `No. resi`, `Berat ditagih di resi (kg, opsional)`, tombol `Aturan ongkir`, `Pesan & jemput lewat Biteship` / `Batalkan order Biteship` (`confirmDialog`), `Kirim resi ke customer (WA)`, `Buka web J&T Cargo` (atau sheet edit URL web J&T Cargo), `Lacak resi`, `Tandai diterima`, dan `Simpan`.

#### 30. `NotifikasiScreen` (`surat_jalan.dart`, Rute `notifikasi`)
- Header: Judul `Notifikasi`, subjudul jumlah yang perlu ditindak.
- EmptyState: `Semua beres` ("Tidak ada yang perlu ditindak sekarang.").

---

### MODUL H: KEUANGAN, KAS, BANK & REKONSILIASI

#### 31. `CashflowScreen` (`uang.dart`, Rute `cashflow`)
- Header: Judul `Cashflow`, subjudul `Buku Kas · Bulan Tahun`. StickyBar: `Catat kas`.
- Banner & Filter:
  - `GkBanner` `Soft.ink` jika ada transaksi kas menunggu persetujuan Owner (tap -> `approvals`).
  - Kartu saldo per rekening (`Pill('Utama', soft: Soft.sky)` pada rekening utama).
  - `FilterChips<String>`: `Semua`, `Masuk`, `Keluar`, dan masing-masing nama rekening.
- EmptyState: `Belum ada transaksi`.
- Tautan Bawah: `Lihat jurnal kas & umum`, `Modal & dividen`, `Rekonsiliasi bank`.
- Pop-up di `CashflowScreen`:
  - Sheet `Saldo awal rekening`: `Note` saldo awal tidak dihitung sebagai laba, input `Rp` per rekening, `Tanggal mulai (yyyy-MM-dd)`, tombol `Simpan saldo awal`.
  - `_detailKasSheet` (`Detail transaksi kas`): Info lengkap, tombol `Lihat foto bukti`, `Buka invoice`, `Lihat jurnal`.
  - `catatKasSheet` (`Catat kas`): `SegmentedTabs` (`Uang masuk` vs `Uang keluar`), `GkField('Jumlah')` (Rp, autofocus), pilih rekening, pilih kategori (`pilihKategoriKas` atau `GkField('Nama kategori')` jika `Lainnya`), `GkField('Tanggal')` (`showDatePicker`), upload `Foto Nota` (`Lihat Foto Nota`, `Ganti Foto`, `Hapus Foto`), `GkField('Catatan')`, `Note('Bayar invoice & hutang dicatat dari menunya masing-masing, bukan di sini.')`, tombol `Simpan`.
  - `transferSheet` (`Pindah uang antar rekening`): Pilih rekening asal & tujuan, `GkField('Jumlah')` (Rp), `GkField('Tanggal')`, `Note('Tidak dihitung pemasukan atau pengeluaran; hanya memindah saldo.')`, tombol `Pindahkan`.
  - `pilihKategoriKas`: Daftar kategori + tombol `+ Kategori baru` (sheet tambah kategori) & `Atur kategori beban`.

#### 32. `HutangPiutangScreen` (`uang.dart`, Rute `hutang_piutang`, `umur_piutang`)
- Header: Judul `Hutang Piutang`, subjudul tanggal hari ini.
- Tab & Filter: `SegmentedTabs<bool>` (`Hutang` vs `Piutang`), `Pill` jumlah lewat tempo, `FilterChips<String>` jenis hutang (`Semua`, dll.).
- EmptyState: `Tidak ada hutang` / `Tidak ada piutang`.
- Aksi Baris: Tombol `Bayar` (`bayarHutangSheet`), `Ingatkan` (WA), `Detail` (`customer:id`), sheet `Faktur Hutang (PDF)` & `Detail Hutang Usaha`.
- Pop-up `bayarHutangSheet`: `GkField('Jumlah dibayar')` (Rp), pilih rekening sumber, tombol `Bukti transfer (opsional)` (`Lihat Bukti`, `Ganti`), tombol `Bayar Rp...`.

#### 33. `RekonsiliasiScreen` (`uang.dart`, Rute `rekonsiliasi`)
- Header: Judul `Rekonsiliasi bank`, subjudul rekening aktif & jumlah mutasi.
- Filter & Tombol: `FilterChips<String>` (`Belum cocok`, `Perlu dicek`, `Cocok`), tombol `Impor mutasi`, tombol `Catat N ke buku kas · Rp...`.
- Note & Banner: `GkBanner` info mutasi, `Note('Cek kategori & keterangan, lalu catat semua sekaligus. Kategori disarankan dari mutasi sebelumnya.')`.
- Aksi Baris Mutasi: `Catat pembayaran [INV]`, `Buka pesanan`, `Catat bayar hutang [pihak]`, `Jadikan aturan`, `Bukan, catat biasa`, `GkField('Keterangan')`.
- Pop-up `Impor mutasi bank`: `Note` jika belum ada rekening bank, tombol `Pilih file (.csv / .txt / .xlsx)`, `GkField('Data CSV / Mutasi', lines: 5)`, tombol `Impor`.
- Pop-up `aturanMutasiSheet` & `ubahAturanSheet` (`aturan_mutasi.dart`): Daftar aturan otomatis mutasi, `Tambah aturan`, `GkField('Kata kunci...')`, `GkField('Keterangan di kas (opsional)')`, `Simpan aturan`, `Hapus aturan`, `Catat semua yang cocok` (`confirmDialog`).

#### 34. `ModalDividenScreen`, `BebanRutinScreen`, `KategoriBebanScreen`, `TagihanLainScreen` (`uang.dart`)
- `ModalDividenScreen` (`Modal & dividen`): Tombol `Setoran` & `Dividen` -> pop-up input `Jumlah` (Rp, autofocus), `Keterangan`, tombol `Simpan`.
- `BebanRutinScreen` (`Beban rutin`): `Note` pengingat jatuh tempo bulanan, `Pill('Tercatat', soft: Soft.ok)` atau tombol `Catat` / `Catat awal`, pop-up tambah/ubah (`Nama`, `Nominal per bulan`, `Tanggal tiap bulan`, `Simpan`, `Hapus`).
- `KategoriBebanScreen` (`Kategori beban`): `Note` pengelompokan Laba Rugi mulai 1 Nov 2026, StickyBar `Simpan`, pop-up tambah/ubah (`Nama kategori`, `Simpan`, `Hapus kategori`).
- `TagihanLainScreen` (`Tagihan lain`): `GkBanner` info khusus jual non-sablon, `GkField('Nama / usaha')`, `GkField('No. WA')`, daftar item (`Keterangan`, `Qty`, `Harga`), `GkField('Dibayar sekarang (DP / lunas)')` (Rp), tombol `Foto bukti transfer (wajib)` (`Lihat Bukti`, `Ganti`), `Note('Maks 3 pembayaran...')`, tombol `Simpan & kirim WA`, sheet `PDF Tagihan Lain`.

#### 35. `TindakLanjutScreen` (`tindak_lanjut.dart`, Rute `tindak_lanjut`)
- Header: Judul `Tindak lanjut`, subjudul `Tagihan dan tugas yang perlu dikerjakan`.
- Tab & Note: `SegmentedTabs<_Tab>`, `Note('Muncul otomatis: H-1 pengingat, H+3 lewat tempo, H+7 tagihan tegas, H+14 eskalasi ke Owner. Sudah lunas = hilang sendiri.')`, `Pill` tingkat urgensi (`Soft.red` / `Soft.amber`) & `Lewat` / `Hari ini`, tombol `Tambah tugas`.
- Pop-up `_tagihSheet`: `GkBanner` info tunggakan, tombol `Kirim WA & catat`, `Catat saja (sudah ditelepon)`, `Buka pesanan`.
- Pop-up `tugasSheet` (`Tugas baru`): `GkField('Yang harus dikerjakan')`, `GkField('Catatan (opsional)')`, pemilih `Tenggat`, tombol `Simpan tugas`.

---

### MODUL I: PELANGGAN, PROSPEK, SUPPLIER & HPP

#### 36. `CustomersScreen`, `CustomerDetailScreen`, `CustomerFormScreen` (`kontak.dart`, `wilayah_sheet.dart`)
- `CustomersScreen` (`Customer`): StickyBar `Customer baru`, `GkSearch(hint: 'Cari nama, PIC, nomor WA')`, `FilterChips<String>` (`Semua`, `Punya piutang`, `Waktunya repeat`, `Tidak aktif`), `EmptyState('Tidak ada customer')`, `Pill` piutang & `Waktunya repeat`.
- `CustomerDetailScreen`: Tombol `WA`, `Invoice` (`invoice_untuk:id`), daftar alamat (`Pill('utama')`) + pop-up `Tambah alamat kirim` (`Alamat`, `Simpan`), riwayat invoice (`EmptyState('Belum ada pesanan')`), tombol `Atur HPP & harga customer ini` (`hpp_untuk:id`).
- `CustomerFormScreen` (subjudul `Wajib: nama & WA`): StickyBar `Simpan & buat invoice` & `Simpan`, tombol `Ambil dari kontak HP`. Field: `Nama usaha *`, `PIC`, `WhatsApp *`, `Kota / area`, tombol `Pilih kecamatan & kode pos` (`wilayah_sheet`: `GkSearch` kecamatan/kota/kode pos), `Email`, `NPWP (faktur pajak)`, `Note('Nomor WA wajib untuk kirim invoice & pengingat.')`, `Jenis usaha lain`, `Nama cabang (opsional)`, `Alamat kirim`, `Note` cabang lain, `SwitchRow('Boleh tanpa DP', owner: true)`.

#### 37. `ProspekScreen` (`kontak.dart`, Rute `prospek`)
- Header: Judul `Prospek`, subjudul jumlah aktif.
- Filter & Banner: `FilterChips<String>` tahap (`Baru`, `Follow Up`, `Penawaran`, `Deal`, `Batal`), `GkBanner` amber jumlah follow-up hari ini, `EmptyState('Kosong')`.
- Kartu Prospek: `Pill` tanggal follow-up, tombol `WA`, `Geser ke [tahap berikut]`, `Jadi customer`, `Lihat customer`.
- Pop-up Prospek: `Nama usaha *`, `WhatsApp`, `Lokasi`, `Minat (produk, jumlah)`, pemilih tanggal follow-up (`showDatePicker`), `Catatan`, tombol `Hapus` (`confirmDialog`) & `Simpan`.
- Pop-up `_editTemplateMarketingSheet` (`Template Surat Marketing`): `Nama penandatangan`, `Jabatan penandatangan`, `Alamat usaha`, `Bank rekening resmi`, `Nomor rekening resmi`, `Atas nama rekening`, `Kota surat`, tombol `Simpan Template`.

#### 38. `SuppliersScreen`, `SupplierDetailScreen`, `SupplierFormScreen` (`kontak.dart`)
- `SuppliersScreen`: StickyBar `Tambah supplier`, `GkSearch('Cari supplier')`, `FilterChips` (`Semua`, `Barang`, `Jasa sablon`, `Marketing`), `EmptyState('Tidak ada supplier')`, `Pill` hutang merah.
- `SupplierDetailScreen`: Tombol `WA`, `PO baru` (`po_untuk:id`), tile `NPWP`, daftar penawaran harga (`Pill('Kedaluwarsa')`), pop-up `penawaranSheet` (`Cari barang`, `Harga / pcs`, `Diskon %`, `Minimal qty`, `Berlaku sampai` via `DatePicker`, `Lead time`, `Catatan`, `Simpan penawaran`, `Hapus penawaran`) & sheet tambah kontak PIC (`Nama`, `Jabatan`, `WhatsApp`, `Email`, `Simpan`, `Hapus`).
- `SupplierFormScreen`: `SegmentedTabs` (`Barang`, `Jasa sablon`, `Marketing`), `Nama *`, `PIC`, `WhatsApp`, `Alamat`, `Email`, `NPWP`, `Rekening`, `Tarif per cup` (jika Jasa sablon), `Note('Fee marketing dicatat sebagai hutang saat invoice lunas.')` (jika Marketing), `Catatan`, StickyBar `Simpan supplier`.

#### 39. `HppCustomerScreen` (`hpp_customer`, `hpp_untuk:id`) & `PenyesuaianHargaScreen` (`penyesuaian_harga`) (`hpp.dart`)
- `HppCustomerScreen`: StickyBar `Tambah barang`, tombol pilih customer (`Customer: ...`), `Note`, tombol `Salin resep dari customer lain`, `EmptyState('Belum ada resep')`. Form resep: Pilih tutup (`Tanpa tutup` / tutup), rasio bahan per pcs, `Harga jual / pcs` (Rp) & `Target margin` (%) + tombol `Pakai` harga saran, `Note('Isi harga jual untuk melihat omzet dan laba.')`, `Catatan / spesifikasi`, tombol `Hapus` (`confirmDialog('Hapus resep?')`) & `Simpan`.
- `PenyesuaianHargaScreen`: Subjudul jumlah harga di bawah target margin, `Note` rumus saran harga, tombol `Pakai Rp...` per baris.

---

### MODUL J: LAPORAN, AKUNTANSI, PAJAK, GAJI & EKSPOR

#### 40. `LaporanScreen` (`laporan`) & `GrafikScreen` (`grafik:id`)
- `LaporanScreen`: Status kunci periode (`Pill('Dikunci')` / `Pill('Belum dikunci')`), `GkBanner` info jika jurnal belum ada + tombol `Posting jurnal sekarang`, katalog menu ke seluruh sub-laporan.
- `GrafikScreen`: `FilterChips<PeriodeGrafik>`, grafik sesuai `JenisGrafik`, `Note(s.keterangan!)`.

#### 41. `LabaRugiScreen` (`laba_rugi`), `NeracaScreen` (`neraca`), `JurnalScreen` (`jurnal`, `jurnal:ref`) (`laporan.dart`)
- `LabaRugiScreen`: `SectionHeader` dengan `Pill('Dikunci')` / `Pill('Berjalan')`, tombol `Atur anggaran` / `Ubah anggaran` -> sheet `Anggaran beban per bulan` (input `Rp` per akun beban, tombol `Simpan`).
- `NeracaScreen`: `SegmentedTabs` (`Neraca` vs `Neraca saldo`), `GkBanner` keseimbangan neraca.
- `JurnalScreen`: `GkSearch('Cari nomor dokumen atau akun')`, `EmptyState('Belum ada jurnal')` / `EmptyState('Tidak ada mutasi')`, `Note('Entri di periode terkunci tidak bisa diubah; koreksi lewat jurnal di periode berjalan.')`, `Pill('Pembalik', soft: Soft.amber)` pada jurnal pembalik.

#### 42. Sub-Laporan Operasional & Keuangan (`laporan.dart`)
- `PpnScreen` (`PPN bulanan`): `Note` cara pelaporan via e-Faktur/DJP & pencatatan setor PPN di Kas.
- `NilaiStokScreen` (`Nilai stok per tanggal`): Pemilih `Tanggal` (`showDatePicker`), `Note` kesesuaian total resmi dengan jurnal/Neraca.
- `StokLambatScreen` (`Stok lambat laku`): Subjudul tidak keluar > 30 hari, `EmptyState('Semua stok bergerak')`.
- `LabaPesananScreen` (`laba_pesanan` & `analisis_customer`): `SegmentedTabs` (`Per pesanan` vs `Per customer`), `Pill` rata-rata omzet/pesanan, margin %, rata hari bayar, dan piutang.
- `LaporanOngkirScreen` (`Biaya kirim`): `Note` jika belum ada kiriman/ongkir di periode terpilih.
- `LaporanProduksiScreen` (`Laporan produksi`): `Note` rumus OEE (ketersediaan × kinerja × kualitas) & `Note` klaim reject ke supplier.

#### 43. `KunciPeriodeScreen` (`laporan.dart`, Rute `kunci_periode`)
- Peran: Owner Only.
- Isi Layar: Daftar bulan, tombol `Kunci [bulan]` dengan `confirmDialog` ("Transaksi ... tidak bisa diubah lagi"), `Note` status terkunci sampai tanggal tertentu dan larangan edit oleh staf maupun Owner.

#### 44. `EksporScreen` (`ekspor.dart`, Rute `ekspor`)
- Header: Judul `Ekspor Excel`, subjudul `laporan sesuai template`.
- Konten: Pilihan 17 laporan PDF/Excel, pop-up `Periode ekspor` (`showGkSheet` dengan tombol `Ekspor`), `GkBanner` info ekspor.

#### 45. `GajiScreen` (`gaji.dart`, Rute `gaji`)
- Akses Ditolak (Operator): `Note('Hanya Owner dan Admin yang bisa membuka gaji.')`.
- Header: Judul `Gaji karyawan`, tombol `Bayar semua (N)`.
- Note: Penjelasan perhitungan borongan dari tugas `Selesai` & pencegahan dobel dengan `Beban rutin`.
- Status Baris: `Pill('Dibayar', soft: Soft.ok)` jika sudah lunas; tombol `Ubah isian`, `Bayar`, `Slip WA`, `Kasbon`.
- 3 Pop-up di `GajiScreen`:
  - `Isian gaji [nama]`: `Hari hadir` (jika harian), `Jam lembur`, `Bonus` (Rp), `Potongan` (Rp), `Potong kasbon` (Rp), tombol `Pakai`.
  - `Kasbon [nama]`: `Nominal kasbon` (Rp, autofocus), `Note` pemotongan otomatis saat gajian, tombol `Catat kasbon`.
  - Form Karyawan: `Nama`, skema (`Gaji pokok` / `Upah per hari` / `Tarif per pcs cetak`), `Tunjangan per periode`, `Lembur per jam`, `WhatsApp`, `Rekening (bank · no)`, `Email login`, `SwitchRow('Masih bekerja')`, tombol `Simpan`.

---

### MODUL K: PENGATURAN, STAF, IMPOR, BACKUP & LEGAL

#### 46. `PersetujuanScreen` (`sistem.dart`, Rute `approvals`)
- Akses Ditolak: `EmptyState('Khusus Owner')`.
- Filter & EmptyState: `FilterChips<String>`, `EmptyState('Tidak ada yang menunggu')`.
- Kartu Persetujuan: Catatan pengajuan (`Note`), tombol `Tolak` (membuka sheet `Tolak` dengan `GkField('Alasan untuk staf (opsional)', lines: 2)`) dan `Setujui`.
- Pop-up `persetujuanSheet`: Tinjauan detail riwayat customer & tombol putuskan.

#### 47. `PengaturanScreen` & Sub-halaman Sistem (`sistem.dart`, `template_chat.dart`, `notif_tema.dart`, `legal.dart`)
- `PengaturanScreen`: Menu ke semua sub-halaman + `Note('Data tersimpan di HP dan tersinkron ke cloud otomatis.')`.
- `ProfilUsahaScreen` (`Profil usaha & invoice`, StickyBar `Simpan`): `Nama usaha`, `Tagline`, `Alamat` (2 baris), `WhatsApp / telepon`, `Email`, `Piutang lewat (hari)`, `Diskon di atas` (%), `Note` batas margin/MOQ, `SwitchRow('Perusahaan PKP')` + `Tarif PPN efektif` (%), `SwitchRow('Harga jual sudah termasuk PPN')` + `Note` DPP nilai lain 11%, tombol `Jadikan HP ini` (perangkat jurnal), `Judul dokumen`, `Alamat baris 1 & 2`, `Note` identitas & rekening, `Kategorikan ulang barang`, `SwitchRow` opsi sablon aktif, `Note` penomoran server/offline, plus sheet tambah catatan/opsi.
- `RekeningScreen` (`Rekening`, StickyBar `Tambah rekening`): `Pill('Utama', soft: Soft.sky)` + tombol `Jadikan Utama`, `Note('Rekening Utama otomatis jadi tujuan bayar di invoice baru dan pesan WA.')`, pop-up form (`Nama`, `Nomor`, `Atas nama`, `SwitchRow('Aktif')`, `Simpan`).
- `AturanProduksiScreen` (`Aturan produksi`, StickyBar `Simpan`): Jam kerja, tombol `Ambil libur nasional`, `Note` rumus jam tugas & multi-mesin, daftar mesin + pop-up (`Nama mesin`, `SwitchRow('Aktif')`, `Simpan`), pop-up `Alasan baru` (`Alasan`, `Tambah`).
- `StafScreen` (`Staf & peran`): Daftar staf dengan `Pill(role.displayName)`, tombol `Tambah staf` -> pop-up (`Email staf`, `SegmentedTabs` `Operator` vs `Admin`, `Nama operator`, `Upah per pcs`, tombol `Tambah & kirim email`), tombol cabut akses (`confirmDialog('Cabut akses?')`), `Note` sinkronisasi dengan menu Gaji.
- `LogScreen` (`Log aktivitas`): `GkSearch('Cari nomor, barang, customer, perubahan')`, `FilterChips` per orang & per tipe aktivitas, `EmptyState('Belum ada log')`.
- `TemplateChatScreen` (`Template chat`, StickyBar `Simpan`): `GkField('Isi chat', lines: 10)`, `Note('Kosongkan lalu simpan untuk kembali ke teks bawaan.')`.
- `NotifTemaScreen` (`Notifikasi & tampilan`): 6 `SwitchRow` notifikasi (`Hutang & piutang jatuh tempo`, `DP / pembayaran masuk`, `Permintaan persetujuan`, `Stok menipis & habis`, `Tugas produksi telat`, `Ringkasan harian`), `SegmentedTabs` tema, `SwitchRow('Ukuran teks besar')`, tautan ke `Kebijakan privasi`, `Syarat & ketentuan`, `Lisensi open source`.
- `LegalScreen` (`legal:jenis`): Dokumen lengkap Kebijakan Privasi & Syarat Ketentuan.

#### 48. `ImporIndopackScreen` (`impor_indopack.dart`, Rute `impor_indopack`)
- Akses Ditolak: `GkBanner('Hanya Owner yang bisa mengimpor dari Excel Indopack.')`.
- Konten: `Note` aturan pilih dua file template asli, `GkBanner` warning jika app sudah berisi data, tombol `Baca & cek`, daftar saldo awal kas per rekening, `Note` anti-dobel kas & stok sudah dikirim vs belum diproduksi, `DropdownButtonFormField` pemetaan barang & penggabungan nama customer mirip, `GkBanner` merah jika ada masalah pilihan, tombol `Simpan impor` (`confirmDialog`) & `Batalkan impor` (`confirmDialog` + `GkBanner` blokir bila sudah ada aktivitas baru).
- Pop-up: Sheet `Impor tersimpan` (daftar item dilewati) & `ubahStatusPembukaanSheet` (`Ubah status pembukaan` + `Simpan status`).

#### 49. `BackupScreen` (`backup.dart`, Rute `backup`)
- Akses Ditolak: `EmptyState('Khusus Owner')`.
- Konten: `SwitchRow('Backup tiap malam')`, `SwitchRow('Salin ke Cloud Owner')`, `Backup sekarang`, `Pulihkan data?` (`confirmDialog`), `Hapus cadangan?` (`confirmDialog`), `Impor barang dari Excel` (sheet: `GkField('Supplier...')` + `Pilih file .xlsx & impor`), `Impor customer / supplier`, `Ekspor semua data`, `Hapus data uji`.
- Pop-up `Hapus data uji`: `Note` peringatan, opsi `Cadangkan ke cloud sebelum hapus`, `CheckRow('Hapus juga customer & supplier')`, `CheckRow('Hapus juga master barang')`, `GkField('Ketik HAPUS untuk konfirmasi')`, tombol `Hapus data uji`.

---

## BAGIAN 3: SPESIFIKASI LAYAR WEB ADMIN DESKTOP (`projects/11915469979408709065`)

Untuk Web Admin Desktop (`deviceType: DESKTOP`, kanvas 2560px–3148px, `web_dashboard/`), seluruh 13 layar memakai palet `#b5231e` / `#FAF9F7`, sidebar navigasi permanen di kiri, topbar pencarian global di atas, dan tata letak multi-kolom:
1. `Web Admin Login` (`b2f760b3d0cb4bbf8c60ed3f195350ea`): Split-screen, form email/sandi + Cloudflare Turnstile + 2FA.
2. `Dashboard Utama Executive Overview` (`d095b5b6bba54419a82aa8583778d8d3`): Grid bento 4 kartu KPI, grafik tren omzet, tabel antrean sablon & stok kritis.
3. `Penjualan & Daftar Invoice` (`9d761ee823f4416fad9b7404d9bf6d20`): Filter bar multi-kriteria, tabel invoice penuh + aksi PDF/WA.
4. `Detail Invoice & Pembayaran Atomik` (`0051f005407f479dad246cd7bebe4bc7`): Split 70/30 rincian item vs 3-slot pembayaran & modal pratinjau struk.
5. `Produksi & Jadwal Sablon Rotary` (`ae05f9d06db248d79bc09333eab8ad7f`): Papan jadwal mesin 01–04 horizontal, filter shift, modal QC/afkir.
6. `Gudang, Stok FIFO & PO Supplier` (`185e5bb14c054f258a4fb8a85de2fc2c`): Tab Kartu Stok FIFO, PO Terbuka, Valuasi Persediaan, ekspor Excel.
7. `Surat Jalan & Tanda Terima POD/COD` (`606510cf0fe7437784d0d38918f43e3e`): Monitor resi & ekspedisi, pratinjau foto POD, verifikasi kas COD.
8. `Keuangan, Multi-Bank & Rekonsiliasi` (`6834d7dfecde47c2b06e79565e53132c`): Kartu saldo multi-bank, dropzone CSV/XLSX, split-pane pencocokan mutasi.
9. `Akuntansi, Jurnal & Kunci Periode` (`45461cee11494dfe92e5d29a7b77debb`): Tab Neraca, Laba Rugi, Jurnal Umum monospace, panel kunci periode.
10. `HR Gaji, RBAC & Audit Log` (`69ab8ed045c34f68a60103bb8a7b449c`): Matriks izin role staf, tabel rekap gaji, filter audit log.
11. `Pelanggan, Umur Piutang & Laporan` (`bc554f4f2ca347578e593c6c9d4dea58`): Grafik aging piutang (0–30, 31–60, >60 hari), plafon kredit, tagih massal.
12. `Pengaturan Usaha, Staf & Etalase` (`67bcf9dac79f4f9eb2b1a7de6133bfd2`): Pengaturan tab, tarif PPN, editor etalase.
13. `Storefront Katalog Publik B2B` (`1a42fe1238fa46c4ba0ff813bef6d9ee`): Katalog publik cup sablon, gramatur, MOQ, tombol Request Quotation.
