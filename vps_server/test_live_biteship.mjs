// test_live_biteship.mjs
import fs from 'node:fs';

let key = process.env.BITESHIP_API_KEY;
if (!key) {
  try {
    const envContent = fs.readFileSync('/var/www/indopack/admin/server/.env', 'utf8');
    const match = envContent.match(/BITESHIP_API_KEY=(.*)/);
    if (match) key = match[1].trim().replace(/^['"]|['"]$/g, '');
  } catch (e) {
    console.warn('Cannot read env:', e.message);
  }
}

console.log('Testing BiteShip Live API Key:', key ? `${key.slice(0, 15)}...` : 'NONE');

try {
  const resp = await fetch('https://api.biteship.com/v1/couriers', {
    headers: { 'Authorization': key }
  });
  const data = await resp.json();
  console.log('BiteShip HTTP Status:', resp.status);
  console.log('Success:', data.success);
  if (data.couriers) {
    console.log('Total Couriers Available:', data.couriers.length);
    console.log('Sample Couriers:', data.couriers.slice(0, 8).map(c => c.courier_name || c.name || c.courier_code).join(', '));
  } else {
    console.log('Response body:', JSON.stringify(data));
  }
} catch (e) {
  console.error('Fetch error:', e.message);
}
