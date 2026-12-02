# Audit Surat Jalan, APK, dan Web Admin · 20 November 2026

## Perubahan dan temuan

- Daftar Jalan sekarang memakai status Surat Jalan untuk menemukan pengiriman. Sebelumnya pengiriman dengan ekspedisi dan resi, tetapi tanpa nama kurir, tidak muncul di tab Jalan. Aksi Diterima tersedia dari daftar dan detail pesanan pada status yang sah. Draft, batal, dan dokumen yang sudah diterima tidak menampilkan aksi itu.
- VPS menerima status pengiriman aktual APK dan Web, termasuk `TERKIRIM` dan `DALAM_PENGIRIMAN`. Status siap kirim dan proses belum memenuhi syarat penerimaan. Uji COD mencakup invoice hilang, invoice draft, surat jalan batal, periode terkunci, slot ketiga sudah terpakai, serta replay penerimaan dengan satu pembayaran, satu kas dan satu jurnal.
- Aturan Owner menyatakan stok cup sablon keluar pada hari produksi selesai. Jalur `kirimPesanan` masih memanggil pengurangan stok saat serah terima jika kondisi pengecualian pembukaan tidak terpenuhi. Ini temuan kode yang perlu direkonsiliasi lintas produksi, pengiriman sebagian, impor pembukaan dan VPS. Perbaikan Surat Jalan kali ini tidak menggeser waktu posting stok.

## Bukti saat audit

| Pemeriksaan | Hasil dan batas |
|---|---|
| Analyzer Flutter | Tidak ada masalah. Log `build/audit_sj_analyze.log`. |
| Suite Flutter | 765 lulus, 1 dilewati, 0 gagal. Log `build/audit_sj_flutter.log`. |
| Suite backend VPS | 32 lulus, 0 gagal. Log `build/audit_sj_node.log`. |
| UI 360 dp dan teks 130% | Putaran awal menemukan teks Hutang Piutang terjepit, overflow tab navigasi, dan overflow badge gagal sinkron. Ketiganya diperbaiki di komponen bersama. Uji ulang mencatat 125 lulus. Log `build/audit_ui_360.log` dan `build/audit_ui_360_retest.log`. |
| Simulasi operasional | Dua skenario HTTP lulus pada Auth Emulator dan PostgreSQL sintetis dengan dua worker. Sebagian fixture stok disiapkan lewat SQL. Pemulihan memakai snapshot JSON dan verifikasi mirror. Log `build/audit_sj_operasional.log`. |
| Web Admin staging | Build ulang berhasil. Smoke Chrome lulus dan membuka Surat Jalan pada 390 serta 1280 px, memeriksa tab dan mengambil tangkapan layar kondisi kosong. Log `build/audit_sj_web_rebuild.log` dan `build/audit_sj_chrome_retest.log`. |
| APK staging | Build debug x64 dan pemasangan pada disk emulator terpisah berhasil. Smoke layar utama gagal. Diagnosis ADB menunjukkan dialog `System UI isn't responding` milik `com.android.systemui` menutupi aplikasi. Log `build/audit_sj_apk_x64.log` dan `build/audit_sj_android_fresh.log`. |

## Evaluasi visual dan tombol

- Di render Flutter dengan data pengiriman, identitas pelanggan dan resi terbaca. Tombol Catat ongkir dan PDF ada di baris pertama, dan Diterima pindah ke baris kedua. Pada 360 dp dan teks 130%, tab terakhir terpotong di tepi area gulir horizontal. Utamakan posisi tombol Diterima dan buat tab terakhir mudah ditemukan, lalu kelompokkan PDF dan foto sebagai aksi pendukung pada layar sempit.
- Chrome pada 390 dan 1280 px memperlihatkan header dan tab yang sejajar. Pada desktop konten terpusat di satu kolom dengan ruang samping luas. Web dengan daftar padat, bukti foto dan COD interaktif perlu diuji dengan fixture berisi data.
- Rencana muat dan Hitung muatan ada sebagai ikon di header. Label aksesibilitas tersedia di kode. Nama yang mudah ditemukan secara visual atau menu aksi berlabel dapat dipertimbangkan setelah diuji dengan dua staf.
- Render dan inspeksi sampel memberi bukti untuk layar dan kondisi yang diperiksa. Kesesuaian seluruh layar APK dan Web terhadap setiap frame referensi serta kelengkapan setiap aksi per peran belum terbukti lewat pengujian klik.

## Urutan sebelum produksi

1. Selaraskan tanggal mutasi stok cup sablon dan buktikan produksi selesai, pickup, kirim sebagian, serta replay tidak menghasilkan pengurangan ganda.
2. Jalankan tanpa DP, COD, upload struk massal dan akses lampiran dari layar kedua klien pada backend yang sama. Bandingkan saldo, stok, piutang dan jurnal sebelum dan sesudah.
3. Latih arsip PostgreSQL dengan `pg_dump` dan restore penuh bersama folder bukti privat. Uji upgrade APK release dan rollback sebelum cutover. WhatsApp dan BiteShip live memerlukan uji khusus terpisah dari mock.

## Tindak lanjut FigCraft dan restore native

- Dibandingkan langsung dengan frame [Surat Jalan FigCraft](ui-refs/figma/07%20%C2%B7%20Surat%20Jalan.png). Layar Flutter kini memakai tiga tab selebar kartu, tombol Diterima dominan di atas aksi sekunder, serta label Rencana muat dan Hitung muatan. Shell navigasi dan struktur daftar tetap mengikuti alur APK. Kesetaraan keseluruhan FigCraft belum dinyatakan.
- Uji widget kartu Surat Jalan dan PDF lulus di 360 dp dengan teks 130%. Periksa hasil di `build/FIGCRAFT_SURAT_JALAN_360.png`.
- Suite Flutter mencatat 766 lulus dan 1 dilewati. Analisis ulang setelah membersihkan impor redundan menghasilkan nol temuan. Log `build/figcraft_surat_jalan_full.log` dan `build/figcraft_surat_jalan_analyze_retest.log`.
- Build Web staging berhasil. Uji Chrome lulus pada 390 dan 1280 px untuk tab dan label aksi. Skenario 390 px membuka pengiriman `SJ-B2` dan form penerimaan dengan kontrol COD. Bukti `build/staging-auth/web-surat-jalan-penerimaan-390.png`. Skenario berhenti pada verifikasi form.
- Simulasi HTTP dua worker lulus dengan upload bukti privat, baca dari worker kedua, penolakan Operator, dan replay batch dengan satu transaksi serta satu jurnal. Ini masih pengujian layanan. Alur layar APK ke Web perlu pengujian tersendiri.
- `pg_dump` dan `pg_restore` 18.7 berhasil memulihkan database sintetis ke target terpisah. Snapshot data cocok dan referensi transaksi menunjuk ke lampiran hasil restore dengan SHA-256 yang sama. Lihat `build/figcraft_sj_operasional_native.log`. Pemulihan produksi belum dijalankan.
- Perubahan waktu stok keluar belum diimplementasikan. Rangkaian yang perlu dibuktikan mencakup posting per hasil produksi, pengurangan reservasi sebesar qty terposting, kirim sebagian tanpa posting ulang, jurnal HPP dan retur, pembukaan produksi kembali, serta kompatibilitas pesanan lama dan hasil impor pembukaan.
