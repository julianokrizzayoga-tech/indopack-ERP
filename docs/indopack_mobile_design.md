# MOBILE DESIGN SYSTEM & STITCH EXACT-MATCH GUIDE — APK Indopack Lestari

**Acuan Produk:** `PRD_APK_INDOPACK.md` (v4.48.1+66)  
**Acuan Visual:** 12 Layar Inti + 4 Frame Keuangan (`docs/ui-refs/figma/`) + Layar Lanjutan Stitch (`docs/ui-refs/stitch/`)  
**Gaya Visual:** *Industrial Crisp Fintech* (Putih bersih, abu muda dingin, merah anggur `#8E0E24`, nol latar krem)

---

## 1. Aturan Visual & Anti-Slop Mutlak

1. **Kanvas & Permukaan:** Latar luar `#F5F6F8` (abu dingin sejuk, **DILARANG keras latar krem/beige**). Kartu, AppBar, Bottom Nav, dan Bottom Sheet memakai `#FFFFFF` dengan border `1px` `#E5E7EB` dan bayangan halus. Permukaan sekunder/input/track memakai `#F2F4F7`.
2. **Aksen Brand & Semantik:** Merah anggur `#8E0E24` (gradient Hero hingga `#6B0718`, soft tint `#FDF2F4`). Semantik: Hijau `#0D8A4E` (`#ECFDF3`), Kuning/Amber `#B45309` (`#FEF3C7`), Biru `#1D4ED8` (`#EFF6FF`), Merah Galat `#B91C1C` (`#FEF2F2`).
3. **Header & Logo (Semua Layar):**
   - **Hilangkan seluruh ikon hamburger menu (`≡`)** di semua layar.
   - Gunakan logo daun merah bulat dari `assets/images/logo_indopack_raw.jpeg` yang di-crop ketat ke tepi lingkaran (PNG transparan) dan ditampilkan *full-bleed* sesuai dimensi tanpa bingkai/ring tambahan atau kotak huruf "IP".
4. **Tipografi & Angka:** Font `Plus Jakarta Sans` / `Inter` dengan `tabularFigures` (`tabular-nums`) untuk **seluruh angka Rupiah (`Rp`), kuantitas (`pcs`), dan jam**. Dilarang memakai font monospace dan dilarang mengecilkan nominal panjang secara paksa hingga susah dibaca.
5. **Ergonomi & Anti-Slop:**
   - Target sentuh minimal **48dp** untuk semua tombol, chip filter, stepper, dan tombol ikon (`tooltip` + `Semantics`).
   - Aman pada lebar **360dp** dan **390dp**, tahan teks diperbesar (*text scaling*), dan **zero overflow** saat keyboard terbuka (*keyboard-safe sticky footer*).
   - Dilarang memakai badge gimmick **"LIVE"** — ganti dengan status sinkronisasi faktual jika diperlukan (misal `• Tersinkron 12.54`).

---

## 2. Prioritas Acuan Visual & Inventaris 16 File FigCraft

1. **Prioritas 1 (`docs/ui-refs/stitch/`):** Jika rute punya layar desain hasil ACC di Stitch, ikuti layout & komponen Stitch tersebut.
2. **Prioritas 2 (`docs/ui-refs/figma/`):** Jika rute ada pada 16 file PNG FigCraft (`01`–`12` + `1`–`4`), ikuti desain Figma tersebut dengan menerapkan perbaikan anti-slop (tanpa ikon hamburger, tanpa badge `LIVE`, logo daun bulat full-bleed, Plus Jakarta Sans tabular-nums, minimal 48dp touch target).
3. **Prioritas 3 (Shared Components):** Untuk sisa rute dari 85 rute PRD tanpa gambar satuan, bangun memakai `ThemeData` dan shared components di `lib/ui/kit.dart` dengan token warna di atas.

---

## 3. Visual DNA Lock (Blok Wajib untuk Prompt Stitch)

```text
STRICT VISUAL CLONE INSTRUCTION:
Match the EXACT visual design language, spacing, card borders, typography, and color tokens of the IndoPack Lestari Industrial Crisp Fintech design system. Do NOT redesign, do NOT add extra gradients, and do NOT change the visual style.

EXACT DESIGN TOKENS (390x844px Mobile):
- Outer Canvas: #F5F6F8 (cool off-white, STRICTLY NO cream/beige)
- Card / App Bar / Bottom Nav / Sheet: #FFFFFF with 1px solid #E5E7EB border, subtle shadow
- Subtle Input / Segmented Track / Inactive Chip: #F2F4F7
- Primary Brand Accent: Deep Crimson #8E0E24 (Hero gradient to #6B0718), Soft Tint #FDF2F4
- Semantic Colors: Emerald #0D8A4E (#ECFDF3 bg), Amber #B45309 (#FEF3C7 bg), Blue #1D4ED8 (#EFF6FF bg), Red #B91C1C (#FEF2F2 bg)
- Text: #111827 primary, #4B5563 secondary, #6B7280 muted
- Typography: Plus Jakarta Sans / Inter with strict tabular-nums on all Rp, pcs, and hours. NO monospace fonts. Zero wrapping on currency or status pills.
- Radius: Hero Card & Bottom Sheet top 20px, Standard Card 16px, Inputs & Full-Width Buttons 12px, Filter Chips & Status Badges 9999px pill.
- Header & Logo Rule: NO hamburger menu icon (≡) anywhere. Full-bleed circular red-leaf emblem without outer ring/box. NO gimmicky "LIVE" badges (use "• Tersinkron 12.54" or clean status).
- Ergonomics: 48px minimum touch targets.
```

---

## 4. Aturan Teknis & Bisnis Wajib (Dari `PRD_APK_INDOPACK.md`)

- **Isolasi Peran Operator (RBAC):** Operator **dilarang keras** melihat harga, omzet, saldo kas, margin, bukti transfer, maupun tab Cashflow/Laporan.
- **Approval Tanpa DP:** Owner dan Admin biasa boleh menyetujui tanpa DP (wajib tercatat jejak pelaku & waktu). Pengecualian pelunasan pasca-3-slot setelah refund tetap **Owner-only**.
- **Stok & Pengiriman:** Stok barang sablon keluar tepat satu kali saat produksi selesai; Surat Jalan **tidak** memotong stok ulang.
- **Rekening Resmi:** **BCA Andriansyah** (utama), **Mandiri Yudha** (saving), **BNI GMEI**, dan **Kas Tunai**.
- **6 State Wajib per Rute:** Loading (skeleton), Empty (grafik tidak mengarang angka), Error (retry idempoten), Offline vs Gagal Sinkron, Access Denied, dan Unsaved Changes Guard saat Back.
