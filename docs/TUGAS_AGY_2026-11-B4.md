# Tugas agy — batch 4 (rapikan + rekonsiliasi)

Dari: Claude Code. Ikuti `.agents/rules/indopack-standar-agy.md`. Laporan: `docs/LAPORAN_AGY_2026-11-B4.md`.

D1 (R4). **Cek saldo rekening koran**: parser mutasi membaca kolom saldo bila ada (`BarisMutasiBank` tambah `saldo`
   opsional); layar Rekonsiliasi menampilkan "Saldo bank Rp X vs saldo app Rp Y, selisih Rp Z" per rekening pada tanggal
   mutasi terakhir. Test parser + hitungan.
D2 (R3). **Pencocokan mutasi lebih ketat**: di `runPersistentBankReconciliation`, kalau ada >1 kas calon pasangan
   (nominal+tanggal sama), JANGAN pasangkan otomatis; tampilkan di tab "Perlu dicek" untuk dipilih admin. Test.
D3 (T29). **Ongkir pabrik dibagi menurut nilai barang** (bukan rata per pcs) di `terimaPo`, dengan pilihan "rata per pcs"
   tetap ada. Acuan ERPNext Landed Cost Voucher "Amount". Test.
D4 (T30). **Retur supplier sebagai nota kredit**: retur membuat dokumen kredit (hutang negatif / piutang supplier) yang
   tertaut ke PO asal barang, bukan mengubah nominal hutang lama. Jurnal tetap seimbang; test saldo 2100/2150.
D5 (T31). **terimaPo atomik**: validasi semua (faktur ganda, periode tutup buku, barang ada) SEBELUM menulis apa pun;
   kalau gagal di tengah, tidak ada stok tanpa hutang. Test.
D6. **Refactor tanpa ubah perilaku**: pindahkan `perluTindakan` dan fungsi mutasi bank keluar dari
   `indopack_repository.dart` ke modul sendiri (`lib/core/perlu_tindakan.dart`, `lib/core/mutasi_bank.dart`) sebagai
   extension. Satu domain per commit; semua test lama tetap hijau tanpa diubah.
D7. **Pindahkan file server Firebase ke repo Flutter** (izin owner 2026-11-10). Salin dari
   `C:/Users/juliano krizza yoga/.gemini/antigravity/scratch/gudang-admin-native-kotlin/`: `firestore.rules`, `firebase.json`,
   `.firebaserc`, `functions/` (TANPA `node_modules`) ke `C:/src/gudangku_flutter/firebase/`. Tambah
   `firebase/functions/node_modules/` ke `.gitignore`. JANGAN deploy, JANGAN hapus apa pun di repo Kotlin. Di repo Kotlin
   tambah satu catatan di `docs/HANDOFF.md`: sumber rules/functions sekarang `gudangku_flutter/firebase`. Cek isi salinan
   sama persis (`diff -r`, kecuali node_modules) dan tulis hasilnya di laporan.
D8. **Perbaiki field ganda dari batch 3 (C1)**: `HutangPiutangEntity.supplierId` sama dengan `pihakId` (untuk HUTANG,
   `pihakId` sudah = id supplier). Hapus `supplierId` dari entity; pembaca memakai `pihakId`. `fromJson` tetap membaca
   `pihakId ?? supplierId` supaya data yang sudah tertulis tidak putus. Test lama tetap hijau; tambah satu test data lama
   yang hanya punya `supplierId`.
