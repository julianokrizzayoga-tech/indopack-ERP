import { createHash } from 'node:crypto';
import { KUNCI_PERIODE_AKUNTANSI, ringkasHistoriInvoice } from './pembayaranAtomik.js';

function gagal(status, message) {
  return Object.assign(new Error(message), { status });
}

function sen(n) {
  if (typeof n !== 'number' && (typeof n !== 'string' || !/^-?\d+(\.\d{1,2})?$/.test(n))) return null;
  const nilai = Number(n);
  const bulat = Math.round(nilai * 100);
  return Number.isSafeInteger(bulat) && Math.abs(nilai * 100 - bulat) < 0.001 ? bulat : null;
}

function tanggalValid(tanggal) {
  if (typeof tanggal !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(tanggal)) return false;
  const ms = Date.parse(tanggal);
  return Number.isFinite(ms) && new Date(ms).toISOString().slice(0, 10) === tanggal;
}

async function tulis(client, collection, data) {
  await client.query(
    `INSERT INTO erp_records (collection,id,data,updated_at)
     VALUES ($1,$2,$3::jsonb,NOW()) ON CONFLICT (collection,id)
     DO UPDATE SET data=excluded.data, updated_at=NOW()`,
    [collection, data.id, JSON.stringify(data)],
  );
}

/// Konfirmasi tanda terima surat jalan staging secara atomik (termasuk COD bila dipilih).
/// Satu dokumen memakai satu identitas tindakan (`SJ-TERIMA-<suratJalanId>`).
export async function konfirmasiTerimaSuratJalanAtomik(transaksi, input, mirror = async () => {}) {
  const {
    suratJalanId,
    namaPenerima,
    buktiFotoPath,
    isCodPaid = false,
    tanggal,
    oleh,
  } = input ?? {};

  const penerima = String(namaPenerima ?? '').trim();
  const bukti = String(buktiFotoPath ?? '').trim();
  if (typeof suratJalanId !== 'string' || !suratJalanId.trim() || suratJalanId.length > 160 ||
      !penerima || penerima.length > 160 ||
      !bukti || bukti.length > 400 ||
      typeof isCodPaid !== 'boolean' ||
      !tanggalValid(tanggal) || !oleh) {
    throw gagal(400, 'ID surat jalan, nama penerima, bukti foto, tanggal, atau status COD tidak valid.');
  }

  const actionId = `SJ-TERIMA-${suratJalanId}`;
  const codRequestId = `COD-${actionId}`;
  const nowMs = Date.now();

  return transaksi(async (client) => {
    if (isCodPaid) {
      await client.query('SELECT pg_advisory_xact_lock_shared($1::bigint)', [KUNCI_PERIODE_AKUNTANSI]);
    }

    const { rows: [sjRow] } = await client.query(
      "SELECT data FROM erp_records WHERE collection = 'suratJalan' AND id = $1 FOR UPDATE",
      [suratJalanId],
    );
    if (!sjRow) throw gagal(404, 'Surat jalan tidak ditemukan.');
    const sj = sjRow.data;
    const invoiceId = sj.invoiceId ? String(sj.invoiceId) : null;

    let invoice = null;
    if (invoiceId) {
      const { rows: [invRow] } = await client.query(
        "SELECT data FROM erp_records WHERE collection = 'invoices' AND id = $1 FOR UPDATE",
        [invoiceId],
      );
      if (invRow) invoice = invRow.data;
    }

    // Idempotensi berdasarkan satu identitas tindakan per dokumen surat jalan.
    if (sj.status === 'DITERIMA') {
      const samaPenerima = String(sj.namaPenerima ?? '').trim() === penerima;
      const samaCod = Boolean(sj.isCodPaid) === isCodPaid;
      if (sj.actionId === actionId && samaPenerima && samaCod) {
        return {
          actionId,
          suratJalan: sj,
          invoice,
          paymentId: sj.paymentId ?? null,
          idempotent: true,
        };
      }
      throw gagal(409, 'Surat jalan sudah dikonfirmasi dengan rincian penerima atau COD berbeda.');
    }

    const statusSj = String(sj.status ?? '').trim().toUpperCase();
    const statusBoleh = new Set(['TERKIRIM', 'DALAM_PENGIRIMAN', 'DIKIRIM', 'DALAM_PERJALANAN']);
    if (!statusBoleh.has(statusSj)) {
      throw gagal(409, `Surat jalan pada status "${sj.status ?? '-'}" tidak dapat dikonfirmasi diterima.`);
    }

    let paymentId = null;
    let invoiceBaru = invoice;

    if (isCodPaid) {
      if (!invoiceId || !invoice) {
        throw gagal(404, 'Konfirmasi COD wajib memiliki invoice sah yang ditemukan.');
      }
      const invStatus = String(invoice.statusPesanan ?? invoice.status ?? '').trim().toUpperCase();
      const invApproval = String(invoice.statusApproval ?? 'Disetujui').trim().toUpperCase();
      if (invStatus === 'DRAFT' || invStatus === 'BATAL' || invStatus === 'DIBATALKAN' ||
          invApproval === 'MENUNGGU PERSETUJUAN' || invApproval === 'DITOLAK') {
        throw gagal(409, 'Konfirmasi COD ditolak: invoice masih Draft, Batal, atau belum disetujui.');
      }
      const { rows: [periode] } = await client.query(
        `SELECT id FROM erp_records WHERE collection = 'kunciPeriode'
         AND (data->>'locked') IS DISTINCT FROM 'false' AND $1 BETWEEN data->>'dari' AND data->>'sampai' LIMIT 1`,
        [tanggal],
      );
      if (periode) throw gagal(409, 'Periode pembayaran sudah dikunci.');

      const { rows: payRows } = await client.query(
        "SELECT data FROM erp_records WHERE collection = 'payments' AND data->>'invoiceId' = $1",
        [invoiceId],
      );
      const { tersimpan, dibayar, slot, cocok } = ringkasHistoriInvoice(
        invoice,
        payRows.map(({ data }) => data),
      );
      if (!cocok) {
        throw gagal(409, 'Saldo atau riwayat pembayaran lama belum cocok. Rekonsiliasi invoice dulu.');
      }

      if (tersimpan > 0) {
        if (slot >= 3) {
          throw gagal(409, 'Pembayaran maksimal tiga kali sudah terpakai.');
        }
        const rekening = '1101 Kas Tunai';
        const hash = createHash('sha256')
          .update(JSON.stringify([invoiceId, codRequestId]))
          .digest('hex');
        paymentId = `PAY-VPS-${hash}`;
        const tanda = JSON.stringify([tersimpan, tanggal, rekening, 'COD']);

        const { rows: [lama] } = await client.query(
          "SELECT data FROM erp_records WHERE collection = 'payments' AND id = $1",
          [paymentId],
        );
        if (lama) {
          if (lama.data.tanda !== tanda) {
            throw gagal(409, 'ID tindakan COD sudah digunakan untuk rincian pembayaran berbeda.');
          }
        } else {
          const jumlah = tersimpan / 100;
          const hasil = { id: paymentId, invoiceId, sisa: 0, slot: slot + 1 };
          const keterangan = `Pembayaran invoice ${invoice.nomorInvoice ?? invoiceId}`;
          const kas = {
            id: `TRX-${paymentId}`,
            invoiceId,
            tanggal,
            date: tanggal,
            nominal: jumlah,
            amount: jumlah,
            type: 'in',
            tipe: 'MASUK',
            kategori: 'Pembayaran Invoice',
            rekening,
            sumberDana: rekening,
            keterangan,
            createdBy: oleh,
            statusApproval: 'Disetujui',
          };
          const jurnal = {
            id: `JRN-${paymentId}`,
            tanggal,
            nominal: jumlah,
            debitAkun: rekening,
            kreditAkun: '1200 Piutang Usaha',
            refId: kas.id,
            keterangan,
            user: oleh,
          };
          const paymentRec = {
            id: paymentId,
            invoiceId,
            tanggal,
            jumlah,
            metode: 'Cash on Delivery (COD)',
            catatan: `Pelunasan COD saat serah terima kepada ${penerima} (${sj.nomorSuratJalan ?? suratJalanId})`,
            buktiPath: bukti,
            oleh,
            tanda,
            hasil,
          };

          await tulis(client, 'payments', paymentRec);
          await mirror(client, 'payments', paymentRec.id, paymentRec);
          await tulis(client, 'transactions', kas);
          await mirror(client, 'transactions', kas.id, kas);
          await tulis(client, 'jurnal', jurnal);
          await mirror(client, 'jurnal', jurnal.id, jurnal);

          invoiceBaru = {
            ...invoice,
            id: invoiceId,
            sisaTagihan: 0,
            remainingAmount: 0,
            jumlahBayar: (dibayar + tersimpan) / 100,
            status: 'paid',
          };
        }
      }
    }

    if (invoiceBaru) {
      const sisaSekarang = sen(invoiceBaru.remainingAmount ?? invoiceBaru.sisaTagihan) ?? 0;
      const daysToAdd = invoiceBaru.paymentTerms === 'TEMPO_7'
        ? 7
        : invoiceBaru.paymentTerms === 'TEMPO_14'
          ? 14
          : invoiceBaru.paymentTerms === 'TEMPO_30'
            ? 30
            : 0;
      const dueMillis = daysToAdd > 0 ? nowMs + daysToAdd * 86400000 : nowMs;
      invoiceBaru = {
        ...invoiceBaru,
        id: invoiceId,
        deliveryReceivedDate: nowMs,
        dueDate: dueMillis,
        statusPesanan: (isCodPaid || sisaSekarang <= 0) ? 'Lunas' : (invoiceBaru.statusPesanan ?? 'Dikirim'),
      };
      await tulis(client, 'invoices', invoiceBaru);
      await mirror(client, 'invoices', invoiceBaru.id, invoiceBaru);
    }

    const sjBaru = {
      ...sj,
      id: suratJalanId,
      status: 'DITERIMA',
      catatan: 'DITERIMA',
      namaPenerima: penerima,
      buktiFotoPath: bukti,
      diterimaTanggal: nowMs,
      isCodPaid,
      actionId,
      ...(paymentId ? { paymentId } : {}),
      dikonfirmasiOleh: oleh,
      updatedAt: new Date(nowMs).toISOString(),
    };
    await tulis(client, 'suratJalan', sjBaru);
    await mirror(client, 'suratJalan', sjBaru.id, sjBaru);

    return {
      actionId,
      suratJalan: sjBaru,
      invoice: invoiceBaru,
      paymentId,
      idempotent: false,
    };
  });
}
