// Cloud Function pengingat harian 07.00 WIB (Fase 11.10) & tandaUpload (Fase Keamanan 2026-11). Butuh Firebase paket Blaze.
// Deploy: cd functions && npm install && cd .. && npx -y firebase-tools deploy --only functions --project indopack-lestari
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onDocumentWritten } = require('firebase-functions/v2/firestore');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const { getMessaging } = require('firebase-admin/messaging');
const { getAuth } = require('firebase-admin/auth');
const { susunPesan, pesanUntuk, ringkas } = require('./cek');
const { validasiFile, cekBatasUpload, buatSignature } = require('./tanda_upload');
const {
  buatJurnalInvoiceServer,
  buatJurnalKasServer,
  prosesJurnalDokumen,
} = require('./jurnal_server');

initializeApp();

const OWNER_EMAILS = new Set([
  'andrisyah484@gmail.com',
  'julianokrizzayoga@gmail.com',
  'rafkazrul@gmail.com',
]);

const EMAIL_TETAP = new Set([
  ...OWNER_EMAILS,
  'indopacklestari56@gmail.com',
]);

exports.pengingatHarian = onSchedule(
  { schedule: '0 7 * * *', timeZone: 'Asia/Jakarta', region: 'asia-southeast2', maxInstances: 10 },
  async () => {
    const db = getFirestore();
    const ambil = async (k) => (await db.collection(k).get()).docs.map((d) => ({ id: d.id, ...d.data() }));
    const [tasks, products, debts, invoices, payments, taskRefs, customers, kas, tokens] = await Promise.all(
      ['production_tasks', 'products', 'debts', 'invoices', 'payments', 'task_invoice_refs', 'customers',
        'cashflow_transactions', 'fcm_tokens'].map(ambil),
    );
    const staf = (await db.collection('staf').doc('daftar').get()).data()?.emails || {};
    const hari = new Date(Date.now() + 7 * 3600 * 1000).toISOString().slice(0, 10); // tanggal WIB
    const pesan = susunPesan({ tasks, products, debts, invoices, payments, taskRefs, customers, kas }, hari);

    const mati = [];
    for (const t of tokens) {
      const r = ringkas(pesanUntuk(t.email, pesan, staf));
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

/**
 * Callable Cloud Function tandaUpload.
 * Mengembalikan signature upload Cloudinary setelah memverifikasi:
 * 1. Login staf & App Check
 * 2. Batas 60 upload per jam per user (disimpan di Firestore batas_upload/{uid})
 * 3. Ekstensi file (jpg, jpeg, png, pdf) dan ukuran file <= 5 MB
 */
exports.tandaUpload = onCall(
  { region: 'asia-southeast2', maxInstances: 10 },
  async (request) => {
    // 1. Verifikasi autentikasi staf
    if (!request.auth || !request.auth.token?.email) {
      throw new HttpsError('unauthenticated', 'Wajib login untuk meminta tanda tangan upload.');
    }
    const email = request.auth.token.email.toLowerCase();
    const db = getFirestore();

    const stafDaftar = (await db.collection('staf').doc('daftar').get()).data()?.emails || {};
    const isStaf = EMAIL_TETAP.has(email) || (email in stafDaftar && request.auth.token.email_verified === true);
    if (!isStaf) {
      throw new HttpsError('permission-denied', 'Hanya staf Indopack yang diizinkan mengunggah file.');
    }

    // App Check: catat jika token App Check hilang saat masa transisi
    if (!request.app) {
      console.warn(`[AppCheck] Panggilan tandaUpload tanpa AppCheck dari ${email}`);
    }

    // 2. Validasi file
    const { filename, format, sizeBytes, folder = 'indopack' } = request.data || {};
    const validasi = validasiFile({ filename, format, sizeBytes });
    if (!validasi.valid) {
      throw new HttpsError('invalid-argument', validasi.pesan);
    }

    // 3. Batasi kuota upload per jam per user di Firestore batas_upload/{uid}
    const uid = request.auth.uid;
    const batasRef = db.collection('batas_upload').doc(uid);
    const snap = await batasRef.get();
    const hasilBatas = cekBatasUpload(snap.data(), Date.now());
    if (!hasilBatas.boleh) {
      throw new HttpsError('resource-exhausted', hasilBatas.pesan);
    }

    await batasRef.set({
      count: hasilBatas.nextCount,
      windowStart: hasilBatas.nextWindowStart,
      email,
      terakhirDiperbarui: Date.now(),
    }, { merge: true });

    // 4. Buat signature Cloudinary
    const timestamp = Math.floor(Date.now() / 1000);
    const apiKey = process.env.CLOUDINARY_API_KEY || '';
    const apiSecret = process.env.CLOUDINARY_API_SECRET;
    if (!apiSecret) {
      throw new HttpsError('failed-precondition', 'Server belum memiliki konfigurasi CLOUDINARY_API_SECRET.');
    }

    const signature = buatSignature({ timestamp, folder, apiSecret });
    return {
      signature,
      timestamp,
      apiKey,
      cloudName: process.env.CLOUDINARY_CLOUD_NAME || 'kznivbf4',
      folder,
    };
  },
);

/**
 * Callable Cloud Function buatAkunStafAdmin (Admin SDK).
 * Memungkinkan owner membuat akun staf bahkan jika "user sign-up" dimatikan di Firebase Console.
 */
exports.buatAkunStafAdmin = onCall(
  { region: 'asia-southeast2', maxInstances: 10 },
  async (request) => {
    if (!request.auth || !request.auth.token?.email) {
      throw new HttpsError('unauthenticated', 'Wajib login.');
    }
    const callerEmail = request.auth.token.email.toLowerCase();
    if (!OWNER_EMAILS.has(callerEmail)) {
      throw new HttpsError('permission-denied', 'Hanya Owner yang dapat membuat akun staf baru.');
    }
    const emailBaru = String(request.data?.email || '').trim().toLowerCase();
    if (!emailBaru || !emailBaru.includes('@')) {
      throw new HttpsError('invalid-argument', 'Format email tidak valid.');
    }
    const auth = getAuth();
    let user;
    let baru = true;
    try {
      user = await auth.createUser({
        email: emailBaru,
        emailVerified: false,
      });
    } catch (e) {
      if (e.code === 'auth/email-already-exists') {
        user = await auth.getUserByEmail(emailBaru);
        baru = false;
      } else {
        throw new HttpsError('internal', `Gagal membuat akun staf: ${e.message}`);
      }
    }
    const resetLink = await auth.generatePasswordResetLink(emailBaru);
    return { success: true, baru, uid: user.uid, resetLink };
  },
);

async function ambilTanggalTutupBuku(db) {
  const snap = await db.collection('system').doc('tutup_buku').get();
  return snap.exists ? snap.data()?.tanggalKunci || null : null;
}

/**
 * Trigger Firestore I10: Posting jurnal penjualan & HPP otomatis saat invoice berubah/terkirim.
 */
exports.postingJurnalOtomatis = onDocumentWritten(
  { document: 'invoices/{invoiceId}', region: 'asia-southeast2', maxInstances: 10 },
  async (event) => {
    const after = event.data?.after;
    if (!after || !after.exists) return null;
    const inv = after.data();
    if (!inv || inv.statusApproval !== 'Disetujui' || !inv.tanggalKirim) return null;

    const db = getFirestore();
    const itemsSnap = await db
      .collection('invoice_items')
      .where('invoiceId', '==', event.params.invoiceId)
      .get();
    const items = itemsSnap.docs.map((d) => d.data());
    const rencana = buatJurnalInvoiceServer(event.params.invoiceId, inv, items);
    if (rencana.length === 0) return null;

    const tanggalKunci = await ambilTanggalTutupBuku(db);
    return prosesJurnalDokumen(db, { rencana, tanggalKunci });
  },
);

/**
 * Trigger Firestore I10: Posting jurnal kas otomatis saat transaksi kas ditulis/disetujui.
 */
exports.postingJurnalKasOtomatis = onDocumentWritten(
  { document: 'cashflow_transactions/{txId}', region: 'asia-southeast2', maxInstances: 10 },
  async (event) => {
    const after = event.data?.after;
    if (!after || !after.exists) return null;
    const tx = after.data();
    const rencana = buatJurnalKasServer(event.params.txId, tx);
    if (rencana.length === 0) return null;

    const db = getFirestore();
    const tanggalKunci = await ambilTanggalTutupBuku(db);
    return prosesJurnalDokumen(db, {
      rencana,
      tanggalKunci,
      pembuat: 'server:postingJurnalKasOtomatis',
    });
  },
);
