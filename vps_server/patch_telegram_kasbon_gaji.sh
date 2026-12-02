#!/bin/bash
# patch_telegram_kasbon_gaji.sh
# Menambahkan fitur kasbon & slip gaji ke routes/telegramBot.js

BOTFILE="/var/www/indopack/admin/server/routes/telegramBot.js"

# Cek apakah sudah dipatch
if grep -q 'KASBON_GAJI_PATCH' "$BOTFILE"; then
  echo "[SKIP] Patch kasbon & gaji sudah ada di telegramBot.js"
  exit 0
fi

# Backup dulu
sudo cp "$BOTFILE" "${BOTFILE}.bak_$(date +%Y%m%d_%H%M%S)"

python3 << 'PYEOF'
filepath = '/var/www/indopack/admin/server/routes/telegramBot.js'
with open(filepath, 'r') as f:
    content = f.read()

# Cek apakah sudah ada
if 'KASBON_GAJI_PATCH' in content:
    print('[SKIP] Patch kasbon sudah ada.')
    exit()

# Blok kode baru untuk kasbon dan gaji
kasbon_gaji_block = '''
      // ===== KASBON_GAJI_PATCH: Kasbon Karyawan & Slip Gaji via Telegram =====
      // --- FITUR KASBON KARYAWAN (Owner & Admin only) ---
      // Format: "kasbon budi 500000" atau "pinjaman budi 500.000"
      if (/^(kasbon|pinjaman|catat kasbon)\\s+/i.test(text) && (userRole === 'owner' || userRole === 'admin')) {
        const matchKasbon = text.match(/^(?:kasbon|pinjaman|catat kasbon)\\s+([^\\d]+?)\\s+([\\d.,]+)/i);
        if (!matchKasbon) {
          await balasTelegram(chatId,
            '⚠️ *Format Kasbon Salah!*\\n' +
            'Gunakan: `kasbon [Nama Karyawan] [Nominal]`\\n' +
            '_Contoh:_ `kasbon Budi 500000`'
          , undefined, 'Markdown');
          return res.json({ success: false, error: 'Format kasbon salah' });
        }
        const namaKaryawan = matchKasbon[1].trim();
        const nominalKasbon = parseInt(matchKasbon[2].replace(/[.,]/g, '').replace(/\\D/g, ''));
        if (isNaN(nominalKasbon) || nominalKasbon <= 0) {
          await balasTelegram(chatId, '⚠️ Nominal kasbon tidak valid. Masukkan angka positif, contoh: `500000`', undefined, 'Markdown');
          return res.json({ success: false, error: 'Nominal kasbon tidak valid' });
        }
        // Buat record kasbon di DB via fetch ke endpoint internal
        const tglKasbon = new Date().toISOString().slice(0, 10);
        const kasbonId = `KSB-${Date.now()}`;
        // Simpan ke SQLite langsung via dbUpsert (import sudah ada)
        const { dbUpsert } = await import('../db/sqlite.js').catch(() => ({ dbUpsert: null }));
        if (dbUpsert) {
          dbUpsert('kasbon', kasbonId, {
            id: kasbonId,
            nama: namaKaryawan,
            nominal: nominalKasbon,
            status: 'Belum Lunas',
            tanggal: tglKasbon,
            dicatatOleh: namaStaf,
            createdAt: new Date().toISOString(),
          });
        }
        const pesanKasbon = [
          '💵 *KASBON KARYAWAN TERCATAT*',
          '━━━━━━━━━━━━━━━━━━━━',
          `👤 *Nama:* ${namaKaryawan}`,
          `💰 *Nominal Kasbon:* Rp ${nominalKasbon.toLocaleString('id-ID')}`,
          `📅 *Tanggal:* ${tglKasbon}`,
          `🆔 *ID Kasbon:* \`${kasbonId}\``,
          `📝 *Status:* Belum Lunas`,
          '━━━━━━━━━━━━━━━━━━━━',
          '✅ Kasbon akan otomatis dipotong saat proses gaji/slip berikutnya.',
          `_Dicatat oleh: ${namaStaf}_`,
        ].join('\\n');
        await balasTelegram(chatId, pesanKasbon, undefined, 'Markdown');
        if (layananHermes?.store?.catatAudit) {
          layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'KASBON_CATAT', detail: `${namaKaryawan} Rp ${nominalKasbon}`, status: 'ALLOWED' });
        }
        return res.json({ success: true, data: { kasbonId, nama: namaKaryawan, nominal: nominalKasbon } });
      }

      // --- FITUR SLIP GAJI / REKAP GAJI (Owner & Admin only) ---
      // Format: "gaji budi" atau "slip gaji budi november" atau "gaji semua"
      if (/^(gaji|slip gaji|cetak gaji|rekap gaji)\\s*/i.test(text) && (userRole === 'owner' || userRole === 'admin')) {
        const matchGaji = text.match(/^(?:gaji|slip gaji|cetak gaji|rekap gaji)\\s*(.*)$/i);
        const queryGaji = matchGaji ? matchGaji[1].trim() : '';
        const { dbAll } = await import('../db/sqlite.js').catch(() => ({ dbAll: null }));
        const semuaGaji = dbAll ? dbAll('gaji') : [];
        const semuaKasbon = dbAll ? dbAll('kasbon') : [];

        // Filter berdasarkan nama jika ada query
        const dataGaji = queryGaji
          ? semuaGaji.filter(g => g.nama && g.nama.toLowerCase().includes(queryGaji.toLowerCase()))
          : semuaGaji;

        if (!dataGaji || dataGaji.length === 0) {
          await balasTelegram(chatId,
            `💼 *Slip Gaji*\\n\\nTidak ada data gaji${queryGaji ? ` untuk "${queryGaji}"` : ''} yang ditemukan.\\n` +
            'Gunakan panel Admin ERP untuk mencatat gaji terlebih dahulu.'
          , undefined, 'Markdown');
          return res.json({ success: true, data: [] });
        }

        // Ambil data terbaru per karyawan
        const gajiTerbaru = {};
        for (const g of dataGaji) {
          const kunci = g.nama?.toLowerCase();
          if (!gajiTerbaru[kunci] || new Date(g.tanggal) > new Date(gajiTerbaru[kunci].tanggal)) {
            gajiTerbaru[kunci] = g;
          }
        }
        const listGaji = Object.values(gajiTerbaru).slice(0, 8); // Maks 8 karyawan per pesan

        const baris = listGaji.map(g => {
          const kasbonKaryawan = semuaKasbon.filter(k => k.nama?.toLowerCase() === g.nama?.toLowerCase() && k.status === 'Belum Lunas');
          const totalKasbon = kasbonKaryawan.reduce((sum, k) => sum + Number(k.nominal || 0), 0);
          const gajiBersihReal = Math.max(0, Number(g.totalBersih || 0) - totalKasbon);
          return [
            `👤 *${g.nama}* (${g.jabatan || 'Karyawan'})`,
            `  📅 Periode: ${g.periode || g.tanggal?.slice(0, 7)}`,
            `  💰 Gaji Pokok: Rp ${Number(g.gajiPokok || 0).toLocaleString('id-ID')}`,
            `  🖨 Bonus Sablon: Rp ${Number(g.bonusSablon || 0).toLocaleString('id-ID')} (${g.qtySablon || 0} pcs)`,
            `  🍱 Uang Makan: Rp ${Number(g.uangMakan || 0).toLocaleString('id-ID')}`,
            totalKasbon > 0 ? `  💵 Potongan Kasbon: -Rp ${totalKasbon.toLocaleString('id-ID')}` : null,
            g.pph21 > 0 ? `  🏛 PPh21 TER: -Rp ${Number(g.pph21 || 0).toLocaleString('id-ID')}` : null,
            `  ✅ *Gaji Bersih Diterima: Rp ${gajiBersihReal.toLocaleString('id-ID')}*`,
            `  📌 Status: ${g.status || 'Belum Dibayar'}`,
          ].filter(Boolean).join('\\n');
        }).join('\\n\\n');

        const headerSlip = [
          '💼 *SLIP GAJI KARYAWAN INDOPACK LESTARI*',
          `📅 Per: ${new Date().toLocaleDateString('id-ID', { timeZone: 'Asia/Jakarta' })}`,
          '━━━━━━━━━━━━━━━━━━━━',
          '',
        ].join('\\n');

        await balasTelegram(chatId, headerSlip + baris + '\\n\\n━━━━━━━━━━━━━━━━━━━━\\n💡 _Data dari ERP IndoPack. Gunakan panel admin untuk cetak PDF slip gaji._', undefined, 'Markdown');
        if (layananHermes?.store?.catatAudit) {
          layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'LIHAT_GAJI', detail: queryGaji || 'semua', status: 'ALLOWED' });
        }
        return res.json({ success: true, data: listGaji });
      }
      // ===== END KASBON_GAJI_PATCH =====

'''

# Tambahkan sebelum "--- MENU BANTUAN UMUM ---"
target_anchor = '      // --- MENU BANTUAN UMUM ---'
if target_anchor in content:
    new_content = content.replace(target_anchor, kasbon_gaji_block + target_anchor, 1)
    import subprocess
    proc = subprocess.run(['sudo', 'tee', filepath], input=new_content.encode(), capture_output=True)
    if proc.returncode == 0:
        print('[PATCH] Fitur kasbon & slip gaji berhasil ditambahkan ke telegramBot.js!')
    else:
        print('[ERROR] Gagal menulis file:', proc.stderr.decode())
else:
    print('[ERROR] Anchor "--- MENU BANTUAN UMUM ---" tidak ditemukan!')
    # Cari alternatif
    lines_with_menu = [(i+1, l) for i, l in enumerate(content.split('\n')) if 'MENU BANTUAN' in l or 'help|menu' in l]
    print('Baris kandidat:', lines_with_menu[:5])
PYEOF

echo "====="
echo "[VERIFY] Cek patch kasbon di telegramBot.js:"
grep -n 'KASBON_GAJI_PATCH\|kasbon\|slip gaji' /var/www/indopack/admin/server/routes/telegramBot.js | head -20
