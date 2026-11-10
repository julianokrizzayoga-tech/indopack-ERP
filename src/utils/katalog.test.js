// Test edge cache dan limit pada API storefront (products & brands)
import test from "node:test";
import assert from "node:assert/strict";
import productsHandler from "../../api/products.js";
import brandsHandler from "../../api/brands.js";

function resPalsu() {
  const r = { kode: 0, isi: null, header: {} };
  r.setHeader = (k, v) => { r.header[k] = v; };
  r.status = (k) => { r.kode = k; return r; };
  r.json = (o) => { r.isi = o; return r; };
  r.end = () => r;
  return r;
}

test("products API: menyetel Cache-Control public s-maxage untuk pengunjung dan mendukung limit", async () => {
  const res = resPalsu();
  await productsHandler({ method: "GET", query: { limit: "1" } }, res);
  assert.equal(res.kode, 200);
  assert.equal(res.header["Cache-Control"], "public, s-maxage=300, stale-while-revalidate=600");
  assert.equal(Array.isArray(res.isi.data), true);
  assert.ok(res.isi.data.length <= 1);
});

test("brands API: menyetel Cache-Control public s-maxage untuk pengunjung dan mendukung limit", async () => {
  const res = resPalsu();
  await brandsHandler({ method: "GET", query: { limit: "1" } }, res);
  assert.equal(res.kode, 200);
  assert.equal(res.header["Cache-Control"], "public, s-maxage=300, stale-while-revalidate=600");
  assert.equal(Array.isArray(res.isi.data), true);
  assert.ok(res.isi.data.length <= 1);
});
