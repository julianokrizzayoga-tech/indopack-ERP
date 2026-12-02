#!/bin/bash
# patch_index.sh - Tambahkan gudangStandbyAlert ke server/index.js

INDEXFILE="/var/www/indopack/admin/server/index.js"

# 1. Tambahkan import gudangStandbyAlert setelah baris ongkirBiteship
if ! grep -q 'gudangStandbyAlert' "$INDEXFILE"; then
  sudo sed -i "/from '\.\/utils\/ongkirBiteship\.js'/a import { kirimAlertStandbyGudang } from './utils/gudangStandbyAlert.js';" "$INDEXFILE"
  echo "[PATCH] Import gudangStandbyAlert ditambahkan."
else
  echo "[SKIP] Import gudangStandbyAlert sudah ada."
fi

# 2. Tambahkan pemanggilan kirimAlertStandbyGudang setelah prosesWebhookBiteship
# Cari baris: "    const data = prosesWebhookBiteship(req.body, { stateMap: biteshipWebhookState });"
# Tambahkan baris kirimAlertStandbyGudang setelahnya
if ! grep -q 'kirimAlertStandbyGudang' "$INDEXFILE"; then
  sudo sed -i "/const data = prosesWebhookBiteship(req.body/a\\    // Gudang Standby Alert: Notif ke staf jika kurir sudah ditetapkan\n    const rawStatusWh = String(req.body?.status || '').trim().toLowerCase();\n    const courierInfoWh = req.body?.courier || {};\n    const sjIdWh = String(req.body?.reference_id || req.body?.order_id || '').trim();\n    setImmediate(() => {\n      const staffMapWh = (() => { try { const raw = String(process.env.TELEGRAM_STAFF_MAP_JSON || '{}').trim(); return JSON.parse(raw.replace(/^['\"](.*)['\"]\$/, '\$1')); } catch { return {}; } })();\n      kirimAlertStandbyGudang({ rawStatus: rawStatusWh, orderId: data.orderId, waybill: data.waybill, suratJalanId: sjIdWh, courierInfo: courierInfoWh, botToken: process.env.TELEGRAM_BOT_TOKEN, staffMap: staffMapWh }).catch(e => console.error('[GudangAlert patch error]', e.message));\n    });" "$INDEXFILE"
  echo "[PATCH] kirimAlertStandbyGudang call ditambahkan setelah prosesWebhookBiteship."
else
  echo "[SKIP] kirimAlertStandbyGudang call sudah ada."
fi

echo "[DONE] Patch selesai."
grep -n 'gudangStandbyAlert\|kirimAlertStandbyGudang' "$INDEXFILE"
