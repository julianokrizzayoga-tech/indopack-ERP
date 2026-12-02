# Panduan Rilis, Uji Lapangan Staf, & Rollback — PT IndoPack Lestari

Dokumen ini melengkapi 8 indikator kesiapan rilis produksi APK (`com.gudangku.admin`) dan Web Admin (`https://indopacklestari.com/admin`).

---

## 1. Checklist Uji Perangkat Nyata (Staf Pabrik)
Uji minimal pada **2 HP Android** yang benar-benar dipakai staf di pabrik (dengan jaringan Wi-Fi pabrik & data seluler):

- [ ] **Login & Hak Akses**:
  - Akun **Owner**: bisa akses Persetujuan, Laporan, Pembukuan, Impor, Koreksi Stok, Hutang/Piutang.
  - Akun **Admin**: bisa buat invoice, input barang masuk/keluar, surat jalan, cek stok; **tidak** bisa bypass persetujuan Owner.
  - Akun **Operator**: hanya melihat tugas produksi & update progres/opname sesuai batas peran.
- [ ] **Alur Inti End-to-End**:
  - [ ] Buat pesanan/invoice -> persetujuan tanpa DP oleh Owner -> cek stok terpotong FIFO.
  - [ ] Produksi -> selesai tugas -> buat Surat Jalan -> terima barang/COD -> unggah foto bukti dari **kamera/galeri HP**.
  - [ ] Pembayaran & rekonsiliasi -> cek di Web Admin bahwa data sinkron dengan APK.
  - [ ] Barang masuk tanpa PO, Barang keluar manual, & Koreksi salah input -> cek Kartu Stok.
- [ ] **Ketahanan Jaringan Tidak Stabil**:
  - [ ] Matikan internet saat kirim pembayaran/surat jalan -> nyalakan lagi -> pastikan tidak ada transaksi atau mutasi stok ganda.

---

## 2. Panduan Singkat Staf (Operasional Harian)
1. **Stok & Salah Input**:
   - Barang masuk tanpa PO: buka *Stok -> pilih barang -> Barang masuk*.
   - Pemakaian internal / sampel / rusak: *Stok -> pilih barang -> Barang keluar*.
   - Salah input qty stok: *Stok -> pilih barang -> Koreksi salah input* (wajib isi alasan agar tercatat di Kartu Stok).
   - Impor mutasi harian massal: *Stok -> Impor/Ekspor -> Impor Keluar/Masuk Harian (.xlsx)*.
2. **Hutang & Piutang**:
   - Buka *Uang -> Hutang Piutang*. Gunakan filter **Semua status / Belum Lunas / Lunas** dan tombol **Impor / Unduh Excel** di kanan atas.
3. **Ekspor Pembukuan**:
   - Buka *Lainnya -> Ekspor Excel* -> pilih modul `Pembukuan format Indopack` dan periode -> klik **Unduh .xlsx** atau **Bagikan**.

---

## 3. Verifikasi Backup & Restore VPS (Checklist Admin Server)
- [ ] Pastikan backup otomatis database PostgreSQL (`pg_dump`) dan folder lampiran/bukti berjalan terjadwal di VPS.
- [ ] Catat lokasi penyimpanan backup & retensi (mis. harian lokal + salinan off-site).
- [ ] **Wajib uji restore** minimal 1 kali ke database uji (`pg_restore`) dan verifikasi jumlah tabel/baris serta keterbukaan file lampiran bukti transaksi.

---

## 4. Rencana Rollback Bila Rilis Bermasalah
1. **Hentikan distribusi APK baru**: tarik link/file APK dari grup staf.
2. **Kembalikan APK versi stabil sebelumnya**: pasang ulang APK versi rilis sebelumnya yang tersimpan di arsip rilis (pastikan `versionCode` atau instruksi uninstall-reinstall jelas bila downgrade).
3. **Rollback backend/Web di VPS**:
   - `git checkout <commit_stabil_sebelumnya>` pada server VPS, lalu restart proses Node/PM2 (`pm2 restart ...`).
   - Jika ada migrasi skema DB yang merusak, pulihkan dump PostgreSQL terakhir sebelum jam rilis.
4. **Catat insiden & kontak PIC**: laporkan ke Owner & tim teknis sebelum membuka kembali akses input transaksi.
