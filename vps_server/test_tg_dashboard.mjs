// test_tg_dashboard.mjs
const payload = {
  update_id: Date.now(),
  message: {
    message_id: Math.floor(Math.random() * 100000),
    chat: { id: 1390060617 },
    from: { id: 1390060617, first_name: 'Owner' },
    text: 'dashboard'
  }
};

try {
  const resp = await fetch('http://localhost:3001/api/telegram/webhook', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Telegram-Bot-Api-Secret-Token': 'indopack2026'
    },
    body: JSON.stringify(payload)
  });
  const data = await resp.json();
  console.log('Respons Dashboard 360 Telegram:', data.success);
} catch (e) {
  console.error('Error Webhook:', e);
}
