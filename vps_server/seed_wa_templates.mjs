// seed_wa_templates.mjs
import { initSqliteDb, dbGet, dbUpsert } from '/var/www/indopack/admin/server/db/sqlite.js';

initSqliteDb();

const defaultTemplates = [
  {
    id: 'WA_SURAT_JALAN_DISPATCH',
    nama: 'Pengiriman Surat Jalan & Driver',
    kategori: 'LOGISTIK',
    isDefault: true,
    teks: `Halo Kak *{{nama_customer}}*! 😊

Kabar baik, pesanan kemasan Kakak (Invoice: *{{nomor_invoice}}*) telah selesai dipickup oleh kurir dari gudang PT IndoPack Lestari:
📦 *No. Surat Jalan:* {{nomor_sj}}
🚚 *Kurir:* {{nama_driver}}
🚗 *Armada & Plat:* {{jenis_kendaraan}} ({{plat_nomor}})
📍 *Link Lacak:* {{link_lacak}}

Terlampir dokumen PDF Surat Jalan resmi sebagai tanda terima fisik saat barang tiba. Terima kasih atas kepercayaannya pada IndoPack! 🙏`
  },
  {
    id: 'WA_INVOICE_DP',
    nama: 'Pengingat Pembayaran DP Pesanan',
    kategori: 'PENJUALAN',
    isDefault: true,
    teks: `Halo Kak *{{nama_customer}}* dari *{{nama_brand}}*, salam dari PT IndoPack Lestari! 😊

Pesanan kemasan cup sablon Kakak tercatat pada:
📄 *Invoice:* {{nomor_invoice}}
📦 *Detail:* {{detail_pesanan}}
💰 *Total Tagihan:* Rp {{total_tagihan}}
💵 *Minimal DP 50%:* *Rp {{nominal_dp}}*

Agar pesanan dapat langsung dijadwalkan ke antrean mesin cetak hari ini, mohon pembayaran DP ditransfer ke rekening resmi:
🏦 *BCA: 6041697223* a.n *Andriansyah*

Setelah transfer, mohon kirimkan buktinya di sini ya Kak. Terima kasih! 🙏`
  },
  {
    id: 'WA_TAGIHAN_PELUNASAN',
    nama: 'Penagihan Piutang Jatuh Tempo',
    kategori: 'FINANCE',
    isDefault: true,
    teks: `Yth. Bpk/Ibu *{{nama_customer}}* (*{{nama_brand}}*),

Semoga usaha kemasannya berkah & lancar. Kami dari bagian administrasi keuangan PT IndoPack Lestari ingin mengonfirmasikan terkait tagihan:
📄 *No. Invoice:* {{nomor_invoice}}
📅 *Jatuh Tempo:* {{jatuh_tempo}}
💳 *Sisa Tagihan:* *Rp {{sisa_nominal}}*

Pembayaran dapat ditransfer ke rekening resmi kami:
🏦 *BCA: 6041697223* a.n *Andriansyah*

Apabila ada kendala pencocokan faktur atau pembayaran sudah dilakukan, mohon kirimkan buktinya agar kami bantu rekonsiliasi. Terima kasih banyak atas kerja samanya! 🙏`
  },
  {
    id: 'WA_UPDATE_RESI',
    nama: 'Update Resi Ekspedisi & Tracking',
    kategori: 'LOGISTIK',
    isDefault: true,
    teks: `Halo Kak *{{nama_customer}}*! 😊

Pesanan Kakak saat ini sedang dalam perjalanan via ekspedisi:
📦 *No. Surat Jalan:* {{nomor_sj}}
🚚 *Ekspedisi:* {{nama_ekspedisi}}
📋 *No. Resi:* *{{nomor_resi}}*
🔗 *Link Pelacakan:* {{link_lacak}}

Mohon pastikan ada staf yang standby di lokasi saat kurir tiba. Terima kasih! 🙏`
  },
  {
    id: 'WA_DRIVER_PO_LINK',
    nama: 'Koordinasi Kedatangan Supir Supplier (Magic Link)',
    kategori: 'SUPPLIER',
    isDefault: true,
    teks: `Halo Bpk Supir Supplier *{{nama_supplier}}*, salam dari Gudang PT IndoPack Lestari.

Terkait pengiriman bahan baku untuk *PO {{nomor_po}}*, saat mulai berangkat menuju gudang kami mohon klik link berikut di HP Anda agar loading dock kami segera dikosongkan & dipersiapkan:
🔗 *{{link_driver_dispatch}}*

Terima kasih atas kerja samanya dan hati-hati di jalan! 🙏`
  }
];

dbUpsert('kv', 'app_settings_wa_templates', {
  id: 'app_settings_wa_templates',
  value: defaultTemplates,
  updatedAt: new Date().toISOString()
});

console.log('✅ Berhasil menyimpan 5 template default WhatsApp ke SQLite database!');
