// Opname berkala (Odoo: cycle count): barang dihitung bergilir, yang laris lebih sering.
import 'dart:math' as math;

import 'entities.dart';
import 'indopack_repository.dart';

const hariOpnameLaris = 7, hariOpnameBiasa = 30;
const _hariPenjualan = 30;
const _porsiLaris = 0.2;

/// 20% barang dengan pengeluaran terbanyak dalam 30 hari terakhir.
Set<String> barangLaris(Iterable<ProductEntity> barang, Iterable<StockMovementEntity> mutasi, DateTime hariIni) {
  final kode = barang.map((p) => p.kodeBarang).toSet();
  final sejak = hariIni.subtract(const Duration(days: _hariPenjualan)).millisecondsSinceEpoch;
  final keluar = <String, int>{};
  for (final m in mutasi) {
    if (m.tipe == 'KELUAR' && m.timestamp >= sejak && kode.contains(m.kodeBarang)) {
      keluar[m.kodeBarang] = (keluar[m.kodeBarang] ?? 0) + m.qty.abs();
    }
  }
  final urut = keluar.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
  return urut.take(math.max(1, (kode.length * _porsiLaris).ceil())).map((e) => e.key).toSet();
}

class JadwalOpname {
  const JadwalOpname({required this.produk, required this.laris, required this.hariSejakDihitung});
  final ProductEntity produk;
  final bool laris;

  /// null = belum pernah dihitung.
  final int? hariSejakDihitung;
}

/// Barang berstok yang sudah waktunya dihitung: yang laris dulu, lalu yang paling lama tidak dihitung.
List<JadwalOpname> jadwalOpname(Iterable<ProductEntity> barang, Iterable<StockMovementEntity> mutasi, DateTime hariIni) {
  final laris = barangLaris(barang, mutasi, hariIni);
  final tgl = DateTime(hariIni.year, hariIni.month, hariIni.day);
  final hasil = <JadwalOpname>[];
  for (final p in barang.where((p) => p.stockQty > 0)) {
    final terakhir = DateTime.tryParse(p.opnameTerakhir ?? '');
    final hari = terakhir == null ? null : tgl.difference(terakhir).inDays;
    final isLaris = laris.contains(p.kodeBarang);
    if (hari == null || hari >= (isLaris ? hariOpnameLaris : hariOpnameBiasa)) {
      hasil.add(JadwalOpname(produk: p, laris: isLaris, hariSejakDihitung: hari));
    }
  }
  int umur(JadwalOpname j) => j.hariSejakDihitung ?? 1 << 30;
  return hasil
    ..sort((a, b) {
      if (a.laris != b.laris) return a.laris ? -1 : 1;
      return umur(b).compareTo(umur(a));
    });
}

extension OpnameBerkalaRepo on IndopackRepository {
  List<JadwalOpname> jadwalOpnameHariIni([DateTime? hariIni]) =>
      jadwalOpname(getAllProducts(), db.stockMovements, hariIni ?? DateTime.now());
}
