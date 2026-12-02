import { createHash } from 'node:crypto';

const rekeningKas = new Set(['1101 Kas Tunai', '1102 Bank BCA', '1103 Mandiri Saving', '1104 BNI GMEI']);
// Namespace advisory lock PostgreSQL untuk perubahan periode akuntansi.
export const KUNCI_PERIODE_AKUNTANSI = 24051926;

function gagal(status, message) {
  return Object.assign(new Error(message), { status });
}

export function sen(n) {
  if (typeof n !== 'number' && (typeof n !== 'string' || !/^-?\d+(\.\d{1,2})?$/.test(n))) return null;
  const nilai = Number(n);
  const bulat = Math.round(nilai * 100);
  return Number.isSafeInteger(bulat) && Math.abs(nilai * 100 - bulat) < 0.001 ? bulat : null;
}

export function ringkasHistoriInvoice(invoice, pembayaran = []) {
  const total = sen(invoice.totalAkhir ?? invoice.totalTagihan ?? invoice.totalAmount ?? invoice.total);
  const rawSisa = invoice.remainingAmount ?? invoice.sisaTagihan;
  const fallbackDp = sen(invoice.downPayment ?? invoice.dpAmount ?? invoice.jumlahBayar ?? 0) ?? 0;
  const tersimpan = rawSisa !== undefined && rawSisa !== null
    ? sen(rawSisa)
    : (total !== null ? Math.max(0, total - fallbackDp) : null);
  const histori = pembayaran.map(({ jumlah, metode }) => ({ jumlah: sen(jumlah), metode }));
  let dibayar = histori.reduce((sum, item) => sum + (item.jumlah ?? 0), 0);
  let slot = histori.filter((item) => item.jumlah > 0 && item.metode !== 'Kredit Retur').length;
  // Jika belum ada baris di collection payments namun invoice dibuat dgn DP awal, akui DP awal sbg slot 1.
  if (pembayaran.length === 0 && total !== null && tersimpan !== null && fallbackDp > 0 && tersimpan === total - fallbackDp) {
    dibayar = fallbackDp;
    slot = 1;
  }
  const cocok = total !== null && tersimpan !== null &&
    histori.every((item) => item.jumlah !== null) && tersimpan === total - dibayar;
  return { tersimpan, dibayar, slot, cocok };
}

function tanggalValid(tanggal) {
  if (typeof tanggal !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(tanggal)) return false;
  const ms = Date.parse(tanggal);
  return Number.isFinite(ms) && new Date(ms).toISOString().slice(0, 10) === tanggal;
}

function rekeningValid(rekening, cod, mutasiBankId) {
  if (typeof rekening !== 'string') return false;
  const trimmed = rekening.trim();
  if (cod) return trimmed === '1101 Kas Tunai';
  if (rekeningKas.has(trimmed)) return true;
  if (typeof mutasiBankId === 'string' && /^BM-REK-[A-Za-z0-9_-]{43}$/.test(mutasiBankId)) {
    return /^Bank: [^\p{Cc}]{1,100}$/u.test(trimmed);
  }
  return /^[^\p{Cc}]{2,100}$/u.test(trimmed);
}

async function tulis(client, collection, data) {
  await client.query(`INSERT INTO erp_records (collection,id,data,updated_at)
    VALUES ($1,$2,$3::jsonb,NOW()) ON CONFLICT (collection,id)
    DO UPDATE SET data=excluded.data, updated_at=NOW()`, [collection, data.id, JSON.stringify(data)]);
}

/// Penyimpanan pembayaran baru. Semua operasi persisten memakai client transaksi yang sama.
export async function catatPembayaranAtomik(transaksi, input, mirror = async () => {}) {
  const {
    invoiceId, requestId, nominal, tanggal, rekening, oleh,
    cod = false, refund = false, mutasiBankId,
    otorisasiOwner = false, alasanOtorisasi, peran,
    buktiTransferUrl = '', buktiTransferName = '',
  } = input;
  const bayar = sen(nominal);
  const alasanBersih = typeof alasanOtorisasi === 'string' ? alasanOtorisasi.trim() : '';
  const buktiUrlBersih = typeof buktiTransferUrl === 'string' && buktiTransferUrl.length <= 2500000 ? buktiTransferUrl.trim() : '';
  const buktiNameBersih = typeof buktiTransferName === 'string' ? buktiTransferName.trim().slice(0, 200) : '';
  if (typeof otorisasiOwner !== 'boolean') {
    throw gagal(400, 'Flag otorisasi Owner tidak valid.');
  }
  if (otorisasiOwner) {
    if (String(peran || '').toLowerCase() !== 'owner') {
      throw gagal(403, 'Otorisasi pelunasan sisa pasca-3-slot hanya boleh dilakukan oleh Owner.');
    }
    if (refund || alasanBersih.length < 5 || alasanBersih.length > 200) {
      throw gagal(400, 'Otorisasi Owner wajib menyertakan alasan (5-200 karakter) dan bukan refund.');
    }
  }
  const reqId = typeof requestId === 'string' && /^[A-Za-z0-9_.:-]{1,120}$/.test(requestId)
    ? requestId
    : '';
  const rekTrim = typeof rekening === 'string' ? rekening.trim() : '';
  if (typeof invoiceId !== 'string' || !invoiceId.trim() || invoiceId.length > 160 ||
      !reqId || bayar === null || bayar <= 0 || !tanggalValid(tanggal) ||
      !rekeningValid(rekTrim, cod, mutasiBankId) || !oleh ||
      typeof cod !== 'boolean' || typeof refund !== 'boolean' ||
      (cod && (refund || rekTrim !== '1101 Kas Tunai')) ||
      (mutasiBankId !== undefined && (cod || refund || rekTrim === '1101 Kas Tunai' ||
        typeof mutasiBankId !== 'string' || !/^[A-Za-z0-9_-]{1,160}$/.test(mutasiBankId)))) {
    throw gagal(400, 'Invoice, ID permintaan, tanggal, nominal atau rekening tidak valid.');
  }
  const rekeningImpor = typeof mutasiBankId === 'string' && /^BM-REK-[A-Za-z0-9_-]{43}$/.test(mutasiBankId);
  let identitas = [invoiceId, reqId];
  if (mutasiBankId) {
    if (mutasiBankId.startsWith('BM-REK-')) identitas = ['mutasi-rekening', mutasiBankId];
    else if (rekTrim === '1102 Bank BCA') identitas = ['mutasi-bca', mutasiBankId];
    else identitas = ['mutasi-bank', rekTrim, mutasiBankId];
  }
  const hash = createHash('sha256').update(JSON.stringify(identitas)).digest('hex');
  const id = `PAY-VPS-${hash}`;
  const tanda = JSON.stringify([
    bayar, tanggal, rekTrim,
    ...(cod ? ['COD'] : refund ? ['REFUND'] : mutasiBankId ? ['MUTASI', invoiceId] : []),
    ...(otorisasiOwner ? ['OWNER_OVERRIDE', alasanBersih] : []),
  ]);

  return transaksi(async (client) => {
    await client.query('SELECT pg_advisory_xact_lock_shared($1::bigint)', [KUNCI_PERIODE_AKUNTANSI]);
    const { rows: [row] } = await client.query(`SELECT data FROM erp_records
      WHERE collection = 'invoices' AND id = $1 FOR UPDATE`, [invoiceId]);
    if (!row) throw gagal(404, 'Invoice tidak ditemukan.');

    const { rows: [lama] } = await client.query("SELECT data FROM erp_records WHERE collection = 'payments' AND id = $1", [id]);
    if (lama) {
      if (lama.data.tanda !== tanda) throw gagal(409, 'ID permintaan sudah digunakan untuk rincian pembayaran berbeda.');
      return Object.defineProperty({ ...lama.data.hasil }, 'deduplicated', { value: true, enumerable: false });
    }

    const invoice = row.data;
    const tahap = String(invoice.statusPesanan ?? invoice.status ?? '').trim().toLowerCase();
    const acc = String(invoice.statusApproval ?? invoice.status ?? '').trim().toLowerCase();
    if (['batal', 'cancelled', 'canceled', 'draft'].includes(tahap) ||
        ['batal', 'cancelled', 'canceled', 'draft', 'menunggu owner', 'menunggu persetujuan', 'ditolak', 'rejected'].includes(acc)) {
      throw gagal(409, 'Invoice belum disetujui atau sudah batal.');
    }
    const { rows: [periode] } = await client.query(`SELECT id FROM erp_records WHERE collection = 'kunciPeriode'
      AND (data->>'locked') IS DISTINCT FROM 'false' AND $1 BETWEEN data->>'dari' AND data->>'sampai' LIMIT 1`, [tanggal]);
    if (periode) throw gagal(409, 'Periode pembayaran sudah dikunci.');

    const { rows } = await client.query(`SELECT data FROM erp_records
      WHERE collection = 'payments' AND data->>'invoiceId' = $1`, [invoiceId]);
    const { tersimpan, dibayar, slot, cocok } = ringkasHistoriInvoice(invoice, rows.map(({ data }) => data));
    if (!cocok) {
      throw gagal(409, 'Saldo atau riwayat pembayaran lama belum cocok. Rekonsiliasi invoice dulu.');
    }
    if (cod && bayar !== tersimpan) throw gagal(409, 'Nominal COD harus melunasi sisa tagihan.');
    const dibayarTunai = rows.reduce((jumlah, { data }) =>
      jumlah + (data.metode === 'Kredit Retur' ? 0 : sen(data.jumlah)), 0);
    if (refund && bayar > dibayarTunai) {
      throw gagal(409, 'Refund melebihi pembayaran tunai atau transfer yang masih tercatat.');
    }
    const adaRefundSebelumnya = rows.some(({ data }) => data.metode === 'Refund' || (sen(data.jumlah) ?? 0) < 0);
    if (!refund) {
      if (otorisasiOwner) {
        if (slot < 3 && !adaRefundSebelumnya) {
          throw gagal(409, 'Otorisasi Owner hanya berlaku untuk pelunasan sisa setelah 3 slot pembayaran terpakai.');
        }
        if (bayar !== tersimpan) {
          throw gagal(409, 'Pelunasan dengan otorisasi Owner pasca-3-slot wajib melunasi seluruh sisa tagihan.');
        }
      } else if (slot >= 3 || bayar > tersimpan || (slot === 2 && bayar !== tersimpan)) {
        throw gagal(409, 'Pembayaran maksimal tiga kali, pembayaran ketiga wajib melunasi, dan nominal tidak boleh melebihi sisa.');
      }
    }

    if (mutasiBankId) {
      const klaim = await client.query(`INSERT INTO erp_records (collection,id,data)
        VALUES ('mutasiPembayaran', $1, $2::jsonb) ON CONFLICT DO NOTHING RETURNING id`,
      [id, JSON.stringify({ id, mutasiBankId, rekening: rekTrim, invoiceId, paymentId: id })]);
      if (!klaim.rowCount) throw gagal(409, 'Mutasi bank sudah dicatat pada invoice lain.');
    }
    const perubahan = refund ? -bayar : bayar;
    const sisa = Math.max(0, (tersimpan - perubahan) / 100);
    const jumlah = bayar / 100;
    const totalTerbayar = Math.max(0, (dibayar + perubahan) / 100);
    const statusBaru = sisa === 0 ? 'paid' : totalTerbayar > 0 ? 'partial' : 'unpaid';
    const hasil = {
      id, invoiceId, sisa, sisaTagihan: sisa, jumlahBayar: totalTerbayar, status: statusBaru,
      slot: slot + (refund ? 0 : 1),
      ...(buktiUrlBersih ? { buktiTransferUrl: buktiUrlBersih, buktiTransferName: buktiNameBersih } : {}),
    };
    const aksi = refund ? 'Refund' : 'Pembayaran';
    const keterangan = `${aksi} invoice ${invoice.nomorInvoice ?? invoiceId}`;
    const kas = { id: `TRX-${id}`, invoiceId, tanggal, date: tanggal, nominal: jumlah, amount: jumlah,
      type: refund ? 'out' : 'in', tipe: refund ? 'KELUAR' : 'MASUK',
      kategori: refund ? 'Refund Penjualan' : otorisasiOwner ? 'Pelunasan Otorisasi Owner' : 'Pembayaran Invoice',
      category: refund ? 'Refund Penjualan' : otorisasiOwner ? 'Pelunasan Otorisasi Owner' : 'Pembayaran Invoice',
      rekening: rekTrim,
      sumberDana: rekeningImpor ? rekTrim.slice('Bank: '.length) : rekTrim,
      keterangan, description: keterangan, createdBy: oleh, statusApproval: 'Disetujui',
      ...(buktiUrlBersih ? { buktiTransferUrl: buktiUrlBersih, buktiTransferName: buktiNameBersih } : {}),
      ...(mutasiBankId ? { referensiTransaksi: `MUTASI-${mutasiBankId}` } : {}) };
    const piutang = '1200 Piutang Usaha';
    const jurnal = { id: `JRN-${id}`, tanggal, nominal: jumlah,
      debitAkun: refund ? piutang : rekTrim, kreditAkun: refund ? rekTrim : piutang,
      refId: kas.id, keterangan, user: oleh };
    const invoiceBaru = {
      ...invoice,
      id: invoiceId,
      sisaTagihan: sisa,
      remainingAmount: sisa,
      jumlahBayar: totalTerbayar,
      dpAmount: totalTerbayar,
      downPayment: totalTerbayar,
      status: statusBaru,
      updatedAt: new Date().toISOString(),
    };

    const entriTulis = [
      ['payments', { id, invoiceId, tanggal, jumlah: perubahan / 100,
        metode: refund ? 'Refund' : cod ? 'Cash on Delivery (COD)' : rekTrim,
        ...(buktiUrlBersih ? { buktiTransferUrl: buktiUrlBersih, buktiTransferName: buktiNameBersih } : {}),
        ...(mutasiBankId ? { mutasiBankId } : {}),
        ...(otorisasiOwner ? { otorisasiOwner: true, alasanOtorisasi: alasanBersih } : {}),
        oleh, tanda, hasil }],
      ['transactions', kas], ['invoices', invoiceBaru], ['jurnal', jurnal],
      ...(otorisasiOwner
        ? [['logs', {
            id: `LOG-${id}`,
            action: 'OTORISASI_PELUNASAN_PASCA_3_SLOT',
            user: oleh,
            invoiceId,
            nominal: jumlah,
            alasan: alasanBersih,
            details: `Owner mengotorisasi pelunasan sisa pasca-3-slot untuk ${invoice.nomorInvoice ?? invoiceId}: ${alasanBersih}`,
            timestamp: new Date().toISOString(),
          }]]
        : []),
    ];
    for (const [collection, data] of entriTulis) {
      await tulis(client, collection, data);
      await mirror(client, collection, data.id, data);
    }
    return hasil;
  });
}
