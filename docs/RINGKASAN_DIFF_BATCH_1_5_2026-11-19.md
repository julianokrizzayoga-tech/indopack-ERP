# Ringkasan Diff & Verifikasi Batch 1–5 + Opsi B · 19 November 2026

Dokumen handoff ini merangkum seluruh perubahan di `C:/src/gudangku_flutter` untuk review independen (Codex / Owner). Seluruh pengujian memakai data sintetis pada loopback (`127.0.0.1`), tanpa perubahan UI, tanpa menyentuh produksi (`124.156.207.199`), tanpa menghapus `test/zz_preview_pembukuan_test.dart`, dan tanpa `git commit` / deploy.

---

## 1. Daftar File yang Diubah / Ditambahkan

| Batch | File | Tujuan |
|---|---|---|
| **Batch 1** | `vps_server/db/rekeningStaging.js` *(baru)* | Daftar rekening sintetis bersama (`REKENING_STAGING_BAWAAN`), generator ID permanen deterministik (`idRekeningStabil`), normalisasi ubah alias tanpa mengganti `id`/`kodeAkun`, urutan deterministik. |
| **Batch 1** | `vps_server/db/rekeningStaging.test.js` *(baru)* | Unit test ID permanen lintas perangkat, ubah alias, dan pengurutan deterministik. |
| **Batch 1** | `lib/core/payment_methods.dart` | Tambah `alias`, `kodeAkun`, `PaymentMethod.idStabil(...)`, `cocok(...)`, penyimpanan alias lama saat rename, `stagingDefaults`, `cari(...)`, `simpanRekening(...)`, `terapkanStaging(...)`. |
| **Batch 1** | `lib/core/mutasi_bank.dart` | Resolusi `rekeningId` dari registry staging saat `imporMutasiBank`, pertahankan identitas BCA lama (`BM-BCA-`), cegah penggantian ID otomatis pada mutasi historis ambigu. |
| **Batch 1 & 2** | `tool/staging_pembayaran.dart` | Bootstrap `GET /api/transactions/rekening-staging` ke `app.rekening` + `pembayaranStaging`, dan sinkronisasi status `DITERIMA` surat jalan dari server saat restart. |
| **Batch 1, 2, Opsi B** | `lib/core/pembayaran_vps_staging.dart` | Registry rekening staging aktif, resolusi `kodeAkun` kanonik, `terimaSuratJalan(...)` atomik via server, dan dukungan parameter `otorisasiOwner` / `alasanOtorisasi`. |
| **Batch 2, Opsi B** | `lib/core/antrean_pembayaran_staging.dart` | Antrean Hive untuk `konfirmasiSuratJalan(...)` / `snapshotSuratJalan(...)` / `akuiSuratJalan(...)` serta penerusan `otorisasiOwner` / `alasanOtorisasi` (bersihkan antrean pada HTTP `403`). |
| **Batch 2** | `lib/core/indopack_repository.dart` | Delegasi `confirmDeliveryReceipt` pada mode staging ke `staging.terimaSuratJalan(...)`. |
| **Batch 2** | `vps_server/db/suratJalanStaging.js` *(baru)* | Konfirmasi tanda terima surat jalan + pelunasan COD dalam satu transaksi PostgreSQL dengan satu identitas tindakan (`SJ-TERIMA-<id>`). |
| **Batch 2** | `vps_server/routes/suratJalan.js` | Endpoint staging `GET/POST /api/surat-jalan/:id/terima-staging` (tolak `403` untuk Operator pada COD) dan `GET /api/surat-jalan` membaca langsung dari PostgreSQL pada mode staging. |
| **Batch 3** | `vps_server/db/jalurKasStaging.js` *(baru)* | Pencatatan atomik `catatPengeluaranSupplierAtomik` (Debit `2100 Hutang Usaha`, Kredit Kas/Bank) dan `catatTransferAntarRekeningAtomik` (Debit Rekening Tujuan, Kredit Rekening Asal, nol dampak laba/rugi). |
| **Batch 3** | `vps_server/db/jalurKasStaging.test.js` *(baru)* | Unit test pemisahan jurnal, penolakan lebih bayar (`409`), penolakan slot ke-4 pasca-refund (`409`), dan penolakan mutasi tanpa referensi unik (`400`). |
| **Batch 1 & 3** | `vps_server/routes/transactions.js` | Endpoint staging terisolasi: `GET/POST/PUT /api/transactions/rekening-staging`, `POST /api/transactions/pengeluaran-supplier-staging`, `POST /api/transactions/transfer-rekening-staging`. |
| **Batch 1–3, Opsi B** | `vps_server/db/postgres.js` | Wrapper PostgreSQL transaksional untuk rekening staging, surat jalan staging, pengeluaran supplier, transfer antarrekening, dan reload koleksi `logs` saat Opsi B. |
| **Opsi B** | `vps_server/db/pembayaranAtomik.js`, `vps_server/routes/invoices.js`, `vps_server/db/pembayaranAtomik.test.js` | Otorisasi khusus Owner (`otorisasiOwner: true` + `alasanOtorisasi` 5–200 karakter) untuk melunasi sisa pasca-3-slot setelah refund beserta audit log `OTORISASI_PELUNASAN_PASCA_3_SLOT` dalam 1 transaksi; Admin tetap terkunci 3 slot (`409`/`403`). |
| **Batch 4 & 5** | `tool/uji_penerimaan_dan_pulih_staging.test.cjs` *(baru)* | Uji penerimaan 2 worker + Auth Emulator (Admin tanpa DP → produksi → surat jalan → pelunasan & retry → jalur kas Batch 3 → kunci periode) + backup/restore penuh JSONB & 5 mirror relasional + latihan rollback. |
| **Batch 4 & 5** | `reports/BUKTI_PENERIMAAN_PULIH_STAGING_2026-11-19.json` *(baru)*, `docs/CUTOVER_DAN_PILIHAN_OWNER_2026-11-19.md` *(baru)* | Bukti terstruktur before/after PostgreSQL, keputusan final Owner (Batch 3), urutan migrasi, titik rollback, dan indikator pemantauan 72 jam. |
| **Uji Integrasi** | `test/antrean_pembayaran_staging_test.dart`, `tool/vps_dua_worker.test.cjs` | Penambahan uji Batch 1 (ID permanen & ubah alias) dan Batch 2 (tanda terima surat jalan COD lintas worker & restart). |

---

## 2. Perintah Uji Ulang Independen

```powershell
# 1) Unit test Node (Batch 1, 3, & Opsi B)
node --test vps_server/db/pembayaranAtomik.test.js vps_server/db/rekeningStaging.test.js vps_server/db/jalurKasStaging.test.js

# 2) Analisis statis & seluruh test Flutter
flutter analyze --no-pub
flutter test --no-pub

# 3) Live E2E: 2 worker VPS + PostgreSQL native + Auth Emulator + Flutter staging test
$env:INDOPACK_FLUTTER_STAGING = "1"
firebase.cmd emulators:exec --config tool/staging_auth.firebase.json --project demo-indopack-staging --only auth "node --test tool/vps_dua_worker.test.cjs"

# 4) Smoke test Web Admin di Chrome + 2 worker VPS + Auth Emulator
$env:INDOPACK_WEB_STAGING = "1"
firebase.cmd emulators:exec --config tool/staging_auth.firebase.json --project demo-indopack-staging --only auth "node --test tool/vps_dua_worker.test.cjs"

# 5) Uji penerimaan ujung-ke-ujung (Batch 4) + backup/restore penuh & rollback drill (Batch 5)
firebase.cmd emulators:exec --config tool/staging_auth.firebase.json --project demo-indopack-staging --only auth "node --test tool/uji_penerimaan_dan_pulih_staging.test.cjs"
```

---

## 3. Gerbang Sebelum Cutover Produksi (Menunggu Owner)
1. Review diff & persetujuan `git commit`.
2. Daftar rekening bank asli produksi + pemetaan bagan akun produksi.
3. Rekonsiliasi snapshot histori produksi (`node tool/rekonsiliasi_invoice_staging.mjs <snapshot.json>`).
4. Jadwal cutover & latihan `pg_dump` / `psql` fisik pada server VPS produksi.
