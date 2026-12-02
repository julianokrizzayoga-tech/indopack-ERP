// Jalankan hanya pada Firestore Emulator lokal dengan project demo.
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { before, after, test } = require('node:test');
const sdk = require('node:module').createRequire(resolve('build/staging-sdk/package.json'));
const { initializeTestEnvironment, assertSucceeds, assertFails } = sdk('@firebase/rules-unit-testing');
const { doc, getDoc, setDoc, updateDoc } = sdk('firebase/firestore');

let env;
let owner;
let admin;
let operator;
let publik;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-indopack-audit',
    firestore: {
      host: '127.0.0.1',
      port: Number(process.env.INDOPACK_FIRESTORE_TEST_PORT ?? 8787),
      rules: readFileSync('firebase/firestore.rules', 'utf8'),
    },
  });
  function akun(uid, email) {
    return env.authenticatedContext(uid, { email, email_verified: true }).firestore();
  }
  owner = akun('owner', 'andrisyah484@gmail.com'); // Identitas simulasi emulator.
  admin = akun('admin', 'admin@staging.invalid');
  operator = akun('operator', 'operator@staging.invalid');
  publik = env.unauthenticatedContext().firestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'staf/daftar'), { emails: { 'admin@staging.invalid': 'ADMIN', 'operator@staging.invalid': 'OPERATOR' } });
    await setDoc(doc(db, 'customers/audit'), { bolehTanpaDp: false });
    await setDoc(doc(db, 'invoices/audit'), { totalAkhir: 100000, tanggal: '2026-11-10', statusApproval: 'Disetujui', versi: 1 });
    await setDoc(doc(db, 'karyawan/audit'), { gajiPokok: 100000 });
    await setDoc(doc(db, 'system/tutup_buku'), { tanggalKunci: '2026-10-31' });
  });
});

after(async () => env?.cleanup());

test('publik tidak dapat membaca customer', async () => {
  await assertFails(getDoc(doc(publik, 'customers/audit')));
});

test('Owner dapat mengizinkan customer tanpa DP', async () => {
  await assertSucceeds(updateDoc(doc(owner, 'customers/audit'), { bolehTanpaDp: true }));
});

test('Admin dapat mengubah izin tanpa DP sesuai keputusan owner', async () => {
  await assertSucceeds(setDoc(doc(admin, 'customers/admin-audit'), { bolehTanpaDp: true }));
});

test('Operator tidak dapat memberikan izin tanpa DP atau membaca gaji', async () => {
  await assertFails(setDoc(doc(operator, 'customers/operator-audit'), { bolehTanpaDp: true }));
  await assertFails(getDoc(doc(operator, 'karyawan/audit')));
});

test('Operator produksi tidak dapat membaca nilai invoice', async () => {
  await assertFails(getDoc(doc(operator, 'invoices/audit')));
});

test('periode tertutup menolak transaksi kas baru', async () => {
  await assertFails(setDoc(doc(admin, 'cashflow_transactions/audit'), { tanggal: '2026-10-29', nominal: 100000 }));
});
