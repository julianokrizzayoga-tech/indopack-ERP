# Integritas data: Flutter + Cloud Firestore, offline-first, banyak HP Android (akuntansi, stok, invoice)

Konteks audit (docs/AUDIT_INTEGRASI_ODOO_2026-11.md, 14f): stok dan sisa batch memakai `FieldValue.increment`; nomor dokumen lewat transaksi Firestore; jurnal hanya diposting dari satu "HP pembukuan"; invoice/pembayaran/hutang/PO memakai `set(merge)` (temuan I1: tulisan terakhir menang). Catatan ini menilai pola tersebut terhadap sumber resmi.

## 1. Semantik persistence offline: set(merge) dari dua HP offline, dan FieldValue.increment offline

### Takeaway
Firestore memakai "last write wins" untuk perubahan ke dokumen yang sama; dengan `set(merge)` / `update` yang menimpa field yang sama, satu perubahan hilang diam-diam. Increment dikirim sebagai transform sisi server (bukan nilai absolut), sehingga dua HP yang sama-sama mengurangi stok saat offline tetap terjumlahkan saat sinkron. Dokumentasi resmi tidak menjelaskan secara eksplisit perilaku increment saat offline.

### Cited Findings
- Persistence offline aktif secara default di Android dan Apple; di web tidak aktif secara default — [Firebase: Access data offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline)
- Tulisan yang dibuat saat offline diantrikan, lalu disinkronkan saat HP tersambung lagi. Untuk beberapa perubahan pada dokumen yang sama, aturannya "last write wins" — [Firebase: Access data offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline)
- Cache bawaan 100 MB; dokumen lama yang tidak terpakai dibersihkan saat batas terlampaui; bisa diganti `CACHE_SIZE_UNLIMITED` — [Firebase: Access data offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline)
- Saat offline, query hanya berjalan atas dokumen yang ada di cache; listener memberi `fromCache=true` ("might be stale or incomplete") — [Firebase: Access data offline](https://firebase.google.com/docs/firestore/manage-data/enable-offline)
- `set()` tanpa merge menimpa seluruh dokumen; dengan merge, hanya field yang dikirim yang digabung. `update()` dengan dot notation mengubah field bertingkat tanpa menimpa field saudaranya — [Firebase: Add data](https://firebase.google.com/docs/firestore/manage-data/add-data)
- Increment menambah/mengurangi nilai numerik; bila field belum ada atau bukan angka, field diisi dengan nilai increment tersebut — [Firebase: Add data](https://firebase.google.com/docs/firestore/manage-data/add-data); hal yang sama tertulis di [referensi FieldValue (Unity)](https://firebase.google.cn/docs/reference/unity/class/firebase/firestore/field-value?authuser=0)
- Blog resmi: increment diterapkan server terhadap nilai yang tersimpan saat itu, jadi tetap benar walau klien lain mengubah lebih dulu ("even if Alice sneaks in a change before Bob's request reaches the server, everything still works") — [Firebase Blog: Incrementing values atomically (2019)](https://firebase.blog/posts/2019/03/increment-server-side-cloud-firestore)
- Nilai sentinel (increment, serverTimestamp) tidak mengirim nilai klien sebagai bagian modifikasi dokumen; server yang menerapkan transform — [referensi FieldValue (Unity)](https://firebase.google.cn/docs/reference/unity/class/firebase/firestore/field-value?authuser=0); penjelasan teknis transform di [ProAndroidDev: How does Cloud Firestore work?](https://proandroiddev.com/how-does-cloud-firestore-work-41b2d3961701) (sumber sekunder)
- Laporan komunitas (belum dijawab maintainer): set/update yang berisi increment kadang tercatat dua kali, dalam selang milidetik, online maupun offline (React Native, JS SDK) — [firebase-js-sdk discussion #5793](https://github.com/firebase/firebase-js-sdk/discussions/5793). Ini satu laporan, tidak terverifikasi.

### Inferences
- Pola aplikasi (stok via increment) adalah pilihan benar untuk menghindari lost update antar HP; pola invoice/pembayaran via `set(merge)` rentan lost update per field (temuan I1 sesuai dokumentasi).
- "Last write wins" berlaku per field yang ditulis, bukan per dokumen, bila memakai merge/update. Dua HP yang mengubah field berbeda pada dokumen yang sama keduanya selamat. Dua HP yang mengubah field yang sama: urutan sampai di server yang menentukan, bukan waktu edit di HP.
- Increment bukan operasi idempoten. Jika aplikasi sendiri mengulang tulisan (misal tombol ditekan dua kali, atau logika retry buatan sendiri), stok terpotong dua kali. Laporan #5793 menunjukkan risiko ini patut diuji, walau tidak terbukti sebagai bug SDK.
- Increment tidak bisa menjaga invarian "stok tidak boleh negatif": tiap HP hanya melihat cache lokalnya.

### Gaps
- Tidak ditemukan dokumentasi resmi Firebase yang secara eksplisit menyatakan bahwa increment yang diantrikan offline dikirim sebagai transform dan dijumlahkan di server saat reconnect. Kesimpulan di atas berdasar blog resmi + referensi sentinel + cara kerja transform, bukan pernyataan langsung.
- Tidak ditemukan sumber resmi tentang apa yang terjadi bila tulisan offline ditolak security rules saat sinkron (pengetahuan umum: SDK membatalkan perubahan lokal dan Future/listener menerima error; perlu diverifikasi di FlutterFire).
- Lama antrean offline maksimum dan perilaku saat app di-uninstall / data dihapus (antrean hilang) tidak dicek.

## 2. Transaksi offline: implikasi untuk nomor dokumen (nomor invoice)

### Takeaway
`runTransaction` gagal saat offline. Bila nomor invoice hanya bisa dibuat lewat transaksi, HP offline tidak bisa membuat invoice bernomor. Batched write tetap jalan offline tetapi tidak membaca, jadi tidak bisa menjamin nomor unik berurutan. Alternatif umum: nomor sementara per HP (prefix perangkat) atau nomor final diberikan server.

### Cited Findings
- "Transactions will fail when the client is offline." — [Firebase: Transactions and batched writes](https://firebase.google.com/docs/firestore/manage-data/transactions)
- "Batched writes execute even when the user's device is offline." Batch atomik, bisa menulis banyak dokumen, tidak di-retry — [Firebase: Transactions and batched writes](https://firebase.google.com/docs/firestore/manage-data/transactions)
- Transaksi diulang seluruhnya bila ada edit bersamaan; fungsi transaksi bisa berjalan lebih dari sekali, jangan ubah state aplikasi di dalamnya; retry jumlahnya terbatas — [Firebase: Transactions and batched writes](https://firebase.google.com/docs/firestore/manage-data/transactions)
- Blog resmi juga menyebut transaksi "don't support cases where the user is offline" — [Firebase Blog 2019](https://firebase.blog/posts/2019/03/increment-server-side-cloud-firestore)
- Satu dokumen hanya tahan sekitar 1 tulisan per detik secara berkelanjutan — [Firebase Blog 2019](https://firebase.blog/posts/2019/03/increment-server-side-cloud-firestore); [Google Cloud: Distributed counters](https://docs.cloud.google.com/firestore/docs/solutions/counters)
- Best practice: jangan pakai ID dokumen yang naik berurutan (`Customer1`, `Customer2`…) karena memicu hotspot — [Firebase: Best practices](https://firebase.google.com/docs/firestore/best-practices)
- SDK otomatis me-retry transaksi yang gagal sementara; REST/RPC harus retry sendiri — [Firebase: Best practices](https://firebase.google.com/docs/firestore/best-practices)

### Inferences
- Untuk tim kecil, satu dokumen counter (1 tulisan/detik) cukup dari sisi kapasitas. Risiko utamanya ketersediaan offline, bukan throughput.
- Opsi pola (dari rancangan umum, bukan dari dokumen Firebase):
  1. Nomor final oleh server: HP menulis invoice dengan ID acak (auto-ID) dan status `draft`; Cloud Function `onCreate` memberi nomor berurutan dalam transaksi server. Cocok bila nomor resmi boleh muncul setelah online.
  2. Prefix perangkat: nomor = `<kodeHP>-<urut lokal>` (misal `HP2-000123`). Unik tanpa koordinasi, tetapi tidak satu deret global; perlu dicek apakah aturan faktur/pajak menerima.
  3. Rentang dipesan di muka: tiap HP, saat online, mengambil blok nomor (misal 50) lewat transaksi; dipakai offline; nomor tak terpakai jadi celah yang harus dicatat (dibatalkan/void).
- Nomor dokumen (tampilan) sebaiknya dipisah dari ID dokumen Firestore; ID tetap acak sesuai best practice.
- Bila aplikasi saat ini menolak membuat invoice saat offline karena transaksi gagal, itu aman (tidak ada duplikat) tetapi bertentangan dengan klaim "offline-first" untuk alur invoice.

### Gaps
- Aturan penomoran faktur di Indonesia (apakah harus satu deret tanpa celah; e-Faktur memakai NSFP dari DJP) tidak diteliti di sini.
- Tidak ditemukan tulisan engineering bereputasi yang membandingkan ketiga pola di atas khusus untuk Firestore; pola tersebut adalah praktik umum, bukan sumber yang dikutip.

## 3. Optimistic concurrency: updateTime precondition / field versi

### Takeaway
REST/server API Firestore mendukung precondition `exists` dan `updateTime` (tulis hanya jika dokumen terakhir diubah tepat pada waktu itu). SDK klien mobile tidak menyediakan precondition `updateTime` untuk tulisan biasa; deteksi konflik di klien harus lewat transaksi (gagal offline) atau field versi yang diperiksa security rules.

### Cited Findings
- Precondition `exists`: true = dokumen harus ada, false = harus tidak ada. `updateTime`: "the target document must exist and have been last updated at that time" — [Firestore REST v1: Precondition](https://docs.cloud.google.com/firestore/docs/reference/rest/v1/Precondition)
- Security rules bisa membandingkan `request.resource` (keadaan dokumen sesudah tulisan) dengan `resource` (keadaan sekarang) untuk menolak perubahan tidak konsisten — [Firebase: Rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions)
- Transaksi membaca lalu menulis, dan diulang bila dokumen yang dibaca diubah pihak lain — [Firebase: Transactions](https://firebase.google.com/docs/firestore/manage-data/transactions)

### Inferences
- Mitigasi I1 yang diusulkan audit ("tolak simpan bila `updatedAt` cloud lebih baru dari yang dibaca") hanya bisa ditegakkan andal bila:
  - Klien mengirim `versi = versiLama + 1` dan rules mewajibkan `request.resource.data.versi == resource.data.versi + 1`. Tulisan offline yang basi akan ditolak rules saat sinkron, bukan ditimpa diam-diam. Kelemahan: penolakan baru terlihat setelah online, dan pengguna perlu diberi tahu (tangani error Future tulisan).
  - Atau cek di klien sebelum simpan (hanya berlaku saat online; saat offline klien hanya melihat cache).
- Field `updatedAt` yang diisi `serverTimestamp()` tidak bisa dibandingkan di klien saat offline. Field versi integer lebih cocok untuk rules.
- Untuk dokumen keuangan, alternatif yang lebih kuat: jangan edit dokumen bersama; tulis dokumen kejadian baru (lihat bagian 4 dan 7).

### Gaps
- Tidak ditemukan pernyataan resmi bahwa SDK Flutter/Android tidak punya precondition `updateTime` untuk `update()` (berdasar pengetahuan API publik; perlu dicek di referensi `cloud_firestore` Dart).
- Tidak dicek apakah rules bisa membaca `resource.__updateTime__`/metadata; diasumsikan tidak, sehingga perlu field versi buatan.

## 4. Idempotensi tulisan keuangan

### Takeaway
Retry tidak boleh menghasilkan pembayaran ganda. Di Firestore, cara termurah adalah ID dokumen deterministik/dibuat sekali di klien, sehingga tulisan ulang menimpa dokumen yang sama, bukan menambah dokumen baru. Increment pada saldo tidak idempoten, jadi saldo sebaiknya diturunkan dari dokumen-dokumen pembayaran itu.

### Cited Findings
- Konsep idempotency key: klien melampirkan ID unik pada permintaan; bila diulang dengan kunci sama, server tidak memproses dua kali; pembayaran ditagih "only once" — [Stripe Engineering: Designing robust and predictable APIs with idempotency](https://stripe.com/blog/idempotency)
- Batched write atomik untuk banyak dokumen dan berjalan offline — [Firebase: Transactions and batched writes](https://firebase.google.com/docs/firestore/manage-data/transactions)
- Precondition `exists=false` (REST/server) membuat create gagal bila dokumen sudah ada — [Firestore REST v1: Precondition](https://docs.cloud.google.com/firestore/docs/reference/rest/v1/Precondition)
- Laporan duplikasi tulisan berisi increment (belum terkonfirmasi) — [firebase-js-sdk #5793](https://github.com/firebase/firebase-js-sdk/discussions/5793)

### Inferences
- Pola yang direkomendasikan:
  - Buat ID pembayaran sekali di klien saat form dibuka (`doc()` auto-ID), simpan di state; semua retry memakai ID yang sama dengan `set()`. Retry menjadi aman.
  - Gabungkan dokumen pembayaran + perubahan status invoice dalam satu batched write (atomik, jalan offline).
  - Di rules, larang `create` bila dokumen sudah ada dengan `allow create` + `allow update: if false` untuk koleksi pembayaran, agar retry yang berbeda isi tertolak.
  - Hindari `increment` pada saldo piutang yang dipicu tiap retry; hitung sisa piutang = total invoice − jumlah pembayaran (atau Cloud Function yang menghitung ulang dari koleksi pembayaran).
- Tombol simpan harus dikunci selama proses (UX), tetapi ini bukan jaminan; jaminan datang dari ID tetap.

### Gaps
- Tidak ditemukan sumber resmi Firebase yang membahas idempotensi tulisan klien secara eksplisit.

## 5. Kebenaran stok: increment vs ledger mutasi; rekonsiliasi; stok negatif lintas HP

### Takeaway
Increment mencegah lost update, tetapi tidak menjaga invarian (stok ≥ 0) dan tidak memberi jejak. Pola yang lebih bisa diaudit: ledger mutasi (append-only) sebagai sumber kebenaran, dengan saldo stok sebagai cache yang bisa dihitung ulang dan direkonsiliasi.

### Cited Findings
- Increment diterapkan server terhadap nilai sekarang, aman terhadap perubahan bersamaan — [Firebase Blog 2019](https://firebase.blog/posts/2019/03/increment-server-side-cloud-firestore)
- Batas ~1 tulisan berkelanjutan per detik per dokumen; distributed counter (shard) untuk kebutuhan lebih tinggi, total = jumlah shard — [Google Cloud: Distributed counters](https://docs.cloud.google.com/firestore/docs/solutions/counters); [Firebase Extension firestore-counter PREINSTALL](https://github.com/firebase/extensions/blob/master/firestore-counter/PREINSTALL.md)
- Rules bisa memvalidasi nilai `request.resource.data` (contoh resmi: populasi harus positif) — [Firebase: Rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions)
- Transaksi (yang bisa membaca stok lalu menolak bila kurang) gagal offline — [Firebase: Transactions](https://firebase.google.com/docs/firestore/manage-data/transactions)

### Inferences
- Rules yang mewajibkan `stok >= 0` pada tulisan increment: rules melihat nilai hasil (`request.resource`) sesudah transform diterapkan di server (pengetahuan umum; perlu uji di emulator). Bila benar, tulisan offline yang membuat stok negatif akan ditolak saat sinkron. Itu menyelamatkan saldo, tetapi penjualan di lapangan sudah terjadi; lebih baik izinkan negatif dan beri tanda untuk ditinjau.
- Pola ledger:
  - Tiap mutasi stok = dokumen baru (ID tetap, idempoten) berisi produk, gudang, qty ±, sumber dokumen (invoice/PO/opname), HP, waktu.
  - Saldo per produk diperbarui di batch yang sama dengan increment (cepat), atau oleh Cloud Function.
  - Rekonsiliasi berkala (harian/Cloud Scheduler): jumlahkan ledger per produk, bandingkan dengan saldo; selisih dilaporkan. Audit 14f menyebut `stockMovements` sudah ada, jadi pola ini sebagian sudah dimiliki aplikasi.
- Untuk tim kecil, laju tulisan satu produk jarang melewati 1/detik; shard tidak diperlukan.
- Stok negatif lintas HP tidak bisa dicegah sepenuhnya selama penjualan offline diizinkan; ini keputusan bisnis (izinkan + laporan, atau wajib online untuk barang stok rendah).

### Gaps
- Tidak ditemukan dokumentasi resmi yang menyatakan nilai `request.resource.data` saat rules mengevaluasi increment (nilai sesudah transform). Perlu diuji di emulator.
- Tidak ditemukan tulisan engineering bereputasi tentang ledger stok di Firestore khususnya; pola ini standar akuntansi persediaan (kartu stok), tanpa kutipan.

## 6. Security rules dan App Check melawan manipulasi data keuangan dari klien; validasi server (Cloud Functions)

### Takeaway
Rules memvalidasi bentuk dan nilai dokumen, termasuk membaca dokumen lain (maks 10/20 akses). App Check hanya memastikan permintaan berasal dari aplikasi asli, bukan bahwa pengguna yang login jujur. Total kritis (total invoice, jurnal) paling aman dihitung atau diverifikasi di server.

### Cited Findings
- `request.resource` berisi keadaan dokumen sesudah tulisan; bisa dipakai untuk mencegah pembaruan tidak konsisten — [Firebase: Rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions)
- `get()`/`exists()` di rules membaca dokumen lain, ditagih sebagai read walau ditolak; batas 10 akses (satu dokumen/query) dan 20 (multi-dokumen, transaksi, batch); melebihi batas = permission denied — [Firebase: Rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions)
- "security rules are not filters" — query harus sesuai batasan rules — [Firebase: Rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions)
- App Check: bila enforcement aktif, permintaan tanpa attestation valid ditolak; provider Android: Play Integrity dan reCAPTCHA Enterprise; "prevents some, but not all, abuse vectors"; kuota Play Integrity standar 10.000 panggilan/hari — [Firebase: App Check](https://firebase.google.com/docs/app-check)
- App Check memberi attestation keaslian app/perangkat; autentikasi pengguna urusan Firebase Auth — [Firebase: App Check](https://firebase.google.com/docs/app-check)

### Inferences
- Rules tidak bisa menjumlah item array secara umum dengan andal (bahasa rules terbatas), jadi "total invoice = Σ(qty×harga) − diskon" sebaiknya dicek di Cloud Function (trigger `onWrite` menghitung ulang dan menandai selisih, atau callable yang menulis dokumen final).
- Trigger Cloud Function bekerja setelah tulisan offline tersinkron, jadi cocok dengan offline-first (validasi tertunda, bukan blokir).
- Pengguna sah (staf) dengan app asli tetap bisa mengirim nilai salah; perlindungan terhadapnya: rules per peran, field yang tak boleh diubah setelah posting, dan ledger append-only (bagian 7).
- Kuota Play Integrity 10.000/hari jauh di atas kebutuhan beberapa HP.

### Gaps
- Tidak dicek dokumentasi khusus Cloud Functions trigger Firestore (at-least-once delivery; trigger harus idempoten). Pengetahuan umum: trigger Firestore dijamin at-least-once, sehingga fungsi harus idempoten; perlu dikutip dari docs Cloud Functions bila dipakai di laporan.

## 7. Audit trail / ledger immutable di Firestore

### Takeaway
Firestore tidak punya fitur ledger bawaan; pola standarnya koleksi append-only dengan rules `allow create` saja, `update`/`delete` ditolak, koreksi lewat dokumen pembalik (reversal). PITR/backup melengkapi sebagai jaring pengaman.

### Cited Findings
- Rules bisa membatasi field yang berubah pada update dan memvalidasi nilai — [Firebase: Rules conditions](https://firebase.google.com/docs/firestore/security/rules-conditions)
- PITR menyimpan versi dokumen dari masa lalu (7 hari, satu versi per menit) untuk pulih dari hapus/tulis salah — [Firebase: PITR](https://firebase.google.com/docs/firestore/pitr)

### Inferences
- Rules pola append-only (sintaks rules standar):
  `match /jurnal/{id} { allow create: if <peran & validasi>; allow update, delete: if false; }`
  Admin SDK (Cloud Functions) melewati rules, jadi koreksi oleh server tetap mungkin dan perlu dicatat juga.
- Koreksi akuntansi = jurnal pembalik + jurnal baru, sesuai praktik pembukuan; jangan edit/hapus jurnal yang sudah diposting.
- Field `dibuatOleh` wajib `== request.auth.uid` dan `dibuatPada == request.time` di rules agar jejak tidak bisa dipalsukan. Catatan: `request.time` vs `serverTimestamp()` harus konsisten dengan tulisan offline (serverTimestamp diisi saat sampai server).
- Model "satu HP pembukuan" di aplikasi mengurangi konflik jurnal, tetapi rules tetap perlu menolak update/delete agar HP lain atau bug tidak mengubah jurnal.

### Gaps
- Dokumentasi resmi Firebase tidak memuat pola "append-only ledger" secara eksplisit (halaman rules conditions tidak membahasnya). Tidak ditemukan tulisan engineering bereputasi yang dikutip; pola di atas adalah praktik umum.

## 8. Backup/ekspor: backup terjadwal, PITR, biaya (2026)

### Takeaway
Dua fitur resmi: backup terjadwal (harian + mingguan, retensi maks 14 minggu, restore ke database baru) dan PITR (7 hari, granularitas per menit, nonaktif secara default, tanpa free tier). Keduanya butuh billing (Blaze). Biaya per GiB kecil untuk database bisnis kecil.

### Cited Findings
- Per database: maks satu jadwal backup harian dan satu mingguan; retensi maks `8467200s` (14 minggu); jam backup tidak bisa diatur; restore ke database baru (ID harus belum dipakai); backup tidak memuat TTL policy; backup terhapus tidak bisa dipulihkan; tidak memengaruhi performa; butuh paket Blaze — [Firebase: Scheduled backups](https://firebase.google.com/docs/firestore/backups)
- PITR: nonaktif secara default; jendela 7 hari (bila baru diaktifkan, mundur maks 1 jam sebelum diaktifkan); satu versi per menit; pulih sebagian = stale read lalu tulis balik; pulih penuh = clone atau export pada timestamp lalu import ke database baru; tanpa free tier; tidak memengaruhi performa — [Firebase: PITR](https://firebase.google.com/docs/firestore/pitr)
- Billing: PITR dan backup ditagih GiB/bulan dihitung harian; restore ditagih per GiB ukuran backup; bisa ditagih sampai 1 hari PITR walau dimatikan dalam sehari — [Firebase: Understand billing](https://firebase.google.com/docs/firestore/pricing)
- Harga (Standard edition, dari cuplikan halaman harga, diambil via mesin pencari): PITR $0.000205479/GiB, backup $0.000041096/GiB, restore $0.20/GiB. Satuan tampaknya per GiB-jam (≈ $0.15/GiB-bulan PITR, ≈ $0.03/GiB-bulan backup) — [Google Cloud: Firestore pricing](https://cloud.google.com/firestore/pricing). Enterprise edition: PITR $0.00020/GiB-jam, backup $0.00004/GiB-jam, restore dan clone $0.20/GiB — [Firebase: Enterprise pricing](https://firebase.google.com/docs/firestore/enterprise/pricing). Harga regional bervariasi (tabel Datastore mode: PITR kira-kira $0.099–$0.215/GiB-bulan, restore $0.20–$0.40/GiB) — [Datastore pricing](https://cloud.google.com/datastore/docs/pricing?hl=it)

### Inferences
- Untuk database ratusan MB, PITR + backup mingguan berbiaya di bawah 1 USD/bulan (perkiraan dari harga per GiB di atas).
- Backup terenkripsi buatan aplikasi (AES-GCM, disebut audit 14f) melindungi dari kehilangan proyek/akun; backup terjadwal + PITR melindungi dari salah tulis/hapus massal. Keduanya saling melengkapi.
- PITR hanya 7 hari: kesalahan yang baru ketahuan sesudah tutup buku bulanan butuh backup mingguan (retensi s.d. 14 minggu) atau ekspor terkelola ke Cloud Storage.

### Gaps
- Halaman harga Google Cloud gagal dimuat penuh (WebFetch hanya mendapat judul); angka diambil dari cuplikan mesin pencari, satuan per jam adalah inferensi. Harga region `asia-southeast2` (Jakarta) tidak terverifikasi.
- Harga dan perilaku managed export (`gcloud firestore export`) tidak diverifikasi dari halaman resmi.
- Status Standard vs Enterprise edition untuk proyek ini tidak dicek.
