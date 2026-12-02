#!/bin/bash
# patch_menu_bantuan.sh
# Update menu bantuan Telegram Bot dengan perintah kasbon & gaji

BOTFILE="/var/www/indopack/admin/server/routes/telegramBot.js"

python3 << 'PYEOF'
filepath = '/var/www/indopack/admin/server/routes/telegramBot.js'
with open(filepath, 'r') as f:
    content = f.read()

# Cek apakah menu kasbon sudah ada
if 'kasbon [Nama' in content and 'MENU_KASBON_UPDATED' in content:
    print('[SKIP] Menu kasbon sudah diupdate.')
    exit()

# Cari anchor menu owner dan tambahkan menu kasbon/gaji setelah menu keuangan
old_menu = """          '• Ketik `hutang` — Tagihan supplier jatuh tempo',
          );
        }"""

new_menu = """          '• Ketik `hutang` — Tagihan supplier jatuh tempo',
            '',
            '👷 *Karyawan & Penggajian (Owner & Admin)*',
            '• Ketik `kasbon [Nama] [Nominal]` — Catat kasbon/pinjaman karyawan',
            '  _Contoh:_ `kasbon Budi 500000`',
            '• Ketik `gaji [Nama]` atau `slip gaji semua` — Lihat rekap slip gaji',
            '  _Contoh:_ `gaji Budi` atau `slip gaji semua`',
            '• Ketik `rekap gaji` — Rekap semua karyawan bulan ini',
          // MENU_KASBON_UPDATED
          );
        }"""

if old_menu in content:
    new_content = content.replace(old_menu, new_menu, 1)
    import subprocess
    proc = subprocess.run(['sudo', 'tee', filepath], input=new_content.encode(), capture_output=True)
    if proc.returncode == 0:
        print('[PATCH] Menu kasbon & gaji ditambahkan ke menu bantuan!')
    else:
        print('[ERROR]', proc.stderr.decode())
else:
    print('[WARN] Anchor menu tidak ditemukan, coba cari alternatif...')
    # Coba cari bagian menu finance
    idx = content.find("'• Ketik `hutang` — Tagihan supplier jatuh tempo'")
    if idx > 0:
        print(f'Found menu hutang at char {idx}')
        snippet = content[idx:idx+200]
        print('Snippet:', repr(snippet))
    else:
        print('Menu hutang tidak ditemukan sama sekali')
PYEOF

echo "====="
grep -n 'kasbon \[Nama\|MENU_KASBON_UPDATED\|slip gaji semua' /var/www/indopack/admin/server/routes/telegramBot.js | head -10
