// Status pesanan setelah uang masuk/keluar. Pembayaran hanya mengubah status tahap bayar
// (Diproses → DP → Lunas); tahap pengiriman (Siap Kirim, Dikirim, Selesai) dan Batal tidak ditimpa.

const _tahapKirim = {'siap kirim', 'dikirim', 'selesai', 'batal', 'dibatalkan'};

/// [sekarang] = status saat ini, [sisa] = sisa tagihan, [dibayar] = total bersih yang sudah dibayar.
String statusSetelahBayar(String sekarang, {required double sisa, required double dibayar}) {
  if (_tahapKirim.contains(sekarang.trim().toLowerCase())) return sekarang;
  if (sisa <= 0.0) return 'Lunas';
  return dibayar > 0.0 ? 'DP' : 'Diproses';
}
