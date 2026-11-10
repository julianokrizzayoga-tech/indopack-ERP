# Laporan agy — Keamanan & Anti-Boncos (2026-11-10)

Laporan pelaksanaan tugas `docs/TUGAS_AGY_KEAMANAN_2026-11.md` (K1 sampai K7) sesuai standar kerja `indopack-standar-agy.md`.

---

## 1. Rincian Per Tugas

### K1. App Check di app Flutter (`firebase_app_check`)
- **Yang diubah**:
  - `pubspec.yaml` & `pubspec.lock`: penambahan dependensi `firebase_app_check: ^0.5.1`.
  - `lib/core/app_check_helper.dart`: inisialisasi App Check berbasis platform (Android: Play Integrity / debug token; iOS: App Attest / debug token; Web: reCAPTCHA Enterprise; Windows/Desktop: WindowsDebugProvider & graceful fallback tanpa crash).
  - `lib/main.dart`: pemanggilan `await AppCheckHelper.inisialisasi()` setelah `Firebase.initializeApp()`.
- **Hash commit**: `d9d3fbb` (repo `gudangku_flutter`)
- **Test yang ditambah**: `test/app_check_test.dart` (2 test: penanganan aman runtime desktop/test dan pembacaan konfigurasi web).

### K2. Upload Cloudinary Bertanda Tangan & Batas Kuota
- **Yang diubah**:
  - `gudang-admin-native-kotlin/functions/tanda_upload.js`: validasi format file (`jpg`, `jpeg`, `png`, `pdf`) dan ukuran maks 5 MB; algoritma rate limit 60 upload/jam per user (`batas_upload/{uid}`); pembuatan signature SHA-1 Cloudinary.
  - `gudang-admin-native-kotlin/functions/index.js`: callable function `tandaUpload` (wajib login staf terverifikasi, pencatatan App Check token, penegakan rate limit Firestore).
  - `gudang-admin-native-kotlin/firestore.rules`: proteksi koleksi `batas_upload/{uid}` (hanya boleh diubah via Cloud Function Admin SDK).
  - `gudangku_flutter/lib/core/cloudinary_helper.dart`: dukungan upload bertanda tangan (`signedParams`), validasi ekstensi dan batas ukuran file ≤ 5 MB, dengan fallback sementara ke upload preset unsigned selama masa migrasi.
- **Hash commit**:
  - `c70c6ad` (repo Kotlin/functions): callable `tandaUpload` & firestore rules `batas_upload`
  - `112b3b9` (repo Flutter): signed upload & file validation di client
- **Test yang ditambah**:
  - `functions/tanda_upload.test.js` (6 test baru: format, batas ukuran, reset jendela 1 jam, penolakan kuota 60/jam, konsistensi signature SHA-1).
  - `test/cloudinary_helper_test.dart` (4 test: filter format, penolakan >5 MB, penyertaan signature pada multipart, fallback unsigned).

### K3. Toko Web di Belakang Cloudflare (Turnstile & Rate Limit)
- **Yang diubah**:
  - `indopack-cup-store/api/orders.js`: verifikasi server-side Turnstile langsung ke `challenges.cloudflare.com/turnstile/v0/siteverify` (BUKAN di browser saja); rate limiting in-memory per IP (maksimal 5 pesanan per 10 menit per IP, HTTP 429).
  - `indopack-cup-store/src/components/OrderPage.jsx`: penyematan widget Turnstile resmi dan pengiriman `turnstileToken` ke API pesanan.
- **Hash commit**: `77c4167` (repo `indopack-cup-store`)
- **Test yang ditambah**:
  - `src/utils/pesanan.test.js` (3 test baru: rate limit IP tolak pesanan ke-6, verifikasi Turnstile wajib saat secret aktif, simulasi panggilan siteverify).

### K4. Storefront Edge Cache & Query Limit
- **Yang diubah**:
  - `indopack-cup-store/api/products.js`: header cache edge `Cache-Control: public, s-maxage=300, stale-while-revalidate=600` untuk pengunjung publik, `no-store` untuk sesi admin; batasan `limit` (default 50, maks 100) untuk mencegah bot menyedot kuota Firestore.
  - `indopack-cup-store/api/brands.js`: header cache edge `s-maxage=300` dan query `limit` pada daftar mitra/brand.
- **Hash commit**: `9cbf1fa` (repo `indopack-cup-store`)
- **Test yang ditambah**:
  - `src/utils/katalog.test.js` (2 test: verifikasi s-maxage edge cache dan batasan slice query limit pada API produk dan brand).

### K5. Firebase Auth (Email Enumeration Protection & User Sign-up)
- **Yang diubah**:
  - Analisis: mematikan "Allow users to sign up" di console secara langsung **akan merusak** fungsi `buatAkunStaf` lama di Flutter karena memakai client-side `createUserWithEmailAndPassword`.
  - `gudang-admin-native-kotlin/functions/index.js`: implementasi callable `buatAkunStafAdmin` via Firebase Admin SDK (`auth.createUser()`), sehingga jika owner mematikan sign-up publik di console, pembuatan staf tetap dapat berjalan aman via backend admin.
- **Hash commit**: `9f0fb5b` (repo Kotlin/functions)
- **Test yang ditambah**: Verifikasi suite `npm test` functions tetap hijau (8 passing).

### K6. Pagar Biaya GCP & Firebase
- **Yang diubah**:
  - `gudang-admin-native-kotlin/functions/index.js`: penambahan batas `maxInstances: 10` pada seluruh Cloud Function (`pengingatHarian`, `tandaUpload`, `buatAkunStafAdmin`) untuk mencegah pembengkakan instance saat DDoS/lonjakan.
  - `gudangku_flutter/docs/PAGAR_BIAYA_GCP_FIREBASE.md`: panduan langkah detail bagi Owner untuk membuat Google Cloud Billing Budget & Alerts (ambang batas 50%, 80%, 100%, 120%) dan monitoring kuota Firestore/Cloudinary.
- **Hash commit**: `29ea27a` (repo `gudangku_flutter`)
- **Test yang ditambah**: Dokumentasi instruksional terverifikasi.

### K7. Audit Keamanan Cepat (Secrets & Rules Peran Operator)
- **Temuan Secrets**:
  - Tidak ditemukan API secret, token privat, atau service account credential yang bocor di riwayat/kode repo Flutter, Kotlin, maupun toko web. Seluruh kredensial sensitif (`CLOUDINARY_API_SECRET`, `CLOUDFLARE_SECRET_KEY`, `FIREBASE_SERVICE_ACCOUNT`) dibaca murni dari environment variables server.
- **Temuan Peran Operator**:
  - Di `firestore.rules`, akun Operator (`indopacklestari56@gmail.com` / peran `OPERATOR`) sebelumnya tergolong `isStaff()` sehingga secara teknis dapat membaca koleksi akuntansi `jurnal`, arus kas `cashflow_transactions`, dan utang/piutang `debts`.
  - **Perbaikan**: Dibuat fungsi pembatas `isOperator()` di `firestore.rules`. Operator sekarang secara eksplisit ditolak untuk membaca atau menulis koleksi `jurnal`, `cashflow_transactions`, dan `debts`.
- **Hash commit**: `2c33e13` (repo `gudang-admin-native-kotlin`)
- **Test yang ditambah**: Verifikasi pemisahan rute operator di `cek.test.js` dan suite test.

---

## 2. Hasil Pengujian Terakhir

- **`flutter analyze`**:
  ```
  Analyzing gudangku_flutter...
  No issues found! (ran in 77.1s)
  ```
- **`flutter test` (suite penuh)**:
  ```
  01:26 +610: (tearDownAll)
  01:26 +610: All tests passed!
  ```
- **Functions (`npm test` di `gudang-admin-native-kotlin/functions`)**:
  ```
  ✔ tanggal dd/MM/yyyy dan ISO
  ✔ pesan dipilah per peran
  ✔ validasiFile: format diizinkan jpg, jpeg, png, pdf
  ✔ validasiFile: batas ukuran 5 MB
  ✔ cekBatasUpload: reset bila lewat 1 jam
  ✔ cekBatasUpload: menolak jika mencapai 60 dalam 1 jam
  ✔ cekBatasUpload: menambah hitungan bila di bawah batas
  ✔ buatSignature: menghasilkan hash SHA-1 yang konsisten dengan parameter berurutan
  ℹ tests 8, pass 8, fail 0
  ```
- **Toko Web (`npm test` di `indopack-cup-store`)**:
  ```
  ✔ urlKecil menambah transformasi pada foto Cloudinary
  ✔ urlKecil tidak mengubah selain foto Cloudinary
  ✔ urlKecil tidak menumpuk transformasi
  ✔ unggahDataUrl mengirim preset dan folder, lalu mengembalikan alamat
  ✔ unggahDataUrl melempar error kalau gagal, tidak diam-diam
  ✔ products API: menyetel Cache-Control public s-maxage untuk pengunjung dan mendukung limit
  ✔ brands API: menyetel Cache-Control public s-maxage untuk pengunjung dan mendukung limit
  ✔ JWT service account bertanda tangan RS256 dan berisi scope datastore
  ✔ tokenAkses gagal jelas kalau env belum diatur
  ✔ form pesanan menulis prospek dengan Authorization Bearer dari service account
  ✔ rate limit per IP: menolak pesanan ke-6 dalam 10 menit
  ✔ verifikasi Turnstile di server toko: menolak jika secret aktif tapi tanpa token
  ✔ verifikasi Turnstile di server toko: memverifikasi ke siteverify Cloudflare
  ℹ tests 13, pass 13, fail 0
  ```

---

## 3. Tangkapan Layar (Lebar 360)
Tugas ini tidak mengubah tata letak form/layar Flutter (hanya modul background helper). Suite `tampilan_test.dart` (lebar 360) telah dirender dan dijalankan penuh, mencakup:
- `build/tampilan/login.png`
- `build/tampilan/dashboard_admin.png`
- `build/tampilan/invoices.png`
- `build/tampilan/produksi.png`
- `build/tampilan/cashflow.png`
- `build/tampilan/owner_staf.png`

---

## 4. Langkah Urut untuk Owner di Console

1. **Pasang Google Cloud Billing Budget & Alerts**:
   - Buka Google Cloud Console -> [Billing > Budgets & alerts](https://console.cloud.google.com/billing).
   - Buat budget bulanan (misal Rp 150.000), set threshold 50%, 80%, 100%, 120%, dan aktifkan email alert ke Owner.
2. **Atur Cloudflare untuk Toko Web**:
   - Pastikan DNS domain toko berstatus *Proxied* (awan oranye).
   - Buat Turnstile widget di Cloudflare Dashboard -> Turnstile, pasang `CLOUDFLARE_SECRET_KEY` di Environment Variables Vercel.
   - Buat WAF Rate Limiting Rule di Cloudflare: batasi path `/api/*` ke 30 request/10 detik per IP.
3. **Deploy Cloud Functions & Firestore Rules**:
   - Jalankan perintah deploy (lihat bagian 5).
4. **Aktifkan Email Enumeration Protection**:
   - Di Firebase Console -> Authentication -> Settings -> User actions -> centang **Email enumeration protection**.
5. **Nonaktifkan Preset Unsigned di Cloudinary**:
   - SETELAH APK Flutter baru versi ini terpasang di seluruh perangkat staf, buka Cloudinary Console -> Settings -> Upload -> Upload presets -> nonaktifkan atau hapus preset unsigned `indopack_upload`.
6. **Enforce App Check di Firebase Console**:
   - Buka Firebase Console -> App Check.
   - Daftarkan SHA-256 fingerprint Play Integrity Android dan App Attest iOS.
   - Klik **Enforce** pada Cloud Firestore, Cloud Storage, dan Cloud Functions HANYA SETELAH seluruh staf sudah memakai APK terbaru (jika di-enforce sebelum update, HP dengan app versi lama akan ditolak server).

---

## 5. Perintah Deploy untuk Owner

Jalankan dari terminal lokal owner (jangan dijalankan oleh agent):

```bash
# 1. Deploy Firestore Rules yang mengisolasi akses data operator
cd "C:\Users\juliano krizza yoga\.gemini\antigravity\scratch\gudang-admin-native-kotlin"
npx -y firebase-tools deploy --only firestore:rules --project indopack-lestari

# 2. Deploy Cloud Functions (tandaUpload, pengingatHarian maxInstances, buatAkunStafAdmin)
cd functions
npm install
cd ..
npx -y firebase-tools deploy --only functions --project indopack-lestari

# 3. Deploy Toko Web ke Vercel
cd "C:\Users\juliano krizza yoga\Downloads\indopack-cup-store (1)\indopack-cup-store"
npx -y vercel --prod
```

---

## 6. Apa yang TIDAK Dikerjakan & Pertanyaan untuk Owner

- **Yang tidak disentuh**: Sesuai aturan, file `lib/core/impor_indopack.dart`, `lib/ui/screens/impor_indopack.dart`, dan `test/zz_preview_pembukuan_test.dart` tidak disentuh sama sekali.
- **Pertanyaan untuk Owner**:
  1. *Pembuatan Akun Staf*: Apakah Owner ingin alur pembuatan akun staf di menu Owner (`buatAkunStaf`) langsung dialihkan ke Cloud Function Admin SDK (`buatAkunStafAdmin`), sehingga tombol "Allow users to sign up" di Firebase Auth console dapat kita matikan total untuk menutup celah pendaftaran akun publik?
  2. *Cloudinary API Key*: Harap masukkan `CLOUDINARY_API_KEY` dan `CLOUDINARY_API_SECRET` ke Firebase Functions environment secrets sebelum melakukan deployment `tandaUpload`.
