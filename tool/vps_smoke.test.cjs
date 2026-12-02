const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const { cpSync, mkdirSync } = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const { setTimeout: tunggu } = require('node:timers/promises');

test('server lokal mulai dan autentikasi produksi menolak saat tidak dikonfigurasi', async (t) => {
  const folder = path.resolve('build/vps-smoke/server');
  mkdirSync(folder, { recursive: true });
  for (const nama of ['package.json', 'index.js', 'instrument.mjs', 'db', 'middleware', 'routes', 'utils']) {
    cpSync(path.resolve('vps_server', nama), path.join(folder, nama), { recursive: true });
  }

  const port = '18877';
  const env = {
    SystemRoot: process.env.SystemRoot,
    PATH: process.env.PATH,
    TEMP: process.env.TEMP,
    NODE_ENV: 'production',
    REQUIRE_AUTH: 'false',
    HOST: '127.0.0.1',
    PORT: port,
  };
  const server = spawn(process.execPath, ['index.js'], { cwd: folder, env, windowsHide: true });
  t.after(() => server.kill());
  let log = '';
  server.stdout.on('data', (s) => { log += s; });
  server.stderr.on('data', (s) => { log += s; });
  const origin = `http://127.0.0.1:${port}`;
  let health;
  for (let i = 0; i < 80 && server.exitCode === null; i++) {
    try {
      health = await fetch(`${origin}/api/health`, { signal: AbortSignal.timeout(1000) });
      break;
    } catch (error) {
      if (i === 79) throw new Error(log || 'Server tidak dapat dihubungi.', { cause: error });
      await tunggu(250);
    }
  }
  assert.ok(health, log);
  assert.equal(health.status, 200);
  assert.deepEqual((await health.json()).authEnforced, true);
  const respons = await fetch(`${origin}/api/invoices`);
  assert.equal(respons.status, 503);
  const ongkir = await fetch(`${origin}/api/ongkir`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ area: true, q: 'Jakarta' }),
  });
  assert.equal(ongkir.status, 503);
  assert.match((await ongkir.json()).error, /Autentikasi server/);
});
