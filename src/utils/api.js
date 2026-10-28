// API Client for connecting IndoPack Store to backend API
const getApiBase = () => {
  const envUrl = import.meta.env.VITE_API_BASE_URL;
  if (!envUrl || (typeof window !== "undefined" && window.location.hostname !== "localhost" && envUrl.includes("localhost"))) {
    return "/api";
  }
  return envUrl;
};

const API_BASE = getApiBase();
const FIREBASE_API_KEY = "AIzaSyA5HigEj9SkPh5XFxE133X76Z5y0sWjAD8";

// Token login staf untuk ubah data. Token Firebase berlaku 1 jam; diperbarui dengan refreshToken.
export async function getAdminIdToken() {
  try {
    const raw = sessionStorage.getItem("indopack_admin_session") || localStorage.getItem("indopack_admin_session");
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
    localStorage.setItem("indopack_admin_session", JSON.stringify(baru));
    return baru.idToken;
  } catch (e) {
    return null;
  }
}

export async function fetchStoreApi(endpoint, options = {}) {
  try {
    const url = `${API_BASE}${endpoint.startsWith('/') ? endpoint : '/' + endpoint}`;
    const ubah = options.method && options.method !== 'GET';
    const token = ubah ? await getAdminIdToken() : null;
    const res = await fetch(url, {
      ...options,
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...options.headers
      },
    });
    
    if (!res.ok) {
      throw new Error(`HTTP ${res.status}: ${res.statusText}`);
    }
    return await res.json();
  } catch (err) {
    console.warn(`[IndoPack Store API] Error fetching ${endpoint}:`, err.message);
    return { success: false, error: err.message };
  }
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
