/// Hitung harga bersih supplier per pcs bagus setelah diskon penawaran, ongkir per pcs, dan koreksi reject QC.
double hargaBersih({
  required double harga,
  double diskonPersen = 0,
  double ongkirPerPcs = 0,
  double? rejectPersen,
}) {
  final hargaSetelahDiskon = harga * (1 - diskonPersen / 100);
  final sebelumReject = hargaSetelahDiskon + ongkirPerPcs;
  final faktorBagus = 1 - ((rejectPersen ?? 0).clamp(0, 99) / 100);
  return sebelumReject / faktorBagus;
}
