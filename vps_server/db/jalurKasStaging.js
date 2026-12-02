import { createHash } from 'node:crypto';
import { access } from 'node:fs/promises';
import path from 'node:path';
import { KUNCI_PERIODE_AKUNTANSI } from './pembayaranAtomik.js';

const rekeningKas = new Set([
  '1101 Kas Tunai',
  '1102 Bank BCA',
  '1103 Mandiri Saving',
  '1104 BNI GMEI',
]);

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

function rekeningValid(rekening) {
  return rekeningKas.has(rekening) || (typeof rekening === 'string' && /^Bank: [^\p{Cc}]{1,100}$/u.test(rekening));
}

async function tulis(client, collection, data) {
  await client.query(
    `INSERT INTO erp_records (collection,id,data,updated_at)
     VALUES ($1,$2,$3::jsonb,NOW()) ON CONFLICT (collection,id)
     DO UPDATE SET data=excluded.data, updated_at=NOW()`,
    [collection, data.id, JSON.stringify(data)],
  );
}

/// Pembayaran hutang supplier / mutasi keluar secara atomik (Debit 2100 Hutang Usaha, Kredit Rekening Kas/Bank).
/// Menolak referensi mutasi kosong/ambigu (tanpa pencocokan berdasar tebakan) dan menolak lebih bayar hutang.
export async function catatPengeluaranSupplierAtomik(transaksi, input, mirror = async () => {}) {
  const { hutangId, requestId, nominal, tanggal, rekening, oleh, mutasiBankId, keterangan } = input ?? {};
  const bayar = sen(nominal);
  if (mutasiBankId !== undefined) {
    if (typeof mutasiBankId !== 'string' || !mutasiBankId.trim() || mutasiBankId.trim() === '-' ||
        !/^[A-Za-z0-9_-]{3,160}$/.test(mutasiBankId.trim())) {
      throw gagal(400, 'Referensi mutasi keluar wajib unik dan valid; pencocokan tanpa referensi ditolak.');
    }
  }
  if (typeof hutangId !== 'string' || !hutangId.trim() || hutangId.length > 160 ||
      typeof requestId !== 'string' || !/^[A-Za-z0-9_-]{1,100}$/.test(requestId) ||
      bayar === null || bayar <= 0 || !tanggalValid(tanggal) || !rekeningValid(rekening) || !oleh) {
    throw gagal(400, 'Hutang supplier, ID permintaan, tanggal, nominal, atau rekening tidak valid.');
  }

  const refBersih = mutasiBankId?.trim();
  const identitas = refBersih ? ['hutang-mutasi', rekening, refBersih] : ['hutang-supplier', hutangId, requestId];
  const hash = createHash('sha256').update(JSON.stringify(identitas)).digest('hex');
  const id = `PAY-SUP-${hash}`;
  const tanda = JSON.stringify([bayar, tanggal, rekening, hutangId, refBersih ?? null]);

  return transaksi(async (client) => {
    await client.query('SELECT pg_advisory_xact_lock_shared($1::bigint)', [KUNCI_PERIODE_AKUNTANSI]);
    const { rows: [row] } = await client.query(
      "SELECT data FROM erp_records WHERE collection = 'hutangPiutang' AND id = $1 FOR UPDATE",
      [hutangId],
    );
    if (!row) throw gagal(404, 'Data hutang supplier tidak ditemukan.');
    const hp = row.data;
    if (String(hp.tipe ?? '').toUpperCase() !== 'HUTANG') {
      throw gagal(409, 'Dokumen bukan hutang supplier.');
    }

    const { rows: [lama] } = await client.query(
      "SELECT data FROM erp_records WHERE collection = 'transactions' AND id = $1",
      [`TRX-${id}`],
    );
    if (lama) {
      if (lama.data.tanda !== tanda) {
        throw gagal(409, 'ID permintaan atau referensi mutasi sudah dipakai untuk rincian pengeluaran berbeda.');
      }
      return lama.data.hasil;
    }

    const { rows: [periode] } = await client.query(
      `SELECT id FROM erp_records WHERE collection = 'kunciPeriode'
       AND (data->>'locked') IS DISTINCT FROM 'false' AND $1 BETWEEN data->>'dari' AND data->>'sampai' LIMIT 1`,
      [tanggal],
    );
    if (periode) throw gagal(409, 'Periode pembayaran sudah dikunci.');

    const totalHutang = sen(hp.nominal ?? hp.total ?? 0);
    const sisaLama = sen(hp.sisa ?? hp.remainingAmount ?? hp.nominal ?? 0);
    if (totalHutang === null || sisaLama === null || bayar > sisaLama) {
      throw gagal(409, 'Nominal pembayaran melebihi sisa hutang supplier.');
    }

    if (refBersih) {
      const klaim = await client.query(
        `INSERT INTO erp_records (collection,id,data)
         VALUES ('mutasiPembayaran', $1, $2::jsonb) ON CONFLICT DO NOTHING RETURNING id`,
        [id, JSON.stringify({ id, mutasiBankId: refBersih, rekening, hutangId, jenis: 'PENGELUARAN_SUPPLIER' })],
      );
      if (!klaim.rowCount) throw gagal(409, 'Mutasi keluar sudah diklaim untuk pembayaran lain.');
    }

    const sisa = (sisaLama - bayar) / 100;
    const jumlah = bayar / 100;
    const hasil = { id, hutangId, sisa, status: sisa === 0 ? 'Lunas' : 'Sebagian' };
    const ket = String(keterangan || `Pembayaran hutang supplier ${hp.pihak ?? hutangId}`).trim();
    const kas = {
      id: `TRX-${id}`,
      hutangId,
      tanggal,
      date: tanggal,
      nominal: jumlah,
      amount: jumlah,
      type: 'out',
      tipe: 'KELUAR',
      jenisTransaksi: 'PENGELUARAN_SUPPLIER',
      kategori: 'Pembayaran Hutang Supplier',
      rekening,
      sumberDana: rekening.startsWith('Bank: ') ? rekening.slice('Bank: '.length) : rekening,
      keterangan: ket,
      createdBy: oleh,
      statusApproval: 'Disetujui',
      ...(refBersih ? { referensiTransaksi: `MUTASI-${refBersih}` } : {}),
      tanda,
      hasil,
    };
    const jurnal = {
      id: `JRN-${id}`,
      tanggal,
      nominal: jumlah,
      debitAkun: '2100 Hutang Usaha',
      kreditAkun: rekening,
      refId: kas.id,
      keterangan: ket,
      user: oleh,
    };
    const hpBaru = {
      ...hp,
      id: hutangId,
      sisa,
      remainingAmount: sisa,
      status: sisa === 0 ? 'Lunas' : 'Sebagian',
    };

    for (const [collection, data] of [
      ['transactions', kas],
      ['hutangPiutang', hpBaru],
      ['jurnal', jurnal],
    ]) {
      await tulis(client, collection, data);
      await mirror(client, collection, data.id, data);
    }
    return hasil;
  });
}

/// Perpindahan saldo antarrekening secara atomik (Debit Rekening Tujuan, Kredit Rekening Asal).
/// Tidak dicatat sebagai pendapatan penjualan ataupun biaya operasional.
export async function catatTransferAntarRekeningAtomik(transaksi, input, mirror = async () => {}) {
  const { requestId, nominal, tanggal, rekeningAsal, rekeningTujuan, oleh, keterangan } = input ?? {};
  const nilai = sen(nominal);
  if (typeof requestId !== 'string' || !/^[A-Za-z0-9_-]{1,100}$/.test(requestId) ||
      nilai === null || nilai <= 0 || !tanggalValid(tanggal) ||
      !rekeningValid(rekeningAsal) || !rekeningValid(rekeningTujuan) ||
      rekeningAsal === rekeningTujuan || !oleh) {
    throw gagal(400, 'Rekening asal, rekening tujuan (harus berbeda), tanggal, nominal, atau ID permintaan tidak valid.');
  }

  const hash = createHash('sha256')
    .update(JSON.stringify(['transfer-antar-rekening', rekeningAsal, rekeningTujuan, requestId]))
    .digest('hex');
  const id = `TRF-VPS-${hash}`;
  const tanda = JSON.stringify([nilai, tanggal, rekeningAsal, rekeningTujuan]);

  return transaksi(async (client) => {
    await client.query('SELECT pg_advisory_xact_lock_shared($1::bigint)', [KUNCI_PERIODE_AKUNTANSI]);

    const { rows: [lama] } = await client.query(
      "SELECT data FROM erp_records WHERE collection = 'jurnal' AND id = $1",
      [`JRN-${id}`],
    );
    if (lama) {
      if (lama.data.tanda !== tanda) {
        throw gagal(409, 'ID permintaan transfer sudah dipakai untuk rincian berbeda.');
      }
      return lama.data.hasil;
    }

    const { rows: [periode] } = await client.query(
      `SELECT id FROM erp_records WHERE collection = 'kunciPeriode'
       AND (data->>'locked') IS DISTINCT FROM 'false' AND $1 BETWEEN data->>'dari' AND data->>'sampai' LIMIT 1`,
      [tanggal],
    );
    if (periode) throw gagal(409, 'Periode transfer sudah dikunci.');

    const jumlah = nilai / 100;
    const ket = String(keterangan || `Transfer antarrekening ${rekeningAsal} -> ${rekeningTujuan}`).trim();
    const hasil = { id, rekeningAsal, rekeningTujuan, nominal: jumlah };

    const kasKeluar = {
      id: `TRX-${id}-OUT`,
      tanggal,
      date: tanggal,
      nominal: jumlah,
      amount: jumlah,
      type: 'out',
      tipe: 'KELUAR',
      jenisTransaksi: 'TRANSFER_ANTAR_REKENING',
      kategori: 'Transfer Antarrekening',
      rekening: rekeningAsal,
      sumberDana: rekeningAsal.startsWith('Bank: ') ? rekeningAsal.slice('Bank: '.length) : rekeningAsal,
      keterangan: ket,
      createdBy: oleh,
      statusApproval: 'Disetujui',
    };
    const kasMasuk = {
      id: `TRX-${id}-IN`,
      tanggal,
      date: tanggal,
      nominal: jumlah,
      amount: jumlah,
      type: 'in',
      tipe: 'MASUK',
      jenisTransaksi: 'TRANSFER_ANTAR_REKENING',
      kategori: 'Transfer Antarrekening',
      rekening: rekeningTujuan,
      sumberDana: rekeningTujuan.startsWith('Bank: ') ? rekeningTujuan.slice('Bank: '.length) : rekeningTujuan,
      keterangan: ket,
      createdBy: oleh,
      statusApproval: 'Disetujui',
    };
    const jurnal = {
      id: `JRN-${id}`,
      tanggal,
      nominal: jumlah,
      debitAkun: rekeningTujuan,
      kreditAkun: rekeningAsal,
      refId: id,
      keterangan: ket,
      user: oleh,
      tanda,
      hasil,
    };

    for (const [collection, data] of [
      ['transactions', kasKeluar],
      ['transactions', kasMasuk],
      ['jurnal', jurnal],
    ]) {
      await tulis(client, collection, data);
      await mirror(client, collection, data.id, data);
    }
    return hasil;
  });
}

function akunLawanStruk(kategori, masuk) {
  const k = String(kategori || '').toUpperCase();
  if (k.includes('PRIVE') || k.includes('OWNER')) return '3200 Pengembalian Modal / Bagi Hasil';
  if (masuk) return k.includes('PENJUALAN') || k.includes('PIUTANG') ? '4100 Penjualan / Pelunasan' : '4200 Pendapatan Lain-lain';
  if (k.includes('BAHAN') || k.includes('STOK') || k.includes('PEMBELIAN')) return '5100 Pembelian Bahan';
  if (k.includes('GAJI') || k.includes('SABLON')) return '6100 Beban Gaji & Upah';
  return '6300 Biaya Operasional';
}

/// Commit batch struk kas + referensi bukti privat VPS + jurnal seimbang dalam satu transaksi PostgreSQL.
/// Idempoten berdasarkan requestId; menolak payload berbeda untuk requestId yang sama.
export async function catatBatchStrukKasAtomik(transaksi, input, mirror = async () => {}) {
  const { requestId, rekening, oleh, folderBuktiKas, items } = input ?? {};
  if (typeof requestId !== 'string' || !/^[A-Za-z0-9_-]{1,100}$/.test(requestId) ||
      !rekeningValid(rekening) || !oleh || !Array.isArray(items) || items.length === 0 || items.length > 50) {
    throw gagal(400, 'ID permintaan, rekening, pelaku, atau daftar struk tidak valid.');
  }

  const ternormalisasi = [];
  const refDiBatch = new Set();
  const buktiDiBatch = new Set();

  for (let i = 0; i < items.length; i++) {
    const it = items[i] ?? {};
    const nilai = sen(it.nominal);
    const tanggal = String(it.tanggal || '').trim();
    const arah = String(it.arah || it.tipe || '').toUpperCase();
    const kategori = String(it.kategori || '').trim();
    const keterangan = String(it.keterangan || '').trim();
    const buktiPath = String(it.buktiPath || it.buktiId || '').trim();
    const referensi = typeof it.referensi === 'string' ? it.referensi.trim() : '';

    if (nilai === null || nilai <= 0 || !tanggalValid(tanggal) ||
        (arah !== 'MASUK' && arah !== 'KELUAR') || !kategori || !keterangan) {
      throw gagal(400, `Struk #${i + 1}: nominal, tanggal, arah, kategori, dan keterangan wajib valid.`);
    }
    const matchBukti = /^bukti-vps:([a-f0-9]{64})$/.exec(buktiPath);
    if (!matchBukti) {
      throw gagal(400, `Struk #${i + 1}: referensi bukti privat VPS wajib valid.`);
    }
    const buktiHash = matchBukti[1];
    if (!buktiDiBatch.add(buktiHash)) {
      throw gagal(409, `Struk #${i + 1}: bukti duplikat dalam satu batch.`);
    }
    if (referensi) {
      const kunciRef = `struk-${referensi.toLowerCase()}`;
      if (!refDiBatch.add(kunciRef)) {
        throw gagal(409, `Referensi "${referensi}" duplikat dalam satu batch.`);
      }
    }
    ternormalisasi.push({
      nilai,
      jumlah: nilai / 100,
      tanggal,
      arah,
      kategori,
      keterangan,
      buktiPath,
      buktiHash,
      referensi: referensi ? `STRUK-${referensi}` : null,
    });
  }

  if (folderBuktiKas) {
    for (let i = 0; i < ternormalisasi.length; i++) {
      try {
        await access(path.join(folderBuktiKas, ternormalisasi[i].buktiHash));
      } catch {
        throw gagal(400, `Struk #${i + 1}: file bukti belum ditemukan di penyimpanan privat VPS.`);
      }
    }
  }

  const hashBatch = createHash('sha256').update(JSON.stringify(['batch-struk', requestId])).digest('hex');
  const idBatch = `BATCH-STRUK-${hashBatch}`;
  const tanda = JSON.stringify([rekening, ternormalisasi.map((x) => [x.nilai, x.tanggal, x.arah, x.kategori, x.keterangan, x.buktiPath, x.referensi])]);

  return transaksi(async (client) => {
    await client.query('SELECT pg_advisory_xact_lock_shared($1::bigint)', [KUNCI_PERIODE_AKUNTANSI]);

    const { rows: [lama] } = await client.query(
      "SELECT data FROM erp_records WHERE collection = 'batchStrukKas' AND id = $1",
      [idBatch],
    );
    if (lama) {
      if (lama.data.tanda !== tanda) {
        throw gagal(409, 'ID permintaan batch struk sudah dipakai untuk payload berbeda.');
      }
      return lama.data.hasil;
    }

    const { rows: rekRows } = await client.query("SELECT data FROM erp_records WHERE collection = 'rekeningStaging'");
    if (rekRows.length > 0) {
      const aktif = rekRows.some((r) => {
        const d = r.data || {};
        if (d.aktif === false) return false;
        const nama = String(d.nama || '').trim();
        return rekening === nama || rekening === `Bank: ${nama}` || rekening === String(d.kodeAkun || '').trim();
      });
      if (!aktif) {
        throw gagal(409, `Rekening "${rekening}" tidak aktif di registry.`);
      }
    }

    for (let i = 0; i < ternormalisasi.length; i++) {
      const it = ternormalisasi[i];
      const { rows: [periode] } = await client.query(
        `SELECT id FROM erp_records WHERE collection = 'kunciPeriode'
         AND (data->>'locked') IS DISTINCT FROM 'false' AND $1 BETWEEN data->>'dari' AND data->>'sampai' LIMIT 1`,
        [it.tanggal],
      );
      if (periode) {
        throw gagal(409, `Struk #${i + 1}: periode tanggal ${it.tanggal} sudah dikunci.`);
      }
      if (it.referensi) {
        const { rows: [dupRef] } = await client.query(
          "SELECT id FROM erp_records WHERE collection = 'transactions' AND LOWER(data->>'referensiTransaksi') = LOWER($1) LIMIT 1",
          [it.referensi],
        );
        if (dupRef) {
          throw gagal(409, `Referensi "${it.referensi}" sudah tercatat pada transaksi lain.`);
        }
      }
    }

    const txIds = [];
    const journalIds = [];
    const tulisan = [];

    for (let i = 0; i < ternormalisasi.length; i++) {
      const it = ternormalisasi[i];
      const itemHash = createHash('sha256')
        .update(JSON.stringify(['batch-struk-item', requestId, i, it.buktiHash]))
        .digest('hex')
        .slice(0, 24);
      const txId = `CSH-STRUK-${itemHash}`;
      const jrnId = `JRN-STRUK-${itemHash}`;
      const masuk = it.arah === 'MASUK';
      const lawan = akunLawanStruk(it.kategori, masuk);

      const kas = {
        id: txId,
        requestId,
        tanggal: it.tanggal,
        date: it.tanggal,
        nominal: it.jumlah,
        amount: it.jumlah,
        type: masuk ? 'in' : 'out',
        tipe: it.arah,
        jenisTransaksi: 'IMPOR_STRUK_MASSAL',
        kategori: it.kategori,
        rekening,
        sumberDana: rekening.startsWith('Bank: ') ? rekening.slice('Bank: '.length) : rekening,
        keterangan: it.keterangan,
        buktiPath: it.buktiPath,
        ...(it.referensi ? { referensiTransaksi: it.referensi } : {}),
        createdBy: oleh,
        statusApproval: 'Disetujui',
      };
      const jurnal = {
        id: jrnId,
        tanggal: it.tanggal,
        nominal: it.jumlah,
        debitAkun: masuk ? rekening : lawan,
        kreditAkun: masuk ? lawan : rekening,
        refId: txId,
        keterangan: it.keterangan,
        user: oleh,
      };
      txIds.push(txId);
      journalIds.push(jrnId);
      tulisan.push(['transactions', kas], ['jurnal', jurnal]);
    }

    const hasil = {
      requestId,
      batchId: idBatch,
      count: ternormalisasi.length,
      rekening,
      transactionIds: txIds,
      journalIds,
    };

    await tulis(client, 'batchStrukKas', { id: idBatch, requestId, tanda, hasil, createdBy: oleh });
    for (const [collection, data] of tulisan) {
      await tulis(client, collection, data);
      await mirror(client, collection, data.id, data);
    }
    return hasil;
  });
}
