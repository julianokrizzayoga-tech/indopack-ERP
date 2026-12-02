/**
 * gudangStandbyAlert.js
 * Mengirimkan notifikasi ke semua staf gudang terdaftar via Telegram
 * saat kurir BiteShip sudah dalam status 'allocated' atau 'picking_up'
 * (artinya kurir sudah ditetapkan & dalam perjalanan ke gudang untuk pickup).
 *
 * Dipanggil dari webhook handler BiteShip di server/index.js.
 */

const TELEGRAM_API_BASE = 'https://api.telegram.org/bot';

/**
 * Kirim pesan Telegram ke chat_id tertentu.
 */
async function kirimTelegramSilent(botToken, chatId, pesan) {
  try {
    const url = `${TELEGRAM_API_BASE}${botToken}/sendMessage`;
    const resp = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        chat_id: chatId,
        text: pesan,
        parse_mode: 'Markdown',
        disable_notification: false,
      }),
      signal: AbortSignal.timeout(8000),
    });
    if (!resp.ok) {
      const err = await resp.text();
      console.warn(`[GudangAlert] Gagal kirim ke chatId ${chatId}:`, err);
    }
    return resp.ok;
  } catch (e) {
    console.error(`[GudangAlert] Error kirim Telegram chatId ${chatId}:`, e.message);
    return false;
  }
}

/**
 * Hitung estimasi waktu tiba kurir (default ±20-30 menit dari sekarang).
 */
function estimasiTiba() {
  const now = new Date();
  const tiba = new Date(now.getTime() + 25 * 60 * 1000); // +25 menit
  return tiba.toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit', timeZone: 'Asia/Jakarta' }) + ' WIB';
}

/**
 * Status BiteShip yang menandakan kurir sudah ditetapkan / dalam perjalanan ke gudang.
 */
const STATUS_KURIR_BERANGKAT = new Set([
  'allocated',
  'picking_up',
  'picked',
]);

/**
 * Fungsi utama: broadcast alert standby gudang ke seluruh staf terdaftar.
 *
 * @param {object} opts
 * @param {string} opts.rawStatus  - Status webhook BiteShip (misal: 'allocated')
 * @param {string} opts.orderId    - ID order BiteShip
 * @param {string} opts.waybill    - Nomor resi (bisa null jika belum ada)
 * @param {string} opts.suratJalanId - Nomor SJ referensi ERP
 * @param {object} opts.courierInfo - Info kurir dari payload (driver_name, driver_phone, company)
 * @param {string} opts.botToken   - TELEGRAM_BOT_TOKEN dari env
 * @param {object} opts.staffMap   - Peta staf dari TELEGRAM_STAFF_MAP_JSON (semua chatId)
 */
export async function kirimAlertStandbyGudang({
  rawStatus,
  orderId,
  waybill,
  suratJalanId,
  courierInfo = {},
  botToken,
  staffMap = {},
}) {
  if (!botToken) {
    console.warn('[GudangAlert] TELEGRAM_BOT_TOKEN tidak dikonfigurasi. Alert dibatalkan.');
    return;
  }

  // Hanya kirim untuk status 'kurir dalam perjalanan ke gudang'
  if (!STATUS_KURIR_BERANGKAT.has(rawStatus)) return;

  const namaDriver = courierInfo?.driver_name || courierInfo?.courier_name || 'Kurir';
  const hpDriver = courierInfo?.driver_phone || courierInfo?.courier_phone || null;
  const perusahaanKurir = courierInfo?.company || courierInfo?.courier_company || 'Ekspedisi';
  const noResi = waybill || '(Belum tersedia)';
  const noSj = suratJalanId || orderId;
  const etaText = rawStatus === 'picked' ? '(sudah PICKUP dari gudang)' : `est. ±${estimasiTiba()}`;

  const emojiStatus = rawStatus === 'picked' ? '✅' : '🚨';
  const headerStatus = rawStatus === 'picked'
    ? '✅ *KURIR SUDAH PICKUP — SJ SELESAI DARI GUDANG*'
    : '🚨 *ALERT: KURIR MENUJU GUDANG — HARAP STANDBY!*';

  const pesanAlert = [
    headerStatus,
    '━━━━━━━━━━━━━━━━━━━━',
    '',
    `📦 *Surat Jalan:* \`${noSj}\``,
    `📋 *No. Resi:* \`${noResi}\``,
    `🚚 *Perusahaan Kurir:* ${perusahaanKurir}`,
    `👤 *Driver:* ${namaDriver}`,
    hpDriver ? `📞 *HP Driver:* ${hpDriver}` : null,
    `⏱ *Estimasi Tiba:* ${etaText}`,
    '',
    '━━━━━━━━━━━━━━━━━━━━',
    rawStatus !== 'picked'
      ? '📌 *Instruksi Gudang:*\n• Siapkan paket Surat Jalan di atas\n• Pastikan jumlah koli & bubble wrap sesuai SJ\n• Staf gudang harap standby di area loading dock'
      : '✅ Paket telah diserahkan. Hubungi Admin untuk update status SJ ke TERKIRIM.',
    '',
    `_⚡ Notifikasi otomatis dari BiteShip Webhook — ${new Date().toLocaleString('id-ID', { timeZone: 'Asia/Jakarta' })} WIB_`,
  ].filter(Boolean).join('\n');

  // Kirim ke SEMUA staf terdaftar (gudang, admin, owner)
  const kirimSemua = Object.entries(staffMap)
    .filter(([, staf]) => staf.aktif !== false)
    .map(([chatId]) => kirimTelegramSilent(botToken, chatId, pesanAlert));

  const hasil = await Promise.allSettled(kirimSemua);
  const sukses = hasil.filter((r) => r.status === 'fulfilled' && r.value === true).length;
  console.log(`[GudangAlert] Alert standby dikirim ke ${sukses}/${kirimSemua.length} staf (SJ: ${noSj}, Status: ${rawStatus})`);
}
