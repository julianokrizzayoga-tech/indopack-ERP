// Dashboard Command Center Bento V3 (IndoPack Mobile ERP UI · Stitch 03_Beranda_Command_Center).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/helpers.dart' show dihitungDiLaba;
import '../../core/indopack_repository.dart';
import '../../core/neraca_jurnal.dart';
import '../../core/payment_methods.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/bento_effects.dart';
import '../widgets/interactive_bank_wallet_stack.dart';
import '../widgets/stitch_exact_components.dart';
import 'galat_sinkron.dart';
import 'uang.dart' show catatKasSheet;

/// Pilihan rentang waktu Command Center.
enum Rentang { hari, kemarin, minggu, bulan, tahun, semua, pilih }

DateTimeRange? _rentangPilih;

extension on Rentang {
  String get label => switch (this) {
        Rentang.hari => 'Hari Ini',
        Rentang.kemarin => 'Kemarin',
        Rentang.minggu => 'Minggu Ini',
        Rentang.bulan => 'Bulan Ini (${bulanPendek[DateTime.now().month - 1]} ${DateTime.now().year})',
        Rentang.tahun => 'Tahun Ini (${DateTime.now().year})',
        Rentang.semua => 'Semua Waktu',
        Rentang.pilih => _rentangPilih == null
            ? 'Pilih Tanggal'
            : '${tglPendek(_rentangPilih!.start)} – ${tglPendek(_rentangPilih!.end)}',
      };

  ((String, String), (String, String)) range(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final (a, b) = switch (this) {
      Rentang.hari => (today, today),
      Rentang.kemarin => (today.subtract(const Duration(days: 1)), today.subtract(const Duration(days: 1))),
      Rentang.minggu => (today.subtract(Duration(days: today.weekday - 1)), today),
      Rentang.bulan => (DateTime(today.year, today.month), today),
      Rentang.tahun => (DateTime(today.year), today),
      Rentang.semua => (DateTime(2000), today),
      Rentang.pilih => (_rentangPilih?.start ?? today, _rentangPilih?.end ?? today),
    };
    final len = b.difference(a).inDays + 1;
    final pa = a.subtract(Duration(days: len));
    final pb = a.subtract(const Duration(days: 1));
    return ((isoTgl(a), isoTgl(b)), (isoTgl(pa), isoTgl(pb)));
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Rentang? _r;

  String _sapaan() {
    final jam = DateTime.now().hour;
    if (jam < 11) return 'Selamat Pagi';
    if (jam < 15) return 'Selamat Siang';
    if (jam < 19) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  @override
  Widget build(BuildContext context) {
    return Live(builder: (context) {
      final owner = gk.lihatSemua;
      final r = _r ?? (owner ? Rentang.bulan : Rentang.hari);
      return LiveFuture<_Dash>(
        load: () => _Dash.load(r),
        loading: const _Memuat(),
        builder: (context, d) {
          final profil = gk.db.store.companyProfile;
          final perusahaan = (profil != null && profil.namaPerusahaan.trim().isNotEmpty)
              ? profil.namaPerusahaan.trim()
              : 'PT IndoPack Lestari';
          final nama = gk.namaPanggil;
          final rekAktif = gk.rekening.all.where((m) => m.aktif).toList();
          final rekUtama = gk.rekening.utama ?? rekAktif.firstOrNull;

          return Scaffold(
            backgroundColor: StitchTokens.canvas,
            body: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 768),
                  child: RefreshIndicator(
                    color: StitchTokens.primary,
                    onRefresh: () async {
                      gk.ubahTampilan();
                    },
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
                      children: [
                        StitchTopAppBar(
                          greetingTitle: '${_sapaan()}, $nama',
                          subtitle: '$perusahaan · ${gk.peranLabel} · ${tglPendek(DateTime.now())}',
                          notifCount: d.notifTotal + d.approval,
                          avatarInitials: nama.isNotEmpty ? nama.substring(0, nama.length >= 2 ? 2 : 1) : 'IP',
                          onAvatarTap: () => pindahTab?.call(3),
                          syncOnline: gk.online,
                          syncPending: gk.syncState == SyncState.gagal ? 1 : 0,
                          onSyncTap: () => bukaRute(context, 'error_screen'),
                        ),
                        if (gk.syncState == SyncState.gagal) ...[
                          const SizedBox(height: 6),
                          const StatusSinkron(),
                        ],
                        if (!gk.online) ...[
                          const SizedBox(height: 10),
                          const GkBanner(
                            icon: Icons.cloud_off_rounded,
                            text: 'Mode offline aktif. Transaksi disimpan di HP dan dikirim saat online.',
                          ),
                        ],
                        const SizedBox(height: 10),
                        _ConciergePriorityCard(d, owner: owner),
                        const SizedBox(height: 10),
                        LiveFactoryActivityPill(
                          label: d.factoryStatusLabel,
                          progress: d.factoryProgress,
                          active: d.factoryActive,
                          onTap: () => pindahTab?.call(2),
                        ),
                        const SizedBox(height: 12),
                        _PeriodPickerPill(
                          selected: r,
                          onPick: () => _bukaPemilihRentang(context, r),
                        ),
                        const SizedBox(height: 12),
                        _StitchHeroCard(d, r, owner: owner),
                        if (owner) ...[
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                              child: BentoSparklineCard(
                                isIncome: true,
                                valueText: d.kasMasuk > 0 ? '+${rpRingkas(d.kasMasuk)}' : rpRingkas(0),
                                series: d.sparkMasuk,
                                onTap: () => bukaRute(context, 'cashflow'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: BentoSparklineCard(
                                isIncome: false,
                                valueText: d.uangKeluar > 0 ? '−${rpRingkas(d.uangKeluar)}' : rpRingkas(0),
                                series: d.sparkKeluar,
                                onTap: () => bukaRute(context, 'cashflow'),
                              ),
                            ),
                          ]),
                        ],
                        if (_butuhTindakan(d) > 0) ...[
                          const SizedBox(height: 12),
                          _ActionAlertStrip(d, owner: owner),
                        ],
                        const SizedBox(height: 12),
                        const _QuickShortcutsStrip(),
                        const SizedBox(height: 12),
                        _BentoKpiGrid(d, owner: owner),
                        const SizedBox(height: 12),
                        StockMovementSummaryCard(
                          masukHariIni: d.masukHariIniPcs,
                          keluarHariIni: d.keluarHariIniPcs,
                          masuk30Hari: d.masuk30HariPcs,
                          keluar30Hari: d.keluar30HariPcs,
                          batchMasukCount: d.mutasiMasukCount,
                          sjKeluarCount: d.sjKeluarCount,
                        ),
                        if (owner) ...[
                          const SizedBox(height: 12),
                          Interactive3DBankCardStack(
                            totalSaldo: d.saldo,
                            rekeningAktif: rekAktif,
                            rekeningUtama: rekUtama,
                            saldoPerRekening: d.saldoRekening,
                            onCatatKas: (rek) => catatKasSheet(context, rekeningAwal: rek),
                          ),
                          const SizedBox(height: 12),
                          TallCashflowBarChartCard(
                            labels: d.bulanLabel,
                            masuk: d.bulanMasuk,
                            keluar: d.bulanKeluar,
                            kategoriKeluar: d.kategoriKeluar,
                            totalKeluar: d.uangKeluar,
                            periodLabel: r.label,
                          ),
                          const SizedBox(height: 12),
                          GroupedTransactionLedgerCard(transactions: d.transaksiTerbaru),
                        ],
                        const SizedBox(height: 12),
                        _ActivityTimelineCard(d),
                        const SizedBox(height: 12),
                        RecentStockMutationCard(mutasi: d.mutasiTerbaru),
                        if (d.kosong) ...[
                          const SizedBox(height: 12),
                          const _HariPertama(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    });
  }

  Future<void> _bukaPemilihRentang(BuildContext context, Rentang current) async {
    final chosen = await showModalBottomSheet<Rentang>(
      context: context,
      backgroundColor: GK.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: GK.line, borderRadius: BorderRadius.circular(99)),
                ),
              ),
              const SizedBox(height: 14),
              Text('Pilih Periode', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: GK.ink)),
              const SizedBox(height: 10),
              for (final item in Rentang.values)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.pop(ctx, item),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: item == current ? GK.redSoft : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: item == current ? FontWeight.w700 : FontWeight.w500,
                            color: item == current ? GK.red : GK.ink,
                          ),
                        ),
                      ),
                      if (item == current) Icon(Icons.check_rounded, size: 18, color: GK.red),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !context.mounted) return;
    if (chosen == Rentang.pilih) {
      final n = DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(n.year, n.month, n.day),
        initialDateRange: _rentangPilih,
        helpText: 'Rentang Tanggal',
      );
      if (picked == null) return;
      _rentangPilih = picked;
    }
    setState(() => _r = chosen);
  }
}

int _butuhTindakan(_Dash d) =>
    d.approval + d.habis.length + d.tipis.length + d.telat + d.hutangLewat;

// ───────────────────────── Data ─────────────────────────

class _Dash {
  _Dash();

  bool kosong = false;
  double masuk = 0, masukSebelum = 0, kasMasuk = 0, uangKeluar = 0;
  int invoiceBaru = 0, suratJalan = 0, approval = 0, tugasAktif = 0, telat = 0;
  double piutang = 0, hutang = 0, saldo = 0, nilaiStok = 0;
  int piutangN = 0, poAktif = 0, hutangLewat = 0, sku = 0, notifTotal = 0;
  int masukHariIniPcs = 0, keluarHariIniPcs = 0, masuk30HariPcs = 0, keluar30HariPcs = 0;
  int mutasiMasukCount = 0, sjKeluarCount = 0;
  bool factoryActive = false;
  double factoryProgress = 0.0;
  String factoryStatusLabel = 'Pabrik Stand-by · Siap Produksi';

  List<ProductEntity> habis = [], tipis = [];
  List<double> bulanMasuk = [], bulanKeluar = [], sparkMasuk = [], sparkKeluar = [];
  List<String> bulanLabel = [];
  List<(String nama, double nominal, int persen)> kategoriKeluar = [];
  List<CashflowTransactionEntity> transaksiTerbaru = [];
  List<ActivityLogEntity> logTerbaru = [];
  List<StockMovementEntity> mutasiTerbaru = [];
  Map<String, double> saldoRekening = {};
  Neraca? neraca;

  static bool _di(String tgl, (String, String) r) {
    final t = normalTanggal(tgl);
    return t.compareTo(r.$1) >= 0 && t.compareTo(r.$2) <= 0;
  }

  static Future<_Dash> load(Rentang rentang) async {
    final d = _Dash();
    final repo = gk.repo;
    final s = gk.db.store;
    final now = DateTime.now();
    final (cur, prev) = rentang.range(now);

    final sah = s.invoices.values
        .where((i) => i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal')
        .toList();
    d.kosong = s.invoices.isEmpty && s.products.isEmpty;

    final dalam = sah.where((i) => _di(i.tanggal, cur)).toList();
    d.masuk = dalam.fold(0.0, (a, i) => a + i.totalAkhir);
    d.masukSebelum = sah.where((i) => _di(i.tanggal, prev)).fold(0.0, (a, i) => a + i.totalAkhir);
    d.invoiceBaru = s.invoices.values.where((i) => i.statusApproval != 'Draft' && _di(i.tanggal, cur)).length;
    d.suratJalan = s.suratJalans.values.where((j) => _di(j.tanggal, cur)).length;

    d.approval = s.invoices.values
            .where((i) => i.statusApproval == 'Menunggu Persetujuan' || i.statusApproval == 'PENDING')
            .length +
        s.cashflowTransactions.values
            .where((t) => t.statusApproval == 'Menunggu Persetujuan' || t.statusApproval == 'PENDING')
            .length;
    final tindakanList = (await repo.perluTindakan()).where((t) => t.jumlah > 0).toList();
    d.notifTotal = tindakanList.fold(0, (sum, t) => sum + t.jumlah);

    // Produksi Live Pill
    final aktif = repo.getActiveProductionTasks();
    d.tugasAktif = aktif.length;
    final jadwal = repo.susunJadwal(aktif, s.companyProfile);
    d.telat = jadwal.tugas.where((t) => t.rencana.telat).length;

    final sedangProses = aktif.where((t) => t.status == 'Proses').firstOrNull ?? aktif.firstOrNull;
    if (sedangProses != null) {
      d.factoryActive = sedangProses.status == 'Proses';
      final target = math.max(1, sedangProses.qtyTarget);
      d.factoryProgress = (sedangProses.qtyJadi / target).clamp(0.08, 1.0);
      final mesinTag = (sedangProses.mesin ?? '').isNotEmpty ? '${sedangProses.mesin} · ' : 'Produksi · ';
      d.factoryStatusLabel = '$mesinTag${sedangProses.namaBarang} (${angka(sedangProses.qtyTarget)} pcs)';
    } else if (s.productionTasks.isNotEmpty) {
      final totalTugas = s.productionTasks.length;
      final selesai = s.productionTasks.values.where((t) => t.status.toLowerCase() == 'selesai').length;
      d.factoryProgress = totalTugas > 0 ? (selesai / totalTugas).clamp(0.0, 1.0) : 0.0;
      d.factoryStatusLabel = 'Produksi Selesai ($selesai/$totalTugas tugas)';
    }

    // Piutang & Hutang
    final dibayar = <String, double>{};
    for (final p in s.payments.values) {
      dibayar[p.invoiceId] = (dibayar[p.invoiceId] ?? 0) + p.jumlah;
    }
    double sisa(InvoiceEntity i) => math.max(0.0, i.totalAkhir - (dibayar[i.id] ?? 0));

    for (final i in sah) {
      if (sisa(i) > 0.5) {
        d.piutang += sisa(i);
        d.piutangN++;
      }
    }
    for (final hp in s.hutangPiutangs.values.where((x) => x.status == 'Belum Lunas')) {
      if (hp.tipe == 'PIUTANG') {
        d.piutang += repo.sisaHutangPiutang(hp);
        d.piutangN++;
      }
      if (hp.tipe == 'HUTANG') {
        d.hutang += repo.sisaHutangPiutang(hp);
        if ((hp.jatuhTempo ?? '').isNotEmpty && normalTanggal(hp.jatuhTempo!).compareTo(isoTgl(now)) < 0) {
          d.hutangLewat++;
        }
      }
    }
    d.poAktif = s.purchaseOrders.values
        .where((po) => po.status != 'Diterima' && po.status != 'Batal')
        .length;

    // Arus kas & per rekening
    final kas = s.cashflowTransactions.values
        .where((t) => t.statusApproval != 'Ditolak' && t.statusApproval != 'Menunggu Persetujuan')
        .toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final rekAktif = gk.rekening.all.where((m) => m.aktif).toList();
    final rekUtama = gk.rekening.utama ?? rekAktif.firstOrNull;
    final perKategori = <String, double>{};

    for (final t in kas) {
      final delta = t.tipe == 'MASUK' ? t.nominal : -t.nominal;
      d.saldo += delta;

      PaymentMethod? target;
      for (final m in rekAktif) {
        if (m.cocok(t.metodePembayaran) || m.cocok(t.sumberDana)) {
          target = m;
          break;
        }
      }
      target ??= rekUtama;
      if (target != null) {
        d.saldoRekening[target.id] = (d.saldoRekening[target.id] ?? 0) + delta;
      }

      if (_di(t.tanggal, cur)) {
        if (t.tipe == 'MASUK' && dihitungDiLaba(t.kategori)) {
          d.kasMasuk += t.nominal;
        } else if (t.tipe == 'KELUAR' && dihitungDiLaba(t.kategori)) {
          d.uangKeluar += t.nominal;
          final kat = t.kategori.trim().isEmpty ? 'Lainnya' : t.kategori.trim();
          perKategori[kat] = (perKategori[kat] ?? 0) + t.nominal;
        }
      }
    }
    if (d.kasMasuk <= 0) {
      d.kasMasuk = s.payments.values.where((p) => _di(p.tanggal, cur)).fold(0.0, (a, p) => a + p.jumlah);
    }

    // Sparkline 7 hari terakhir (kas masuk vs keluar)
    for (var i = 6; i >= 0; i--) {
      final tglKey = isoTgl(now.subtract(Duration(days: i)));
      d.sparkMasuk.add(
        kas.where((t) => t.tipe == 'MASUK' && dihitungDiLaba(t.kategori) && normalTanggal(t.tanggal) == tglKey)
            .fold(0.0, (a, t) => a + t.nominal),
      );
      d.sparkKeluar.add(
        kas.where((t) => t.tipe == 'KELUAR' && dihitungDiLaba(t.kategori) && normalTanggal(t.tanggal) == tglKey)
            .fold(0.0, (a, t) => a + t.nominal),
      );
    }

    // Kategori pengeluaran donut
    if (d.uangKeluar > 0 && perKategori.isNotEmpty) {
      final sorted = perKategori.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final top = <(String, double)>[];
      double sisaLain = 0;
      for (var i = 0; i < sorted.length; i++) {
        if (i < 3 && sorted[i].key.toLowerCase() != 'lainnya') {
          top.add((sorted[i].key, sorted[i].value));
        } else {
          sisaLain += sorted[i].value;
        }
      }
      if (sisaLain > 0) top.add(('Lainnya', sisaLain));
      d.kategoriKeluar = [
        for (final (nama, val) in top) (nama, val, math.max(1, (val / d.uangKeluar * 100).round())),
      ];
    }

    // Grafik 6 bulan terakhir
    for (var i = 5; i >= 0; i--) {
      final b = DateTime(now.year, now.month - i);
      final rb = (isoTgl(b), isoTgl(DateTime(b.year, b.month + 1, 0)));
      d.bulanLabel.add(bulanPendek[b.month - 1]);
      d.bulanMasuk.add(
        kas.where((t) => t.tipe == 'MASUK' && dihitungDiLaba(t.kategori) && _di(t.tanggal, rb))
            .fold(0.0, (a, t) => a + t.nominal),
      );
      d.bulanKeluar.add(
        kas.where((t) => t.tipe == 'KELUAR' && dihitungDiLaba(t.kategori) && _di(t.tanggal, rb))
            .fold(0.0, (a, t) => a + t.nominal),
      );
    }

    // Stok, FIFO & Pergerakan Barang
    final produk = s.products.values.where((p) => !p.isArchived).toList();
    d.sku = produk.length;
    d.habis = produk.where((p) => p.stockQty <= 0).toList();
    d.tipis = produk.where((p) => p.stockQty > 0 && p.stockQty < p.reorderPoint).toList()
      ..sort((a, b) => (a.stockQty / math.max(1, a.reorderPoint)).compareTo(b.stockQty / math.max(1, b.reorderPoint)));
    d.nilaiStok = gk.db.stockBatches
        .where((b) => b.qtyTersisa > 0)
        .fold(0.0, (a, b) => a + b.qtyTersisa * b.hargaBeliPabrik);

    final semuaMutasi = repo.getAllStockMovements();
    final todayRange = (isoTgl(now), isoTgl(now));
    final thirtyRange = (isoTgl(now.subtract(const Duration(days: 30))), isoTgl(now));
    for (final m in semuaMutasi) {
      final tipe = m.tipe.toUpperCase();
      final isIn = tipe == 'MASUK' || tipe == 'STOK_AWAL' || tipe == 'MASUK_PO';
      final isOut = tipe == 'KELUAR' || tipe == 'RETUR';
      if (_di(m.tanggal, todayRange)) {
        if (isIn) d.masukHariIniPcs += m.qty;
        if (isOut) d.keluarHariIniPcs += m.qty;
      }
      if (_di(m.tanggal, thirtyRange)) {
        if (isIn) {
          d.masuk30HariPcs += m.qty;
          d.mutasiMasukCount++;
        }
        if (isOut) d.keluar30HariPcs += m.qty;
      }
    }
    d.sjKeluarCount = s.suratJalans.values.where((j) => _di(j.tanggal, thirtyRange)).length;
    final mutasiUrut = semuaMutasi.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    d.mutasiTerbaru = mutasiUrut.take(3).toList();

    // Transaksi & log terbaru

    final kasTerbaru = kas.toList()
      ..sort((a, b) {
        final tb = b.timestamp > 0 ? b.timestamp : b.createdAt;
        final ta = a.timestamp > 0 ? a.timestamp : a.createdAt;
        return tb.compareTo(ta);
      });
    d.transaksiTerbaru = kasTerbaru.take(4).toList();

    final logs = gk.db.activityLogs.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    d.logTerbaru = logs.take(3).toList();

    if (gk.lihatSemua) {
      d.neraca = await repo.neracaKekayaan(isoTgl(now));
    }
    return d;
  }
}

// ───────────────────────── Period Pill & Hero Crimson ─────────────────────────

class _PeriodPickerPill extends StatelessWidget {
  const _PeriodPickerPill({required this.selected, required this.onPick});
  final Rentang selected;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: GK.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: GK.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPick,
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: [
              Icon(Icons.calendar_month_rounded, size: 18, color: GK.red),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Periode: ${selected.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: GK.ink),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 20, color: GK.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

class _StitchHeroCard extends StatelessWidget {
  const _StitchHeroCard(this.d, this.r, {required this.owner});
  final _Dash d;
  final Rentang r;
  final bool owner;

  @override
  Widget build(BuildContext context) {
    final ekuitas = d.neraca?.ekuitas ?? d.saldo;
    final rasio = d.masukSebelum > 0 ? (d.masuk - d.masukSebelum) / d.masukSebelum : null;
    final kritis = d.habis.length + d.tipis.length;

    return Container(
      decoration: BoxDecoration(
        gradient: Tone.red.gradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: Tone.red.shadows,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => bukaRute(context, owner ? 'neraca' : 'invoices'),
          child: Stack(children: [
            Positioned(
              right: -18,
              bottom: -18,
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(
                      owner ? 'Ekuitas Bersih Usaha' : 'Ringkasan Operasional · ${r.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      rasio != null
                          ? '${rasio >= 0 ? '↗ +' : '↘ −'}${persen(rasio.abs())}'
                          : 'Per ${tglPendek(DateTime.now())}',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: owner
                      ? AnimatedRupiahCounter(
                          value: ekuitas,
                          formatter: rp,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            height: 1.15,
                          ),
                        )
                      : Text(
                          '${d.invoiceBaru} Invoice',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            height: 1.15,
                          ),
                        ),
                ),
                const SizedBox(height: 3),
                Text(
                  owner
                      ? 'Kas + Piutang + Stok − Hutang · Per ${tglPendek(DateTime.now())}'
                      : 'Omzet ${rpRingkas(d.masuk)} · ${d.tugasAktif} tugas produksi berjalan',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12),
                ),
                const SizedBox(height: 14),
                Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
                const SizedBox(height: 12),
                Row(children: [
                  if (owner) ...[
                    Expanded(child: _HeroStat('${d.invoiceBaru}', 'Total Invoice')),
                    Expanded(child: _HeroStat('${d.piutangN}', 'Belum Lunas')),
                    Expanded(child: _HeroStat('${d.suratJalan}', 'Surat Jalan')),
                  ] else ...[
                    Expanded(child: _HeroStat('${d.suratJalan}', 'Surat Jalan')),
                    Expanded(child: _HeroStat('${d.tugasAktif}', 'Tugas Aktif')),
                    Expanded(child: _HeroStat('$kritis', 'Stok Kritis')),
                  ],
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat(this.nilai, this.label);
  final String nilai, label;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 2),
      Text(
        nilai,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
      ),
    ]);
  }
}

// ───────────────────────── 1a. Adaptive Concierge Focus Card ─────────────────────────

class _ConciergePriorityCard extends StatelessWidget {
  const _ConciergePriorityCard(this.d, {required this.owner});
  final _Dash d;
  final bool owner;

  @override
  Widget build(BuildContext context) {
    final String headline;
    final String ctaLabel;
    final String route;
    if (owner && d.approval > 0) {
      headline = '${d.approval} Menunggu Persetujuan Owner';
      ctaLabel = 'Periksa ↗';
      route = 'approvals';
    } else if (d.piutangN > 0 && d.piutang > 0) {
      headline = '${d.piutangN} Piutang Aktif ${rpRingkas(d.piutang)}';
      ctaLabel = 'Tagih WA ↗';
      route = 'tindak_lanjut';
    } else if (d.telat > 0 || d.habis.isNotEmpty) {
      headline = '${d.telat} Produksi Telat · ${d.habis.length} SKU Habis';
      ctaLabel = 'Periksa ↗';
      route = 'notifikasi';
    } else if (d.kosong) {
      headline = 'Data Lokal Kosong · Siap Buat Pesanan';
      ctaLabel = 'Buat INV ↗';
      route = 'invoice_baru';
    } else {
      headline = '${d.tugasAktif} Tugas Produksi Aktif · ${d.sku} SKU Aman';
      ctaLabel = 'Produksi ↗';
      route = 'production';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: StitchTokens.primary.withValues(alpha: 0.25)),
        boxShadow: const [BoxShadow(color: Color(0x149B0B24), blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: StitchTokens.stubRose,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: StitchTokens.primary.withValues(alpha: 0.20)),
          ),
          child: const Icon(Icons.priority_high_rounded, size: 20, color: StitchTokens.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'PRIORITAS HARI INI',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: StitchTokens.primary),
            ),
            const SizedBox(height: 2),
            Text(
              headline,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: StitchTokens.obsidian, height: 1.25),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        Material(
          color: StitchTokens.primary,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => bukaRute(context, route),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                ctaLabel,
                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── Alert Strip, Quick Shortcuts & 2x2 KPI ─────────────────────────

class _ActionAlertStrip extends StatelessWidget {
  const _ActionAlertStrip(this.d, {required this.owner});
  final _Dash d;
  final bool owner;

  @override
  Widget build(BuildContext context) {
    final bagian = <String>[
      if (d.approval > 0) '${d.approval} ACC',
      if (d.habis.isNotEmpty || d.tipis.isNotEmpty) '${d.habis.length + d.tipis.length} Stok',
      if (d.telat > 0) '${d.telat} Telat',
      if (d.hutangLewat > 0) '${d.hutangLewat} Tempo',
    ];
    final total = _butuhTindakan(d);
    final teks = '$total Perlu Tindakan: ${bagian.join(', ')}';
    final target = (owner && d.approval > 0) ? 'approvals' : 'notifikasi';

    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: StitchTokens.stubRose,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StitchTokens.primary.withValues(alpha: 0.20)),
      ),
      child: Row(children: [
        const Icon(Icons.notifications_active_rounded, size: 20, color: StitchTokens.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            teks,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: StitchTokens.primary, height: 1.3),
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: StitchTokens.primary,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => bukaRute(context, target),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Text(
                'Periksa ↗',
                style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _QuickShortcutsStrip extends StatelessWidget {
  const _QuickShortcutsStrip();

  static const _items = [
    (Icons.post_add_rounded, '+ Invoice', 'invoice_baru', Soft.red),
    (Icons.account_balance_wallet_outlined, 'Catat Kas', 'catat_kas', Soft.ok),
    (Icons.local_shipping_outlined, 'Surat Jalan', 'surat_jalan', Soft.sky),
    (Icons.qr_code_scanner_rounded, 'Stok Opname', 'opname', Soft.amber),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: GK.line),
        boxShadow: GK.soft,
      ),
      child: Row(children: [
        for (final (icon, label, rute, soft) in _items)
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => bukaRute(context, rute),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: soft.bg,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, size: 21, color: soft == Soft.ok ? GK.okDeep : soft.fg),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.ink),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

class _BentoKpiGrid extends StatelessWidget {
  const _BentoKpiGrid(this.d, {required this.owner});
  final _Dash d;
  final bool owner;

  @override
  Widget build(BuildContext context) {
    final kritis = d.habis.length + d.tipis.length;
    if (!owner) {
      return Row(children: [
        Expanded(
          child: _KpiWhiteTile(
            label: 'Total Piutang',
            value: rpRingkas(d.piutang),
            pillText: '${d.piutangN} Belum Lunas',
            pillSoft: Soft.amber,
            onTap: () => bukaRute(context, 'umur_piutang'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _KpiWhiteTile(
            label: 'Stok Kritis',
            value: '$kritis SKU',
            pillText: d.habis.isNotEmpty ? '${d.habis.length} Habis' : '${d.sku} SKU Total',
            pillSoft: kritis > 0 ? Soft.red : Soft.ok,
            onTap: () => bukaRute(context, 'stock'),
          ),
        ),
      ]);
    }

    return Column(children: [
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            flex: 54,
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [StitchTokens.primary, StitchTokens.primaryDeep],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: GK.red.withValues(alpha: 0.20), offset: const Offset(0, 8), blurRadius: 20)],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => pindahTab?.call(1),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text(
                            'Total Omzet',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.90), fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          const Icon(Icons.arrow_outward_rounded, size: 16, color: Colors.white),
                        ]),
                        const SizedBox(height: 8),
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              rpRingkas(d.masuk),
                              style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${d.invoiceBaru} INV',
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 30,
                          width: double.infinity,
                          child: CustomPaint(painter: _OmzetWhiteSparkPainter(d.sparkMasuk)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 46,
            child: Column(
              children: [
                Expanded(
                  child: _KpiWhiteTile(
                    label: 'Total Piutang',
                    value: rpRingkas(d.piutang),
                    pillText: '${d.piutangN} INV',
                    pillSoft: Soft.amber,
                    onTap: () => bukaRute(context, 'umur_piutang'),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _KpiWhiteTile(
                    label: 'Total Hutang',
                    value: rpRingkas(d.hutang),
                    pillText: d.hutangLewat > 0 ? '${d.hutangLewat} Tempo' : '${d.poAktif} PO',
                    pillSoft: d.hutangLewat > 0 ? Soft.red : Soft.gray,
                    onTap: () => bukaRute(context, 'hutang_piutang'),
                  ),
                ),
              ],
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Material(
        color: StitchTokens.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => bukaRute(context, 'stock'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: StitchTokens.border),
              boxShadow: const [BoxShadow(color: Color(0x0A18181B), offset: Offset(0, 4), blurRadius: 12)],
            ),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: StitchTokens.successContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.inventory_2_rounded, size: 19, color: StitchTokens.successDeep),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Nilai Stok FIFO', style: TextStyle(fontSize: 11.5, color: StitchTokens.muted, fontWeight: FontWeight.w500)),
                  Text(rpRingkas(d.nilaiStok), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: StitchTokens.obsidian)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: kritis > 0 ? StitchTokens.warningContainer : StitchTokens.successContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  kritis > 0 ? '$kritis SKU Menipis' : '${d.sku} SKU Aman',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: kritis > 0 ? StitchTokens.warningInk : StitchTokens.successDeep,
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class _KpiWhiteTile extends StatelessWidget {
  const _KpiWhiteTile({
    required this.label,
    required this.value,
    required this.pillText,
    required this.pillSoft,
    required this.onTap,
  });

  final String label, value, pillText;
  final Soft pillSoft;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: GK.line),
        boxShadow: GK.soft,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label, style: TextStyle(color: GK.muted, fontSize: 12, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: TextStyle(color: GK.ink, fontSize: 17, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: pillSoft == Soft.gray ? GK.segBg : pillSoft.bg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    pillText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: pillSoft == Soft.gray ? GK.muted : pillSoft.fg,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Timeline Log Aktivitas ─────────────────────────

class _ActivityTimelineCard extends StatelessWidget {
  const _ActivityTimelineCard(this.d);
  final _Dash d;

  static const _dotColors = [Color(0xFF0D8A4E), Color(0xFF2563EB), Color(0xFFD97706)];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: GK.soft,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text('Log Aktivitas Terbaru', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
          ),
          InkWell(
            onTap: () => bukaRute(context, 'log'),
            child: Text('Audit Trail →', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: GK.muted)),
          ),
        ]),
        const SizedBox(height: 12),
        if (d.logTerbaru.isEmpty)
          Text('Belum ada aktivitas tercatat.', style: TextStyle(fontSize: 12, color: GK.muted))
        else
          for (var i = 0; i < d.logTerbaru.length; i++)
            _TimelineEntry(
              log: d.logTerbaru[i],
              dotColor: _dotColors[i % _dotColors.length],
              isLast: i == d.logTerbaru.length - 1,
            ),
      ]),
    );
  }
}

class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({required this.log, required this.dotColor, required this.isLast});
  final ActivityLogEntity log;
  final Color dotColor;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final dt = DateTime.fromMillisecondsSinceEpoch(log.timestamp);
    final ket = (log.perubahan ?? '').isNotEmpty
        ? log.perubahan!
        : (log.deskripsi.isNotEmpty ? log.deskripsi : pelakuPendek(log.pelaku));

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 18,
          child: Column(children: [
            const SizedBox(height: 4),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
                border: Border.all(color: GK.surface, width: 2),
              ),
            ),
            if (!isLast)
              Expanded(
                child: Container(width: 1, color: GK.line, margin: const EdgeInsets.symmetric(vertical: 2)),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                log.judul,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: GK.ink, height: 1.3),
              ),
              const SizedBox(height: 2),
              Text(
                '${jam(dt)} WIB · $ket',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: GK.muted),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── Empty & Skeleton ─────────────────────────

class _HariPertama extends StatelessWidget {
  const _HariPertama();

  @override
  Widget build(BuildContext context) {
    final profil = gk.db.store.companyProfile;
    final langkah = [
      ('Profil usaha & logo invoice', Icons.storefront_rounded, profil != null && profil.namaPerusahaan.isNotEmpty, 'profil_usaha'),
      ('Tambah rekening utama', Icons.account_balance_rounded, profil != null && profil.nomorRekening.isNotEmpty, 'rekening'),
      ('Impor daftar barang', Icons.inventory_2_rounded, gk.db.store.products.isNotEmpty, 'stock'),
      ('Customer pertama', Icons.person_add_rounded, gk.db.store.customers.isNotEmpty, 'customer_baru'),
    ];
    final selesai = langkah.where((l) => l.$3).length;
    return Column(children: [
      GkCard(
        leafL: true,
        tone: Tone.red,
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          GkRing(
            value: selesai / langkah.length,
            size: 56,
            color: Colors.white,
            track: const Color(0x40FFFFFF),
            fill: const Color(0xFF9B0B24),
            center: Text('$selesai/${langkah.length}', style: const TextStyle(color: Colors.white)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Siapkan gudang', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white)),
              Text('4 langkah, ±10 menit. Bisa dilewati.', style: TextStyle(color: GK.onRed, fontSize: 12)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      GkList(children: [
        for (final (judul, ikon, done, rute) in langkah)
          GkTile(
            leading: IconBox(done ? Icons.check_rounded : ikon, soft: done ? Soft.ok : Soft.red),
            title: judul,
            onTap: done ? null : () => bukaRute(context, rute),
            trailing: done ? null : Icon(Icons.chevron_right_rounded, color: GK.hint),
          ),
      ]),
      EmptyState(
        icon: Icons.receipt_long_rounded,
        title: 'Belum ada pesanan',
        message: 'Invoice pertama akan muncul di sini, lengkap dengan status DP dan jadwal produksinya.',
        action: GkButton('Buat invoice', icon: Icons.add_rounded, onTap: () => bukaRute(context, 'invoice_baru')),
      ),
    ]);
  }
}

class _Memuat extends StatelessWidget {
  const _Memuat();

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFE8ECF2),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: const [
            BentoShimmerPlaceholder(height: 48, borderRadius: 16),
            SizedBox(height: 10),
            BentoShimmerPlaceholder(height: 44, borderRadius: 22),
            SizedBox(height: 12),
            BentoShimmerPlaceholder(height: 44, borderRadius: 14),
            SizedBox(height: 12),
            BentoShimmerPlaceholder(height: 184, borderRadius: 24),
            SizedBox(height: 12),
            Row(children: [
              Expanded(child: BentoShimmerPlaceholder(height: 112, borderRadius: 18)),
              SizedBox(width: 12),
              Expanded(child: BentoShimmerPlaceholder(height: 112, borderRadius: 18)),
            ]),
          ]),
        ),
      );
}

class _OmzetWhiteSparkPainter extends CustomPainter {
  const _OmzetWhiteSparkPainter(this.series);
  final List<double> series;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = series.length >= 2 ? series : const [12.0, 20.0, 16.0, 30.0, 24.0, 40.0, 48.0];
    final maxV = pts.fold<double>(1.0, (a, b) => math.max(a, b));
    final allZero = pts.every((v) => v <= 0);
    final vals = allZero ? const [0.18, 0.28, 0.24, 0.42, 0.36, 0.56, 0.68] : [for (final v in pts) (v / maxV).clamp(0.1, 1.0)];

    final line = Path();
    final area = Path();
    final step = size.width / (vals.length - 1);
    for (var i = 0; i < vals.length; i++) {
      final x = i * step;
      final y = size.height - (vals[i] * (size.height - 4)) - 2;
      if (i == 0) {
        line.moveTo(x, y);
        area.moveTo(x, size.height);
        area.lineTo(x, y);
      } else {
        line.lineTo(x, y);
        area.lineTo(x, y);
      }
    }
    area.lineTo(size.width, size.height);
    area.close();

    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.32), Colors.white.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _OmzetWhiteSparkPainter old) => old.series != series;
}
