# Keputusan Owner (Batch 3) & Kesiapan Cutover (Batch 5) · 19 November 2026

Dokumen ini melengkapi hasil uji staging Batch 1–5 (`docs/BATCH_AGY_INDOPACK_2026-11-19.md`). Lingkungan produksi belum disentuh; cutover hanya berjalan setelah Owner menyetujui keputusan di bawah dan menetapkan jadwal.

---

## 1. Keputusan Final Aturan Kas Owner (Batch 3)

| Kasus | Keputusan Final Indopack | Perilaku Sistem | Alasan & Dampak |
|---|---|---|---|
| **Kredit lebih bayar** (`nominal > sisa tagihan`) | **Tolak di sistem + kembalikan selisih langsung** | Pelunasan melebihi sisa ditolak atomik (`HTTP 409`). Jika customer terlanjur transfer lebih, catat pelunasan sebesar sisa tagihan saja (`sisa = 0`) dan transfer balik selisihnya ke customer. | Kasus jarang di B2B; menjaga piutang tidak pernah negatif tanpa perlu membangun modul saldo deposit `2200` yang kompleks. |
| **Sisa tagihan setelah 3 slot pasca-refund** | **Opsi B · Otorisasi Khusus Owner di Invoice yang Sama** | **Admin** tetap terkunci maksimal 3 slot (`HTTP 409`, tidak ada slot ke-4 bebas). **Owner** dapat mengotorisasi pelunasan sisa di invoice yang sama dengan alasan wajib yang dicatat ke audit log. | Menjaga prinsip 1 pesanan = 1 `invoiceId` agar `LabaPesanan`, surat jalan, umur piutang, dan penagihan WA ke customer tetap utuh tanpa invoice pecahan. |
| **File mutasi bank tanpa referensi unik** (`referensiBank` kosong / `-`) | **Opsi A · Tinjau Manual / CSV Ber-referensi** | Pencocokan otomatis tanpa referensi unik ditolak (`HTTP 400`). Baris tanpa referensi masuk tinjau manual Admin atau ekspor ulang CSV bank yang menyertakan nomor referensi. | Menghilangkan risiko satu transfer dicocokkan dua kali atau salah invoice di dua perangkat saat nominal transfer kebetulan kembar. |

### Pemisahan Jurnal yang Sudah Teruji (Batch 3)
- **Pemasukan Invoice**: Debit `Rekening Kas/Bank`, Kredit `1200 Piutang Usaha`.
- **Pengeluaran Supplier / Hutang**: Debit `2100 Hutang Usaha`, Kredit `Rekening Kas/Bank`.
- **Transfer Antarrekening**: Debit `Rekening Tujuan`, Kredit `Rekening Asal` (nol dampak ke Penjualan/Biaya).

---

## 2. Urutan Migrasi, Titik Rollback, dan Indikator Pemantauan (Batch 5)

### A. Prasyarat Sebelum Cutover
1. Data daftar rekening asli produksi + pemetaan bagan akun (`1101`–`1104` & bank tambahan) disetujui Owner.
2. Rekonsiliasi snapshot histori (`node tool/rekonsiliasi_invoice_staging.mjs <snapshot.json>`) menunjukkan nol invoice bermasalah yang belum diputuskan Owner.
3. Jadwal jendela pemeliharaan (*maintenance window*) disetujui Owner.

### B. Urutan Migrasi
1. **Bekukan sementara penulisan** (aktifkan mode pemeliharaan API & informasikan staf APK/Web).
2. **Backup penuh sebelum migrasi**:
   - `pg_dump --clean --if-exists --no-owner --no-privileges -f backup_pre_cutover_<YYYYMMDD_HHMM>.sql <db_produksi>`
   - Simpan salinan terverifikasi + checksum SHA-256 di luar direktori aplikasi.
3. **Verifikasi backup di DB terpisah** (`psql -v ON_ERROR_STOP=1`) dan cocokkan jumlah baris `erp_records` + mirror (`erp_products`, `erp_invoices`, `erp_work_orders`, `erp_jurnal`, `erp_gaji`).
4. **Terapkan migrasi histori & konfigurasi rekening produksi** dengan ID permanen yang sudah dipetakan.
5. **Nyalakan worker PM2** dan jalankan smoke check (`/api/health`, `/api/me`, 1 baca invoice, 1 baca saldo rekening).
6. **Buka akses operasional bertahap** (Owner → Admin → Operator).

### C. Titik Rollback (*Rollback Triggers & Steps*)
- **Pemicu Rollback**:
  - Selisih antara `erp_records` dan mirror relasional (`erp_invoices.sisa_tagihan`, `erp_jurnal`, `erp_products.stok`).
  - Galat HTTP 5xx berulang pada `/pembayaran-atomik` atau `/terima-staging` dalam 15 menit pertama.
  - Ketidakcocokan saldo kas/bank atau peran RBAC (mis. Operator bisa mengakses endpoint keuangan).
- **Langkah Rollback**:
  1. Hentikan worker PM2 (`pm2 stop all`).
  2. Pulihkan PostgreSQL dari `backup_pre_cutover_<YYYYMMDD_HHMM>.sql` menggunakan `psql -v ON_ERROR_STOP=1`.
  3. Verifikasi hitungan baris & saldo kas/jurnal cocok dengan snapshot pra-cutover.
  4. Kembalikan rilis kode sebelumnya dan nyalakan kembali PM2.

### D. Indikator Pemantauan Awal (72 Jam Pasca-Cutover)
- **Kesehatan API & Error**: rasio HTTP 5xx = `0%`, event Sentry baru = `0`, latensi P95 endpoint pembayaran < 500 ms.
- **Integritas Data**:
  - `SELECT COUNT(*) FROM erp_records WHERE collection = 'jurnal'` sama dengan `SELECT COUNT(*) FROM erp_jurnal`.
  - Tidak ada invoice dengan `sisa_tagihan < 0` atau `jumlah_pembayaran_slot > 3`.
  - Tidak ada duplikasi `mutasiPembayaran` per `(rekening, mutasiBankId)`.
- **Antrean Klien**: tidak ada permintaan pembayaran/surat jalan yang tertahan di antrean lokal Hive lebih dari 5 menit saat perangkat online.
