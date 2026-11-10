# Tugas agy — Keamanan & anti-boncos (rate limit, captcha, App Check)

Dari: Claude Code. Ikuti `.agents/rules/indopack-standar-agy.md`. Pakai skill `cloudflare` dan `security-and-hardening`.
Repo: app `C:\src\gudangku_flutter`, rules/functions di repo Kotlin
`C:\Users\juliano krizza yoga\.gemini\antigravity\scratch\gudang-admin-native-kotlin`, toko web
`C:\Users\juliano krizza yoga\Downloads\indopack-cup-store (1)`. JANGAN deploy apa pun; tulis perintah deploy untuk owner.

## Kondisi sekarang (hasil cek Claude 2026-11-10)
- Tidak ada server sendiri: app bicara langsung ke Firestore. Firestore rules sudah menolak non-staf (prospek publik sudah ditutup).
- `storefront/{doc}` dibaca publik (`allow read: if true`) → bot bisa menyedot kuota baca Firestore (biaya).
- Upload foto ke Cloudinary memakai **unsigned preset** (`lib/core/cloudinary_helper.dart`) → siapa pun yang membongkar
  APK bisa upload sepuasnya ke akun Cloudinary (biaya/bandwidth).
- Belum ada Firebase App Check, belum ada `storage.rules` di repo.
- Login email/password Firebase aktif; akun non-staf tidak dapat data (rules), tapi pendaftaran API terbuka.

## Prinsip
Captcha saja tidak cukup; pertahanan berlapis di SERVER. Untuk skala Indopack (3–5 pengguna) tidak perlu Redis/Kong/Arkose:
padanannya yang native dan murah adalah Firebase App Check (reCAPTCHA Enterprise berskor / Play Integrity) + rules +
Cloud Function kecil + Cloudflare (WAF rate limit + Turnstile) di depan toko web.

## Tugas
K1. **App Check** di app Flutter (`firebase_app_check`): Android = Play Integrity, iOS = App Attest, web = reCAPTCHA
    Enterprise. Mode debug untuk test. Tulis langkah owner untuk "Enforce" di Firebase Console (Firestore, Storage, Functions)
    SETELAH app baru terpasang di semua HP.
K2. **Upload Cloudinary bertanda tangan**: Cloud Function `tandaUpload` (callable, wajib login staf + App Check) yang
    mengembalikan signature; app memakai signed upload. Batasi per user (mis. 60 upload/jam, hitung di Firestore
    `batas_upload/{uid}`) dan ukuran/format (jpg/png/pdf ≤ 5 MB). Tulis langkah owner menonaktifkan unsigned preset.
K3. **Toko web di belakang Cloudflare**: dokumen langkah (domain → Cloudflare proxy), aturan WAF rate limiting per IP untuk
    halaman/API toko, cache halaman katalog di edge supaya pembacaan Firestore minim. Form publik apa pun di toko
    (kontak/penawaran) memakai **Turnstile** dengan verifikasi token di server toko (`siteverify`), BUKAN di browser,
    ditambah rate limit per IP di server toko.
K4. **storefront**: toko membaca katalog lewat server/edge cache (bukan langsung dari browser ke Firestore) atau batasi
    query (`limit`), sehingga bot tidak bisa memicu ribuan pembacaan.
K5. **Firebase Auth**: aktifkan "email enumeration protection"; catat apakah "user sign-up" bisa dimatikan tanpa merusak
    `buatAkunStaf` (kalau merusak, pindahkan pembuatan akun staf ke Cloud Function admin SDK — tanya owner dulu).
K6. **Pagar biaya**: langkah owner memasang budget alert GCP/Firebase dan `maxInstances` pada Cloud Functions.
K7. Audit bug keamanan cepat (skill `security-and-hardening`): secrets di repo (API key yang bukan kunci publik Firebase),
    rules per peran, data operator. Tulis temuan, perbaiki yang jelas dengan test.

## Kriteria selesai
Per tugas satu commit + test bila ada kode; analyze/test hijau; laporan `docs/LAPORAN_AGY_KEAMANAN_2026-11.md` berisi:
yang diubah, yang harus owner lakukan di console (urut), perintah deploy, risiko yang tersisa.
