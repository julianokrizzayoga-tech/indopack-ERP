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

---

## 5. Biaya & Jadwal Backup Otomatis Terjadwal Firestore + PITR 7 Hari (H14 / P2-14)

Fitur **Backup Terjadwal Harian** dan **Point-in-Time Recovery (PITR) 7 hari** membutuhkan proyek Firebase berstatus **Blaze (Pay-as-you-go)** dan tidak termasuk dalam kuota gratis harian (*free tier*) Firestore.

### Rincian Komponen Biaya
1. **Penyimpanan PITR (7 Hari Bergulir)**:
   - Ditagih terpisah berdasarkan ukuran rata-rata harian data versi historis yang disimpan selama 7 hari (umumnya mendekati ukuran database aktif Firestore bila laju perubahan harian sedang).
   - Untuk database ERP UMKM skala Indopack (< 1 GB), biaya PITR berada di kisaran beberapa ribu hingga puluhan ribu rupiah per bulan.
2. **Penyimpanan Scheduled Backup (Harian, Retensi 14 Hari)**:
   - Setiap *snapshot* backup dikenai biaya penyimpanan backup per GB/bulan serta biaya pemulihan per GB saat melakukan `restore` dari backup.
   - Disarankan menggunakan retensi **14 hari** (`--recurrence=daily --retention=14d`) — cukup aman untuk audit dua minggu tanpa menumpuk biaya penyimpanan jangka panjang, karena arsip jangka panjang juga tersimpan terenkripsi di Cloudinary (`BackupCloud`).
3. **Biaya Pemulihan / Ekspor PITR Darurat**:
   - Menjalankan `gcloud firestore export --snapshot-time=...` menghitung **1 operasi read Firestore per dokumen** yang diekspor, plus biaya penyimpanan objek GCS (`Standard`/`Nearline`) bucket sementara — hapus folder ekspor di GCS setelah pemulihan selesai diverifikasi.

### Langkah Pengamanan Biaya Backup
1. Pastikan **Budget & Alert GCP** pada bagian 2 di atas sudah aktif (`50%`, `80%`, `100%`, `120%`) agar email peringatan langsung terkirim bila ukuran backup/PITR tumbuh tidak wajar.
2. Gunakan hanya **1 jadwal backup harian** dengan `--retention=14d` (hindari retensi 14 minggu atau backup per jam yang tidak diperlukan).
3. Prosedur aktivasi lengkap dan langkah *disaster recovery* terdokumentasi di [`docs/HANDOFF.md`](HANDOFF.md).
