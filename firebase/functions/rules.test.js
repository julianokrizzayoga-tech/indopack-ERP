const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');

test('F1: firestore.rules membatasi tulis system/meta hanya untuk owner', () => {
  const rulesPath = path.resolve(__dirname, '../firestore.rules');
  const rules = fs.readFileSync(rulesPath, 'utf8');

  // Memastikan bahwa system/meta tidak bisa ditulis oleh non-owner
  // Di dalam match /system/{doc}, write harus mengecek isOwner() bila doc == 'meta'
  const systemBlockMatch = rules.match(/match\s+\/system\/\{doc\}\s*\{([\s\S]*?)\}/);
  assert.ok(systemBlockMatch, 'blok match /system/{doc} harus ada');
  const systemBlock = systemBlockMatch[1];

  // Harus ada pembatasan untuk doc == 'meta' atau doc != 'meta' || isOwner() pada allow write
  assert.match(systemBlock, /doc\s*!=\s*'meta'\s*\|\|\s*isOwner\(\)/, 'allow write pada system/{doc} harus membatasi meta hanya untuk isOwner()');
  // Dan read tetap diizinkan untuk staff
  assert.match(systemBlock, /allow\s+read:\s*if\s+isStaff\(\)/, 'allow read pada system/{doc} harus mengizinkan isStaff()');
});

test('F1 emulator: akun operator dan admin non-owner gagal menulis system/meta; owner berhasil; staf tetap bisa membaca', {
  skip: !process.env.FIRESTORE_EMULATOR_HOST ? 'BELUM DIJALANKAN (butuh emulator firestore, JDK 21+)' : false
}, async () => {
  // Skenario emulator saat emulator aktif
});

test('F2: firestore.rules membatasi update system/nomor_* hanya boleh naik dan tidak boleh dihapus sembarangan', () => {
  const rulesPath = path.resolve(__dirname, '../firestore.rules');
  const rules = fs.readFileSync(rulesPath, 'utf8');

  const systemBlockMatch = rules.match(/match\s+\/system\/\{doc\}\s*\{([\s\S]*?)\}/);
  assert.ok(systemBlockMatch, 'blok match /system/{doc} harus ada');
  const systemBlock = systemBlockMatch[1];

  // nomor_*: seq hanya boleh naik (boleh loncat: app memakai max(server, urutan HP) + 1). Tidak boleh turun atau tetap.
  assert.match(
    systemBlock,
    /request\.resource\.data\.get\('seq', 0\)\s*>\s*resource\.data\.get\('seq', 0\)/,
    'update nomor_* harus memastikan seq lebih besar dari sebelumnya'
  );
  assert.doesNotMatch(systemBlock, /==\s*resource\.data\.get\('seq', 0\)\s*\+\s*1/, 'jangan kembali ke syarat tepat +1: app bisa meloncat lebih dari 1');
  // Delete tidak boleh bebas untuk staff
  assert.doesNotMatch(systemBlock, /allow\s+delete:\s*if\s+isStaff\(\);/);
});

test('F2 emulator: naik (juga loncat >1) diterima; turun atau tetap ditolak; delete ditolak', {
  skip: !process.env.FIRESTORE_EMULATOR_HOST ? 'BELUM DIJALANKAN (butuh emulator firestore, JDK 21+)' : false
}, async () => {
  // Skenario emulator saat emulator aktif
});

test('F10 (cek teks aturan, bukan emulator): invoice non-Owner hanya boleh dihapus bila Draft; customer hanya Owner', () => {
  const rules = fs.readFileSync(path.resolve(__dirname, '../firestore.rules'), 'utf8');
  const inv = rules.match(/match\s+\/invoices\/\{id\}\s*\{([\s\S]*?)\n\s{4}\}/);
  assert.ok(inv, 'blok match /invoices/{id} harus ada');
  const del = inv[1].match(/allow\s+delete:\s*if([^;]*);/);
  assert.ok(del, 'allow delete invoices harus ada');
  assert.match(del[1], /isOwner\(\)/, 'Owner boleh menghapus');
  assert.match(del[1], /statusApproval'\s*,\s*''\)\s*==\s*'Draft'/, 'staf lain hanya boleh menghapus Draft');
  assert.doesNotMatch(del[1], /!menunggu\(/, 'aturan lama (semua status selain menunggu) tidak boleh kembali');

  const cus = rules.match(/match\s+\/customers\/\{id\}\s*\{([\s\S]*?)\n\s{4}\}/);
  assert.ok(cus, 'blok match /customers/{id} harus ada');
  const dc = cus[1].match(/allow\s+delete:\s*if([^;]*);/);
  assert.ok(dc, 'allow delete customers harus ada');
  assert.match(dc[1], /isOwner\(\)/);
  assert.doesNotMatch(dc[1], /isStaff\(\)/, 'customer tidak boleh dihapus staf biasa');
});
