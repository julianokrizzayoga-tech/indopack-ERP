# Aturan kerja kode (Indopack Lestari)

Berlaku untuk semua perubahan di repo ini. Tujuannya: kode bisa diperbaiki tanpa membongkar semuanya.

## Aturan owner: jangan menambah tanpa diminta

Kerjakan hanya yang diminta owner. Jangan menambah fitur, kolom, layar, notifikasi, atau perubahan tampilan yang tidak diminta. Jangan menebak apa yang owner butuhkan. Kalau permintaan bisa dibaca dua cara, atau ada ide tambahan, tanyakan dulu sebelum mengubah kode.

## Satu perubahan, satu langkah

1. **Fitur baru masuk modul kecil sendiri.** Logika di `lib/core/<fitur>.dart`, layar di `lib/ui/screens/<fitur>.dart`. Jangan menambah logika bisnis baru ke `indopack_repository.dart`; pakai `extension` di modul fitur. Di file lama, cukup sentuh titik sambungnya (field, sinkron, rute, menu).
2. **Batasi perubahan per langkah.** Satu commit untuk satu hal. Pisahkan: logika dan test dulu, baru layar. Jangan mencampur refactor dengan fitur atau perbaikan bug.
3. **Setiap langkah diuji sebelum lanjut.** Tambah test sederhana untuk perilaku baru, lalu jalankan `flutter analyze` dan `flutter test`. Perubahan layar juga dirender di lebar 360 (`test/tampilan_test.dart`) dan dilihat hasilnya.
4. **Commit hanya kalau hijau.** Cek hasil test dulu; jangan menyambung commit lewat `| grep ... &&`, karena pipa bisa menyembunyikan kegagalan. Kalau gagal, perbaiki dulu.
5. **Simpan ke git sebelum langkah berikutnya.**

## Clean code, tanpa spaghetti

- Fungsi pendek dengan satu tugas. Pisahkan perhitungan murni (mudah diuji) dari akses data dan UI.
- Nama jelas, memakai istilah bisnis yang sudah dipakai di kode.
- Pakai ulang yang sudah ada; jangan menyalin logika. Aturan bisnis ditulis di satu tempat.
- Layar baru memanggil fungsi modul, tidak menghitung sendiri dari `gk.db.store`.
- Jangan menelan error dengan `catch` kosong di alur uang, stok, atau sinkron. Tampilkan atau catat errornya.

## Refactor

- Refactor bertahap, tidak mengubah perilaku, dan dijaga test yang sudah ada. Satu domain per commit.
- Saat menyentuh kode lama yang berantakan, rapikan bagian yang disentuh saja, di commit terpisah.
- Utang yang diketahui: `indopack_repository.dart` terlalu besar, `perluTindakan` dan `getDashboardMetrics` terlalu panjang, banyak `catch` kosong, banyak layar mengakses `gk.db.store` langsung. Pindahkan per domain ke modul saat disentuh.

## Saat melapor

Sebutkan apa yang diuji dan hasilnya, serta apa yang belum diuji. Kalau ada pelanggaran aturan ini, sebutkan terus terang.
