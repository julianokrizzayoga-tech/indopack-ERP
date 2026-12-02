const assert = require('node:assert/strict');
const path = require('node:path');
const { createRequire } = require('node:module');

module.exports = async function ujiWebPembayaran(t) {
  const runtime = createRequire(path.resolve('build/vps-smoke/package.json'));
  const express = runtime('express');
  const playwrightPath = process.env.INDOPACK_PLAYWRIGHT || path.join(
    process.env.APPDATA, 'npm/node_modules/@playwright/cli/node_modules/playwright-core',
  );
  const { chromium } = require(playwrightPath);
  const app = express();
  const build = path.resolve('build/staging-auth/web-pembayaran');
  app.use(express.static(build));
  const server = await new Promise((resolve, reject) => {
    const listener = app.listen(5173, '127.0.0.1', () => resolve(listener));
    listener.once('error', reject);
  });
  t.after(() => server.close());
  const browser = await chromium.launch({ channel: 'chrome' });
  t.after(() => browser.close());
  const page = await browser.newPage();
  const galat = [];
  page.on('pageerror', (error) => galat.push(error.message));
  page.on('requestfailed', (request) => {
    const url = new URL(request.url());
    if (url.origin === 'http://127.0.0.1:19099' || url.origin === 'http://127.0.0.1:3001' ||
        url.hostname === 'www.gstatic.com') {
      galat.push(`${url.origin}${url.pathname}: ${request.failure()?.errorText}`);
    }
  });
  await page.route('https://www.gstatic.com/flutter-canvaskit/**', (route) => {
    const nama = new URL(route.request().url()).pathname.match(/\/flutter-canvaskit\/[^/]+\/(.+)$/)?.[1];
    const file = nama && path.resolve(build, 'canvaskit', nama);
    if (!file?.startsWith(path.join(build, 'canvaskit') + path.sep)) return route.abort();
    return route.fulfill({ path: file, headers: { 'access-control-allow-origin': '*' } });
  });
  const me = page.waitForResponse((r) =>
    r.request().method() === 'GET' && r.url() === 'http://127.0.0.1:3001/api/me', { timeout: 45000 });
  const invoice = page.waitForResponse((r) =>
    r.request().method() === 'GET' && r.url() === 'http://127.0.0.1:3001/api/invoices/INV-LAMA/pembayaran-atomik', { timeout: 45000 });
  const [halaman, responMe, responInvoice] = await Promise.all([
    page.goto('http://127.0.0.1:5173', { waitUntil: 'domcontentloaded' }), me, invoice,
  ]).catch((error) => { throw new Error([error.message, ...galat].join('\n'), { cause: error }); });
  assert.equal(halaman.status(), 200);
  assert.equal(responMe.status(), 200);
  assert.equal((await responMe.json()).data.role, 'admin');
  assert.equal(responInvoice.status(), 200);
  assert.equal((await responInvoice.json()).data.invoice.id, 'INV-LAMA');
  await page.locator('flutter-view').waitFor({ timeout: 20000 });
  await page.locator('flt-semantics-placeholder').evaluate((element) => element.click());
  const tombol = page.getByRole('button', { name: /^Invoices\b/ }).first();
  await tombol.waitFor({ state: 'attached', timeout: 15000 });
  await tombol.evaluate((element) => element.click());
  const cari = page.getByRole('textbox').first();
  await cari.waitFor({ state: 'attached', timeout: 10000 });
  try {
    await cari.click();
    await page.keyboard.type('inv-lama');
    const hasil = page.getByRole('button', { name: /INV-LAMA/ }).first();
    await hasil.waitFor({ state: 'attached', timeout: 10000 });
    await page.keyboard.press('Control+A');
    await page.keyboard.type('tidak-ada-8426');
    await hasil.waitFor({ state: 'detached', timeout: 10000 });
    assert.match(await page.locator('body').ariaSnapshot(), /Tidak ada yang cocok|Faktur tidak ditemukan/);
  } catch (error) {
    await page.screenshot({ path: 'build/staging-auth/web-faktur-smoke.png' });
    throw new Error(error.message + '\n' + (await page.locator('body').ariaSnapshot()).slice(0, 2400), { cause: error });
  }
  const lainnya = page.getByRole('button', { name: /^Lainnya\b/i }).first();
  await lainnya.evaluate((element) => element.click());
  const suratJalan = page.getByRole('button', { name: /^Surat jalan\b/i }).first();
  await suratJalan.evaluate((element) => element.click());
  for (const lebar of [1280, 390]) {
    await page.setViewportSize({ width: lebar, height: 850 });
    await page.getByText(/^Siap kirim \(/i).first().waitFor({ state: 'attached' });
    assert.match(await page.locator('body').ariaSnapshot(), /Jalan \(\d+\)[\s\S]*Diterima \(\d+\)/i);
    assert.match(await page.locator('body').ariaSnapshot(), /Rencana muat[\s\S]*Hitung muatan/i);
    await page.screenshot({ path: `build/staging-auth/web-surat-jalan-${lebar}.png` });
  }
  const tabJalan = page.getByRole('button', { name: /^Jalan \([1-9]\d*\)$/i }).first();
  await tabJalan.evaluate((element) => element.click());
  try {
    const terima = page.getByRole('button', { name: /^Diterima$/i }).first();
    await terima.waitFor({ state: 'attached', timeout: 8000 });
    assert.match(await page.locator('body').ariaSnapshot(), /SJ-B2/);
    await terima.evaluate((element) => element.click());
    await page.getByRole('textbox', { name: /Nama penerima/i }).first().waitFor({ state: 'attached', timeout: 8000 });
    await page.screenshot({ path: 'build/staging-auth/web-surat-jalan-penerimaan-390.png' });
  } catch (error) {
    throw new Error(error.message + '\n' + (await page.locator('body').ariaSnapshot()).slice(0, 4000), { cause: error });
  }
  assert.deepEqual(galat, []);
};
