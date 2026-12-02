// Konfigurasi aman Hermes + 9Router + WhatsApp Business (Cloud API) untuk staging.
// Tanpa secret di repo: seluruh kredensial wajib berasal dari environment VPS.

export function bacaKonfigurasiHermes(env = process.env) {
  let staffMap = {};
  if (env.HERMES_STAFF_MAP_JSON) {
    try {
      staffMap = JSON.parse(env.HERMES_STAFF_MAP_JSON);
    } catch {
      staffMap = {};
    }
  }

  return {
    internalToken: env.HERMES_INTERNAL_TOKEN || '',
    stagingOnly: env.NODE_ENV !== 'production',
    allowLiveCustomerSend: false, // Dilarang mengirim WA pelanggan selama staging
    allowLiveBooking: env.HERMES_ALLOW_LIVE_BOOKING === 'true' && env.NODE_ENV === 'production',
    meta: {
      verifyToken: env.META_WA_VERIFY_TOKEN || '',
      appSecret: env.META_WA_APP_SECRET || '',
      phoneNumberId: env.META_WA_PHONE_NUMBER_ID || '',
      accessTokenConfigured: Boolean(env.META_WA_ACCESS_TOKEN),
    },
    nineRouter: {
      url: env.NINE_ROUTER_URL || '',
      model: env.NINE_ROUTER_MODEL || 'cloud-default',
      apiKeyConfigured: Boolean(env.NINE_ROUTER_API_KEY),
      useOllama: false, // VPS 2 GB RAM / 40 GB disk: tanpa Ollama lokal
    },
    staffMap,
  };
}

export function verifikasiStafDariNomor(nomorWa, staffMap) {
  const bersih = String(nomorWa || '').replace(/[^0-9]/g, '');
  if (!bersih || !staffMap || typeof staffMap !== 'object') return null;
  const staf = staffMap[bersih];
  if (!staf || staf.aktif === false) return null;
  const role = String(staf.role || '').toLowerCase();
  if (!['owner', 'admin', 'operator'].includes(role)) return null;
  return {
    phone: bersih,
    staffId: String(staf.staffId || staf.id || bersih),
    name: String(staf.name || staf.nama || 'Staf'),
    role,
  };
}
