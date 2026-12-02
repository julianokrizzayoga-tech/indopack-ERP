import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { konfirmasiTerimaSuratJalanAtomik } from './suratJalanStaging.js';

const requireUji = createRequire(new URL('../../build/vps-test/package.json', import.meta.url));
const { PGlite } = requireUji('@electric-sql/pglite');

async function fixture(t) {
  const db = new PGlite();
  t.after(() => db.close());
  await db.exec(`CREATE TABLE erp_records (
    collection text NOT NULL, id text NOT NULL, data jsonb NOT NULL,
    updated_at timestamptz DEFAULT now(), PRIMARY KEY (collection, id)
  )`);
  return db;
}

test('Batch 3: COD menolak invoice hilang, Draft/Batal, status SJ tidak sah, periode terkunci, dan 3 slot penuh', async (t) => {
  const db = await fixture(t);
  const tx = (aksi) => db.transaction(aksi);

  // 1. SJ dengan invoice hilang -> ditolak 404, SJ tidak berubah menjadi DITERIMA
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('suratJalan', 'SJ-NO-INV', $1)", [
    { id: 'SJ-NO-INV', nomorSuratJalan: 'SJ/001', invoiceId: 'INV-MISSING', status: 'DIKIRIM' },
  ]);
  await assert.rejects(
    konfirmasiTerimaSuratJalanAtomik(tx, {
      suratJalanId: 'SJ-NO-INV',
      namaPenerima: 'Budi',
      buktiFotoPath: 'bukti-vps:pod1',
      isCodPaid: true,
      tanggal: '2026-11-19',
      oleh: 'admin@staging.invalid',
    }),
    { status: 404 },
  );
  const { rows: [sjAfterMissing] } = await db.query("SELECT data FROM erp_records WHERE collection='suratJalan' AND id='SJ-NO-INV'");
  assert.equal(sjAfterMissing.data.status, 'DIKIRIM');

  // 2. SJ berstatus BATAL -> ditolak 409
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('suratJalan', 'SJ-BATAL', $1)", [
    { id: 'SJ-BATAL', nomorSuratJalan: 'SJ/002', invoiceId: 'INV-OK', status: 'BATAL' },
  ]);
  await assert.rejects(
    konfirmasiTerimaSuratJalanAtomik(tx, {
      suratJalanId: 'SJ-BATAL',
      namaPenerima: 'Budi',
      buktiFotoPath: 'bukti-vps:pod2',
      isCodPaid: false,
      tanggal: '2026-11-19',
      oleh: 'admin@staging.invalid',
    }),
    { status: 409 },
  );

  // 3. Invoice Draft -> ditolak 409 untuk COD
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('invoices', 'INV-DRAFT', $1)", [
    { id: 'INV-DRAFT', nomorInvoice: 'INV/DRAFT', statusPesanan: 'Draft', statusApproval: 'Disetujui', total: 100000, sisaTagihan: 100000 },
  ]);
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('suratJalan', 'SJ-DRAFT', $1)", [
    { id: 'SJ-DRAFT', nomorSuratJalan: 'SJ/003', invoiceId: 'INV-DRAFT', status: 'DIKIRIM' },
  ]);
  await assert.rejects(
    konfirmasiTerimaSuratJalanAtomik(tx, {
      suratJalanId: 'SJ-DRAFT',
      namaPenerima: 'Budi',
      buktiFotoPath: 'bukti-vps:pod3',
      isCodPaid: true,
      tanggal: '2026-11-19',
      oleh: 'admin@staging.invalid',
    }),
    { status: 409 },
  );

  // 4. Invoice sah tanpa DP + 3 slot sudah terpakai -> COD ditolak 409
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('invoices', 'INV-3SLOT', $1)", [
    { id: 'INV-3SLOT', nomorInvoice: 'INV/3SLOT', statusPesanan: 'Dikirim', statusApproval: 'Disetujui', total: 100000, sisaTagihan: 10000, jumlahBayar: 90000 },
  ]);
  for (const [id, jml] of [['P1', 30000], ['P2', 30000], ['P3', 30000]]) {
    await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('payments', $1, $2)", [
      id,
      { id, invoiceId: 'INV-3SLOT', jumlah: jml, tanggal: '2026-11-18' },
    ]);
  }
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('suratJalan', 'SJ-3SLOT', $1)", [
    { id: 'SJ-3SLOT', nomorSuratJalan: 'SJ/004', invoiceId: 'INV-3SLOT', status: 'DIKIRIM' },
  ]);
  await assert.rejects(
    konfirmasiTerimaSuratJalanAtomik(tx, {
      suratJalanId: 'SJ-3SLOT',
      namaPenerima: 'Budi',
      buktiFotoPath: 'bukti-vps:pod4',
      isCodPaid: true,
      tanggal: '2026-11-19',
      oleh: 'admin@staging.invalid',
    }),
    { status: 409 },
  );

  // 5. Periode terkunci -> COD ditolak 409
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('kunciPeriode', 'KP-10', $1)", [
    { id: 'KP-10', dari: '2026-10-01', sampai: '2026-10-31', locked: true },
  ]);
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('invoices', 'INV-SAH', $1)", [
    { id: 'INV-SAH', nomorInvoice: 'INV/SAH', statusPesanan: 'Dikirim', statusApproval: 'Disetujui', tanpaDpDisetujuiOleh: 'admin@staging.invalid', total: 200000, sisaTagihan: 200000 },
  ]);
  await db.query("INSERT INTO erp_records (collection, id, data) VALUES ('suratJalan', 'SJ-SAH', $1)", [
    { id: 'SJ-SAH', nomorSuratJalan: 'SJ/005', invoiceId: 'INV-SAH', status: 'TERKIRIM' },
  ]);
  await assert.rejects(
    konfirmasiTerimaSuratJalanAtomik(tx, {
      suratJalanId: 'SJ-SAH',
      namaPenerima: 'Budi',
      buktiFotoPath: 'bukti-vps:pod5',
      isCodPaid: true,
      tanggal: '2026-10-15',
      oleh: 'admin@staging.invalid',
    }),
    { status: 409 },
  );

  // 6. Konfirmasi COD sah pada periode terbuka -> 1 payment, 1 kas, 1 jurnal, lalu replay idempoten
  const ok = await konfirmasiTerimaSuratJalanAtomik(tx, {
    suratJalanId: 'SJ-SAH',
    namaPenerima: 'Budi',
    buktiFotoPath: 'bukti-vps:pod5',
    isCodPaid: true,
    tanggal: '2026-11-19',
    oleh: 'admin@staging.invalid',
  });
  assert.equal(ok.idempotent, false);
  assert.equal(ok.suratJalan.status, 'DITERIMA');
  assert.equal(ok.invoice.statusPesanan, 'Lunas');

  const replay = await konfirmasiTerimaSuratJalanAtomik(tx, {
    suratJalanId: 'SJ-SAH',
    namaPenerima: 'Budi',
    buktiFotoPath: 'bukti-vps:pod5',
    isCodPaid: true,
    tanggal: '2026-11-19',
    oleh: 'admin@staging.invalid',
  });
  assert.equal(replay.idempotent, true);
  assert.equal(replay.paymentId, ok.paymentId);

  const { rows: payRows } = await db.query("SELECT id FROM erp_records WHERE collection='payments' AND data->>'invoiceId'='INV-SAH'");
  const { rows: trxRows } = await db.query("SELECT id FROM erp_records WHERE collection='transactions'");
  const { rows: jrnRows } = await db.query("SELECT id FROM erp_records WHERE collection='jurnal'");
  assert.equal(payRows.length, 1);
  assert.equal(trxRows.length, 1);
  assert.equal(jrnRows.length, 1);
});
