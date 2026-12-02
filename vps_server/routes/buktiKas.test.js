import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readdir, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import express from 'express';
import buktiKas from './buktiKas.js';

test('bukti dummy privat dapat diunggah ulang dan dibaca Owner/Admin', async () => {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'indopack-bukti-test-'));
  const sebelumnya = process.env.BUKTI_KAS_DIR;
  process.env.BUKTI_KAS_DIR = dir;
  const app = express();
  // Identitas sintetis khusus pengujian; deployment memasang verifyFirebaseAuth.
  app.use('/bukti-kas', (req, res, next) => {
    if (!req.headers.authorization) return res.status(401).end();
    if (!['owner', 'admin'].includes(req.headers.authorization)) return res.status(403).end();
    next();
  }, buktiKas);
  const server = app.listen(0, '127.0.0.1');
  try {
    await new Promise((resolve, reject) => server.once('listening', resolve).once('error', reject));
    const url = 'http://127.0.0.1:' + server.address().port + '/bukti-kas';
    const dummy = Buffer.from('%PDF-1.4\n% data uji lokal');
    async function upload(bytes) {
      return fetch(url, {
        method: 'POST',
        headers: { authorization: 'admin', 'Content-Type': 'application/octet-stream' },
        body: bytes,
      });
    }
    assert.equal((await upload(Buffer.from('bukan dokumen'))).status, 415);
    const pertama = await upload(dummy);
    assert.equal(pertama.status, 201);
    const { id } = await pertama.json();
    assert.deepEqual(await (await upload(dummy)).json(), { id });
    assert.deepEqual(await readdir(dir), [id]);
    assert.equal((await fetch(url + '/' + id)).status, 401);
    assert.equal((await fetch(url + '/' + id, { headers: { authorization: 'operator' } })).status, 403);
    const bukti = await fetch(url + '/' + id, { headers: { authorization: 'owner' } });
    assert.equal(bukti.status, 200);
    assert.match(bukti.headers.get('content-type'), /^application\/pdf/);
    assert.equal(bukti.headers.get('cache-control'), 'private, no-store');
    assert.deepEqual(Buffer.from(await bukti.arrayBuffer()), dummy);
  } finally {
    await new Promise(resolve => server.close(resolve));
    await rm(dir, { recursive: true, force: true });
    if (sebelumnya === undefined) delete process.env.BUKTI_KAS_DIR;
    else process.env.BUKTI_KAS_DIR = sebelumnya;
  }
});

