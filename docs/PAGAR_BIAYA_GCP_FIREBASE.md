# Panduan Pagar Biaya GCP & Firebase — Indopack Lestari

Dokumen ini panduan praktis untuk Owner agar akun Google Cloud / Firebase dan Cloudinary tidak boncos (terkena lonjakan biaya tak terduga).

---

## 1. Pagar Biaya di Kode Cloud Functions (`maxInstances: 10`)
Semua Cloud Function di repo telah dibatasi:
- `pengingatHarian`: `maxInstances: 10`
- `tandaUpload`: `maxInstances: 10`
- `buatAkunStafAdmin`: `maxInstances: 10`

**Fungsi**: Mencegah Google Cloud melakukan auto-scaling hingga ratusan container saat terjadi lonjakan trafik atau serangan berulang, membatasi konsumsi CPU/RAM dan kuota eksekusi secara ketat.

---

## 2. Langkah Owner Memasang Budget & Alert di GCP (Wajib)

1. Buka **Google Cloud Console Billing**:
   [https://console.cloud.google.com/billing](https://console.cloud.google.com/billing)
2. Pilih Akun Penagihan (Billing Account) yang menaungi proyek `indopack-lestari`.
3. Di menu sebelah kiri, klik **Budgets & alerts** (Anggaran & pemberitahuan).
4. Klik **Create Budget** (Buat Anggaran).
5. Isi formulir:
   - **Name**: `Budget Pagar Indopack Lestari`
   - **Time range**: Monthly (Bulanan)
   - **Projects**: Pilih hanya `indopack-lestari`
   - **Services**: All services (Semua layanan)
6. Masukkan Target Anggaran (**Target amount**):
   - Contoh: Rp 150.000 (atau $10 USD) per bulan.
7. Set Threshold rules (Ambang batas notifikasi):
   - `50%` dari anggaran (mis. Rp 75.000)
   - `80%` dari anggaran (mis. Rp 120.000)
   - `100%` dari anggaran (mis. Rp 150.000)
   - `120%` (Peringatan melebihi anggaran)
8. Centang:
   - **Email alerts to billing admins and users** (Pemberitahuan email ke Owner).
9. Klik **Finish** (Selesai).

---

## 3. Langkah Memeriksa Penggunaan di Firebase Console

1. Buka **Firebase Console**:
   [https://console.firebase.google.com/project/indopack-lestari/usage](https://console.firebase.google.com/project/indopack-lestari/usage)
2. Masuk ke **Usage and billing** -> tab **Usage**:
   - Periksa grafik **Cloud Firestore reads, writes, deletes**.
   - Periksa grafik **Cloud Functions invocations**.
   - Jika terlihat grafik naik tajam tidak wajar di jam malam, indikasi ada anomali atau bot.

---

## 4. Pagar Biaya di Cloudinary

1. Buka **Cloudinary Console**:
   [https://console.cloudinary.com/pm](https://console.cloudinary.com/pm)
2. Masuk ke **Settings** -> **Account** -> **Usage**.
3. Pastikan notifikasi email aktif saat pemakaian mencapai `80%` dari kredit gratis (25 Credits/bulan).
4. Nonaktifkan preset `unsigned` setelah rilis app baru terpasang (lihat dokumen `LAPORAN_AGY_KEAMANAN_2026-11.md`).
