import json, re

env_path = '/var/www/indopack/admin/server/.env'
with open(env_path, 'r') as f:
    c = f.read()

staff_data = {
    '1390060617': {
        'phone': '628528107178',
        'staffId': 'STF-OWNER-01',
        'role': 'owner',
        'nama': 'PakAndri',
        'aktif': True
    }
}
json_str = json.dumps(staff_data)
if 'TELEGRAM_STAFF_MAP_JSON=' in c:
    new_c = re.sub(r"TELEGRAM_STAFF_MAP_JSON=.*", f"TELEGRAM_STAFF_MAP_JSON='{json_str}'", c)
else:
    new_c = c + f"\nTELEGRAM_STAFF_MAP_JSON='{json_str}'\n"

with open(env_path, 'w') as f:
    f.write(new_c)

print('Updated staff map successfully with PakAndri!')
