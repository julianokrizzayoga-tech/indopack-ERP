import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { catatPembayaranAtomik } from './pembayaranAtomik.js';

const requireUji = createRequire(new URL('../../build/vps-test/package.json', import.meta.url));
const { PGlite } = requireUji('@electric-sql/pglite');

async function fixture(t) {
  const db = new PGlite();
  t.after(() => db.close());
  await db.exec(`CREATE TABLE erp_records (
    collection text NOT NULL, id text NOT NULL, data jsonb NOT NULL,
    updated_at timestamptz DEFAULT now(), PRIMARY KEY (collection, id)
  )`);
  await db.query('INSERT INTO erp_records (collection, id, data) VALUES ($1,$2,$3)',
    ['invoices', 'INV-A', { id: 'INV-A', statusApproval: 'Disetujui', status: 'Dikirim', total: 100000, sisaTagihan: 100000 }]);
  return db;
}

const bayar = (db, requestId, nominal, extra = {}) => catatPembayaranAtomik(
  (aksi) => db.transaction(aksi),
  { requestId, invoiceId: 'INV-A', nominal, tanggal: '2026-11-18', rekening: '1102 Bank BCA', oleh: 'admin@staging.invalid', ...extra },
);

async function jumlah(db, collection) {
  return Number((await db.query('SELECT COUNT(*) FROM erp_records WHERE collection = $1', [collection])).rows[0].count);
}

test('pembayaran tanpa DP, percobaan ulang, dan tiga slot', async (t) => {
  const db = await fixture(t);
  const pertama = await bayar(db, 'satu', 20000);
  assert.equal(pertama.sisa, 80000);
  assert.deepEqual(await bayar(db, 'satu', 20000), pertama);
  await assert.rejects(bayar(db, 'satu', 10000), { status: 409 });
  await bayar(db, 'dua', 30000);
  await assert.rejects(bayar(db, 'kurang', 10000), { status: 409 });
  assert.equal((await bayar(db, 'tiga', 50000)).sisa, 0);
  await assert.rejects(bayar(db, 'empat', 1), { status: 409 });
  for (const jenis of ['payments', 'transactions', 'jurnal']) assert.equal(await jumlah(db, jenis), 3);
});

test('gagal menyimpan jurnal mengembalikan kas, pembayaran dan invoice', async (t) => {
  const db = await fixture(t);
  await db.exec("ALTER TABLE erp_records ADD CONSTRAINT galat_jurnal CHECK (collection <> 'jurnal')");
  await assert.rejects(bayar(db, 'rollback', 25000));
  for (const jenis of ['payments', 'transactions', 'jurnal']) assert.equal(await jumlah(db, jenis), 0);
  const inv = await db.query("SELECT data FROM erp_records WHERE collection = 'invoices'");
  assert.equal(inv.rows[0].data.sisaTagihan, 100000);
});

test('periode terkunci menolak pembayaran dan saldo lama wajib direkonsiliasi', async (t) => {
  const db = await fixture(t);
  await db.query('INSERT INTO erp_records (collection,id,data) VALUES ($1,$2,$3)',
    ['kunciPeriode', 'NOV', { dari: '2026-11-01', sampai: '2026-11-17' }]);
  await assert.rejects(bayar(db, 'terkunci', 10000, { tanggal: '2026-11-16' }), { status: 409 });
  await db.exec(`UPDATE erp_records SET data = jsonb_set(data, '{sisaTagihan}', '80000') WHERE collection = 'invoices'`);
  await assert.rejects(bayar(db, 'legacy', 10000), { status: 409 });
  assert.equal(await jumlah(db, 'payments'), 0);
});

test('dua request bersamaan pada slot terakhir hanya mencatat satu pembayaran', async (t) => {
  const db = await fixture(t);
  await bayar(db, 'satu', 20000);
  await bayar(db, 'dua', 30000);
  const hasil = await Promise.allSettled([bayar(db, 'tiga-a', 50000), bayar(db, 'tiga-b', 50000)]);
  assert.equal(hasil.filter((r) => r.status === 'fulfilled').length, 1);
  const ditolak = hasil.find((r) => r.status === 'rejected');
  assert.equal(ditolak.reason.status, 409);
  for (const jenis of ['payments', 'transactions', 'jurnal']) assert.equal(await jumlah(db, jenis), 3);
});

test('gagal menyimpan mirror PostgreSQL membatalkan seluruh transaksi', async (t) => {
  const db = await fixture(t);
  await assert.rejects(catatPembayaranAtomik((aksi) => db.transaction(aksi), {
    requestId: 'mirror', invoiceId: 'INV-A', nominal: 25000, tanggal: '2026-11-18',
    rekening: '1102 Bank BCA', oleh: 'admin@staging.invalid',
  }, async (client, collection) => {
    if (collection === 'invoices') await client.query("SELECT * FROM tabel_mirror_yang_tidak_ada");
  }), { code: '42P01' });
  for (const jenis of ['payments', 'transactions', 'jurnal']) assert.equal(await jumlah(db, jenis), 0);
});

test('refund setelah pelunasan tidak membuka slot pembayaran keempat', async (t) => {
  const db = await fixture(t);
  await bayar(db, 'satu', 20000);
  await bayar(db, 'dua', 30000);
  await bayar(db, 'tiga', 50000);
  const refund = await bayar(db, 'refund', 10000, { refund: true });
  assert.equal(refund.sisa, 10000);
  assert.equal(refund.slot, 3);
  assert.deepEqual(await bayar(db, 'refund', 10000, { refund: true }), refund);
  await assert.rejects(bayar(db, 'empat-setelah-refund', 10000), { status: 409, message: /maksimal tiga kali/ });
  assert.equal(await jumlah(db, 'transactions'), 4);
  assert.equal(await jumlah(db, 'jurnal'), 4);
  const { rows: [kas] } = await db.query("SELECT data FROM erp_records WHERE collection = 'transactions' AND id = $1", ['TRX-' + refund.id]);
  const { rows: [jurnal] } = await db.query("SELECT data FROM erp_records WHERE collection = 'jurnal' AND id = $1", ['JRN-' + refund.id]);
  assert.equal(kas.data.tipe, 'KELUAR');
  assert.equal(jurnal.data.debitAkun, '1200 Piutang Usaha');
  assert.equal(jurnal.data.kreditAkun, '1102 Bank BCA');
  await assert.rejects(bayar(db, 'refund-berlebih', 95000, { refund: true }), { status: 409 });
});

test('satu referensi mutasi BCA hanya digunakan sekali lintas invoice', async (t) => {
  const db = await fixture(t);
  await db.exec(`INSERT INTO erp_records (collection,id,data)
    SELECT 'invoices','INV-B',data || '{"id":"INV-B"}'::jsonb FROM erp_records WHERE id = 'INV-A'`);
  const mutasiBankId = 'BCA-REF-123';
  const pertama = await bayar(db, 'percobaan-1', 25000, { mutasiBankId });
  assert.deepEqual(await bayar(db, 'percobaan-ulang', 25000, { mutasiBankId }), pertama);
  await assert.rejects(bayar(db, 'invoice-lain', 25000, { mutasiBankId, invoiceId: 'INV-B' }), { status: 409 });
  for (const jenis of ['mutasiPembayaran', 'payments', 'transactions', 'jurnal']) assert.equal(await jumlah(db, jenis), 1);
  const mandiri = await bayar(db, 'mandiri', 25000, {
    mutasiBankId, invoiceId: 'INV-B', rekening: '1103 Mandiri Saving',
  });
  assert.notEqual(mandiri.id, pertama.id);
  const idRekeningImpor = 'BM-REK-' + 'a'.repeat(43);
  const impor = await bayar(db, 'bank-baru', 10000, {
    mutasiBankId: idRekeningImpor, rekening: 'Bank: CIMB Operasional',
  });
  await assert.rejects(bayar(db, 'nama-baru', 10000, {
    mutasiBankId: idRekeningImpor, rekening: 'Bank: CIMB Baru',
  }), { status: 409 });
  const kas = (await db.query("SELECT data FROM erp_records WHERE collection = 'transactions' AND id = $1", ['TRX-' + impor.id])).rows[0].data;
  assert.equal(kas.rekening, 'Bank: CIMB Operasional');
  for (const jenis of ['mutasiPembayaran', 'payments', 'transactions', 'jurnal']) assert.equal(await jumlah(db, jenis), 3);
});

test('Opsi B: otorisasi khusus Owner melunasi sisa pasca-3-slot setelah refund dengan audit log, Admin tetap ditolak', async (t) => {
  const db = await fixture(t);
  await bayar(db, 's1', 30000);
  await bayar(db, 's2', 30000);
  await bayar(db, 's3', 40000);
  const ref = await bayar(db, 'r1', 10000, { refund: true });
  assert.equal(ref.sisa, 10000);

  // Admin tanpa otorisasi maupun mencoba otorisasiOwner tetap ditolak
  await assert.rejects(bayar(db, 'admin-normal', 10000, { peran: 'admin' }), { status: 409 });
  await assert.rejects(
    bayar(db, 'admin-override', 10000, { peran: 'admin', otorisasiOwner: true, alasanOtorisasi: 'Coba bypass admin' }),
    { status: 403 },
  );

  // Owner tanpa alasan valid ditolak 400; nominal sebagian ditolak 409
  await assert.rejects(
    bayar(db, 'owner-tanpa-alasan', 10000, { peran: 'owner', otorisasiOwner: true, alasanOtorisasi: 'ok' }),
    { status: 400 },
  );
  await assert.rejects(
    bayar(db, 'owner-sebagian', 5000, { peran: 'owner', otorisasiOwner: true, alasanOtorisasi: 'Pelunasan sisa koreksi refund' }),
    { status: 409 },
  );

  // Owner melunasi seluruh sisa dengan alasan valid -> lulus + catat audit log atomik + idempoten saat retry
  const lunas = await bayar(db, 'owner-lunas', 10000, {
    peran: 'owner',
    otorisasiOwner: true,
    alasanOtorisasi: 'Pelunasan sisa koreksi refund customer',
  });
  assert.equal(lunas.sisa, 0);
  assert.deepEqual(
    await bayar(db, 'owner-lunas', 10000, {
      peran: 'owner',
      otorisasiOwner: true,
      alasanOtorisasi: 'Pelunasan sisa koreksi refund customer',
    }),
    lunas,
  );
  const { rows: [audit] } = await db.query(
    "SELECT data FROM erp_records WHERE collection = 'logs' AND id = $1",
    ['LOG-' + lunas.id],
  );
  assert.equal(audit.data.action, 'OTORISASI_PELUNASAN_PASCA_3_SLOT');
  assert.equal(audit.data.alasan, 'Pelunasan sisa koreksi refund customer');
  assert.equal(await jumlah(db, 'logs'), 1);
});
