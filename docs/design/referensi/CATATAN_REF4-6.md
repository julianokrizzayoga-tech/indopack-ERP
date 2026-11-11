# Catatan referensi ref4–ref6 (dari Threads, dipilih owner 11 Nov 2026)

Hanya untuk gaya dan pola tata letak. Jangan menyalin merek, logo, teks, atau data contoh. Isi layar harus data dan fitur Indopack
yang sudah ada. Sumber: dua postingan Threads (rekaman layar app money tracker Kotlin, dan dashboard web "Elera" dari @nazmijavier).

## ref4 — dashboard web (Billing & Claims) → untuk dashboard admin web 1440/1024 dan layar Piutang/Uang di web
- Sidebar kiri dengan kelompok bernama kecil (Operations/Clinical/Revenue). Menu aktif = pil terisi warna aksen dengan lencana jumlah.
- Bilah atas: judul halaman kiri; pencarian (⌘K), ikon, satu tombol utama "Baru".
- Tab segmen dengan lencana hitungan.
- **Satu kartu berisi 4 metrik** berjajar (ikon kotak, label, angka besar, chip perubahan). Bukan 4 kartu terpisah.
- **Umur piutang** sebagai 4 kolom (0–30, 31–60, 61–90, >90 hari): pil warna di atas tiap kolom, jumlah, chip status singkat, dan perkiraan tertagih.
- Tabel dengan kolom status berupa chip warna (sehat / tertahan).
- Rel kanan: "Siapa yang berutang" (pecahan dua kotak), **"Kerjakan dulu"** (daftar tindakan dengan tombol Act), dan "Terkumpul bulan ini" (bar bertumpuk dengan rincian sumber).
- Satu kalimat penjelas berlatar lembut di bawah tabel (insight).
- Padanan Indopack: umur piutang per customer; "Kerjakan dulu" = Perlu Tindakan; KPI = piutang terbuka, kas masuk bulan ini, rata-rata hari bayar; "Terkumpul" dirinci per rekening/metode.

## ref5 — HP: Dompet dengan logo bank → untuk tab Uang / kas (cashflow)
- Total saldo semua akun besar di atas. Kartu rekening bisa digeser ke samping, berwarna sesuai bank, logo di pojok kanan atas, nama akun, jenis (Rekening Utama/Tabungan), saldo, ikon mata (sembunyikan saldo).
- Dua tile aksi cepat (Transfer = pindah saldo, Akun baru).
- Daftar "Akun & Rekening": logo bulat, nama, saldo di kanan, jenis di bawah saldo.
- Di daftar transaksi, tiap baris punya chip kecil berlogo bank (mis. "Bank BCA").
- Padanan Indopack: rekening BCA/lainnya, DANA, Kas Tunai di tab Uang; chip rekening di tiap baris kas; pindah saldo antar rekening yang sudah ada.

## ref6 — HP: Laporan (donut) dan Beranda/Aktivitas → untuk Beranda, Aktivitas kas, Laporan
- Beranda: total saldo besar, dua kartu Pemasukan/Pengeluaran, chip "ringkasan siap", transaksi dikelompokkan per hari dengan total harian, baris = ikon kategori + judul + chip bank + nominal berwarna (+ hijau / − merah) + jam.
- Aktivitas: kalender bulan dengan titik penanda hari ada transaksi, lalu daftar per hari.
- Laporan: donut dengan total di tengah, daftar kategori dengan bar persentase dan chip perubahan vs bulan lalu; saklar bar/donut; pemilih bulan.
- Navigasi bawah: 4 item + tombol tengah "+" (Catat).

## Aturan dari kritik komentar (supaya tidak terlihat seperti buatan AI)
- Tanpa bayangan berat. Pakai garis tipis 1 px dan perbedaan warna latar. Bayangan paling banyak satu lapis lembut dan konsisten.
- **Setiap warna dan bar punya arti yang tertulis** (legenda atau label). Bar hijau harus jelas mewakili apa. Persentase harus dihitung dari data yang sama dengan angkanya.
- Angka di desain adalah angka contoh yang masuk akal dari data Indopack, bukan angka acak.

## Logo bank
- Logo resmi bank adalah merek dagang. **Agy tidak boleh menggambar atau mengarang logo.** Pakai ikon monogram bulat seragam (inisial bank + warna bank) sebagai pengganti.
- Kalau owner menaruh file logo yang sah di `docs/design/aset/bank/` (mis. `bca.svg`), pakai itu.
