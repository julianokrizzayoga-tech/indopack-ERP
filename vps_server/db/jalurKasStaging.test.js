import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { catatPembayaranAtomik } from './pembayaranAtomik.js';
import {
  catatBatchStrukKasAtomik,
  catatPengeluaranSupplierAtomik,
  catatTransferAntarRekeningAtomik,
} from './jalurKasStaging.js';

const requireUji = createRequire(new URL('../../build/vps-test/package.json', import.meta.url));
const { PGlite } = requireUji('@electric-sql/pglite');

async function fixture(t) {
  const db = new PGlite();
  t.after(() => db.close());
  await db.exec(`CREATE TABLE erp_records (
    collection text NOT NULL, id text NOT NULL, data jsonb NOT NULL,
    updated_at timestamptz DEFAULT now(), PRIMARY KEY (collection, id)
  )`);
  await db.query('INSERT INTO erp_records (collection, id, data) VALUES ($1,$2,$3)', [
    'invoices',
    'INV-B3',
    { id: 'INV-B3', nomorInvoice: 'INV-B3', statusApproval: 'Disetujui', status: 'Dikirim', total: 100000, sisaTagihan: 100000 },
  ]);
  await db.query('INSERT INTO erp_records (collection, id, data) VALUES ($1,$2,$3)', [
    'hutangPiutang',
    'HP-SUP-1',
    { id: 'HP-SUP-1', tipe: 'HUTANG', pihak: 'PT Supplier Bahan Demo', nominal: 75000, sisa: 75000, status: 'Belum Lunas' },
  ]);
  return db;
}

test('Batch 3: membedakan jurnal pemasukan invoice, pengeluaran supplier, dan transfer antarrekening', async (t) => {
  const db = await fixture(t);
  const tx = (aksi) => db.transaction(aksi);

  // 1) Pemasukan invoice -> Debit 1102 Bank BCA, Kredit 1200 Piutang Usaha
  await catatPembayaranAtomik(tx, {
    invoiceId: 'INV-B3',
    requestId: 'inv-1',
    nominal: 100000,
    tanggal: '2026-11-19',
    rekening: '1102 Bank BCA',
    oleh: 'admin@staging.invalid',
  });

  // 2) Pengeluaran supplier (mutasi keluar dengan referensi unik) -> Debit 2100 Hutang Usaha, Kredit 1102 Bank BCA
  const sup = await catatPengeluaranSupplierAtomik(tx, {
    hutangId: 'HP-SUP-1',
    requestId: 'sup-1',
    nominal: 50000,
    tanggal: '2026-11-19',
    rekening: '1102 Bank BCA',
    mutasiBankId: 'OUT-BCA-001',
    oleh: 'admin@staging.invalid',
  });
  assert.equal(sup.sisa, 25000);
  assert.equal(sup.status, 'Sebagian');
  // Retry idempoten tidak menggandakan kas/jurnal
  assert.deepEqual(
    await catatPengeluaranSupplierAtomik(tx, {
      hutangId: 'HP-SUP-1',
      requestId: 'sup-1',
      nominal: 50000,
      tanggal: '2026-11-19',
      rekening: '1102 Bank BCA',
      mutasiBankId: 'OUT-BCA-001',
      oleh: 'admin@staging.invalid',
    }),
    sup,
  );

  // 3) Transfer antarrekening -> Debit 1103 Mandiri Saving, Kredit 1102 Bank BCA (tanpa dampak laba rugi)
  const trf = await catatTransferAntarRekeningAtomik(tx, {
    requestId: 'trf-1',
    nominal: 30000,
    tanggal: '2026-11-19',
    rekeningAsal: '1102 Bank BCA',
    rekeningTujuan: '1103 Mandiri Saving',
    oleh: 'admin@staging.invalid',
  });
  assert.equal(trf.nominal, 30000);
  assert.deepEqual(
    await catatTransferAntarRekeningAtomik(tx, {
      requestId: 'trf-1',
      nominal: 30000,
      tanggal: '2026-11-19',
      rekeningAsal: '1102 Bank BCA',
      rekeningTujuan: '1103 Mandiri Saving',
      oleh: 'admin@staging.invalid',
    }),
    trf,
  );

  const { rows: jurnals } = await db.query("SELECT data FROM erp_records WHERE collection = 'jurnal'");
  assert.equal(jurnals.length, 3);
  assert.ok(jurnals.some(({ data }) => data.debitAkun === '1102 Bank BCA' && data.kreditAkun === '1200 Piutang Usaha' && data.nominal === 100000));
  assert.ok(jurnals.some(({ data }) => data.debitAkun === '2100 Hutang Usaha' && data.kreditAkun === '1102 Bank BCA' && data.nominal === 50000));
  assert.ok(jurnals.some(({ data }) => data.debitAkun === '1103 Mandiri Saving' && data.kreditAkun === '1102 Bank BCA' && data.nominal === 30000));
});

test('Batch 3: menolak lebih bayar invoice, menolak slot keempat pasca-refund, dan menolak mutasi tanpa referensi unik', async (t) => {
  const db = await fixture(t);
  const tx = (aksi) => db.transaction(aksi);

  // Lebih bayar invoice ditolak (tidak otomatis membuka kredit lebih bayar)
  await assert.rejects(
    catatPembayaranAtomik(tx, {
      invoiceId: 'INV-B3',
      requestId: 'lebih-bayar',
      nominal: 120000,
      tanggal: '2026-11-19',
      rekening: '1102 Bank BCA',
      oleh: 'admin@staging.invalid',
    }),
    { status: 409 },
  );

  // Tiga slot terpakai -> refund menyisakan tagihan -> slot keempat tetap ditolak (tidak dibuka otomatis)
  await catatPembayaranAtomik(tx, { invoiceId: 'INV-B3', requestId: 's1', nominal: 30000, tanggal: '2026-11-19', rekening: '1102 Bank BCA', oleh: 'admin@staging.invalid' });
  await catatPembayaranAtomik(tx, { invoiceId: 'INV-B3', requestId: 's2', nominal: 30000, tanggal: '2026-11-19', rekening: '1102 Bank BCA', oleh: 'admin@staging.invalid' });
  await catatPembayaranAtomik(tx, { invoiceId: 'INV-B3', requestId: 's3', nominal: 40000, tanggal: '2026-11-19', rekening: '1102 Bank BCA', oleh: 'admin@staging.invalid' });
  const ref = await catatPembayaranAtomik(tx, { invoiceId: 'INV-B3', requestId: 'r1', nominal: 10000, tanggal: '2026-11-19', rekening: '1102 Bank BCA', refund: true, oleh: 'admin@staging.invalid' });
  assert.equal(ref.sisa, 10000);
  await assert.rejects(
    catatPembayaranAtomik(tx, { invoiceId: 'INV-B3', requestId: 's4', nominal: 10000, tanggal: '2026-11-19', rekening: '1102 Bank BCA', oleh: 'admin@staging.invalid' }),
    { status: 409 },
  );

  // Mutasi keluar tanpa referensi unik ditolak (tanpa tebakan)
  await assert.rejects(
    catatPengeluaranSupplierAtomik(tx, {
      hutangId: 'HP-SUP-1',
      requestId: 'sup-tanpa-ref',
      nominal: 10000,
      tanggal: '2026-11-19',
      rekening: '1102 Bank BCA',
      mutasiBankId: '-',
      oleh: 'admin@staging.invalid',
    }),
    { status: 400 },
  );

  // Transfer ke rekening sama ditolak
  await assert.rejects(
    catatTransferAntarRekeningAtomik(tx, {
      requestId: 'trf-sama',
      nominal: 10000,
      tanggal: '2026-11-19',
      rekeningAsal: '1102 Bank BCA',
      rekeningTujuan: '1102 Bank BCA',
      oleh: 'admin@staging.invalid',
    }),
    { status: 400 },
  );
});

test('Batch 1: batch struk kas + bukti privat + jurnal atomik, retry idempoten, tolak beda payload, periode terkunci, dan rollback', async (t) => {
  const db = await fixture(t);
  const tx = (aksi) => db.transaction(aksi);
  const dir = mkdtempSync(path.join(tmpdir(), 'indopack-struk-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));

  const b1 = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3]);
  const b2 = Buffer.from('%PDF-1.4 demo struk');
  const h1 = createHash('sha256').update(b1).digest('hex');
  const h2 = createHash('sha256').update(b2).digest('hex');
  writeFileSync(path.join(dir, h1), b1);
  writeFileSync(path.join(dir, h2), b2);

  const payload = {
    requestId: 'batch-struk-001',
    rekening: '1102 Bank BCA',
    oleh: 'admin@staging.invalid',
    folderBuktiKas: dir,
    items: [
      { nominal: 150000, tanggal: '2026-11-19', arah: 'KELUAR', kategori: 'Biaya operasional', keterangan: 'Bensin kurir', buktiPath: `bukti-vps:${h1}`, referensi: 'INV-B1' },
      { nominal: 250000, tanggal: '2026-11-19', arah: 'MASUK', kategori: 'Pemasukan usaha', keterangan: 'DP tunai', buktiPath: `bukti-vps:${h2}`, referensi: 'INV-B2' },
    ],
  };

  const first = await catatBatchStrukKasAtomik(tx, payload);
  assert.equal(first.count, 2);
  assert.equal(first.transactionIds.length, 2);
  assert.equal(first.journalIds.length, 2);

  // Retry idempoten dengan requestId dan payload identik mengembalikan hasil sama tanpa menggandakan baris
  const retry = await catatBatchStrukKasAtomik(tx, payload);
  assert.deepEqual(retry, first);

  const { rows: trxRows } = await db.query("SELECT id, data FROM erp_records WHERE collection = 'transactions'");
  const { rows: jrnRows } = await db.query("SELECT id, data FROM erp_records WHERE collection = 'jurnal'");
  assert.equal(trxRows.length, 2);
  assert.equal(jrnRows.length, 2);

  // RequestId sama dengan payload berbeda ditolak 409
  await assert.rejects(
    catatBatchStrukKasAtomik(tx, {
      ...payload,
      items: [{ ...payload.items[0], nominal: 999999 }],
    }),
    { status: 409 },
  );

  // File bukti belum ada di disk ditolak 400 tanpa menulis transaksi
  const hHilang = 'a'.repeat(64);
  await assert.rejects(
    catatBatchStrukKasAtomik(tx, {
      ...payload,
      requestId: 'batch-struk-hilang',
      items: [{ ...payload.items[0], buktiPath: `bukti-vps:${hHilang}`, referensi: 'REF-HILANG' }],
    }),
    { status: 400 },
  );

  // Periode terkunci menolak seluruh batch
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('kunciPeriode', 'KP-10', $1)", [
    { id: 'KP-10', dari: '2026-10-01', sampai: '2026-10-31', locked: true },
  ]);
  await assert.rejects(
    catatBatchStrukKasAtomik(tx, {
      ...payload,
      requestId: 'batch-struk-locked',
      items: [{ ...payload.items[0], tanggal: '2026-10-15', referensi: 'REF-LOCKED' }],
    }),
    { status: 409 },
  );

  // Gagal saat mirror jurnal membatalkan seluruh transaksi (atomic rollback)
  await assert.rejects(
    catatBatchStrukKasAtomik(
      tx,
      {
        ...payload,
        requestId: 'batch-struk-rollback',
        items: [{ ...payload.items[0], referensi: 'REF-ROLLBACK' }],
      },
      async (_c, collection) => {
        if (collection === 'jurnal') throw new Error('Simulasi gagal tulis jurnal');
      },
    ),
    /Simulasi gagal tulis jurnal/,
  );

  const { rows: trxAfter } = await db.query("SELECT id FROM erp_records WHERE collection = 'transactions'");
  const { rows: jrnAfter } = await db.query("SELECT id FROM erp_records WHERE collection = 'jurnal'");
  assert.equal(trxAfter.length, 2);
  assert.equal(jrnAfter.length, 2);
});
