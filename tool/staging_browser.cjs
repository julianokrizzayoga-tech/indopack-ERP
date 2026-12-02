// Smoke test hasil build staging lokal memakai Playwright CLI yang sudah terpasang.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const playwrightPath = process.env.INDOPACK_PLAYWRIGHT || path.join(
  process.env.APPDATA, 'npm/node_modules/@playwright/cli/node_modules/playwright-core',
);
const { chromium } = require(playwrightPath);
process.env.PW_TEST_SCREENSHOT_NO_FONTS_READY = '1';

const root = path.resolve('build/staging-web');
const origin = 'http://audit.test';

async function sajikanLokal(route) {
  const url = new URL(route.request().url());
  let nama = decodeURIComponent(url.pathname);
  if (url.origin !== origin) {
    const aset = url.hostname === 'www.gstatic.com' && nama.match(/^\/flutter-canvaskit\/[^/]+\/(.+)$/);
    if (!aset) return route.abort();
    nama = `/canvaskit/${aset[1]}`;
  }
  if (nama === '/') nama = '/index.html';
  const file = path.resolve(root, `.${nama}`);
  if (!file.startsWith(root + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) {
    return route.fulfill({ status: 404, body: '' });
  }
  return route.fulfill({ path: file, headers: { 'access-control-allow-origin': '*' } });
}

async function cekPeran(browser, peran, lebar) {
  const page = await browser.newPage({ viewport: { width: lebar, height: 900 } });
  const galat = [];
  page.on('pageerror', (error) => galat.push(error.message));
  try {
    await page.route('**/*', sajikanLokal);
    const response = await page.goto(`${origin}/?peran=${peran}`);
    assert.equal(response.status(), 200);
    await page.locator('flutter-view').waitFor({ timeout: 25000 });
    await page.locator('flt-semantics-placeholder').evaluate((element) => element.click());
    const tombol = (nama) => page.getByRole('button', { name: new RegExp(`^${nama}\\b`) }).first();
    await tombol(peran === 'operator' ? 'Jadwal' : 'Produksi').waitFor({ state: 'attached', timeout: 15000 });
    const invoices = tombol('Invoices');
    if (peran === 'operator') {
      assert.equal(await invoices.count(), 0);
      await tombol('Jadwal').evaluate((element) => element.click());
    } else {
      await invoices.evaluate((element) => element.click());
      await page.getByRole('textbox').first().waitFor({ state: 'attached', timeout: 15000 });
      await page.getByRole('button', { name: /Lainnya Tab/ }).evaluate((element) => element.click());
      await tombol('Laporan').evaluate((element) => element.click());
      await tombol('Kembali').waitFor({ state: 'attached', timeout: 15000 });
    }
    await page.screenshot({ path: `build/staging-${peran}-${lebar}.png` });
    assert.deepEqual(galat, []);
    console.log(`${peran} ${lebar}px lulus`);
  } catch (error) {
    console.error(peran, 'galat browser', galat);
    console.error((await page.locator('body').ariaSnapshot()).slice(0, 3000));
    await page.screenshot({ path: `build/staging-${peran}-gagal.png`, timeout: 5000 }).catch((e) => console.error(e.message));
    throw error;
  } finally {
    await page.close();
  }
}

(async () => {
  const browser = await chromium.launch({ channel: 'chrome' });
  try {
    for (const [peran, lebar] of [['owner', 1440], ['admin', 1024], ['operator', 360]]) {
      await cekPeran(browser, peran, lebar);
    }
  } finally {
    await browser.close();
  }
})().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
