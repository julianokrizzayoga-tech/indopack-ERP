# PRD v2: Asisten WhatsApp + AI untuk GudangKu Admin

- Versi: 2.0 (menggantikan rancangan v1 "WhatsApp-Driven Mobile ERP")
- Dikerjakan: setelah GudangKu Admin v3.0.0 lolos uji (docs/SKENARIO_UJI.md)
- Pengguna: 3 orang (Owner: julianokrizzayoga, andrisyah484; Staf: rafkazrul)

## 1. Tujuan

Tim bisa bertanya dan membuat draf dokumen lewat chat WhatsApp biasa, tanpa membuka aplikasi, sementara **aplikasi GudangKu Admin tetap satu-satunya sistem ERP**.

Prinsip:
1. **WhatsApp = pintu masuk, bukan ERP kedua.** Data tetap di Firestore yang sudah dipakai app. Tidak ada Supabase, database baru, atau app Flutter baru.
2. **Bot hanya membaca dan membuat draf.** Semua yang mengubah stok, kas, produksi, dan jurnal tetap difinalisasi di app (HP utama), karena aturan bisnis (FIFO, DP wajib, approval Owner, jurnal) berjalan di sana.
3. **AI hanya memahami kalimat.** Harga, harga khusus customer, MOQ, margin, dan nomor dokumen dihitung oleh kode, bukan oleh AI.
4. **Biaya mendekati Rp0** dan satu layanan saja yang perlu dirawat.

Kenapa tidak memakai rancangan v1:

| Rancangan v1 | Masalah | v2 |
|---|---|---|
| Supabase + backend Node.js baru | Data terpisah dari app; aturan bisnis harus ditulis ulang; Supabase tidur setelah 7 hari | Firestore yang sudah ada |
| Node.js + Python + Flutter + Cloudinary | 4 teknologi baru untuk 3 orang | 1 layanan Python di Cloud Run, Firebase Storage yang sudah ada |
| Bot menyimpan transaksi langsung | Stok, FIFO & jurnal terlewati (logika di HP utama) | Bot membuat Draft, HP utama mengonfirmasi |
| App Flutter baru | Duplikat app yang sudah jalan | Tetap app sekarang (keputusan Flutter dipisah) |

## 2. Arsitektur

```
WhatsApp (3 nomor terdaftar)
      │  pesan / foto
      ▼
Meta WhatsApp Cloud API ──webhook──►  Cloud Run: "indopack-wa" (Python FastAPI)
                                         ├─ cek tanda tangan webhook + whitelist nomor
                                         ├─ idempotency (id pesan WA)
                                         ├─ LLM + function calling (alat terbatas, lihat §4)
                                         ├─ Firestore (Admin SDK): baca data, tulis DRAF
                                         └─ Firebase Storage: foto nota / bukti
                                                 │
                                                 ▼
                                   Firestore (sama dengan app)
                                                 │ sinkron realtime
                                                 ▼
                         App GudangKu Admin (HP utama): konfirmasi draf →
                         stok, produksi, kas, jurnal berjalan seperti biasa
Cloud Scheduler (Fase 3) ──► endpoint /tugas/harian ──► pesan WA ringkasan
```

Komponen:
- **Cloud Run "indopack-wa"**: satu container Python (FastAPI). Rahasia (token WA, kunci LLM, service account) di Secret Manager.
- **LLM**: model dengan *function calling* yang stabil. Rekomendasi: Claude Haiku 5.5 (paling akurat untuk memanggil alat, biaya sangat kecil untuk 3 pengguna). Alternatif gratis: Gemini Flash (AI Studio) / Groq, dengan batas kuota.
- **WhatsApp Cloud API resmi** (Meta). Butuh: Meta Business terverifikasi + **nomor khusus bot** (bukan nomor WA yang sedang dipakai). Jangan memakai library tidak resmi (Baileys / whatsapp-web.js): risiko nomor diblokir.

## 3. Pengguna & hak akses

Koleksi `settings/wa_pengguna` (diubah Owner dari app):

| Nomor WA | Email akun | Peran |
|---|---|---|
| 62xxx (Juliano) | julianokrizzayoga@gmail.com | Owner |
| 62xxx (Andri) | andrisyah484@gmail.com | Owner |
| 62xxx (Rafka) | rafkazrul@gmail.com | Staf |

- Nomor di luar daftar: pesan diabaikan (tidak dibalas) dan dicatat di `wa_log`.
- Peran menentukan alat yang boleh dipakai (lihat §4). Server memakai Admin SDK yang melewati Firestore rules, jadi **semua pengecekan hak akses wajib di server**.

## 4. Alat yang boleh dipakai AI

AI tidak menulis ke database secara bebas; ia hanya memanggil alat berikut.

**Baca (semua peran)**

| Alat | Contoh kalimat | Sumber data |
|---|---|---|
| `cek_stok(barang)` | "stok cup 16oz pp berapa?" | `products` (stok, stok minimal, PO berjalan) |
| `cari_customer(nama)` / `cari_barang(teks)` | dipakai AI untuk mencocokkan nama | `customers`, `products` |
| `status_pesanan(customer/nomor)` | "pesanan Kopi Senja udah sampai mana?" | `invoices`, `production_tasks` |
| `piutang_jatuh_tempo()` | "siapa yang telat bayar?" | `invoices`, `debts` |
| `utang_jatuh_tempo()` | "utang yang harus dibayar minggu ini?" | `debts` |
| `ringkasan(periode)` (Owner) | "laba bulan ini?" | `jurnal` (sama dengan Laporan di app) |
| `perlu_tindakan()` | "ada yang perlu diurus hari ini?" | logika sama dengan Beranda app |

**Tulis: hanya draf**

| Alat | Contoh | Yang ditulis |
|---|---|---|
| `buat_draft_invoice(customer, item[], catatan)` | "penawaran Kopi Senja 2000 cup 16oz sablon 1 warna, tutup dome" | `invoices` berstatus **Draft** + `invoice_items`; harga dari master/harga khusus; nomor dari penghitung server yang sama dengan app |
| `kirim_penawaran(draft)` | setelah draf dibuat | teks penawaran (format `PenawaranHarga` yang sama dengan app) dikirim ke pengguna untuk diteruskan |
| `buat_draft_po(supplier, item[])` | "PO ke CV Plastik 5 dus cup 16oz" | `purchase_orders` berstatus **Draft** (perlu sedikit perubahan app, §7) |
| `catat_pengeluaran(nominal, kategori, ket, foto?)` | kirim foto nota + "bensin 50rb" | `cashflow_transactions` berstatus **Menunggu Persetujuan** + foto ke Storage |
| `tambah_prospek(nama, wa, catatan)` | "prospek baru Kopi Lima, 0812..., minta 16oz" | `prospek` |

**Sengaja TIDAK disediakan:** approve/tolak, hapus apa pun, catat pembayaran pelanggan, ubah stok langsung, batal invoice. Semua tetap lewat app karena memicu logika stok/kas/jurnal di HP utama.

## 5. Alur percakapan

1. **Pahami maksud**: AI memilih alat dan mengisi parameter dari kalimat.
2. **Kalau ragu, tanya balik dengan pilihan bernomor.** Jangan menebak. Contoh: "Cup 16oz ada 3: 1) PP Oval Bening 2) PP Flat 3) PET. Pilih nomor."
3. **Ringkasan + konfirmasi** (untuk alat tulis):
   ```
   DRAF PENAWARAN • Kopi Senja (Bekasi)
   1) Cup PP 16oz Oval  2.000 pcs × Rp1.300
      + Tutup Dome       2.000 pcs × Rp150
      Sablon 1 warna
   Total Rp2.900.000 • Margin 18% (normal)
   ⚠ MOQ OK • harga khusus customer dipakai
   Balas YA untuk simpan sebagai Draft, UBAH untuk ganti, BATAL untuk batal.
   ```
4. **YA** → tulis draf → balas nomor draf + "Konfirmasi di app: Invoices > Draft".
5. Sesi menunggu konfirmasi kedaluwarsa setelah 30 menit (koleksi `wa_sesi/{nomor}`).
6. Pesan yang sama datang dua kali (id pesan WA sama) → diproses sekali saja.

## 6. Data tambahan di Firestore

| Koleksi | Isi |
|---|---|
| `settings/wa_pengguna` | nomor → email, peran, aktif |
| `wa_sesi/{nomor}` | draf yang menunggu YA/BATAL, kedaluwarsa |
| `wa_log/{idPesanWA}` | isi pesan, alat yang dipanggil, hasil, waktu (audit + idempotency) |

Field tambahan pada dokumen yang dibuat bot: `sumber: "WA"`, `dibuatOleh: <email>`.
Draf memakai skema yang sama persis dengan yang ditulis app (lihat `FirestoreSyncManager`), supaya app membacanya tanpa perubahan.

## 7. Perubahan kecil di app Android

- Daftar Invoices: tanda "dari WA" pada draf ber-`sumber` WA.
- Purchase Order: status **Draft** (belum dikirim ke supplier) + tombol "Jadikan Dipesan".
- Pengaturan (Owner): kelola `settings/wa_pengguna`.
- Tidak ada perubahan pada logika stok, kas, produksi, atau jurnal.

## 8. Keamanan

- Verifikasi tanda tangan webhook Meta (`X-Hub-Signature-256`) di setiap permintaan.
- Whitelist nomor + peran dicek di server sebelum memanggil LLM.
- Alat terbatas (§4): isi pesan tidak bisa membuat AI menjalankan perintah lain (perlindungan *prompt injection*); semua nilai uang dihitung oleh kode.
- Rahasia di Secret Manager; service account Firestore dengan izin minimum.
- Data yang dikirim ke LLM: hanya teks pesan + daftar kandidat barang/customer yang relevan, bukan seluruh database.
- Semua aksi tercatat di `wa_log`; draf bisa dilacak `dibuatOleh`.
- Kuota chat per nomor per hari (default 30, diubah Owner di `settings/wa_pengguna`); kuota habis = bot membalas tanpa memanggil LLM. Ditambah batas pengeluaran bulanan di Anthropic Console (mis. $3).

## 9. Biaya (perkiraan untuk 3 pengguna)

| Komponen | Biaya |
|---|---|
| Cloud Run, Cloud Scheduler, Secret Manager | dalam kuota gratis (akun billing tetap harus aktif) |
| Firestore, Storage | sudah dipakai, tetap dalam kuota gratis |
| WhatsApp Cloud API | pesan balasan dalam 24 jam setelah pengguna chat: gratis; pesan yang dikirim bot duluan (Fase 3) memakai template berbayar per pesan |
| LLM | Claude Haiku 5.5 ($0,10 / $0,50 per juta token input/output): ±Rp 27 per chat (3 panggilan), ±1.800 chat ≈ $3/bulan; alternatif gratis dengan batas kuota |

## 10. Tahapan & kriteria selesai

| Fase | Isi | Selesai kalau |
|---|---|---|
| 0. Persiapan | Nomor bot, Meta Business, Cloud Run + webhook, whitelist | Bot membalas "halo" hanya ke 3 nomor terdaftar |
| 1. Tanya-jawab (baca saja) | §4 alat baca | 20 pertanyaan uji dijawab benar ≥ 90%, balasan < 5 detik |
| 2. Draf | draf invoice/penawaran, draf PO, catat pengeluaran + foto, prospek | Draf muncul di app dan bisa dikonfirmasi; 0 data dobel saat pesan dikirim ulang; harga sama persis dengan app |
| 3. Notifikasi | Ringkasan pagi ke Owner: Perlu Tindakan, jatuh tempo, approval menunggu | Pesan terkirim tiap pagi; biaya template sesuai perkiraan |

Skenario uji lengkap per fase: docs/SKENARIO_UJI_WA.md.

## 11. Di luar cakupan

App Flutter baru, Supabase, payment gateway, approval / pembayaran / pembatalan lewat WA, akses untuk customer (bot hanya untuk tim internal).

## 12. Risiko

| Risiko | Penanganan |
|---|---|
| AI salah mengenali barang/customer | Wajib ringkasan + YA; tanya balik saat ragu |
| Verifikasi Meta Business lama / ditolak | Mulai proses di Fase 0 sebelum coding |
| Draf menumpuk tidak dikonfirmasi | Draf WA muncul di Perlu Tindakan app |
| Kuota LLM gratis habis | Batasi panjang konteks; siapkan model berbayar murah |
