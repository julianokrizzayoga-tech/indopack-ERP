// API Client for connecting IndoPack Store to backend API
const getApiBase = () => {
  const envUrl = import.meta.env.VITE_API_BASE_URL;
  if (!envUrl || (typeof window !== "undefined" && window.location.hostname !== "localhost" && envUrl.includes("localhost"))) {
    return "/api";
  }
  return envUrl;
};

export const getApiBaseUrl = getApiBase;

const CLEAN_CACHE_EPOCH = "2026-11-24-clean-v2";
const LEGACY_CACHE_KEYS = [
  "indopack_custom_products",
  "indopack_custom_brands",
  "indopack_bank_accounts",
  "indopack_primary_bank",
  "indopack_bom_recipes_v2",
  "indopack_suppliers",
  "indopack_b2b_letters",
  "indopack_invoices",
  "indopack_purchase_orders",
];

/**
 * Purges stale dummy localStorage entries once per browser epoch so server SSOT empty state holds cleanly.
 */
export function ensureCleanLocalCache() {
  try {
    if (typeof window === "undefined" || !window.localStorage) return false;
    if (window.localStorage.getItem("indopack_clean_epoch") === CLEAN_CACHE_EPOCH) return false;
    for (const k of LEGACY_CACHE_KEYS) {
      window.localStorage.removeItem(k);
    }
    window.localStorage.setItem("indopack_clean_epoch", CLEAN_CACHE_EPOCH);
    return true;
  } catch {
    return false;
  }
}

const API_BASE = getApiBase();
const FIREBASE_API_KEY = "AIzaSyA5HigEj9SkPh5XFxE133X76Z5y0sWjAD8";
const FIRESTORE_BASE = "https://firestore.googleapis.com/v1/projects/indopack-lestari/databases/(default)/documents";

export const OWNER_EMAILS = new Set([
  "andrisyah484@gmail.com",
  "julianokrizzayoga@gmail.com",
  "rafkazrul@gmail.com",
  "dinaardiva@gmail.com",
]);

export const OPERATOR_EMAILS = new Set([
  "indopacklestari56@gmail.com",
]);

function normalizeRoleLabel(rawRole, email = "") {
  const cleanEmail = String(email || "").trim().toLowerCase();
  if (OWNER_EMAILS.has(cleanEmail)) return "Owner";
  if (OPERATOR_EMAILS.has(cleanEmail)) return "Operator";
  const r = String(rawRole || "").trim().toUpperCase();
  if (r === "OWNER") return "Owner";
  if (r === "OPERATOR" || r === "GUDANG" || r === "STAFF") return "Operator";
  if (r === "ADMIN" || r === "SUPER_ADMIN" || r === "AKUNTAN") return "Admin";
  return "Admin";
}

/**
 * Validasi & baca peran (Owner | Admin | Operator) langsung dari dokumen Firestore
 * yang sama dengan APK (`staf/daftar` dan `users/{email}`), ditambah fallback `/api/me`.
 */
export async function resolveFirestoreUserRole(email, idToken) {
  const cleanEmail = String(email || "").trim().toLowerCase();
  if (!cleanEmail) return { email: "", role: "Admin", source: "default" };

  const token = idToken || (await getAdminIdToken());
  const headers = token ? { Authorization: `Bearer ${token}` } : {};

  // 1. Single Source of Truth (SSOT): cek RBAC langsung dari Backend API VPS (`/api/me`)
  if (token) {
    try {
      const meRes = await fetch(`${API_BASE}/me`, {
        headers: { "Content-Type": "application/json", ...headers },
      });
      if (meRes.ok) {
        const meJson = await meRes.json();
        if (meJson?.success && meJson.data?.role) {
          return {
            email: meJson.data.email || cleanEmail,
            role: normalizeRoleLabel(meJson.data.role, cleanEmail),
            source: "api:/me",
          };
        }
      }
    } catch {
      // Lanjut fallback
    }
  }

  if (OWNER_EMAILS.has(cleanEmail)) {
    return { email: cleanEmail, role: "Owner", source: "vps:ownerEmails" };
  }
  if (OPERATOR_EMAILS.has(cleanEmail)) {
    return { email: cleanEmail, role: "Operator", source: "vps:operatorEmails" };
  }

  return {
    email: cleanEmail,
    role: normalizeRoleLabel("ADMIN", cleanEmail),
    source: "firebase-auth-default",
  };
}

/**
 * Sinkronkan daftar staf RBAC dari Web Admin ke dokumen Firestore `staf/daftar` dan `users/{email}`
 * agar akun staf langsung memiliki hak akses yang sama di APK maupun Web Admin.
 */
export async function syncStaffRoleToFirestore(email, roleName) {
  const cleanEmail = String(email || "").trim().toLowerCase();
  if (!cleanEmail) return false;
  const token = await getAdminIdToken();
  if (!token) return false;
  const firestoreRole = String(roleName || "").toUpperCase().includes("OPERATOR")
    ? "OPERATOR"
    : "SUPER_ADMIN";
  const stafMapRole = firestoreRole === "OPERATOR" ? "OPERATOR" : "ADMIN";
  const headers = {
    Authorization: `Bearer ${token}`,
    "Content-Type": "application/json",
  };
  try {
    await fetch(
      `${FIRESTORE_BASE}/users/${encodeURIComponent(cleanEmail)}?updateMask.fieldPaths=email&updateMask.fieldPaths=role&updateMask.fieldPaths=updatedAt`,
      {
        method: "PATCH",
        headers,
        body: JSON.stringify({
          fields: {
            email: { stringValue: cleanEmail },
            role: { stringValue: firestoreRole },
            updatedAt: { integerValue: String(Date.now()) },
          },
        }),
      }
    );
    const curRes = await fetch(`${FIRESTORE_BASE}/staf/daftar`, { headers });
    const existingFields = curRes.ok ? (await curRes.json())?.fields?.emails?.mapValue?.fields || {} : {};
    const nextFields = {
      ...existingFields,
      [cleanEmail]: { stringValue: stafMapRole },
    };
    await fetch(`${FIRESTORE_BASE}/staf/daftar?updateMask.fieldPaths=emails&updateMask.fieldPaths=updatedAt`, {
      method: "PATCH",
      headers,
      body: JSON.stringify({
        fields: {
          emails: { mapValue: { fields: nextFields } },
          updatedAt: { integerValue: String(Date.now()) },
        },
      }),
    });
    return true;
  } catch {
    return false;
  }
}

// Token login staf untuk ubah data. Token Firebase berlaku 1 jam; diperbarui dengan refreshToken.
export async function getAdminIdToken() {
  try {
    const raw = sessionStorage.getItem("indopack_admin_session");
    if (!raw) return null;
    const sess = JSON.parse(raw);
    if (sess.idToken && sess.tokenExpiresAt && Date.now() < sess.tokenExpiresAt - 60000) return sess.idToken;
    if (!sess.refreshToken) return null;
    const res = await fetch(`https://securetoken.googleapis.com/v1/token?key=${FIREBASE_API_KEY}`, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ grant_type: "refresh_token", refresh_token: sess.refreshToken }),
    });
    if (!res.ok) return null;
    const d = await res.json();
    const baru = { ...sess, idToken: d.id_token, refreshToken: d.refresh_token, tokenExpiresAt: Date.now() + (Number(d.expires_in) || 3600) * 1000 };
    sessionStorage.setItem("indopack_admin_session", JSON.stringify(baru));
    localStorage.removeItem("indopack_admin_session");
    return baru.idToken;
  } catch (e) {
    return null;
  }
}

export async function fetchStoreApi(endpoint, options = {}) {
  try {
    const url = `${API_BASE}${endpoint.startsWith('/') ? endpoint : '/' + endpoint}`;
    const token = await getAdminIdToken();
    const res = await fetch(url, {
      cache: 'no-store',
      ...options,
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...options.headers
      },
    });
    
    if (!res.ok) {
      const errBody = await res.json().catch(() => null);
      throw new Error(errBody?.error || errBody?.message || `HTTP ${res.status}: ${res.statusText}`);
    }
    return await res.json();
  } catch (err) {
    console.warn(`[IndoPack Store API] Error fetching ${endpoint}:`, err.message);
    return { success: false, error: err.message };
  }
}

export async function openAuthenticatedPdf(endpoint) {
  const url = `${API_BASE}${endpoint.startsWith('/') ? endpoint : '/' + endpoint}`;
  const token = await getAdminIdToken();
  const res = await fetch(url, {
    headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}) }
  });
  if (!res.ok) {
    const errBody = await res.json().catch(() => null);
    throw new Error(errBody?.error || errBody?.message || `HTTP ${res.status}`);
  }
  const blob = await res.blob();
  const objUrl = URL.createObjectURL(blob);
  window.open(objUrl, "_blank", "noopener,noreferrer");
  setTimeout(() => URL.revokeObjectURL(objUrl), 60000);
}

// Fetch products from API
export async function getLiveProducts(all = false) {
  return await fetchStoreApi(all ? '/products?all=1' : '/products');
}

// Save product to API
export async function saveLiveProduct(productData) {
  return await fetchStoreApi('/products', {
    method: 'POST',
    body: JSON.stringify(productData),
  });
}

// Sync all products array to API
export async function syncAllProducts(productsArray) {
  return await fetchStoreApi('/products', {
    method: 'PUT',
    body: JSON.stringify(productsArray),
  });
}

// Fetch partner brands from API
export async function getLiveBrands(all = false) {
  return await fetchStoreApi(all ? '/brands?all=1' : '/brands');
}

// Save single brand to API
export async function saveLiveBrand(brandData) {
  return await fetchStoreApi('/brands', {
    method: 'POST',
    body: JSON.stringify(brandData),
  });
}

// Sync all partner brands array to API
export async function syncAllBrands(brandsArray) {
  return await fetchStoreApi('/brands', {
    method: 'PUT',
    body: JSON.stringify(brandsArray),
  });
}

// Submit online inquiry / order
export async function submitStorefrontOrder(orderData) {
  return await fetchStoreApi('/orders', {
    method: 'POST',
    body: JSON.stringify(orderData)
  });
}

// Hapus produk (admin, perlu token staf)
export async function deleteLiveProduct(id) {
  return await fetchStoreApi(`/products?id=${encodeURIComponent(id)}`, { method: 'DELETE' });
}
