---
trigger: always_on
description: Sinergi Master 8 Skill Suites (Graphify, Karpathy, Superpowers, Addy Osmani, Matt Pocock, Taste-Skill, UI/UX Pro Max, Antislop) untuk hasil rekayasa kode dan UI kelas dunia.
---

# Master Skills Synergy Framework

Kerangka kerja sinergi terpadu yang menggabungkan 8 suite skill kelas dunia untuk menghasilkan kode, arsitektur, dan UI dengan kualitas tertinggi tanpa spekulasi dan tanpa slop.

---

## 1. Fase Eksekusi & Pembagian Peran

```
                     [ REQUEST PENGGUNA ]
                               │
    ┌──────────────────────────┴──────────────────────────┐
    ▼                                                     ▼
[ 1. EKSPLORASI & PEMAHAMAN ]               [ 2. PRINSIP BERPIKIR ]
  • Graphify: Petakan dependensi,             • Karpathy Guidelines: Think before
    god nodes, arsitektur AST.                  coding, simplicity first, surgical.
  • Matt Pocock Wayfinder: Orientasi cepat.   • Ponytail: YAGNI, senior dev minimalis.
                                              • Caveman: Jawaban to-the-point, presisi.
    └──────────────────────────┬──────────────────────────┘
                               ▼
[ 3. SPESIFIKASI & PERENCANAAN ]
  • Superpowers: Writing Plans & Breakdowns.
  • Addy Osmani: Spec-Driven & Constraint-Driven Development.
  • Matt Pocock: Grill-me / To-Spec bila ambigu.
                               │
                               ▼
    ┌──────────────────────────┴──────────────────────────┐
    ▼                                                     ▼
[ 4A. LOGIKA KODE & BACKEND ]               [ 4B. TAMPILAN & PENGALAMAN UI/UX ]
  • Superpowers: TDD & Systematic             • UI/UX Pro Max: 79 styles, 192 palettes,
    Debugging (reproduce bug first).            WCAG AA 4.5:1, touch target >= 44px.
  • Addy Osmani: Code Simplification,         • Taste-Skill: Art direction, anti-slop
    Performance & API Interface Design.         layout variance, tipografi editorial.
  • Karpathy: Surgical changes (hanya ubah    • Antislop: Core filter, tolak AI cliches
    yang diminta, bersihkan orphan sendiri).    (purple gradient, kartu dalam kartu).
    └──────────────────────────┬──────────────────────────┘
                               ▼
[ 5. VERIFIKASI & REVIEW KUALITAS ]
  • Superpowers: Verification Before Completion (uji sebelum klaim selesai).
  • Addy Osmani: Code Review and Quality check.
  • Matt Pocock: Code Review & Triage.
```

---

## 2. Aturan Operasional Tiap Fase

### Fase 1: Eksplorasi (Graphify + Wayfinder)
- Jangan menebak relasi file. Gunakan `graphify` (`graphify query`, `graphify path`, atau cek `graphify-out/`) untuk melihat alur data nyata.
- Periksa batas-batas modul sebelum menyentuh file agar tidak menimbulkan efek samping (*side-effects*).

### Fase 2: Mental Model (Karpathy + Ponytail + Caveman)
1. **Think Before Coding**: Jika ada asumsi atau ambiguitas bisnis, klarifikasi terlebih dahulu ke pemilik/pengguna.
2. **Simplicity First**: Solusi tersimpel yang benar-benar bekerja. Tolak abstraksi dini, spekulasi masa depan, atau konfigurabilitas berlebihan.
3. **Surgical Changes**: Sentuh HANYA baris yang relevan. Jangan utak-atik baris sekitar atau merapikan gaya kode di luar lingkup tugas.
4. **Clean up own mess**: Hapus import, variabel, atau fungsi yang menjadi yatim (*orphan*) akibat editan sendiri.

### Fase 3: Rencana & TDD (Superpowers + Addy Osmani)
- Untuk bug: Buat test yang gagal (*reproduce*) sebelum memperbaiki kode.
- Untuk fitur baru: Buat test suite yang memverifikasi skenario batas (*edge cases*) dan dampak akuntansi/bisnis.
- Jalankan `.\gradlew.bat testDebugUnitTest` untuk memvalidasi.

### Fase 4: Desain UI/UX (UI/UX Pro Max + Taste-Skill + Antislop)
- **Palette & Typography**: Gunakan token warna konsisten (untuk IndoPack: Cream `#F7F5F0`, border `#E5E7EB`, ApexRed `#B61722`, hijau `#059669`, amber `#FEF3C7`).
- **Layout**: Larang kartu-di-dalam-kartu (*cards inside cards*). Buat hierarki kontras yang tegas.
- **Aksesibilitas**: Kontras teks minimal 4.5:1, area sentuh (*tap target*) minimal 44×44 dp.
- **Responsif**: Desain harus nyaman di mobile tanpa overflow horizontal.

### Fase 5: Verifikasi Sebelum Selesai (Superpowers Verification)
- DILARANG menyatakan tugas selesai sebelum menjalankan build dan test verifikasi.
- Pastikan semua test hijau (0 failures).
- Komit dengan format ringkas dan jelas (`feat: ...` atau `fix: ...`).
