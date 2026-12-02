// Data grafik dashboard (owner 2026-10-28): setiap kartu ringkasan bisa dibuka jadi grafik + filter periode,
// dibandingkan dengan periode sebelumnya (Odoo: tampilan grafik dengan filter & perbandingan periode).
import 'akuntansi.dart' show normalTanggal;
import 'helpers.dart' show KATEGORI_TRANSFER_INTERNAL, dihitungDiLaba, normalisasiKategoriKas;
import 'indopack_repository.dart';

enum JenisGrafik {
  penjualan('Penjualan'),
  labaKotor('Laba kotor'),
  arusKas('Arus kas'),
  piutang('Umur piutang'),
  nilaiStok('Nilai stok'),
  produksi('Produksi'),
  modalTerjual('Modal terjual'),
  kasMasuk('Kas masuk'),
  pengeluaran('Pengeluaran'),
  labaKas('Laba kas'),
  saldoKas('Saldo kas & bank'),
  hutang('Umur hutang');

  const JenisGrafik(this.judul);
  final String judul;

  /// Deret waktu punya filter periode & pembanding. Piutang dan nilai stok = posisi saat ini.
  bool get deretWaktu => this != piutang && this != nilaiStok && this != hutang;

  /// Satuan nilai: rupiah atau pcs.
  bool get rupiah => this != produksi;
}

enum PeriodeGrafik {
  hariIni('Hari ini'),
  hari7('7 hari'),
  hari30('30 hari'),
  bulanIni('Bulan ini'),
  bulan3('3 bulan'),
  bulan12('12 bulan'),
  tahunIni('Tahun ini');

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
    case PeriodeGrafik.hariIni:
      return [(hari, DateTime(hari.year, hari.month, hari.day + 1), tgl(hari))];
    case PeriodeGrafik.hari7:
    case PeriodeGrafik.hari30:
      final n = p == PeriodeGrafik.hari7 ? 7 : 30;
      return [
        for (var i = n - 1; i >= 0; i--)
          (DateTime(hari.year, hari.month, hari.day - i), DateTime(hari.year, hari.month, hari.day - i + 1), tgl(DateTime(hari.year, hari.month, hari.day - i))),
      ];
    case PeriodeGrafik.bulanIni:
      return [
        for (var d = 1; d <= hari.day; d++)
          (DateTime(now.year, now.month, d), DateTime(now.year, now.month, d + 1), tgl(DateTime(now.year, now.month, d))),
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
    case PeriodeGrafik.tahunIni:
      return [
        for (var m = 1; m <= now.month; m++)
          (DateTime(now.year, m, 1), DateTime(now.year, m + 1, 1), _bulan[m - 1]),
      ];
  }
}

List<(DateTime, DateTime, String)> _emberRentang(DateTime mulai, DateTime akhir) {
  final start = DateTime(mulai.year, mulai.month, mulai.day);
  final end = DateTime(akhir.year, akhir.month, akhir.day);
  final days = end.difference(start).inDays + 1;
  String tgl(DateTime d) => '${d.day} ${_bulan[d.month - 1]}';
  if (days <= 35) {
    return [
      for (var i = 0; i < days; i++)
        (DateTime(start.year, start.month, start.day + i), DateTime(start.year, start.month, start.day + i + 1), tgl(DateTime(start.year, start.month, start.day + i))),
    ];
  }
  final out = <(DateTime, DateTime, String)>[];
  var cur = start;
  while (!cur.isAfter(end)) {
    final next = cur.add(const Duration(days: 7));
    final cap = next.isAfter(end.add(const Duration(days: 1))) ? end.add(const Duration(days: 1)) : next;
    out.add((cur, cap, tgl(cur)));
    cur = cap;
  }
  return out;
}

SeriGrafik hitungGrafik(IndopackRepository r, JenisGrafik j, PeriodeGrafik p, {DateTime? sekarang, DateTime? mulai, DateTime? akhirRentang}) {
  final now = sekarang ?? DateTime.now();
  final s = r.db.store;
  final ember = (mulai != null && akhirRentang != null) ? _emberRentang(mulai, akhirRentang) : emberGrafik(p, now);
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
  // Kas sah (sama dengan dashboard): tanpa yang ditolak / menunggu ACC.
  final kasSah = s.cashflowTransactions.values.where((t) => !const {'Ditolak', 'Menunggu Persetujuan', 'PENDING', 'REJECTED'}.contains(t.statusApproval)).toList();
  final kasPesanan = kasSah.where((t) => t.tipe == 'MASUK' && (t.invoiceId ?? '').isNotEmpty).toList();
  final biaya = kasSah.where((t) => t.tipe == 'KELUAR' && dihitungDiLaba(t.kategori)).toList();
  switch (j) {
    case JenisGrafik.modalTerjual:
      final tanggalInv = {for (final i in sah) i.id: tgl(i.tanggal)};
      final data = <(DateTime?, double)>[];
      final rincian = <String, double>{};
      for (final it in s.invoiceItems.values.where((it) => tanggalInv.containsKey(it.invoiceId))) {
        final modal = (it.modalAktualPerPcs() > 0 ? it.modalAktualPerPcs() : (s.products[it.kodeBarang]?.hargaBeli ?? 0)) * it.qty;
        final t = tanggalInv[it.invoiceId];
        data.add((t, modal));
        if (di(t, awal, akhir)) rincian.update(it.namaBarang, (v) => v + modal, ifAbsent: () => modal);
      }
      return deret(data, rincian, ket: 'Modal (HPP FIFO) barang yang terjual. Omzet = modal terjual + laba akrual. Rincian: per barang.');

    case JenisGrafik.kasMasuk:
      final rincian = <String, double>{};
      for (final t in kasPesanan.where((t) => di(tgl(t.tanggal), awal, akhir))) {
        final c = namaCust(s.invoices[t.invoiceId]?.customerId ?? '');
        rincian.update(c, (v) => v + t.nominal, ifAbsent: () => t.nominal);
      }
      return deret([for (final t in kasPesanan) (tgl(t.tanggal), t.nominal)], rincian,
          ket: 'Uang yang benar-benar masuk dari pesanan (DP & pelunasan). Rincian: per customer.');

    case JenisGrafik.pengeluaran:
      final rincian = <String, double>{};
      for (final t in biaya.where((t) => di(tgl(t.tanggal), awal, akhir))) {
        rincian.update(t.kategori, (v) => v + t.nominal, ifAbsent: () => t.nominal);
      }
      return deret([for (final t in biaya) (tgl(t.tanggal), t.nominal)], rincian,
          ket: 'Biaya yang dibayar (tanpa modal, transfer antar rekening, dan pembelian stok). Rincian: per kategori.');

    case JenisGrafik.labaKas:
      final rincian = <String, double>{};
      for (final t in biaya.where((t) => di(tgl(t.tanggal), awal, akhir))) {
        rincian.update(t.kategori, (v) => v + t.nominal, ifAbsent: () => t.nominal);
      }
      return deret([for (final t in kasPesanan) (tgl(t.tanggal), t.nominal)], rincian,
          data2: [for (final t in biaya) (tgl(t.tanggal), t.nominal)],
          ket: 'Kas masuk pesanan dikurangi pengeluaran. Total = laba kas. Rincian: pengeluaran terbesar.');

    case JenisGrafik.saldoKas:
      double saldoSampai(DateTime b) => kasSah.where((t) {
            final d = tgl(t.tanggal);
            return d != null && d.isBefore(b);
          }).fold(0.0, (a, t) => a + (t.tipe == 'MASUK' ? t.nominal : -t.nominal));
      final perRek = <String, double>{};
      for (final t in kasSah) {
        final k = (t.sumberDana ?? '').trim().isEmpty ? t.metodePembayaran : t.sumberDana!;
        final v = t.tipe == 'MASUK' ? t.nominal : -t.nominal;
        perRek.update(k, (x) => x + v, ifAbsent: () => v);
      }
      return SeriGrafik(
        label: [for (final e in ember) e.$3],
        nilai: [for (final e in ember) saldoSampai(e.$2)],
        total: saldoSampai(akhir),
        totalSebelum: saldoSampai(awal),
        rincian: teratas(perRek, 10),
        keterangan: 'Saldo semua rekening di akhir tiap titik. Rincian: saldo per rekening.',
      );

    case JenisGrafik.hutang:
      const kelompok = ['Belum jatuh tempo', 'Lewat 1–30 hari', 'Lewat 31–60 hari', 'Lewat > 60 hari'];
      final per = {for (final k in kelompok) k: 0.0};
      final perPihak = <String, double>{};
      final hariIni = DateTime(now.year, now.month, now.day);
      for (final h in s.hutangPiutangs.values.where((h) => h.tipe == 'HUTANG' && h.status == 'Belum Lunas')) {
        final sisa = r.sisaHutangPiutang(h);
        if (sisa <= 0.5) continue;
        final jt = tgl(h.jatuhTempo ?? '');
        final lewat = jt == null ? 0 : hariIni.difference(jt).inDays;
        final k = lewat <= 0 ? kelompok[0] : (lewat <= 30 ? kelompok[1] : (lewat <= 60 ? kelompok[2] : kelompok[3]));
        per[k] = per[k]! + sisa;
        perPihak.update(h.pihak, (v) => v + sisa, ifAbsent: () => sisa);
      }
      return SeriGrafik(
        label: kelompok,
        nilai: [for (final k in kelompok) per[k]!],
        total: per.values.fold(0.0, (a, b) => a + b),
        rincian: teratas(perPihak, 10),
        keterangan: 'Sisa hutang belum lunas menurut jatuh tempo. Rincian: per supplier / pihak.',
      );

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
          !const {'Ditolak', 'Menunggu Persetujuan', 'PENDING', 'REJECTED', 'Void', 'VOID'}.contains(t.statusApproval) &&
          t.kategori != KATEGORI_TRANSFER_INTERNAL);
      final rincian = <String, double>{};
      for (final t in kas.where((t) => t.tipe == 'KELUAR' && di(tgl(t.tanggal), awal, akhir))) {
        final kNorm = normalisasiKategoriKas(t.kategori);
        rincian.update(kNorm, (v) => v + t.nominal, ifAbsent: () => t.nominal);
      }
      return deret(
        [for (final t in kas.where((t) => t.tipe == 'MASUK')) (tgl(t.tanggal), t.nominal)],
        rincian,
        data2: [for (final t in kas.where((t) => t.tipe == 'KELUAR')) (tgl(t.tanggal), t.nominal)],
        ket: 'Uang masuk (termasuk saldo awal) vs keluar (tanpa pindah rekening). Total = arus kas bersih. Rincian: pengeluaran per kategori.',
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
