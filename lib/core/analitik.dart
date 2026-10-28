// Data grafik dashboard (owner 2026-10-28): setiap kartu ringkasan bisa dibuka jadi grafik + filter periode,
// dibandingkan dengan periode sebelumnya (Odoo: tampilan grafik dengan filter & perbandingan periode).
import 'akuntansi.dart' show normalTanggal;
import 'helpers.dart' show KATEGORI_SALDO_AWAL, KATEGORI_TRANSFER_INTERNAL;
import 'indopack_repository.dart';

enum JenisGrafik {
  penjualan('Penjualan'),
  labaKotor('Laba kotor'),
  arusKas('Arus kas'),
  piutang('Umur piutang'),
  nilaiStok('Nilai stok'),
  produksi('Produksi');

  const JenisGrafik(this.judul);
  final String judul;

  /// Deret waktu punya filter periode & pembanding. Piutang dan nilai stok = posisi saat ini.
  bool get deretWaktu => this != piutang && this != nilaiStok;

  /// Satuan nilai: rupiah atau pcs.
  bool get rupiah => this != produksi;
}

enum PeriodeGrafik {
  hari7('7 hari'),
  hari30('30 hari'),
  bulan3('3 bulan'),
  bulan12('12 bulan');

  const PeriodeGrafik(this.label);
  final String label;
}

class SeriGrafik {
  SeriGrafik({
    required this.label,
    required this.nilai,
    this.nilai2,
    required this.total,
    this.totalSebelum,
    this.rincian = const [],
    this.keterangan,
  });

  final List<String> label;
  final List<double> nilai;

  /// Deret kedua (arus kas: uang keluar).
  final List<double>? nilai2;
  final double total;
  final double? totalSebelum;
  final List<(String, double)> rincian;
  final String? keterangan;

  /// Perubahan terhadap periode sebelumnya (0.25 = naik 25%); null bila tidak ada pembanding.
  double? get perubahan => totalSebelum == null || totalSebelum!.abs() < 0.5 ? null : (total - totalSebelum!) / totalSebelum!.abs();
}

const _bulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

/// Titik grafik: [mulai, akhir) + label. 7/30 hari per hari, 3 bulan per minggu, 12 bulan per bulan.
List<(DateTime, DateTime, String)> emberGrafik(PeriodeGrafik p, DateTime now) {
  final hari = DateTime(now.year, now.month, now.day);
  String tgl(DateTime d) => '${d.day} ${_bulan[d.month - 1]}';
  switch (p) {
    case PeriodeGrafik.hari7:
    case PeriodeGrafik.hari30:
      final n = p == PeriodeGrafik.hari7 ? 7 : 30;
      return [
        for (var i = n - 1; i >= 0; i--)
          (DateTime(hari.year, hari.month, hari.day - i), DateTime(hari.year, hari.month, hari.day - i + 1), tgl(DateTime(hari.year, hari.month, hari.day - i))),
      ];
    case PeriodeGrafik.bulan3:
      return [
        for (var i = 12; i >= 0; i--)
          (DateTime(hari.year, hari.month, hari.day - i * 7 - 6), DateTime(hari.year, hari.month, hari.day - i * 7 + 1), tgl(DateTime(hari.year, hari.month, hari.day - i * 7 - 6))),
      ];
    case PeriodeGrafik.bulan12:
      return [
        for (var i = 11; i >= 0; i--)
          (DateTime(now.year, now.month - i, 1), DateTime(now.year, now.month - i + 1, 1), _bulan[DateTime(now.year, now.month - i, 1).month - 1]),
      ];
  }
}

SeriGrafik hitungGrafik(IndopackRepository r, JenisGrafik j, PeriodeGrafik p, {DateTime? sekarang}) {
  final now = sekarang ?? DateTime.now();
  final s = r.db.store;
  final ember = emberGrafik(p, now);
  final awal = ember.first.$1, akhir = ember.last.$2;
  final sebelumAwal = awal.subtract(akhir.difference(awal));
  DateTime? tgl(String t) => DateTime.tryParse(normalTanggal(t));
  bool di(DateTime? d, DateTime a, DateTime b) => d != null && !d.isBefore(a) && d.isBefore(b);
  String namaCust(String id) {
    final c = s.customers[id];
    return (c?.namaBisnis ?? '').trim().isNotEmpty ? c!.namaBisnis! : (c?.namaCustomer ?? id);
  }

  List<(String, double)> teratas(Map<String, double> m, [int n = 8]) =>
      [for (final e in (m.entries.where((e) => e.value.abs() > 0.5).toList()..sort((a, b) => b.value.compareTo(a.value))).take(n)) (e.key, e.value)];
  double jumlah(List<(DateTime?, double)> data, DateTime a, DateTime b) => data.where((x) => di(x.$1, a, b)).fold(0.0, (t, x) => t + x.$2);

  SeriGrafik deret(List<(DateTime?, double)> data, Map<String, double> rincian, {List<(DateTime?, double)>? data2, String? ket}) {
    final nilai = [for (final e in ember) jumlah(data, e.$1, e.$2)];
    final nilai2 = data2 == null ? null : [for (final e in ember) jumlah(data2, e.$1, e.$2)];
    double bersih(DateTime a, DateTime b) => jumlah(data, a, b) - (data2 == null ? 0.0 : jumlah(data2, a, b));
    return SeriGrafik(
      label: [for (final e in ember) e.$3],
      nilai: nilai,
      nilai2: nilai2,
      total: bersih(awal, akhir),
      totalSebelum: bersih(sebelumAwal, awal),
      rincian: teratas(rincian),
      keterangan: ket,
    );
  }

  final sah = s.invoices.values.where((i) => i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal').toList();
  switch (j) {
    case JenisGrafik.penjualan:
      final rincian = <String, double>{};
      for (final i in sah.where((i) => di(tgl(i.tanggal), awal, akhir))) {
        rincian.update(namaCust(i.customerId), (v) => v + i.totalAkhir, ifAbsent: () => i.totalAkhir);
      }
      return deret([for (final i in sah) (tgl(i.tanggal), i.totalAkhir)], rincian, ket: 'Nilai invoice yang disetujui. Rincian: customer terbesar di periode ini.');

    case JenisGrafik.labaKotor:
      final tanggalInv = {for (final i in sah) i.id: tgl(i.tanggal)};
      // Harga termasuk PPN: laba dihitung dari DPP.
      final faktorDpp = {for (final i in sah) i.id: i.faktorDpp};
      final data = <(DateTime?, double)>[];
      final rincian = <String, double>{};
      for (final it in s.invoiceItems.values.where((it) => tanggalInv.containsKey(it.invoiceId))) {
        final modal = it.modalAktualPerPcs() > 0 ? it.modalAktualPerPcs() : (s.products[it.kodeBarang]?.hargaBeli ?? 0);
        final laba = (it.hargaSatuan * (faktorDpp[it.invoiceId] ?? 1.0) - modal) * it.qty;
        final t = tanggalInv[it.invoiceId];
        data.add((t, laba));
        if (di(t, awal, akhir)) rincian.update(it.namaBarang, (v) => v + laba, ifAbsent: () => laba);
      }
      return deret(data, rincian, ket: 'Harga jual dikurangi modal FIFO per baris pesanan. Rincian: barang paling menguntungkan.');

    case JenisGrafik.arusKas:
      final kas = s.cashflowTransactions.values.where((t) =>
          !const {'Ditolak', 'Menunggu Persetujuan', 'PENDING', 'REJECTED'}.contains(t.statusApproval) &&
          t.kategori != KATEGORI_TRANSFER_INTERNAL &&
          t.kategori != KATEGORI_SALDO_AWAL);
      final rincian = <String, double>{};
      for (final t in kas.where((t) => t.tipe == 'KELUAR' && di(tgl(t.tanggal), awal, akhir))) {
        rincian.update(t.kategori, (v) => v + t.nominal, ifAbsent: () => t.nominal);
      }
      return deret(
        [for (final t in kas.where((t) => t.tipe == 'MASUK')) (tgl(t.tanggal), t.nominal)],
        rincian,
        data2: [for (final t in kas.where((t) => t.tipe == 'KELUAR')) (tgl(t.tanggal), t.nominal)],
        ket: 'Uang masuk vs keluar (tanpa saldo awal & pindah rekening). Total = selisih. Rincian: pengeluaran per kategori.',
      );

    case JenisGrafik.piutang:
      const kelompok = ['0–30 hari', '31–60 hari', '61–90 hari', '> 90 hari'];
      final nilai = List<double>.filled(4, 0);
      final rincian = <String, double>{};
      final dibayar = <String, double>{};
      for (final pay in s.payments.values) {
        dibayar.update(pay.invoiceId, (v) => v + pay.jumlah, ifAbsent: () => pay.jumlah);
      }
      void tambah(String? tanggal, double sisa, String siapa) {
        if (sisa <= 0.5) return;
        final umur = now.difference(tgl(tanggal ?? '') ?? now).inDays;
        nilai[umur <= 30 ? 0 : (umur <= 60 ? 1 : (umur <= 90 ? 2 : 3))] += sisa;
        rincian.update(siapa, (v) => v + sisa, ifAbsent: () => sisa);
      }

      for (final i in sah) {
        tambah(i.tanggal, i.totalAkhir - (dibayar[i.id] ?? 0), namaCust(i.customerId));
      }
      for (final h in s.hutangPiutangs.values.where((h) => h.tipe == 'PIUTANG' && h.status != 'Lunas')) {
        tambah(h.tanggal, r.sisaHutangPiutang(h), h.pihak);
      }
      return SeriGrafik(
        label: kelompok,
        nilai: nilai,
        total: nilai.fold(0.0, (a, b) => a + b),
        rincian: teratas(rincian),
        keterangan: 'Sisa tagihan menurut umur sejak tanggal invoice. Rincian: customer dengan piutang terbesar.',
      );

    case JenisGrafik.nilaiStok:
      final perKategori = <String, double>{};
      final perBarang = <String, double>{};
      for (final b in r.db.stockBatches.where((b) => b.qtyTersisa > 0)) {
        final p = s.products[b.kodeBarang];
        final v = b.qtyTersisa * b.hargaBeliPabrik;
        final kat = (p?.kategori ?? '').trim().isEmpty ? 'Lainnya' : p!.kategori;
        perKategori.update(kat, (x) => x + v, ifAbsent: () => v);
        perBarang.update(p?.namaBarang ?? b.kodeBarang, (x) => x + v, ifAbsent: () => v);
      }
      final kat = teratas(perKategori, 12);
      return SeriGrafik(
        label: [for (final k in kat) k.$1],
        nilai: [for (final k in kat) k.$2],
        total: perKategori.values.fold(0.0, (a, b) => a + b),
        rincian: teratas(perBarang, 10),
        keterangan: 'Valuasi FIFO: sisa tiap batch × harga beli batch itu (sama dengan Persediaan di Neraca).',
      );

    case JenisGrafik.produksi:
      final selesai = s.productionTasks.values.where((t) => t.status.toLowerCase() == 'selesai' && t.selesaiTimestamp != null).toList();
      DateTime waktu(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
      final dalam = selesai.where((t) => di(waktu(t.selesaiTimestamp!), awal, akhir)).toList();
      final tepat = dalam.where((t) {
        final dl = IndopackRepository.deadlineWaktu(t);
        return dl == null || !waktu(t.selesaiTimestamp!).isAfter(dl);
      }).length;
      final rincian = <String, double>{};
      for (final t in dalam) {
        final o = (t.operator ?? '').trim().isEmpty ? 'Tanpa operator' : t.operator!;
        rincian.update(o, (v) => v + t.qtyTarget, ifAbsent: () => t.qtyTarget.toDouble());
      }
      return deret(
        [for (final t in selesai) (waktu(t.selesaiTimestamp!), t.qtyTarget.toDouble())],
        rincian,
        ket: dalam.isEmpty
            ? 'Pcs selesai disablon. Rincian: per operator.'
            : 'Pcs selesai disablon · ${(tepat * 100 / dalam.length).round()}% tugas tepat waktu (${dalam.length} tugas). Rincian: per operator.',
      );
  }
}
