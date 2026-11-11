# Tugas agy — Desain ulang UI semua layar (FigCraft) + dashboard admin web

Dari: Claude Code (evaluator). Kerjakan SESUDAH batch 2 lulus evaluasi. Ikuti `.agents/rules/indopack-standar-agy.md`.
Tahap ini = DESAIN di Figma lewat MCP `figcraft`. JANGAN mengubah kode Flutter atau web di tahap ini.

## Maksud owner
1. SEMUA layar app didesain ulang, bukan hanya 12. Daftar diambil dari app sekarang: `lib/ui/routes.dart` (±84 rute),
   37 file `lib/ui/screens/`, plus sheet/bottom-sheet penting.
2. Isi tiap layar SAMA dengan fitur dan data yang ada: tidak kurang (jangan hapus tombol/isian/info) dan tidak lebih
   (jangan tambah fitur, angka, grafik, menu, hiasan yang tidak ada di sistem). Tanpa aksesoris, tanpa overengineering.
3. **Acuan gaya utama = `indopack-fig.fig`** (owner sebelumnya menyuruh Pine Ledger mengikuti gaya file ini; Pine Ledger
   baru menghasilkan 12 layar). Pakai Pine Ledger sebagai contoh penerapan gaya itu, lalu teruskan gaya yang SAMA ke semua
   layar lain. Kalau Pine Ledger dan `indopack-fig.fig` berbeda, ikuti `indopack-fig.fig`. Rasa visual tambahan dari 3 gambar referensi; warna disesuaikan ke merek Indopack (merah
   ApexRed #B61722 + palet Pine Ledger). Label menu tetap nama lama: Invoices, Cashflow, Restock, Hutang Piutang.
4. Tambah desain **dashboard admin web** (sekarang web hanya pengaturan katalog). Isinya data dan fitur yang SUDAH ada di
   app (Beranda/Perlu Tindakan, invoice, produksi, stok, uang, laporan), bukan fitur baru. Katalog toko tetap ada.

## Referensi (wajib dibuka)
- Pine Ledger terbaru: `C:\Users\juliano krizza yoga\Downloads\GudangKu Pine Ledger.html` + `.md`, `design/pine.css`,
  85 artboard `design/*.dc.html` (A-Komponen = komponen dasar, A-Peta = peta layar).
- **Gaya utama:** `C:\Users\juliano krizza yoga\Downloads\indopack-fig.fig` (buka lewat FigCraft/Figma; catat token warna, tipografi, radius, kartu, komponen dari file ini di halaman '00 Fondasi'). Pine Ledger (12 layar) = contoh penerapannya.
- App Flutter terbaru = sumber kebenaran fitur: `build/tampilan/*.png` (jalankan `flutter test test/tampilan_test.dart`
  dulu) dan `lib/ui/screens/*.dart`.
- Gaya: `docs/design/referensi/ref1_dashboard_sit_bki.jpg` (web: sidebar, kartu KPI, grafik),
  `ref2_mobile_kartu_sheet.jpg` (HP: kartu bertumpuk, bottom sheet), `ref3_dashboard_corehr.jpg` (kartu putih lembut,
  angka besar, chip). Ambil GAYA (tata letak, jarak, tipografi, kartu, radius), bukan isi dan bukan warnanya.

- **Referensi tambahan owner (11 Nov):** `docs/design/referensi/ref4_web_billing_aging.png` (dashboard web: kartu KPI satu baris, umur piutang 4 kolom,
  rel kanan "Kerjakan dulu"), `ref5_mobile_dompet_logo_bank.png` (tab Uang: kartu rekening berlogo bank, daftar akun), `ref6_mobile_laporan_donut.png`
  (Beranda/Aktivitas/Laporan). **Baca `docs/design/referensi/CATATAN_REF4-6.md` dulu**: pola yang diambil, padanan ke fitur Indopack, aturan
  tanpa bayangan berat, dan **aturan logo bank (tidak boleh mengarang logo; pakai monogram seragam kecuali owner menaruh file logo sah)**.

## Skill (WAJIB dimuat sebelum mendesain, dan dipakai sebagai daftar cek sebelum menyerahkan)
- `ui-ux-pro-max` + `ui-ux-design-system`: sistem desain, token, kontras ≥ 4.5:1, target sentuh ≥ 44px, lebar 360 dp,
  keadaan kosong/memuat/galat, aksesibilitas. Jalankan daftar cek pra-serah (pre-delivery checklist) skill ini per halaman.
- Anti-slop: `antislop-ui` (layar umum), `antislop-layoutmobile` (layar HP), `antislop` (umum). Larangan utama: gradien
  acak, glassmorphism/hiasan tanpa fungsi, ikon/emoji dekorasi, kartu bersarang berlebihan, angka/data palsu yang tidak ada
  di sistem, teks placeholder Inggris, spasi dan radius tidak konsisten.
- **FigCraft desktop (wajib):** pakai MCP `figcraft-app` (aplikasi FigCraft yang terpasang di laptop ini, `--attach 7979`).
  Owner membuka aplikasi FigCraft dulu. Kalau `figcraft-app` tidak tersambung, berhenti dan tulis di laporan; MCP `figcraft`
  (CLI) hanya cadangan bila owner mengizinkan.
- **Skill dari repo `divikwu/figcraft`** (dipasang owner 2026-11-11 di `~/.gemini/config/skills`, sumber `C:/src/figcraft-figma`).
  TERAPKAN isinya sebagai aturan desain: `ui-ux-fundamentals` (selalu), `design-creator` (tanpa library), `platform-android`
  (layar HP 360 dp), `multi-screen-flow` (alur banyak layar: 2-3 layar per giliran), `content-states` (kosong/memuat/galat),
  `ux-writing` (teks tombol & label, Bahasa Indonesia), `iconography`, `responsive-design` (dashboard web 1440/1024),
  `design-lint` + `design-review` (cek sebelum serah). **Owner memilih FigCraft desktop**, jadi nama tool Figma di skill itu
  (`create_frame`, `nodes`, `export_image`, `get_mode`, `execute_js`) TIDAK ADA. Pakai padanan `figcraft-app`:
  `create_node`/`batch` untuk membuat, `set_properties` untuk mengubah, `inspect_document`/`get_node` untuk cek,
  `screenshot` untuk melihat hasil, `list_commands`+`run_command` untuk perintah lain. Jangan berhenti menunggu konfirmasi
  'designPreflight' dari skill itu: keputusan desain sudah ada di dokumen ini; catat usulan di laporan.
- Di laporan, tulis untuk setiap halaman Figma: hasil cek `ui-ux-pro-max` dan `antislop-ui` (lulus/temuan yang diperbaiki).

## Langkah
1. Inventaris `docs/design/INVENTARIS_LAYAR.md`: semua layar & sheet → rute → file Dart → isi wajib (judul, field,
   tombol, daftar, status) → peran (Owner/Admin/Operator). Ini kontrak "tidak kurang tidak lebih".
2. Figma halaman "00 Fondasi": token warna, tipografi, jarak, radius, kartu, tombol, chip, field, sheet, tabel, grafik,
   status Offline/Gagal sinkron, keadaan kosong/memuat.
3. Layar HP (360 dan 390): satu halaman per kelompok menu (Beranda, Invoices, Produksi, Restock/Stok, Cashflow/Uang,
   Hutang Piutang, Laporan, Kontak, Pengaturan/Sistem, Lainnya). SEMUA baris inventaris.
4. Dashboard admin web (1440 dan 1024): sidebar = menu app, Beranda + Perlu Tindakan, ringkasan omzet/laba/kas/piutang/
   hutang dari laporan yang ada, invoice, papan produksi, stok, laporan, katalog.
5. Cek silang `docs/design/CEK_UI_2026-11.md`: layar, link frame, isi wajib lengkap (ya/tidak), elemen dihapus/ditambah (harus 0).

## Kriteria selesai
- Inventaris mencakup semua rute (sebut jumlah) dan sheet penting; tiap baris punya frame Figma.
- Kontras ≥ 4.5:1, target sentuh ≥ 44px, istilah sama dengan app.
- Laporan `docs/LAPORAN_AGY_UI_2026-11.md`: link Figma, jumlah frame, yang belum selesai, pertanyaan owner.
- Tidak ada perubahan di `lib/`.
