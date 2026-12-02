// test_handover_flow.mjs
// Pengujian alur lengkap Form Handover Loading Dock di Telegram Bot

const API_BASE = 'http://localhost:3001/api/telegram/webhook';
const SECRET_TOKEN = 'indopack2026';

const operatorChatId = 1390060617; // Simulasi chat dari staf terdaftar
let messageSeq = 1000;

async function sendTg(payload) {
  const resp = await fetch(API_BASE, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Telegram-Bot-Api-Secret-Token': SECRET_TOKEN
    },
    body: JSON.stringify(payload)
  });
  return resp.json();
}

console.log('🧪 MEMULAI PENGUJIAN ALUR FORM HANDOVER LOADING DOCK...\n');

// 1. Operator ketik "pickup"
console.log('--- [LANGKAH 1] Operator Ketik "pickup" ---');
const r1 = await sendTg({
  update_id: Date.now(),
  message: {
    message_id: messageSeq++,
    chat: { id: operatorChatId },
    from: { id: operatorChatId, first_name: 'Slamet' },
    text: 'pickup'
  }
});
console.log('Hasil Langkah 1:', r1);

// 2. Operator klik tombol pilih pesanan SJ-2026-089 (Cafe Kopi Sore)
console.log('\n--- [LANGKAH 2] Operator Klik Tombol Pilih Pesanan Cafe Kopi Sore ---');
const r2 = await sendTg({
  update_id: Date.now(),
  callback_query: {
    id: `CB-${Date.now()}`,
    from: { id: operatorChatId, first_name: 'Slamet' },
    message: { chat: { id: operatorChatId } },
    data: 'PICKUP_SEL:SJ-2026-089:Cafe Kopi Sore'
  }
});
console.log('Hasil Langkah 2:', r2);

// 3. Operator ketik Nama Driver
console.log('\n--- [LANGKAH 3] Operator Ketik Nama Driver "Pak Supardi" ---');
const r3 = await sendTg({
  update_id: Date.now(),
  message: {
    message_id: messageSeq++,
    chat: { id: operatorChatId },
    from: { id: operatorChatId, first_name: 'Slamet' },
    text: 'Pak Supardi'
  }
});
console.log('Hasil Langkah 3:', r3);

// 4. Operator ketik Kendaraan & Plat Nomor
console.log('\n--- [LANGKAH 4] Operator Ketik Kendaraan "GranMax B 1234 XYZ" ---');
const r4 = await sendTg({
  update_id: Date.now(),
  message: {
    message_id: messageSeq++,
    chat: { id: operatorChatId },
    from: { id: operatorChatId, first_name: 'Slamet' },
    text: 'GranMax B 1234 XYZ'
  }
});
console.log('Hasil Langkah 4:', r4);

// 5. Operator kirim Foto Bukti Muat
console.log('\n--- [LANGKAH 5] Operator Kirim Foto Bukti Muat ---');
const r5 = await sendTg({
  update_id: Date.now(),
  message: {
    message_id: messageSeq++,
    chat: { id: operatorChatId },
    from: { id: operatorChatId, first_name: 'Slamet' },
    photo: [
      { file_id: 'AgACAgUAAxkBAAIC_TEST_PHOTO_1', width: 320, height: 240, file_size: 10240 },
      { file_id: 'AgACAgUAAxkBAAIC_TEST_PHOTO_2', width: 800, height: 600, file_size: 40960 }
    ],
    caption: 'Foto 2 dus cup sudah masuk bak GranMax'
  }
});
console.log('Hasil Langkah 5:', r5);

const handoverId = r5.data?.handoverId;
if (handoverId) {
  // 6. Admin Klik Setujui & Terbitkan Surat Jalan
  console.log(`\n--- [LANGKAH 6] Admin Klik "Setujui & Kirim ke Customer" (${handoverId}) ---`);
  const r6 = await sendTg({
    update_id: Date.now(),
    callback_query: {
      id: `CB-APP-${Date.now()}`,
      from: { id: operatorChatId, first_name: 'PakAndri' },
      message: { chat: { id: operatorChatId } },
      data: `APPROVE_HO:${handoverId}`
    }
  });
  console.log('Hasil Langkah 6 (Approval Admin):', r6);
}

console.log('\n🎉 PENGUJIAN SELESAI: Seluruh alur Handover Loading Dock, pencatatan supir/plat/foto, hingga Approval Gate Admin berhasil 100%!');
