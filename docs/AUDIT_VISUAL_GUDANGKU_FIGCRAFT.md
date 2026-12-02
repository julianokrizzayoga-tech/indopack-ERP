# Audit visual · GudangKu FigCraft

## Kesimpulan

Layak dijadikan arah desain seluruh APK Indopack. Bahasa visualnya membantu staf memindai status, angka, dan tindakan tanpa membaca setiap baris. Nilai utamanya ada pada struktur kerja yang berulang: ringkasan, filter, daftar, lalu tindakan yang kontekstual. Terapkan sebagai sistem komponen dan keluarga layout. Dashboard, form transaksi, daftar invoice, dan konfirmasi uang memerlukan hierarki yang berbeda.

Saya membaca canvas Figma pada 12–35% dan memakai kelompok **IndoPack APK · 12 layar inti (FigCraft)** sebagai referensi utama. Deretan atas berisi varian Dashboard, Buku Kas, Tagihan, Rekonsiliasi, dan Analitik. Kontrol Figma menampilkan permintaan login untuk inspect. Hex di bawah disampel dari piksel solid screenshot canvas, ukuran diestimasi dari proporsi frame sekitar 390 satuan, dan keluarga font tidak dapat diverifikasi dari canvas. Implementasi Flutter saat ini memakai Plus Jakarta Sans dan JetBrains Mono. Itu info kode, bukan identifikasi font Figma.

[Sumber canvas Figma](https://www.figma.com/design/t2k2DsritvX1nQS94l4Cj3/GudangKu-%C2%B7-FigCraft-test?node-id=0-1)

## Bahasa visual

- **Permukaan** memakai latar abu dingin dan bidang putih. Pemisahan antarbagian berasal dari jarak, border tipis, dan bayangan rendah. Kartu membantu memindai satu entitas, misalnya satu SKU atau invoice.
- **Aksen** merah anggur dipakai untuk aksi, pilihan aktif, dan satu angka utama. Kartu Beranda/Buku Kas menggabungkan angka besar dan rincian kecil sebagai satu kelompok. Kartu stok dan invoice memprioritaskan informasi operasional.
- **Status** memakai kombinasi label, warna, ikon dan indikator progres. Stok memakai fisik/dipesan/tersedia. Invoice memakai status dan tahapan. Surat Jalan mengelompokkan pekerjaan berdasarkan tahap pengiriman. Rekonsiliasi menempatkan mutasi bank dan catatan kas berdampingan.
- **Hierarki** jelas di alur daftar ke detail. Risiko terbesar adalah kepadatan label kecil dan kartu bersarang. Saat halaman panjang, beberapa status, tahap, dan tombol bersaing untuk terlihat lebih penting.

## Palet

| Peran | Hex sampel | Penggunaan dan catatan |
|---|---|---|
| Merah utama | #8B0018 | CTA, pilihan aktif, aksen nav. Putih di atasnya sekitar 9,95:1. |
| Tint merah | #FFF0F2 | Banner tagihan, ikon, status yang perlu perhatian. Merah brand dan warna galat perlu token terpisah. |
| Teks utama | #101828 | Judul, nilai, identitas. Terhadap latar #F4F5F7 sekitar 16,27:1. |
| Latar layar | #F4F5F7 | Membedakan kanvas dari kartu putih. |
| Permukaan | #FFFFFF | App bar, kartu, navigasi, sheet. |
| Permukaan sekunder | #F2F4F7, #F3F4F6 | Field, panel dalam, track progres, filter. Gunakan satu token per peran. |
| Batas | #E4E7EC, #EAECF0 | Divider dan outline rendah. Kontras border fokus perlu dicek tersendiri. |
| Sukses | #0D8A44 dan #EAF8F0 | Stok tersedia, kas masuk, status cocok. Hijau sampel terhadap putih sekitar 4,43:1 dan terhadap tint hijau 4,05:1. Gunakan hijau teks lebih gelap untuk label kecil. |
| Peringatan | #FEF0C7 | Latar chip terlambat atau menunggu. Tetapkan foreground gelap sesuai kontras. |
| Informasi | #EFF8FF | Banner referensi invoice, reservasi, dan informasi proses. |

Kode APK saat ini menggunakan merah #B61722 dan latar hangat #F7F5F0. Jika meniru arah canvas, tetapkan satu palet untuk seluruh komponen dan mode terang lebih dulu, lalu validasi token semantik mode gelap secara terpisah.

## Tipografi dan spacing

Proporsi layar referensi menunjukkan margin horizontal sekitar 16, padding kartu sekitar 12–16, gap antar kartu sekitar 8–12 dan gap antar seksi sekitar 16–24. Gunakan skala implementasi 4, 8, 12, 16, 20, 24, 32. Radius kartu reguler sekitar 12–16, input dan tombol 8–12, chip pil. Dashboard varian atas punya kartu dengan satu sudut yang lebih ekspresif. Simpan karakter itu untuk ringkasan tertentu.

Skala yang disarankan untuk APK, dalam dp:

| Peran | Ukuran / tinggi baris | Tebal |
|---|---|---|
| Angka hero | 28–32 / 34–40 | 700–800 |
| Judul layar | 20–22 / 26–28 | 700–800 |
| Judul seksi | 16 / 22 | 700 |
| Nama pelanggan, SKU, dan nilai dalam daftar | 14–16 / 20–22 | 600–700 |
| Isi dan label form | 13–15 / 18–22 | 400–600 |
| Metadata, waktu, SKU, chip | 12 / 16 | 400–600 |

Gunakan angka tabular untuk nominal/qty jika font mendukungnya. Kode invoice bisa memakai gaya metadata tersendiri. Jangan kecilkan nominal panjang agar muat. Beri ruang, atur wrap pada keterangan, dan pakai perataan angka yang konsisten. Tombol di beberapa kartu tampak sekitar 28–34 dp secara visual. Pastikan area interaksi aktual minimal 48 dp, khususnya filter, ikon, akselerator qty, tombol catat bayar, dan tindakan rekonsiliasi. Uji ukuran teks diperbesar di lebar 360 dp.

## Inventaris komponen

| Keluarga | Komponen yang terlihat | Aturan penggunaan |
|---|---|---|
| Navigasi | App bar identitas, app bar kembali, aksi icon, badge notifikasi, avatar, bottom nav lima tujuan, tab Cashflow, segmented control | Satukan peran ikon dan label. Satu indikator aktif. Peta rute mengikuti produk aktual. CTA layar dan nav tidak menutupi konten atau keyboard. |
| Aksi | Tombol solid, outline, tonal, tombol ikon, CTA mengambang, CTA penuh, strip simpan | Primary mengikuti tindakan tahap ini. Aksi alternatif tetap terbaca. Definisikan loading, disabled, dan fokus. Gunakan label konsekuensi untuk uang/stok. |
| Pencarian dan filter | Search field, chip jumlah/status, pilihan bertingkat, rentang waktu | Beri state kosong dan reset filter. Teks placeholder sesuai field yang benar-benar bisa dicari. |
| Kartu ringkasan | Hero kas/pesanan, saldo rekening, jumlah stok, proyeksi saldo, ring workload, sparkline | Satuan, periode, dan arti angka terlihat. Grafik hanya untuk data yang bisa diinterpretasi. |
| Kartu entitas | SKU, invoice, pengiriman, transaksi, supplier, customer, rekening | Identitas dan status dulu. Angka utama mudah dibandingkan antarkartu. Hindari membungkus tiap nilai dalam kartu tambahan. |
| Status | Pill, badge count, banner, progress bar, stepper, checklist, ikon status | Selalu ada label. Gunakan warna per arti. Setiap tahap dapat dibaca dan tahap aktif punya nama, termasuk saat aksesibilitas aktif. |
| Form | Field nominal, prefix Rp, stepper qty, jumlah cepat, pilihan rekening, tanggal, switch, textarea, upload | Label tetap terlihat saat diisi. Error per field. Simpan draf dan cegah submit ganda sesuai perilaku yang tersedia. |
| Sheet | Scrim, handle, judul, tutup, field, sticky CTA | Scroll saat keyboard terbuka. Pisahkan form panjang sebagai layar bila review sulit pada sheet. |
| Rincian | Item barang, item sablon, subtotal/total, riwayat termin, informasi kontak, tombol PDF | Label dan nilai terpisah. Riwayat dan aksi pembayaran mengikuti status finansial nyata. |
| Rekonsiliasi | Ringkasan total/cocok/selisih, filter, pasangan mutasi dan kas, konfirmasi serta pencocokan manual | Samakan posisi rekening, arah, tanggal, nominal, dan referensi. Hanya kandidat yang sah dapat dikonfirmasi. |

## Evaluasi 12 frame

| Frame | Pertahankan | Perbaiki saat diterapkan |
|---|---|---|
| Beranda | Aksi cepat dan Perlu Tindakan muncul sebelum daftar aktivitas panjang. | Tampilkan alasan dan tindakan dalam tiap kartu tugas. Pastikan prioritas keuangan, stok dan produksi mudah dipahami. |
| Stok Gudang | Fisik/dipesan/tersedia berdampingan, dipisah per kategori. | Nyatakan satuan dan ambang minimum. Hindari memaknai warna progres sebagai satu-satunya indikator. |
| Restock Barang Masuk | Qty dan proyeksi saldo ada dalam satu blok sebelum detail transaksi. | Bedakan diterima, ditolak dan saldo akhir melalui label. Tegaskan mode manual versus impor. |
| Invoices | Nomor, pelanggan, status dan nilai terbaca dalam urutan konsisten. | Bedakan status pembayaran dari tahap produksi. Uji nama panjang dan area sentuh chip. |
| Detail Invoice | Identitas, tahap, pembayaran dan aksi pengiriman dekat konteksnya. | Beri satu tindakan dominan sesuai tahap dan pisahkan informasi status stok dari status bayar. |
| Buat Invoice | Produk, alamat, konfigurasi dan termin dikelompokkan. | Sticky total perlu tetap terlihat tanpa menutup field. Layar harus tetap bekerja dengan keyboard dan pesan validasi. |
| Surat Jalan | Siap kirim, sedang jalan, dan selesai dibedakan. | Tonjolkan alasan dokumen belum bisa dikirim dan tindakan yang tersedia per status. |
| Cashflow · Buku Kas | Total, saldo per rekening, dan riwayat memberi gambaran operasional cepat. | Kontras kas masuk/keluar ikut memakai tanda plus/minus dan label. Jangan batasi ke tiga rekening di layout. |
| Tambah Transaksi Kas | Pilihan arah, nominal dan rekening muncul sebelum bukti dan simpan. | Uji keyboard, fokus input, upload gagal, dan status simpan. Label transaksi harus cocok dengan ledger. |
| Transfer Antar Rekening | Asal dan tujuan terlihat terpisah. | Pastikan kedua rekening, nominal, dan dampak saldo terlihat sebelum konfirmasi dan tunjukkan transfer internal secara jelas. |
| Tagihan & Piutang | Ringkasan jatuh tempo dan aksi pelunasan dekat daftar. | Variasikan kondisi belum lunas, sebagian, lunas, dan terlambat. Tampilkan tanggal acuan nominal. |
| Rekonsiliasi Bank | Perbandingan bank versus kas paling cocok untuk keputusan operasional. | Cocok, ambigu, selisih dan sudah diproses perlu perlakuan berbeda. Pertahankan konteks rekening dan periode saat filter berubah. |

Mockup memperlihatkan contoh pilihan termin, pembacaan bukti, dan auto-matching. Saat desain ulang, periksa bahwa label dan tindakan sesuai fitur yang benar-benar tersedia. Contoh di canvas tidak menetapkan aturan baru seperti DP wajib atau perubahan cakupan OCR.

## Cara memperluas desain

1. Buat halaman **Fondasi** di FigCraft lokal: token, komponen, state dan contoh data panjang. Cocokkan dengan widget Flutter yang sudah tersedia seperti GkPage, GkCard, GkField, GkButton, ChoiceTag, dan Pill.
2. Validasi empat arketipe terlebih dulu pada 360/390 dp: Beranda, Daftar/Detail Invoice, Buat Invoice, dan Rekonsiliasi. Tambahkan satu layar operator agar kepadatan serta izin peran diuji. Sertakan kosong, gagal, offline, akses ditolak, teks besar, dan loading.
3. Lanjutkan batch per domain: Penjualan/Pengiriman, Stok/Produksi/Pembelian, Kas/Bank/Piutang, lalu Laporan/Kontak/Pengaturan. Ambil inventaris dari rute dan sheet Flutter aktif.
4. Untuk web, gunakan token dan pola status yang sama. Gunakan sidebar, tabel yang mudah dibandingkan dan panel detail sesuai lebar, dengan uji 1024/1440. Layout HP dan desktop berbagi struktur informasi, sementara ukuran dan interaksi mengikuti perangkat.
5. Sebelum implementasi, minta persetujuan terhadap frame FigCraft. Uji tugas inti: menemukan invoice, mencatat transaksi pada rekening yang benar, memilih kandidat rekonsiliasi dan membuat surat jalan. Catat salah klik, waktu, dan informasi yang terlewat.
