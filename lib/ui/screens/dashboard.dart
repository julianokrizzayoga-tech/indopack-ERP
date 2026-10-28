// Dashboard Admin & Owner (artboard B-Dashboard, B-DashboardOwner).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/helpers.dart' show dihitungDiLaba;
import '../../core/indopack_repository.dart';
import '../../core/jadwal_produksi.dart';
import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';

/// Periode seperti filter dashboard app lama owner (Hari Ini, Kemarin, Minggu Ini, Bulan Ini, Tahun Ini, Semua, Rentang Tanggal).
enum Rentang { hari, kemarin, minggu, bulan, tahun, semua, pilih }

/// Rentang tanggal pilihan (Rentang.pilih); disimpan di sini supaya label & range konsisten.
DateTimeRange? _rentangPilih;

extension on Rentang {
  String get label => switch (this) {
        Rentang.hari => 'Hari ini',
        Rentang.kemarin => 'Kemarin',
        Rentang.minggu => 'Minggu ini',
        Rentang.bulan => 'Bulan ini',
        Rentang.tahun => 'Tahun ini',
        Rentang.semua => 'Semua',
        Rentang.pilih => _rentangPilih == null ? 'Pilih tanggal' : '${tglPendek(_rentangPilih!.start)} – ${tglPendek(_rentangPilih!.end)}',
      };

  /// (awal, akhir) inklusif sebagai yyyy-MM-dd, dan periode sebelumnya dengan panjang sama.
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
    final pa = a.subtract(Duration(days: len)), pb = a.subtract(const Duration(days: 1));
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

  @override
  Widget build(BuildContext context) {
    return Live(builder: (context) {
      final owner = gk.lihatSemua;
      final r = _r ?? (owner ? Rentang.bulan : Rentang.hari);
      return LiveFuture<_Dash>(
        load: () => _Dash.load(r),
        loading: const _Memuat(),
        builder: (context, d) => GkPage(
          title: 'Halo, ${gk.namaPanggil}',
          subtitle: owner ? tglHari(DateTime.now()) : '${tglHari(DateTime.now())} · ${gk.peranLabel}',
          under: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (gk.isOwner) const OwnerTag(),
            SyncBadge(gk.syncState, gk.syncText),
          ]),
          actions: [
            if (gk.isOwner)
              GkIconButton(
                icon: Icons.verified_user_outlined,
                label: 'Persetujuan',
                badge: d.approval,
                onTap: () => bukaRute(context, 'approvals'),
              )
            else
              GkIconButton(icon: Icons.search_rounded, label: 'Cari', onTap: () => pindahTab?.call(1)),
            GkIconButton(
              icon: Icons.notifications_active_outlined,
              label: 'Notifikasi',
              color: GK.red,
              badge: d.tindakan.fold(0, (s, t) => s + t.jumlah),
              onTap: () => bukaRute(context, 'notifikasi'),
            ),
          ],
          children: [
            if (!gk.online) ...[
              const GkBanner(
                icon: Icons.cloud_off_rounded,
                text: 'Tidak ada internet. Tetap bisa buat invoice & catat bayar; dikirim otomatis saat online.',
              ),
              gap14,
            ],
            if (gk.isOwner && d.approval > 0) ...[_ApprovalCard(d), const SizedBox(height: 16)],
            FilterChips<Rentang>(
              items: [for (final x in Rentang.values) (x, x.label, null)],
              value: r,
              onChanged: (x) async {
                if (x == Rentang.pilih) {
                  final n = DateTime.now();
                  final pilih = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(n.year, n.month, n.day),
                    initialDateRange: _rentangPilih,
                    helpText: 'Rentang tanggal',
                  );
                  if (pilih == null) return;
                  _rentangPilih = pilih;
                }
                setState(() => _r = x);
              },
            ),
            gap14,
            if (d.kosong) const _HariPertama() else ...[
              owner ? _HeroOwner(d, r) : _HeroAdmin(d, r),
              const SectionHeader('Ringkasan bisnis'),
              _RingkasanBisnis(d, r),
              SectionHeader('Grafik pendapatan', action: 'Detail', onAction: () => bukaRute(context, 'grafik:penjualan')),
              const _GrafikPendapatan(),
              const SectionHeader('Business insight'),
              _Insight(d, r),
              if (owner) ...[
                gap14,
                _StatOwner(d),
                const SizedBox(height: 12),
                _NilaiStokProduksi(d, r),
                gap14,
                _LabaTunai(d, r),
                if (d.neraca != null) ...[gap14, _Kekayaan(d.neraca!, d.potensiJual)],
              ],
              if (!owner) ...[
                const SectionHeader('Perlu tindakan'),
                _Tindakan(d.tindakan),
              ],
              SectionHeader(owner ? 'Produksi minggu ini' : 'Produksi hari ini', action: 'Jadwal', onAction: () => pindahTab?.call(2)),
              owner ? _ProduksiMinggu(d) : _ProduksiHariIni(d),
              if (!owner) ...[
                const SizedBox(height: 16),
                Two(
                  StatCard(
                    icon: Icons.call_received_rounded,
                    soft: Soft.amber,
                    value: rpRingkas(d.piutang),
                    label: 'Piutang customer',
                    footer: d.piutangN > 0 ? Pill('${d.piutangN} belum lunas', soft: Soft.amber) : null,
                    onTap: () => bukaRute(context, 'grafik:piutang'),
                  ),
                  StatCard(
                    icon: Icons.inventory_2_outlined,
                    soft: Soft.red,
                    value: '${d.habis.length + d.tipis.length} SKU',
                    label: 'Stok menipis/habis',
                    footer: d.habis.isNotEmpty ? Pill('${d.habis.length} habis', soft: Soft.red) : null,
                    onTap: () => bukaRute(context, 'stock'),
                  ),
                ),
                const SizedBox(height: 12),
                _NilaiStokProduksi(d, r),
              ],
              if (owner) ...[
                const SectionHeader('Perlu tindakan'),
                _Tindakan(d.tindakan),
                SectionHeader('Arus kas 4 minggu', action: 'Cashflow', onAction: () => bukaRute(context, 'cashflow')),
                GkCard(
                  padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                  child: ArusChart(masuk: d.arusMasuk, keluar: d.arusKeluar, labels: d.arusLabel),
                ),
                if (d.labaPesanan.isNotEmpty) ...[
                  SectionHeader('Laba per pesanan', trailing: const OwnerTag(), action: 'Semua', onAction: () => bukaRute(context, 'laba_pesanan')),
                  GkList(children: [
                    for (final (inv, laba, margin) in d.labaPesanan)
                      GkTile(
                        title: namaCustomer(inv.customerId),
                        subWidget: DocNumber(inv.nomorInvoice),
                        onTap: () => bukaRute(context, 'order:${inv.id}'),
                        trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(rpRingkas(laba), style: tB),
                          const SizedBox(height: 4),
                          MarginBadge(margin),
                        ]),
                      ),
                  ]),
                ],
              ],
              const SectionHeader('Top customer'),
              _Teratas([for (final c in d.topCustomer) (c.$1, '${c.$3} invoice', rpRingkas(c.$2))]),
              const SectionHeader('Item terlaris'),
              _Teratas([for (final t in d.topItem) (t.$1, '${t.$3}x order', '${angka(t.$2)} pcs')]),
              SectionHeader('Pesanan terbaru', action: 'Semua', onAction: () => pindahTab?.call(1)),
              _PesananTerbaru(d.terbaru),
              if (owner) ...[
                SectionHeader('Aktivitas terbaru', action: 'Semua', onAction: () => bukaRute(context, 'log')),
                RiwayatList((gk.db.activityLogs.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp))).take(5).toList()),
              ],
              SectionHeader('Kesehatan stok', action: '${d.sku} SKU', onAction: () => bukaRute(context, 'stock')),
              _KesehatanStok(d),
              if (owner && d.tutupBuku != null) ...[
                const SectionHeader('Pembukuan'),
                GkCard(
                  onTap: () => bukaRute(context, 'kunci_periode'),
                  child: Row(children: [
                    const IconBox(Icons.lock_clock_rounded, soft: Soft.amber, size: 36, tint: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.tutupBuku!, style: tB),
                        const Text('Kunci agar transaksi lama tidak berubah', style: tSmall),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: GK.hint),
                  ]),
                ),
              ],
            ],
          ],
        ),
      );
    });
  }
}

// ───────────────────────── Data ─────────────────────────

class _Dash {
  _Dash();

  bool kosong = false;
  double masuk = 0, masukSebelum = 0, uangMasuk = 0, labaKotor = 0;
  int invoiceBaru = 0, suratJalan = 0, approval = 0;
  List<Tindakan> tindakan = [];
  double jamTerpakai = 0, jamKapasitas = 10, jamMinggu = 0, kapasitasMinggu = 50;
  ProductionTaskEntity? dikerjakan;
  int telat = 0, belumAlasan = 0;
  double piutang = 0, hutang = 0, saldo = 0;
  int piutangN = 0, piutangLama = 0, hutangLewat = 0;
  List<ProductEntity> habis = [], tipis = [];
  int sku = 0, aman = 0;
  List<InvoiceEntity> terbaru = [];
  List<double> harian = [], arusMasuk = [], arusKeluar = [], saldoTren = [];
  List<String> harianLabel = [], arusLabel = [];
  List<(InvoiceEntity, double, double)> labaPesanan = [];
  String? tutupBuku;
  Neraca? neraca;
  double dpMasuk = 0, uangKeluar = 0, potensiJual = 0, nilaiStok = 0;
  // Ringkasan bisnis (app lama owner).
  List<InvoiceEntity> dalam = [];
  double omzetLunas = 0, omzetBelum = 0;
  int itemPcs = 0;
  List<(String, double, int)> topCustomer = [];
  List<(String, int, int)> topItem = [];
  Map<String, double> _dibayar = {};
  double sisaInv(InvoiceEntity i) => math.max(0.0, i.totalAkhir - (_dibayar[i.id] ?? 0));
  int pcsSelesai = 0;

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
    d.uangMasuk = s.payments.values.where((p) => _di(p.tanggal, cur)).fold(0.0, (a, p) => a + p.jumlah);
    d.suratJalan = s.suratJalans.values.where((j) => _di(j.tanggal, cur)).length;
    final idDalam = dalam.map((i) => i.id).toSet();
    d.labaKotor = s.invoiceItems.values.where((it) => idDalam.contains(it.invoiceId)).fold(0.0, (a, it) {
      final modal = it.modalAktualPerPcs() > 0 ? it.modalAktualPerPcs() : (s.products[it.kodeBarang]?.hargaBeli ?? 0);
      return a + (it.hargaSatuan - modal) * it.qty;
    });

    d.approval = s.invoices.values.where((i) => i.statusApproval == 'Menunggu Persetujuan' || i.statusApproval == 'PENDING').length +
        s.cashflowTransactions.values.where((t) => t.statusApproval == 'Menunggu Persetujuan' || t.statusApproval == 'PENDING').length;
    d.tindakan = (await repo.perluTindakan()).where((t) => t.jumlah > 0).toList();

    // Produksi
    final aktif = repo.getActiveProductionTasks();
    final h = repo.susunJadwal(aktif, s.companyProfile);
    final today = LocalDate.now();
    d.jamTerpakai = h.beban[today] ?? 0;
    d.jamKapasitas = h.kapasitas(today);
    for (var i = 0; i < 7; i++) {
      final t = today.plusDays(i - (today.weekday - 1));
      d.jamMinggu += h.beban[t] ?? 0;
      d.kapasitasMinggu += i == 0 ? -50 + h.kapasitas(t) : h.kapasitas(t);
    }
    d.dikerjakan = aktif.where((t) => t.status == 'Proses').firstOrNull;
    d.telat = h.tugas.where((t) => t.rencana.telat).length;
    d.belumAlasan = aktif
        .where((t) => normalTanggal(t.deadlineTanggal).compareTo(isoTgl(now)) < 0 && (t.alasanTelat ?? '').isEmpty)
        .length;

    // Uang. Sisa tagihan dihitung dari pembayaran (sama dengan Neraca), bukan field remainingAmount.
    final dibayar = <String, double>{};
    for (final p in s.payments.values) {
      dibayar[p.invoiceId] = (dibayar[p.invoiceId] ?? 0) + p.jumlah;
    }
    double sisa(InvoiceEntity i) => math.max(0.0, i.totalAkhir - (dibayar[i.id] ?? 0));
    d._dibayar = dibayar;
    d.dalam = dalam;
    d.omzetLunas = dalam.where((i) => sisa(i) <= 0.5).fold(0.0, (a, i) => a + i.totalAkhir);
    d.omzetBelum = d.masuk - d.omzetLunas;
    final perCust = <String, (double, int)>{};
    for (final i in dalam) {
      final n = namaCustomer(i.customerId);
      final x = perCust[n] ?? (0.0, 0);
      perCust[n] = (x.$1 + i.totalAkhir, x.$2 + 1);
    }
    d.topCustomer = [for (final e in perCust.entries) (e.key, e.value.$1, e.value.$2)]..sort((a, b) => b.$2.compareTo(a.$2));
    final perItem = <String, (int, Set<String>)>{};
    for (final it in s.invoiceItems.values.where((it) => idDalam.contains(it.invoiceId))) {
      final x = perItem.putIfAbsent(it.namaBarang, () => (0, <String>{}));
      x.$2.add(it.invoiceId);
      perItem[it.namaBarang] = (x.$1 + it.qty, x.$2);
      d.itemPcs += it.qty;
    }
    d.topItem = [for (final e in perItem.entries) (e.key, e.value.$1, e.value.$2.length)]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final i in sah) {
      if (sisa(i) > 0.5) {
        d.piutang += sisa(i);
        d.piutangN++;
        final umur = now.difference(parseTgl(normalTanggal(i.tanggal)) ?? now).inDays;
        if (umur > 30) d.piutangLama++;
      }
    }
    // Sisa setelah cicilan, piutang manual ikut: sama dengan Neraca.
    for (final hp in s.hutangPiutangs.values.where((x) => x.status == 'Belum Lunas')) {
      if (hp.tipe == 'PIUTANG') {
        d.piutang += repo.sisaHutangPiutang(hp);
        d.piutangN++;
      }
      if (hp.tipe == 'HUTANG') {
        d.hutang += repo.sisaHutangPiutang(hp);
        if ((hp.jatuhTempo ?? '').isNotEmpty && normalTanggal(hp.jatuhTempo!).compareTo(isoTgl(now)) < 0) d.hutangLewat++;
      }
    }
    final kas = s.cashflowTransactions.values.where((t) => t.statusApproval != 'Ditolak' && t.statusApproval != 'Menunggu Persetujuan').toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    for (final t in kas) {
      d.saldo += t.tipe == 'MASUK' ? t.nominal : -t.nominal;
      // Laba tunai seperti dashboard Owner lama: uang masuk pesanan - biaya (transfer antar rekening tidak dihitung).
      if (_di(t.tanggal, cur)) {
        if (t.tipe == 'MASUK' && (t.invoiceId ?? '').isNotEmpty) d.dpMasuk += t.nominal;
        if (t.tipe == 'KELUAR' && dihitungDiLaba(t.kategori)) d.uangKeluar += t.nominal;
      }
    }
    for (var w = 0; w < 4; w++) {
      final a = now.add(Duration(days: 7 * w)), b = a.add(const Duration(days: 6));
      final r = (isoTgl(a), isoTgl(b));
      d.arusLabel.add(tglPendek(a));
      d.arusMasuk.add(sah.where((i) => sisa(i) > 0.5 && i.dueDate != null && _di(isoTgl(DateTime.fromMillisecondsSinceEpoch(i.dueDate!)), r)).fold(0.0, (x, i) => x + sisa(i)));
      d.arusKeluar.add(s.hutangPiutangs.values
          .where((x) => x.tipe == 'HUTANG' && x.status == 'Belum Lunas' && (x.jatuhTempo ?? '').isNotEmpty && _di(x.jatuhTempo!, r))
          .fold(0.0, (x, hp) => x + repo.sisaHutangPiutang(hp)));
    }

    // Stok
    final produk = s.products.values.where((p) => !p.isArchived).toList();
    d.sku = produk.length;
    d.habis = produk.where((p) => p.stockQty <= 0).toList();
    d.tipis = produk.where((p) => p.stockQty > 0 && p.stockQty < p.reorderPoint).toList()
      ..sort((a, b) => (a.stockQty / math.max(1, a.reorderPoint)).compareTo(b.stockQty / math.max(1, b.reorderPoint)));
    d.aman = d.sku - d.habis.length - d.tipis.length;
    d.potensiJual = produk.where((p) => p.stockQty > 0).fold(0.0, (a, p) => a + p.stockQty * p.hargaJual);
    // Valuasi FIFO = sisa tiap batch × harga beli batch (sama dengan Persediaan di Neraca).
    d.nilaiStok = gk.db.stockBatches.where((b) => b.qtyTersisa > 0).fold(0.0, (a, b) => a + b.qtyTersisa * b.hargaBeliPabrik);
    d.pcsSelesai = s.productionTasks.values
        .where((t) => t.status.toLowerCase() == 'selesai' && t.selesaiTimestamp != null && _di(isoTgl(DateTime.fromMillisecondsSinceEpoch(t.selesaiTimestamp!)), cur))
        .fold(0, (a, t) => a + t.qtyTarget);

    d.terbaru = invoicesTerbaru().take(4).toList();

    for (var i = 20; i >= 0; i--) {
      final t = now.subtract(Duration(days: i));
      final key = isoTgl(t);
      d.harian.add(sah.where((x) => normalTanggal(x.tanggal) == key).fold(0.0, (a, x) => a + x.totalAkhir));
      d.harianLabel.add(tglPendek(t));
    }

    if (gk.lihatSemua) {
      d.neraca = await repo.neraca();
      for (final inv in dalam.take(3)) {
        final l = await repo.labaPesanan(inv.id);
        if (l != null) d.labaPesanan.add((inv, l.laba, l.marginPersen));
      }
      final tutup = await repo.tanggalTutupBuku();
      final bulanLalu = DateTime(now.year, now.month - 1);
      final akhirBulanLalu = isoTgl(DateTime(now.year, now.month, 0));
      if (tutup == null || tutup.compareTo(akhirBulanLalu) < 0) {
        d.tutupBuku = '${bulanPanjang[bulanLalu.month - 1]} belum dikunci';
      }
    }
    return d;
  }
}

// ───────────────────────── Bagian ─────────────────────────

class _HeroAdmin extends StatelessWidget {
  const _HeroAdmin(this.d, this.r);
  final _Dash d;
  final Rentang r;

  @override
  Widget build(BuildContext context) {
    return GkCard(
      leafL: true,
      tone: Tone.red,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      onTap: () => bukaRute(context, 'grafik:penjualan'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pesanan masuk · ${r.label.toLowerCase()}', style: const TextStyle(color: GK.onRed, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(rp(d.masuk), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.1)),
        ),
        const SizedBox(height: 8),
        _Delta(d.masuk, d.masukSebelum, r == Rentang.hari ? 'vs kemarin' : 'vs periode sebelumnya'),
        _LunasBar(d),
        const _Garis(),
        Row(children: [
          Expanded(child: _Angka('${d.invoiceBaru}', 'invoice baru')),
          Expanded(child: _Angka(rpRingkas(d.uangMasuk), 'uang masuk')),
          Expanded(child: _Angka('${d.suratJalan}', 'surat jalan')),
        ]),
      ]),
    );
  }
}

class _HeroOwner extends StatelessWidget {
  const _HeroOwner(this.d, this.r);
  final _Dash d;
  final Rentang r;

  @override
  Widget build(BuildContext context) {
    final margin = d.masuk > 0 ? d.labaKotor / d.masuk : 0.0;
    return GkCard(
      leafL: true,
      tone: Tone.red,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      onTap: () => bukaRute(context, 'grafik:penjualan'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Omset · ${r == Rentang.bulan ? bulanPanjang[DateTime.now().month - 1] : r.label.toLowerCase()}',
            style: const TextStyle(color: GK.onRed, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(rp(d.masuk), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.1)),
        ),
        const SizedBox(height: 8),
        _Delta(d.masuk, d.masukSebelum, 'vs periode sebelumnya'),
        _LunasBar(d),
        const _Garis(),
        Row(children: [
          Expanded(child: _Angka(rpRingkas(d.labaKotor), 'laba kotor')),
          Expanded(child: _Angka(persen(margin), 'margin')),
          Expanded(child: _Angka('${d.dalam.length}', 'invoice')),
        ]),
      ]),
    );
  }
}

/// Valuasi stok FIFO (seperti metrik "Nilai Stok Cup" app lama) + produksi selesai; ketuk untuk grafik.
class _NilaiStokProduksi extends StatelessWidget {
  const _NilaiStokProduksi(this.d, this.r);
  final _Dash d;
  final Rentang r;

  @override
  Widget build(BuildContext context) => Two(
        StatCard(
          icon: Icons.warehouse_rounded,
          soft: Soft.sky,
          value: rpRingkas(d.nilaiStok),
          label: 'Nilai stok (FIFO)',
          footer: Pill('${d.sku} SKU', soft: Soft.gray),
          onTap: () => bukaRute(context, 'grafik:nilaiStok'),
        ),
        StatCard(
          icon: Icons.print_rounded,
          soft: Soft.amber,
          value: '${angka(d.pcsSelesai)} pcs',
          label: 'Selesai disablon · ${r.label.toLowerCase()}',
          onTap: () => bukaRute(context, 'grafik:produksi'),
        ),
      );
}

class _StatOwner extends StatelessWidget {
  const _StatOwner(this.d);
  final _Dash d;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Two(
        StatCard(
          icon: Icons.account_balance_wallet_rounded,
          soft: Soft.sky,
          value: rpRingkas(d.saldo),
          label: 'Saldo kas',
          onTap: () => bukaRute(context, 'grafik:arusKas'),
        ),
        StatCard(
          icon: Icons.savings_rounded,
          soft: Soft.ok,
          value: rpRingkas(d.labaKotor),
          label: 'Laba kotor',
          footer: Sparkline(d.harian.length > 9 ? d.harian.sublist(d.harian.length - 9) : d.harian, color: GK.ok),
          onTap: () => bukaRute(context, 'grafik:labaKotor'),
        ),
      ),
      const SizedBox(height: 12),
      Two(
        StatCard(
          icon: Icons.call_received_rounded,
          soft: Soft.amber,
          value: rpRingkas(d.piutang),
          label: 'Piutang customer',
          footer: d.piutangLama > 0 ? Pill('${d.piutangLama} > 30 hari', soft: Soft.amber) : null,
          onTap: () => bukaRute(context, 'grafik:piutang'),
        ),
        StatCard(
          icon: Icons.call_made_rounded,
          soft: Soft.red,
          value: rpRingkas(d.hutang),
          label: 'Hutang (semua)',
          footer: d.hutangLewat > 0 ? Pill('${d.hutangLewat} lewat tempo', soft: Soft.red) : null,
          onTap: () => bukaRute(context, 'hutang_piutang'),
        ),
      ),
    ]);
  }
}

/// Total kekayaan: uang (kas + bank) + nilai stok (harga beli) + piutang - hutang.
/// Laba tunai periode: uang masuk dari pesanan dikurangi biaya, seperti metrik 2-4 dashboard Owner lama.
class _LabaTunai extends StatelessWidget {
  const _LabaTunai(this.d, this.r);
  final _Dash d;
  final Rentang r;

  @override
  Widget build(BuildContext context) {
    final laba = d.dpMasuk - d.uangKeluar;
    return GkCard(
      onTap: () => bukaRute(context, 'cashflow'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Laba tunai · ${r.label}', style: tB),
        const SizedBox(height: 4),
        const Text('Uang yang benar-benar masuk dari pesanan dikurangi biaya yang dibayar.', style: tSmall),
        const SizedBox(height: 8),
        KV('Uang masuk dari pesanan', rp(d.dpMasuk)),
        KV('Biaya dibayar', '− ${rp(d.uangKeluar)}', color: GK.red),
        KV('Laba tunai', rp(laba), strong: true, color: laba < 0 ? GK.red : GK.ok),
      ]),
    );
  }
}

class _Kekayaan extends StatelessWidget {
  const _Kekayaan(this.n, this.potensiJual);
  final Neraca n;
  final double potensiJual;

  @override
  Widget build(BuildContext context) {
    return GkCard(
      onTap: () => bukaRute(context, 'neraca'),
      footer: Ribbon(label: 'Total kekayaan bersih', value: rp(n.ekuitas)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Total duit yang dimiliki', style: tB),
        const SizedBox(height: 4),
        const Text('Kalau semua stok terjual di harga beli, semua piutang tertagih, dan semua hutang dibayar.', style: tSmall),
        const SizedBox(height: 8),
        KV('Uang (kas + bank)', rp(n.kas)),
        KV('Nilai stok cup (harga beli)', rp(n.persediaan)),
        KV('Piutang customer', rp(n.piutang)),
        KV('Hutang', '− ${rp(n.utang)}', color: GK.red),
        const SizedBox(height: 6),
        // Harga jual hanya info: untungnya belum terjadi sampai stok terjual.
        Note('Kalau semua stok dijual di harga jual: ${rp(potensiJual)}. Hanya info, tidak ikut dijumlah.'),
      ]),
    );
  }
}

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard(this.d);
  final _Dash d;

  @override
  Widget build(BuildContext context) => GkCard(
        leaf: true,
        tone: Tone.ink,
        onTap: () => bukaRute(context, 'approvals'),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(color: Color(0x29FFFFFF), shape: BoxShape.circle),
            child: const Icon(Icons.verified_user_rounded),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${d.approval} menunggu persetujuan', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const Text('Margin, MOQ, produksi tanpa DP, dan kas', style: TextStyle(fontSize: 12, color: Color(0xFFD9D5CD))),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded),
        ]),
      );
}

class _Delta extends StatelessWidget {
  const _Delta(this.now, this.before, this.vs);
  final double now, before;
  final String vs;

  @override
  Widget build(BuildContext context) {
    if (before <= 0) return Text(vs == 'vs kemarin' ? 'Belum ada pembanding kemarin' : 'Belum ada pembanding', style: const TextStyle(color: GK.onRed, fontSize: 12));
    final p = (now - before) / before;
    return Row(children: [
      Pill('${p >= 0 ? '+' : '−'}${persen(p.abs())}', soft: Soft.white, icon: p >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded),
      const SizedBox(width: 8),
      Text(vs, style: const TextStyle(color: GK.onRed, fontSize: 12)),
    ]);
  }
}

class _Garis extends StatelessWidget {
  const _Garis();
  @override
  Widget build(BuildContext context) => Container(height: 1, color: const Color(0x38FFFFFF), margin: const EdgeInsets.fromLTRB(0, 14, 0, 12));
}

class _Angka extends StatelessWidget {
  const _Angka(this.v, this.l);
  final String v, l;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800))),
        Text(l, style: const TextStyle(color: GK.onRed, fontSize: 12)),
      ]);
}

class _Tindakan extends StatelessWidget {
  const _Tindakan(this.list);
  final List<Tindakan> list;

  static (Tone, IconData) _gaya(String rute) => switch (rute) {
        'invoices' => (Tone.ink, Icons.hourglass_top_rounded),
        'surat_jalan' => (Tone.red, Icons.local_shipping_rounded),
        'umur_piutang' => (Tone.amber, Icons.request_quote_rounded),
        'hutang_piutang' => (Tone.amber, Icons.receipt_rounded),
        'approvals' => (Tone.ink, Icons.verified_user_rounded),
        'production' => (Tone.red, Icons.schedule_rounded),
        'stock/restock' || 'stock' => (Tone.ok, Icons.inventory_rounded),
        'prospek' => (Tone.sky, Icons.filter_alt_rounded),
        _ => (Tone.sky, Icons.task_alt_rounded),
      };

  @override
  Widget build(BuildContext context) {
    return TaskStrip(children: [
      for (final t in list)
        Padding(
          padding: const EdgeInsets.only(right: 2),
          child: TaskCard(
            tone: _gaya(t.rute).$1,
            icon: _gaya(t.rute).$2,
            title: t.judul,
            sub: t.keterangan,
            amount: '${t.jumlah}',
            onTap: () => bukaRute(context, t.rute),
          ),
        ),
    ]);
  }
}

class _ProduksiHariIni extends StatelessWidget {
  const _ProduksiHariIni(this.d);
  final _Dash d;

  @override
  Widget build(BuildContext context) {
    final sisa = math.max(0, d.jamKapasitas - d.jamTerpakai).toDouble();
    return GkCard(
      leaf: true,
      padding: EdgeInsets.zero,
      onTap: () => pindahTab?.call(2),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
          child: Row(children: [
            GkRing(
              value: d.jamKapasitas > 0 ? d.jamTerpakai / d.jamKapasitas : 0,
              center: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(desimal(d.jamTerpakai), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                Text(d.jamKapasitas > 0 ? 'dari ${desimal(d.jamKapasitas)} jam' : 'libur', style: tSmall),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Sisa kapasitas', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                Text('${desimal(sisa)} jam', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                const Text('Sedang dikerjakan', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                Text(
                  d.dikerjakan == null ? 'Belum ada' : '${d.dikerjakan!.namaBarang} · ${angka(d.dikerjakan!.qtyTarget)}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ]),
            ),
          ]),
        ),
        if (d.belumAlasan > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: GkBanner(
              icon: Icons.schedule_rounded,
              text: '${d.belumAlasan} tugas telat · alasan belum diisi',
              onTap: () => pindahTab?.call(2),
            ),
          ),
      ]),
    );
  }
}

class _ProduksiMinggu extends StatelessWidget {
  const _ProduksiMinggu(this.d);
  final _Dash d;

  @override
  Widget build(BuildContext context) {
    final p = d.kapasitasMinggu > 0 ? d.jamMinggu / d.kapasitasMinggu : 0.0;
    return GkCard(
      leaf: true,
      child: Row(children: [
        GkRing(value: p, size: 56, center: Text('${(p * 100).round()}%')),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${desimal(d.jamMinggu)} / ${desimal(d.kapasitasMinggu)} jam terpakai', style: tB),
            Text('${d.telat} tugas telat${d.dikerjakan != null ? ' · ${d.dikerjakan!.namaBarang} dikerjakan' : ''}', style: tSmall),
          ]),
        ),
        GkButton('Atur jam', kind: BtnKind.text, onTap: () => bukaRute(context, 'atur_jam')),
      ]),
    );
  }
}

class _PesananTerbaru extends StatelessWidget {
  const _PesananTerbaru(this.list);
  final List<InvoiceEntity> list;

  @override
  Widget build(BuildContext context) {
    if (list.isEmpty) {
      return const GkCard(child: Text('Belum ada pesanan.', style: tMuted));
    }
    return GkList(children: [
      for (final inv in list)
        GkTile(
          leading: Monogram(namaCustomer(inv.customerId), tone: toneFor(namaCustomer(inv.customerId)), small: true),
          title: namaCustomer(inv.customerId),
          subWidget: Row(children: [
            DocNumber(inv.nomorInvoice),
            Flexible(child: Text(' · ${ringkasBarang(inv.id, angka)}', style: tSmall, overflow: TextOverflow.ellipsis)),
          ]),
          onTap: () => bukaRute(context, 'order:${inv.id}'),
          trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(rpRingkas(inv.totalAkhir), style: tB),
            const SizedBox(height: 4),
            Pill(tahapInvoice(inv).label, soft: tahapInvoice(inv).soft),
          ]),
        ),
    ]);
  }
}

class _KesehatanStok extends StatelessWidget {
  const _KesehatanStok(this.d);
  final _Dash d;

  @override
  Widget build(BuildContext context) {
    Widget legend(IconData ic, Color c, int n, String l) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ic, size: 16, color: c),
          const SizedBox(width: 4),
          Text('$n', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(width: 4),
          Text(l, style: const TextStyle(color: GK.muted, fontSize: 13)),
        ]);
    final daftar = [...d.habis, ...d.tipis].take(2);
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        StackedBar([(d.aman, GK.ok), (d.tipis.length, GK.amberMid), (d.habis.length, GK.redDeep)]),
        const SizedBox(height: 12),
        Wrap(spacing: 16, runSpacing: 6, children: [
          legend(Icons.check_circle_rounded, GK.ok, d.aman, 'aman'),
          legend(Icons.warning_rounded, GK.amberMid, d.tipis.length, 'menipis'),
          legend(Icons.error_rounded, GK.redDeep, d.habis.length, 'habis'),
        ]),
        if (daftar.isNotEmpty) ...[const SizedBox(height: 12), gkDivider],
        for (final p in daftar)
          GkTile(
            leading: Icon(p.stockQty <= 0 ? Icons.error_rounded : Icons.warning_rounded, color: p.stockQty <= 0 ? GK.redDeep : GK.amberMid),
            title: p.namaBarang,
            sub: p.stockQty <= 0 ? 'Habis · min ${angka(p.reorderPoint)}' : 'Tersedia ${angka(p.stockQty)} · min ${angka(p.reorderPoint)}',
            onTap: () => bukaRute(context, 'produk:${p.kodeBarang}'),
            trailing: GkButton('Buat PO', kind: BtnKind.text, onTap: () => bukaRute(context, 'po_baru')),
          ),
      ]),
    );
  }
}

class _HariPertama extends StatelessWidget {
  const _HariPertama();

  @override
  Widget build(BuildContext context) {
    final profil = gk.db.store.companyProfile;
    final langkah = [
      ('Profil usaha & logo invoice', Icons.storefront_rounded, profil != null && profil.namaPerusahaan.isNotEmpty, 'profil'),
      ('Tambah rekening Utama', Icons.account_balance_rounded, profil != null && profil.nomorRekening.isNotEmpty, 'rekening'),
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
            fill: const Color(0xFFA11420),
            center: Text('$selesai/${langkah.length}', style: const TextStyle(color: Colors.white)),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Siapkan gudang', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text('4 langkah, ±10 menit. Bisa dilewati.', style: TextStyle(color: GK.onRed, fontSize: 12)),
            ]),
          ),
        ]),
      ),
      gap14,
      GkList(children: [
        for (final (judul, ikon, done, rute) in langkah)
          GkTile(
            leading: IconBox(done ? Icons.check_rounded : ikon, soft: done ? Soft.ok : Soft.red),
            title: judul,
            onTap: done ? null : () => bukaRute(context, rute),
            trailing: done ? null : const Icon(Icons.chevron_right_rounded, color: GK.hint),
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
        backgroundColor: GK.ground,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            const Skeleton(height: 28, width: 180),
            const SizedBox(height: 8),
            const Skeleton(height: 14, width: 220),
            const SizedBox(height: 24),
            const Skeleton(height: 178, radius: 24),
            const SizedBox(height: 24),
            Row(children: const [
              Expanded(child: Skeleton(height: 174, radius: 24)),
              SizedBox(width: 14),
              Expanded(child: Skeleton(height: 174, radius: 24)),
            ]),
            const SizedBox(height: 16),
            const Note('Data terakhir tetap bisa dibuka saat memuat', icon: Icons.cloud_sync_rounded),
          ]),
        ),
      );
}

// ───────────────────────── Seperti app lama owner (invoice_generator) & dashboard Kotlin lama ─────────────────────────

/// Batang Lunas vs Belum lunas di kartu omzet (dashboard Kotlin lama).
class _LunasBar extends StatelessWidget {
  const _LunasBar(this.d);
  final _Dash d;

  @override
  Widget build(BuildContext context) {
    final total = d.omzetLunas + d.omzetBelum;
    if (total <= 0) return const SizedBox.shrink();
    final rasio = d.omzetLunas / total;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Row(children: [
            Expanded(flex: math.max(1, (rasio * 100).round()), child: Container(color: Colors.white)),
            Expanded(flex: math.max(1, 100 - (rasio * 100).round()), child: Container(color: const Color(0x55FFFFFF))),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Text('Lunas ${(rasio * 100).round()}% · ${rpRingkas(d.omzetLunas)}   ·   Belum lunas ${rpRingkas(d.omzetBelum)}',
          style: const TextStyle(color: GK.onRed, fontSize: 12, fontWeight: FontWeight.w600)),
    ]);
  }
}

/// Ringkasan bisnis 6 kotak (app lama owner). Ketuk untuk daftar rinciannya.
class _RingkasanBisnis extends StatelessWidget {
  const _RingkasanBisnis(this.d, this.r);
  final _Dash d;
  final Rentang r;

  @override
  Widget build(BuildContext context) {
    Widget kotak(String label, String nilai, IconData ikon, Soft soft, VoidCallback onTap) => GkCard(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBox(ikon, soft: soft, size: 30),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(nilai, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            Text(label, style: tSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        );
    final lunas = d.dalam.where((i) => d.sisaInv(i) <= 0.5).toList();
    final belum = d.dalam.where((i) => d.sisaInv(i) > 0.5).toList();
    final kotakList = [
      kotak('Total omzet', rpRingkas(d.masuk), Icons.payments_rounded, Soft.red, () => _sheetInvoice(context, 'Total omzet · ${r.label}', d.dalam, d)),
      kotak('Omzet lunas', rpRingkas(d.omzetLunas), Icons.verified_rounded, Soft.ok, () => _sheetInvoice(context, 'Invoice lunas · ${r.label}', lunas, d)),
      kotak('Belum lunas', '${belum.length} inv', Icons.hourglass_bottom_rounded, Soft.amber, () => _sheetInvoice(context, 'Belum lunas · ${r.label}', belum, d)),
      kotak('Total invoice', '${d.dalam.length}', Icons.receipt_long_rounded, Soft.sky, () => _sheetInvoice(context, 'Semua invoice · ${r.label}', d.dalam, d)),
      kotak('Customer', '${d.topCustomer.length}', Icons.groups_rounded, Soft.gray, () => _sheetDaftar(context, 'Customer · ${r.label}', [for (final c in d.topCustomer) (c.$1, '${c.$3} invoice', rp(c.$2))])),
      kotak('Item terjual', '${angka(d.itemPcs)} pcs', Icons.inventory_2_rounded, Soft.gray,
          () => _sheetDaftar(context, 'Item terjual · ${r.label}', [for (final t in d.topItem) (t.$1, '${t.$3}x order', '${angka(t.$2)} pcs')])),
    ];
    return Column(children: [
      for (var i = 0; i < kotakList.length; i += 3) ...[
        if (i > 0) const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var k = i; k < i + 3; k++) ...[if (k > i) const SizedBox(width: 10), Expanded(child: kotakList[k])],
        ]),
      ],
    ]);
  }
}

Future<void> _sheetInvoice(BuildContext context, String judul, List<InvoiceEntity> list, _Dash d) => showGkSheet<void>(
      context,
      title: judul,
      builder: (ctx) => list.isEmpty
          ? const Text('Tidak ada data.', style: tMuted)
          : GkList(children: [
              for (final inv in (list.toList()..sort((a, b) => normalTanggal(b.tanggal).compareTo(normalTanggal(a.tanggal)))).take(60))
                GkTile(
                  title: namaCustomer(inv.customerId),
                  subWidget: DocNumber(inv.nomorInvoice),
                  onTap: () {
                    Navigator.pop(ctx);
                    bukaRute(context, 'order:${inv.id}');
                  },
                  trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                    Text(rpRingkas(inv.totalAkhir), style: tB),
                    const SizedBox(height: 4),
                    d.sisaInv(inv) <= 0.5
                        ? const Pill('Lunas', soft: Soft.ok)
                        : (d.sisaInv(inv) < inv.totalAkhir - 0.5 ? Pill('DP · sisa ${rpRingkas(d.sisaInv(inv))}', soft: Soft.amber) : const Pill('Belum bayar', soft: Soft.red)),
                  ]),
                ),
            ]),
    );

Future<void> _sheetDaftar(BuildContext context, String judul, List<(String, String, String)> baris) => showGkSheet<void>(
      context,
      title: judul,
      builder: (ctx) => baris.isEmpty
          ? const Text('Tidak ada data.', style: tMuted)
          : GkList(children: [for (final (a, b, c) in baris) GkTile(title: a, sub: b, trailing: Text(c, style: tB))]),
    );

/// Grafik Pendapatan batang Hari / Bulan / Tahun (app lama owner). Ketuk batang untuk detail.
class _GrafikPendapatan extends StatefulWidget {
  const _GrafikPendapatan();

  @override
  State<_GrafikPendapatan> createState() => _GrafikPendapatanState();
}

class _GrafikPendapatanState extends State<_GrafikPendapatan> {
  String _skala = 'Hari';
  int? _pilih;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sah = gk.db.store.invoices.values.where((i) => i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal').toList();
    final titik = <(String, String, double)>[];
    double omzet(bool Function(DateTime) cocok) => sah.where((i) {
          final t = DateTime.tryParse(normalTanggal(i.tanggal));
          return t != null && cocok(t);
        }).fold(0.0, (a, i) => a + i.totalAkhir);
    switch (_skala) {
      case 'Bulan':
        for (var k = 11; k >= 0; k--) {
          final m = DateTime(now.year, now.month - k);
          titik.add((bulanPendek[m.month - 1], '${bulanPanjang[m.month - 1]} ${m.year}', omzet((t) => t.year == m.year && t.month == m.month)));
        }
      case 'Tahun':
        for (var k = 4; k >= 0; k--) {
          final y = now.year - k;
          titik.add(('$y', '$y', omzet((t) => t.year == y)));
        }
      default:
        for (var k = 13; k >= 0; k--) {
          final d = DateTime(now.year, now.month, now.day - k);
          titik.add(('${d.day}/${d.month}', tglHari(d), omzet((t) => t.year == d.year && t.month == d.month && t.day == d.day)));
        }
    }
    final maks = titik.fold(0.0, (a, x) => math.max(a, x.$3));
    final tiap = (titik.length / 7).ceil();
    final sel = _pilih != null && _pilih! < titik.length ? _pilih : null;
    return GkCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SegmentedTabs<String>(
          items: const [('Hari', 'Hari'), ('Bulan', 'Bulan'), ('Tahun', 'Tahun')],
          value: _skala,
          onChanged: (v) => setState(() {
            _skala = v;
            _pilih = null;
          }),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 150,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < titik.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _pilih = i),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: maks <= 0 ? 2 : math.max(2, 150 * titik[i].$3 / maks),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: sel == i ? GK.redDeep : (sel == null ? GK.red : GK.redSoft),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          for (var i = 0; i < titik.length; i++)
            Expanded(
              child: Text(i % tiap == (titik.length - 1) % tiap ? titik[i].$1 : '',
                  textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.visible, softWrap: false, style: const TextStyle(fontSize: 10, color: GK.muted)),
            ),
        ]),
        const SizedBox(height: 10),
        sel == null
            ? const Text('Ketuk batang untuk lihat detail', style: tSmall)
            : Text('Omzet — ${titik[sel].$2}: ${rp(titik[sel].$3)}', style: tB),
      ]),
    );
  }
}

/// Business Insight otomatis (app lama owner).
class _Insight extends StatelessWidget {
  const _Insight(this.d, this.r);
  final _Dash d;
  final Rentang r;

  @override
  Widget build(BuildContext context) {
    final kalimat = <String>[
      if (r != Rentang.semua && d.masukSebelum > 0.5)
        'Omzet periode ini ${d.masuk >= d.masukSebelum ? 'naik' : 'turun'} ${persen(((d.masuk - d.masukSebelum) / d.masukSebelum).abs())} dibanding periode sebelumnya.',
      if (d.dalam.isNotEmpty) 'Total ${d.dalam.length} invoice, rata-rata nilai transaksi ${rp(d.masuk / d.dalam.length)}.',
      if (d.topCustomer.isNotEmpty) 'Customer dengan pembelian terbesar: ${d.topCustomer.first.$1} (${rpRingkas(d.topCustomer.first.$2)}).',
      if (d.topItem.isNotEmpty) 'Produk paling banyak terjual: ${d.topItem.first.$1} (${angka(d.topItem.first.$2)} pcs).',
    ];
    if (kalimat.isEmpty) return const SizedBox.shrink();
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final k in kalimat)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.insights_rounded, size: 16, color: GK.red)),
              const SizedBox(width: 8),
              Expanded(child: Text(k, style: const TextStyle(fontSize: 14, height: 1.35))),
            ]),
          ),
      ]),
    );
  }
}

/// Top Customer / Item Terlaris (app lama owner & Kotlin "Produk Terlaris").
class _Teratas extends StatelessWidget {
  const _Teratas(this.baris);
  final List<(String, String, String)> baris;

  @override
  Widget build(BuildContext context) => baris.isEmpty
      ? const GkCard(child: Text('Belum ada data di periode ini.', style: tMuted))
      : GkList(children: [
          for (final (i, (a, b, c)) in baris.take(5).indexed)
            GkTile(
              leading: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: i == 0 ? GK.red : GK.line, shape: BoxShape.circle),
                child: Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: i == 0 ? Colors.white : GK.ink)),
              ),
              title: a,
              sub: b,
              trailing: Text(c, style: tB),
            ),
        ]);
}
