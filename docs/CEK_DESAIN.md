# Cek desain: layar Flutter vs artboard Claude Design

Dibuat 2026-10-22 (Claude) dengan cara yang bisa diulang:

1. `flutter test test/tampilan_test.dart` merender 72 layar/sheet ke `build/tampilan/<nama>.png` dan menyimpan semua teksnya ke `<nama>.txt`.
2. Skrip pembanding mengambil label teks dari `design/<artboard>.dc.html` (tanpa ikon, angka, dan nilai Rp) lalu mencari label itu di teks layar.
3. Skor = label artboard yang juga tampil di layar. **Catatan:** banyak label "hilang" adalah data contoh desain (nama customer/staf seperti Kumintang, Rafka, Hendra) atau label bar navigasi bawah yang tidak ikut dirender, jadi skor 100% tidak diharapkan.

Ringkas: tampilan memakai komponen Pine Ledger yang sama (kit.dart = pine.css) dan susunan bagian mengikuti artboard. Perbedaan yang nyata dicatat di kolom Catatan.

| Artboard | Layar (PNG) | Label ada | Label artboard yang tidak tampil (termasuk data contoh) | Catatan |
|---|---|---|---|---|
| B-Dashboard | dashboard_admin.png | 29/41 | Halo, Rina / vs Kamis lalu / Siap kirim / Buat SJ / Barang datang / Terima / Tagih pelunasan / Draft / Dikirim / Dashboard / Invoices / Lainnya |  |
| B-DashboardOwner | — | — | — | belum dirender di tes (layar sama dengan Dashboard, bagian Owner tampil untuk akun Owner) |
| B-Lainnya | lainnya.png | 20/27 | Hendra Saputra / Owner / Ganti akun / Persetujuan / Dashboard / Invoices / Produksi |  |
| B-Notifikasi | notifikasi.png | 4/15 | Tandai dibaca / Semua / Tagihan / Hutang jatuh tempo besok / DP masuk · produksi bisa jalan / Tugas telat, isi alasan / Stok habis / Ingatkan pelunasan / Kemarin / Faktur belum dilengkapi / Backup otomatis berhasil | SEDERHANA: daftar dari "Perlu tindakan" + jatuh tempo, tanpa tab & tandai dibaca |
| B-QuickAdd | quick_add.png | 15/16 | Pekerjaan harian |  |
| C-Batal | batal.png | 7/9 | Cup tersablon masuk Sisa sablon Kumintang / Jumlah sudah disablon |  |
| C-BuatInvoice | buat_invoice.png | 28/43 | Buat invoice / Draft · nomor terbit saat konfirmasi / Cabang Ciledug / Cabang BSD / Diambil sendiri / Cap Flip Putih / Cap Dome Bening / Qty tutup / Cokelat Kopi / Termin DP / Deadline (otomatis) / DP dulu baru produksi / Pelunasan saat barang diterima / · perlu persetujuan Owner / Kirim ke Owner |  |
| C-CatatBayar | catat_bayar.png | 9/14 | Pembayaran ke / Metode / Ganti foto / Bukti transfer wajib. Angka diisi otomatis, cek lagi sebelum simpan. / Tunai tidak perlu bukti. Masuk ke Kas Tunai. |  |
| C-Invoices | invoices.png | 11/18 | Draft / Dikirim / Approval / Rumah Kopi Kalibata / Dashboard / Produksi / Lainnya |  |
| C-KirimWA | kirim_wa.png | 6/8 | Ketuk pesan untuk ubah. Template diatur di Pengaturan. / Lampirkan PDF invoice |  |
| C-OrderDetail | order_detail.png | 24/42 | Hijau Daun / · dikerjakan Rafka / Lihat bukti / Saat barang diterima / Ganti / Belum ada surat jalan / Retur / Laba pesanan / Owner / Penjualan / Jasa sablon Iqbal / saat lunas / Laba bersih pesanan / Margin kotor / Riwayat / Produksi dimulai / Penawaran dikirim via WA / Ingatkan |  |
| C-Retur | retur.png | 10/13 | Kembali ke stok · batch asal / Kredit pesanan berikut / Kredit tercatat di Hutang Piutang → Kredit customer, terpakai otomatis di invoice berikutnya. |  |
| C-SuratJalan | surat_jalan_sheet.png | 4/12 | Dodi / Ujang / Ekspedisi lain / Qty dikirim kali ini / Alamat / Ongkir dibebankan ke pesanan / Scan SJ / Simpan & PDF | BEDA SENGAJA: satu surat jalan per pesanan (tidak parsial); ongkir dicatat dari tombol Ongkir di detail pesanan |
| C-SuratJalanList | surat_jalan.png | 7/13 | Selesai produksi, belum ada SJ / Buat surat jalan / Kopi Lalu Lintas / Tandai diambil / Selesai minggu ini / Rumah Kopi Kalibata |  |
| D-AlasanTelat | alasan_telat.png | 2/6 | Tulis alasan / mis. tinta hijau habis, beli dulu / Daftar diatur Owner / Ubah daftar |  |
| D-AturJam | atur_jam.png | 8/12 | Jenis / Buka hari libur / Mulai / Selesai |  |
| D-Operator | tugas_saya.png | 5/14 | Sedang jalan / Kumintang Coffee · Hitam + Hijau Daun · logo baru / Isi alasan telat / Selesai / Warna, posisi, ketajaman sudah dicek / Kedai Teh Senja · menunggu DP / Selesai hari ini / Jadwal / Akun |  |
| D-Produksi | produksi.png | 13/25 | Atur jam / Owner / Bakmi Rumahan · / Dikerjakan / Telat? / Tunggu DP / Toko Kopi Jowkowee · / Jadikan urgent / Sisa sablon customer / Dashboard / Invoices / Lainnya |  |
| D-SelesaiTugas | selesai_tugas.png | 4/12 | Cup bagus / Alasan reject (wajib bila ada) / Blobor / Posisi miring / Cup cacat pabrik / Warna belang / Dikirim ke customer / Sisa sablon Kumintang |  |
| D-SisaSablon | sisa_sablon.png | 1/7 | Dipakai otomatis saat customer yang sama pesan barang & desain yang sama — jam produksi berkurang. / Kumintang Coffee / Pindah ke scrap / Toko Kopi Jowkowee / Kedai Teh Senja / Logo daun · Hijau |  |
| D-TugasDetail | tugas_detail.png | 14/25 | Hijau Daun / Screening (logo baru) / Operator / Rafka / Hutang jasa sablon ke Iqbal / Muncul di Surat jalan · Siap kirim / Disimpan untuk pesanan Kumintang berikutnya / Riwayat tugas / Cetak dimulai / Tugas dibuat dari DP masuk / Telat |  |
| D-TugasManual | tugas_manual.png | 9/13 | Operator / Rafka / Bayu / Siapa saja |  |
| D-Urgent | urgent.png | 2/7 | Kedai Teh Senja / Lewat deadline / Rumah Kopi Kalibata / Masih aman / Kabari Kedai Teh Senja via WA |  |
| E-Faktur | faktur.png | 0/12 | Faktur supplier / Foto faktur / Nomor & total dibaca otomatis / Terbaca / No. faktur / Tanggal / Qty ditagih / Harga / pcs / Total faktur (incl. PPN) / Hutang jadi / Jatuh tempo / Simpan & cocokkan | render tes memakai PO yang belum diterima (sheet benar menolak); perlu data PO diterima untuk cek visual |
| E-MasterList | master_list.png | 7/14 | Kategori, ukuran & BOM per produk jadi / Satuan / Produk jadi (BOM) / per pcs / Jasa sablon Iqbal / Cup PP Inject / Paper bowl & cup |  |
| E-POBaru | po_baru.png | 15/20 | Draft · / Habis / Ongkir pabrik (dibagi ke modal per pcs) / Rekening supplier / Simpan draft |  |
| E-PODetail | po_detail.png | 10/22 | PT Kemas Kertas Nusantara / Menunggu faktur / Hutang dicatat sementara dari harga PO / Penerimaan / Reject QC / Cocokkan pembelian / Item / Qty / Dibagi ke modal / Menunggu Faktur / Jatuh tempo / Lengkapi faktur supplier |  |
| E-ProdukDetail | produk_detail.png | 12/42 | Diameter atas / Diameter bawah / Tinggi / Kecepatan cetak / Min / max stok / Pasangan tutup / Default / Arsipkan produk / Produk arsip tidak muncul di pilihan invoice, riwayat tetap ada. / Batch FIFO / Modal / Dipakai dulu / · CV Plastik Jaya / Sisa / Modal/pcs / + ongkir / Antre / Pergerakan stok / |  |
| E-ProdukForm | produk_form.png | 25/34 | Bahan produksi / Datar / Bening / Plastik Jaya / Margin dari harga jual / Pasangan tutup / Ubah harga banyak barang / Ubah harga sekaligus / Arsipkan |  |
| E-Restock | restock.png | 11/16 | Dikirim supplier / PT Kemas Kertas Nusantara / Draft / UD Tutup Makmur / Kirim via WA |  |
| E-Stok | stok.png | 10/13 | Cup PP Inject / PET & paper / Lihat PO |  |
| E-StokOpname | stok_opname.png | 6/8 | Ketik jumlah / Barang terkunci untuk keluar-masuk selama sesi. Selisih jadi penyesuaian stok saat sesi ditutup. |  |
| E-TerimaBarang | terima_barang.png | 11/15 | Retak / Kotor / Ukuran beda / Kalau belum, hutang dicatat "Menunggu Faktur" |  |
| F-BayarHutang | bayar_hutang.png | 6/9 | Ke rekening penerima (tersimpan) / a.n. Agus Santoso / Rekening baru |  |
| F-Cashflow | cashflow.png | 12/30 | Utama / Mandiri / Kas Tunai / Laci gudang / Keluar per kategori / Tunai / Pelunasan Kumintang / Bensin kurir / Operasional · Tunai · catat manual / Bayar CV Plastik Jaya / Hutang supplier · BCA / DP Kopi Lalu Lintas / · Tunai / Jasa sablon Iqbal / Hutang jasa · Mandiri / Modal & dividen / Setoran pe |  |
| F-CatatKas | catat_kas.png | 16/22 | Baru / Penjualan tunai lain / Jual scrap / Bunga bank / Bensin Dodi antar Bintaro / Foto nota (opsional) |  |
| F-HutangPiutang | hutang_piutang.png | 6/20 | Jasa sablon / Fee marketing / Kredit customer / Kasbon / PT Kemas Kertas Nusantara / UD Tutup Makmur / Menunggu Faktur · perkiraan / belum diterima / otomatis dari tugas selesai / Iqbal (sablon) / Fee marketing & lainnya / Kredit Kumintang Coffee / Kelebihan bayar · terpakai di order berikut / Kasbo |  |
| F-ModalDividen | modal.png | 8/12 | Per pemilik / Hendra Saputra / Dewi Wulandari / Setoran modal mesin sablon |  |
| F-Piutang | piutang.png | 5/12 | Rumah Kopi Kalibata / Ingatkan / Statement / Kumintang Coffee / Catat bayar / Toko Kopi Jowkowee / Pengingat otomatis |  |
| F-Rekonsiliasi | rekonsiliasi.png | 3/12 | mutasi-bca-okt.csv / Ganti / Cocok otomatis / Perlu dicek / Tidak ada di app / BIAYA ADM / Belum ada di buku kas / Saran kategori: Biaya bank / Catat | SUDAH (fe8817f): filter Belum cocok/Cocok/Semua, pasangan transaksi, tombol Catat di buku kas + saran kategori |
| F-TagihanLain | tagihan_lain.png | 11/19 | Di luar pesanan sablon · PDF + piutang / Kedai Teh Senja / Desain logo ulang / Sedotan kertas / Lunas sekarang / Tempo / Rekening / PDF |  |
| F-Transfer | transfer.png | 7/9 | Biaya admin / Tidak dihitung pemasukan atau pengeluaran. Biaya admin masuk biaya operasional. |  |
| G-Ekspor | ekspor.png | 13/13 |  |  |
| G-Jurnal | jurnal.png | 5/16 | Pelunasan Kumintang Coffee / Bank BCA / Kredit customer / Jasa sablon Iqbal · tugas selesai / Jasa sablon / Hutang jasa / Saldo awal Okt / DP Kumintang / Bayar CV Plastik Jaya / Pelunasan Kumintang / Entri di periode terkunci tidak bisa diubah; koreksi lewat jurnal manual. |  |
| G-KunciPeriode | kunci_periode.png | 3/6 | Semua invoice punya status akhir / Hutang pakai harga PO · tetap boleh dikunci / Owner kedua (Dewi) dapat notifikasi. |  |
| G-LabaPesanan | laba_pesanan.png | 8/14 | · disetujui Owner / · di bawah MOQ / Kopi Lalu Lintas / Analisis customer / Rumah Kopi Kalibata / Sering telat bayar |  |
| G-LabaRugi | laba_rugi.png | 13/24 | Rincian Oktober / Penjualan cup & sablon / Ongkir ditagihkan / HPP (FIFO) / Modal barang / Jasa sablon Iqbal / Reject & scrap / Margin kotor / Gaji / Fee marketing / Listrik, bensin, lain |  |
| G-Laporan | laporan_owner.png | 22/27 | Laba bersih · Okt (berjalan) / Jam, reject, telat · Excel / Sep belum dikunci / Ekspor Excel untuk akuntan / Jurnal, buku besar, neraca saldo |  |
| G-LaporanProduksi | laporan_produksi.png | 4/14 | Jam terpakai per minggu / Screening / Cetak / Lembur / Rafka / Bayu / Alasan telat terbanyak / Emulsi screen belum kering / Bahan cup belum datang / Ganti warna lebih lama | SUDAH (930f3b2): grafik jam per minggu (screening, cetak, kapasitas); lembur belum dipisah |
| G-LaporanStaf | laporan_staf.png | 11/13 | Rina · Admin / Hasil stok opname |  |
| G-Neraca | neraca.png | 10/26 | Piutang customer / Persediaan (nilai FIFO) / Mesin & peralatan sablon / Hutang supplier / Hutang jasa sablon / Fee marketing / Kredit customer / Modal disetor / Laba berjalan Okt / Akun / Debit / Kredit / Peralatan / Hutang usaha / Modal / Total | BEDA SENGAJA: nama akun dari bagan akun jurnal (Kas & Bank, Piutang Usaha, ...) bukan label contoh |
| H-CustomerBaru | customer_form.png | 10/26 | Ambil dari kontak HP / Isi nama & nomor otomatis / Kopi Senandika / Raka / Jenis usaha / Kedai kopi / Cabang pertama / Nama cabang / Pamulang / Default pembayaran / Lunas di depan / Tempo / Datang dari prospek / Hubungkan ke pipeline / Marketing / Dimas | SEBAGIAN (2fc74d8): ambil dari kontak HP + cabang pertama. Jenis usaha, default pembayaran, marketing per customer TIDAK ada di data Kotlin (perlu kolom baru di kedua app) |
| H-CustomerDetail | customer_detail.png | 11/29 | kredit / WA Sari / Rata-rata pesanan / Termin / Pesan lagi kira-kira / Cabang & alamat kirim / Cabang / Bintaro / Pondok Aren / Ciputat / Sisa sablon / Dipakai otomatis di pesanan berikutnya / Diproses / Lunas / KMT / Logo lama / Upload desain / Harga khusus terisi otomatis di Buat invoice. |  |
| H-Customers | customers.png | 11/13 | Harga khusus / Rumah Kopi Kalibata |  |
| H-Prospek | prospek.png | 9/14 | Sampel / Negosiasi / Geser ke Nego / Mie Bangladesh Ciputat / Bu Rani · referensi Bakmi Rumahan |  |
| H-SupplierBaru | supplier_form.png | 13/22 | Nama supplier * / PT Sinar Kemasan / Bu Melati / WhatsApp * / BCA / No. rekening / Aturan beli / Lead time (hari) / Cup PET |  |
| H-SupplierDetail | supplier_detail.png | 7/18 | reject QC / WA Pak Agus / Agus Santoso / Jatiuwung, Kota Tangerang / NPWP / a.n. CV Plastik Jaya · utama / Lead time / Minimal order / Ongkir pabrik / Riwayat PO & hutang / Semua |  |
| H-Suppliers | suppliers.png | 5/14 | Cari supplier atau barang / Cup plastik / Paper / Tutup / PT Kemas Kertas Nusantara / UD Tutup Makmur / Tutup flip & dome · COD / Iqbal (jasa sablon) / PT Sinar Kemasan |  |
| I-AturanProduksi | aturan_produksi.png | 14/38 | Hari & jam kerja / Sen / Sel / Rab / Kam / Jum / Sab / Min / Bikin screen baru / Pasang & setel / Jenis / Rumus jam tugas / Emulsi screen belum kering / Mesin / rakel bermasalah / Bahan cup belum datang / Lainnya (selalu ada) / Blobor / Posisi miring / Warna belang / Cup cacat pabrik / Lainnya / Jas | BEDA SENGAJA: hari kerja tetap Sen–Jum seperti Kotlin; lembur/libur per tanggal lewat Produksi → Atur jam |
| I-Backup | backup.png | 11/15 | Salin ke Google Drive Owner / hendra.ipl@gmail.com / Unduh template dulu / .xlsx per tabel |  |
| I-Error | error_screen.png | 3/9 | Laba rugi / Gagal sinkron / Lihat data lama / Coba lagi / Gagal mengirim WA. Nomor customer tidak valid. / Perbaiki |  |
| I-Log | log.png | 4/10 | Rina / Rafka / Hendra / Hapus/ubah / Bayu masuk dari perangkat baru / Kemarin |  |
| I-Login | login.png | 8/13 | Pakai akun yang sudah didaftarkan Owner (sama dengan app lama). Peran (Owner, Admin, Operator) ikut akunnya. / rina.admin@gmail.com / Email atau kata sandi salah. / Kebijakan privasi / Syarat | BEDA SENGAJA: email + kata sandi (akun Firebase yang sama dengan Kotlin), bukan Google |
| I-NotifTema | notif_tema.png | 15/19 | Tema / Terang / Gelap / Sistem | BELUM: tema gelap (tanya owner dulu) |
| I-Onboarding | onboarding.png | 2/3 | Mulai pakai |  |
| I-Pengaturan | pengaturan.png | 14/20 | Hendra Saputra / hendra.ipl@gmail.com / Logo, nomor dokumen, catatan bawaan, template WA / Jatuh tempo, approval, stok / Ikuti sistem / Kebijakan privasi & syarat |  |
| I-Persetujuan | persetujuan.png | 6/16 | MOQ / Tanpa DP / Diskon / Toko Kopi Jowkowee / Di bawah MOQ / Kedai Teh Senja / Produksi tanpa DP / kemarin / Rumah Kopi Kalibata / Riwayat | SEDERHANA: filter per alasan & riwayat belum ada |
| I-Profil | profil_usaha.png | 12/29 | Logo di invoice & PDF / Ganti logo / Indopack Lestari / NPWP / Surat jalan / Contoh berikutnya / DP dulu baru produksi / Pelunasan saat barang diterima / Template WA / Penawaran harga / Pengingat DP & pelunasan / PO ke supplier / Aturan approval / Margin minimum / Diskon besar mulai / Produksi tanpa | SEBAGIAN (bfb45a8): kop invoice PDF bisa diubah; batas diskon & piutang bisa diubah, margin < 10% & MOQ tetap (keputusan owner). Template WA tidak ada di Kotlin (teks bisa diubah sebelum kirim). Logo: belum |
| I-Rekening | rekening.png | 4/6 | Utama · otomatis di invoice / Jadikan Utama |  |
| I-Staf | staf.png | 10/23 | Hendra Saputra / hendra.ipl@gmail.com · kamu / Dewi Wulandari / dewi.ipl@gmail.com / Rina / Gudang & penjualan / Rafka / Operator sablon / Bayu / Operator · aktif dari HP baru / Lihat modal & laba / Approval, kunci periode / Undang staf (akun Google) | MENUNGGU KEPUTUSAN: undang staf butuh aturan server membaca daftar staf dari database (perubahan keamanan untuk app Kotlin juga) |

Artboard non-layar (A-Keputusan, A-Komponen, A-Peta) dan keadaan umum (B-Kosong, B-Memuat, B-Offline, I-Error, C-PilihBarang, C-SablonSheet, C-FilterInvoice, C-MarginOwner, D-Urgent, E-BandingHarga) tidak semua dipetakan otomatis; komponennya ada di kit.dart (EmptyState, Skeleton, GkBanner) dan layar terkait.
