---
name: aturan-kode-indopack
description: Aturan kerja kode Indopack Lestari (app Flutter gudangku). Pakai setiap kali menambah fitur, memperbaiki bug, refactor, atau menulis layar di repo ini; juga sebelum commit dan saat melapor ke owner. Mencegah spaghetti code: modul kecil, satu perubahan satu commit, test dulu, tanpa menambah yang tidak diminta.
---

# Aturan kerja kode Indopack

Sumber aturan: `AGENTS.md` di root repo. Kalau isi skill ini berbeda dengan `AGENTS.md`, ikuti `AGENTS.md`.

## 1. Sebelum mulai: kerjakan hanya yang diminta

- Jangan menambah fitur, kolom, layar, notifikasi, atau perubahan tampilan yang tidak diminta owner.
- Jangan menebak kebutuhan owner. Kalau permintaan bisa dibaca dua cara, atau ada ide tambahan, tanyakan dulu sebelum mengubah kode.

## 2. Tempat kode

- Logika fitur baru: `lib/core/<fitur>.dart`. Layar: `lib/ui/screens/<fitur>.dart`.
- Jangan menambah logika bisnis ke `indopack_repository.dart`. Pakai `extension ... on IndopackRepository` di modul fitur.
- Di file lama, sentuh titik sambungnya saja: field, sinkron, rute, menu.

## 3. Tanpa spaghetti

- Fungsi pendek, satu tugas. Perhitungan murni (mudah diuji) dipisah dari akses data dan UI.
- Nama jelas, pakai istilah bisnis yang sudah ada di kode.
- Pakai ulang yang sudah ada. Jangan menyalin logika; satu aturan bisnis ditulis di satu tempat.
- Layar memanggil fungsi modul, tidak menghitung atau membaca sendiri dari `gk.db.store`.
- Tidak ada `catch` kosong di alur uang, stok, atau sinkron. Tampilkan atau catat errornya.

## 4. Langkah per perubahan

1. Satu commit untuk satu hal. Urutan: logika + test dulu, baru layar. Refactor tidak dicampur dengan fitur atau perbaikan bug.
2. Tambah test sederhana untuk perilaku baru.
3. Jalankan `flutter analyze` dan `flutter test` (SDK: `export PATH="/c/flsdk/bin:$PATH" PUB_CACHE="C:/pubcache"`; argumen test jangan berspasi, pakai `--name "a.b"`).
4. Perubahan layar: render di lebar 360 lewat `test/tampilan_test.dart` (`flutter test test/tampilan_test.dart --dart-define=LEBAR=360`), lalu lihat PNG di `build/tampilan/`.
5. Commit hanya kalau hijau. Cek hasil test dulu; jangan menyambung commit lewat `| grep ... &&`, karena pipa bisa menyembunyikan kegagalan.
6. Simpan ke git sebelum langkah berikutnya.

## 5. Refactor

- Bertahap, tidak mengubah perilaku, dijaga test yang sudah ada. Satu domain per commit.
- Saat menyentuh kode lama yang berantakan, rapikan bagian yang disentuh saja, di commit terpisah.
- Utang yang diketahui: `indopack_repository.dart` terlalu besar; `perluTindakan` dan `getDashboardMetrics` terlalu panjang; banyak `catch` kosong; banyak layar mengakses `gk.db.store` langsung. Pindahkan per domain ke modul saat disentuh.

## 6. Saat melapor

- Sebutkan apa yang diuji dan hasilnya, serta apa yang belum diuji.
- Kalau ada pelanggaran aturan ini, sebutkan terus terang.
