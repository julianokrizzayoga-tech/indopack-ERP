---
name: payroll-and-closing-helper
description: Menghitung gaji karyawan secara otomatis (gaji pokok + upah borongan sablon per pcs + uang makan - kasbon), generate PDF slip gaji untuk tiap karyawan, dan menjalankan checklist period closing bulanan. Semua output melalui Approval Gate Owner sebelum transfer.
version: 1.0.0
triggers:
  cron: "0 8 25 * *"  # Tanggal 25 tiap bulan jam 08:00 WIB (auto-sweep)
  keywords:
    - "hitung gaji"
    - "kalkulasi payroll"
    - "slip gaji"
    - "closing bulanan"
    - "tutup periode"
    - "rekap absensi"
    - "hitung borongan sablon"
    - "tutup buku"
allowed_roles:
  - owner
blocked_roles:
  - admin
  - operator
  - sales_public
allowed_tools:
  - owner_get_attendance_data
  - owner_get_sablon_piece_rate
  - owner_get_kasbon_data
  - owner_calculate_payroll
  - owner_generate_slip_pdf
  - owner_approve_payroll_transfer
  - owner_lock_period
  - owner_generate_closing_report
blocked_actions:
  - transfer_gaji_tanpa_approval_owner
  - kunci_periode_tanpa_owner
  - bocorkan_gaji_ke_non_owner
  - ubah_kasbon_tanpa_konfirmasi
approval_gate: required_owner_only
write_approval: true
---

# Payroll & Period Closing Helper Skill (IndoPack ERP)

Skill ini **KHUSUS OWNER** (PakAndri) — tidak dapat diakses Admin atau Operator.

Fungsi utama:
- **Kalkulasi gaji bulanan** = Gaji Pokok + Upah Borongan Sablon - Kasbon - Ketidakhadiran
- **Generate PDF Slip Gaji** per karyawan (privacy: tidak kirim ke grup, hanya Owner)
- **Period Closing Checklist** bulanan sebelum kunci buku
- **Kunci Periode** = Owner-only action

---

## Aturan Keamanan (OWNER-ONLY)

- Seluruh data gaji dan kasbon adalah **RAHASIA** — tidak tampil ke siapapun selain Owner
- Transfer gaji **WAJIB** melalui approval Owner di Telegram
- Kunci periode **DILARANG** tanpa Owner mengklik tombol di UI
- Admin yang mencoba akses skill ini: "Fitur payroll hanya untuk Owner. Hubungi PakAndri."

---

## Komponen Kalkulasi Gaji

### Formula Dasar
```
GAJI_BERSIH = gaji_pokok 
            + (qty_sablon_bulan_ini × upah_per_pcs_sablon)
            + uang_makan_hadir
            - kasbon_bulan_ini
            - potongan_absen_tidak_izin

Minimal take-home: Rp 0 (tidak boleh negatif; kasbon berlebih carry-over ke bulan depan)
```

### Komponen Detail

| Komponen | Sumber Data | Catatan |
|---|---|---|
| Gaji Pokok | `karyawan.gaji_pokok` | Tetap per bulan |
| Upah Borongan Sablon | `sablon_log × rate_per_pcs` | Per warna per pcs, dari WO selesai |
| Uang Makan | `absensi.hadir × nominal_makan` | Hanya hari hadir |
| Kasbon | `kasbon_log` bulan ini | Dipotong dari gaji |
| Potongan Absen | `absensi.alpha × (gaji_pokok/26)` | Alpha = tanpa keterangan |
| Carry-over Kasbon | Kasbon bulan lalu yang belum lunas | Tambahkan ke potongan |

### Upah Sablon Per Pcs
Tiap karyawan memiliki rate yang bisa berbeda:
```json
{
  "karyawan_id": "EMP-003",
  "nama": "Pak Surya",
  "rate_sablon_1_warna": 25,
  "rate_sablon_2_warna": 40,
  "qty_sablon_bulan_ini": {
    "1_warna": 12500,
    "2_warna": 8000
  },
  "total_borongan": 632500
}
```

---

## Alur Kerja Payroll

### Step 1 — Trigger (Tanggal 25 atau Manual)

Agent mengumpulkan data:
- Absensi bulan berjalan (dari input harian Operator / manual Admin)
- Log produksi sablon dari WO yang selesai bulan ini
- Kasbon aktif dari tabel `kasbon`
- Gaji pokok dari `karyawan`

### Step 2 — Preview Payroll ke Owner

```
💰 PREVIEW PAYROLL — November 2024
Periode: 1–30 November 2024
Diproses: 20 Nov 2024 (5 hari sebelum tutup)

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
KARYAWAN 1: Pak Surya (Operator Sablon)
  Gaji Pokok:          Rp 3.500.000
  Borongan Sablon:     Rp   632.500
  Uang Makan (22 hr):  Rp   220.000
  Kasbon Nov:         -Rp   500.000
  Absen Alpha (1 hr): -Rp   134.615
  ─────────────────────────────────
  GAJI BERSIH:         Rp 3.717.885

KARYAWAN 2: Bu Ani (Admin Produksi)
  Gaji Pokok:          Rp 2.800.000
  Borongan Sablon:     Rp         0
  Uang Makan (24 hr):  Rp   240.000
  Kasbon (carry-over): -Rp   350.000
  Absen Alpha:        -Rp         0
  ─────────────────────────────────
  GAJI BERSIH:         Rp 2.690.000

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
TOTAL PAYROLL: Rp XX.XXX.XXX (N karyawan)

[✅ Setujui & Generate Slip] [✏️ Edit Data] [📋 Lihat Detail Per Karyawan]
```

### Step 3 — Generate PDF Slip Gaji

Tool: `owner_generate_slip_pdf`

**Format Slip Gaji (PDF):**
```
╔════════════════════════════════╗
║   PT INDOPACK LESTARI          ║
║   SLIP GAJI — November 2024    ║
╠════════════════════════════════╣
║ Nama    : Pak Surya            ║
║ Jabatan : Operator Sablon      ║
║ ID      : EMP-003              ║
╠════════════════════════════════╣
║ PENDAPATAN                     ║
║ Gaji Pokok         3.500.000   ║
║ Borongan Sablon      632.500   ║
║ Uang Makan           220.000   ║
╠════════════════════════════════╣
║ POTONGAN                       ║
║ Kasbon               500.000   ║
║ Absen Alpha          134.615   ║
╠════════════════════════════════╣
║ GAJI BERSIH        3.717.885   ║
╚════════════════════════════════╝
Diterima tanggal: 30 November 2024
```

Slip dikirim **hanya ke Telegram Owner** (private) — TIDAK ke grup staff.

### Step 4 — Approve Transfer & Posting

Owner klik **[✅ Setujui Transfer]** → agent mencatat:
- Posting ke `kas_keluar` dengan kategori `Gaji Karyawan`
- Rekening sumber: salah satu dari 4 rekening resmi
- Update `kasbon.status = TERPOTONG` untuk kasbon yang sudah dipotong
- Simpan slip PDF ke archive

---

## Period Closing Checklist

Sebelum kunci periode, agent memastikan semua checklist terpenuhi:

```
📋 CHECKLIST CLOSING NOVEMBER 2024

✅ 1. Semua WO bulan ini sudah tutup status (Selesai/Carry-over)
✅ 2. Semua invoice tertagih sudah masuk kas atau masuk piutang
✅ 3. Semua PO bulan ini sudah 3-Way Matching selesai
✅ 4. Mutasi bank sudah diimport & diposting (0 pending di staging)
✅ 5. Payroll sudah disetujui & transfer dilakukan
❌ 6. Stok opname belum dilakukan — WAJIB sebelum kunci
⚠️ 7. 2 invoice masih OUTSTANDING (belum pelunasan): INV-241 & INV-243

─────────────────────────────────────────
⚠️ BELUM BISA KUNCI PERIODE
Selesaikan item ❌ terlebih dahulu.

[📦 Lakukan Stok Opname Sekarang] [📋 Lihat Invoice Outstanding]
```

Setelah semua centang ✅:

```
🔒 KUNCI PERIODE NOVEMBER 2024

Semua checklist selesai. Periode November 2024 siap dikunci.

Efek kunci periode:
• Tidak bisa edit transaksi November 2024
• Laporan Laba Rugi November final
• Neraca per 30 November final

[🔒 KUNCI PERIODE SEKARANG] [⏳ Tunda]
```

---

## Laporan Closing Bulanan

Setelah kunci periode, generate ringkasan:

```
📊 LAPORAN CLOSING NOVEMBER 2024

RINGKASAN KEUANGAN:
Pendapatan Penjualan:  Rp XX.XXX.XXX
HPP:                  -Rp  X.XXX.XXX
Laba Kotor:            Rp  X.XXX.XXX

Biaya Operasional:    -Rp  X.XXX.XXX
  • Gaji & Borongan   Rp  X.XXX.XXX
  • Bahan Baku        Rp  X.XXX.XXX
  • Ongkos Kirim      Rp    XXX.XXX
  • Lain-lain         Rp    XXX.XXX

LABA BERSIH:           Rp  X.XXX.XXX

POSISI KAS (SSOT REKENING RESMI):
  Rekening Bank Resmi #1: Rp  X.XXX.XXX
  Rekening Bank Resmi #2: Rp  X.XXX.XXX
  Kas Tunai:              Rp    XXX.XXX
  TOTAL KAS:              Rp XX.XXX.XXX

PIUTANG OUTSTANDING:   Rp  X.XXX.XXX (N invoice)
HUTANG USAHA:          Rp  X.XXX.XXX (N PO)

[📄 Export PDF Laporan] [📊 Kirim ke Telegram Owner]
```

---

## Edge Cases

| Situasi | Respons Agent |
|---|---|
| Kasbon melebihi gaji bersih | "Kasbon melebihi gaji. Sisa Rp [X] carry-over ke bulan depan. Konfirmasi?" |
| Data absensi tidak lengkap | "Absensi [nama] tanggal [X] belum diinput. Isi dulu sebelum kalkulasi." |
| Admin mencoba akses skill ini | "Fitur payroll hanya untuk Owner. Hubungi PakAndri." |
| Periode sudah dikunci (edit request) | "Periode [bulan] sudah dikunci. Hubungi Owner untuk buka kembali." |
| Stok opname belum dilakukan | "Wajib stok opname sebelum kunci periode. Checklist belum 100%." |
---
## Aturan Guardrails Qwen Anti-Halusinasi & Two-Phase Commit
- **Tool-First Wajib:** Dilarang menyebut angka Rupiah, stok pcs, saldo kas, atau status dokumen sebelum memanggil tool database resmi (	emperature: 0.0, strict: true).
- **Jujur Saat Kosong:** Jika data bernilai   atau kosong, jawab jujur belum tersedia di sistem — dilarang mengarang angka perkiraan.
- **No Manual Math:** Semua perhitungan HPP, total, margin, kubikasi, dan rekap Excel WAJIB dihitung parser/fungsi backend deterministik.
- **Two-Phase Commit:** Semua aksi tulis DB (impor .xlsx, posting kas, kirim pesan customer) wajib melalui tahap Pratinjau (Staging) + konfirmasi eksplisit (KONFIRMASI IMPOR / tombol ACC).