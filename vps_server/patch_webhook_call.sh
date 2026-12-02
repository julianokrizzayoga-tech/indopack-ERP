#!/bin/bash
# patch_webhook_call.sh
# Tambahkan pemanggilan kirimAlertStandbyGudang setelah prosesWebhookBiteship

INDEXFILE="/var/www/indopack/admin/server/index.js"

# Buat backup dulu
sudo cp "$INDEXFILE" "${INDEXFILE}.bak_$(date +%Y%m%d_%H%M%S)"

# Buat patch file menggunakan python3 (lebih aman dari sed multi-line)
python3 << 'PYEOF'
import re

filepath = '/var/www/indopack/admin/server/index.js'
with open(filepath, 'r') as f:
    content = f.read()

# Cek apakah sudah dipatch
if 'kirimAlertStandbyGudang(' in content:
    print('[SKIP] kirimAlertStandbyGudang call sudah ada di index.js')
    exit(0)

# Target: baris setelah "const data = prosesWebhookBiteship..."
target = "    const data = prosesWebhookBiteship(req.body, { stateMap: biteshipWebhookState });"
replacement = target + """
    // === GUDANG STANDBY ALERT (BiteShip kurir ditetapkan -> notif ke staf) ===
    setImmediate(async () => {
      try {
        const rawStatusWh = String(req.body?.status || '').trim().toLowerCase();
        const courierInfoWh = req.body?.courier || {};
        const sjIdWh = String(req.body?.reference_id || req.body?.order_id || '').trim();
        const staffMapRaw = String(process.env.TELEGRAM_STAFF_MAP_JSON || '{}').trim();
        const staffMapWh = JSON.parse(staffMapRaw.replace(/^['"](.*)['"]\$/, '$1'));
        await kirimAlertStandbyGudang({
          rawStatus: rawStatusWh,
          orderId: data.orderId,
          waybill: data.waybill,
          suratJalanId: sjIdWh,
          courierInfo: courierInfoWh,
          botToken: process.env.TELEGRAM_BOT_TOKEN,
          staffMap: staffMapWh,
        });
      } catch (alertErr) {
        console.error('[GudangAlert] Error async standby alert:', alertErr.message);
      }
    });"""

if target in content:
    new_content = content.replace(target, replacement, 1)
    import subprocess
    proc = subprocess.run(['sudo', 'tee', filepath], input=new_content.encode(), capture_output=True)
    if proc.returncode == 0:
        print('[PATCH] kirimAlertStandbyGudang call berhasil ditambahkan!')
    else:
        print('[ERROR] Gagal menulis file:', proc.stderr.decode())
else:
    print('[ERROR] Target string tidak ditemukan di index.js! Periksa secara manual.')
    print('Konten sekitar webhook handler:')
    for i, line in enumerate(content.split('\n')):
        if 'prosesWebhookBiteship' in line:
            print(f'  Line {i+1}: {line}')
PYEOF
