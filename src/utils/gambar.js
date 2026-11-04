// Foto katalog disimpan di Cloudinary (sama dengan app), bukan base64 di dokumen Firestore yang dibatasi 1 MB.
const CLOUD_NAME = "kznivbf4";
const UPLOAD_PRESET = "indopack_upload"; // preset unsigned, sama dengan app; bukan rahasia
const UPLOAD_URL = `https://api.cloudinary.com/v1_1/${CLOUD_NAME}/image/upload`;

/** Unggah gambar (data URL) dan kembalikan alamat HTTPS-nya. Gagal = error, supaya tidak diam-diam jatuh ke base64. */
export async function unggahDataUrl(dataUrl, fetchFn = fetch) {
  const form = new FormData();
  form.append("file", dataUrl);
  form.append("upload_preset", UPLOAD_PRESET);
  form.append("folder", "etalase");
  const res = await fetchFn(UPLOAD_URL, { method: "POST", body: form });
  if (!res.ok) throw new Error(`Upload foto gagal (${res.status})`);
  const data = await res.json();
  if (!data.secure_url) throw new Error("Upload foto gagal: alamat foto tidak diterima");
  return data.secure_url;
}

/** Versi kecil dari Cloudinary untuk ditampilkan. Selain foto Cloudinary (aset web, data URL lama) dikembalikan apa adanya. */
export function urlKecil(url, lebar) {
  if (typeof url !== "string" || !url.startsWith("https://res.cloudinary.com/")) return url;
  const penanda = "/image/upload/";
  const i = url.indexOf(penanda);
  if (i < 0) return url;
  const sisa = url.slice(i + penanda.length);
  if (/^[a-z]+_[^/]*\//.test(sisa)) return url; // sudah bertransformasi
  return `${url.slice(0, i + penanda.length)}f_auto,q_auto,c_limit,w_${lebar}/${sisa}`;
}
