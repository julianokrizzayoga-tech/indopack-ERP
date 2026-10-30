// Cloud Function pengingat harian 07.00 WIB (Fase 11.10). Butuh Firebase paket Blaze.
// Deploy: cd functions && npm install && cd .. && npx -y firebase-tools deploy --only functions --project indopack-lestari
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { susunPesan, pesanUntuk, ringkas } = require('./cek');

initializeApp();

exports.pengingatHarian = onSchedule(
  { schedule: '0 7 * * *', timeZone: 'Asia/Jakarta', region: 'asia-southeast2' },
  async () => {
    const db = getFirestore();
    const ambil = async (k) => (await db.collection(k).get()).docs.map((d) => ({ id: d.id, ...d.data() }));
    const [tasks, products, debts, invoices, payments, taskRefs, customers, kas, po, tokens] = await Promise.all(
      ['production_tasks', 'products', 'debts', 'invoices', 'payments', 'task_invoice_refs', 'customers',
        'cashflow_transactions', 'purchase_orders', 'fcm_tokens'].map(ambil),
    );
    const hari = new Date(Date.now() + 7 * 3600 * 1000).toISOString().slice(0, 10); // tanggal WIB
    const pesan = susunPesan({ tasks, products, debts, invoices, payments, taskRefs, customers, kas, po }, hari);

    const mati = [];
    for (const t of tokens) {
      const r = ringkas(pesanUntuk(t.email, pesan));
      if (!r) continue;
      try {
        await getMessaging().send({
          token: t.id,
          notification: { title: r.judul, body: r.isi },
          data: { rute: r.rute },
          android: { priority: 'high', notification: { channelId: 'indopack_alert' } },
        });
      } catch (e) {
        if (['messaging/registration-token-not-registered', 'messaging/invalid-argument'].includes(e.code)) mati.push(t.id);
        else console.error('Kirim gagal', t.email, e.code || e.message);
      }
    }
    // Token HP yang sudah uninstall / logout dibuang supaya tidak dicoba terus.
    await Promise.all(mati.map((id) => db.collection('fcm_tokens').doc(id).delete()));
    console.log(`Pengingat ${hari}: ${pesan.length} jenis, ${tokens.length} HP, ${mati.length} token dibuang`);
  },
);
