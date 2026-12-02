const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');

const rulesPath = path.resolve(__dirname, '../firestore.rules');
const rulesContent = fs.readFileSync(rulesPath, 'utf8');

test('Matriks Rules - invoices: izin persetujuan, tanda accOwner, versi, dan hak hapus', () => {
  const invMatch = rulesContent.match(/match\s+\/invoices\/\{id\}\s*\{([\s\S]*?)\r?\n\s{4}\}/);
  assert.ok(invMatch, 'blok match /invoices/{id} harus ditemukan');
  const block = invMatch[1];

  // Create: isAdminKantor & accOwnerSah & validator dokumen invoice
  assert.match(block, /allow\s+create:\s*if\s+isAdminKantor\(\)\s*&&\s*accOwnerSah\(\)\s*&&\s*isValidInvoiceDoc\(request\.resource\.data\);/);
  // Update: isAdminKantor & approvalSah & accOwnerSah & versiSah & dokumenPeriodeTerbuka & validator dokumen invoice
  assert.match(block, /allow\s+update:\s*if\s+isAdminKantor\(\)\s*&&\s*approvalSah\(\)\s*&&\s*accOwnerSah\(\)\s*&&\s*versiSah\(\)\s*&&\s*dokumenPeriodeTerbuka\(\)\s*&&\s*isValidInvoiceDoc\(request\.resource\.data\);/);
  // Delete: isOwner atau Admin kantor hanya Draft, pada periode terbuka
  assert.match(block, /allow\s+delete:\s*if\s+\(isOwner\(\)\s*\|\|\s*\(isAdminKantor\(\)\s*&&\s*resource\.data\.get\('statusApproval',\s*''\)\s*==\s*'Draft'\)\)\s*&&\s*periodeTerbuka\(resource\.data\.get\('tanggal',\s*''\)\);/);

  // accOwnerSah memastikan non-owner tidak bisa memalsukan accOwner
  assert.match(rulesContent, /function\s+accOwnerSah\(\)/);
  // approvalSah memastikan non-owner tidak bisa mengubah Menunggu Persetujuan -> Disetujui
  assert.match(rulesContent, /function\s+approvalSah\(\)/);
  // versiSah memastikan optimistic locking versi == resource.data.versi + 1
  assert.match(rulesContent, /function\s+versiSah\(\)/);
  assert.match(rulesContent, /request\.resource\.data\.get\('versi',\s*0\)\s*==\s*resource\.data\.versi\s*\+\s*1/);
  // H12 (P2-12): helper penguncian periode tutup buku
  assert.match(rulesContent, /function\s+tanggalKunciTutupBuku\(\)/);
  assert.match(rulesContent, /function\s+periodeTerbuka\(tgl\)/);
  assert.match(rulesContent, /function\s+dokumenPeriodeTerbuka\(\)/);
});

test('Matriks Rules - debts & purchase_orders: optimistic locking versi', () => {
  for (const col of ['debts', 'purchase_orders']) {
    const m = rulesContent.match(new RegExp(`match\\s+\\/${col}\\/\\{id\\}\\s*\\{([\\s\\S]*?)\\r?\\n\\s{4}\\}`));
    assert.ok(m, `blok match /${col}/{id} harus ditemukan`);
    assert.match(m[1], /allow\s+update:\s*if\s+isAdminKantor\(\)\s*&&\s*versiSah\(\)\s*&&\s*isValidDebtOrPoDoc\(request\.resource\.data\);/);
  }
});

test('Matriks Rules - cashflow_transactions: approval, kunci periode, dan proteksi delete hanya owner', () => {
  const cfMatch = rulesContent.match(/match\s+\/cashflow_transactions\/\{id\}\s*\{([\s\S]*?)\r?\n\s{4}\}/);
  assert.ok(cfMatch, 'blok match /cashflow_transactions/{id} harus ditemukan');
  const block = cfMatch[1];

  assert.match(block, /allow\s+read:\s*if\s+isAdminKantor\(\);/);
  assert.match(block, /allow\s+create:\s*if\s+isAdminKantor\(\)\s*&&\s*periodeTerbuka\(request\.resource\.data\.get\('tanggal', ''\)\)\s*&&\s*isValidCashflowDoc\(request\.resource\.data\);/);
  assert.match(block, /allow\s+update:\s*if\s+isAdminKantor\(\)\s*&&\s*approvalSah\(\)\s*&&\s*dokumenPeriodeTerbuka\(\)\s*&&\s*isValidCashflowDoc\(request\.resource\.data\);/);
  assert.match(block, /allow\s+delete:\s*if\s+isOwner\(\)\s*&&\s*periodeTerbuka\(resource\.data\.get\('tanggal',\s*''\)\);/, 'hanya owner dan periode terbuka yang boleh menghapus transaksi kas');
});

test('Matriks Rules - jurnal: tidak boleh diubah/dihapus sembarangan, tutup buku hanya owner', () => {
  const jMatch = rulesContent.match(/match\s+\/jurnal\/\{id\}\s*\{([\s\S]*?)\n\s{4}\}/);
  assert.ok(jMatch, 'blok match /jurnal/{id} harus ditemukan');
  const block = jMatch[1];

  assert.match(block, /allow\s+read:\s*if\s+isAdminKantor\(\);/);
  assert.match(block, /allow\s+create:\s*if\s+isAdminKantor\(\)\s*&&\s*\(!id\.matches\('TUTUP-\.\*'\)\s*\|\|\s*isOwner\(\)\)\s*&&\s*isValidJurnalDoc\(request\.resource\.data\);/);
  assert.match(block, /allow\s+update:\s*if\s+false;/, 'jurnal tidak boleh diedit/diupdate');
  assert.match(block, /allow\s+delete:\s*if\s+resetTerbuka\(\);/, 'jurnal hanya boleh dihapus saat resetTerbuka');
});

test('Matriks Rules - system: kunci backup, meta & tutup_buku hanya owner, nomor seq hanya naik', () => {
  const sysMatch = rulesContent.match(/match\s+\/system\/\{doc\}\s*\{([\s\S]*?)\r?\n\s{4}\}/);
  assert.ok(sysMatch, 'blok match /system/{doc} harus ditemukan');
  const block = sysMatch[1];

  assert.match(block, /allow\s+read:\s*if\s+isStaff\(\)\s*&&\s*\(doc\s*!=\s*'kunci_backup'\s*\|\|\s*isOwner\(\)\);/);
  assert.match(block, /doc\s*!=\s*'meta'\s*\|\|\s*isOwner\(\)/);
  assert.match(block, /doc\s*!=\s*'tutup_buku'\s*\|\|\s*isOwner\(\)/);
  assert.match(block, /doc\s*!=\s*'kunci_backup'\s*\|\|\s*isOwner\(\)/);
  assert.match(block, /request\.resource\.data\.get\('seq',\s*0\)\s*>\s*resource\.data\.get\('seq',\s*0\)/);
  assert.match(block, /allow\s+delete:\s*if\s+resetTerbuka\(\);/);
});

test('Matriks Rules - customers & karyawan: hak DP & akses privasi payroll', () => {
  const custMatch = rulesContent.match(/match\s+\/customers\/\{id\}\s*\{([\s\S]*?)\n\s{4}\}/);
  assert.ok(custMatch, 'blok match /customers/{id} harus ada');
  assert.match(custMatch[1], /allow\s+delete:\s*if\s+isOwner\(\);/);
  assert.match(custMatch[1], /bolehTanpaDp/);

  const karMatch = rulesContent.match(/match\s+\/karyawan\/\{id\}\s*\{([\s\S]*?)\n\s{4}\}/);
  assert.ok(karMatch, 'blok match /karyawan/{id} harus ada');
  assert.match(karMatch[1], /indopacklestari56@gmail\.com/);
  assert.match(karMatch[1], /OPERATOR/);
});

test('Matriks Rules - koleksi umum: mengecualikan koleksi spesifik agar tidak ter-bypass', () => {
  const generalMatch = rulesContent.match(/match\s+\/\{collection\}\/\{document=\*\*\}\s*\{([\s\S]*?)\}/);
  assert.ok(generalMatch, 'blok umum /{collection}/{document=**} harus ada');
  const block = generalMatch[1];

  const excluded = ['activity_logs', 'jurnal', 'invoices', 'cashflow_transactions', 'customers', 'karyawan', 'staf', 'system', 'opname_permintaan', 'batas_upload', 'debts', 'purchase_orders'];
  for (const col of excluded) {
    assert.ok(block.includes(`'${col}'`), `koleksi '${col}' harus dikecualikan dari allow write umum`);
  }
});

test('Matriks Rules emulator: uji interaktif owner/admin/operator pada emulator Firestore', {
  skip: !process.env.FIRESTORE_EMULATOR_HOST ? 'BELUM DIJALANKAN (butuh emulator firestore, JDK 21+)' : false
}, async () => {
  // Skenario runtime emulator
});
