# SPESIFIKASI DESAIN UI/UX & ARSITEKTUR LAYAR MOBILE APK (FLUTTER)

# PT INDOPACK LESTARI — MODERN BENTO & SOFT-PILL ENTERPRISE DESIGN SYSTEM (PRD v4.55.0+74)

| Metadata Dokumen | Keterangan Resmi |
| :--- | :--- |
| **Acuan Utama PRD** | `PRD_LENGKAP_INDOPACK_ERP.md` (Versi Sistem `4.55.0+74` · Rilis `29 November 2026`) |
| **Inspirasi Referensi Visual** | Sintesis 6 Referensi UI Modern (*Elera*, *Northstar Retail*, *Real Ads*, *CoreHR*, *SIT-BKI*, & *DailyFlutterUI*) yang diadaptasi penuh ke identitas **PT IndoPack Lestari** |
| **Bahasa Desain Resmi** | **Modern Bento & Soft-Pill Command UI** — Kanvas Warm Alabaster `#F6F6F4`, Kartu Bento Putih Membulat (`20dp–24dp`), Hairline Border `1px #EBEAE6`, *Cutout Card Notch*, *Stacked Wallet Cards*, *Pill Navigation*, & Aksen **IndoPack Crimson `#9B0B24`** + **Obsidian Charcoal `#18181B`** + **Safety Emerald `#0D8A4E`** |
| **Cakupan Layar Total** | **25 Paket Layar & Bottom Sheet Utama** (Lengkap untuk 4 Peran RBAC + Seluruh Hasil Audit Operasional Pabrik) |
| **Target Perangkat** | Mobile Android APK (`360dp`–`390dp` × `844dp`) & Responsive Tablet/Desktop Command Center (`>= 900dp`) |

---

## 1. BEDAH KOMPONEN DARI 6 REFERENSI GAMBAR → ADAPTASI PT INDOPACK LESTARI

Berdasarkan keenam gambar referensi yang dilampirkan, berikut adalah komponen-komponen utama yang diambil, disatukan, dan disesuaikan dengan warna resmi **PT IndoPack Lestari** untuk layar mobile APK (`390×844dp`):

1. **Kanvas Hangat & Kartu Bento Ber-Radius Besar (*Elera*, *Real Ads*, & *CoreHR*):**
   * Latar belakang layar menggunakan *Warm Alabaster* **`#F6F6F4`** (bukan abu-abu dingin yang kaku) sehingga kartu putih murni **`#FFFFFF`** dengan radius membulat **`20dp`–`24dp`** dan garis tepi halus **`1px solid #EBEAE6`** tampak mengambang lembut (*soft diffused shadow* `blurRadius: 16`, `offset: Offset(0, 6)`, `Color(0x0818181B)`).
2. **Sistem Kontras Tinggi *IndoPack Crimson + Obsidian Charcoal* (*Real Ads*, *Northstar*, & *CoreHR*):**
   * Mengganti warna oranye *Real Ads* / hijau terang *Elera* / ungu *DailyFlutterUI* menjadi palet resmi PT IndoPack Lestari:
     * **Primary Brand Crimson (`#9B0B24` & gradasi `#9B0B24 → #6B0718`):** Hero Card Utama, Highlight Metric Box, Tab Aktif Bottom Nav, & Tombol CTA Utama.
     * **Obsidian Charcoal (`#18181B`):** Tombol aksi sekunder kontras tinggi (`+ Baru`, `Catat Kas`), *Pill Active Switcher*, dan kartu kalender gelap opsional (seperti *April Patient Volume* di *Elera* atau *Total Income* di *Real Ads*).
     * **Safety Emerald (`#0D8A4E`, tint lembut `#ECFDF3`):** Status `Lunas`, `Selesai POD`, `Lolos QC`, `Pemasukan Kas`, & *badge tren positif* (`↗ +12,4%`).
     * **Warm Amber (`#D97706`, tint lembut `#FEF3C7`):** Banner peringatan tindakan (`Perlu ACC`, `Jatuh Tempo`, `COD Wajib Tagih`).
3. **Komponen Khas dari Tiap Referensi yang Diadopsi ke APK:**
   * **Dari *Real Ads*:** Kartu Hero dengan **2 Tombol Pill Sejajar** di dalamnya (`Input Data` & `Lihat Laporan`), **Grid Bento 2×2** di mana **1 kartu utama disorot penuh dengan warna aksen solid (`#9B0B24` Crimson)** sementara 3 kartu lainnya putih bersih, serta **Grafik Batang Bertumpuk (*Rounded Pill Bar Chart*)** berujung membulat `8dp` (**Crimson `#9B0B24`** di atas **Obsidian `#18181B`** atau **Emerald `#0D8A4E`**).
   * **Dari *DailyFlutterUI* (Mobile Wallet & Bottom Sheet):** **Kartu Rekening Bank Bertumpuk (*Stacked Bank Cards*)** untuk `BCA Andriansyah (Utama)`, `Mandiri`, dan `BRI` dengan **Cutout Notch di sudut kanan bawah** berisi tombol pill **`+ Catat Kas`**, serta **Bottom Sheet Bulat (`borderRadius: 28dp`)** dengan *drag handle* minimalis di atas untuk form `Catat Pembayaran`, `Catat Kas`, dan `Filter Scroll Picker`.
   * **Dari *Elera*:** **Baris KPI Horizontal Berikon Kotak Gelap (`38×38dp`, `borderRadius: 12`)** + badge tren kapsul hijau/merah (`+18%` / `-3%`), **Kalender Interaktif dengan Lingkaran Tanggal Aktif** (sorot lingkaran Crimson `#9B0B24` untuk tanggal terpilih dan titik indikator jadwal produksi), **Bubble / Donut Cluster** untuk proporsi kategori, serta **Panel *Staff Tasks & Authorizations*** dengan tombol aksi rapi di sisi kanan.
   * **Dari *Northstar Retail*:** **Kartu Briefing / Peringatan Pintar (`Needs You / Perlu Tindakan`)** lengkap dengan 3 angka ringkasan besar di kiri (`18 Invoice`, `3 ACC`, `14 SJ`), grafik *Area / Wave* mini, serta tombol persetujuan cepat (`Setujui` vs `Tolak`).
   * **Dari *CoreHR*:** **Segmented Progress Bar Multi-Warna** (batang horizontal membulat `10dp` yang terbagi menjadi 3 segmen proporsi: *Siap Jual Paket*, *Stok Body Saja*, & *Menipis*), **Ring Gauge / Donut Waktu Kerja & Target Shift**, serta baris daftar vertikal dengan indikator centang bulat di kanan.
   * **Dari *SIT-BKI*:** **3 Banner KPI Ringkas Berwarna** untuk ringkasan eksekutif & **Banner Peringatan Kuning Lembut** dengan tombol aksi langsung di sisi kanan (`Periksa Sekarang`).

---

## 2. DESIGN TOKENS, TIPOGRAFI & ATURAN BAKU APK

### A. Palet Warna Resmi PT IndoPack Lestari (*Modern Bento Edition*)

| Token Warna | Kode Hex | Fungsi Visual |
| :--- | :--- | :--- |
| `canvasAlabaster` | `#F6F6F4` | Latar belakang utama layar (*Warm Off-White Alabaster*) |
| `surfacePure` | `#FFFFFF` | Permukaan kartu Bento, input pill, dan Bottom Sheet |
| `surfaceSubtle` | `#F1F0EC` | Latar track segmented switcher & sub-kartu dalam Bento |
| `borderHairline` | `#EBEAE6` | Garis tepi halus `1px` pada kartu & pemisah daftar |
| `brandCrimson` | `#9B0B24` | Warna utama PT IndoPack Lestari (Hero Card, Active Pill, Primary CTA) |
| `crimsonDeep` | `#6B0718` | Gradasi gelap Hero Card Crimson |
| `obsidianInk` | `#18181B` | Teks judul utama, ikon kotak gelap (*Elera style*), & tombol sekunder hitam pekat |
| `safetyEmerald` | `#0D8A4E` | Pemasukan kas, status `Lunas` / `Selesai`, & tren positif (`#ECFDF3` tint) |
| `warmAmber` | `#D97706` | Peringatan jatuh tempo, `Menunggu ACC`, & `COD` (`#FEF3C7` tint) |
| `infoIndigo` | `#2563EB` | Status `Produksi Sablon` & `Dalam Pengiriman` (`#EFF6FF` tint) |
| `textMuted` | `#71717A` | Sub-judul, label metadata, & placeholder |

### B. Tipografi Standar & Bersih (Tanpa Monospace Kaku)
* **Judul & Angka KPI Utama:** `Plus Jakarta Sans` (`FontWeight.w700` / `w600`, `letterSpacing: -0.4`) dengan fitur `FontFeature.tabularFigures()` agar seluruh nominal `Rp`, kuantitas `pcs`, dan tanggal sejajar lurus secara vertikal tanpa memakai font monospace.
* **Label & Deskripsi:** `Inter` (`FontWeight.w500` / `w400`).
* **Format Data Mutlak:** Tanggal wajib **`DD-MM-YYYY`** (contoh: `30-11-2026`), **0 teks terpotong (`...`)** pada layar `360dp`–`390dp`, **0 emoji pada tombol**, **0 data dummy**, & **wajib memakai Logo Bulat Resmi PT IndoPack Lestari** (`assets/images/logo_indopack.png`) serta logo bank/ekspedisi resmi.

### C. Katalog Komponen Utama (*IndoPack Bento UI Kit*)
1. **`IndoPackBentoCard`:** Container `#FFFFFF`, `BorderRadius.circular(22)`, `Border.all(color: Color(0xFFEBEAE6), width: 1)`, bayangan lembut `BoxShadow(color: Color(0x0818181B), blurRadius: 16, offset: Offset(0, 6))`.
2. **`IndoPackHeroCutoutCard` (Adaptasi *DailyFlutterUI* + *Real Ads*):** Kartu utama bergradasi `#9B0B24 → #6B0718` (`BorderRadius.circular(24)`) dengan lekukan **Cutout Notch** di sudut kanan bawah untuk menempatkan tombol pill putih/hitam (`+ Buat Invoice` / `+ Catat Kas`), serta 3 angka metrik bersih di bagian bawah.
3. **`IndoPackStackedBankWallet` (Adaptasi *DailyFlutterUI*):** Tumpukan kartu rekening bank perusahaan (`BCA Andriansyah (Utama)`, `Mandiri`, `BRI`, `Kas Tunai`) dengan logo bank resmi, 4 digit terakhir rekening, saldo aktual `Rp`, dan tombol cutout **`+ Catat Kas`**.
4. **`IndoPackPillSwitcher` & `IndoPackScrollPicker` (Adaptasi *Real Ads* & *CoreHR*):**
   * *Pill Switcher:* Kapsul track `#EFECE6` (`height: 44dp`, `BorderRadius.circular(22)`) dengan tab aktif kapsul `#18181B` atau `#9B0B24` berteks putih.
   * *Scroll Picker:* Dropdown pill (`height: 44dp`, `#FFFFFF`, `BorderRadius.circular(14)`, `border: 1px #E4E4E7`) yang membuka **Bottom Sheet Bulat (`borderRadius: 28dp`)** berisi daftar gulir vertikal (`max-height: 280dp`, search bar, scrollbar halus, & tombol `+ Tambah / Hapus Opsi`) — **0 filter chip horizontal yang terpotong**.
5. **`IndoPackRoundedPillBarChart` (Adaptasi *Real Ads*):** Grafik batang vertikal dengan kapsul membulat penuh (`BorderRadius.circular(8)`) yang membandingkan **Pemasukan (`#0D8A4E` atau `#9B0B24`)** dan **Pengeluaran (`#18181B` Obsidian)** per hari/bulan.
6. **`IndoPackSegmentedBar` (Adaptasi *CoreHR*):** Batang horizontal tinggi `18dp` (`BorderRadius.circular(9)`) dengan 3 segmen warna solid (`#9B0B24` Crimson, `#18181B` Obsidian, `#D4D4D8` Mist) untuk visualisasi proporsi stok & status produksi.
7. **`IndoPackFloatingPillNav` (Adaptasi *Real Ads* & *CoreHR*):** Navigasi bawah kapsul mengambang (`height: 64dp`, `#FFFFFF`, `BorderRadius.circular(32)`, border `1px #EBEAE6`, shadow lembut) berisi **5 Tab Owner/Admin** (`Beranda`, `Penjualan`, `Produksi`, `Gudang`, `Lainnya`) dengan tab aktif berbentuk kapsul **`#9B0B24` / `#18181B`** berteks & ikon putih — **0 Hamburger Drawer**.

---

## 3. ARSITEKTUR NAVIGASI 4 PERAN RBAC (TERISOLASI KETAT)

| Peran Pengguna | Navigasi Bawah (*Floating Pill Nav*) | Batasan & Isolasi Data |
| :--- | :--- | :--- |
| **1. Owner** | **5 Tab:** `Beranda` · `Penjualan` · `Produksi` · `Gudang` · `Lainnya` | Akses penuh 100% + Otorisasi `Tanpa DP`, `Kunci Periode (PIN)`, `Impor Saldo Awal`, & `Manajemen Staf`. |
| **2. Admin Operasional** | **5 Tab:** `Beranda` · `Penjualan` · `Produksi` · `Gudang` · `Lainnya` | Operasional penuh; nomor WA customer ter-masking (`0812-****-8891`); menu khusus Owner disembunyikan. |
| **3. Operator Pabrik & QC (Zona A)** | **3 Tab Terisolasi:** `Tugas Saya` · `Papan Produksi` · `Gudang & Terima PO` | **0 nominal `Rp`**, **0 kontak customer**, **0 AI Agent**, & **Blind QC PO** (qty pesan disembunyikan). |
| **4. Driver / Kurir Logistik (Zona C)** | **3 Tab Terisolasi:** `Surat Jalan` · `Rute Hari Ini` · `Serah Terima POD` | **0 pembukuan internal**; wajib foto bukti tiba POD + tanda tangan digital + konfirmasi setoran COD terkunci. |

---

## 4. SPESIFIKASI LENGKAP 25 PAKET LAYAR & MODAL APK

### MODUL A: AUTENTIKASI, PROFIL & BERANDA COMMAND CENTER

#### Layar #01: `LoginScreen` (`01_Login_APK`)
* **Layout:** Kanvas `#F6F6F4`, kartu login putih `IndoPackBentoCard` (`borderRadius: 28`) di tengah layar.
* **Komponen:** **Logo Bulat Resmi PT IndoPack Lestari** (`assets/images/logo_indopack.png`, `76×76dp`, *full-bleed*), judul `"PT IndoPack Lestari"`, sub-judul `"Sistem Operasional Pabrik & ERP"`, input pill `Email / Username` & `Kata Sandi` (ikon mata), Cloudflare Turnstile (Web), & tombol kapsul lebar penuh **`Masuk ke Sistem`** (`#9B0B24`, tinggi `50dp`).

#### Layar #02: `ProfilStafScreen` (`02_Profil_Staf_dan_Audit_Trail` — Akses dari Avatar Top App Bar Semua Peran)
* **Komponen:** Kartu identitas staf aktual dari VPS (Foto/Avatar, Nama Staf, ID Staf, Pill Peran `Owner` / `Admin` / `Operator` / `Driver`, & Mesin/Armada tugas), form **`Ubah Kata Sandi / PIN Otorisasi`**, daftar 10 jejak audit terakhir akun ini, & tombol pill **`Keluar dari Akun`** (`#FEF2F2` teks `#9B0B24`).

#### Layar #03: `DashboardScreen` (`03_Beranda_Command_Center` — Tab 1 Owner & Admin)
* **Top App Bar (`height: 64dp`):**
  * Kiri: **Logo Bulat Resmi PT IndoPack Lestari (`40×40dp`, full-bleed)** + sapaan 2 baris gaya *Northstar/Real Ads*: `"Selamat Pagi, [Nama Staf]"` (`16sp` Bold `#18181B`) & `"PT IndoPack Lestari · [Peran] · DD-MM-YYYY"` (`12sp` `#71717A`).
  * Kanan: Tombol ikon bulat (`40×40dp`, `#FFFFFF`, border `1px #EBEAE6`) untuk **Lonceng Notifikasi** (badge merah `#9B0B24`) & **Avatar Profil Staf**.
* **Baris Pemilih Periode (`IndoPackScrollPicker`):** Pill dropdown bersih **`Periode: Bulan Ini (Nov 2026) ▾`** (`Hari Ini`, `Minggu Ini`, `Bulan Ini`, `Tahun Ini`, `Semua Waktu`).
* **Hero Card Crimson Utama (`IndoPackHeroCutoutCard` — Gradasi `#9B0B24 → #6B0718`, `borderRadius: 24`):**
  * Label atas `"Ekuitas Bersih Usaha"` + pill badge putih transparan **`↗ +12,4%`**.
  * Angka Utama: **`Rp ...`** (`28sp` `Plus Jakarta Sans` Bold putih, `FittedBox` 1 baris utuh) + sub-teks `"Kas + Piutang + Stok − Hutang · Per DD-MM-YYYY"`.
  * **3 Angka Metrik Bawah (Gaya *Northstar Briefing*):** **`Total Invoice`** | **`Belum Lunas`** | **`Surat Jalan`** (tanpa tombol navigasi modul duplikat).
* **2 Kartu Putih `Pemasukan` & `Pengeluaran` (`Row` 2 Kolom `50% : 50%` Tepat di Bawah Hero Card):**
  * **Kartu Kiri (`#FFFFFF`, `borderRadius: 20`):** Ikon kotak bulat lembut `#ECFDF3` + label **`Pemasukan`**, nominal **`+Rp ...`** warna **Safety Emerald `#0D8A4E`** (`16sp` Bold, 1 baris utuh) → tap buka `CashflowScreen` (Masuk).
  * **Kartu Kanan (`#FFFFFF`, `borderRadius: 20`):** Ikon kotak bulat lembut `#FEF2F2` + label **`Pengeluaran`**, nominal **`-Rp ...`** warna **Deep Crimson `#9B0B24`** (`16sp` Bold, 1 baris utuh) → tap buka `CashflowScreen` (Keluar).
* **Kartu Peringatan & Otorisasi (*Needs You / Staff Tasks* gaya *Northstar* & *Elera*):**
  * Strip ringkas `#FEF3C7` (`borderRadius: 16`, `height: 48dp`): Ikon peringatan + **`N Perlu Tindakan: ACC Tanpa DP, Opname, Jatuh Tempo`** + tombol pill gelap **`Periksa`** → membuka Bottom Sheet Pusat Tindakan.
* **Grid Bento KPI 2×2 (Gaya *Real Ads* — 1 Kartu Sorotan Crimson + 3 Kartu Putih):**
  * **Kartu 1 (Sorotan Solid `#9B0B24`, teks putih):** **`Total Omzet`** (`Rp ...` + pill jumlah `INV`).
  * **Kartu 2 (`#FFFFFF`):** **`Total Piutang`** + pill amber `Belum Lunas`.
  * **Kartu 3 (`#FFFFFF`):** **`Total Hutang`** + pill netral `PO Aktif`.
  * **Kartu 4 (`#FFFFFF`):** **`Nilai Stok FIFO`** + pill peringatan `SKU Menipis`.
* **Kartu Tumpukan Rekening Bank (`IndoPackStackedBankWallet` — Gaya *DailyFlutterUI*):**
  * Menampilkan kartu rekening utama **`BCA Andriansyah (Utama)`** di depan kartu `Mandiri` & `BRI` dengan logo bank resmi, total saldo kas likuid, dan lekukan *cutout notch* tombol pill **`+ Catat Kas`** (`#18181B`).
* **Kartu Grafik Batang Kapsul & Donat Kategori Cashflow:**
  * **`IndoPackRoundedPillBarChart` (Gaya *Real Ads*):** Grafik batang kapsul membulat membandingkan **Pemasukan (`#0D8A4E`)** vs **Pengeluaran (`#18181B`)**.
  * **Donat Kategori Cashflow:** Cincin donat halus dengan total pengeluaran di tengah + legenda kategori (`Bahan Baku`, `Tinta & Screen`, `Gaji & Operasional`, `Ongkir`).

### MODUL B: PENJUALAN, INVOICE, CUSTOMER & PROSPEK

#### Layar #04: `InvoicesScreen` (`06_Daftar_Invoice_Penjualan` — Tab 2 Owner & Admin)
* **Header:** Judul `"Penjualan & Invoice"` + 2 tombol ikon bulat (`Data Customer` & `Penawaran`).
* **Search & Filter (`IndoPackPillSwitcher` + `IndoPackScrollPicker`):**
  * Input pill `"Cari No. Invoice, Customer, atau SKU..."`.
  * Switcher kapsul: **`Aktif`** (invoice berjalan proses produksi, kirim, atau bayar) vs **`Selesai`** (barang sudah terkirim/POD **dan** pembayaran lunas 100%).
  * **2 Dropdown `IndoPackScrollPicker` Sejajar (`50% : 50%`):** **`[ Tahap: Semua ▾ ]`** (`Semua Tahap`, `Menunggu ACC`, `Produksi Sablon`, `Siap Kirim`, `Dalam Pengiriman`, `Terkirim (POD)`) & **`[ Bayar: Semua ▾ ]`** (`Semua Pembayaran`, `Menunggu DP`, `Sudah DP (Cicilan)`, `Lunas 100%`, `Lewat Jatuh Tempo`, `Bebas DP`).
* **Kartu Invoice Bersih (4 Baris Lapang, Tanpa Nested Box & Tanpa Garis Biru Kirim):**
  * **Baris 1:** Kode `INV/IPL/...` + ikon salin kecil di kiri; 1 pill status warna semantik di kanan (`Produksi Sablon` biru, `Menunggu ACC` amber, `Lunas` hijau).
  * **Baris 2:** Nama Customer bold (`15sp` `#18181B`) + maksimal 1 badge aturan (`Bebas DP` / `COD`), diikuti 1 baris metadata `"Cup PET 16oz + Flat Lid · 5.000 pcs · Tempo 12-12-2026"`.
  * **Baris 3:** Indikator progres pembayaran tunggal (`Pembayaran: Slot 1/3` + bar tipis `#0D8A4E` 100% lebar).
  * **Baris 4 (Footer pemisah halus `1px #F1F0EC`):** Kiri `Total Rp ...` | Kanan **`Sisa Rp ...`** (`#9B0B24` Bold, atau **`Lunas`** hijau).
* **Sticky Bottom CTA:** Tombol kapsul **`+ Buat Invoice Baru`** (`#9B0B24`, lebar penuh, `borderRadius: 16`).

#### Layar #05: `BuatInvoiceScreen` (`07_Buat_Invoice_Terpadu` — Murni Tagihan, Tanpa Surat Jalan/Ekspedisi)
* **Aturan Alur Bisnis:** **Tanpa bagian Ekspedisi / Kurir / Surat Jalan** (pengiriman & ongkir dikelola di `Detail Invoice` / `Surat Jalan` setelah barang siap kirim).
* **Kartu 1 — Customer, Deadline (`DL`) & Tanpa DP:**
  * **`IndoPackScrollPicker`: `[ Pilih Customer Mitra ▾ ]`** (modal gulir vertikal + search + **`+ Customer Baru Cepat`**).
  * Alamat kirim + indikator bar **Plafon Kredit**.
  * **Input `Deadline Target Selesai (DL)`:** Pemilih tanggal **`DD-MM-YYYY`** + 3 tombol pill cepat **`+3 Hari`**, **`+7 Hari`**, **`+14 Hari`**.
  * Toggle **`Ajukan Produksi Tanpa DP (Perlu ACC Owner)`** (atau badge hijau `"Customer Bebas DP"`).
* **Kartu 2 — Paket Item Bundling 2-Kolom (`Body | Tutup`) & Sablon:**
  * Header `"Item Pesanan"` + tombol pill **`+ Tambah Item SKU`**.
  * Grid 2 Kolom Sejajar (**`Body Cup`** di kiri | **`Tutup / Lid`** di kanan) dengan stepper `− [ Qty ] +` & `Harga / pcs (Rp)` (auto `Harga Kontrak` jika ada).
  * Switcher kapsul **`Sablon Custom`** vs **`Cup Polos (Bypass Siap Kirim)`**.
  * Jika **`Sablon Custom`**: pemilih **`1–4 Warna`**, **`IndoPackScrollPicker` Warna Tinta Sablon** (`[ Pilih Warna Tinta (N dipilih) ▾ ]` membuka Bottom Sheet daftar gulir vertikal berisi bulatan warna nyata `20×20dp` + nama tinta + tombol **`+ Tambah Warna Baru`**), deretan bulatan warna terpilih, input **`Biaya Screen / Film (Rp)`**, & tombol **`Upload Desain Sablon (Opsional)`**.
* **Kartu 3 — Ringkasan Tagihan & Pajak:** Input `Diskon (Rp)`, toggle `Gunakan PPN 11%`, rincian `Subtotal`, `Biaya Screen`, `PPN 11%`, **`Total Tagihan Invoice (Rp)`**, & `Catatan Produksi/Invoice`.
* **Kartu 4 — Pembayaran Awal / DP (`Slot 1`) & Bukti Transfer:**
  * Pill cepat: **`Tanpa DP (Rp 0)`** · **`DP 30%`** · **`DP 50%`** · **`Lunas 100%`** · **`Manual`**.
  * Input **`Nominal Bayar Sekarang (Rp)`**, **`IndoPackScrollPicker` Bank Penerima** (berlogo `36dp`: `BCA Andriansyah (Utama)`, `Mandiri`, `BRI`, `BNI`, `QRIS`, `Kas Tunai`), dropzone **`+ Upload Bukti Transfer (Opsional)`**, & kalkulasi otomatis **`Sisa Tagihan Setelah DP: Rp ...`**.
* **Sticky Bottom Bar:** **`Simpan Draft`** (`35%`, outline pill) & **`Terbitkan Invoice`** (`65%`, `#9B0B24` pill).

#### Layar #06: `OrderDetailScreen` (`08_Detail_Invoice_dan_3Slot_Pembayaran`)
* **Komponen:** No. `INV/IPL/...` (ikon salin), tombol **`PDF Invoice`** & **`Kirim WA`**, Stepper 6-tahap (`Draft` → `ACC / DP` → `Produksi Sablon` → `Siap Kirim` → `Dikirim (SJ)` → `Selesai / Lunas`), banner ACC Tanpa DP (khusus Owner: `Tolak` vs `ACC Tanpa DP`), rincian item bundling 2-kolom `Body | Tutup` + warna sablon, ringkasan `Grand Total`, `Sudah Dibayar`, & `Sisa Piutang`.
* **Kartu `Ledger Pembayaran 3-Slot`:** Menampilkan **`Slot 1 (DP)`**, **`Slot 2 (Termin)`**, & **`Slot 3 (Pelunasan)`** berlogo bank `36dp`, nominal `Rp`, tanggal `DD-MM-YYYY`, & tombol **`Lihat Bukti`** atau **`+ Unggah Bukti (Opsional)`**, plus **Otorisasi Khusus Owner (Opsi B)** jika 3 slot penuh namun sisa belum lunas.
* **Riwayat Surat Jalan (Pengiriman Parsial Multi-SJ) & Berkas PO Customer:** Daftar SJ terkait (`Terkirim X pcs / Sisa Y pcs`) + tombol **`+ Unggah File PO Customer`**.
* **Sticky Bottom Bar:** **`+ Catat Bayar`** (`#0D8A4E`) & **`+ Surat Jalan`** (`#9B0B24`).

#### Layar #07: `CustomersScreen` & `CustomerDetailScreen` (`04` & `26`)
* **`CustomersScreen`:** Judul ringkas **`Data Customer`** (**0 ellipsis**), 1 tombol tunggal **`+ Customer`** (`#9B0B24`), **3 kartu KPI sejajar** (`Total Mitra`, `Kontrak SKU`, `Bebas DP`), Search, **`IndoPackScrollPicker` Filter Mitra**, masking nomor WA (`0812-****-8891` untuk `Admin`, utuh untuk `Owner`), bar Plafon Kredit, & 2 tombol kartu **`Detail & Kontrak`** + **`Repeat Order`**.
* **`CustomerDetailScreen`:** Profil & kontak, daftar alamat kirim (`+ Tambah Alamat`), toggle `Boleh Tanpa DP` (Owner-only), **3 kartu finansial (`Total Belanja`, `Jumlah Order`, `Sisa Piutang`)**, kartu **`Daftar Harga Kontrak per SKU`** (`+ Atur Harga Kontrak`), kartu **`Status Screen Sablon Milik Customer`**, kartu **`Riwayat Seluruh Invoice & Pembayaran`**, & sticky **`1-Klik Repeat Order`**.

#### Layar #08: `PenawaranScreen` (`05_Penawaran_Harga_Quotation`) & `ProspekScreen` (`37_Prospek_B2B`)
* Filter `IndoPackScrollPicker`, pratinjau PDF penawaran resmi berlogo IndoPack, tombol **`Konversi Jadi Invoice`**, pipeline prospek B2B dengan pengingat follow-up WA `DD-MM-YYYY`, & tombol **`Jadikan Customer`**.

### MODUL C: PRODUKSI SABLON ROTARY, KALENDER NOTE & LAPORAN OPERATOR

#### Layar #09: `ProduksiScreen`, `TugasDetailScreen` & `BottomSheet Laporan Operator + Downtime` (`09`, `69`, `30`, `53`)
* **`ProduksiScreen`:** 3 kartu KPI (`WO Aktif`, `Sisa Sablon`, `Selesai Hari Ini`), tombol menuju **`Screen & Rak Cetakan (#53)`**, **1 tombol tunggal `+ Jadwal Manual`** (**tanpa tombol dobel `+ Buat Work Order`**), **Kalender Interaktif Gaya *Elera*** (lingkaran tanggal aktif `#9B0B24` + titik jadwal) + kotak **`Note Jadwal Harian` editable** + tombol pill **`Salin Note WA`** (`#0D8A4E`), filter mesin **`IndoPackScrollPicker`**, switcher `Antrean WO` | `Stok Sisa Sablon` | `Riwayat Selesai`, & kartu WO dengan bulatan warna tinta + progress bar QC (`Lolos` vs `Reject`).
* **`TugasDetailScreen` (`#69`):** Spesifikasi tinta & lokasi rak screen, riwayat laporan shift, pemakaian bahan baku (`+ Catat Pemakaian Bahan`), & sticky **`Lapor Hasil / Kendala`**.
* **Bottom Sheet Laporan Operator (`#30` — Zona A Bebas `Rp`):** **0 nominal `Rp`**, `Jam Mulai–Selesai`, `Qty Jadi`, `Reject QC`, `Sisa Cup Polos`, **4 tombol pill downtime (`+5`, `+15`, `+30`, `+60 Mnt`)** + auto-geser antrean berikutnya, & dropzone **Foto Hasil Cetak Wajib**.

### MODUL D: GUDANG STOK FIFO, 4 LAPIS HARGA, DIMENSI DUS, PO & SURAT JALAN

#### Layar #10: `StokScreen`, `ProdukDetailScreen` & `StokOpnameScreen` (`11`, `12`, `33`)
* **`StokScreen` (`#11`):** 1 Hero Card `Total Nilai Stok FIFO` lebar penuh + 2 sub-kartu sejajar (`Stok Body Cup` & `Stok Tutup / Lid`), **Diagram Donat & Cluster Proyeksi Kategori** (`Nilai Rp` vs `Qty pcs`) + **`IndoPackSegmentedBar` Pasangan Stok (`Siap Jual Paket Lengkap` vs `Body Tanpa Tutup` vs `Stok Menipis`)**, Search, **2 `IndoPackScrollPicker` sejajar (`[ Kategori ▾ ] | [ Material ▾ ]`)**, & kartu SKU berfoto `48dp` + lokasi rak.
* **`ProdukDetailScreen` (`#33`):** Foto `80×80dp`, Kode SKU (ikon salin), lokasi rak, **4 Lapis Harga (`1. Harga Akrual / Beli Terakhir`, `2. Harga Modal FIFO Aktif`, `3. HPP Produksi Sablon`, `4. Harga Jual Standar + % Margin`)**, tombol **`Kalkulator HPP / BOM`**, daftar **Layer Batch FIFO Aktif**, editor inline **Dimensi Dus (`Isi/Dus`, `P×L×T`, `m³`, volumetrik `/4.000` & `/6.000`)**, & riwayat mutasi `IN/OUT`.
* **`StokOpnameScreen` (`#12`):** Stepper hitung fisik, kalkulasi selisih otomatis, Scan QR, & berita acara penyesuaian stok.

#### Layar #11: `KalkulatorHppBomScreen` & `MasterListHargaScreen` (`39`)
* Simulasi komponen biaya per pcs (`Modal Cup FIFO` + `Modal Tutup FIFO` + `Tinta & Solvent` + `Overhead & Tenaga Kerja` + `Packing Kardus` = `Total HPP`), simulasi `% Margin` / `Harga Jual`, tombol **`Terapkan ke Harga Kontrak Customer`**, & `MasterListHargaScreen` dengan modal **`Ubah Harga Massal`**.

#### Layar #12: `RestockScreen`, `PODetailScreen`, `TerimaBarangScreen` & `SuppliersScreen` (`13`, `40`, `54`, `68`)
* Kartu **List PO (`#13`)** & **Detail PO (`#40`)** dilengkapi linimasa **3-Way Matching** dan tombol langsung **`+ Upload SJ / Faktur Supplier`** untuk mencocokkan fisik & tagihan supplier.
* **`TerimaBarangScreen` (`#68`):** Mendukung penerimaan parsial, **Blind QC untuk Operator** (menyembunyikan qty pesan & nominal `Rp`), stepper `Qty Bagus` & `Qty Reject`, input `Ongkir Pabrik (Rp)` (dibagi ke modal FIFO), & foto bukti tiba wajib.

#### Layar #13: `SuratJalanListScreen`, `DetailSuratJalanScreen` & `ModalBuatSJParsial` (`14`, `42`, `43`, `76`)
* Filter `IndoPackScrollPicker` Status SJ, kartu SJ dengan **Ekspedisi Berlogo `36dp`**, No. Resi (ikon salin), badge amber **`COD Wajib Tagih Rp ...`**, grid **`Total Dus` | `Berat Aktual (kg)` | `Volume (m³)` | `Volumetrik (/4.000 & /6.000)`**, modal **`Compare Ongkir & Volumetrik`**, QR Code SJ, linimasa tracking 4-langkah, pratinjau **Tanda Tangan Digital Penerima** & **Foto Bukti POD**, status setoran COD, & pengiriman parsial Multi-SJ.

### MODUL E: KEUANGAN, PAJAK, SDM, HUB LAINNYA, KUNCI PERIODE, AI AGENT & PERAN KHUSUS

#### Layar #14: `CashflowScreen`, `DetailMutasiScreen` & `BebanRutinScreen` (`17`, `25`, `39`)
* **Aturan Akuntansi Mutlak:** **`Saldo Awal` masuk ke `Total Pemasukan`** agar klop 100% dengan `Total Saldo Bank`.
* **`IndoPackStackedBankWallet`** rekening berlogo `36dp`, kartu `Total Pemasukan` & `Total Pengeluaran`, Diagram Donat kategori kas, **2 `IndoPackScrollPicker` sejajar (`[ Rekening ▾ ] | [ Kategori ▾ ]`)**, daftar mutasi harian, modal **`+ Catat Kas`** (kategori `IndoPackScrollPicker` dengan `+ Tambah / Hapus` & saran otomatis), **`DetailMutasiScreen`** yang menampilkan **rincian barang/item apa saja yang dibeli** + foto bukti struk, & **`BebanRutinScreen`** (`PLN`, `Sewa`, `Solar`, `Servis Mesin`).

#### Layar #15: `RekonsiliasiBankScreen` (`71`) & `PengaturanRekeningUtamaScreen` (`72`)
* Impor mutasi rekening koran CSV/Excel, pencocokan otomatis & manual ke Invoice/Kas, pengaturan rekening bank berlogo `36dp`, & penetapan **`Rekening Utama Invoice` (`is_primary`)**.

#### Layar #16: `HutangPiutangScreen` & `DetailHutangPiutangScreen` (`18`)
* Switcher 3 Tab (`Piutang Customer` | `Hutang Supplier` | `Pajak & PPN 11%`), Diagram Donat Aging Piutang (`0–30`, `31–60`, `>60 hari`), filter `IndoPackScrollPicker`, & layar **`DetailHutangPiutangScreen`** yang menampilkan **rincian lengkap barang/item yang dibeli atau dipesan** + **pratinjau & tombol `+ Unggah File PO / Surat Jalan / Faktur Supplier`**.

#### Layar #17: `GajiScreen` & `MasterKaryawanKasbonScreen` (`19`, `73`)
* Filter periode bulan (`IndoPackScrollPicker`), kartu karyawan dengan kalkulasi `Gaji Pokok + Lembur − Potongan Kasbon = Take-Home Pay`, buku mutasi pinjaman/cicilan kasbon, tombol **`Kirim Slip WA`** (`#0D8A4E`), & **`Bayar Gaji`** (`#9B0B24`).

#### Layar #18: `HubLainnyaScreen` (`16` — Tab 5 Owner & Admin)
* Kartu profil staf (`#02`), kartu sorotan Crimson **`Asisten Administrasi (AI Agent)`** (`#21`), & **3 Grup Menu Bento 2-Kolom** (`Keuangan & Akuntansi`, `Mitra, Pengadaan & Logistik`, & `SDM, Ekspor & Kontrol Owner` — menyembunyikan menu `Owner-Only` dari `Admin`), serta tombol **`Keluar dari Akun`**.

#### Layar #19: `LaporanKeuanganScreen` (`Laba Rugi`, `Neraca`, & `Jurnal Umum`)
* Switcher `Laba Rugi` | `Neraca` | `Jurnal Umum`, grafik waterfall Laba Rugi dengan drill-down akun, indikator **`Neraca Seimbang`**, & filter Jurnal Umum.

#### Layar #20: `KunciPeriodeDanEksporScreen` (`20`) & `ManajemenStafRBACScreen` (`74` — Owner Only)
* Kartu putih bersih (`borderRadius: 22`, **0 blok hitam**), checklist pra-kunci 4/4 klop + **`Kunci Periode (PIN Owner)`**, pusat unduh **7 PDF Resmi & 10 Excel (`.xlsx`)**, & manajemen akun staf 4 peran RBAC dengan proteksi anti-self-lockout sesama `Owner`.

#### Layar #21: `ImporSaldoAwalScreen` (`48`) & `BackupRestoreScreen` (`49` — Owner Only)
* Impor template Excel Saldo Awal IndoPack (memasukkan Saldo Awal Kas ke `Total Pemasukan`), unduh backup `.ZIP`, & restore terproteksi `PIN Owner`.

#### Layar #22: `AsistenAdminAIScreen` (`21` — Zona B Only, Zero Simbol Bintang `*`)
* Terisolasi 100% dari `Operator` & `Driver`; parser membersihkan **100% simbol bintang Markdown (`*` / `**`)** menjadi tipografi bold/bullet titik bersih; dilengkapi quick prompt pills, kartu aksi interaktif, & *Approval Gate*.

#### Layar #23: `BerandaOperatorZonaAScreen` (`10` — Strict 3-Tab Bebas `Rp`)
* **0 nominal `Rp`**, **0 kontak customer**, **0 AI Agent**, & **3 Tab Footer**: `Tugas Saya` (ring gauge target shift gaya *CoreHR* + `Lapor Hasil/Kendala`), `Papan Produksi`, & `Gudang & Terima PO` (`Blind QC`).

#### Layar #24: `BerandaDriverZonaCScreen` (`15` — Strict 3-Tab Logistik)
* **0 pembukuan internal**, & **3 Tab Footer**: `Surat Jalan`, `Rute Hari Ini` (Google Maps + badge amber `Wajib Tagih COD Rp ...`), & `Serah Terima POD` (**Kanvas Tanda Tangan Digital Penerima** + **Foto Bukti Barang Tiba Wajib** + **Konfirmasi Setoran Tunai COD Terkunci**).

#### Layar #25: `KomponenGlobalPenutup` (`Empty/Error State`, `Scan QR Universal`, & `ModernDatePicker Indonesia`)
* **Global Empty & Error State:** Kartu putih bersih + `+ Buat Data Pertama` saat kosong, banner amber lembut + `Coba Lagi` saat offline (**0 data dummy**).
* **Modal Scan QR Universal:** Bingkai kamera `#9B0B24`, tombol `Senter / Flash`, & input kode QR manual.
* **Kalender Bahasa Indonesia (`ModernDatePicker`):** Format `DD-MM-YYYY` (`Sen`–`Min`) + pintasan `Hari Ini`, `+3 Hari`, `+7 Hari`, `+14 Hari`, `+30 Hari`.

---

## 5. MASTER PROMPT SIAP SALIN UNTUK GOOGLE STITCH & CODEX (MODERN BENTO EDITION)

```text
IMPLEMENTASI TOTAL DESAIN MODERN BENTO & SOFT-PILL COMMAND UI PADA APK FLUTTER PT INDOPACK LESTARI (390×844dp · BAHASA INDONESIA · PRD v4.55.0+74):

Bangun ulang tampilan UI/UX APK PT IndoPack Lestari menggunakan bahasa desain **Modern Bento & Soft-Pill Enterprise** (terinspirasi dari komponen Elera, Northstar Retail, Real Ads, CoreHR, SIT-BKI, & DailyFlutterUI) yang disesuaikan sepenuhnya ke identitas warna PT IndoPack Lestari:

1. **Token Visual & Komponen Bento Modern:**
   - **Kanvas & Permukaan:** Kanvas hangat `#F6F6F4` (*Warm Alabaster*), seluruh kartu Bento berlatar `#FFFFFF` dengan sudut membulat besar **`20dp`–`24dp`**, garis tepi halus **`1px solid #EBEAE6`**, dan bayangan lembut (`blurRadius: 16`, `offset: Offset(0, 6)`, `Color(0x0818181B)`).
   - **Palet PT IndoPack Lestari:** Brand Crimson `#9B0B24` (gradasi `#9B0B24 → #6B0718` untuk Hero Card & sorotan KPI utama), Obsidian Charcoal `#18181B` (tombol aksi kontras & batang pengeluaran), Safety Emerald `#0D8A4E` (Pemasukan, Lunas, Selesai), & Warm Amber `#D97706` (Perlu Tindakan, Menunggu ACC, COD).
   - **Tipografi Bersih (Tanpa Monospace):** `Plus Jakarta Sans` (`tabularFigures()`) & `Inter`; format tanggal **`DD-MM-YYYY`**; **0 teks terpotong (`...`)**; **wajib memakai Logo Bulat Resmi PT IndoPack Lestari** (`assets/images/logo_indopack.png`) & logo bank/ekspedisi resmi.

2. **Komponen Khas Hasil Sintesis Referensi:**
   - **Hero Card & Stacked Bank Wallet (*Cutout Notch*):** Kartu Ekuitas Bersih Crimson (`#9B0B24`) dengan 3 metrik (`Total Invoice`, `Belum Lunas`, `Surat Jalan`), 2 kartu putih sejajar `Pemasukan` (hijau) & `Pengeluaran` (merah) di bawahnya, serta tumpukan kartu rekening bank (`BCA Andriansyah`, `Mandiri`, `BRI`) dengan lekukan *cutout notch* tombol **`+ Catat Kas`**.
   - **Grid Bento 2×2 & Grafik Kapsul:** 1 kartu KPI utama bersorot Crimson `#9B0B24` + 3 kartu putih, grafik batang kapsul membulat (`Rounded Pill Bar Chart`), *Segmented Progress Bar* 3 segmen proporsi stok, & kalender interaktif dengan lingkaran tanggal aktif `#9B0B24`.
   - **Filter & Navigasi:** 100% filter memakai **`IndoPackScrollPicker`** (dropdown pill `44dp` + Bottom Sheet daftar gulir vertikal `borderRadius: 28dp` — **0 filter chip horizontal yang terpotong**), dan **Floating Pill Bottom Navigation Bar** (`5 Tab` Owner/Admin; `3 Tab` Operator bebas `Rp`; `3 Tab` Driver).
   - **100% Data Riil Backend VPS (0 data dummy)** & jalankan `flutter analyze --no-pub` hingga **0 error**.
```