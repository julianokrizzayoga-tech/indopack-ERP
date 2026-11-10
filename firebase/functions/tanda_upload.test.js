const test = require('node:test');
const assert = require('node:assert/strict');
const { validasiFile, cekBatasUpload, buatSignature } = require('./tanda_upload');

test('validasiFile: format diizinkan jpg, jpeg, png, pdf', () => {
  assert.equal(validasiFile({ filename: 'nota.jpg', sizeBytes: 1024 }).valid, true);
  assert.equal(validasiFile({ filename: 'bukti.png', sizeBytes: 2 * 1024 * 1024 }).valid, true);
  assert.equal(validasiFile({ filename: 'laporan.pdf', sizeBytes: 4 * 1024 * 1024 }).valid, true);
  assert.equal(validasiFile({ filename: 'script.exe', sizeBytes: 100 }).valid, false);
  assert.equal(validasiFile({ filename: 'foto.webp', sizeBytes: 100 }).valid, false);
});

test('validasiFile: batas ukuran 5 MB', () => {
  assert.equal(validasiFile({ filename: 'dok.pdf', sizeBytes: 5 * 1024 * 1024 }).valid, true);
  assert.equal(validasiFile({ filename: 'dok.pdf', sizeBytes: 5 * 1024 * 1024 + 1 }).valid, false);
});

test('cekBatasUpload: reset bila lewat 1 jam', () => {
  const now = 1000000000;
  const res = cekBatasUpload({ count: 60, windowStart: now - 3600001 }, now, 60);
  assert.equal(res.boleh, true);
  assert.equal(res.nextCount, 1);
  assert.equal(res.nextWindowStart, now);
});

test('cekBatasUpload: menolak jika mencapai 60 dalam 1 jam', () => {
  const now = 1000000000;
  const res = cekBatasUpload({ count: 60, windowStart: now - 1800000 }, now, 60);
  assert.equal(res.boleh, false);
  assert.match(res.pesan, /Batas upload 60 file per jam tercapai/);
});

test('cekBatasUpload: menambah hitungan bila di bawah batas', () => {
  const now = 1000000000;
  const res = cekBatasUpload({ count: 10, windowStart: now - 1000 }, now, 60);
  assert.equal(res.boleh, true);
  assert.equal(res.nextCount, 11);
  assert.equal(res.sisa, 49);
});

test('buatSignature: menghasilkan hash SHA-1 yang konsisten dengan parameter berurutan', () => {
  const sig = buatSignature({
    timestamp: 1700000000,
    folder: 'indopack',
    apiSecret: 'secret123',
  });
  // sha1("folder=indopack&timestamp=1700000000secret123")
  const crypto = require('crypto');
  const expected = crypto.createHash('sha1').update('folder=indopack&timestamp=1700000000secret123').digest('hex');
  assert.equal(sig, expected);
});
