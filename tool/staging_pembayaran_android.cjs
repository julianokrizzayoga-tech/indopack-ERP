const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const path = require('node:path');
const { setTimeout: delay } = require('node:timers/promises');

module.exports = async function ujiApkPembayaran() {
  const sdk = process.env.ANDROID_HOME || path.join(process.env.USERPROFILE, 'AppData', 'Local', 'Android', 'Sdk');
  const adb = path.join(sdk, 'platform-tools', 'adb.exe');
  const serial = 'emulator-5566';
  const panggil = (...args) => spawnSync(adb, ['-s', serial, ...args], {
    encoding: 'utf8', timeout: 45000, windowsHide: true,
  });
  const boot = panggil('shell', 'getprop', 'sys.boot_completed');
  assert.equal(boot.stdout?.trim(), '1', boot.stderr);
  const apk = path.resolve('build/app/outputs/flutter-apk/app-debug.apk');
  const instal = panggil('install', '-r', '--no-streaming', apk);
  assert.equal(instal.status, 0, instal.stderr || instal.stdout);
  const mulai = panggil('shell', 'am', 'start', '-n', 'com.gudangku.admin/com.indopack.gudangku.MainActivity');
  assert.equal(mulai.status, 0, mulai.stderr || mulai.stdout);
  assert.doesNotMatch(mulai.stdout, /Error:/i);
  for (let coba = 0; coba < 15; coba++) {
    const dump = panggil('shell', 'uiautomator', 'dump', '/sdcard/indopack-staging-test.xml');
    if (dump.status === 0) {
      const layar = panggil('exec-out', 'cat', '/sdcard/indopack-staging-test.xml');
      if (/Invoices|Produksi/i.test(layar.stdout ?? '')) return;
    }
    await delay(1000);
  }
  const pid = panggil('shell', 'pidof', 'com.gudangku.admin').stdout?.trim();
  const log = panggil('logcat', '-d', '-t', '3000', ...(pid ? [`--pid=${pid}`] : []), '-s', 'flutter', 'AndroidRuntime');
  throw new Error('APK staging belum merender HomeShell. ' + (log.stdout ?? '').slice(-4200));
};
