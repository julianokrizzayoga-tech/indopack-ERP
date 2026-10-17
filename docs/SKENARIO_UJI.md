# Skenario Pengujian GudangKu Admin v3.0.0

Cara pakai: kerjakan berurutan dengan data uji (nama berawalan "TES"), centang yang lolos, catat yang gagal di kolom Catatan.
Setelah semua selesai, data uji bisa dibatalkan / dihapus.

**Persiapan**
- HP A = HP utama (login akun Owner, dipakai transaksi). HP B = HP pemantau (login akun staf, mis. rafkazrul).
- Rules Firestore sudah di-deploy, kedua HP sudah versi 3.0.0.
- Buat barang uji: `TES-CUP16` (harga beli 1.000, jual 1.400, stok 0, MOQ 1000, stok min 1000, maks 3000, area cetak 8x6) dan `TES-LID` (tutup, beli 120, jual 150, MOQ 0).
- Buat customer uji: `TES Kopi A` (tanpa izin produksi tanpa DP).

---

## 1. Pembelian: saran restock → PO → barang masuk → faktur → bayar

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 1.1 | Buka Beranda | "Barang perlu restock" muncul (TES-CUP16 stok 0 < min 1000) | | |
| 1.2 | Restock → kartu Saran Restock | TES-CUP16 disarankan 3.000 pcs | | |
| 1.3 | Barang Masuk TES-CUP16 3.000 pcs @1.000, opsi Tempo, ongkir pabrik 30.000 | Stok 3.000; utang supplier "Menunggu Faktur"; kas keluar ongkir 30.000 | | |
| 1.4 | Hutang Piutang → lengkapi faktur supplier | Status faktur TERBIT, jatuh tempo dihitung dari tanggal faktur | | |
| 1.5 | Bayar utang supplier penuh (transfer + bukti) | Utang Lunas; kas keluar 3.000.000 | | |
| 1.6 | Saran Restock lagi | TES-CUP16 tidak muncul lagi | | |

## 2. Pesanan normal: DP → produksi → QC → kirim → lunas

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 2.1 | Buat Invoice TES Kopi A: TES-CUP16 1.000 pcs + tutup TES-LID 1.000, sablon 1 warna, ukuran logo 6x4, desain diunggah | Kartu Body + Tutup = Rp 1.550/pcs; badge margin tampil; tidak ada peringatan logo | | |
| 2.2 | Isi ukuran logo 9x4 | Muncul peringatan merah "lebih besar dari area cetak cup 8x6", lalu kembalikan ke 6x4 | | |
| 2.3 | Konfirmasi tanpa DP | Invoice terbit; Beranda "Pesanan menunggu DP" +1; belum ada task produksi | | |
| 2.4 | Catat DP 50% transfer TANPA bukti | Ditolak (bukti wajib) | | |
| 2.5 | Catat DP 50% dengan bukti | Kas masuk; task produksi otomatis muncul (catatan berisi "Logo 6x4 cm") | | |
| 2.6 | Produksi → Selesai: coba tekan Selesai tanpa centang QC | Tombol tidak aktif | | |
| 2.7 | Centang 4 poin QC, reject 20 pcs, Selesai | Catatan task "Reject 20 pcs • QC lulus (4/4)"; stok cup −20; utang jasa sablon Iqbal = (1.000+20) × 35 | | |
| 2.8 | Buat surat jalan & kirim | Status pesanan berjalan sesuai alur | | |
| 2.9 | Catat ongkir kirim 25.000 di Detail Pesanan | Kas keluar kategori Ongkir Pengiriman | | |
| 2.10 | Pelunasan (pembayaran ke-2) | Invoice Lunas | | |
| 2.11 | Detail Pesanan → kartu Laba Pesanan (Owner) | Harga jual − modal cup & tutup − sablon − ongkir − reject = laba; angka masuk akal | | |

## 3. Approval Owner (margin & MOQ)

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 3.1 | Di HP B (staf) buat invoice TES-CUP16 harga jual 1.050 (margin < 10%) | Masuk "Menunggu Persetujuan"; stok belum terpotong | | |
| 3.2 | Di HP B coba setujui | Tombol nonaktif / ditolak | | |
| 3.3 | Di HP A (Owner) setujui | Invoice Disetujui; stok terpotong; muncul juga di HP B | | |
| 3.4 | Buat invoice 500 pcs (di bawah MOQ 1000) | Perlu persetujuan Owner | | |
| 3.5 | Tolak salah satu invoice yang sudah ada DP-nya | DP jadi kredit customer | | |

## 4. Kelebihan bayar & kredit customer

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 4.1 | Invoice 1.000.000, bayar 1.100.000 | Lunas; kredit customer 100.000 tercatat | | |
| 4.2 | Invoice baru customer yang sama → pakai kredit retur | Tagihan berkurang 100.000; kredit habis | | |

## 5. Batal & retur

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 5.1 | Batalkan pesanan yang produksinya sudah jalan, isi 300 pcs sudah disablon | Diminta refund dulu kalau ada pembayaran; 300 pcs jadi kerugian (scrap), sisanya kembali ke stok | | |
| 5.2 | Retur 100 pcs "bisa dijual" | Stok bertambah 100 | | |
| 5.3 | Retur 50 pcs rusak/berlogo | Stok tidak bertambah; tercatat kerugian | | |
| 5.4 | Retur dari pesanan yang fee marketing-nya sudah dibayar | Fee terkoreksi; kelebihan fee jadi piutang ke marketing | | |

## 6. Stok: sesi opname

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 6.1 | Stok → Sesi Opname, isi TES-CUP16 (fisik beda 10) dan TES-LID (sama) | Selisih tampil merah untuk TES-CUP16 | | |
| 6.2 | Tutup dialog, buka lagi | Hitungan masih ada | | |
| 6.3 | Terapkan | "1 barang disesuaikan"; stok TES-CUP16 sesuai fisik | | |

## 7. Biaya, modal, aset

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 7.1 | Kas masuk "Setoran Modal" 5.000.000 | Tidak dihitung sebagai laba | | |
| 7.2 | Kas keluar kategori "Biaya Aset" 1.200.000 "Mesin press" | Jadi Aset Tetap; tiap akhir bulan penyusutan 25.000 | | |
| 7.3 | Kas keluar "Biaya Aset" 157.000 "Screen sablon" | Langsung jadi biaya (di bawah Rp 500 rb) | | |
| 7.4 | Kas keluar listrik 200.000 | Biaya operasional | | |

## 8. Laporan & akuntansi

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 8.1 | Laporan → kartu Laporan Keuangan bulan ini | Pendapatan, beban, laba bersih terisi; daftar laba per pesanan berisi pesanan uji | | |
| 8.2 | Cek Konsistensi | "Jurnal seimbang" dan "Kas & Bank vs Cashflow" Cocok. Selisih lain dicatat (wajar untuk data lama) | | |
| 8.3 | Ekspor Buku Kas | Ada sheet Laba Rugi, Neraca, Neraca Saldo, Jurnal Umum, Buku Besar, Cek Konsistensi; total debit = kredit | | |
| 8.4 | Jurnal Umum: cari pesanan yang dibatalkan (5.1) | Jurnal lama tetap ada + jurnal "Pembalik" | | |
| 8.5 | Ekspor Master List | Satu baris per cup + tutup; Modal Cup/Tutup/Sablon/Ongkir dari biaya nyata | | |
| 8.6 | Tombol ‹ di kartu laporan | Bulan lalu tampil | | |
| 8.7 | Tutup buku sampai akhir bulan lalu, lalu catat kas bertanggal bulan lalu | Laporan bulan lalu tidak berubah; jurnal kas baru bertanggal tanggal 1 bulan ini | | |

## 9. Dua HP & offline

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 9.1 | HP B buka Cashflow / Laporan | Data & jurnal dari HP A ikut muncul | | |
| 9.2 | Matikan data di HP A, buat invoice, nyalakan lagi | Nomor invoice berakhiran "-J" (huruf depan email); setelah online tersinkron ke HP B | | |
| 9.3 | Online, buat invoice di HP A lalu di HP B | Nomor urut, tidak dobel | | |
| 9.4 | Jual barang di HP A dan HP B hampir bersamaan | Stok di kedua HP sama setelah sinkron (tidak saling timpa) | | |
| 9.5 | HP B (staf) hapus transaksi kas | Ditolak | | |

## 10. Beranda, CRM, impor, backup

| # | Langkah | Hasil yang diharapkan | ✓ | Catatan |
|---|---|---|---|---|
| 10.1 | Beranda → Perlu Tindakan, ketuk tiap baris | Membuka menu yang benar | | |
| 10.2 | Customer → Prospek → tambah "TES Prospek" follow-up kemarin | Muncul di Perlu Tindakan "Follow-up prospek" | | |
| 10.3 | Ubah tahap, Chat WA, Jadikan Customer | WA terbuka; customer baru dibuat; tahap Deal | | |
| 10.4 | Customer → Impor → pilih Excel Master List lama | "X customer terbaca, Y baru"; nama yang sudah ada tidak dobel | | |
| 10.5 | Buat Invoice untuk customer yang pernah pesan | Galeri desain lama muncul, ketuk = desain terpakai | | |
| 10.6 | Pengaturan → Backup → simpan ke Drive; lalu Restore dari file itu | Data kembali seperti saat backup | | |
| 10.7 | Kalau app pernah tertutup paksa / error, cek Firebase Crashlytics keesokan harinya | Laporan crash muncul | | |

---

Hasil: ___ dari ___ lolos. Kirim daftar yang gagal (nomor + catatan + screenshot) untuk diperbaiki.
