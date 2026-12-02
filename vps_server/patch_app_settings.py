# patch_app_settings.py
import re

filepath = '/var/www/indopack/admin/server/routes/appSettings.js'
with open(filepath, 'r') as f:
    content = f.read()

# Update ALLOWED_KEYS
old_allowed = "const ALLOWED_KEYS = new Set(['bank_accounts', 'suppliers']);"
new_allowed = "const ALLOWED_KEYS = new Set(['bank_accounts', 'suppliers', 'wa_templates']);"

if old_allowed in content:
    content = content.replace(old_allowed, new_allowed)
    with open(filepath, 'w') as f:
        f.write(content)
    print('[SUCCESS] ALLOWED_KEYS updated with wa_templates!')
else:
    print('[SKIP] Already updated or pattern not found.')

with open(filepath, 'r') as f:
    for i, line in enumerate(f):
        if 'ALLOWED_KEYS' in line:
            print(f'Line {i+1}: {line.strip()}')
