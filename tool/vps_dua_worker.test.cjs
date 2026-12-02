const assert = require('node:assert/strict');
const { spawn, spawnSync } = require('node:child_process');
const { randomBytes } = require('node:crypto');
const { cpSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } = require('node:fs');
const { createServer } = require('node:net');
const path = require('node:path');
const test = require('node:test');
const { setTimeout: tunggu } = require('node:timers/promises');
const runtime = path.resolve('build/vps-smoke');
const { Client } = require(path.join(runtime, 'node_modules', 'pg'));
const bin = path.resolve('build/vps-native/node_modules/@embedded-postgres/windows-x64/native/bin');
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const authProject = 'demo-indopack-staging';
const flutterStaging = process.env.INDOPACK_FLUTTER_STAGING === '1';
const webStaging = process.env.INDOPACK_WEB_STAGING === '1';
const apkStaging = process.env.INDOPACK_ANDROID_STAGING === '1';
const klienStaging = webStaging || apkStaging;

async function headersPeran() {
  const roles = ['owner', 'admin', 'operator'];
  if (!authHost) return Object.fromEntries(roles.map((role) => [role, { 'x-peran-uji': role }]));
  assert.equal(authHost, '127.0.0.1:19099');
  const entries = await Promise.all([...roles, 'unknown'].map(async (role) => {
    const adminDemo = klienStaging && role === 'admin';
    const email = adminDemo ? 'admin@staging.invalid' : role + '-' + randomBytes(6).toString('hex') + '@staging.invalid';
    const password = adminDemo ? 'local-demo-only' : randomBytes(24).toString('hex');
    const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
    assert.equal(response.status, 200);
    const { localId, idToken } = await response.json();
    return [role, { email, localId, headers: { authorization: 'Bearer ' + idToken } }];
  }));
  return Object.fromEntries(entries);
}

async function portLokal() {
  const server = createServer();
  await new Promise((resolve, reject) => server.once('error', reject).listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  await new Promise((resolve) => server.close(resolve));
  return port;
}

async function sampai(aksi, batasMs = 10000) {
  const batas = Date.now() + batasMs;
  while (Date.now() < batas) {
    const hasil = await aksi();
    if (hasil) return hasil;
    await tunggu(100);
  }
  throw new Error(`Staging belum siap setelah ${batasMs} ms.`);
}

function mulai(t, program, args, options) {
  const child = spawn(program, args, { ...options, windowsHide: true });
  let log = '';
  child.stdout.on('data', (data) => { log += data; });
  child.stderr.on('data', (data) => { log += data; });
  child.on('error', (error) => { log += error.message; });
  t?.after(() => child.kill());
  return { child, log: () => log };
}

async function ujiPulihkanSnapshot(db, url, folder) {
  const baca = 'SELECT collection, id, data FROM erp_records ORDER BY collection, id';
  const { rows } = await db.query(baca);
  assert.ok(rows.some((row) => row.collection === 'jurnal'));
  const file = path.join(folder, 'snapshot-records.json');
  writeFileSync(file, JSON.stringify(rows));
  await db.query('CREATE DATABASE uji_pulih');
  const target = new URL(url);
  target.pathname = '/uji_pulih';
  const restore = new Client({ connectionString: target.toString() });
  await restore.connect();
  try {
    await restore.query('BEGIN');
    try {
      await restore.query('CREATE TABLE erp_records (collection text, id text, data jsonb, PRIMARY KEY (collection, id))');
      await restore.query(`INSERT INTO erp_records
        SELECT collection, id, data FROM jsonb_to_recordset($1::jsonb) AS r(collection text, id text, data jsonb)`,
      [readFileSync(file, 'utf8')]);
      await restore.query('COMMIT');
    } catch (error) {
      await restore.query('ROLLBACK');
      throw error;
    }
    assert.equal((await restore.query('SELECT current_database() AS name')).rows[0].name, 'uji_pulih');
    assert.deepEqual((await restore.query(baca)).rows, rows);
  } finally {
    await restore.end();
  }
}

async function mulaiWorker(t, folder, env, portTetap) {
  if (env.FIREBASE_AUTH_EMULATOR_HOST) {
    const port = portTetap ?? await portLokal();
    const worker = mulai(t, process.execPath, ['index.js'], { cwd: folder, env: { ...env, PORT: String(port) } });
    try {
      await sampai(() => {
        if (worker.child.exitCode !== null) throw new Error(worker.log());
        return worker.log().includes(`Warehouse Admin API running on http://127.0.0.1:${port}`);
      }, 30000);
    } catch (error) {
      throw new Error(worker.log() || error.message, { cause: error });
    }
    return { origin: `http://127.0.0.1:${port}/api`, pid: worker.child.pid };
  }
  const source = `
    import express from 'express';
    import { initPostgresDb } from './db/postgres.js';
    import { requireRole } from './middleware/security.js';
    import invoices from './routes/invoices.js';
    import transactions from './routes/transactions.js';
    import suratJalan from './routes/suratJalan.js';
    await initPostgresDb();
    const app = express();
    app.use(express.json());
    const auth = (req, _res, next) => {
      req.userRole = req.get('x-peran-uji') || 'operator';
      req.user = { uid: req.userRole, email: req.userRole + '@staging.invalid' };
      next();
    };
    app.use('/invoices', auth, requireRole('owner', 'admin'), invoices);
    app.use('/transactions', auth, requireRole('owner', 'admin'), transactions);
    app.use('/surat-jalan', auth, suratJalan);
    app.listen(0, '127.0.0.1', function () { console.log('READY:' + this.address().port); });`;
  const worker = mulai(t, process.execPath, ['--input-type=module', '-e', source], { cwd: folder, env });
  const match = await sampai(() => {
    if (worker.child.exitCode !== null) throw new Error(worker.log());
    return worker.log().match(/READY:(\d+)/);
  });
  return { origin: `http://127.0.0.1:${match[1]}`, pid: worker.child.pid };
}

test('dua worker API memakai satu PostgreSQL native dan satu slot pembayaran terakhir', { timeout: flutterStaging || klienStaging ? 240000 : 90000 }, async (t) => {
  if (klienStaging) assert.ok(authHost, 'Uji klien memerlukan Auth Emulator.');
  mkdirSync(runtime, { recursive: true });
  const folder = mkdtempSync(path.join(runtime, 'dua-worker-'));
  for (const nama of ['package.json', 'index.js', 'instrument.mjs', 'impor_histori_staging.mjs', 'db', 'middleware', 'routes', 'utils']) {
    cpSync(path.resolve('vps_server', nama), path.join(folder, nama), { recursive: true });
  }

  const dataDir = path.join(folder, 'postgres');
  const password = randomBytes(20).toString('hex');
  const filePassword = path.join(folder, 'pg-password.txt');
  writeFileSync(filePassword, password + '\n');
  const init = spawnSync(path.join(bin, 'initdb.exe'), ['-D', dataDir, '-U', 'staging', '-A', 'scram-sha-256', '--pwfile', filePassword, '--no-locale', '-E', 'UTF8'], { encoding: 'utf8', windowsHide: true });
  assert.equal(init.status, 0, init.error?.message || init.stderr);
  const port = await portLokal();
  const postgres = mulai(null, path.join(bin, 'postgres.exe'), ['-D', dataDir, '-h', '127.0.0.1', '-p', String(port)], { cwd: folder });
  let db;
  t.after(async () => {
    try {
      await db?.end();
    } finally {
      writeFileSync(path.join(folder, 'postgres.log'), postgres.log());
      postgres.child.kill();
    }
  });
  const server = `postgresql://staging:${password}@127.0.0.1:${port}`;
  const bootstrap = await sampai(async () => {
    if (postgres.child.exitCode !== null) throw new Error(postgres.log());
    const conn = new Client({ connectionString: server + '/postgres', connectionTimeoutMillis: 700 });
    try {
      await conn.connect();
      return conn;
    } catch {
      await conn.end().catch(() => {});
      return null;
    }
  });
  try {
    await bootstrap.query('CREATE DATABASE indopack_histori_staging');
  } finally {
    await bootstrap.end();
  }
  const url = server + '/indopack_histori_staging';
  db = new Client({ connectionString: url });
  await db.connect();
  const env = { SystemRoot: process.env.SystemRoot, PATH: process.env.PATH, TEMP: process.env.TEMP,
    DATABASE_URL: url, NODE_ENV: 'test', INDOPACK_ATOMIC_PAYMENT_STAGING: '1' };
  const roles = await headersPeran();
  if (authHost) {
    Object.assign(env, { GCLOUD_PROJECT: authProject, FIREBASE_AUTH_EMULATOR_HOST: authHost, REQUIRE_AUTH: 'true', HOST: '127.0.0.1' });
  }
  const histori = {
    invoices: [
      { id: 'INV-RACE', nomorInvoice: 'INV-RACE', tanggal: '2026-11-19', statusApproval: 'Disetujui', status: 'Dikirim', total: 100000, sisaTagihan: 100000 },
      { id: 'INV-LAMA', nomorInvoice: 'INV-LAMA', tanggal: '2026-11-18', statusApproval: 'Disetujui', statusPesanan: 'Dikirim', totalAkhir: 50000, remainingAmount: 30000 },
      { id: 'INV-COD', nomorInvoice: 'INV-COD', tanggal: '2026-11-18', statusApproval: 'Disetujui', statusPesanan: 'Dikirim', paymentTerms: 'DP_COD', totalAkhir: 40000, remainingAmount: 40000 },
      { id: 'INV-REK', nomorInvoice: 'INV-REK', tanggal: '2026-11-18', statusApproval: 'Disetujui', statusPesanan: 'Dikirim', totalAkhir: 5000, remainingAmount: 5000 },
    ],
    invoice_items: [
      { id: 'ITEM-LAMA', invoiceId: 'INV-LAMA', kodeBarang: 'PP-16', namaBarang: 'Cup Demo', hargaSatuan: 500, qty: 100 },
    ],
    payments: [
      { id: 'BAYAR-LAMA', invoiceId: 'INV-LAMA', tanggal: '2026-11-18', jumlah: 20000, metode: 'Transfer Bank BCA' },
    ],
  };
  const fileSnapshot = path.join(folder, 'histori-demo.json');
  const impor = (snapshot, envTambahan = {}) => {
    writeFileSync(fileSnapshot, JSON.stringify(snapshot));
    return spawnSync(process.execPath, ['impor_histori_staging.mjs', fileSnapshot], {
      cwd: folder, env: { ...env, ...envTambahan }, encoding: 'utf8', timeout: 15000, windowsHide: true,
    });
  };
  assert.match(impor(histori, { NODE_ENV: 'production' }).stderr, /hanya tersedia pada PostgreSQL lokal/);
  const rusak = structuredClone(histori);
  rusak.invoices[1].ppnNominal = 10 ** 16;
  const gagalImpor = impor(rusak);
  assert.equal(gagalImpor.status, 1, gagalImpor.stderr);
  assert.match(gagalImpor.stderr, /numeric field overflow/);
  const pertama = impor(histori);
  assert.equal(pertama.status, 0, pertama.stderr);
  assert.deepEqual(JSON.parse(pertama.stdout), { dibuat: 5, sudahAda: 0 });
  const ulangImpor = impor(histori);
  assert.equal(ulangImpor.status, 0, ulangImpor.stderr);
  assert.deepEqual(JSON.parse(ulangImpor.stdout), { dibuat: 0, sudahAda: 5 });
  const beda = structuredClone(histori);
  beda.invoice_items[0].namaBarang = 'Barang berbeda';
  assert.match(impor(beda).stderr, /histori invoice yang berbeda/);
  const { rows: [legacy] } = await db.query("SELECT data FROM erp_records WHERE collection = 'invoices' AND id = 'INV-LAMA'");
  assert.equal(legacy.data.items[0].id, 'ITEM-LAMA');
  assert.equal(legacy.data.items[0].keterangan, 'Cup Demo');
  assert.equal(legacy.data.items[0].price, 500);
  if (klienStaging || flutterStaging) {
    await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('suratJalan',$1,$2)", [
      'SJ-COD', { id: 'SJ-COD', nomorSuratJalan: 'SJ-COD', invoiceId: 'INV-COD', tanggal: '2026-11-18', status: 'TERKIRIM' },
    ]);
  }
  await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('invoices',$1,$2)", [
    'INV-SJ-B2', { id: 'INV-SJ-B2', nomorInvoice: 'INV-SJ-B2', tanggal: '2026-11-19', statusApproval: 'Disetujui', statusPesanan: 'Dikirim', paymentTerms: 'DP_COD', totalAkhir: 60000, remainingAmount: 60000 },
  ]);
  await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('suratJalan',$1,$2)", [
    'SJ-B2', { id: 'SJ-B2', nomorSuratJalan: 'SJ-B2', invoiceId: 'INV-SJ-B2', tanggal: '2026-11-19', namaKurir: 'Kurir Staging', status: 'TERKIRIM' },
  ]);
  const workerA = await mulaiWorker(t, folder, env, klienStaging ? 3001 : undefined);
  const workerB = await mulaiWorker(t, folder, env);
  assert.notEqual(workerA.pid, workerB.pid);
  const a = workerA.origin;
  const b = workerB.origin;
  if (authHost) {
    for (const [role, { email, localId }] of Object.entries(roles)) {
      if (role === 'unknown') continue;
      await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('users',$1,$2)", [
        localId, { id: localId, email, role },
      ]);
    }
  }
  if (webStaging) await require('./staging_pembayaran_browser.cjs')(t);
  if (apkStaging) await require('./staging_pembayaran_android.cjs')();
  const headers = (role) => roles[role].headers ?? roles[role];
  const urlPembayaran = (origin, id = 'INV-RACE') => `${origin}/invoices/${id}/pembayaran-atomik`;
  const bayar = (origin, peran, requestId, nominal, id) => fetch(urlPembayaran(origin, id), {
    method: 'POST', headers: { 'content-type': 'application/json', ...headers(peran) },
    body: JSON.stringify({ requestId, nominal, tanggal: '2026-11-19', rekening: '1102 Bank BCA' }),
  });
  if (authHost) {
    for (const role of ['owner', 'admin', 'operator']) {
      const me = await (await fetch(a + '/me', { headers: headers(role) })).json();
      assert.equal(me.data.role, role);
    }
    assert.equal((await fetch(urlPembayaran(a))).status, 401);
    assert.equal((await fetch(urlPembayaran(b), { headers: headers('operator') })).status, 403);
    assert.equal((await fetch(urlPembayaran(a), { headers: headers('unknown') })).status, 403);
    assert.equal((await fetch(a + '/shipping/create-order', { method: 'POST', headers: headers('operator') })).status, 403);
    assert.equal((await fetch(a + '/shipping/webhook', { method: 'POST', headers: headers('operator') })).status, 403);
    const customer = (role, method, suffix, body) => fetch(a + '/customers' + suffix, {
      method, headers: { 'content-type': 'application/json', ...headers(role) },
      body: JSON.stringify(body),
    });
    const created = await customer('owner', 'POST', '', { name: 'Pelanggan Demo' });
    assert.equal(created.status, 201);
    const id = '/' + (await created.json()).data.id;
    assert.equal((await customer('operator', 'PUT', id, { bolehTanpaDp: true })).status, 403);
    assert.equal((await customer('admin', 'PUT', id, { bolehTanpaDp: 'true' })).status, 400);
    const approved = await customer('admin', 'PUT', id, { bolehTanpaDp: true });
    assert.equal(approved.status, 200);
    assert.equal((await approved.json()).data.bolehTanpaDp, true);
    const { data: audit } = await (await fetch(a + '/logs', { headers: headers('owner') })).json();
    assert.ok(audit.some((entry) => entry.action === 'IZIN_TANPA_DP' && entry.user === roles.admin.email));
  }
  assert.equal((await bayar(a, 'operator', 'operator', 20000)).status, 403);
  assert.equal((await fetch(a + '/transactions/rekening-staging', { headers: headers('operator') })).status, 403);
  const [rekA, rekB] = await Promise.all([
    fetch(a + '/transactions/rekening-staging', { headers: headers('admin') }).then((r) => r.json()),
    fetch(b + '/transactions/rekening-staging', { headers: headers('owner') }).then((r) => r.json()),
  ]);
  assert.deepEqual(rekA.data, rekB.data);
  assert.deepEqual(
    rekA.data.map((r) => r.id),
    ['tunai_default', 'bca_default', 'mandiri_default', 'gmei_default', 'cimb_staging', 'qris_default'],
  );
  const [baruA, baruB] = await Promise.all([
    fetch(a + '/transactions/rekening-staging', {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers('admin') },
      body: JSON.stringify({ id: 'PM-1700000001000', nama: 'Bank Permata Staging', jenis: 'BANK', nomorRekening: '99887766' }),
    }).then((r) => r.json()),
    fetch(b + '/transactions/rekening-staging', {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers('owner') },
      body: JSON.stringify({ id: 'PM-1700000999000', nama: 'Bank Permata Staging', jenis: 'BANK', nomorRekening: '99887766' }),
    }).then((r) => r.json()),
  ]);
  assert.equal(baruA.data.id, 'rek_bank_99887766');
  assert.equal(baruB.data.id, baruA.data.id);
  const ubahAlias = await fetch(a + '/transactions/rekening-staging', {
    method: 'PUT',
    headers: { 'content-type': 'application/json', ...headers('owner') },
    body: JSON.stringify({ id: 'cimb_staging', nama: 'CIMB Niaga Baru', jenis: 'BANK' }),
  });
  assert.equal(ubahAlias.status, 200);
  const cimbSetelah = (await (await fetch(b + '/transactions/rekening-staging', { headers: headers('admin') })).json())
    .data.find((r) => r.id === 'cimb_staging');
  assert.equal(cimbSetelah.nama, 'CIMB Niaga Baru');
  assert.equal(cimbSetelah.kodeAkun, 'Bank: CIMB Operasional');
  assert.ok(cimbSetelah.alias.includes('CIMB Operasional'));
  assert.ok(cimbSetelah.alias.includes('CIMB Niaga Baru'));

  // Batch 2: Tanda terima surat jalan staging di server (Worker A & Worker B, satu identitas tindakan, COD atomik)
  const sjCodOperator = await fetch(a + '/surat-jalan/SJ-B2/terima-staging', {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...headers('operator') },
    body: JSON.stringify({ namaPenerima: 'Penerima B2', buktiFotoPath: 'dummy/sj-b2.jpg', tanggal: '2026-11-19', isCodPaid: true }),
  });
  assert.equal(sjCodOperator.status, 403);
  const [sjA, sjB] = await Promise.all([
    fetch(a + '/surat-jalan/SJ-B2/terima-staging', {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers('admin') },
      body: JSON.stringify({ namaPenerima: 'Penerima B2', buktiFotoPath: 'dummy/sj-b2.jpg', tanggal: '2026-11-19', isCodPaid: true }),
    }),
    fetch(b + '/surat-jalan/SJ-B2/terima-staging', {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers('owner') },
      body: JSON.stringify({ namaPenerima: 'Penerima B2', buktiFotoPath: 'dummy/sj-b2.jpg', tanggal: '2026-11-19', isCodPaid: true }),
    }),
  ]);
  assert.deepEqual([sjA.status, sjB.status], [200, 200]);
  const [sjBodyA, sjBodyB] = await Promise.all([sjA.json(), sjB.json()]);
  assert.equal(sjBodyA.data.actionId, 'SJ-TERIMA-SJ-B2');
  assert.equal(sjBodyB.data.actionId, 'SJ-TERIMA-SJ-B2');
  assert.equal(sjBodyA.data.paymentId, sjBodyB.data.paymentId);
  const sjBeda = await fetch(b + '/surat-jalan/SJ-B2/terima-staging', {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...headers('admin') },
    body: JSON.stringify({ namaPenerima: 'Orang Lain', buktiFotoPath: 'dummy/sj-b2.jpg', tanggal: '2026-11-19', isCodPaid: true }),
  });
  assert.equal(sjBeda.status, 409);
  const sjTarikUlang = await (await fetch(b + '/surat-jalan', { headers: headers('admin') })).json();
  const sjB2Server = sjTarikUlang.data.find((x) => x.id === 'SJ-B2');
  assert.equal(sjB2Server.status, 'DITERIMA');
  assert.equal(sjB2Server.namaPenerima, 'Penerima B2');
  const ringkasB2 = (await (await fetch(urlPembayaran(b, 'INV-SJ-B2'), { headers: headers('admin') })).json()).data;
  assert.deepEqual([ringkasB2.invoice.remainingAmount, ringkasB2.pembayaran, ringkasB2.kas, ringkasB2.jurnal], [0, 1, 1, 1]);

  const historiLama = (await (await fetch(urlPembayaran(a, 'INV-LAMA'), { headers: headers('admin') })).json()).data;
  assert.deepEqual([historiLama.pembayaran, historiLama.kas, historiLama.jurnal], [1, 0, 0]);
  if (flutterStaging) {
    assert.ok(authHost, 'Uji Flutter memerlukan Auth Emulator.');
    const codSebagian = await fetch(urlPembayaran(a, 'INV-COD'), {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers('admin') },
      body: JSON.stringify({ requestId: 'cod-sebagian', nominal: 10000, tanggal: '2026-11-19', rekening: '1101 Kas Tunai', cod: true }),
    });
    assert.equal(codSebagian.status, 409);
    const jalurLamaBank = await fetch(a + '/transactions/commit-mutasi', {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers('admin') },
      body: JSON.stringify({ items: [{ nominal: 5000, tipe: 'MASUK' }] }),
    });
    assert.equal(jalurLamaBank.status, 409);
    const flutter = mulai(
      t,
      'C:/Program Files/Git/bin/bash.exe',
      ['-lc', 'export PATH="/c/flsdk/bin:$PATH" PUB_CACHE="C:/pubcache"; flutter test --no-pub test/antrean_pembayaran_staging_test.dart --reporter expanded'],
      { cwd: path.resolve('.'), env: {
        ...process.env,
        INDOPACK_STAGING_API_A: a,
        INDOPACK_STAGING_API_B: b,
        INDOPACK_STAGING_AUTH_TOKEN: roles.admin.headers.authorization.slice('Bearer '.length),
      } },
    );
    const status = await new Promise((resolve, reject) => {
      flutter.child.once('exit', resolve);
      flutter.child.once('error', reject);
    });
    assert.equal(status, 0, flutter.log());
    t.diagnostic(flutter.log().trim());
    const cod = (await (await fetch(urlPembayaran(b, 'INV-COD'), { headers: headers('admin') })).json()).data;
    assert.deepEqual([cod.invoice.remainingAmount, cod.pembayaran, cod.kas, cod.jurnal], [0, 3, 3, 3]);
    assert.ok(cod.barisBayar.some((row) => row.metode === 'Cash on Delivery (COD)' && row.jumlah === 40000));
    assert.ok(cod.barisBayar.some((row) => row.metode === 'Refund' && row.jumlah === -5000));
    assert.ok(cod.barisBayar.some((row) => row.mutasiBankId?.startsWith('BM-BCA-') && row.jumlah === 5000));
    const cimb = (await (await fetch(urlPembayaran(b, 'INV-REK'), { headers: headers('admin') })).json()).data;
    assert.deepEqual([cimb.invoice.remainingAmount, cimb.pembayaran, cimb.kas, cimb.jurnal], [0, 1, 1, 1]);
    assert.equal(cimb.barisKas[0].rekening, 'Bank: CIMB Operasional');
    const saldo = await (await fetch(b + '/transactions/saldo-rekening', { headers: headers('admin') })).json();
    assert.equal(saldo.data['Bank: CIMB Operasional'], 5000);
  } else {
    const lunasLama = await bayar(b, 'admin', 'pelunasan-lama', 30000, 'INV-LAMA');
    assert.equal(lunasLama.status, 200);
    assert.equal((await lunasLama.json()).data.slot, 2);
  }
  const selesaiLama = (await (await fetch(urlPembayaran(a, 'INV-LAMA'), { headers: headers('admin') })).json()).data;
  assert.deepEqual([selesaiLama.invoice.remainingAmount, selesaiLama.pembayaran, selesaiLama.kas, selesaiLama.jurnal], [0, 2, 1, 1]);
  assert.equal((await bayar(a, 'owner', 'satu', 20000)).status, 200);
  assert.equal((await bayar(b, 'admin', 'dua', 30000)).status, 200);

  await db.query('BEGIN');
  const lock = "SELECT id FROM erp_records WHERE collection = 'invoices' AND id = 'INV-RACE' FOR UPDATE";
  await db.query(lock);
  const statusDini = [];
  const balapan = Promise.allSettled(
    [bayar(a, 'owner', 'tiga-a', 50000), bayar(b, 'admin', 'tiga-b', 50000)]
      .map((request) => request.then((response) => {
        statusDini.push(response.status);
        return response;
      })),
  );
  try {
    await sampai(async () => {
      assert.deepEqual(statusDini, [], 'Kedua worker harus menunggu lock sebelum memberi respons');
      await db.query('SELECT pg_stat_clear_snapshot()');
      const { rows } = await db.query(`SELECT COUNT(*) FROM pg_stat_activity
        WHERE pid <> pg_backend_pid() AND wait_event_type = 'Lock' AND query LIKE '%FOR UPDATE%'`);
      return Number(rows[0].count) === 2;
    });
  } finally {
    await db.query('COMMIT');
  }
  const hasil = (await balapan).map((result) => {
    if (result.status === 'rejected') throw result.reason;
    return result.value;
  });
  assert.deepEqual(hasil.map((res) => res.status).sort(), [200, 409]);
  const indeks = hasil.findIndex((res) => res.status === 200);
  const menang = await hasil[indeks].json();
  const ulang = await bayar(indeks === 0 ? b : a, 'admin', indeks === 0 ? 'tiga-a' : 'tiga-b', 50000);
  assert.deepEqual(await ulang.json(), menang);
  const baca = async (origin) => (await (await fetch(urlPembayaran(origin), { headers: headers('admin') })).json()).data;
  const [recordA, recordB] = await Promise.all([baca(a), baca(b)]);
  assert.deepEqual(recordA, recordB);
  assert.equal(recordA.invoice.remainingAmount, 0);
  assert.deepEqual([recordA.pembayaran, recordA.kas, recordA.jurnal], [3, 3, 3]);
  const mirror = await db.query("SELECT sisa_tagihan FROM erp_invoices WHERE id = 'INV-RACE'");
  assert.equal(Number(mirror.rows[0].sisa_tagihan), 0);

  for (const id of ['INV-BANK-A', 'INV-BANK-B']) {
    await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('invoices',$1,$2)", [
      id, { id, nomorInvoice: id, statusApproval: 'Disetujui', total: 25000, sisaTagihan: 25000 },
    ]);
  }
  const cocokanBank = (origin, id) => fetch(urlPembayaran(origin, id), {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...headers('admin') },
    body: JSON.stringify({
      requestId: id, nominal: 25000, tanggal: '2026-11-19',
      rekening: '1102 Bank BCA', mutasiBankId: 'BCA-DEMO-SAMA',
    }),
  });
  const hasilBank = await Promise.all([cocokanBank(a, 'INV-BANK-A'), cocokanBank(b, 'INV-BANK-B')]);
  assert.deepEqual(hasilBank.map((res) => res.status).sort(), [200, 409]);
  const { rows: [bank] } = await db.query(`SELECT
    count(*) FILTER (WHERE collection = 'mutasiPembayaran' AND data->>'mutasiBankId' = 'BCA-DEMO-SAMA')::int AS klaim,
    count(*) FILTER (WHERE collection = 'payments' AND data->>'mutasiBankId' = 'BCA-DEMO-SAMA')::int AS pembayaran,
    count(*) FILTER (WHERE collection = 'transactions' AND data->>'invoiceId' LIKE 'INV-BANK-%')::int AS kas
    FROM erp_records`);
  assert.deepEqual(bank, { klaim: 1, pembayaran: 1, kas: 1 });

  await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('invoices',$1,$2)", [
    'INV-ROLLBACK', { id: 'INV-ROLLBACK', nomorInvoice: 'INV-ROLLBACK', tanggal: '2026-11-19', statusApproval: 'Disetujui', status: 'Dikirim', total: 50000, sisaTagihan: 50000 },
  ]);
  await db.query(`ALTER TABLE erp_records ADD CONSTRAINT tolak_jurnal_rollback
    CHECK (collection <> 'jurnal' OR (data->>'keterangan') NOT LIKE '%INV-ROLLBACK%')`);
  assert.equal((await bayar(a, 'admin', 'rollback', 50000, 'INV-ROLLBACK')).status, 500);
  const gagal = await (await fetch(urlPembayaran(b, 'INV-ROLLBACK'), { headers: headers('admin') })).json();
  assert.equal(gagal.data.invoice.sisaTagihan, 50000);
  assert.deepEqual([gagal.data.pembayaran, gagal.data.kas, gagal.data.jurnal], [0, 0, 0]);
  if (authHost) {
    const kunciPeriode = (role) => fetch(a + '/kunci-periode', {
      method: 'POST',
      headers: { 'content-type': 'application/json', ...headers(role) },
      body: JSON.stringify({ dari: '2026-11-19', sampai: '2026-11-19' }),
    });
    assert.equal((await kunciPeriode('admin')).status, 403);
    const { KUNCI_PERIODE_AKUNTANSI } = await import('../vps_server/db/pembayaranAtomik.js');
    const penungguPeriode = async (total) => {
      await db.query('SELECT pg_stat_clear_snapshot()');
      const { rows } = await db.query(`SELECT count(*) FROM pg_stat_activity
        WHERE pid <> pg_backend_pid() AND wait_event = 'advisory' AND query LIKE '%pg_advisory_xact_lock%'`);
      return Number(rows[0].count) === total;
    };
    let perubahan;
    let pembayaran;
    await db.query('BEGIN');
    try {
      await db.query('SELECT pg_advisory_xact_lock($1::bigint)', [KUNCI_PERIODE_AKUNTANSI]);
      perubahan = kunciPeriode('owner').catch((error) => error);
      await sampai(() => penungguPeriode(1));
      pembayaran = bayar(b, 'admin', 'periode', 50000, 'INV-ROLLBACK').catch((error) => error);
      await sampai(() => penungguPeriode(2));
    } finally {
      await db.query('COMMIT');
    }
    assert.equal((await perubahan).status, 200);
    const ditolak = await pembayaran;
    assert.equal(ditolak.status, 409);
    assert.match((await ditolak.json()).error, /Periode pembayaran sudah dikunci/);
    const setelah = await (await fetch(urlPembayaran(b, 'INV-ROLLBACK'), { headers: headers('admin') })).json();
    assert.deepEqual(setelah.data, gagal.data);
    await ujiPulihkanSnapshot(db, url, folder);
  }
});
