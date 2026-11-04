import assert from "node:assert/strict";
import { test } from "node:test";
import { unggahDataUrl, urlKecil } from "./gambar.js";

const FOTO = "https://res.cloudinary.com/kznivbf4/image/upload/v1792997303/etalase/a.jpg";

test("urlKecil menambah transformasi pada foto Cloudinary", () => {
  assert.equal(urlKecil(FOTO, 800), "https://res.cloudinary.com/kznivbf4/image/upload/f_auto,q_auto,c_limit,w_800/v1792997303/etalase/a.jpg");
});

test("urlKecil tidak mengubah selain foto Cloudinary", () => {
  for (const u of ["/assets/cup1.jpeg", "data:image/webp;base64,AAAA", "https://contoh.com/a.jpg", "https://res.cloudinary.com/kznivbf4/raw/upload/v1/b.bin", "", null, undefined]) {
    assert.equal(urlKecil(u, 800), u);
  }
});

test("urlKecil tidak menumpuk transformasi", () => {
  const sekali = urlKecil(FOTO, 800);
  assert.equal(urlKecil(sekali, 400), sekali);
});

test("unggahDataUrl mengirim preset dan folder, lalu mengembalikan alamat", async () => {
  let dikirim;
  const fetchPalsu = async (url, opsi) => {
    dikirim = { url, form: opsi.body };
    return { ok: true, json: async () => ({ secure_url: FOTO }) };
  };
  assert.equal(await unggahDataUrl("data:image/webp;base64,AAAA", fetchPalsu), FOTO);
  assert.equal(dikirim.url, "https://api.cloudinary.com/v1_1/kznivbf4/image/upload");
  assert.equal(dikirim.form.get("upload_preset"), "indopack_upload");
  assert.equal(dikirim.form.get("folder"), "etalase");
});

test("unggahDataUrl melempar error kalau gagal, tidak diam-diam", async () => {
  await assert.rejects(unggahDataUrl("x", async () => ({ ok: false, status: 401 })), /401/);
  await assert.rejects(unggahDataUrl("x", async () => ({ ok: true, json: async () => ({}) })), /alamat/);
});
