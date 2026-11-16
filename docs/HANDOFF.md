# GudangKu Admin: Flutter Rewrite Handoff

> **Kerja berikutnya (2026-10-28):** ikuti [RENCANA_2026-10-28.md](RENCANA_2026-10-28.md), rencana dari demo ke owner (Fase 0–8).

## Status (2026-10-22): Full Flutter Rewrite Selesai

- Seluruh 11 langkah di `docs/PROMPT_AGY_FLUTTER_SELESAI.md` telah diselesaikan secara berurutan.
- **Build Status**:
  - `flutter analyze`: Clean ("No issues found!", ran in 120.4s, 0 warnings/errors).
  - `flutter test`: 167/167 tests passed (100% green).
  - `flutter build apk --debug`: Built `build\app\outputs\flutter-apk\app-debug.apk` (exit code 0, 190.3s).
  - `flutter build web`: Built `build\web` (exit code 0, 113.1s).

## Commit History (Flutter Repository: `C:\src\gudangku_flutter`)

- `38d12df`: Step 1 - Missing repository functions, LocalDb tables & UI wiring (65 logic + 46 tampilan tests pass, 0 issues)
- `7f382b8`: Step 2 - Port remaining Kotlin logic test suites (89 logic tests passed, 0 issues)
- `eabeeed`: Step 3 - Cloudinary upload and UnifiedStorageManager failover with offline queue (95 tests passed, 0 issues)
- `d9781aa`: Step 4 - Port PDF generators (Invoice, Surat Jalan, HpInvoice) with Print/Share buttons (101 tests passed, 0 issues)
- `4c148a3`: Step 5 - Port ExcelService, ImporMasterList, and build G-Ekspor screen (104 tests passed, 0 issues)
- `18aa981`: Step 6 - Port BackupService, BackupCloud, and build I-Backup screen (162 tests passed, 0 issues)
- `04b3d9c`: Step 7 - Bank statement import in RekonsiliasiScreen and OCR payment receipt integration (162 tests passed, 0 issues)
- `8b8c819`: Step 8 - Port MitraRekeningStore, AlertService, and build I-NotifTema, I-Onboarding, I-Error, PersetujuanSheet (167 tests passed, 0 issues)
- `8d2780c`: Step 9 & 10 - Verify all 51 screens against design, generate CEK_DESAIN.md, and verify APK and Web builds (167 tests passed, 0 issues)

## What is Done

1. **Desain & UI (Pine Ledger)**:
   - 51 artboard Claude Design (`design/*.dc.html`) diimplementasikan 1:1 di `lib/ui/`.
   - Menggunakan design system `kit.dart`, `GK` tokens (#F7F5F0 ground, #B61722 brand, #059669 green, #FEF3C7 amber), Plus Jakarta Sans & JetBrains Mono.
   - Tabel perbandingan 51 layar didokumentasikan di `docs/CEK_DESAIN.md`.
2. **Data Layer & Realtime Sync**:
   - `LocalDb` (Hive) + in-memory `AppDatabase` dengan `TrackedMap`/`TrackedList` change log.
   - Sinkronisasi dua arah real-time dengan Firestore `indopack-lestari` (stock sync sebagai delta `FieldValue.increment`, nomor dokumen otomatis sequence server, jurnal create-only).
3. **Logika Bisnis & Validasi (Aturan Owner)**:
   - FIFO batch modal & landed cost ongkir pabrik.
   - MOQ & approval margin <10% khusus Owner.
   - Maksimal 3 pembayaran (DP, Pembayaran 2, Pelunasan).
   - Penjadwalan produksi kapasitas jam kerja & lembur (`JadwalProduksi`).
   - Resep BoM konsumsi bahan sablon otomatis saat task selesai.
   - Komisi marketing bertingkat & utang jasa sablon Iqbal Rp35/pcs otomatis.
   - Akuntansi jurnal ganda otomatis (`PencatatJurnal`) & kunci periode bulanan.
4. **Layanan Tambahan**:
   - Generator PDF (Invoice, Surat Jalan, HPP Customer) + fungsi cetak & share.
   - Ekspor Excel (Buku Kas, Laba Rugi, Neraca, Hutang Piutang, Kinerja Staf) + Impor Master List.
   - Cloud backup terenkripsi AES-256-GCM ke Cloudinary dengan proteksi Zip Slip, kompatibel byte-for-byte dengan Kotlin.
   - Impor mutasi bank CSV & rekonsiliasi otomatis + OCR bukti transfer.
   - Notifikasi lokal (`IndopackAlertService`) & daftar mitra rekening default.

## What is Not / Butuh Tindakan Owner

1. **Uji Coba Live Login**: Buka APK di emulator (`Medium_Phone_API_36.1`) atau HP fisik, login menggunakan akun owner resmi (`andrisyah484@gmail.com` / `julianokrizzayoga@gmail.com`). Password jangan pernah ditebak oleh AI.
2. **Uji Sinkronisasi Dua Arah**: Buat customer/transaksi di aplikasi Flutter, pastikan data langsung muncul di aplikasi Kotlin di HP lain, dan sebaliknya.
3. **Deploy Firebase Hosting**: Sesuai aturan owner, konfirmasi dulu ke owner sebelum menjalankan `firebase deploy --only hosting`. Jangan pernah mempublikasikan ke Google Play Store.

## Keystore rilis

Build rilis ditolak kalau `android/key.properties` belum ada, supaya APK tidak diam-diam memakai kunci debug. `INDOPACK_KUNCI_DEBUG=1` hanya untuk build uji lokal yang tidak dibagikan.

Owner membuat keystore sendiri dan mengetik password sendiri. Password dan file keystore tidak masuk git, chat, atau dokumen:

```
keytool -genkey -v -keystore C:\src\indopack-rilis.jks -keyalg RSA -keysize 2048 -validity 10000 -alias indopack
```

Isi `android/key.properties`:

```
storeFile=C:/src/indopack-rilis.jks
storePassword=<password>
keyAlias=indopack
keyPassword=<password>
```

Simpan salinan keystore dan password di tempat aman di luar laptop. Kalau hilang, pembaruan tidak bisa dipasang di atas app lama. APK yang sudah terpasang dengan kunci debug harus di-uninstall sekali saat pindah ke kunci ini, jadi pastikan datanya sudah tersinkron dulu.

---

## Backup Otomatis Terjadwal Firestore, PITR 7 Hari & Disaster Recovery (H14 / P2-14)

Fitur ini memerlukan paket **Blaze (Pay-as-you-go)** pada proyek Firebase `indopack-lestari`. Aktifkan **satu kali** oleh Owner menggunakan akun `indopacklestari56@gmail.com`.

### 1. Aktivasi Point-in-Time Recovery (PITR) 7 Hari & Jadwal Backup Harian

#### Opsi A: Lewat GCP CLI (`gcloud`)
```bash
# 1. Pastikan proyek aktif mengarah ke proyek produksi
gcloud config set project indopack-lestari

# 2. Aktifkan Point-in-Time Recovery (retensi riwayat versi bergulir 7 hari)
gcloud firestore databases update ^
  --database="(default)" ^
  --enable-pitr

# 3. Buat jadwal backup otomatis harian dengan retensi 14 hari
gcloud firestore backups schedules create ^
  --database="(default)" ^
  --recurrence=daily ^
  --retention=14d

# 4. Verifikasi status PITR dan jadwal backup aktif
gcloud firestore databases describe --database="(default)"
gcloud firestore backups schedules list --database="(default)"
```
*(Untuk Linux/macOS bash, ganti `^` dengan `\`.)*

#### Opsi B: Lewat Google Cloud / Firebase Console
1. Buka **Firebase Console** (`indopack-lestari`) -> **Firestore Database** -> tab **Backups** (atau **Google Cloud Console -> Firestore -> Backups**).
2. Pada bagian **Point-in-Time Recovery (PITR)**, klik **Enable** untuk mengaktifkan retensi 7 hari.
3. Pada bagian **Schedules**, klik **Add Schedule**:
   - **Recurrence**: Daily (Harian)
   - **Retention**: 14 days (`14d`)
   - **Database**: `(default)`
4. Klik **Create** dan pastikan jadwal muncul berstatus aktif.

### 2. Prosedur Pemulihan Bencana (*Disaster Recovery*)

#### Skenario A: Salah Hapus / Timpa Data dalam 7 Hari Terakhir (PITR Snapshot)
Gunakan `--snapshot-time` dalam format UTC (kelipatan menit bulat, dalam jendela 7 hari terakhir setelah PITR aktif):
```bash
# 1. Ekspor kondisi database tepat sebelum insiden ke bucket GCS sementara
gcloud firestore export gs://indopack-lestari-dr-temp/pitr-2026-11-16 ^
  --database="(default)" ^
  --snapshot-time="2026-11-16T03:00:00.00Z"

# 2. Jika hanya koleksi tertentu yang rusak (mis. invoices atau debts), filter koleksinya:
gcloud firestore export gs://indopack-lestari-dr-temp/pitr-partial ^
  --database="(default)" ^
  --collection-ids="invoices,invoice_items,payments,debts" ^
  --snapshot-time="2026-11-16T03:00:00.00Z"

# 3. Setelah inspeksi/konfirmasi aman, impor kembali ke (default):
gcloud firestore import gs://indopack-lestari-dr-temp/pitr-partial --database="(default)"
```

#### Skenario B: Kerusakan Luas / Restorasi dari Backup Harian Terjadwal
```bash
# 1. Lihat lokasi dan daftar backup yang tersedia
gcloud firestore backups list --location=nam5

# 2. Pulihkan backup ke database tujuan BARU (Firestore selalu me-restore ke database baru)
gcloud firestore databases restore ^
  --source-backup="projects/indopack-lestari/locations/LOCATION/backups/BACKUP_ID" ^
  --destination-database="indopack-recovery"

# 3. Verifikasi data di database `indopack-recovery` (atau ekspor-impor koleksi yang bersih ke `(default)`).
```
*(Ganti `LOCATION` sesuai lokasi region/multi-region database `(default)` yang tampil pada `gcloud firestore databases describe --database="(default)"`.)*

### 3. Checklist Verifikasi Pasca-Restorasi
1. **Hentikan sementara** input transaksi di semua HP admin & operator saat proses *import/cutover* berlangsung.
2. Buka app sebagai Owner, buka **Akuntansi -> Cek Konsistensi** dan pastikan seluruh pemeriksaan jurnal seimbang (`debit == kredit`) serta `tanggalTutupBuku` sesuai `TUTUP-yyyy-MM-dd` terakhir.
3. Cocokkan stok fisik beberapa item utama dengan kartu stok (`StockMovementEntity` & `StockBatchEntity`).
4. Cocokkan mutasi terbaru dari Cloudinary Cloud Backup terenkripsi (AES-256-GCM) jika ada transaksi lokal yang belum sempat terkirim sebelum insiden.
5. Setelah data terverifikasi lengkap, barulah aktifkan kembali operasional harian staf.
