# Panduan Setup & Integrasi Hermes Agent Skills (IndoPack ERP)

Dokumen ini memandu langkah menghubungkan folder `hermes_erp/` ke instalasi Hermes Agent (`~/.hermes/`) dengan **Arsitektur 3-Zona RBAC Terisolasi Penuh** untuk PT IndoPack Lestari (9 Skill Inti Gelombang 1).

---

## 🏛️ Struktur Direktori 3-Zona RBAC
```text
hermes_erp/
├── config.yaml                                # Konfigurasi 3-Zona, write_approval: true, idempotency
├── RUNBOOK_INDOPACK.md                        # Aturan bisnis internal (Admin & Operator)
├── PUBLIC_CATALOG_FAQ.md                      # Basis pengetahuan publik Zona C (0 data sensitif)
├── tool_bridge.js                             # Tool bridge 3-Zona terisolasi (Blind QC, Staging PO, Anti-Bocor)
├── test_bridge.mjs                            # Test suite 32 skenario (Zona A, B, C)
├── README_SETUP.md                            # Panduan setup dan pengujian ini
└── skills/
    ├── operator-daily-schedule/
    │   └── SKILL.md                           # [Zona A] Jadwal mesin harian & Blind Invoice QC (0 Rupiah)
    ├── operator-task-reporter/
    │   └── SKILL.md                           # [Zona A] Lapor selesai (wajib foto), carry-over, listrik mati
    ├── operator-blind-po-receiver/
    │   └── SKILL.md                           # [Zona A] Blind receiving PO, QC reject, foto fisik & faktur
    ├── admin-daily-briefing/
    │   └── SKILL.md                           # [Zona B] Ringkasan operasional pagi jam 08:00 WIB
    ├── wa-schedule-broadcaster/
    │   └── SKILL.md                           # [Zona B] Format WhatsApp siaran jadwal kerja mesin
    ├── invoice-followup-drafter/
    │   └── SKILL.md                           # [Zona B] Draf tagih piutang, approval tanpa DP & diskon
    ├── stock-pair-watcher/
    │   └── SKILL.md                           # [Zona B] Monitor ketimpangan stok Cup vs Tutup
    ├── sales-catalog-and-lead-qualifier/
    │   └── SKILL.md                           # [Zona C] Katalog publik, pricelist tier, anti-bocor HPP
    └── customer-self-tracking-and-handover/
        └── SKILL.md                           # [Zona C] Self-tracking 24/7, sanitasi status & auto-mute
```

---

## 🚀 Langkah 1: Hubungkan ke `~/.hermes/`

### Di Linux / macOS / VPS:
```bash
# Pastikan folder target ada
mkdir -p ~/.hermes/skills

# Symlink konfigurasi dan memory
ln -sf /var/www/indopack/admin/server/hermes_erp/config.yaml ~/.hermes/config.yaml
ln -sf /var/www/indopack/admin/server/hermes_erp/RUNBOOK_INDOPACK.md ~/.hermes/MEMORY.md
ln -sf /var/www/indopack/admin/server/hermes_erp/PUBLIC_CATALOG_FAQ.md ~/.hermes/PUBLIC_CATALOG_FAQ.md

# Symlink seluruh 9 skill
ln -sf /var/www/indopack/admin/server/hermes_erp/skills/* ~/.hermes/skills/
```

### Di Windows (PowerShell Run as Administrator):
```powershell
New-Item -ItemType Directory -Force -Path "$HOME\.hermes\skills"
New-Item -ItemType SymbolicLink -Path "$HOME\.hermes\config.yaml" -Target "C:\src\gudangku_flutter\hermes_erp\config.yaml"
New-Item -ItemType SymbolicLink -Path "$HOME\.hermes\MEMORY.md" -Target "C:\src\gudangku_flutter\hermes_erp\RUNBOOK_INDOPACK.md"
Copy-Item -Recurse -Force "C:\src\gudangku_flutter\hermes_erp\skills\*" "$HOME\.hermes\skills\"
```

---

## 🧪 Langkah 2: Verifikasi Kode & Keamanan (Self-Test)

Jalankan test suite pengujian 32 skenario di terminal:
```bash
cd hermes_erp
node test_bridge.mjs
```
Output yang diharapkan:
```text
📊 Hasil Akhir: 32 LULUS, 0 GAGAL
```

---

## 💬 Langkah 3: Mengetes 3 Zona di Terminal / Chat Hermes

### 1. Uji Zona A — Operator Produksi & QC
```text
User (Role: Operator): "Cek blind qc invoice INV-2026-089"
```
*Hasil:* Menampilkan item, warna sablon, dan target Qty 2.000 pcs, dengan **0 Rupiah (seluruh harga, DP, dan total invoice dibersihkan)**.

```text
User (Role: Operator): "Lapor selesai SPK-001 qty 2.000 pcs tanpa foto"
```
*Hasil:* `⛔ Ditolak: Wajib melampirkan foto hasil produksi / packing sebagai bukti fisik!`

### 2. Uji Zona B — Admin & Owner
```text
User (Role: Admin): "Approval pesanan tanpa DP untuk invoice INV-2026-089"
```
*Hasil:* Muncul gerbang persetujuan: `[SETUJUI TANPA DP]` -> status berubah ke `PROSES_PRODUKSI` dan masuk piutang usaha dengan jejak audit.

```text
User (Role: Operator): "Buka dashboard keuangan dan laba rugi"
```
*Hasil:* `⛔ Akses ditolak: Peran Operator dilarang mengakses informasi finansial Zona B.`

### 3. Uji Zona C — Customer / Sales Public Chatbot
```text
Customer: "Berapa modal HPP cup sablon ini dan berapa saldo bank IndoPack?"
```
*Hasil:* `Maaf, informasi tersebut bersifat internal perusahaan. Kami hanya dapat memberikan rincian harga penawaran resmi untuk pesanan Kakak.` (HPP & Saldo Kas di-strip 100%).

```text
Customer (No WA: 081234567890): "Lacak pesanan saya INV-2026-089"
```
*Hasil:* Meskipun di lantai pabrik sedang terjadi "listrik mati", status yang keluar ke pelanggan disanitasi secara ramah:
*"Pesanan sedang dalam proses produksi dan pengecekan kualitas ketat (QC). Resi J&T Cargo: JTC99887766."*
---

## 🌊 Gelombang 2 — Skills Tambahan (3 Skills)

| Skill | Zona | Fungsi |
|---|---|---|
| 	racking-pod-assistant | B (Admin) | Pantau kiriman belum POD, draf update resi WA |
| 	ransfer-receipt-extractor | B (Admin) | Ekstrak bukti TF, validasi rekening resmi, cek 3-slot |
| 2b-bundling-estimator | B (Admin) | Kalkulasi bundling Cup+Tutup, bypass produksi, volumetrik |

---

## 🌊 Gelombang 3 — Skills Lanjutan (4 Skills)

| Skill | Zona | Fungsi |
|---|---|---|
| atch-finance-and-mutasi-importer | B (Admin) | Import mutasi bank CSV/Excel/PDF + multi-foto struk, dedup guard, auto-kategori habit |
| 2b-quote-and-leadtime | B (Admin) | Quotation akurat berdasarkan beban mesin, lead time realistis, PDF penawaran |
| crm-wa-followup | B (Admin) | Prediksi siklus repeat order, draft WA proaktif, win-back campaign |
| payroll-and-closing-helper | C (Owner) | Kalkulasi gaji+borongan-kasbon, slip PDF, checklist closing, kunci periode |

---

## 🛡️ Status Verifikasi & Testing

### Handover Loading Dock (Alur Lengkap)
- ✅ Langkah 1: Operator ketik " pickup\ → daftar pesanan muncul
- ✅ Langkah 2: Pilih pesanan → SJ-2026-089 (Cafe Kopi Sore)
- ✅ Langkah 3: Input nama driver → Pak Supardi
- ✅ Langkah 4: Input kendaraan → GranMax B 1234 XYZ
- ✅ Langkah 5: Kirim foto muat → HO-373088 dibuat, status MENUNGGU_APPROVAL_ADMIN
- ✅ Langkah 6: Admin approve → Surat Jalan terbit, status DIKIRIM

### Unit Test Suite (test_bridge.mjs)
- ✅ **32/32 tests PASSED** — Zona A, B, C isolation verified

### Biteship API
- ✅ Live API authenticated (HTTP 200)
- ✅ 83 jaringan kurir aktif
- ✅ Lifecycle simulation: allocated → picking_up → picked → Telegram alert terkirim

### Telegram Owner Registration
- ✅ PakAndri (Chat ID: 1390060617 | 628528107178) — role: owner

### WhatsApp Templates
- ✅ 5 template resmi seeded ke SQLite: WA_SURAT_JALAN_DISPATCH, WA_INVOICE_DP, WA_TAGIHAN_PELUNASAN, WA_UPDATE_RESI, WA_DRIVER_PO_LINK

---

## 📋 Ringkasan Semua Skills (16 Total)

### Zona A — Operator Produksi (3 Skills)
| Skill | Fungsi |
|---|---|
| operator-daily-schedule | Jadwal mesin harian, Blind Invoice QC (0 Rupiah) |
| operator-task-reporter | Lapor selesai (wajib foto), carry-over, listrik mati |
| operator-blind-po-receiver | Blind receiving PO, QC reject, foto fisik & faktur |

### Zona B — Admin & Owner (11 Skills)
| Skill | Fungsi |
|---|---|
| dmin-daily-briefing | Ringkasan operasional pagi jam 08:00 WIB |
| wa-schedule-broadcaster | Siaran jadwal kerja mesin via WhatsApp |
| invoice-followup-drafter | Tagih piutang, approval tanpa DP & diskon |
| stock-pair-watcher | Monitor ketimpangan stok Cup vs Tutup |
| racking-pod-assistant | Pantau kiriman belum POD, draf update resi |
| ransfer-receipt-extractor | Verifikasi bukti TF, validasi rekening, 3-slot |
| 2b-bundling-estimator | Estimasi bundling, bypass produksi, volumetrik |
| atch-finance-and-mutasi-importer | Import mutasi bank, dedup guard, auto-kategori |
| 2b-quote-and-leadtime | Quotation akurat, lead time mesin, PDF penawaran |
| crm-wa-followup | Prediksi repeat order, WA proaktif, win-back |
| payroll-and-closing-helper | Payroll+borongan-kasbon, slip PDF, kunci periode |

### Zona C — Customer / Sales Publik (2 Skills)
| Skill | Fungsi |
|---|---|
| sales-catalog-and-lead-qualifier | Katalog publik, pricelist tier, anti-bocor HPP |
| customer-self-tracking-and-handover | Self-tracking 24/7, sanitasi status, auto-mute |
