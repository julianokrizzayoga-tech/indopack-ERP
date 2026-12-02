import { Router } from 'express';
import fs from 'node:fs';
import { sanitizeAgentPlainText } from '../utils/agentGuardrails.js';
import { dbGet as sqliteDbGet } from '../db/sqlite.js';
import { uraiTanggalAlami, hitungAgingPiutang, hitungRekomendasiRestock, hitungDashboardSemua, hitungNeracaEkuitas, buatUrlGrafikNeraca } from '../utils/analisisBisnis.js';
import { buatNineRouterClient, buatAiClientDariEnv } from '../utils/nineRouterClient.js';
import { detectIntent, parseIndonesianNumber, isPertanyaanStrategiAtauKonten } from '../utils/nlpClassifier.js';
import {
  daftarKategoriKas,
  tambahKategoriKas,
  hapusKategoriKas,
  simpanAturanKategori,
  tebakKategoriOtomatis,
  parseMutasiBuffer,
  parseBatchStrukTeks,
} from '../utils/mutasiAgentEngine.js';
import { stageErpExcelImport } from '../utils/erpExcelImporter.js';

function bacaMapDariEnvAtauDisk(keyName, env = process.env, envPath = process.env.ENV_FILE_PATH || '/var/www/indopack/admin/server/.env') {
  if (env === process.env) {
    try {
      if (fs.existsSync(envPath)) {
        const fc = fs.readFileSync(envPath, 'utf8');
        const re = new RegExp(`^${keyName}=(.+)$`, 'm');
        const m = fc.match(re);
        if (m) {
          const clean = m[1].trim().replace(/^['"](.*)['"]$/, '$1');
          process.env[keyName] = clean;
          return JSON.parse(clean);
        }
      }
    } catch {}
  }
  if (!env[keyName]) return {};
  try {
    const raw = String(env[keyName]).trim();
    const clean = raw.replace(/^['"](.*)['"]$/, '$1');
    return JSON.parse(clean);
  } catch {
    return {};
  }
}

export function simpanEnvVar(keyName, value, envPath = process.env.ENV_FILE_PATH || '/var/www/indopack/admin/server/.env') {
  try {
    process.env[keyName] = value;
    if (fs.existsSync(envPath)) {
      const content = fs.readFileSync(envPath, 'utf8');
      const lines = content.split('\n').filter((l) => !l.startsWith(`${keyName}=`));
      const safeVal = value.startsWith('{') || value.startsWith('[') ? `'${value}'` : value;
      lines.push(`${keyName}=${safeVal}`);
      fs.writeFileSync(envPath, lines.join('\n'));
    }
    return true;
  } catch (e) {
    console.error(`[simpanEnvVar ${keyName} Error]`, e.message);
    return false;
  }
}

/// Baca pemetaan chat_id Telegram staf yang diizinkan (disk-aware agar sinkron antar worker PM2).
export function bacaPetaStafTelegram(env = process.env, envPath = process.env.ENV_FILE_PATH || '/var/www/indopack/admin/server/.env') {
  return bacaMapDariEnvAtauDisk('TELEGRAM_STAFF_MAP_JSON', env, envPath);
}

export function bacaPetaStafHermes(env = process.env, envPath = process.env.ENV_FILE_PATH || '/var/www/indopack/admin/server/.env') {
  return bacaMapDariEnvAtauDisk('HERMES_STAFF_MAP_JSON', env, envPath);
}

/// Simpan pemetaan staf Telegram & sinkronkan ke HERMES_STAFF_MAP_JSON di .env.
export function simpanPetaStafTelegram(staffMap, envPath = process.env.ENV_FILE_PATH || '/var/www/indopack/admin/server/.env') {
  const jsonStr = JSON.stringify(staffMap);
  const ok = simpanEnvVar('TELEGRAM_STAFF_MAP_JSON', jsonStr, envPath);
  try {
    const hermesMap = {};
    for (const s of Object.values(staffMap || {})) {
      if (s?.phone) {
        hermesMap[String(s.phone)] = {
          staffId: s.staffId || 'STF',
          name: s.nama || 'Staf',
          role: s.role || 'gudang',
          aktif: s.aktif !== false,
        };
      }
    }
    simpanEnvVar('HERMES_STAFF_MAP_JSON', JSON.stringify(hermesMap), envPath);
  } catch {}
  return ok;
}

function buatPdfMinimalBuffer(judul, barisList = []) {
  const esc = (s) => String(s || '').replace(/[()\\]/g, (ch) => `\\${ch}`);
  const lines = [judul, ...barisList].slice(0, 35);
  const textOps = lines.map((line, i) => `BT /F1 ${i === 0 ? 14 : 10} Tf 45 ${760 - i * 18} Td (${esc(line)}) Tj ET`).join('\n');
  const stream = Buffer.from(textOps, 'utf8');
  const objs = [
    '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
    '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
    '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>\nendobj\n',
    `4 0 obj\n<< /Length ${stream.length} >>\nstream\n${textOps}\nendstream\nendobj\n`,
    '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
  ];
  let out = '%PDF-1.4\n';
  const offsets = [0];
  for (const obj of objs) {
    offsets.push(Buffer.byteLength(out, 'utf8'));
    out += obj;
  }
  const xrefOffset = Buffer.byteLength(out, 'utf8');
  out += `xref\n0 ${objs.length + 1}\n0000000000 65535 f \n`;
  for (let i = 1; i <= objs.length; i++) {
    out += `${String(offsets[i]).padStart(10, '0')} 00000 n \n`;
  }
  out += `trailer\n<< /Size ${objs.length + 1} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`;
  return Buffer.from(out, 'utf8');
}

function getConfiguredBankLines(bullet = '-') {
  try {
    const kv = sqliteDbGet('kv', 'app_settings_bank_accounts');
    const raw = Array.isArray(kv?.value) ? kv.value : Array.isArray(kv) ? kv : [];
    const active = raw.filter((b) => b && b.aktif !== false && (b.nomorRekening || b.bank || b.nama));
    if (active.length > 0) {
      return active.map((b) => {
        const bankLabel = String(b.bank || b.nama || 'Bank').trim();
        const rek = String(b.nomorRekening || '-').trim();
        const an = String(b.atasNama || b.nama || 'PT IndoPack Lestari').trim();
        const tag = b.isPrimary ? ' (Utama)' : '';
        return `${bullet} ${bankLabel}: ${rek} a.n. ${an}${tag}`;
      });
    }
  } catch {}
  return [`${bullet} Rekening resmi belum diatur (input di Pengaturan -> Rekening Resmi)`];
}

async function muatPdfKit() {
  try {
    const mod = await import('pdfkit');
    return mod?.default || mod || null;
  } catch {
    return null;
  }
}

/// Generate buffer PDF Invoice resmi siap kirim ke Telegram menggunakan pdfkit (atau fallback %PDF-1.4 minimal).
export async function buatPdfInvoiceBuffer({ invoice, customerName } = {}) {
  const inv = invoice || {};
  const noInv = inv.nomorInvoice || inv.id || 'INV-DRAFT';
  const cust = customerName || inv.customer || inv.customerName || 'Customer Umum';
  const tgl = String(inv.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10);
  const total = Number(inv.total || inv.totalTagihan || inv.sisaTagihan || 0);
  const sisa = Number(inv.sisaTagihan ?? inv.sisaPiutang ?? total);
  const dibayar = Math.max(0, total - sisa);

  const PDFDocument = await muatPdfKit();
  if (!PDFDocument) {
    return buatPdfMinimalBuffer(`PT INDOPACK LESTARI - INVOICE ${noInv}`, [
      `Tanggal: ${tgl}`,
      `Customer: ${cust}`,
      `Jatuh Tempo: ${inv.jatuhTempo || '-'}`,
      `Status: ${inv.statusProduksi || inv.status || '-'}`,
      `Total Nilai Order: Rp ${total.toLocaleString('id-ID')}`,
      `Sudah Dibayar / DP: Rp ${dibayar.toLocaleString('id-ID')}`,
      `Sisa Tagihan Pelunasan: Rp ${sisa.toLocaleString('id-ID')}`,
      'Rekening Resmi:',
      ...getConfiguredBankLines('-'),
    ]);
  }

  return new Promise((resolve, reject) => {
    try {
      const doc = new PDFDocument({ size: 'A4', margin: 45 });
      const chunks = [];
      doc.on('data', (c) => chunks.push(c));
      doc.on('end', () => resolve(Buffer.concat(chunks)));
      doc.on('error', reject);

      doc.fontSize(16).fillColor('#8E0E24').text('PT INDOPACK LESTARI', { bold: true });
      doc.fontSize(9).fillColor('#4B5563').text('Produsen Kemasan & Sablon Cup Rotary | Tangerang');
      doc.moveDown(0.5);
      doc.moveTo(45, doc.y).lineTo(550, doc.y).strokeColor('#E5E7EB').stroke();
      doc.moveDown(1);

      doc.fontSize(14).fillColor('#111827').text(`INVOICE: ${noInv}`);
      doc.fontSize(10).fillColor('#374151');
      doc.text(`Tanggal: ${tgl}`);
      doc.text(`Kepada Yth: ${cust}`);
      doc.text(`Jatuh Tempo: ${inv.jatuhTempo || '-'}`);
      doc.text(`Status Produksi: ${inv.statusProduksi || inv.status || '-'}`);
      doc.moveDown(1);

      doc.fontSize(11).fillColor('#111827').text('Rincian Tagihan:');
      doc.fontSize(10).text(`• Total Nilai Order      : Rp ${total.toLocaleString('id-ID')}`);
      doc.text(`• Sudah Dibayar / DP     : Rp ${dibayar.toLocaleString('id-ID')}`);
      doc.fillColor('#8E0E24').text(`• Sisa Tagihan Pelunasan : Rp ${sisa.toLocaleString('id-ID')}`);
      doc.moveDown(1.5);

      doc.fontSize(9.5).fillColor('#111827').text('Rekening Pembayaran Resmi PT IndoPack Lestari:');
      const bankLines = getConfiguredBankLines('•');
      doc.fillColor('#374151');
      for (const line of bankLines) {
        doc.text(line);
      }
      doc.end();
    } catch (e) {
      reject(e);
    }
  });
}

/// Generate buffer PDF Kartu Piutang (Customer Statement of Account) standar Odoo/SAP.
export async function buatPdfStatementBuffer({ statement } = {}) {
  const st = statement || {};
  const PDFDocument = await muatPdfKit();
  if (!PDFDocument) {
    return buatPdfMinimalBuffer(`KARTU PIUTANG - ${st.customer || '-'}`, [
      'PT INDOPACK LESTARI - Statement of Account',
      `Total Order (${st.jumlahInvoice || 0} invoice): Rp ${Number(st.totalOrder || 0).toLocaleString('id-ID')}`,
      `Total Dibayar: Rp ${Number(st.totalDibayar || 0).toLocaleString('id-ID')}`,
      `Sisa Piutang Berjalan: Rp ${Number(st.sisaPiutang || 0).toLocaleString('id-ID')}`,
      ...(st.rincian || []).slice(0, 20).map(
        (r) => `- ${r.nomorInvoice} (${r.tanggal}) | Total: Rp ${Number(r.total).toLocaleString('id-ID')} | Sisa: Rp ${Number(r.sisa).toLocaleString('id-ID')} | Tempo: ${r.jatuhTempo}`,
      ),
    ]);
  }

  return new Promise((resolve, reject) => {
    try {
      const doc = new PDFDocument({ size: 'A4', margin: 45 });
      const chunks = [];
      doc.on('data', (c) => chunks.push(c));
      doc.on('end', () => resolve(Buffer.concat(chunks)));
      doc.on('error', reject);

      doc.fontSize(15).fillColor('#8E0E24').text('KARTU PIUTANG (STATEMENT OF ACCOUNT)');
      doc.fontSize(9.5).fillColor('#4B5563').text('PT INDOPACK LESTARI · Laporan Rekap Order & Pembayaran');
      doc.moveDown(1);
      doc.fontSize(11).fillColor('#111827').text(`Customer: ${st.customer || '-'}`);
      doc.fontSize(10).text(`Total Order (${st.jumlahInvoice || 0} invoice): Rp ${Number(st.totalOrder || 0).toLocaleString('id-ID')}`);
      doc.text(`Total Dibayar: Rp ${Number(st.totalDibayar || 0).toLocaleString('id-ID')}`);
      doc.fillColor('#8E0E24').text(`Sisa Piutang Berjalan: Rp ${Number(st.sisaPiutang || 0).toLocaleString('id-ID')}`);
      doc.moveDown(1);

      doc.fillColor('#111827').text('Daftar Invoice:');
      for (const r of (st.rincian || []).slice(0, 25)) {
        doc.fontSize(9.5).text(
          `- ${r.nomorInvoice} (${r.tanggal}) | Total: Rp ${Number(r.total).toLocaleString('id-ID')} | Sisa: Rp ${Number(r.sisa).toLocaleString('id-ID')} | Tempo: ${r.jatuhTempo}`,
        );
      }
      doc.end();
    } catch (e) {
      reject(e);
    }
  });
}

/// Format inline keyboard Telegram untuk konfirmasi / revisi / batal sebelum eksekusi.
export function tombolKonfirmasiTelegram(draftId, kodeKonfirmasi) {
  return {
    inline_keyboard: [
      [
        { text: 'Setujui & Jalankan', callback_data: `CONFIRM:${draftId}:${kodeKonfirmasi}` },
        { text: 'Revisi', callback_data: `REVISE:${draftId}` },
        { text: 'Batal', callback_data: `CANCEL:${draftId}` },
      ],
    ],
  };
}

function formatToolResult(toolResult) {
  const { tool, items } = toolResult;
  if (!items || (Array.isArray(items) && items.length === 0)) {
    switch (tool) {
      case 'stok':
        return '📦 *Stok Produk*\n\nTidak ada produk yang cocok dengan pencarian.';
      case 'piutang_jatuh_tempo':
        return '💳 *Piutang Jatuh Tempo*\n\nAlhamdulillah, tidak ada piutang yang jatuh tempo saat ini.';
      case 'hutang_jatuh_tempo':
        return '📝 *Hutang Supplier Jatuh Tempo*\n\nTidak ada hutang supplier yang jatuh tempo saat ini.';
      case 'daftar_dalam_perjalanan':
        return '🚚 *Pengiriman Dalam Perjalanan*\n\nSaat ini belum ada pengiriman aktif yang sedang dalam perjalanan.';
      case 'restock':
        return '📦 *Perlu Restock*\n\nSemua stok produk saat ini aman (di atas batas minimum).';
      case 'repeat_order':
        return '🔄 *Repeat Order*\n\nBelum ada perkiraan repeat order yang perlu difollow up.';
      default:
        return `ℹ️ *${tool}*\n\nTidak ada data ditemukan.`;
    }
  }

  if (tool === 'stok') {
    const list = Array.isArray(items) ? items : [items];
    const baris = list.slice(0, 15).map((p) =>
      `• *${p.nama || p.sku}*\n  SKU: \`${p.sku}\` | Fisik: *${p.fisik ?? 0}* | Tersedia: *${p.tersedia ?? 0}*`
    ).join('\n\n');
    return `📦 *Stok Produk (${list.length} item)*:\n\n${baris}${list.length > 15 ? `\n\n_...dan ${list.length - 15} item lainnya._` : ''}`;
  }

  if (tool === 'piutang_jatuh_tempo') {
    const list = Array.isArray(items) ? items : [items];
    const baris = list.slice(0, 10).map((inv) =>
      `• *${inv.customer || inv.namaCustomer || 'Customer'}* (${inv.nomorInvoice || inv.id || '-'})\n  Nominal: *Rp ${Number(inv.sisaPiutang || inv.total || 0).toLocaleString('id-ID')}* | Jatuh tempo: ${inv.jatuhTempo || '-'}`
    ).join('\n\n');
    return `💳 *Piutang Jatuh Tempo (${list.length} invoice)*:\n\n${baris}`;
  }

  if (tool === 'hutang_jatuh_tempo') {
    const list = Array.isArray(items) ? items : [items];
    const baris = list.slice(0, 10).map((h) =>
      `• *${h.supplier || h.namaSupplier || 'Supplier'}*\n  Nominal: *Rp ${Number(h.sisaHutang || h.total || 0).toLocaleString('id-ID')}* | Jatuh tempo: ${h.jatuhTempo || '-'}`
    ).join('\n\n');
    return `📝 *Hutang Supplier Jatuh Tempo (${list.length} tagihan)*:\n\n${baris}`;
  }

  if (tool === 'daftar_dalam_perjalanan') {
    const list = Array.isArray(items) ? items : [items];
    const baris = list.slice(0, 10).map((sj) =>
      `• *${sj.nomorSuratJalan || sj.id || '-'}* → ${sj.customer || '-'}\n  Ekspedisi: ${sj.kurir || sj.ekspedisi || '-'} | Resi: \`${sj.resi || '-'}\``
    ).join('\n\n');
    return `🚚 *Pengiriman Dalam Perjalanan (${list.length})*:\n\n${baris}`;
  }

  if (tool === 'cari_invoice') {
    const list = Array.isArray(items) ? items : [items];
    if (list.length === 0) return '🔍 *Pencarian Invoice*\n\nTidak ditemukan invoice yang cocok dengan kriteria.';
    const baris = list.slice(0, 5).map((inv) =>
      `• *${inv.customer}* (\`${inv.nomorInvoice}\`)\n  Total: *Rp ${inv.total.toLocaleString('id-ID')}* | Sisa: *Rp ${inv.sisaTagihan.toLocaleString('id-ID')}*\n  Status: \`${inv.status}\` | Produksi: \`${inv.statusProduksi}\``
    ).join('\n\n');
    return `🔍 *Ditemukan ${list.length} Invoice*:\n\n${baris}`;
  }

  if (tool === 'verifikasi_transfer_bank') {
    const { nominalTransfer, pengirim, kandidatCocok } = toolResult;
    if (!kandidatCocok || kandidatCocok.length === 0) {
      return `💳 *Verifikasi Transfer Bank*\n\nNominal: *Rp ${Number(nominalTransfer).toLocaleString('id-ID')}*\nPengirim: *${pengirim}*\n\n⚠️ Tidak ditemukan invoice yang nominal sisanya pas. Mohon cek manual di menu Pembukuan.`;
    }
    const kandidat = kandidatCocok[0];
    return `🎯 *Bukti Transfer Cocok!*\n\n• Nominal: *Rp ${Number(nominalTransfer).toLocaleString('id-ID')}*\n• Pengirim: *${pengirim}*\n\nCocok dengan:\n• Invoice: \`${kandidat.nomorInvoice}\` (*${kandidat.customer}*)\n• Total Order: Rp ${kandidat.totalOrder.toLocaleString('id-ID')}\n• Sisa Tagihan: *Rp ${kandidat.sisaTagihan.toLocaleString('id-ID')}*\n• Tipe: \`${kandidat.tipeKecocokan}\` (Tingkat Keyakinan: *${kandidat.keyakinan}*)\n\n_Silakan konfirmasi pelunasan untuk mengizinkan penerbitan Surat Jalan._`;
  }

  if (tool === 'jadwal_kapasitas_sablon') {
    return `⚙️ *Estimasi Kapasitas Sablon Rotary (MRP)*\n\n${toolResult.rekomendasi}\n\n• Kecepatan cetak: *${toolResult.kapasitasMesinHarian.toLocaleString('id-ID')} pcs/hari*\n• Antrean saat ini: *${toolResult.antreanSaatIniPcs.toLocaleString('id-ID')} pcs*\n• Estimasi Selesai: *${toolResult.perkiraanSelesai}*`;
  }

  if (tool === 'estimasi_kubikasi_kargo') {
    return `📦 *Estimasi Kubikasi Kargo (Ditanggung Customer)*\n\n• Jumlah Dus: *${toolResult.jumlahDus} dus* (${toolResult.dimensiDusCm} cm)\n• Berat Volume: *${toolResult.totalBeratVolumeKg} kg volume*\n• Tujuan: *${toolResult.tujuan}*\n• Estimasi Total Ongkir: *Rp ${toolResult.estimasiOngkirTotal.toLocaleString('id-ID')}* (~Rp ${toolResult.estimasiPerDus.toLocaleString('id-ID')}/dus)\n\n💡 _Ongkir bersifat Freight Collect (bayar ke kurir kargo saat barang sampai di tujuan)._`;
  }

  if (tool === 'cek_margin_order') {
    return `📊 *Analisa Margin Laba Kotor*\n\n• Jenis Cup: *${toolResult.jenisCup}*\n• Harga Jual: *Rp ${toolResult.hargaJualPerPcs}/pcs*\n• Total HPP (Cup + Sablon): *Rp ${toolResult.totalHppPerPcs}/pcs*\n• Laba Kotor: *Rp ${toolResult.labaKotorPerPcsRp}/pcs* (*${toolResult.marginKotorPersen}%*)\n• Status: \`${toolResult.statusMargin}\`\n\n💡 _${toolResult.rekomendasi}_`;
  }

  if (tool === 'three_way_matching') {
    const list = Array.isArray(items) ? items : [];
    if (list.length === 0) return '🔍 *SAP 3-Way Matching*\n\nBelum ada data PO supplier yang perlu dicocokkan.';
    const baris = list.slice(0, 8).map((r) =>
      `• *${r.nomorPo}* (${r.supplier})\n  PO: *${r.qtyPo} pcs* (Rp ${r.totalPo.toLocaleString('id-ID')}) | Fisik: *${r.qtyDiterimaFisik} pcs* | Faktur: Rp ${r.totalFakturSupplier.toLocaleString('id-ID')}\n  Status: \`${r.statusMatch}\` → ${r.tindakan}`
    ).join('\n\n');
    return `📑 *SAP 3-Way Matching (${list.length} PO)*:\n\n${baris}`;
  }

  if (tool === 'customer_statement') {
    const { customer, jumlahInvoice, totalOrder, totalDibayar, sisaPiutang, rincian } = toolResult;
    const baris = (rincian || []).slice(0, 8).map((inv) =>
      `• \`${inv.nomorInvoice}\` (${inv.tanggal}) — Total Rp ${Number(inv.total).toLocaleString('id-ID')} | Sisa: *Rp ${Number(inv.sisa).toLocaleString('id-ID')}*`
    ).join('\n');
    return [
      `📄 *KARTU PIUTANG (STATEMENT OF ACCOUNT)*`,
      `• *Customer:* ${customer}`,
      `• *Total Order (${jumlahInvoice || 0} inv):* Rp ${Number(totalOrder || 0).toLocaleString('id-ID')}`,
      `• *Total Dibayar:* Rp ${Number(totalDibayar || 0).toLocaleString('id-ID')}`,
      `• *Sisa Piutang:* *Rp ${Number(sisaPiutang || 0).toLocaleString('id-ID')}*`,
      '',
      baris || '_Tidak ada riwayat invoice._',
    ].join('\n');
  }

  if (tool === 'cek_umur_screen') {
    const list = Array.isArray(items) ? items : [];
    if (list.length === 0) return '🖨️ *Odoo Screen/Cylinder Life*\n\nBelum ada catatan pemakaian screen sablon rotary.';
    const baris = list.slice(0, 10).map((s) =>
      `• *${s.desain}* (${s.customer})\n  Pemakaian: *${s.totalCetakPcs.toLocaleString('id-ID')} / ${s.batasUmurPcs.toLocaleString('id-ID')} pcs* (${s.persentasePakai}%)\n  Status: \`${s.statusScreen}\` — _${s.rekomendasi}_`
    ).join('\n\n');
    return `🖨️ *Pemantauan Umur Screen Rotary*:\n\n${baris}`;
  }

  if (tool === 'cek_limit_kredit') {
    const list = Array.isArray(items) ? items : [];
    if (list.length === 0) return '🛡️ *SAP Credit Limit Check*\n\nData customer tidak ditemukan.';
    const baris = list.map((c) =>
      `• *${c.customer}*\n  Piutang Aktif: *Rp ${c.piutangAktif.toLocaleString('id-ID')}* + Order Baru: Rp ${c.orderBaruDiajukan.toLocaleString('id-ID')}\n  Batas Kredit: Rp ${c.batasKredit.toLocaleString('id-ID')} | Overdue >30hr: *${c.jumlahOverdueLebih30Hari}*\n  Status: \`${c.statusKredit}\`\n  _${c.alasan}_`
    ).join('\n\n');
    return `🛡️ *SAP Credit Limit Check*:\n\n${baris}`;
  }

  if (tool === 'audit_prapenutupan') {
    const list = toolResult.checklist || [];
    const baris = list.map((c) =>
      `${c.status === 'OK' ? '✅' : (c.status === 'INFO' ? 'ℹ️' : '⚠️')} *${c.poin}:* ${c.jumlah} item (\`${c.status}\`)`
    ).join('\n');
    return `📋 *SAP Pre-Close Period Audit*\nStatus: *${toolResult.statusKeseluruhan}*\n\n${baris}`;
  }

  if (tool === 'analisis_rfm_customer') {
    const list = Array.isArray(items) ? items : [];
    const rs = toolResult.ringkasanSegmen || {};
    if (list.length === 0) return '📊 *Analisa RFM Pelanggan*\n\nBelum ada data transaksi invoice customer.';
    const baris = list.slice(0, 10).map((c) =>
      `• *${c.customer}* (\`${c.segmen}\`)\n  ${c.frequency}x order · Total *Rp ${Number(c.monetary || 0).toLocaleString('id-ID')}* · Order terakhir ${c.recencyHari} hari lalu`
    ).join('\n\n');
    return [
      `📊 *Segmentasi RFM Pelanggan (${toolResult.totalCustomer || list.length} customer)*`,
      `Champion: *${rs.CHAMPION || 0}* · Loyal: *${rs.LOYAL || 0}* · At-Risk: *${rs.AT_RISK_CHURN || 0}* · Dormant: *${rs.DORMANT || 0}*`,
      '',
      baris,
    ].join('\n');
  }

  return `📋 *Hasil ${tool}*:\n\`\`\`json\n${JSON.stringify(items, null, 2)}\n\`\`\``;
}

export function buatRouterTelegram({
  layananHermes,
  env = process.env,
  kirimPesanTelegram = null,
  kirimDokumenTelegramHook = null,
  unduhDokumenTelegramHook = null,
  nineRouterClient = null,
  dbAll = null,
  dbGet = null,
  dbUpsert = null,
  importDeps = {},
} = {}) {
  const router = Router();
  const botToken = env.TELEGRAM_BOT_TOKEN || '';
  const webhookSecret = env.TELEGRAM_WEBHOOK_SECRET || '';
  let _resolvedDbAll = dbAll;
  let _resolvedDbGet = dbGet || sqliteDbGet;
  let _resolvedDbUpsert = dbUpsert;
  const lastBatchDraftByChat = new Map();
  const mediaGroupBatch = new Map();

  async function pastikanSqlite() {
    if (_resolvedDbAll && _resolvedDbUpsert && _resolvedDbGet) return;
    try {
      const m = await import('../db/sqlite.js');
      if (!_resolvedDbAll) _resolvedDbAll = m.dbAll;
      if (!_resolvedDbGet) _resolvedDbGet = m.dbGet;
      if (!_resolvedDbUpsert) _resolvedDbUpsert = m.dbUpsert;
    } catch {}
  }
  if (!dbAll || !dbUpsert) {
    pastikanSqlite();
  }

  const clientAI =
    nineRouterClient ||
    layananHermes?.nineRouterClient ||
    buatAiClientDariEnv(env);

  async function kirimAksiChat(chatId, action = 'typing') {
    if (!botToken) return { skipped: true };
    try {
      await fetch(`https://api.telegram.org/bot${botToken}/sendChatAction`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ chat_id: chatId, action }),
        signal: AbortSignal.timeout(3000),
      });
    } catch {}
  }

  async function unduhBufferTelegram(fileId) {
    if (!botToken || !fileId) return null;
    try {
      const infoResp = await fetch(`https://api.telegram.org/bot${botToken}/getFile?file_id=${fileId}`, { signal: AbortSignal.timeout(5000) });
      const infoJson = await infoResp.json();
      if (!infoJson.ok || !infoJson.result?.file_path) return null;
      const fileUrl = `https://api.telegram.org/file/bot${botToken}/${infoJson.result.file_path}`;
      const fileResp = await fetch(fileUrl, { signal: AbortSignal.timeout(8000) });
      if (!fileResp.ok) return null;
      const arrayBuf = await fileResp.arrayBuffer();
      return Buffer.from(arrayBuf);
    } catch (e) {
      console.error('[unduhBufferTelegram Error]', e.message);
      return null;
    }
  }

  async function balasTelegram(chatId, text, replyMarkup = undefined) {
    text = sanitizeAgentPlainText(text);
    if (kirimPesanTelegram) {
      return kirimPesanTelegram({ chatId, text, replyMarkup });
    }
    if (!botToken) return { skipped: true };
    for (let attempt = 1; attempt <= 3; attempt++) {
      try {
        const resp = await fetch(`https://api.telegram.org/bot${botToken}/sendMessage`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            chat_id: chatId,
            text,
            ...(replyMarkup ? { reply_markup: replyMarkup } : {}),
          }),
          signal: AbortSignal.timeout(8000),
        });
        return resp.json();
      } catch (e) {
        console.error(`[Telegram balasTelegram Attempt ${attempt} Failed]:`, e.message);
        if (attempt === 3) return { ok: false, error: e.message };
        await new Promise((r) => setTimeout(r, 500));
      }
    }
  }

  async function kirimFotoTelegram(chatId, photoUrl, caption) {
    caption = sanitizeAgentPlainText(caption);
    if (kirimPesanTelegram) {
      return kirimPesanTelegram({ chatId, photoUrl, text: caption, caption });
    }
    if (!botToken) return { skipped: true };
    try {
      const resp = await fetch(`https://api.telegram.org/bot${botToken}/sendPhoto`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          chat_id: chatId,
          photo: photoUrl,
          caption,
        }),
        signal: AbortSignal.timeout(8000),
      });
      return resp.json();
    } catch (e) {
      console.error('[Telegram kirimFotoTelegram Error]', e.message);
      return { ok: false, error: e.message };
    }
  }

  async function kirimFotoBufferTelegram(chatId, buffer, filename = 'produk_indopack.png', mimeType = 'image/png', caption = '') {
    caption = sanitizeAgentPlainText(caption);
    if (kirimPesanTelegram) {
      return kirimPesanTelegram({
        chatId,
        photoFilename: filename,
        photoBufferBytes: buffer.length,
        mimeType,
        text: caption || `Gambar ${filename}`,
        caption,
      });
    }
    if (!botToken) return { skipped: true };
    try {
      const form = new FormData();
      form.append('chat_id', chatId);
      if (caption) form.append('caption', caption);
      form.append('photo', new Blob([buffer], { type: mimeType || 'image/png' }), filename);
      const resp = await fetch(`https://api.telegram.org/bot${botToken}/sendPhoto`, {
        method: 'POST',
        body: form,
        signal: AbortSignal.timeout(15000),
      });
      return resp.json();
    } catch (e) {
      console.error('[Telegram kirimFotoBufferTelegram Error]', e.message);
      return { ok: false, error: e.message };
    }
  }

  async function kirimDokumenTelegram(chatId, buffer, filename, caption = '') {
    caption = sanitizeAgentPlainText(caption);
    if (kirimDokumenTelegramHook) {
      return kirimDokumenTelegramHook({ chatId, buffer, filename, caption });
    }
    if (kirimPesanTelegram) {
      return kirimPesanTelegram({ chatId, documentFilename: filename, documentBytes: buffer.length, text: caption || `Dokumen ${filename}` });
    }
    if (!botToken) return { skipped: true };
    try {
      const form = new FormData();
      form.append('chat_id', chatId);
      form.append('caption', caption);
      form.append('document', new Blob([buffer], { type: 'application/pdf' }), filename);
      const resp = await fetch(`https://api.telegram.org/bot${botToken}/sendDocument`, {
        method: 'POST',
        body: form,
        signal: AbortSignal.timeout(12000),
      });
      return resp.json();
    } catch (e) {
      console.error('[Telegram kirimDokumenTelegram Error]', e.message);
      return { ok: false, error: e.message };
    }
  }

  router.post('/webhook', async (req, res) => {
    if (env.NODE_ENV === 'production' && !webhookSecret) {
      return res.status(503).json({ success: false, error: 'Secret webhook Telegram belum dikonfigurasi.' });
    }
    if (webhookSecret) {
      const hdr = req.header('x-telegram-bot-api-secret-token');
      if (hdr !== webhookSecret) {
        return res.status(403).json({ success: false, error: 'Secret token Telegram tidak valid.' });
      }
    }

    const update = req.body ?? {};
    const cb = update.callback_query;
    const msg = update.message;

    // 1. Kunci Keamanan: Hanya izinkan obrolan pribadi (1-on-1 private chat), abaikan grup
    const chat = cb?.message?.chat ?? msg?.chat;
    if (chat?.type && chat.type !== 'private') {
      return res.json({ success: true, ignored: 'group_chat_not_allowed' });
    }

    const chatId = String(chat?.id ?? '');
    const senderId = String((cb?.from ?? msg?.from)?.id ?? '');
    if ((env.NODE_ENV === 'production' || senderId) && (!senderId || senderId !== chatId)) {
      return res.status(403).json({ success: false, error: 'Identitas pengirim Telegram tidak cocok dengan chat pribadi.' });
    }
    const currentStaffMap = bacaPetaStafTelegram(env);
    const stafTg = currentStaffMap[chatId];

    // 2. Kunci Keamanan: Allowlist ketat. Jika tidak terdaftar, catat ke audit log dan tolak seketika.
    if (!chatId || !stafTg || stafTg.aktif === false) {
      const foreignName = msg?.from ? `${msg.from.first_name || ''} ${msg.from.last_name || ''} (@${msg.from.username || '-'})`.trim() : 'Anonim';
      if (layananHermes?.store?.catatAudit) {
        layananHermes.store.catatAudit({
          chatId,
          phone: '',
          nama: foreignName,
          role: 'unauthorized',
          action: 'ACCESS_ATTEMPT',
          detail: msg?.text || '',
          status: 'BLOCKED',
        });
      }
      return res.status(403).json({ success: false, error: 'Chat ID Telegram tidak terdaftar pada allowlist staf.' });
    }

    const phone = String(stafTg.phone || '');
    const userRole = String(stafTg.role || 'gudang').toLowerCase();
    let namaTelegram = null;
    if (msg?.from) {
      const parts = [msg.from.first_name, msg.from.last_name].filter(Boolean).join(' ').trim();
      if (parts && msg.from.username) {
        namaTelegram = `${parts} (@${msg.from.username})`;
      } else if (parts) {
        namaTelegram = parts;
      } else if (msg.from.username) {
        namaTelegram = `@${msg.from.username}`;
      } else {
        namaTelegram = `ID:${msg.from.id}`;
      }
    }
    const namaStaf = namaTelegram || stafTg.nama || 'Bapak/Ibu';

    try {
      // Helper format pratinjau batch mutasi / struk massal
      function formatPreviewBatch(judul, rows, draftId) {
        const masuk = rows.filter((r) => r.tipe === 'MASUK').reduce((s, r) => s + Number(r.nominal || 0), 0);
        const keluar = rows.filter((r) => r.tipe === 'KELUAR').reduce((s, r) => s + Number(r.nominal || 0), 0);
        const baris = rows.slice(0, 12).map((r, idx) => {
          const ikon = r.tipe === 'MASUK' ? '🟢 IN' : '🔴 OUT';
          const autoTag = r.sumberKategori === 'KEBIASAAN_OTOMATIS' ? ' _(Auto Kebiasaan)_' : '';
          return `${idx + 1}. \`${r.tanggal}\` ${ikon} *Rp ${Number(r.nominal || 0).toLocaleString('id-ID')}*\n   ${r.keterangan} -> *${r.kategori}*${autoTag}`;
        });
        if (rows.length > 12) baris.push(`_...dan ${rows.length - 12} baris lainnya._`);
        return [
          `${judul} (*${rows.length} baris*)`,
          '━━━━━━━━━━━━━━━━━━━━',
          ...baris,
          '━━━━━━━━━━━━━━━━━━━━',
          `• *Total Kredit / Masuk:* Rp ${masuk.toLocaleString('id-ID')}`,
          `• *Total Debit / Keluar:* Rp ${keluar.toLocaleString('id-ID')}`,
          `• *ID Draf:* \`${draftId}\``,
          '',
          '_Tip: Ketik `ubah kategori baris 1 Bensin & Transportasi` bila ingin mengubah kategori & ajari agent otomatis._',
        ].join('\n');
      }

      // 3. Penanganan klik tombol inline Setujui / Revisi / Batal
      if (cb?.data) {
        const parts = String(cb.data).split(':');
        const aksi = parts[0];
        const draftId = parts[1];
        const kode = parts[2];
        if (aksi === 'CONFIRM' && draftId && kode) {
          await pastikanSqlite();
          const draftSebelum = layananHermes.store.bacaDraft ? layananHermes.store.bacaDraft(draftId) : null;
          const hasil = await layananHermes.konfirmasiDrafAksi(phone, {
            draftId,
            kodeKonfirmasi: kode,
            messageId: `TG-CB-${cb.id}`,
            deps: {
              dbAllFn: _resolvedDbAll,
              dbGetFn: _resolvedDbGet,
              dbUpsertFn: _resolvedDbUpsert,
              ...importDeps,
            },
          });

          if (draftSebelum && draftSebelum.jenis === 'draft_excel_impor_erp') {
            lastBatchDraftByChat.delete(String(chatId));
            await balasTelegram(
              chatId,
              hasil.summaryText || `✅ *Impor Excel Berhasil!* (\`${draftId}\`)`,
              undefined,
              'Markdown',
            );
            if (layananHermes?.store?.catatAudit) {
              layananHermes.store.catatAudit({
                chatId,
                phone,
                nama: namaStaf,
                role: userRole,
                action: 'COMMIT_EXCEL_ERP',
                detail: `${draftSebelum.payload?.staged?.kind || 'EXCEL'} (${draftId})`,
                status: 'ALLOWED',
              });
            }
            return res.json({ success: true, data: hasil });
          }

          if (!hasil.idempotent && draftSebelum && (draftSebelum.jenis === 'draft_mutasi_batch' || draftSebelum.jenis === 'draft_struk_batch')) {
            const items = Array.isArray(draftSebelum.payload?.items) ? draftSebelum.payload.items : [];
            let saved = 0;
            let totalMasuk = 0;
            let totalKeluar = 0;
            for (const item of items) {
              if (item.skip) continue;
              const nom = Number(item.nominal || 0);
              if (nom <= 0) continue;
              const isIn = item.tipe === 'MASUK';
              const txId = `TRX-TG-${Date.now()}-${saved}`;
              const tgl = String(item.tanggal || new Date().toISOString().slice(0, 10)).slice(0, 10);
              const kat = item.kategori || (isIn ? 'Penjualan' : 'Operasional');
              const akun = item.rekening || draftSebelum.payload?.rekening || (isIn ? '1102 Bank BCA' : '1101 Kas Tunai');
              const txObj = {
                id: txId,
                date: tgl,
                tanggal: tgl,
                type: isIn ? 'in' : 'out',
                tipe: isIn ? 'MASUK' : 'KELUAR',
                category: kat,
                kategori: kat,
                amount: nom,
                nominal: nom,
                description: item.keterangan || kat,
                keterangan: item.keterangan || kat,
                rekening: akun,
                source: draftSebelum.jenis === 'draft_mutasi_batch' ? 'Telegram Mutasi Bank' : 'Telegram Batch Struk',
                createdBy: namaStaf,
                createdAt: new Date().toISOString(),
              };
              if (_resolvedDbUpsert) _resolvedDbUpsert('transactions', txId, txObj);
              simpanAturanKategori({
                deskripsi: item.keterangan || '',
                kategori: kat,
                tipe: item.tipe || 'KELUAR',
                dbAll: _resolvedDbAll,
                dbUpsert: _resolvedDbUpsert,
              });
              saved += 1;
              if (isIn) totalMasuk += nom;
              else totalKeluar += nom;
            }
            lastBatchDraftByChat.delete(String(chatId));
            await balasTelegram(
              chatId,
              `✅ *${saved} Transaksi Massal Diposting ke Cashflow*\n• Masuk: *Rp ${totalMasuk.toLocaleString('id-ID')}*\n• Keluar: *Rp ${totalKeluar.toLocaleString('id-ID')}*\n• Aturan kategori otomatis dipelajari untuk transaksi berulang berikutnya.`,
              undefined,
              'Markdown',
            );
            if (layananHermes?.store?.catatAudit) {
              layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'COMMIT_BATCH_CASHFLOW', detail: `${draftId} (${saved} rows)`, status: 'ALLOWED' });
            }
            return res.json({ success: true, data: { ...hasil, committedCount: saved, totalMasuk, totalKeluar } });
          }

          if (!hasil.idempotent && draftSebelum && draftSebelum.jenis === 'draft_invoice') {
            const p = draftSebelum.payload || {};
            const invObj = {
              nomorInvoice: hasil.nomorInvoice || `INV-STG-${draftId}`,
              customer: p.customer || 'Customer Prospek',
              tanggal: p.tanggal || new Date().toISOString().slice(0, 10),
              jatuhTempo: p.jatuhTempo || '-',
              statusProduksi: `PENAWARAN (${p.produk || 'Cup Custom'} · ${Number(p.qty || 0).toLocaleString('id-ID')} pcs @ Rp ${Number(p.hargaSatuan || 0).toLocaleString('id-ID')})`,
              total: Number(p.subtotal || 0),
              sisaTagihan: Number(p.subtotal || 0),
            };
            const pdfBuf = await buatPdfInvoiceBuffer({ invoice: invObj, customerName: invObj.customer });
            const safeNo = String(invObj.nomorInvoice).replace(/[^A-Za-z0-9_-]/g, '-');
            const fname = `Penawaran_${safeNo}.pdf`;
            await kirimDokumenTelegram(
              chatId,
              pdfBuf,
              fname,
              `📄 *Penawaran / Draft Invoice Disetujui*\n• No: \`${invObj.nomorInvoice}\`\n• Customer: *${invObj.customer}*\n• Total: *Rp ${invObj.total.toLocaleString('id-ID')}*\n• DP 50%: *Rp ${Number(p.dp50 || Math.round(invObj.total * 0.5)).toLocaleString('id-ID')}*`,
            );
            if (layananHermes?.store?.catatAudit) {
              layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'CONFIRM_DRAFT_PENAWARAN', detail: invObj.nomorInvoice, status: 'ALLOWED' });
            }
            return res.json({ success: true, data: { ...hasil, pdfGenerated: true, filename: fname, bytes: pdfBuf.length } });
          }

          await balasTelegram(chatId, `Disetujui (${draftId}). Status: ${hasil.status || 'SELESAI'}${hasil.resi ? ` · Resi: ${hasil.resi}` : ''}`);
          if (layananHermes?.store?.catatAudit) {
            layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'CONFIRM_DRAFT', detail: draftId, status: 'ALLOWED' });
          }
          return res.json({ success: true, data: hasil });
        }
        if (aksi === 'REVISE' && draftId) {
          await balasTelegram(chatId, `Silakan ketik instruksi revisi untuk draf ${draftId}. Belum ada dokumen/booking yang dijalankan.`);
          return res.json({ success: true, data: { status: 'MENUNGGU_REVISI', draftId } });
        }
        await balasTelegram(chatId, `Draf ${draftId || ''} dibatalkan.`);
        return res.json({ success: true, data: { status: 'DIBATALKAN', draftId } });
      }

      // 4. Pesan teks & media staf
      const text = String(msg?.text || msg?.caption || '').trim();
      const messageId = `TG-MSG-${update.update_id ?? msg?.message_id ?? Date.now()}`;
      if (!layananHermes.store.klaimPesan(messageId, phone)) {
        return res.json({ success: true, data: { duplicate: true, messageId } });
      }

      // --- PENANGANAN MULTIMODAL: FOTO STRUK, BUKTI TRANSFER & DOKUMEN ---
      if (msg?.photo && Array.isArray(msg.photo) && msg.photo.length > 0) {
        await kirimAksiChat(chatId, 'typing');
        const largestPhoto = msg.photo[msg.photo.length - 1];
        const fileId = largestPhoto.file_id;
        const buf = await unduhBufferTelegram(fileId);

        let analisis = null;
        if (clientAI?.analisisGambar) {
          analisis = await clientAI.analisisGambar({
            imageBuffer: buf || Buffer.from(fileId),
            mimeType: 'image/jpeg',
            role: userRole,
            promptTambahan: text,
          });
        }

        if (!analisis && text) {
          // Ekstrak cerdas dari caption foto saat AI Vision offline
          const nomCaption = parseIndonesianNumber(text);
          if (nomCaption > 0) {
            const isTransferCap = /\b(tf|transfer|trf|pelunasan|lunas|dp|bca|mandiri|bni|bukti)\b/i.test(text);
            analisis = {
              jenis: isTransferCap ? 'TRANSFER_CUSTOMER' : 'PENGELUARAN',
              nominal: nomCaption,
              kategori: isTransferCap ? 'Pelunasan Invoice' : (/bensin|solar|tol/i.test(text) ? 'Bensin & Transportasi' : 'Operasional'),
              rekening: /mandiri/i.test(text) ? '1103 Mandiri' : (/bni/i.test(text) ? '1104 BNI' : (isTransferCap ? '1102 Bank BCA' : '1101 Kas Tunai')),
              pihakTerkait: text,
              keterangan: text,
              tanggal: new Date().toISOString().slice(0, 10),
              ringkasan: 'Diekstrak dari caption foto',
            };
          }
        }

        if (!analisis || (!Number(analisis.nominal) && analisis.jenis !== 'BUKTI_TERIMA' && analisis.jenis !== 'REJECT_QC')) {
          await balasTelegram(
            chatId,
            '📷 *Foto Diterima!*\n\nAI Vision sedang belum dikonfigurasi/offline atau nominal struk belum terbaca.\nMohon kirim ulang atau balas dengan caption berisi nominal & keterangan, contoh:\n• `tf 2.25jt pelunasan Kopi Ruang Rasa`\n• `bensin 45rb kas tunai`',
            undefined,
            'Markdown',
          );
          return res.json({ success: true, data: { imageParsed: false, needsCaption: true } });
        }

        if (analisis.jenis === 'TRANSFER_CUSTOMER') {
          const matchRes = layananHermes.jalankanToolBaca(phone, 'verifikasi_transfer_bank', {
            nominal: Number(analisis.nominal || 0),
            pengirim: analisis.pihakTerkait || '',
            catatan: `${analisis.keterangan || ''} ${text || ''}`.trim(),
          });
          const invCocok = matchRes?.kandidatCocok?.[0] || null;
          const draf = layananHermes.buatDrafAksi(phone, 'draft_struk', {
            nominal: Number(analisis.nominal || 0),
            kategori: 'Pelunasan Invoice',
            rekening: analisis.rekening || '1102 Bank BCA',
            catatan: `Transfer ${analisis.pihakTerkait || 'Customer'} - ${invCocok?.nomorInvoice || 'Invoice'} (${invCocok?.tipeKecocokan || 'MANUAL'})`,
            tanggal: analisis.tanggal || new Date().toISOString().slice(0, 10),
            buktiPath: `telegram_transfer_${fileId}.jpg`,
          });
          const markup = tombolKonfirmasiTelegram(draf.draftId, draf.kodeKonfirmasi);
          const pesanTransfer = [
            '💳 *BUKTI TRANSFER CUSTOMER TERDETEKSI*',
            '━━━━━━━━━━━━━━━━━━━━',
            `• *Pengirim / Info:* ${analisis.pihakTerkait || '-'}`,
            `• *Nominal:* *Rp ${Number(analisis.nominal || 0).toLocaleString('id-ID')}*`,
            `• *Rekening:* ${analisis.rekening || '1102 Bank BCA'}`,
            invCocok
              ? `• *Cocok Invoice:* \`${invCocok.nomorInvoice}\` (*${invCocok.customer}*)\n  Tipe: \`${invCocok.tipeKecocokan}\` (Keyakinan: *${invCocok.keyakinan}*)\n  Sisa Tagihan: *Rp ${Number(invCocok.sisaTagihan).toLocaleString('id-ID')}*`
              : '• *Cocok Invoice:* _Belum ditemukan nominal sisa yang pas, mohon cek via `cari invoice`._',
            '━━━━━━━━━━━━━━━━━━━━',
            'Konfirmasi & catat pembayaran transfer ini?',
          ].join('\n');
          await balasTelegram(chatId, pesanTransfer, markup, 'Markdown');
          return res.json({ success: true, data: { imageParsed: true, analisis, match: matchRes, draf } });
        }

        if (analisis.jenis === 'PENGELUARAN' || (analisis.nominal && Number(analisis.nominal) > 0)) {
          await pastikanSqlite();
          const autoKat = analisis.kategori || tebakKategoriOtomatis({
            deskripsi: `${analisis.keterangan || ''} ${analisis.pihakTerkait || ''}`,
            tipe: 'KELUAR',
            dbAll: _resolvedDbAll,
          }).kategori;
          const itemStruk = {
            tanggal: analisis.tanggal || new Date().toISOString().slice(0, 10),
            keterangan: `${analisis.keterangan || 'Struk/Bon'} (${analisis.pihakTerkait || 'Bon Toko'})`,
            tipe: 'KELUAR',
            nominal: Number(analisis.nominal || 0),
            kategori: autoKat,
            rekening: analisis.rekening || '1101 Kas Tunai',
            buktiPath: `telegram_photo_${fileId}.jpg`,
          };

          // Jika foto dikirim sebagai album multi-struk Telegram (media_group_id), gabung ke batch draft!
          if (msg.media_group_id) {
            const mgKey = `${chatId}:${msg.media_group_id}`;
            const cur = mediaGroupBatch.get(mgKey) || [];
            cur.push(itemStruk);
            mediaGroupBatch.set(mgKey, cur);
            if (cur.length >= 2) {
              const prevBatchId = lastBatchDraftByChat.get(String(chatId));
              let drafBatch;
              if (prevBatchId && layananHermes.store.bacaDraft(prevBatchId)?.jenis === 'draft_struk_batch') {
                drafBatch = layananHermes.revisiDrafAksi(phone, { draftId: prevBatchId, patchPayload: { items: [...cur] } });
              } else {
                drafBatch = layananHermes.buatDrafAksi(phone, 'draft_struk_batch', { items: [...cur], rekening: '1101 Kas Tunai' });
              }
              lastBatchDraftByChat.set(String(chatId), drafBatch.draftId);
              const markup = tombolKonfirmasiTelegram(drafBatch.draftId, drafBatch.kodeKonfirmasi);
              await balasTelegram(chatId, formatPreviewBatch('🧾 *ALBUM BATCH STRUK PENGELUARAN*', cur, drafBatch.draftId), markup, 'Markdown');
              return res.json({ success: true, data: { imageParsed: true, batchMode: true, count: cur.length, draft: drafBatch } });
            }
          }

          const draf = layananHermes.buatDrafAksi(phone, 'draft_struk', {
            nominal: itemStruk.nominal,
            kategori: autoKat,
            rekening: itemStruk.rekening,
            catatan: itemStruk.keterangan,
            tanggal: itemStruk.tanggal,
            buktiPath: itemStruk.buktiPath,
          });
          const markup = tombolKonfirmasiTelegram(draf.draftId, draf.kodeKonfirmasi);
          const pesanStruk = [
            '🧾 *STRUK PENGELUARAN TERDETEKSI*',
            '━━━━━━━━━━━━━━━━━━━━',
            `• *Jenis:* ${analisis.jenis}`,
            `• *Nominal:* *Rp ${Number(analisis.nominal || 0).toLocaleString('id-ID')}*`,
            `• *Kategori:* ${autoKat}`,
            `• *Akun Kas:* ${itemStruk.rekening}`,
            `• *Pihak/Toko:* ${analisis.pihakTerkait || '-'}`,
            `• *Keterangan:* ${analisis.keterangan || '-'}`,
            `• *Tanggal:* ${itemStruk.tanggal}`,
            '━━━━━━━━━━━━━━━━━━━━',
            'Simpan transaksi pengeluaran ini ke buku kas ERP?',
          ].join('\n');
          await balasTelegram(chatId, pesanStruk, markup, 'Markdown');
          return res.json({ success: true, data: { imageParsed: true, analisis, draf } });
        }

        await balasTelegram(chatId, `📷 *Foto Diterima*: ${analisis.ringkasan || 'Foto berhasil dianalisis.'}`);
        return res.json({ success: true, data: { imageParsed: true, analisis } });
      }

      // --- PENANGANAN DOKUMEN: MUTASI BANK CSV/EXCEL & PDF ---
      if (msg?.document) {
        const doc = msg.document;
        const filename = doc.file_name || 'dokumen';
        const isCsv = /\.csv$/i.test(filename);
        const isExcel = /\.(xlsx|xls)$/i.test(filename);
        await kirimAksiChat(chatId, 'typing');
        if (isCsv || isExcel) {
          let docBuf = null;
          if (unduhDokumenTelegramHook) {
            docBuf = await unduhDokumenTelegramHook({ fileId: doc.file_id, filename });
          } else if (doc.file_id) {
            docBuf = await unduhBufferTelegram(doc.file_id);
          }

          if (docBuf) {
            if (!['owner', 'admin', 'finance'].includes(userRole)) {
              await balasTelegram(chatId, '⛔ *Akses Ditolak*\nImpor dokumen Excel/mutasi hanya untuk Owner atau Admin terdaftar.');
              return res.status(403).json({ success: false, error: 'Akses ditolak' });
            }
            await pastikanSqlite();
            if (isExcel) {
              let staged = { kind: 'UNKNOWN' };
              try {
                staged = await stageErpExcelImport({
                  buffer: docBuf,
                  filename,
                  role: userRole,
                  deps: { dbGetFn: _resolvedDbGet, ...importDeps },
                });
              } catch (stageErr) {
                if (stageErr.status === 409) {
                  await balasTelegram(chatId, `♻️ *Ditolak Idempotency Guard (SHA-256)*\n${stageErr.message}`, undefined, 'Markdown');
                  return res.status(409).json({ success: false, duplicateImport: true, code: stageErr.code, error: stageErr.message });
                }
                if (stageErr.status === 403) {
                  await balasTelegram(chatId, `⛔ *Akses Ditolak*\n${stageErr.message}`, undefined, 'Markdown');
                  return res.status(403).json({ success: false, error: stageErr.message });
                }
                throw stageErr;
              }
              if (staged.kind !== 'UNKNOWN') {
                const draf = layananHermes.buatDrafAksi(phone, 'draft_excel_impor_erp', { staged });
                lastBatchDraftByChat.set(String(chatId), draf.draftId);
                const markup = {
                  inline_keyboard: [
                    [
                      { text: 'KONFIRMASI IMPOR', callback_data: `CONFIRM:${draf.draftId}:${draf.kodeKonfirmasi}` },
                      { text: 'Batal', callback_data: `CANCEL:${draf.draftId}` },
                    ],
                  ],
                };
                await balasTelegram(chatId, staged.previewText, markup, 'Markdown');
                return res.json({
                  success: true,
                  data: {
                    documentParsed: true,
                    filename,
                    type: 'EXCEL_ERP',
                    kind: staged.kind,
                    fileHash: staged.fileHash,
                    summary: staged.summary,
                    excelImportDraft: draf,
                  },
                });
              }
            }
            const parsed = await parseMutasiBuffer({ buffer: docBuf, filename });
            if (parsed.length > 0) {
              const rekeningTujuan = /mandiri/i.test(`${filename} ${text}`)
                ? '1103 Mandiri'
                : (/bni/i.test(`${filename} ${text}`) ? '1104 BNI' : '1102 Bank BCA');
              const staged = parsed.map((row) => {
                const tebak = tebakKategoriOtomatis({
                  deskripsi: row.keterangan,
                  tipe: row.tipe,
                  dbAll: _resolvedDbAll,
                });
                return {
                  ...row,
                  rekening: rekeningTujuan,
                  kategori: tebak.kategori,
                  sumberKategori: tebak.sumber,
                };
              });
              const draf = layananHermes.buatDrafAksi(phone, 'draft_mutasi_batch', {
                filename,
                rekening: rekeningTujuan,
                items: staged,
              });
              lastBatchDraftByChat.set(String(chatId), draf.draftId);
              const markup = tombolKonfirmasiTelegram(draf.draftId, draf.kodeKonfirmasi);
              const previewText = formatPreviewBatch(`🏦 *PRATINJAU IMPOR MUTASI BANK (${rekeningTujuan})*`, staged, draf.draftId);
              await balasTelegram(chatId, previewText, markup, 'Markdown');
              return res.json({
                success: true,
                data: {
                  documentParsed: true,
                  filename,
                  type: isCsv ? 'CSV' : 'EXCEL',
                  mutasiDraft: draf,
                  rows: staged,
                },
              });
            }
          }

          await balasTelegram(
            chatId,
            `📊 *File ${isCsv ? 'CSV' : 'Excel'} Terdeteksi*: \`${filename}\` (${((doc.file_size || 0) / 1024).toFixed(1)} KB).\nData siap dianalisis atau diimpor ke sistem via Dashboard Admin.`,
          );
          return res.json({ success: true, data: { documentParsed: true, filename, type: isCsv ? 'CSV' : 'EXCEL' } });
        }
        if (/\.pdf$/i.test(filename)) {
          await balasTelegram(
            chatId,
            `📄 *Dokumen PDF Terdeteksi*: \`${filename}\` (${((doc.file_size || 0) / 1024).toFixed(1)} KB) berhasil diterima.`,
          );
          return res.json({ success: true, data: { documentParsed: true, filename, type: 'PDF' } });
        }
        await balasTelegram(chatId, `📎 *File Diterima*: \`${filename}\`.`);
        return res.json({ success: true, data: { documentParsed: true, filename } });
      }

      // --- MENU KHUSUS OWNER (ADMINISTRASI BOT & AUDIT LOG) ---
      if (userRole === 'owner') {
        // A. Cek Audit Log Riwayat Akses
        if (/^\/(audit|riwayat|log)\b/i.test(text) || /^(?:audit(?:\s+log|\s+akses)?|riwayat(?:\s+log|\s+akses)?|log(?:\s+akses)?)$/i.test(text.trim())) {
          const limit = 10;
          const logs = layananHermes.store.ambilAuditTerakhir ? layananHermes.store.ambilAuditTerakhir(limit) : [];
          if (!logs || logs.length === 0) {
            await balasTelegram(chatId, '📋 *Audit Log*: Belum ada riwayat aktivitas tercatat.');
            return res.json({ success: true, data: { audit: [] } });
          }
          const listText = logs.map((l) => {
            const dateStr = new Date(l.created_at).toLocaleString('id-ID', { timeZone: 'Asia/Jakarta' });
            const icon = l.status === 'ALLOWED' ? '✅' : '⛔';
            return `${icon} *${l.nama || l.chat_id}* (${l.role || '-'})\n  📅 ${dateStr}\n  Aksi: \`${l.action}\` | Detail: _${l.detail || '-'}_`;
          }).join('\n\n');

          await balasTelegram(chatId, `📋 *Audit Log Akses Bot (${logs.length} Terakhir):*\n\n${listText}`);
          return res.json({ success: true, data: { audit: logs } });
        }

        // B. Cek Daftar Staf Aktif
        if (/^\/?(staf|list_staf|daftar_staf)\b/i.test(text)) {
          const listStaf = Object.entries(currentStaffMap).map(([cid, data]) => {
            return `• *${data.nama || 'Staf'}* (${data.role})\n  Chat ID: \`${cid}\` | No: ${data.phone} | Status: ${data.aktif ? 'Aktif ✅' : 'Nonaktif ❌'}`;
          }).join('\n\n');
          await balasTelegram(chatId, `👥 *Daftar Staf Terdaftar IndoPack:*\n\n${listStaf}`);
          return res.json({ success: true, data: { staff: currentStaffMap } });
        }

        // C. Tambah Staf Baru Langsung dari Telegram: /tambah <chatId> <phone> <nama> <role>
        if (/^\/?tambah\s+/i.test(text) && !/^\/?tambah\s+kategori\b/i.test(text)) {
          const parts = text.replace(/^\/?tambah\s+/i, '').trim().split(/\s+/);
          const [newChatId, newPhone, newNama, newRole] = parts;
          if (!newChatId || !newPhone || !newNama || !newRole) {
            await balasTelegram(chatId, '⚠️ *Format Salah!*\nGunakan format: `/tambah [ChatID] [NoHP] [Nama] [Role]`\nContoh: `/tambah 987654321 08123456789 Budi gudang`');
            return res.json({ success: false, error: 'Format /tambah salah' });
          }
          currentStaffMap[newChatId] = {
            phone: newPhone.replace(/^0/, '62'),
            staffId: `STF-${newRole.toUpperCase()}-${Date.now().toString().slice(-4)}`,
            role: newRole.toLowerCase(),
            nama: newNama,
            aktif: true,
          };
          simpanPetaStafTelegram(currentStaffMap);
          await balasTelegram(chatId, `✅ *Staf Berhasil Ditambahkan!*\n• Nama: *${newNama}*\n• Role: \`${newRole}\`\n• Chat ID: \`${newChatId}\`\nStaf sekarang sudah bisa chat langsung ke @shcldbot.`);
          if (layananHermes?.store?.catatAudit) {
            layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'ADD_STAFF', detail: `${newNama} (${newRole})`, status: 'ALLOWED' });
          }
          return res.json({ success: true, data: { added: newChatId } });
        }

        // D. Hapus / Cabut Akses Staf: /hapus <chatId>
        if (/^\/?hapus\s+/i.test(text) && !/^\/?hapus\s+kategori\b/i.test(text)) {
          const targetId = text.replace(/^\/?hapus\s+/i, '').trim();
          if (!currentStaffMap[targetId]) {
            await balasTelegram(chatId, `⚠️ Chat ID \`${targetId}\` tidak ditemukan pada daftar staf.`);
            return res.json({ success: false, error: 'Staf tidak ditemukan' });
          }
          delete currentStaffMap[targetId];
          simpanPetaStafTelegram(currentStaffMap);
          await balasTelegram(chatId, `✅ *Akses Dicabut!*\nChat ID \`${targetId}\` telah dihapus. Pengguna tidak bisa lagi mengakses bot ini.`);
          if (layananHermes?.store?.catatAudit) {
            layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'REMOVE_STAFF', detail: targetId, status: 'ALLOWED' });
          }
          return res.json({ success: true, data: { removed: targetId } });
        }
      }

      // Helper tunggal Dashboard Eksekutif 360° (command & NLP v5)
      async function kirimDashboard360(targetChatId) {
        const dataDash = hitungDashboardSemua(layananHermes?.sumberData || {});
        const pesanDash = [
          '👑 *DASHBOARD EKSEKUTIF INDOPACK 360°*',
          `📅 Tanggal: ${dataDash.tanggal}`,
          '━━━━━━━━━━━━━━━━━━━━',
          '',
          '💰 *1. KEUANGAN & CASHFLOW*',
          `• Omzet Bulan Ini: *Rp ${dataDash.keuangan.omzetBulanIni.toLocaleString('id-ID')}* (${dataDash.keuangan.invoiceBulanIni} invoice)`,
          `• Omzet Hari Ini: *Rp ${dataDash.keuangan.omzetHariIni.toLocaleString('id-ID')}*`,
          `• Saldo Kas & Bank: *Rp ${dataDash.keuangan.saldoKasBank.toLocaleString('id-ID')}*`,
          `• Piutang Total: *Rp ${dataDash.keuangan.piutangTotal.toLocaleString('id-ID')}* (⚠️ Macet: *Rp ${dataDash.keuangan.piutangMacet.toLocaleString('id-ID')}*)`,
          `• Hutang Supplier: *Rp ${dataDash.keuangan.hutangTotal.toLocaleString('id-ID')}* (Jatuh Tempo: *Rp ${dataDash.keuangan.hutangJatuhTempo.toLocaleString('id-ID')}*)`,
          '',
          '📦 *2. GUDANG & INVENTORI*',
          `• Total SKU: *${dataDash.gudang.totalSku} produk*`,
          `• Nilai Aset Stok: *Rp ${dataDash.gudang.nilaiAsetStok.toLocaleString('id-ID')}*`,
          `• Status Stok: 🔴 *${dataDash.gudang.skuHabis} Habis* | 🟡 *${dataDash.gudang.skuTipis} Menipis*`,
          `• Perlu Restock Bulan Depan: *${dataDash.gudang.rekomendasiRestockCount} produk*`,
          '',
          '🚚 *3. LOGISTIK & PENGIRIMAN*',
          `• Siap Dikirim: *${dataDash.logistik.siapKirim} Surat Jalan*`,
          `• Dalam Perjalanan (Kurir): *${dataDash.logistik.dalamPerjalanan} paket*`,
          `• Terkirim Hari Ini: *${dataDash.logistik.terkirimHariIni} paket*`,
          '',
          '⏳ *4. PERSETUJUAN & OPERASIONAL*',
          `• Pesanan Menunggu ACC: *${dataDash.approval.pendingOrders} order*`,
          '',
          '━━━━━━━━━━━━━━━━━━━━',
          '💡 *Perintah Lanjutan:*',
          '• Ketik `analisa piutang` untuk detail aging & penunggak',
          '• Ketik `rekomendasi restock` untuk persiapan PO supplier',
          '• Ketik `tagih [Nama] [Hari]` untuk jadwalkan tagihan',
        ].join('\n');
        await balasTelegram(targetChatId, pesanDash, undefined, 'Markdown');
        return { tool: 'dashboard', ...dataDash };
      }

      // --- KONFIRMASI TEKS IMPOR EXCEL ERP (2-LANGKAH) ---
      if (/^(?:konfirmasi\s+impor|ya\s+impor|setuju\s+impor)$/i.test(text.trim())) {
        if (!['owner', 'admin'].includes(userRole)) {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nKonfirmasi impor Excel ERP hanya untuk Owner atau Admin.');
          return res.status(403).json({ success: false, error: 'Akses ditolak' });
        }
        await pastikanSqlite();
        const draftId = lastBatchDraftByChat.get(String(chatId));
        const draf = draftId && layananHermes.store.bacaDraft ? layananHermes.store.bacaDraft(draftId) : null;
        if (!draf || draf.jenis !== 'draft_excel_impor_erp') {
          await balasTelegram(chatId, '⚠️ Tidak ada pratinjau impor Excel yang sedang menunggu konfirmasi.');
          return res.status(404).json({ success: false, error: 'Draft impor Excel tidak ditemukan' });
        }
        const hasil = await layananHermes.konfirmasiDrafAksi(phone, {
          draftId: draf.draftId,
          kodeKonfirmasi: draf.kodeKonfirmasi,
          messageId: msg?.message_id ? `TG-TXT-${msg.message_id}` : undefined,
          deps: {
            dbAllFn: _resolvedDbAll,
            dbGetFn: _resolvedDbGet,
            dbUpsertFn: _resolvedDbUpsert,
            ...importDeps,
          },
        });
        lastBatchDraftByChat.delete(String(chatId));
        await balasTelegram(chatId, hasil.summaryText || `✅ *Impor Excel Berhasil!* (\`${draf.draftId}\`)`, undefined, 'Markdown');
        if (layananHermes?.store?.catatAudit) {
          layananHermes.store.catatAudit({
            chatId,
            phone,
            nama: namaStaf,
            role: userRole,
            action: 'COMMIT_EXCEL_ERP',
            detail: `${draf.payload?.staged?.kind || 'EXCEL'} (${draf.draftId})`,
            status: 'ALLOWED',
          });
        }
        return res.json({ success: true, data: hasil });
      }

      // --- DASHBOARD EKSEKUTIF 360° LENGKAP (SEMUA MODUL) ---
      if (/^\/?(dashboard|ringkasan\s*eksekutif|overview|kpi|bisnis)\b/i.test(text)) {
        if (userRole !== 'owner' && userRole !== 'finance') {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nDashboard eksekutif 360° hanya dapat diakses oleh Owner dan Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        const dashRes = await kirimDashboard360(chatId);
        return res.json({ success: true, data: dashRes });
      }

      // Helper tunggal kirim Diagram Neraca & Aset (anti duplikasi across command/NLP/AI)
      async function kirimDiagramNeraca(targetChatId) {
        const neracaData = hitungNeracaEkuitas(layananHermes?.sumberData || {});
        const photoUrl = buatUrlGrafikNeraca(neracaData);
        const caption = [
          '📊 *DIAGRAM & RINGKASAN NERACA KEUANGAN INDOPACK*',
          '━━━━━━━━━━━━━━━━━━━━',
          '',
          '💰 *INVOICE & PIUTANG*',
          `• Total Invoice Lunas: *Rp ${neracaData.invoices.lunasNominal.toLocaleString('id-ID')}* (${neracaData.invoices.lunasCount} inv)`,
          `• Piutang Belum Lunas: *Rp ${neracaData.invoices.totalPiutang.toLocaleString('id-ID')}* (${neracaData.invoices.belumLunasCount} inv)`,
          '',
          '📦 *NILAI ASET PERSEDIAAN STOK*',
          `• Nilai Stok Cup & Tutup: *Rp ${neracaData.stok.nilaiStokCup.toLocaleString('id-ID')}*`,
          `• Nilai Stok Kardus & Box: *Rp ${neracaData.stok.nilaiStokKardus.toLocaleString('id-ID')}*`,
          `• Nilai Bahan & Lainnya: *Rp ${neracaData.stok.nilaiStokLainnya.toLocaleString('id-ID')}*`,
          `• *Total Nilai Aset Stok:* Rp ${neracaData.stok.totalNilaiStok.toLocaleString('id-ID')} (${neracaData.stok.totalSku} SKU)`,
          '',
          '🏦 *KAS & KEWAJIBAN*',
          `• Saldo Kas & Rekening Bank: *Rp ${neracaData.kasBank.totalKasBank.toLocaleString('id-ID')}*`,
          `• Total Hutang Supplier: *Rp ${neracaData.hutang.totalHutang.toLocaleString('id-ID')}*`,
          '',
          '━━━━━━━━━━━━━━━━━━━━',
          `💎 *TOTAL ASET PERUSAHAAN:* *Rp ${neracaData.neraca.totalAset.toLocaleString('id-ID')}*`,
          `⚖️ *TOTAL EKUITAS BERSIH (NET WORTH):* *Rp ${neracaData.neraca.totalEkuitas.toLocaleString('id-ID')}*`,
          '━━━━━━━━━━━━━━━━━━━━',
          '💡 _Diagram visual di atas digenerate otomatis real-time._',
        ].join('\n');
        await kirimFotoTelegram(targetChatId, photoUrl, caption);
        return { tool: 'buat_grafik_diagram', photoUrl, neracaData, ...neracaData };
      }

      // --- FITUR GRAFIK & DIAGRAM NERACA VISUAL (GAMBAR FOTO DI TELEGRAM) ---
      if (/^\/?(grafik|diagram|visual|chart|neraca|ekuitas)\b/i.test(text)) {
        if (userRole !== 'owner' && userRole !== 'finance') {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nDiagram neraca & ekuitas hanya dapat diakses oleh Owner dan Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        const diag = await kirimDiagramNeraca(chatId);
        return res.json({ success: true, data: diag });
      }

      // --- FITUR ANALISIS PIUTANG DETAIL & AGING (FINANCE & OWNER) ---
      if (/analis[aa]\s*piutang|aging\s*piutang|overdue/i.test(text)) {
        if (userRole !== 'owner' && userRole !== 'finance') {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nMenu analisa piutang hanya untuk Finance dan Owner.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }

        const invoices = layananHermes?.sumberData?.invoices || [];
        const resAging = hitungAgingPiutang(invoices);

        const debtorList = resAging.topDebtors.length > 0
          ? resAging.topDebtors.map((d, idx) => `  ${idx + 1}. *${d.customer}*: Rp ${d.totalSisa.toLocaleString('id-ID')} _(Telat ${d.maxTelat} hr)_`).join('\n')
          : '  _Tidak ada piutang tertunggak._';

        const laporanAging = [
          '📊 *ANALISA AGING PIUTANG & OVERDUE*',
          `📅 Tanggal: ${resAging.tglAcuan}`,
          '--------------------------------',
          `💰 *Total Piutang Belum Lunas:* Rp ${resAging.totalPiutang.toLocaleString('id-ID')} (${resAging.jumlahBelumLunas} invoice)`,
          `🚨 *Total Piutang Macet (Overdue):* Rp ${resAging.totalMacet.toLocaleString('id-ID')} (${resAging.jumlahMacet} invoice)`,
          '',
          '📌 *Pengelompokan Umur Piutang:*',
          `• Lancar (< Jatuh Tempo): Rp ${resAging.aging.lancar.nominal.toLocaleString('id-ID')} (${resAging.aging.lancar.count} inv)`,
          `• Overdue 1–14 Hari: Rp ${resAging.aging.overdue1_14.nominal.toLocaleString('id-ID')} (${resAging.aging.overdue1_14.count} inv)`,
          `• Overdue 15–30 Hari: Rp ${resAging.aging.overdue15_30.nominal.toLocaleString('id-ID')} (${resAging.aging.overdue15_30.count} inv)`,
          `• Overdue > 30 Hari: Rp ${resAging.aging.overdue30Plus.nominal.toLocaleString('id-ID')} (${resAging.aging.overdue30Plus.count} inv)`,
          '',
          '🏆 *Top 5 Customer Piutang Terbesar:*',
          debtorList,
          '',
          '💡 *Tips Penjadwalan:*',
          'Ketik: `tagih [NoInvoice/Customer] [Hari/Tanggal]`',
          '_Contoh:_ `tagih Toko Berkah hari kamis`',
        ].join('\n');

        await balasTelegram(chatId, laporanAging, undefined, 'Markdown');
        return res.json({ success: true, data: resAging });
      }

      // --- FITUR PENJADWALAN TAGIHAN: tagih <query> <waktu> ---
      if (/^\/?(jadwalkan\s*tagih|tagih\s*nanti|tagih)\s+/i.test(text) && !/^\/?tagih\b$/i.test(text)) {
        if (userRole !== 'owner' && userRole !== 'finance') {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nPenjadwalan tagih hanya untuk Finance dan Owner.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }

        const sisaTeks = text.replace(/^\/?(jadwalkan\s*tagih|tagih\s*nanti|tagih)\s+/i, '').trim();
        // Pola: [target] [di hari X / hari X / tanggal X]
        const tglTarget = uraiTanggalAlami(sisaTeks);
        const invTarget = sisaTeks.replace(/(?:di\s*)?(?:hari\s*)?(?:senin|selasa|rabu|kamis|jumat|sabtu|minggu|besok|lusa|\d{1,2}\s*[a-z]+|\d{4}-\d{2}-\d{2}).*/i, '').trim();

        const invoices = layananHermes?.sumberData?.invoices || [];
        const invDitemukan = invoices.find((i) =>
          (i.nomorInvoice && i.nomorInvoice.toLowerCase().includes(invTarget.toLowerCase())) ||
          (i.customer && i.customer.toLowerCase().includes(invTarget.toLowerCase()))
        );

        const invoiceId = invDitemukan?.nomorInvoice || invDitemukan?.id || invTarget || 'INV-UMUM';
        const customerName = invDitemukan?.customer || invDitemukan?.namaCustomer || invTarget;
        const sisaNominal = Number(invDitemukan?.sisaPiutang || invDitemukan?.total || 0);

        if (layananHermes?.store?.simpanJadwalTagih) {
          layananHermes.store.simpanJadwalTagih({
            invoiceId,
            customer: customerName,
            phone: invDitemukan?.phone || '',
            nominal: sisaNominal,
            tanggalTagih: tglTarget,
            jam: '09:00',
            templateId: 'ingat_lunas',
            catatan: sisaTeks,
          });
        }

        const konfirmasi = [
          '✅ *Penagihan Berhasil Dijadwalkan!*',
          '',
          `• *Customer / Invoice:* ${customerName} (\`${invoiceId}\`)`,
          `• *Nominal:* Rp ${sisaNominal.toLocaleString('id-ID')}`,
          `• *Rencana Tagih:* 📅 *${tglTarget}* (Pukul 09:00 WIB)`,
          '',
          'Sistem akan mengirimkan pesan notifikasi draf WhatsApp kepada Anda saat tanggal penagihan tiba untuk disetujui.',
        ].join('\n');

        await balasTelegram(chatId, konfirmasi, undefined, 'Markdown');
        return res.json({ success: true, data: { scheduled: tglTarget, invoiceId } });
      }

      // --- FITUR LIHAT DAFTAR JADWAL TAGIH ---
      if (/^\/?(daftar\s*jadwal|jadwal\s*tagih|antrean\s*tagih)\b/i.test(text)) {
        const daftarJadwal = layananHermes?.store?.ambilSemuaJadwalTagih ? layananHermes.store.ambilSemuaJadwalTagih('MENUNGGU') : [];
        if (!daftarJadwal || daftarJadwal.length === 0) {
          await balasTelegram(chatId, '📅 *Jadwal Penagihan*: Belum ada jadwal penagihan tertunda.');
          return res.json({ success: true, data: { jadwal: [] } });
        }

        const barisJadwal = daftarJadwal.map((j) =>
          `• 📅 *${j.tanggal_tagih}* (${j.jam})\n  Customer: *${j.customer}* (\`${j.invoice_id}\`)\n  Nominal: Rp ${Number(j.nominal || 0).toLocaleString('id-ID')}`
        ).join('\n\n');

        await balasTelegram(chatId, `📅 *Daftar Jadwal Penagihan (${daftarJadwal.length} Antrean):*\n\n${barisJadwal}`);
        return res.json({ success: true, data: { jadwal: daftarJadwal } });
      }

      // --- FITUR REKOMENDASI RESTOCK PREDIKTIF UNTUK BULAN DEPAN ---
      if (/rekomendasi\s*restock|restock\s*bulan\s*depan|analis[aa]\s*stok/i.test(text)) {
        const products = layananHermes?.sumberData?.products || [];
        const orders = layananHermes?.sumberData?.approvedOrders || [];
        const pos = layananHermes?.sumberData?.purchaseOrders || [];

        const saranRestock = hitungRekomendasiRestock(products, orders, pos);

        if (!saranRestock || saranRestock.length === 0) {
          await balasTelegram(chatId, '📦 *Rekomendasi Restock*: Semua stok barang packaging saat ini dalam kondisi AMAN untuk operasional bulan depan.');
          return res.json({ success: true, data: { restock: [] } });
        }

        const barisRestock = saranRestock.slice(0, 10).map((r) => {
          const badge = r.urgensi === 'KRITIS' ? '🔴 *KRITIS*' : '🟡 *WASPADA*';
          return `${badge} *${r.nama}*\n  SKU: \`${r.sku}\` | Stok Sisa: *${r.tersedia}* (Min: ${r.minStok})\n  💡 *Saran PO Supplier:* Order *${r.saranPo.toLocaleString('id-ID')} pcs*`;
        }).join('\n\n');

        const pesanRestock = [
          '📦 *REKOMENDASI RESTOCK KARDUS & BAHAN (PERSIAPAN BULAN DEPAN)*',
          'Analisa otomatis berbasis kecepatan penjualan & sisa stok aman:',
          '--------------------------------',
          barisRestock,
          '',
          '💡 *Tindakan Cepat:*',
          'Buat PO ke supplier karton sheet sekarang agar tidak kehabisan stok saat orderan ramai.',
        ].join('\n');

        await balasTelegram(chatId, pesanRestock, undefined, 'Markdown');
        return res.json({ success: true, data: { restock: saranRestock } });
      }

      const nlp = detectIntent(text);

      // --- 4A. MENU BANTUAN & GREETING ALAMI ---
      if (nlp.intent === 'HELP_MENU' || nlp.intent === 'GREETING') {
        const pesanMenu = [
          '🤖 *Asisten AI IndoPack ERP*',
          '',
          `Halo *${namaStaf}* (Role: \`${userRole.toUpperCase()}\`)!`,
          'Anda bisa bicara *pakai bahasa sehari-hari* (bebas, tidak perlu hafal perintah kaku):',
          '',
          '📦 *Stok, PO & Produksi Sablon (MRP)*',
          '• _"Cek sisa cup 16oz oval di gudang dong"_',
          '• _"Prediksi kapan selesai cetak 12.000 cup 1 warna?"_',
          '• _"Cek umur screen kopi ruang rasa"_',
          '• _"Barang apa aja yang mau habis / perlu restock?"_',
          '',
          '🚚 *Pengiriman, Resi & Kargo*',
          '• _"Order 23482 udah sampai mana?"_',
          '• _"Hitung estimasi ongkir kargo 10 dus ke Palembang"_',
          '',
          '💳 *Invoice, Transfer & Pelunasan Otomatis*',
          '• *Kirim/forward foto bukti transfer* atau struk belanja langsung ke sini',
          '• _"Cari tagihan kopi ruang rasa"_ atau _"Invoice sisa 2,25jt"_',
          '• _"Kirim PDF invoice INV-2026-0089"_ / _"Kartu piutang Kopi ABC"_',
          '• _"Catat bensin 35rb bca"_ / _"Kasbon Budi 500rb"_',
        ];

        if (userRole === 'owner' || userRole === 'finance') {
          pesanMenu.push(
            '',
            '👑 *Keuangan, Audit & SAP/Odoo Controls (Owner/Finance)*',
            '• `dashboard` · `diagram neraca` · `analisa piutang` · `hutang`',
            '• _"Cocokkan PO dan faktur supplier"_ (SAP 3-Way Matching)',
            '• _"Cek limit kredit Kopi ABC"_ · _"Audit tutup buku bulan ini"_',
          );
        }

        if (userRole === 'owner') {
          pesanMenu.push(
            '',
            '🔐 *Administrasi Owner*',
            '• `/audit` · `/staf` · `/tambah [ChatID] [HP] [Nama] [Role]` · `/hapus [ChatID]`',
          );
        }

        await balasTelegram(chatId, pesanMenu.join('\n'), undefined, 'Markdown');
        return res.json({ success: true, data: { menu: true } });
      }

      // --- 4A2. MANAJEMEN KATEGORI KAS, UBAH BARIS MUTASI & INPUT STRUK MASSAL ---
      if (nlp.intent === 'KATEGORI_LIST') {
        await pastikanSqlite();
        const kat = daftarKategoriKas(_resolvedDbAll);
        const msgKat = [
          '🗂️ *Daftar Kategori Cashflow Aktif*',
          '',
          `🟢 *Pemasukan / Kredit (${kat.masuk.length}):*`,
          ...kat.masuk.map((k) => `• ${k}`),
          '',
          `🔴 *Pengeluaran / Debit (${kat.keluar.length}):*`,
          ...kat.keluar.map((k) => `• ${k}`),
          '',
          '_Ketik `tambah kategori keluar <nama>` atau `hapus kategori <nama>` untuk mengelola._',
        ].join('\n');
        await balasTelegram(chatId, msgKat, undefined, 'Markdown');
        return res.json({ success: true, data: { tool: 'kategori_list', categories: kat } });
      }

      if (nlp.intent === 'KATEGORI_ADD') {
        if (!['owner', 'admin', 'finance'].includes(userRole)) {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nPengelolaan kategori kas hanya untuk Owner/Admin/Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        await pastikanSqlite();
        const resAdd = tambahKategoriKas({
          tipe: nlp.tipe || 'KELUAR',
          nama: nlp.nama,
          dbAll: _resolvedDbAll,
          dbUpsert: _resolvedDbUpsert,
        });
        await balasTelegram(
          chatId,
          `✅ Kategori *${resAdd.added.nama}* (\`${resAdd.added.tipe}\`) ditambahkan dan langsung aktif di pilihan Cashflow.`,
          undefined,
          'Markdown',
        );
        return res.json({ success: true, data: { tool: 'kategori_add', ...resAdd } });
      }

      if (nlp.intent === 'KATEGORI_DELETE') {
        if (!['owner', 'admin', 'finance'].includes(userRole)) {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nPenghapusan kategori kas hanya untuk Owner/Admin/Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        await pastikanSqlite();
        const resDel = hapusKategoriKas({
          tipe: nlp.tipe || '',
          nama: nlp.nama,
          dbAll: _resolvedDbAll,
          dbUpsert: _resolvedDbUpsert,
        });
        await balasTelegram(
          chatId,
          `🗑️ Kategori *${resDel.removed.nama}* diarsipkan aman (transaksi lama tidak terpengaruh).`,
          undefined,
          'Markdown',
        );
        return res.json({ success: true, data: { tool: 'kategori_delete', ...resDel } });
      }

      if (nlp.intent === 'MUTASI_EDIT_BARIS') {
        const draftId = lastBatchDraftByChat.get(String(chatId));
        const draf = draftId ? layananHermes.store.bacaDraft(draftId) : null;
        if (!draf || (draf.jenis !== 'draft_mutasi_batch' && draf.jenis !== 'draft_struk_batch')) {
          await balasTelegram(chatId, '⚠️ Tidak ada pratinjau mutasi/batch struk yang menunggu konfirmasi.');
          return res.json({ success: false, error: 'Batch draft tidak ditemukan' });
        }
        const items = Array.isArray(draf.payload?.items) ? [...draf.payload.items] : [];
        const idx = Number(nlp.rowNumber || 0) - 1;
        if (idx < 0 || idx >= items.length) {
          await balasTelegram(chatId, `⚠️ Baris #${nlp.rowNumber} tidak valid (total ${items.length} baris).`);
          return res.json({ success: false, error: 'Indeks baris tidak valid' });
        }
        await pastikanSqlite();
        const target = items[idx];
        items[idx] = { ...target, kategori: nlp.kategori, sumberKategori: 'KOREKSI_MANUAL' };
        simpanAturanKategori({
          deskripsi: target.keterangan || '',
          kategori: nlp.kategori,
          tipe: target.tipe || 'KELUAR',
          dbAll: _resolvedDbAll,
          dbUpsert: _resolvedDbUpsert,
        });
        const updatedDraft = layananHermes.revisiDrafAksi(phone, {
          draftId,
          patchPayload: { items },
        });
        const markup = tombolKonfirmasiTelegram(updatedDraft.draftId, updatedDraft.kodeKonfirmasi);
        await balasTelegram(
          chatId,
          formatPreviewBatch(`✏️ *BARIS #${nlp.rowNumber} DIPERBARUI & ATURAN DIPELAJARI*`, items, updatedDraft.draftId),
          markup,
          'Markdown',
        );
        return res.json({ success: true, data: { tool: 'mutasi_edit_baris', draft: updatedDraft, rowIndex: idx, kategori: nlp.kategori } });
      }

      if (nlp.intent === 'BATCH_STRUK') {
        if (!['owner', 'admin', 'finance'].includes(userRole)) {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nInput struk massal hanya untuk Owner/Admin/Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        await pastikanSqlite();
        const rawItems = parseBatchStrukTeks(nlp.rawText || text);
        if (rawItems.length === 0) {
          await balasTelegram(chatId, '⚠️ Nominal pada daftar struk tidak terbaca. Contoh:\n`bensin 45rb bca`\n`lakban 60rb tunai`', undefined, 'Markdown');
          return res.json({ success: true, data: { tool: 'batch_struk', rows: [] } });
        }
        const staged = rawItems.map((row) => {
          const tebak = tebakKategoriOtomatis({
            deskripsi: row.keterangan,
            tipe: row.tipe,
            dbAll: _resolvedDbAll,
          });
          return { ...row, kategori: tebak.kategori, sumberKategori: tebak.sumber };
        });
        const draf = layananHermes.buatDrafAksi(phone, 'draft_struk_batch', {
          items: staged,
          rekening: staged[0]?.rekening || '1101 Kas Tunai',
        });
        lastBatchDraftByChat.set(String(chatId), draf.draftId);
        const markup = tombolKonfirmasiTelegram(draf.draftId, draf.kodeKonfirmasi);
        await balasTelegram(chatId, formatPreviewBatch('🧾 *PRATINJAU INPUT STRUK MASSAL*', staged, draf.draftId), markup, 'Markdown');
        return res.json({ success: true, data: { tool: 'batch_struk', draft: draf, rows: staged } });
      }

      // --- 4B. KASBON KARYAWAN (DIPULIHKAN — Owner & Admin only) ---
      if (nlp.intent === 'KASBON_CREATE') {
        if (!['owner', 'admin', 'finance'].includes(userRole)) {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nPencatatan kasbon hanya untuk Owner/Admin/Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        if (env.NODE_ENV === 'production') {
          const pesan = 'Catat kasbon melalui modul Gaji. Pencatatan lewat Telegram belum tersedia.';
          await balasTelegram(chatId, pesan);
          return res.status(409).json({ success: false, error: pesan });
        }
        const tglKasbon = new Date().toISOString().slice(0, 10);
        const kasbonId = `KSB-${Date.now()}`;
        await pastikanSqlite();
        try {
          if (_resolvedDbUpsert) {
            _resolvedDbUpsert('kasbon', kasbonId, {
              id: kasbonId,
              nama: nlp.nama,
              nominal: nlp.nominal,
              status: 'Belum Lunas',
              tanggal: tglKasbon,
              dicatatOleh: namaStaf,
              createdAt: new Date().toISOString(),
            });
          }
        } catch {}
        const pesanKasbon = [
          '💵 *KASBON KARYAWAN TERCATAT*',
          '━━━━━━━━━━━━━━━━━━━━',
          `👤 *Nama:* ${nlp.nama}`,
          `💰 *Nominal Kasbon:* *Rp ${Number(nlp.nominal).toLocaleString('id-ID')}*`,
          `📅 *Tanggal:* ${tglKasbon}`,
          `🆔 *ID Kasbon:* \`${kasbonId}\``,
          '📝 *Status:* Belum Lunas',
          '━━━━━━━━━━━━━━━━━━━━',
          '✅ Kasbon otomatis diperhitungkan saat rekap gaji/slip berikutnya.',
          `_Dicatat oleh: ${namaStaf}_`,
        ].join('\n');
        await balasTelegram(chatId, pesanKasbon, undefined, 'Markdown');
        if (layananHermes?.store?.catatAudit) {
          layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'KASBON_CATAT', detail: `${nlp.nama} Rp ${nlp.nominal}`, status: 'ALLOWED' });
        }
        return res.json({ success: true, data: { tool: 'kasbon_catat', kasbonId, nama: nlp.nama, nominal: nlp.nominal } });
      }

      if (nlp.intent === 'KASBON_LIST') {
        if (!['owner', 'admin', 'finance'].includes(userRole)) {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nData kasbon hanya untuk Owner/Admin/Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        await pastikanSqlite();
        let daftar = [];
        try {
          daftar = (_resolvedDbAll ? _resolvedDbAll('kasbon') : null) || [];
        } catch {}
        if (daftar.length === 0 && Array.isArray(layananHermes?.sumberData?.kasbon)) {
          daftar = layananHermes.sumberData.kasbon;
        }
        const aktif = daftar.filter((k) => String(k.status || '').toLowerCase() !== 'lunas');
        const msgList = aktif.length === 0
          ? '💵 *Daftar Kasbon*\n\nTidak ada kasbon karyawan yang belum lunas.'
          : `💵 *Kasbon Karyawan Aktif (${aktif.length}):*\n\n` +
            aktif.slice(0, 15).map((k) => `• *${k.nama}* — *Rp ${Number(k.nominal || 0).toLocaleString('id-ID')}* (${k.tanggal || '-'})`).join('\n');
        await balasTelegram(chatId, msgList, undefined, 'Markdown');
        return res.json({ success: true, data: { tool: 'kasbon_list', items: aktif } });
      }

      // --- 4C. SLIP GAJI KARYAWAN (DIPULIHKAN — Owner & Admin only) ---
      if (nlp.intent === 'GAJI_VIEW') {
        if (!['owner', 'admin', 'finance'].includes(userRole)) {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nData gaji & payroll hanya untuk Owner/Admin.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        await pastikanSqlite();
        let semuaGaji = [];
        try {
          semuaGaji = (_resolvedDbAll ? _resolvedDbAll('gaji') : null) || [];
        } catch {}
        if (semuaGaji.length === 0 && Array.isArray(layananHermes?.sumberData?.gaji)) {
          semuaGaji = layananHermes.sumberData.gaji;
        }
        const q = (nlp.queryNama || '').toLowerCase();
        const filtered = q ? semuaGaji.filter((g) => String(g.nama || '').toLowerCase().includes(q)) : semuaGaji;
        if (filtered.length === 0) {
          await balasTelegram(chatId, `💼 *Slip Gaji*\n\nBelum ada data slip gaji${q ? ` untuk "${nlp.queryNama}"` : ''} di database.`, undefined, 'Markdown');
          return res.json({ success: true, data: { tool: 'gaji_view', items: [] } });
        }
        const baris = filtered.slice(0, 10).map((g) =>
          `• *${g.nama}* (${g.jabatan || 'Staf'} · ${g.periode || '-'})\n  Gaji Bersih: *Rp ${Number(g.totalBersih || 0).toLocaleString('id-ID')}* | Status: \`${g.status || 'Belum Dibayar'}\``
        ).join('\n\n');
        await balasTelegram(chatId, `💼 *Rekap & Slip Gaji (${filtered.length}):*\n\n${baris}`, undefined, 'Markdown');
        return res.json({ success: true, data: { tool: 'gaji_view', items: filtered } });
      }

      // --- 4D. GENERATE PDF INVOICE / SURAT JALAN ASLI (PDFKIT) ---
      if (nlp.intent === 'BUAT_INVOICE_PDF') {
        const invoices = layananHermes?.sumberData?.invoices || [];
        const q = String(nlp.id || '').toLowerCase();
        const inv = q
          ? invoices.find((i) => `${i.nomorInvoice || ''} ${i.id || ''} ${i.customer || ''}`.toLowerCase().includes(q))
          : invoices[0];
        if (!inv) {
          await balasTelegram(chatId, `⚠️ Invoice/dokumen matching \`${nlp.id || '-'}\` tidak ditemukan di database ERP.`, undefined, 'Markdown');
          return res.json({ success: true, data: { tool: 'buat_dokumen_pdf', found: false } });
        }
        const pdfBuf = await buatPdfInvoiceBuffer({ invoice: inv });
        const safeNo = String(inv.nomorInvoice || inv.id || 'INV').replace(/[^A-Za-z0-9_-]/g, '-');
        const fname = `Invoice_${safeNo}.pdf`;
        await kirimDokumenTelegram(
          chatId,
          pdfBuf,
          fname,
          `📄 Invoice *${inv.nomorInvoice || inv.id}* — *${inv.customer || 'Customer'}*\nSisa Tagihan: Rp ${Number(inv.sisaTagihan ?? inv.total ?? 0).toLocaleString('id-ID')}`,
        );
        return res.json({ success: true, data: { tool: 'buat_dokumen_pdf', generated: true, filename: fname, bytes: pdfBuf.length, nomorInvoice: inv.nomorInvoice } });
      }

      // --- ROLE GUARD: PEMBATASAN AKSES PER ROLE ---
      if ((/piutang|hutang/i.test(text) || ['PIUTANG_LIST', 'PIUTANG_AGING', 'HUTANG_LIST', 'THREE_WAY_MATCH', 'PRE_CLOSE_AUDIT', 'CUSTOMER_STATEMENT', 'RFM_SEGMENTASI'].includes(nlp.intent)) && userRole !== 'owner' && userRole !== 'finance' && userRole !== 'admin') {
        await balasTelegram(chatId, '⛔ *Akses Ditolak*\nMenu keuangan hanya dapat diakses oleh Role Admin, Finance, dan Owner.');
        if (layananHermes?.store?.catatAudit) {
          layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'FINANCE_RESTRICTED', detail: text, status: 'DENIED' });
        }
        return res.json({ success: false, error: 'Akses ditolak' });
      }

      let toolResult = null;
      let aiExecutedReply = null;

      // Helper ringkasan ERP live untuk context LLM bebas (Zero Hallucination)
      function ringkasErpLive() {
        try {
          const d = hitungDashboardSemua(layananHermes?.sumberData || {});
          const topStok = (layananHermes?.sumberData?.products || [])
            .slice(0, 8)
            .map((p) => `${p.nama || p.sku}: ${Number(p.stokFisik || 0).toLocaleString('id-ID')} pcs (HPP Rp ${Number(p.hargaBeli || 0).toLocaleString('id-ID')})`);
          return {
            tanggal: d.tanggal,
            totalSku: d.gudang.totalSku,
            nilaiAsetStok: d.gudang.nilaiAsetStok,
            skuHabis: d.gudang.skuHabis,
            skuTipis: d.gudang.skuTipis,
            omzetBulanIni: d.keuangan.omzetBulanIni,
            piutangTotal: d.keuangan.piutangTotal,
            hutangTotal: d.keuangan.hutangTotal,
            sampelProduk: topStok,
          };
        } catch {
          return {};
        }
      }

      // Helper pembuat draft pengeluaran kas
      async function buatDraftPengeluaran({ nominal, kategori, rekening, catatan }) {
        const draf = layananHermes.buatDrafAksi(phone, 'draft_struk', {
          nominal: Number(nominal || 0),
          kategori: kategori || 'Operasional',
          rekening: rekening || '1101 Kas Tunai',
          catatan: catatan || text,
          tanggal: new Date().toISOString().slice(0, 10),
        });
        const markup = tombolKonfirmasiTelegram(draf.draftId, draf.kodeKonfirmasi);
        const konfirmText = [
          '📝 *KONFIRMASI PENGELUARAN KAS (APPROVAL GATE)*',
          '━━━━━━━━━━━━━━━━━━━━',
          `• *Nominal:* *Rp ${Number(nominal).toLocaleString('id-ID')}*`,
          `• *Kategori:* ${kategori || 'Operasional'}`,
          `• *Akun Kas:* ${rekening || '1101 Kas Tunai'}`,
          `• *Keterangan:* ${catatan || text}`,
          '━━━━━━━━━━━━━━━━━━━━',
          'Setujui penyimpanan transaksi ini ke buku kas ERP?',
        ].join('\n');
        await balasTelegram(chatId, konfirmText, markup, 'Markdown');
        return res.json({ success: true, data: { tool: 'catat_pengeluaran', draft: draf } });
      }

      // Helper pembuat draft penawaran / draft invoice dari chat alami
      async function buatDraftPenawaranResponse({ customer, produk, qty, hargaSatuan }) {
        if (!['owner', 'admin', 'finance'].includes(userRole)) {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nPembuatan draf penawaran/invoice hanya untuk Owner, Admin, atau Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        const nQty = Math.max(1, Number(qty || 0));
        const nHarga = Math.max(1, Number(hargaSatuan || 0));
        const subtotal = Math.round(nQty * nHarga);
        const dp50 = Math.round(subtotal * 0.5);
        const tglIni = new Date().toISOString().slice(0, 10);
        const tempoDate = new Date(Date.now() + 14 * 86400000).toISOString().slice(0, 10);
        const matchedProd = (layananHermes?.sumberData?.products || []).find((p) => {
          const hay = `${p.nama || ''} ${p.sku || ''}`.toLowerCase();
          return String(produk || '').toLowerCase().split(/\s+/).some((tok) => tok.length >= 2 && hay.includes(tok));
        });
        const estHppPcs = matchedProd && Number(matchedProd.hargaBeli || 0) > 0 ? Number(matchedProd.hargaBeli) + 60 : 0;
        const estMarginPct = estHppPcs > 0 ? Math.round(((nHarga - estHppPcs) / nHarga) * 1000) / 10 : null;

        const draf = layananHermes.buatDrafAksi(phone, 'draft_invoice', {
          customer,
          produk,
          qty: nQty,
          hargaSatuan: nHarga,
          subtotal,
          dp50,
          tanggal: tglIni,
          jatuhTempo: tempoDate,
          matchedSku: matchedProd?.sku || null,
        });
        const markup = tombolKonfirmasiTelegram(draf.draftId, draf.kodeKonfirmasi);
        const pesanDraft = [
          '🧾 *DRAF PENAWARAN / INVOICE (APPROVAL GATE)*',
          '━━━━━━━━━━━━━━━━━━━━',
          `• *Customer:* *${customer}*`,
          `• *Spesifikasi:* ${produk}`,
          `• *Qty:* ${nQty.toLocaleString('id-ID')} pcs @ *Rp ${nHarga.toLocaleString('id-ID')}*`,
          `• *Total Penawaran:* *Rp ${subtotal.toLocaleString('id-ID')}*`,
          `• *Termin DP 50%:* *Rp ${dp50.toLocaleString('id-ID')}* (Pelunasan: ${tempoDate})`,
          estMarginPct !== null
            ? `• *Estimasi HPP & Margin:* Rp ${estHppPcs.toLocaleString('id-ID')}/pcs (*${estMarginPct}%*)`
            : null,
          '━━━━━━━━━━━━━━━━━━━━',
          'Klik *Setujui & Jalankan* untuk menerbitkan PDF Penawaran resmi.',
        ]
          .filter(Boolean)
          .join('\n');
        await balasTelegram(chatId, pesanDraft, markup, 'Markdown');
        return res.json({ success: true, data: { tool: 'buat_draft_invoice', draft: draf, customer, produk, qty: nQty, hargaSatuan: nHarga, subtotal, dp50 } });
      }

      // --- 4E. EKSEKUSI CEPAT BERBASIS NLP INTENT v5 (<5ms) ---
      if (nlp.intent === 'DRAFT_PENAWARAN') {
        return await buatDraftPenawaranResponse({
          customer: nlp.customer,
          produk: nlp.produk,
          qty: nlp.qty,
          hargaSatuan: nlp.hargaSatuan,
        });
      } else if (nlp.intent === 'DASHBOARD_360') {
        if (userRole !== 'owner' && userRole !== 'finance') {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nDashboard eksekutif 360° hanya dapat diakses oleh Owner dan Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        const dashRes = await kirimDashboard360(chatId);
        return res.json({ success: true, data: dashRes });
      } else if (nlp.intent === 'GRAFIK_VISUAL') {
        if (userRole !== 'owner' && userRole !== 'finance') {
          await balasTelegram(chatId, '⛔ *Akses Ditolak*\nDiagram neraca & ekuitas hanya dapat diakses oleh Owner dan Finance.');
          return res.json({ success: false, error: 'Akses ditolak' });
        }
        const diag = await kirimDiagramNeraca(chatId);
        return res.json({ success: true, data: diag });
      } else if (nlp.intent === 'CATAT_PENGELUARAN') {
        return await buatDraftPengeluaran({
          nominal: nlp.nominal,
          kategori: nlp.kategori,
          rekening: nlp.rekening,
          catatan: nlp.catatan,
        });
      } else if (nlp.intent === 'PIUTANG_LIST' || nlp.intent === 'PIUTANG_AGING') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'piutang_jatuh_tempo', {});
      } else if (nlp.intent === 'HUTANG_LIST') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'hutang_jatuh_tempo', {});
      } else if (nlp.intent === 'PENGIRIMAN_LIST') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'daftar_dalam_perjalanan', {});
      } else if (nlp.intent === 'TRACKING_DETAIL') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'tracking_order', { query: nlp.query || text });
      } else if (nlp.intent === 'RINGKASAN_PAGI') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'ringkasan_pagi', {});
      } else if (nlp.intent === 'REPEAT_ORDER') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'repeat_order', { customer: nlp.customer || '' });
      } else if (nlp.intent === 'RESTOCK_CHECK') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'restock', {});
      } else if (nlp.intent === 'PO_LIST') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'po', {});
      } else if (nlp.intent === 'CARI_INVOICE') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'cari_invoice', {
          query: nlp.query,
          nominal: nlp.nominal,
          status: nlp.status,
        });
      } else if (nlp.intent === 'VERIFIKASI_TRANSFER') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'verifikasi_transfer_bank', {
          nominal: nlp.nominal,
          pengirim: nlp.pengirim,
          catatan: nlp.catatan,
        });
      } else if (nlp.intent === 'JADWAL_SABLON_MRP') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'jadwal_kapasitas_sablon', {
          qtyCup: nlp.qtyCup,
          warna: nlp.warna,
        });
      } else if (nlp.intent === 'KUBIKASI_KARGO') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'estimasi_kubikasi_kargo', {
          qtyDus: nlp.qtyDus,
          qtyPcs: nlp.qtyPcs,
          tujuan: nlp.tujuan,
        });
      } else if (nlp.intent === 'CEK_MARGIN_HPP') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'cek_margin_order', {
          hargaJualPerPcs: nlp.hargaJualPerPcs,
          jenisCup: nlp.jenisCup,
        });
      } else if (nlp.intent === 'THREE_WAY_MATCH') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'three_way_matching', { query: nlp.query });
      } else if (nlp.intent === 'CUSTOMER_STATEMENT') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'customer_statement', { customer: nlp.customer });
        if ((toolResult.rincian || []).length > 0) {
          const stmtPdf = await buatPdfStatementBuffer({ statement: toolResult });
          await kirimDokumenTelegram(
            chatId,
            stmtPdf,
            `Kartu_Piutang_${String(toolResult.customer).replace(/[^A-Za-z0-9_-]/g, '_')}.pdf`,
            `📄 Kartu Piutang (Statement of Account) — *${toolResult.customer}*`,
          );
        }
      } else if (nlp.intent === 'SCREEN_LIFE') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'cek_umur_screen', { query: nlp.query });
      } else if (nlp.intent === 'CREDIT_LIMIT_CHECK') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'cek_limit_kredit', { customer: nlp.customer });
      } else if (nlp.intent === 'PRE_CLOSE_AUDIT') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'audit_prapenutupan', {});
      } else if (nlp.intent === 'RFM_SEGMENTASI') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'analisis_rfm_customer', { filterSegmen: nlp.filterSegmen });
      } else if (nlp.intent === 'GENERATE_GAMBAR_PRODUK') {
        if (!clientAI?.generateGambarProduk) {
          const msgKey = '⚠️ Fitur generate gambar/mockup produk membutuhkan `GEMINI_API_KEY` (model `gemini-3.1-flash-image`) aktif di `.env` VPS.';
          await balasTelegram(chatId, msgKey, undefined, 'Markdown');
          return res.json({ success: true, data: { tool: 'generate_gambar_produk', generated: false, requiresAiKey: true } });
        }
        await kirimAksiChat(chatId, 'upload_photo');
        const imgRes = await clientAI.generateGambarProduk({ prompt: nlp.promptGambar || text });
        if (!imgRes?.imageBase64) {
          const msgFail = '⚠️ Gemini Image belum berhasil menghasilkan gambar untuk prompt tersebut. Coba perjelas detail ukuran cup/warna sablon dan ulangi.';
          await balasTelegram(chatId, msgFail);
          return res.json({ success: true, data: { tool: 'generate_gambar_produk', generated: false } });
        }
        const imgBuf = Buffer.from(imgRes.imageBase64, 'base64');
        const ext = String(imgRes.mimeType || '').includes('jpeg') ? 'jpg' : 'png';
        const fname = `Mockup_IndoPack_${Date.now()}.${ext}`;
        const cap = `🖼️ *Visual Produk PT IndoPack Lestari*\n_${(nlp.promptGambar || text).slice(0, 120)}_${imgRes.caption ? `\n\n${imgRes.caption.slice(0, 200)}` : ''}`;
        await kirimFotoBufferTelegram(chatId, imgBuf, fname, imgRes.mimeType || 'image/png', cap);
        return res.json({
          success: true,
          data: {
            tool: 'generate_gambar_produk',
            generated: true,
            filename: fname,
            mimeType: imgRes.mimeType || 'image/png',
            bytes: imgBuf.length,
          },
        });
      } else if (nlp.intent === 'STOK_SEARCH') {
        toolResult = layananHermes.jalankanToolBaca(phone, 'stok', { query: nlp.query });
      } else if (clientAI) {
        await kirimAksiChat(chatId, 'typing');
        const aiRoute = nlp.intent !== 'FREE_FORM_STRATEGY' && typeof clientAI === 'function'
          ? await clientAI({ text, role: userRole })
          : null;
        if (aiRoute?.tool) {
          if (aiRoute.tool === 'catat_pengeluaran') {
            const params = aiRoute.params || {};
            const nom = Number(params.nominal || 0);
            if (nom > 0) {
              return await buatDraftPengeluaran({
                nominal: nom,
                kategori: params.kategori || 'Operasional',
                rekening: params.rekening || '1101 Kas Tunai',
                catatan: params.catatan || text,
              });
            }
          } else if (aiRoute.tool === 'jadwalkan_tagih') {
            const params = aiRoute.params || {};
            const invTarget = params.customer || text;
            const tglTarget = uraiTanggalAlami(params.waktu || text);
            const invoices = layananHermes?.sumberData?.invoices || [];
            const invDitemukan = invoices.find(
              (i) =>
                (i.nomorInvoice && i.nomorInvoice.toLowerCase().includes(invTarget.toLowerCase())) ||
                (i.customer && i.customer.toLowerCase().includes(invTarget.toLowerCase())),
            );
            const invoiceId = invDitemukan?.nomorInvoice || invDitemukan?.id || invTarget;
            const customerName = invDitemukan?.customer || invDitemukan?.namaCustomer || invTarget;
            const sisaNominal = Number(invDitemukan?.sisaTagihan || invDitemukan?.sisaPiutang || invDitemukan?.total || 0);
            if (layananHermes?.store?.simpanJadwalTagih) {
              layananHermes.store.simpanJadwalTagih({
                invoiceId,
                customer: customerName,
                phone: invDitemukan?.telepon || invDitemukan?.phone || '',
                nominal: sisaNominal,
                tanggalTagih: tglTarget,
                jam: '09:00',
                templateId: 'ingat_lunas',
              });
            }
            const pesanJadwal = [
              '📅 *Jadwal Penagihan WA Tersimpan*',
              `• Invoice: *${invoiceId}*`,
              `• Customer: *${customerName}*`,
              `• Sisa Tagihan: *Rp ${sisaNominal.toLocaleString('id-ID')}*`,
              `• Tanggal Tagih: *${tglTarget}* (Pukul 09:00 WIB)`,
              '',
              'Sistem akan otomatis mengirimkan draf penagihan via WhatsApp pada jadwal tersebut.',
            ].join('\n');
            await balasTelegram(chatId, pesanJadwal, undefined, 'Markdown');
            return res.json({ success: true, data: { scheduled: tglTarget, invoiceId } });
          } else if (aiRoute.tool === 'buat_draft_invoice') {
            const p = aiRoute.params || {};
            if (Number(p.qty) > 0 && Number(p.hargaSatuan) > 0) {
              return await buatDraftPenawaranResponse({
                customer: p.customer || 'Customer Prospek',
                produk: p.produk || 'Cup Sablon Custom',
                qty: Number(p.qty),
                hargaSatuan: Number(p.hargaSatuan),
              });
            }
          } else if (aiRoute.tool === 'buat_grafik_diagram') {
            if (userRole !== 'owner' && userRole !== 'finance') {
              await balasTelegram(chatId, '⛔ *Akses Ditolak*\nDiagram neraca & ekuitas hanya dapat diakses oleh Owner dan Finance.');
              return res.json({ success: false, error: 'Akses ditolak' });
            }
            const diag = await kirimDiagramNeraca(chatId);
            return res.json({ success: true, data: diag });
          } else {
            try {
              toolResult = layananHermes.jalankanToolBaca(phone, aiRoute.tool, aiRoute.params || {});
            } catch {
              aiExecutedReply = `⚠️ Perintah \`${aiRoute.tool}\` tidak dapat dijalankan untuk peran Anda (${userRole}).`;
            }
          }
        } else if (aiRoute?.reply) {
          aiExecutedReply = aiRoute.reply;
        }
        if (!toolResult && !aiExecutedReply && clientAI?.tanyaAiBebas) {
          aiExecutedReply = await clientAI.tanyaAiBebas({
            text,
            role: userRole,
            namaStaf,
            ringkasanErp: ringkasErpLive(),
          });
        }
      }

      if (aiExecutedReply) {
        await balasTelegram(chatId, aiExecutedReply, undefined, 'Markdown');
        return res.json({ success: true, data: { reply: aiExecutedReply, freeForm: true } });
      }

      if (!toolResult) {
        if (isPertanyaanStrategiAtauKonten(text)) {
          const erp = ringkasErpLive();
          const jawabFallback = [
            `💡 *Analisa Data ERP IndoPack untuk ${namaStaf}:*`,
            `• SKU Terdaftar: *${erp.totalSku ?? 0} item* (Tipis: ${erp.skuTipis ?? 0}, Habis: ${erp.skuHabis ?? 0})`,
            `• Nilai Aset Stok: *Rp ${Number(erp.nilaiAsetStok || 0).toLocaleString('id-ID')}*`,
            `• Omzet Bulan Ini: *Rp ${Number(erp.omzetBulanIni || 0).toLocaleString('id-ID')}* · Piutang: *Rp ${Number(erp.piutangTotal || 0).toLocaleString('id-ID')}*`,
            '',
            'ℹ️ _Catatan: Mode diskusi bebas penuh (strategi marketing, data mining lanjutan, & ide copywriting IG/TikTok) membutuhkan `GEMINI_API_KEY` atau `NINE_ROUTER_API_KEY` diisi di `.env` VPS._',
          ].join('\n');
          await balasTelegram(chatId, jawabFallback, undefined, 'Markdown');
          return res.json({ success: true, data: { freeFormFallback: true, requiresAiKey: !clientAI, erp } });
        }
        const saran = [
          `🤖 Halo *${namaStaf}*, maaf saya belum yakin maksud pesan: _"${text.slice(0, 60)}"_.`,
          '',
          'Anda bisa coba kalimat seperti:',
          '• _"Cek stok cup 16oz oval"_',
          '• _"Buatin penawaran Kopi Ruang Rasa 10rb cup 16oz flat 2 warna @380"_',
          '• _"Cari invoice kopi ruang rasa"_ atau _"Invoice sisa 2,25jt"_',
          '• _"Estimasi ongkir 10 dus ke Palembang"_',
          '• _"Kapasitas sablon 12000 cup"_',
          '• _"Catat bensin 35rb bca"_ / _"Kasbon Budi 500rb"_',
          '• _"Cocokkan PO supplier"_ · _"Audit tutup buku"_ · _"Diagram neraca"_',
          '',
          'Ketik `/menu` untuk melihat panduan lengkap.',
        ].join('\n');
        await balasTelegram(chatId, saran, undefined, 'Markdown');
        return res.json({ success: true, data: { unknownIntent: true, nlp } });
      }

      // Catat ke Audit Log
      if (layananHermes?.store?.catatAudit) {
        layananHermes.store.catatAudit({
          chatId,
          phone,
          nama: namaStaf,
          role: userRole,
          action: toolResult.tool,
          detail: text,
          status: 'ALLOWED',
        });
      }

      let balasanFormat = null;
      if (clientAI?.sintesisJawabanInteraktif) {
        balasanFormat = await clientAI.sintesisJawabanInteraktif({
          userMessage: text,
          toolName: toolResult.tool,
          toolResult,
          role: userRole,
          namaStaf,
        });
      }
      if (!balasanFormat) {
        balasanFormat = formatToolResult(toolResult);
      }

      await balasTelegram(chatId, balasanFormat, undefined, 'Markdown');
      return res.json({ success: true, data: toolResult });
    } catch (err) {
      console.error('[Telegram Router Error]', err);
      return res.status(err.status || 500).json({ success: false, error: err.message });
    }
  });

  return router;
}

/// Helper Pengiriman Notifikasi Terjadwal & Real-Time COD
export async function kirimDigestPagi({ chatId, layananHermes, botToken, fetchImpl = fetch } = {}) {
  if (!botToken || !chatId) return { skipped: true };
  const dataDash = hitungDashboardSemua(layananHermes?.sumberData || {});
  const restock = hitungRekomendasiRestock(
    layananHermes?.sumberData?.products || [],
    layananHermes?.sumberData?.approvedOrders || [],
    layananHermes?.sumberData?.purchaseOrders || [],
  );
  const pesan = [
    '🌅 *DIGEST PAGI INDOPACK ERP (08:00 WIB)*',
    `📅 ${dataDash.tanggal}`,
    '━━━━━━━━━━━━━━━━━━━━',
    `• *Surat Jalan Siap Kirim:* ${dataDash.logistik.siapKirim} surat jalan`,
    `• *Pesanan Menunggu ACC:* ${dataDash.approval.pendingOrders} order`,
    `• *Hutang Supplier Jatuh Tempo:* Rp ${dataDash.keuangan.hutangJatuhTempo.toLocaleString('id-ID')}`,
    `• *Bahan Perlu Restock:* ${restock.length} SKU kritis`,
    '━━━━━━━━━━━━━━━━━━━━',
    'Semangat beraktivitas! Ketik `dashboard` atau `stok` untuk cek detail.',
  ].join('\n');

  const resp = await fetchImpl(`https://api.telegram.org/bot${botToken}/sendMessage`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ chat_id: chatId, text: sanitizeAgentPlainText(pesan) }),
  });
  return resp.json();
}

export async function kirimDigestSore({ chatId, layananHermes, botToken, fetchImpl = fetch } = {}) {
  if (!botToken || !chatId) return { skipped: true };
  const dataDash = hitungDashboardSemua(layananHermes?.sumberData || {});
  const pesan = [
    '🌆 *DIGEST SORE PENUTUPAN (17:30 WIB)*',
    `📅 ${dataDash.tanggal}`,
    '━━━━━━━━━━━━━━━━━━━━',
    `• *Omzet Hari Ini:* Rp ${dataDash.keuangan.omzetHariIni.toLocaleString('id-ID')}`,
    `• *Terkirim Hari Ini:* ${dataDash.logistik.terkirimHariIni} pesanan`,
    `• *Saldo Kas & Bank:* Rp ${dataDash.keuangan.saldoKasBank.toLocaleString('id-ID')}`,
    '━━━━━━━━━━━━━━━━━━━━',
    'Operasional harian selesai. Pastikan setoran kas kurir COD sudah masuk kasir.',
  ].join('\n');

  const resp = await fetchImpl(`https://api.telegram.org/bot${botToken}/sendMessage`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ chat_id: chatId, text: sanitizeAgentPlainText(pesan) }),
  });
  return resp.json();
}

export async function notifikasiRealtimeCod({ chatId, dataCod, botToken, fetchImpl = fetch } = {}) {
  if (!botToken || !chatId) return { skipped: true };
  const { invoiceId, customer, nominalCod, namaKurir, noSuratJalan } = dataCod || {};
  const pesan = [
    '📦 *NOTIFIKASI PENGIRIMAN & COD LUNAS*',
    '━━━━━━━━━━━━━━━━━━━━',
    `• *Customer:* *${customer || 'Customer'}*`,
    `• *Surat Jalan:* \`${noSuratJalan || '-'}\` (Inv: \`${invoiceId || '-'}\`)`,
    `• *Kurir:* ${namaKurir || 'Kurir Toko'}`,
    `• *Setoran Tunai COD:* *Rp ${Number(nominalCod || 0).toLocaleString('id-ID')}* (termasuk ongkir)`,
    '• *Status:* Diterima Pelanggan ✅',
    '━━━━━━━━━━━━━━━━━━━━',
    '💡 _Uang tunai wajib disetor ke kasir saat kurir tiba di gudang._',
  ].join('\n');

  const resp = await fetchImpl(`https://api.telegram.org/bot${botToken}/sendMessage`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ chat_id: chatId, text: sanitizeAgentPlainText(pesan) }),
  });
  return resp.json();
}
