// Akses dokumen Firestore storefront/{products,brands} tanpa rahasia di server.
// Baca: publik (aturan Firestore: storefront boleh dibaca siapa saja).
// Tulis: memakai token login Firebase staf dari header Authorization; aturan Firestore isStaff() yang memeriksa.
const BASE = "https://firestore.googleapis.com/v1/projects/indopack-lestari/databases/(default)/documents/storefront";

export function bearer(req) {
  const h = req.headers?.authorization || req.headers?.Authorization || "";
  const m = /^Bearer\s+(.+)$/i.exec(String(h));
  return m ? m[1].trim() : null;
}

export async function bacaDokumen(nama) {
  const res = await fetch(`${BASE}/${nama}`);
  if (!res.ok) return null;
  const doc = await res.json();
  const raw = doc?.fields?.itemsJson?.stringValue;
  if (!raw) return null;
  const list = JSON.parse(raw);
  return Array.isArray(list) ? list : null;
}

export async function simpanDokumen(nama, items, idToken) {
  const res = await fetch(`${BASE}/${nama}?updateMask.fieldPaths=itemsJson&updateMask.fieldPaths=updatedAt`, {
    method: "PATCH",
    headers: { Authorization: `Bearer ${idToken}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      fields: {
        itemsJson: { stringValue: JSON.stringify(items) },
        updatedAt: { integerValue: String(Date.now()) },
      },
    }),
  });
  if (!res.ok) {
    const err = new Error(res.status === 401 || res.status === 403 ? "Akses ditolak: login sebagai staf Indopack" : `Gagal menyimpan (${res.status})`);
    err.status = res.status === 401 || res.status === 403 ? 403 : 502;
    throw err;
  }
}
