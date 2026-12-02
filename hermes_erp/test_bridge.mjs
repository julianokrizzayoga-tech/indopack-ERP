import { IndoPackToolBridge, REKENING_RESMI_PRD } from './tool_bridge.js';

console.log('🧪 Memulai Pengujian Unit & Dry-Run Hermes 3-Zona RBAC IndoPack (9 Skill Inti)...\n');

let passCount = 0;
let failCount = 0;

function assert(condition, testName) {
  if (condition) {
    console.log(`✅ [PASS] ${testName}`);
    passCount++;
  } else {
    console.error(`❌ [FAIL] ${testName}`);
    failCount++;
  }
}

async function runTests() {
  const mockSumberData = {
    invoices: [
      {
        id: 'INV-2026-089',
        nomorInvoice: 'INV-2026-089',
        customer: 'Cafe Kopi Sore',
        customerPhone: '081234567890',
        total: 1000000,
        dibayar: 0,
        status: 'MENUNGGU_DP',
        statusProduksi: 'listrik mati di lantai produksi', // Internal status sensitif
        items: [
          { nama: 'Cup 16oz Oval 7gr', qty: 2000, warnaSablon: 'Hitam', pasanganLid: 'Strawless 93mm', harga: 450, subtotal: 900000 }
        ]
      }
    ],
    workOrders: [
      { id: 'SPK-001', noSpk: 'SPK-001', mesin: 'Mesin 1', customer: 'Cafe Kopi Sore', nama: 'Cup 16oz Oval', targetQty: 2000, status: 'ANTRE' }
    ],
    purchaseOrders: [
      {
        id: 'PO-2026-045',
        nomorPo: 'PO-2026-045',
        supplier: 'Pabrik Plastik Kurnia',
        estimasiTiba: '13:00 WIB',
        items: [{ sku: 'CUP-16-OV', nama: 'Cup 16oz Oval', qty: 10000, sisaQty: 10000, hargaBeli: 280, total: 2800000 }]
      }
    ],
    suratJalan: [
      {
        id: 'SJ-089',
        nomorInvoice: 'INV-2026-089',
        ekspedisi: 'J&T Cargo',
        resi: 'JTC99887766',
        status: 'DIKIRIM',
        trackingUrl: 'https://track.biteship.com/JTC99887766'
      }
    ]
  };

  const bridge = new IndoPackToolBridge({ sumberData: mockSumberData });

  // =========================================================================
  // TEST ZONA A: OPERATOR BLIND QC & BLIND PO RECEIVING (0 RUPIAH)
  // =========================================================================
  console.log('--- TEST 1: Zona A Operator — Blind Invoice QC & Stripping Harga (0 Rupiah) ---');
  try {
    const qcBlind = await bridge.operator_get_blind_invoice_qc({ role: 'operator', invoiceId: 'INV-2026-089' });
    assert(qcBlind.sukses === true, 'Operator berhasil mengakses Blind Invoice QC');
    assert(qcBlind.blind_qc_mode === true, 'Flag blind_qc_mode aktif');
    assert(qcBlind.items[0].qtyPesanPcs === 2000, 'Operator dapat melihat Qty barang untuk QC & Packing');

    // VERIFIKASI 0 RUPIAH: Pastikan field finansial di-strip total
    const itemQc = qcBlind.items[0];
    assert(itemQc.harga === undefined && itemQc.subtotal === undefined, 'Field harga & subtotal di-strip total (0 Rupiah)');
    assert(qcBlind.totalTagihan === undefined && qcBlind.statusDp === undefined, 'Field total tagihan & DP tidak ada di respons operator');
  } catch (err) {
    assert(false, `Gagal uji Blind QC: ${err.message}`);
  }

  console.log('\n--- TEST 2: Zona A Operator — Blind PO Receiving (0 Harga Beli) ---');
  try {
    const poBlind = await bridge.operator_get_open_pos({ role: 'operator' });
    assert(poBlind.sukses === true, 'Operator dapat melihat daftar PO terbuka untuk hari ini');
    assert(poBlind.daftar_po[0].nomorPo === 'PO-2026-045', 'Nomor PO dan nama supplier tampil untuk verifikasi fisik');
    assert(poBlind.daftar_po[0].daftarItem[0].qtyPesanPcs === 10000, 'Operator melihat Qty fisik yang harus dihitung');
    assert(poBlind.daftar_po[0].daftarItem[0].hargaBeli === undefined, 'Harga beli supplier di-strip total dari operator');
  } catch (err) {
    assert(false, `Gagal uji Blind PO: ${err.message}`);
  }

  console.log('\n--- TEST 3: Zona A Operator — Pelaporan Lapangan (Strict Photo & Carry-over) ---');
  try {
    // A. Lapor selesai tanpa foto WAJIB DITOLAK
    try {
      await bridge.operator_report_task({ role: 'operator', workOrderId: 'SPK-001', statusLaporan: 'SELESAI', fotoUrl: '' });
      assert(false, 'Lapor selesai tanpa foto seharusnya ditolak!');
    } catch (e) {
      assert(e.message.includes('Wajib melampirkan foto'), 'Sistem menolak laporan selesai tanpa foto bukti fisik');
    }

    // B. Lapor selesai dengan foto DITERIMA
    const laporSelesai = await bridge.operator_report_task({
      role: 'operator',
      workOrderId: 'SPK-001',
      statusLaporan: 'SELESAI',
      qtySelesai: 2000,
      fotoUrl: 'https://cdn.indopack.com/bukti_spk001.jpg',
      idempotencyKey: 'IDEMP-SPK-001'
    });
    assert(laporSelesai.sukses === true && laporSelesai.status === 'SELESAI', 'Laporan selesai dengan foto berhasil dicatat');

    // C. Proteksi Idempotency: Kirim ulang key yang sama WAJIB DITOLAK
    try {
      await bridge.operator_report_task({
        role: 'operator',
        workOrderId: 'SPK-001',
        statusLaporan: 'SELESAI',
        qtySelesai: 2000,
        fotoUrl: 'https://cdn.indopack.com/bukti_spk001.jpg',
        idempotencyKey: 'IDEMP-SPK-001'
      });
      assert(false, 'Pengiriman ulang idempotency key seharusnya ditolak!');
    } catch (e) {
      assert(e.message.includes('duplikat'), 'Idempotency guard aktif mencegah pelaporan ganda');
    }
  } catch (err) {
    assert(false, `Gagal uji pelaporan operator: ${err.message}`);
  }

  console.log('\n--- TEST 4: Zona A Operator — Terima Fisik PO (Mode COD vs Tempo) ---');
  try {
    // Mode COD: Instruksi tahan supir & data harga diteruskan ke Staging Admin Zona B
    const terimaCod = await bridge.operator_receive_po({
      role: 'operator',
      poId: 'PO-2026-045',
      qtyBagus: 9800,
      qtyReject: 200,
      alasanReject: 'Kardus basah & cup penyok',
      fotoBarangUrl: 'https://cdn.indopack.com/foto_barang_po45.jpg',
      fotoFakturUrl: 'https://cdn.indopack.com/foto_faktur_po45.jpg',
      modePembayaran: 'COD',
      nominalFakturRahasia: 2800000
    });
    assert(terimaCod.sukses === true, 'Penerimaan fisik PO COD berhasil dicatat');
    assert(terimaCod.status === 'MENUNGGU_TRANSFER_ADMIN', 'Operator diinstruksikan menahan supir menunggu transfer Admin');
    assert(terimaCod.rincianFisik.qtyReject === 200, 'QC reject 200 pcs tercatat');
  } catch (err) {
    assert(false, `Gagal uji terima fisik PO: ${err.message}`);
  }

  // =========================================================================
  // TEST ZONA B: ADMIN & OWNER
  // =========================================================================
  console.log('\n--- TEST 5: Zona B Admin — 3-Way Matching Staging & Role Block Operator ---');
  try {
    // Operator mencoba akses Zona B -> HARUS 403
    try {
      await bridge.admin_get_daily_briefing({ role: 'operator' });
      assert(false, 'Operator seharusnya diblokir dari Zona B!');
    } catch (e) {
      assert(e.message.includes('Akses ditolak'), 'Operator diblokir total dari Zona B (403)');
    }

    // Admin mengakses staging 3-Way Matching hasil penerimaan PO dari Operator
    const staging = await bridge.admin_get_staging_goods_receipt({ role: 'admin' });
    assert(staging.sukses === true, 'Admin berhasil mengakses Staging Goods Receipt');
    assert(staging.total_antrean_matching >= 1, 'Data fisik & foto faktur dari operator masuk ke Staging Admin');
    assert(staging.staging[0].nominalFaktur === 2800000, 'Nominal faktur supplier tersimpan rahasia di Staging Admin untuk 3-Way Matching');
  } catch (err) {
    assert(false, `Gagal uji Staging 3-Way Matching: ${err.message}`);
  }

  console.log('\n--- TEST 6: Zona B Admin — Approval Tanpa DP & Diskon Khusus ---');
  try {
    const approveNoDp = await bridge.admin_approve_diskon_or_tanpa_dp({
      role: 'admin',
      invoiceId: 'INV-2026-089',
      tipeApproval: 'ORDER_TANPA_DP',
      isApproved: true,
      catatanAdmin: 'Pelanggan rutin cafe ternama'
    });
    assert(approveNoDp.sukses === true && approveNoDp.status === 'DISETUJUI', 'Admin berhasil memberikan persetujuan Tanpa DP');
  } catch (err) {
    assert(false, `Gagal uji approval tanpa DP: ${err.message}`);
  }

  // =========================================================================
  // TEST ZONA C: SALES PUBLIC CHATBOT & CUSTOMER SELF-TRACKING
  // =========================================================================
  console.log('\n--- TEST 7: Zona C Sales Bot — Anti-Bocor Data Rahasia Pabrik ---');
  try {
    const catalog = await bridge.public_get_catalog_and_quote({ role: 'sales_public', qty: 5000 });
    assert(catalog.sukses === true, 'Customer mendapatkan pricelist publik');
    assert(catalog.pricelist.hargaPerPcs === 420, 'Harga tier volume 5.000 pcs tepat Rp 420/pcs');
    assert(catalog.hpp === undefined && catalog.margin === undefined, 'HPP & Margin laba di-strip 100% dari respons chatbot publik');
    assert(catalog.pricelist.rekeningResmiPembayaran && catalog.pricelist.rekeningResmiPembayaran.status === 'BELUM_DIATUR', 'Rekening resmi default netral (BELUM_DIATUR) hingga diinput klien');
  } catch (err) {
    assert(false, `Gagal uji Anti-Bocor Zona C: ${err.message}`);
  }

  console.log('\n--- TEST 8: Zona C Customer — Self-Tracking 24/7 & Sanitasi Status Pabrik ---');
  try {
    // A. Nomor WA beda -> DITOLAK (Proteksi Privasi)
    const trackMaling = await bridge.public_get_own_order_status({
      role: 'sales_public',
      senderPhone: '089999999999', // Bukan pemilik invoice
      invoiceOrSjId: 'INV-2026-089'
    });
    assert(trackMaling.sukses === false && trackMaling.kode === 'AKSES_DITOLAK_NOMOR_TIDAK_COCOK', 'Percobaan stalking pesanan orang lain ditolak');

    // B. Nomor WA sah -> DITERIMA & STATUS PABRIK DISANITASI
    const trackSah = await bridge.public_get_own_order_status({
      role: 'sales_public',
      senderPhone: '081234567890', // Cocok dengan customerPhone
      invoiceOrSjId: 'INV-2026-089'
    });
    assert(trackSah.sukses === true, 'Customer sah berhasil melacak pesanan mandiri');
    assert(trackSah.statusProduksi.includes('proses produksi dan pengecekan kualitas'), 'Status pabrik "listrik mati" disanitasi menjadi status ramah & profesional');
    assert(!trackSah.statusProduksi.includes('listrik mati'), 'Kata "listrik mati" TIDAK bocor ke customer');
    assert(trackSah.logistik.resi === 'JTC99887766', 'Resi logistik BiteShip berhasil disajikan');
  } catch (err) {
    assert(false, `Gagal uji Self-Tracking: ${err.message}`);
  }

  console.log('\n--- TEST 9: Zona C — State Machine Human Handover & Auto-Mute ---');
  try {
    const custPhone = '081234567890';
    // A. Default state adalah BOT_ACTIVE
    const st1 = await bridge.public_manage_handover({ role: 'sales_public', phone: custPhone, aksi: 'CEK_STATUS' });
    assert(st1.state === 'BOT_ACTIVE' && st1.isMuted === false, 'Bot dalam keadaan aktif default');

    // B. Admin balas manual -> Auto-Mute Bot
    const stMute = await bridge.public_manage_handover({ role: 'sales_public', phone: custPhone, aksi: 'MUTE_BOT' });
    assert(stMute.state === 'HUMAN_HANDOVER', 'Bot otomatis terbungkam (Muted) saat Admin membalas chat');

    // C. Admin ketik /bot_resume -> Bot aktif kembali
    const stResume = await bridge.public_manage_handover({ role: 'sales_public', phone: custPhone, aksi: 'RESUME_BOT' });
    assert(stResume.state === 'BOT_ACTIVE', 'Bot berhasil diaktifkan kembali melalui perintah resume');
  } catch (err) {
    assert(false, `Gagal uji Human Handover: ${err.message}`);
  }

  console.log('\n=============================================');
  console.log(`📊 Hasil Akhir: ${passCount} LULUS, ${failCount} GAGAL`);
  console.log('=============================================');

  if (failCount > 0) {
    process.exit(1);
  }
}

runTests().catch((e) => {
  console.error('Fatal Test Error:', e);
  process.exit(1);
});
