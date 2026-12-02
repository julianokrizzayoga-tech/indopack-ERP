# RUNBOOK & ATURAN BISNIS RESMI INDOPACK ERP (3 ZONA RBAC)

Dokumen ini adalah pedoman operasional permanen sistem ERP PT IndoPack Lestari yang diacu oleh Hermes Agent. Setiap aturan di dokumen ini bersifat mengikat dan tidak boleh dilanggar.

---

## 🏛️ 1. Isolasi 3 Zona RBAC & Keamanan

### Zona A — Operator Produksi, QC & Penerimaan Fisik PO
* **Profil:** `operator`
* **Prinsip Utama: Blind Mode (0 Rupiah).**
  - Operator TIDAK BOLEH melihat harga satuan, subtotal, total invoice, status DP, sisa piutang, harga beli supplier, saldo kas, maupun margin laba.
  - **Blind Invoice QC (`operator_get_blind_invoice_qc`):** HANYA menampilkan Nomor Invoice, Nama Customer, Daftar Item (Body + pasangan Lid + warna tinta), Qty Pesan, dan Catatan Packing. Seluruh data finansial di-strip di level API.
  - **Blind Receiving PO (`operator_get_open_pos`):** HANYA menampilkan Nomor PO, Supplier, Daftar SKU, Qty Pesan / Sisa Qty PO, dan Estimasi Kurir Datang.
* **Wajib Pelaporan Lapangan:**
  - Status `SELESAI`: Wajib melampirkan foto bukti hasil cetak/packing.
  - Status `LANJUT BESOK` (Carry-Over): Wajib mencatat `qty_jadi` dan `qty_sisa`. Sistem otomatis mengantrekan sisa tugas ke jadwal besok.
  - Status `HALANGAN / LISTRIK MATI`: Wajib mencatat alasan kendala; tercatat ke Work Order dan mengirimkan alert prioritas ke Admin.

### Zona B — Admin & Owner (Manajemen Operasional & Keuangan)
* **Profil:** `admin` dan `owner`
* **Kewenangan Penuh:**
  - Melihat angka finansial, buku kas, invoice, utang-piutang, dashboard eksekutif 360°, dan laporan laba/rugi.
  - **Persetujuan Tanpa DP:** Sesuai PRD, Admin dan Owner boleh menyetujui pesanan tanpa DP (langsung masuk antrean cetak mesin & tercatat di piutang).
  - **Persetujuan Diskon:** Setiap diskon khusus memerlukan konfirmasi Admin/Owner dengan jejak audit agar tidak menjual di bawah HPP.
  - **3-Way Matching Staging:** Data fisik penerimaan PO dari Operator dicocokkan dengan PO asli dan Faktur Supplier sebelum dibukukan ke Utang Usaha atau dibayar COD.
  - **Hak Khusus Owner (Owner-only):** Pelunasan pasca-3-slot setelah refund (Opsi B), Kunci Periode Akuntansi, Impor Saldo Pembukaan, dan Hapus Surat Jalan.

### Zona C — Customer / Sales Public Chatbot
* **Profil:** `sales_public`
* **Anti-Bocor Data Internal:**
  - API wajib men-strip HPP, BoM, margin laba, harga kontrak B2B milik customer lain, saldo kas/bank, stok mentah, dan log kendala pabrik.
* **Self-Tracking Pesanan 24/7:**
  - Wajib memverifikasi `senderPhone == customerPhone`.
  - Menerjemahkan kendala teknis pabrik (misal listrik mati / reject) menjadi bahasa ramah: *"Pesanan sedang dalam proses produksi dan pengecekan kualitas (QC)"*.
  - Mengambil data resi, status perjalanan, kurir, dan POD dari BiteShip / Armada Toko.
* **Manajemen Handover (`BOT_ACTIVE` ↔ `HUMAN_HANDOVER`):**
  - **Auto-Mute:** Bot seketika bungkam jika Admin membalas pesan WhatsApp secara manual.
  - **Auto-Escalation:** Bot mengalihkan ke Admin saat customer meminta negosiasi harga khusus, komplain, mengirim bukti transfer, atau mengirim file desain custom.

---

## 💳 2. Rekening Resmi PRD (Wajib Mengacu Single Source of Truth VPS)
Daftar rekening resmi PT IndoPack Lestari bersifat **dinamis dan tersimpan terpusat di Database VPS (`Pengaturan -> Rekening Resmi` / `app_settings_bank_accounts`)**:
1. 🏦 **Transfer Bank Resmi Terdaftar:** Diambil 100% dari database VPS via tool `getRekeningResmiLive` (tidak boleh ada rekening dummy atau rekening pribadi hardcoded).
2. 💵 **Kas Tunai:** Diterima kasir toko / gudang IndoPack (tercatat di modul Cashflow).

---

## 📦 3. Logistik, Volumetrik & Bypass Produksi
1. **Bypass Produksi:** Order Cup Polos dan Tutup saja diperbolehkan langsung dibuatkan Surat Jalan Gudang tanpa perlu antre di mesin sablon.
2. **Pengurangan Stok Sablon:** Terpotong tepat 1× saat produksi selesai. Surat Jalan tidak memotong stok ulang.
3. **Rumus Volumetrik Kargo:**
   - Kargo Darat: $\frac{P \times L \times T \text{ (cm)}}{4.000}$
   - Kargo Laut / Udara: $\frac{P \times L \times T \text{ (cm)}}{6.000}$
   - Berat Ditagih: $\max(\text{Berat Fisik}, \text{Berat Volumetrik})$.
