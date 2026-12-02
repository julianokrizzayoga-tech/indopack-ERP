/// Worker jadwal pickup independen dari chat Hermes.
/// - Tidak pernah memesan kurir sebelum `jadwalMs <= nowMs`.
/// - Klaim atomik mencegah dua worker memesan ganda.
/// - Bila respons booking hilang / worker crash di status `BOOKING_IN_PROGRESS`,
///   worker berikutnya hanya merekonsiliasi status ke provider.
export async function prosesAntreanPickup({
  store,
  nowMs = Date.now(),
  pesanKurir,
  cekStatusProvider = async () => null,
  onSuratJalanUpdated = null,
}) {
  const kandidat = store.ambilJobJatuhTempo(nowMs);
  const hasil = [];

  for (const job of kandidat) {
    if (job.status === 'SCHEDULED') {
      if (job.jadwalMs > nowMs) continue;
      const dapat = store.klaimJobPickup(job.bookingKey, nowMs);
      if (!dapat) continue; // Sudah diklaim worker lain
    }

    // BOOKING_IN_PROGRESS juga bisa berarti worker lain masih menunggu respons.
    const eksisting = await cekStatusProvider(job.bookingKey);
    if (eksisting && eksisting.orderId && eksisting.waybill) {
      const updated = store.tandaiJobBooked(job.bookingKey, {
        orderId: eksisting.orderId,
        resi: eksisting.waybill,
        nowMs,
      });
      if (onSuratJalanUpdated) {
        await onSuratJalanUpdated(updated);
      }
      hasil.push({ ...updated, reconciled: true });
      continue;
    }
    if (job.status === 'BOOKING_IN_PROGRESS') continue;

    try {
      const resp = await pesanKurir({
        bookingKey: job.bookingKey,
        suratJalanId: job.suratJalanId,
        kurir: job.kurir,
        layanan: job.layanan,
        jadwalMs: job.jadwalMs,
        modeJadwal: job.modeJadwal,
      });
      if (!resp || !resp.orderId || !resp.waybill) {
        throw new Error('Respons provider tidak lengkap (orderId/waybill kosong).');
      }
      const updated = store.tandaiJobBooked(job.bookingKey, {
        orderId: resp.orderId,
        resi: resp.waybill,
        nowMs,
      });
      if (onSuratJalanUpdated) {
        await onSuratJalanUpdated(updated);
      }
      hasil.push({ ...updated, reconciled: false });
    } catch (err) {
      // Tetap di BOOKING_IN_PROGRESS agar putaran berikutnya wajib rekonsiliasi ke provider dulu.
      store.tandaiJobGagalSementara(job.bookingKey, err?.message || String(err), nowMs);
      hasil.push({ bookingKey: job.bookingKey, status: 'BOOKING_IN_PROGRESS', error: err?.message || String(err) });
    }
  }

  return hasil;
}
