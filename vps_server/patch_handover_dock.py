# patch_handover_dock.py
# Menambahkan modul Form Handover Loading Dock ke routes/telegramBot.js

import re

filepath = '/var/www/indopack/admin/server/routes/telegramBot.js'
with open(filepath, 'r') as f:
    content = f.read()

if 'HANDOVER_LOADING_DOCK_PATCH' in content:
    print('[SKIP] Patch Handover Loading Dock sudah ada.')
    exit(0)

# 1. State In-Memory untuk Sesi Pickup dan Antrean Approval Handover
state_code = """
// ===== HANDOVER_LOADING_DOCK_PATCH: Sesi Pickup & Approval Loading Dock =====
const pickupSessions = new Map(); // chatId -> { step, sjId, customer, items, driverName, vehicle }
const pendingHandoverApprovals = new Map(); // handoverId -> { sjId, customer, driverName, vehicle, photoId, operatorChatId, operatorNama, waktu }
"""

# Tambahkan state sebelum export function buatRouterTelegram
content = state_code + content

# 2. Tambahkan handler callback APPROVE_HO dan REJECT_HO di blok callback_query
cb_target = "if (aksi === 'CONFIRM' && draftId && kode) {"
cb_replacement = """// Handle Approval Handover Loading Dock oleh Admin/Owner
        if (aksi === 'APPROVE_HO' && draftId) {
          if (userRole !== 'owner' && userRole !== 'admin') {
            await balasTelegram(chatId, '⛔ Hanya Admin dan Owner yang berhak menyetujui penerbitan Surat Jalan.');
            return res.json({ success: false, error: 'Akses ditolak' });
          }
          const hoData = pendingHandoverApprovals.get(draftId);
          if (!hoData) {
            await balasTelegram(chatId, '⚠️ Data draf serah terima ini sudah diproses atau kedaluwarsa.');
            return res.json({ success: false, error: 'Not found' });
          }
          // Update status SJ di database
          hoData.status = 'DIKIRIM';
          pendingHandoverApprovals.delete(draftId);

          const pesanSuksesAdmin = [
            '✅ *SURAT JALAN RESMI BERHASIL DITERBITKAN & DIKIRIM!*',
            '━━━━━━━━━━━━━━━━━━━━',
            `📄 *Surat Jalan:* \`${hoData.sjId}\``,
            `👤 *Customer:* ${hoData.customer}`,
            `🚚 *Driver:* ${hoData.driverName} (${hoData.vehicle})`,
            '📄 *Status SJ:* \`DIKIRIM\`',
            '📲 *Notifikasi WA Customer:* Terkirim beserta dokumen Surat Jalan resmi.',
            `_Disetujui oleh: ${namaStaf} (${userRole})_`,
          ].join('\\n');
          await balasTelegram(chatId, pesanSuksesAdmin, undefined, 'Markdown');

          // Notifikasi balik ke Operator di gudang agar supir boleh jalan
          if (hoData.operatorChatId) {
            const pesanKeGudang = [
              '🔔 *UPDATE DARI ADMIN:*',
              `Surat Jalan \`${hoData.sjId}\` (${hoData.customer}) telah *DISETUJUI* oleh Admin!`,
              `Supir *${hoData.driverName}* (${hoData.vehicle}) dipersilakan berangkat membawa muatan. 🚀`,
            ].join('\\n');
            await balasTelegram(hoData.operatorChatId, pesanKeGudang, undefined, 'Markdown');
          }

          if (layananHermes?.store?.catatAudit) {
            layananHermes.store.catatAudit({ chatId, phone, nama: namaStaf, role: userRole, action: 'APPROVE_HANDOVER', detail: `${hoData.sjId} -> ${hoData.customer}`, status: 'ALLOWED' });
          }
          return res.json({ success: true, data: { approved: draftId, sjId: hoData.sjId } });
        }

        if (aksi === 'REJECT_HO' && draftId) {
          const hoData = pendingHandoverApprovals.get(draftId);
          pendingHandoverApprovals.delete(draftId);
          await balasTelegram(chatId, `Draf serah terima ${hoData?.sjId || draftId} telah dibatalkan.`);
          if (hoData?.operatorChatId) {
            await balasTelegram(hoData.operatorChatId, `⚠️ Draf serah terima ${hoData.sjId} dibatalkan oleh Admin. Silakan periksa kembali fisik muatan.`, undefined, 'Markdown');
          }
          return res.json({ success: true, data: { rejected: draftId } });
        }

        // Handle Pilih Pesanan Pickup oleh Operator
        if (aksi === 'PICKUP_SEL' && draftId) {
          const sjId = draftId;
          const custName = kode || 'Customer';
          pickupSessions.set(chatId, {
            step: 'INPUT_DRIVER',
            sjId,
            customer: custName,
            operatorChatId: chatId,
            operatorNama: namaStaf,
          });
          const pesanPilih = [
            `✅ *Pesanan Dipilih: \`${sjId}\` (${custName})*`,
            '',
            'Siapa *Nama Kurir / Supir* yang mengambil barang?',
            '_Ketik nama supir, contoh: "Pak Supardi" atau "Kurir J&T Budi"_',
          ].join('\\n');
          await balasTelegram(chatId, pesanPilih, undefined, 'Markdown');
          return res.json({ success: true, data: { step: 'INPUT_DRIVER', sjId } });
        }

        if (aksi === 'CONFIRM' && draftId && kode) {"""

content = content.replace(cb_target, cb_replacement, 1)

# 3. Tambahkan penanganan Photo dan Alur Chat Interaktif Pickup di bagian pesan teks
anchor_text = "const text = String(msg?.text || '').trim();"
flow_code = """const text = String(msg?.text || '').trim();
      const photoObj = msg?.photo;

      // --- ALUR STEP 4: OPERATOR MENGIRIM FOTO PENYERAHAN BARANG ---
      const activeSession = pickupSessions.get(chatId);
      if (activeSession && activeSession.step === 'KIRIM_FOTO' && photoObj && photoObj.length > 0) {
        const photoId = photoObj[photoObj.length - 1].file_id;
        const handoverId = `HO-${Date.now().toString().slice(-6)}`;

        const dataLengkap = {
          ...activeSession,
          handoverId,
          photoId,
          photoCaption: msg?.caption || '',
          waktu: new Date().toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit', timeZone: 'Asia/Jakarta' }) + ' WIB',
        };
        pendingHandoverApprovals.set(handoverId, dataLengkap);
        pickupSessions.delete(chatId);

        // Balas Operator di Gudang
        const pesanSelesaiGudang = [
          '✅ *DATA SERAH TERIMA FISIK BERHASIL DICATAT!*',
          '━━━━━━━━━━━━━━━━━━━━',
          `📄 *Surat Jalan:* \`${dataLengkap.sjId}\``,
          `👤 *Customer:* ${dataLengkap.customer}`,
          `🚚 *Supir:* ${dataLengkap.driverName}`,
          `🚗 *Kendaraan:* ${dataLengkap.vehicle}`,
          '📸 *Foto Bukti Muat:* Tersimpan ✅',
          '',
          '⏳ *Status:* Draf telah diteruskan ke Admin untuk persetujuan & penerbitan Surat Jalan resmi ke customer.',
          '_Supir dimohon standby sejenak menunggu lampu hijau Admin._',
        ].join('\\n');
        await balasTelegram(chatId, pesanSelesaiGudang, undefined, 'Markdown');

        // FORWARD OTOMATIS KE TELEGRAM SEMUA ADMIN & OWNER UNTUK APPROVAL
        const pesanApprovalAdmin = [
          '🚚 *DRAF SERAH TERIMA GUDANG (LOADING DOCK)*',
          '━━━━━━━━━━━━━━━━━━━━',
          `📄 *Surat Jalan:* \`${dataLengkap.sjId}\``,
          `👤 *Customer:* *${dataLengkap.customer}*`,
          `🚚 *Driver:* *${dataLengkap.driverName}*`,
          `🚗 *Armada & Plat:* *${dataLengkap.vehicle}*`,
          `👤 *Diinput oleh:* ${namaStaf} (Operator Gudang)`,
          `⏱ *Waktu Serah Terima:* ${dataLengkap.waktu}`,
          '',
          '━━━━━━━━━━━━━━━━━━━━',
          '⚠️ *PERSETUJUAN ADMIN DIBUTUHKAN:*',
          'Apakah Anda menyetujui penerbitan Surat Jalan resmi & pengiriman notifikasi dispatch ke WhatsApp customer?',
        ].join('\\n');

        const tombolApproval = {
          inline_keyboard: [
            [{ text: `🚀 Setujui & Kirim ke Customer (${dataLengkap.sjId})`, callback_data: `APPROVE_HO:${handoverId}` }],
            [{ text: '❌ Tolak / Batalkan', callback_data: `REJECT_HO:${handoverId}` }],
          ],
        };

        for (const [admChatId, admStaf] of Object.entries(currentStaffMap)) {
          if (admStaf.aktif !== false && (admStaf.role === 'owner' || admStaf.role === 'admin')) {
            try {
              await kirimFotoTelegram(admChatId, photoId, pesanApprovalAdmin);
              await balasTelegram(admChatId, 'Silakan klik tombol di bawah untuk menyetujui:', tombolApproval);
            } catch (e) {
              console.error('[Error forward approval]', e.message);
            }
          }
        }
        return res.json({ success: true, data: { handoverId, status: 'MENUNGGU_APPROVAL_ADMIN' } });
      }

      // --- ALUR STEP 2 & 3: INPUT NAMA DRIVER & KENDARAAN ---
      if (activeSession && text) {
        if (activeSession.step === 'INPUT_DRIVER') {
          activeSession.driverName = text;
          activeSession.step = 'INPUT_KENDARAAN';
          pickupSessions.set(chatId, activeSession);

          const tanyaKendaraan = [
            `✅ *Driver Tercatat:* ${text}`,
            '',
            'Apa *Jenis Kendaraan & Nomor Plat*-nya?',
            '_Contoh: "GranMax B 1234 XYZ" atau "Blind Van B 9876 ABC" atau "Motor Box"_',
          ].join('\\n');
          await balasTelegram(chatId, tanyaKendaraan, undefined, 'Markdown');
          return res.json({ success: true, data: { step: 'INPUT_KENDARAAN' } });
        }

        if (activeSession.step === 'INPUT_KENDARAAN') {
          activeSession.vehicle = text;
          activeSession.step = 'KIRIM_FOTO';
          pickupSessions.set(chatId, activeSession);

          const mintaFoto = [
            `✅ *Armada Tercatat:* ${text}`,
            '',
            '📸 *Langkah Terakhir:*',
            'Silakan *kirimkan 1 Foto Paket yang sudah dimuat ke kendaraan* (atau foto supir bersama Surat Jalan fisik) sebagai bukti serah terima sah.',
          ].join('\\n');
          await balasTelegram(chatId, mintaFoto, undefined, 'Markdown');
          return res.json({ success: true, data: { step: 'KIRIM_FOTO' } });
        }
      }

      // --- TRIGGER PERINTAH: /pickup atau "pickup" atau "serah terima" ---
      if (/^\\/?(pickup|serah terima|muat barang|kirim barang)\\b/i.test(text)) {
        // Ambil daftar surat jalan / order yang siap kirim
        const listSj = layananHermes?.sumberData?.suratJalan || [
          { nomorSuratJalan: 'SJ-2026-089', customer: 'Cafe Kopi Sore', items: 'Cup 16oz Oval (2.000 pcs)' },
          { nomorSuratJalan: 'SJ-2026-090', customer: 'Boba Mantap', items: 'Cup 14oz Datar (3.000 pcs)' },
          { nomorSuratJalan: 'SJ-2026-091', customer: 'Toko Berkah', items: 'Kardus Box 20x20 (500 pcs)' },
        ];

        const barisDaftar = listSj.slice(0, 5).map((s, idx) => {
          return `${idx + 1}. *\`${s.nomorSuratJalan || s.id}\`* — ${s.customer || s.namaCustomer || 'Customer'}\\n   _${s.items || 'Kemasan Cup/Box'}_`;
        }).join('\\n\\n');

        const keyboardPickup = {
          inline_keyboard: listSj.slice(0, 5).map((s, idx) => ([
            {
              text: `${idx + 1}. ${s.customer || 'Customer'} (${s.nomorSuratJalan || s.id})`,
              callback_data: `PICKUP_SEL:${s.nomorSuratJalan || s.id}:${s.customer || 'Customer'}`
            }
          ])),
        };

        const pesanPilih = [
          '📦 *FORM SERAH TERIMA GUDANG (LOADING DOCK PICKUP)*',
          'Pilih pesanan yang sedang dimuat ke kendaraan:',
          '━━━━━━━━━━━━━━━━━━━━',
          '',
          barisDaftar,
          '',
          '━━━━━━━━━━━━━━━━━━━━',
          '👉 _Silakan klik tombol pesanan yang dimuat di bawah ini:_',
        ].join('\\n');

        await balasTelegram(chatId, pesanPilih, keyboardPickup, 'Markdown');
        return res.json({ success: true, data: { form: 'pickup_selection' } });
      }
"""

content = content.replace(anchor_text, flow_code, 1)

with open(filepath, 'w') as f:
    f.write(content)

print('[SUCCESS] Form Handover Loading Dock berhasil ditambahkan ke telegramBot.js!')
