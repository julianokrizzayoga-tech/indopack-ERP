// Form pesanan menulis prospek dengan token service account (bukan tulisan publik ke Firestore).
import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync, createVerify } from "node:crypto";
import { jwtAkunLayanan, tokenAkses } from "../../api/_googleAuth.js";
import handler, { cekRateLimitIp, resetRateLimitUntukUji, verifikasiTurnstile } from "../../api/orders.js";

const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
const sa = { client_email: "web@indopack-lestari.iam.gserviceaccount.com", private_key: privateKey.export({ type: "pkcs8", format: "pem" }) };

function resPalsu() {
  const r = { kode: 0, isi: null, header: {} };
  r.setHeader = (k, v) => { r.header[k] = v; };
  r.status = (k) => { r.kode = k; return r; };
  r.json = (o) => { r.isi = o; return r; };
  r.end = () => r;
  return r;
}

test("JWT service account bertanda tangan RS256 dan berisi scope datastore", () => {
  const jwt = jwtAkunLayanan(sa, 1000);
  const [kepala, isi, tanda] = jwt.split(".");
  const ok = createVerify("RSA-SHA256").update(`${kepala}.${isi}`).verify(publicKey, tanda, "base64url");
  assert.equal(ok, true);
  const klaim = JSON.parse(Buffer.from(isi, "base64url").toString());
  assert.equal(klaim.iss, sa.client_email);
  assert.equal(klaim.scope, "https://www.googleapis.com/auth/datastore");
  assert.equal(klaim.exp, 4600);
});

test("tokenAkses gagal jelas kalau env belum diatur", async () => {
  await assert.rejects(tokenAkses({}), /FIREBASE_SERVICE_ACCOUNT/);
});

test("form pesanan menulis prospek dengan Authorization Bearer dari service account", async () => {
  const panggilan = [];
  const fetchAsli = globalThis.fetch;
  process.env.FIREBASE_SERVICE_ACCOUNT = JSON.stringify(sa);
  globalThis.fetch = async (url, opsi) => {
    panggilan.push({ url, opsi });
    if (String(url).includes("oauth2.googleapis.com")) return { ok: true, json: async () => ({ access_token: "TOKEN-UJI", expires_in: 3600 }) };
    return { ok: true, json: async () => ({ name: "projects/x/databases/(default)/documents/prospek/ABC" }) };
  };
  try {
    const res = resPalsu();
    await handler({ method: "POST", body: { nama: "Kopi Senja", quantity: 1000, cupSize: "16 oz" } }, res);
    assert.equal(res.kode, 201);
    assert.equal(res.isi.orderId, "ABC");
    const tulis = panggilan.find((p) => String(p.url).includes("/documents/prospek"));
    assert.equal(tulis.opsi.headers.Authorization, "Bearer TOKEN-UJI");
    assert.equal(JSON.parse(tulis.opsi.body).fields.sumber.stringValue, "Website");
  } finally {
    globalThis.fetch = fetchAsli;
    delete process.env.FIREBASE_SERVICE_ACCOUNT;
    resetRateLimitUntukUji();
  }
});

test("rate limit per IP: menolak pesanan ke-6 dalam 10 menit", () => {
  resetRateLimitUntukUji();
  const ip = "192.168.1.10";
  const now = 1000000;
  for (let i = 0; i < 5; i++) {
    assert.equal(cekRateLimitIp(ip, now).boleh, true);
  }
  const ditolak = cekRateLimitIp(ip, now);
  assert.equal(ditolak.boleh, false);
  assert.match(ditolak.pesan, /Batas pengiriman pesanan tercapai/);

  // Setelah lewat 10 menit (600.000 ms), IP boleh mengirim lagi
  assert.equal(cekRateLimitIp(ip, now + 600001).boleh, true);
  resetRateLimitUntukUji();
});

test("verifikasi Turnstile di server toko: menolak jika secret aktif tapi tanpa token", async () => {
  const hasil = await verifikasiTurnstile(null, "1.2.3.4", "secret_key_uji");
  assert.equal(hasil.success, false);
  assert.match(hasil.error, /Turnstile/);
});

test("verifikasi Turnstile di server toko: memverifikasi ke siteverify Cloudflare", async () => {
  const fetchAsli = globalThis.fetch;
  let dipanggilUrl = "";
  globalThis.fetch = async (url, opsi) => {
    dipanggilUrl = url;
    return {
      json: async () => ({ success: true }),
    };
  };
  try {
    const hasil = await verifikasiTurnstile("token_valid", "1.2.3.4", "secret_key_uji");
    assert.equal(hasil.success, true);
    assert.match(dipanggilUrl, /challenges\.cloudflare\.com\/turnstile\/v0\/siteverify/);
  } finally {
    globalThis.fetch = fetchAsli;
  }
});
