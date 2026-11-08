// Token akses Google untuk server website (Vercel) dari kunci service account Firebase.
// Kunci disimpan di env Vercel FIREBASE_SERVICE_ACCOUNT (isi file JSON), tidak pernah ke browser.
// Dengan token ini server boleh menulis prospek, jadi Firestore rules bisa menutup penulisan publik:
// orang yang tahu ID project tidak bisa lagi mengirim prospek palsu langsung ke Firestore.
import { createSign } from "node:crypto";

const SCOPE = "https://www.googleapis.com/auth/datastore";
const TOKEN_URL = "https://oauth2.googleapis.com/token";

/** JWT bertanda tangan RS256 untuk ditukar dengan token akses (cara resmi service account Google). */
export function jwtAkunLayanan(sa, sekarangDetik = Math.floor(Date.now() / 1000)) {
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
  const kepala = b64({ alg: "RS256", typ: "JWT" });
  const isi = b64({ iss: sa.client_email, scope: SCOPE, aud: TOKEN_URL, iat: sekarangDetik, exp: sekarangDetik + 3600 });
  const tanda = createSign("RSA-SHA256").update(`${kepala}.${isi}`).sign(sa.private_key, "base64url");
  return `${kepala}.${isi}.${tanda}`;
}

let simpanan = null;

/** Token akses (disimpan sampai 1 menit sebelum kedaluwarsa). */
export async function tokenAkses(env = process.env, fetchFn = fetch) {
  const raw = env.FIREBASE_SERVICE_ACCOUNT;
  if (!raw) throw new Error("FIREBASE_SERVICE_ACCOUNT belum diatur di Vercel");
  if (simpanan && simpanan.raw === raw && simpanan.sampai > Date.now() + 60000) return simpanan.token;
  const sa = JSON.parse(raw);
  const r = await fetchFn(TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwtAkunLayanan(sa) }).toString(),
  });
  if (!r.ok) throw new Error(`Token Google ditolak (${r.status})`);
  const j = await r.json();
  simpanan = { raw, token: j.access_token, sampai: Date.now() + (j.expires_in || 3600) * 1000 };
  return simpanan.token;
}
