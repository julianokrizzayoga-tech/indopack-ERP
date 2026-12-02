const assert = require('node:assert/strict');
const { spawn, spawnSync } = require('node:child_process');
const { createHash, randomBytes } = require('node:crypto');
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

async function portLokal() {
  const server = createServer();
  await new Promise((resolve, reject) => server.once('error', reject).listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  await new Promise((resolve) => server.close(resolve));
  return port;
}

async function sampai(aksi, batasMs = 15000) {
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
  child.stdout.on('data', (d) => { log += d; });
  child.stderr.on('data', (d) => { log += d; });
  child.on('error', (e) => { log += e.message; });
  t?.after(() => child.kill());
  return { child, log: () => log };
}

async function daftarAkunEmulator() {
  assert.equal(authHost, '127.0.0.1:19099', 'Jalankan lewat firebase emulators:exec --only auth.');
  const roles = ['owner', 'admin', 'operator'];
  const entries = await Promise.all(roles.map(async (role) => {
    const email = `${role}-acc-${randomBytes(4).toString('hex')}@staging.invalid`;
    const password = randomBytes(16).toString('hex');
    const res = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
    assert.equal(res.status, 200);
    const { localId, idToken } = await res.json();
    return [role, { email, localId, headers: { authorization: `Bearer ${idToken}` } }];
  }));
  return Object.fromEntries(entries);
}

async function mulaiWorker(t, folder, env) {
  const port = await portLokal();
  const worker = mulai(t, process.execPath, ['index.js'], { cwd: folder, env: { ...env, PORT: String(port) } });
  await sampai(() => {
    if (worker.child.exitCode !== null) throw new Error(worker.log());
    return worker.log().includes(`Warehouse Admin API running on http://127.0.0.1:${port}`);
  }, 30000);
  return { origin: `http://127.0.0.1:${port}/api`, pid: worker.child.pid };
}

async function snapshotPg(db) {
  const records = await db.query('SELECT collection, id, data FROM erp_records ORDER BY collection, id');
  const products = await db.query('SELECT id, sku, nama, kategori, stok, min_stok, harga_jual::float8 AS harga_jual, hpp::float8 AS hpp FROM erp_products ORDER BY id');
  const invoices = await db.query('SELECT id, nomor_invoice, tanggal, customer_name, sub_total::float8 AS sub_total, ppn_nominal::float8 AS ppn_nominal, total_tagihan::float8 AS total, sisa_tagihan::float8 AS sisa, status FROM erp_invoices ORDER BY id');
  const workOrders = await db.query('SELECT id, invoice_id, sku_bahan, sku_hasil, qty_rencana, qty_jadi, qty_scrap, hpp_efektif::float8 AS hpp_efektif, status FROM erp_work_orders ORDER BY id');
  const jurnal = await db.query('SELECT id, tanggal, keterangan, debit_akun, kredit_akun, nominal::float8 AS nominal, ref_id, user_email FROM erp_jurnal ORDER BY id');
  const gaji = await db.query('SELECT id, nama, jabatan, periode, total_bersih::float8 AS total_bersih, status FROM erp_gaji ORDER BY id');
  return {
    erp_records: records.rows,
    erp_products: products.rows,
    erp_invoices: invoices.rows,
    erp_work_orders: workOrders.rows,
    erp_jurnal: jurnal.rows,
    erp_gaji: gaji.rows,
  };
}

async function pulihkanLengkapKeDb(serverUrl, targetDbName, backupJson) {
  const client = new Client({ connectionString: `${serverUrl}/${targetDbName}` });
  await client.connect();
  try {
    await client.query('BEGIN');
    await client.query(`
      CREATE TABLE erp_records (collection TEXT NOT NULL, id TEXT NOT NULL, data JSONB NOT NULL, updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), PRIMARY KEY (collection, id));
      CREATE TABLE erp_products (id TEXT PRIMARY KEY, sku TEXT NOT NULL, nama TEXT NOT NULL, kategori TEXT DEFAULT 'CUP PP', stok INTEGER NOT NULL DEFAULT 0, min_stok INTEGER NOT NULL DEFAULT 1000, harga_jual NUMERIC(14,2) DEFAULT 0, hpp NUMERIC(14,2) DEFAULT 0, updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
      CREATE TABLE erp_invoices (id TEXT PRIMARY KEY, nomor_invoice TEXT NOT NULL, tanggal TEXT NOT NULL, customer_name TEXT NOT NULL, sub_total NUMERIC(14,2) DEFAULT 0, ppn_nominal NUMERIC(14,2) DEFAULT 0, total_tagihan NUMERIC(14,2) DEFAULT 0, sisa_tagihan NUMERIC(14,2) DEFAULT 0, status TEXT DEFAULT 'Draft', updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
      CREATE TABLE erp_work_orders (id TEXT PRIMARY KEY, invoice_id TEXT DEFAULT '', sku_bahan TEXT DEFAULT '', sku_hasil TEXT DEFAULT '', qty_rencana INTEGER NOT NULL DEFAULT 0, qty_jadi INTEGER NOT NULL DEFAULT 0, qty_scrap INTEGER NOT NULL DEFAULT 0, hpp_efektif NUMERIC(14,2) DEFAULT 0, status TEXT DEFAULT 'PROSES', updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
      CREATE TABLE erp_jurnal (id TEXT PRIMARY KEY, tanggal TEXT NOT NULL, keterangan TEXT NOT NULL, debit_akun TEXT NOT NULL, kredit_akun TEXT NOT NULL, nominal NUMERIC(14,2) NOT NULL, ref_id TEXT DEFAULT '', user_email TEXT DEFAULT 'System', created_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
      CREATE TABLE erp_gaji (id TEXT PRIMARY KEY, nama TEXT NOT NULL, jabatan TEXT DEFAULT 'Operator Sablon', periode TEXT NOT NULL, total_bersih NUMERIC(14,2) DEFAULT 0, status TEXT DEFAULT 'Belum Dibayar', updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
    `);
    for (const r of backupJson.erp_records) {
      await client.query('INSERT INTO erp_records (collection, id, data) VALUES ($1,$2,$3::jsonb)', [r.collection, r.id, JSON.stringify(r.data)]);
    }
    for (const p of backupJson.erp_products) {
      await client.query('INSERT INTO erp_products (id, sku, nama, kategori, stok, min_stok, harga_jual, hpp) VALUES ($1,$2,$3,$4,$5,$6,$7,$8)', [p.id, p.sku, p.nama, p.kategori, p.stok, p.min_stok, p.harga_jual, p.hpp]);
    }
    for (const i of backupJson.erp_invoices) {
      await client.query('INSERT INTO erp_invoices (id, nomor_invoice, tanggal, customer_name, sub_total, ppn_nominal, total_tagihan, sisa_tagihan, status) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)', [i.id, i.nomor_invoice, i.tanggal, i.customer_name, i.sub_total, i.ppn_nominal, i.total, i.sisa, i.status]);
    }
    for (const w of backupJson.erp_work_orders) {
      await client.query('INSERT INTO erp_work_orders (id, invoice_id, sku_bahan, sku_hasil, qty_rencana, qty_jadi, qty_scrap, hpp_efektif, status) VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)', [w.id, w.invoice_id, w.sku_bahan, w.sku_hasil, w.qty_rencana, w.qty_jadi, w.qty_scrap, w.hpp_efektif, w.status]);
    }
    for (const j of backupJson.erp_jurnal) {
      await client.query('INSERT INTO erp_jurnal (id, tanggal, keterangan, debit_akun, kredit_akun, nominal, ref_id, user_email) VALUES ($1,$2,$3,$4,$5,$6,$7,$8)', [j.id, j.tanggal, j.keterangan, j.debit_akun, j.kredit_akun, j.nominal, j.ref_id, j.user_email]);
    }
    for (const g of backupJson.erp_gaji) {
      await client.query('INSERT INTO erp_gaji (id, nama, jabatan, periode, total_bersih, status) VALUES ($1,$2,$3,$4,$5,$6)', [g.id, g.nama, g.jabatan, g.periode, g.total_bersih, g.status]);
    }
    await client.query('COMMIT');
    return await snapshotPg(client);
  } catch (error) {
    await client.query('ROLLBACK').catch(() => {});
    throw error;
  } finally {
    await client.end();
  }
}

test('Batch 4 & 5: Simulasi alur HTTP dua worker, pemulihan snapshot JSON dan rollback', { timeout: 120000 }, async (t) => {
  mkdirSync(runtime, { recursive: true });
  const folder = mkdtempSync(path.join(runtime, 'terima-pulih-'));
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
    try { await db?.end(); } finally { postgres.child.kill(); }
  });

  const server = `postgresql://staging:${password}@127.0.0.1:${port}`;
  const bootstrap = await sampai(async () => {
    if (postgres.child.exitCode !== null) throw new Error(postgres.log());
    const conn = new Client({ connectionString: server + '/postgres', connectionTimeoutMillis: 700 });
    try { await conn.connect(); return conn; } catch { await conn.end().catch(() => {}); return null; }
  });
  try {
    await bootstrap.query('CREATE DATABASE indopack_histori_staging');
  } finally {
    await bootstrap.end();
  }

  const url = server + '/indopack_histori_staging';
  const bukti = path.join(folder, 'bukti-privat');
  db = new Client({ connectionString: url });
  await db.connect();

  const roles = await daftarAkunEmulator();
  const env = {
    SystemRoot: process.env.SystemRoot,
    PATH: process.env.PATH,
    TEMP: process.env.TEMP,
    DATABASE_URL: url,
    NODE_ENV: 'test',
    INDOPACK_ATOMIC_PAYMENT_STAGING: '1',
    GCLOUD_PROJECT: authProject,
    FIREBASE_AUTH_EMULATOR_HOST: authHost,
    REQUIRE_AUTH: 'true',
    HOST: '127.0.0.1',
    BUKTI_KAS_DIR: bukti,
  };

  // Jalankan dua worker penuh (Worker A = klien APK, Worker B = klien Web Admin)
  const workerA = await mulaiWorker(t, folder, env);
  const workerB = await mulaiWorker(t, folder, env);
  assert.notEqual(workerA.pid, workerB.pid);
  const a = workerA.origin;
  const b = workerB.origin;

  for (const [role, { email, localId }] of Object.entries(roles)) {
    await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('users',$1,$2)", [localId, { id: localId, email, role }]);
  }

  // Seed produk awal (stok 1000), hutang supplier awal (sisa 60.000), dan invoice tanpa DP (150.000)
  await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('products',$1,$2)", [
    'PP-16', { id: 'PP-16', sku: 'PP-16', name: 'Cup PP 16 oz Demo', stock: 1000, minStock: 100, price: 1500, costPrice: 900 },
  ]);
  await db.query("INSERT INTO erp_products (id,sku,nama,stok,min_stok,harga_jual,hpp) VALUES ('PP-16','PP-16','Cup PP 16 oz Demo',1000,100,1500,900)");
  await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('hutangPiutang',$1,$2)", [
    'HP-ACC-1', { id: 'HP-ACC-1', tipe: 'HUTANG', pihak: 'PT Supplier Kemasan Demo', nominal: 60000, sisa: 60000, status: 'Belum Lunas' },
  ]);

  // Restart kedua worker agar cache awal memuat produk & hutang (simulasi cold-start staging)
  // — atau langsung seed invoice & customer via API (yang menulis langsung ke DB + cache)
  const hdr = (role) => ({ 'content-type': 'application/json', ...roles[role].headers });

  // 1) Admin menyetujui customer tanpa DP di Worker A
  const custRes = await fetch(a + '/customers', {
    method: 'POST', headers: hdr('owner'), body: JSON.stringify({ name: 'Kopi Penerimaan Demo' }),
  });
  assert.equal(custRes.status, 201);
  const custId = (await custRes.json()).data.id;
  const izinRes = await fetch(`${a}/customers/${custId}`, {
    method: 'PUT', headers: hdr('admin'), body: JSON.stringify({ bolehTanpaDp: true }),
  });
  assert.equal(izinRes.status, 200);
  assert.equal((await izinRes.json()).data.bolehTanpaDp, true);

  // 2) Buat invoice tanpa DP (Disetujui, Dikirim, 150.000) di PostgreSQL + mirror
  const invData = {
    id: 'INV-ACC-01', nomorInvoice: 'INV-ACC-01', tanggal: '2026-11-19', customerId: custId,
    customerName: 'Kopi Penerimaan Demo', statusApproval: 'Disetujui', statusPesanan: 'Dikirim',
    status: 'Dikirim', total: 150000, totalAkhir: 150000, sisaTagihan: 150000, remainingAmount: 150000,
    items: [{ id: 'IT-ACC-1', kode: 'PP-16', keterangan: 'Cup PP 16 oz Demo', qty: 100, price: 1500 }],
  };
  await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('invoices',$1,$2)", ['INV-ACC-01', invData]);
  await db.query("INSERT INTO erp_invoices (id,nomor_invoice,tanggal,customer_name,total_tagihan,sisa_tagihan,status) VALUES ('INV-ACC-01','INV-ACC-01','2026-11-19','Kopi Penerimaan Demo',150000,150000,'Dikirim')");

  const sebelum = await snapshotPg(db);
  const stokAwal = sebelum.erp_products.find((p) => p.id === 'PP-16').stok;
  const piutangAwal = sebelum.erp_invoices.find((i) => i.id === 'INV-ACC-01').sisa;
  assert.equal(stokAwal, 1000);
  assert.equal(piutangAwal, 150000);

  // 3) Operator ditolak di seluruh jalur keuangan & COD
  assert.equal((await fetch(b + '/invoices/INV-ACC-01/pembayaran-atomik', { headers: roles.operator.headers })).status, 403);
  assert.equal((await fetch(a + '/transactions/rekening-staging', { headers: roles.operator.headers })).status, 403);

  // 4) Produksi (Work Order) dicatat di Worker B
  const woRes = await fetch(b + '/work-orders', {
    method: 'POST', headers: hdr('operator'),
    body: JSON.stringify({ invoiceId: 'INV-ACC-01', skuBahan: 'PP-16', skuHasil: 'PP-16', qtyRencana: 100, qtyJadi: 100, status: 'SELESAI' }),
  });
  assert.equal(woRes.status, 201);

  // 5) Surat Jalan dikirim (potong stok 100 pcs di PostgreSQL) + konfirmasi terima di Worker B, dibaca kembali dari Worker A
  await db.query("UPDATE erp_records SET data = jsonb_set(data, '{stock}', '900'::jsonb) WHERE collection = 'products' AND id = 'PP-16'");
  await db.query("UPDATE erp_products SET stok = 900 WHERE id = 'PP-16'");
  await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('suratJalan',$1,$2)", [
    'SJ-ACC-01', { id: 'SJ-ACC-01', nomorSuratJalan: 'SJ-ACC-01', invoiceId: 'INV-ACC-01', tanggal: '2026-11-19', status: 'TERKIRIM', stockDeducted: true },
  ]);
  // Operator tidak boleh COD, tetapi konfirmasi terima non-COD diizinkan
  assert.equal((await fetch(a + '/surat-jalan/SJ-ACC-01/terima-staging', {
    method: 'POST', headers: hdr('operator'),
    body: JSON.stringify({ namaPenerima: 'Kopi Penerimaan', buktiFotoPath: 'dummy/sj-acc-01.jpg', tanggal: '2026-11-19', isCodPaid: true }),
  })).status, 403);
  const terimaRes = await fetch(b + '/surat-jalan/SJ-ACC-01/terima-staging', {
    method: 'POST', headers: hdr('admin'),
    body: JSON.stringify({ namaPenerima: 'Kopi Penerimaan', buktiFotoPath: 'dummy/sj-acc-01.jpg', tanggal: '2026-11-19', isCodPaid: false }),
  });
  assert.equal(terimaRes.status, 200);
  const sjDariA = (await (await fetch(a + '/surat-jalan/SJ-ACC-01/terima-staging', { headers: roles.admin.headers })).json()).data;
  assert.equal(sjDariA.suratJalan.status, 'DITERIMA');

  // 6) Pelunasan via Worker A + simulasi retry setelah koneksi putus & restart ke Worker B (requestId sama)
  const bayarA = await fetch(a + '/invoices/INV-ACC-01/pembayaran-atomik', {
    method: 'POST', headers: hdr('admin'),
    body: JSON.stringify({ requestId: 'acc-pay-01', nominal: 150000, tanggal: '2026-11-19', rekening: '1102 Bank BCA' }),
  });
  assert.equal(bayarA.status, 200);
  const hasilBayarA = await bayarA.json();
  const bayarUlangB = await fetch(b + '/invoices/INV-ACC-01/pembayaran-atomik', {
    method: 'POST', headers: hdr('owner'),
    body: JSON.stringify({ requestId: 'acc-pay-01', nominal: 150000, tanggal: '2026-11-19', rekening: '1102 Bank BCA' }),
  });
  assert.equal(bayarUlangB.status, 200);
  assert.deepEqual(await bayarUlangB.json(), hasilBayarA);

  // 7) Jalur kas Batch 3: Pengeluaran supplier (40.000) di Worker A & Transfer antarrekening (25.000) di Worker B
  const supRes = await fetch(a + '/transactions/pengeluaran-supplier-staging', {
    method: 'POST', headers: hdr('admin'),
    body: JSON.stringify({ hutangId: 'HP-ACC-1', requestId: 'acc-sup-01', nominal: 40000, tanggal: '2026-11-19', rekening: '1102 Bank BCA', mutasiBankId: 'OUT-ACC-001' }),
  });
  assert.equal(supRes.status, 200);
  assert.equal((await supRes.json()).data.sisa, 20000);

  const trfRes = await fetch(b + '/transactions/transfer-rekening-staging', {
    method: 'POST', headers: hdr('owner'),
    body: JSON.stringify({ requestId: 'acc-trf-01', nominal: 25000, tanggal: '2026-11-19', rekeningAsal: '1102 Bank BCA', rekeningTujuan: '1103 Mandiri Saving' }),
  });
  assert.equal(trfRes.status, 200);

  // 8) Penutupan periode oleh Owner di Worker A -> pembayaran berikutnya di Worker B ditolak 409
  const kunciRes = await fetch(a + '/kunci-periode', {
    method: 'POST', headers: hdr('owner'), body: JSON.stringify({ dari: '2026-11-19', sampai: '2026-11-19' }),
  });
  assert.equal(kunciRes.status, 200);
  const tolakTutup = await fetch(b + '/transactions/transfer-rekening-staging', {
    method: 'POST', headers: hdr('owner'),
    body: JSON.stringify({ requestId: 'acc-trf-locked', nominal: 5000, tanggal: '2026-11-19', rekeningAsal: '1102 Bank BCA', rekeningTujuan: '1103 Mandiri Saving' }),
  });
  assert.equal(tolakTutup.status, 409);

  // 9) Bandingkan stok, piutang, kas, dan jurnal sebelum vs sesudah
  const sesudah = await snapshotPg(db);
  const stokAkhir = sesudah.erp_products.find((p) => p.id === 'PP-16').stok;
  const piutangAkhir = sesudah.erp_invoices.find((i) => i.id === 'INV-ACC-01').sisa;
  assert.equal(stokAkhir, 900);
  assert.equal(piutangAkhir, 0);
  const kasTrans = sesudah.erp_records.filter((r) => r.collection === 'transactions').map((r) => r.data);
  const saldoKas = {};
  for (const tRow of kasTrans) {
    const masuk = tRow.tipe === 'MASUK' || tRow.type === 'in';
    saldoKas[tRow.rekening] = (saldoKas[tRow.rekening] || 0) + (masuk ? Number(tRow.nominal) : -Number(tRow.nominal));
  }
  assert.equal(saldoKas['1102 Bank BCA'], 85000);
  assert.equal(saldoKas['1103 Mandiri Saving'], 25000);
  assert.equal(sesudah.erp_jurnal.length, 3);
  assert.ok(sesudah.erp_jurnal.some((j) => j.debit_akun === '1102 Bank BCA' && j.kredit_akun === '1200 Piutang Usaha' && j.nominal === 150000));
  assert.ok(sesudah.erp_jurnal.some((j) => j.debit_akun === '2100 Hutang Usaha' && j.kredit_akun === '1102 Bank BCA' && j.nominal === 40000));
  assert.ok(sesudah.erp_jurnal.some((j) => j.debit_akun === '1103 Mandiri Saving' && j.kredit_akun === '1102 Bank BCA' && j.nominal === 25000));

  // 10) Batch 5: Backup penuh JSONB + seluruh mirror relasional & restore ke database sintetis terpisah
  const dumpFile = path.join(folder, 'backup-lengkap.json');
  writeFileSync(dumpFile, JSON.stringify(sesudah));
  const backupDibaca = JSON.parse(require('node:fs').readFileSync(dumpFile, 'utf8'));

  await db.query('CREATE DATABASE uji_pulih_lengkap');
  const dipulihkan = await pulihkanLengkapKeDb(server, 'uji_pulih_lengkap', backupDibaca);
  assert.deepEqual(dipulihkan, sesudah);
  assert.ok(dipulihkan.erp_records.some((r) => r.collection === 'mutasiPembayaran'));
  assert.ok(dipulihkan.erp_records.some((r) => r.collection === 'payments'));
  assert.ok(dipulihkan.erp_records.some((r) => r.collection === 'suratJalan' && r.data.status === 'DITERIMA'));
  assert.equal(dipulihkan.erp_jurnal.length, sesudah.erp_jurnal.length);
  assert.equal(dipulihkan.erp_products.length, sesudah.erp_products.length);
  assert.equal(dipulihkan.erp_invoices.length, sesudah.erp_invoices.length);

  const bytes = Buffer.from('%PDF-1.4\nBukti transfer sintetis untuk latihan pemulihan.\n%%EOF');
  const sha = createHash('sha256').update(bytes).digest('hex');
  const unggah = await fetch(a + '/bukti-kas', {
    method: 'POST',
    headers: { ...roles.admin.headers, 'Content-Type': 'application/octet-stream' },
    body: bytes,
  });
  assert.equal(unggah.status, 201);
  assert.equal((await unggah.json()).id, sha);
  const baca = await fetch(b + '/bukti-kas/' + sha, { headers: roles.admin.headers });
  assert.equal(baca.status, 200);
  assert.deepEqual(Buffer.from(await baca.arrayBuffer()), bytes);
  assert.equal((await fetch(b + '/bukti-kas/' + sha, { headers: roles.operator.headers })).status, 403);
  const payloadStruk = JSON.stringify({
    requestId: 'acc-bukti-kas',
    rekening: '1102 Bank BCA',
    items: [{ nominal: 12000, tanggal: '2026-11-20', arah: 'KELUAR', kategori: 'Biaya operasional',
      keterangan: 'Bukti audit', buktiPath: `bukti-vps:${sha}`, referensi: 'ACC-BUKTI-001' }],
  });
  const kirimStruk = (origin) => fetch(origin + '/transactions/batch-struk-staging', {
    method: 'POST', headers: hdr('admin'), body: payloadStruk,
  });
  const pertama = await kirimStruk(a);
  assert.equal(pertama.status, 201, await pertama.clone().text());
  const diterima = (await pertama.json()).data;
  const ulang = await kirimStruk(b);
  assert.equal(ulang.status, 201);
  assert.deepEqual((await ulang.json()).data.transactionIds, diterima.transactionIds);
  const setelahStruk = await snapshotPg(db);
  assert.equal(setelahStruk.erp_jurnal.length, sesudah.erp_jurnal.length + 1);
  assert.equal(setelahStruk.erp_records.filter((r) => r.collection === 'transactions').length,
    sesudah.erp_records.filter((r) => r.collection === 'transactions').length + 1);

  const pgTools = process.env.INDOPACK_PG_TOOLS;
  let arsipNative = false;
  if (pgTools) {
    const archive = path.join(folder, 'backup-indopack.dump');
    const jalanPg = (nama, argumen) => {
      const result = spawnSync(path.join(pgTools, `${nama}.exe`), argumen, {
        env: { ...process.env, PGPASSWORD: password },
        encoding: 'utf8',
        timeout: 30000,
      });
      assert.equal(result.status, 0, result.error?.message || result.stderr);
    };
    const host = ['--host=127.0.0.1', `--port=${port}`, '--username=staging', '--no-password'];
    const sebelumDump = await snapshotPg(db);
    jalanPg('pg_dump', [...host, '--format=custom', `--file=${archive}`, 'indopack_histori_staging']);
    const backupBukti = path.join(folder, 'backup-bukti');
    cpSync(bukti, backupBukti, { recursive: true });
    await db.query('CREATE DATABASE uji_pulih_native');
    jalanPg('pg_restore', [...host, '--exit-on-error', '--single-transaction', '--dbname=uji_pulih_native', archive]);
    const restored = new Client({ connectionString: server + '/uji_pulih_native' });
    await restored.connect();
    try {
      assert.deepEqual(await snapshotPg(restored), sebelumDump);
      const result = await restored.query("SELECT data FROM erp_records WHERE collection='transactions' AND id=$1",
        [diterima.transactionIds[0]]);
      const ref = result.rows[0].data.buktiPath;
      assert.equal(ref, `bukti-vps:${sha}`);
      const buktiPulih = path.join(folder, 'pulih-bukti');
      cpSync(backupBukti, buktiPulih, { recursive: true });
      assert.equal(createHash('sha256').update(readFileSync(path.join(buktiPulih, sha))).digest('hex'), sha);
    } finally {
      await restored.end();
    }
    arsipNative = true;
  }

  // 11) Latihan rollback: simulasikan penulisan salah pasca-cutover lalu pulihkan dari backup ke uji_rollback_drill
  await db.query("INSERT INTO erp_records (collection,id,data) VALUES ('invoices','INV-RUSAK-CUTOVER','{\"id\":\"INV-RUSAK-CUTOVER\"}'::jsonb)");
  await db.query('CREATE DATABASE uji_rollback_drill');
  const hasilRollback = await pulihkanLengkapKeDb(server, 'uji_rollback_drill', backupDibaca);
  assert.ok(!hasilRollback.erp_records.some((r) => r.id === 'INV-RUSAK-CUTOVER'));
  assert.deepEqual(hasilRollback, sesudah);

  // Simpan bukti terstruktur hasil uji penerimaan & restore sintetis
  mkdirSync(path.resolve('reports'), { recursive: true });
  writeFileSync(
    path.resolve('reports/BUKTI_PENERIMAAN_PULIH_STAGING_2026-11-19.json'),
    JSON.stringify({
      tanggal: '2026-11-19',
      mode: 'loopback-sintetis',
      workerPids: [workerA.pid, workerB.pid],
      sebelum: { stokPP16: stokAwal, piutangInvAcc01: piutangAwal, jumlahJurnal: sebelum.erp_jurnal.length },
      sesudah: { stokPP16: stokAkhir, piutangInvAcc01: piutangAkhir, saldoKas, jumlahJurnal: sesudah.erp_jurnal.length },
      verifikasiBackupRestore: {
        arsipNativeDanBuktiPulih: arsipNative,
        metode: 'snapshot-transaksional-lengkap-jsonb-dan-mirror-relasional',
        databasePulih: 'uji_pulih_lengkap',
        databaseRollbackDrill: 'uji_rollback_drill',
        jsonbCocok: true,
        mirrorRelasionalCocok: true,
        rollbackBersihDariInvRusak: true,
      },
    }, null, 2),
  );
});
