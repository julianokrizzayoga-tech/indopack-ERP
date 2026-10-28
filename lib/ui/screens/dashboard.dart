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

enum Rentang { hari, minggu, bulan, tigaBulan }

extension on Rentang {
  String get label => switch (this) {
        Rentang.hari => 'Hari ini',
        Rentang.minggu => '7 hari',
        Rentang.bulan => 'Bulan ini',
        Rentang.tigaBulan => '3 bulan',
      };

  /// (awal, akhir) inklusif sebagai yyyy-MM-dd, dan periode sebelumnya dengan panjang sama.
  ((String, String), (String, String)) range(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final (a, b) = switch (this) {
      Rentang.hari => (today, today),
      Rentang.minggu => (today.subtract(const Duration(days: 6)), today),
      Rentang.bulan => (DateTime(today.year, today.month), today),
      Rentang.tigaBulan => (DateTime(today.year, today.month - 2), today),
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
              onChanged: (x) => setState(() => _r = x),
            ),
            gap14,
            if (d.kosong) const _HariPertama() else ...[
              owner ? _HeroOwner(d, r) : _HeroAdmin(d, r),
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
              SectionHeader('Pesanan terbaru', action: 'Semua', onAction: () => pindahTab?.call(1)),
              _PesananTerbaru(d.terbaru),
              SectionHeader('Kesehatan stok', action: '${d.sku} SKU', onAction: () => bukaRute(context, 'stock')),
              _KesehatanStok(d),
              SectionHeader('Penjualan 21 hari', action: 'Grafik', onAction: () => bukaRute(context, 'grafik:penjualan')),
              GkCard(
                leaf: true,
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Nilai invoice per hari', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        Text('Ketuk titik untuk detail hari', style: tSmall),
                      ]),
                    ),
                    Pill('${bulanPendek[DateTime.now().month - 1]} ${DateTime.now().year}', soft: Soft.gray),
                  ]),
                  const SizedBox(height: 10),
                  LineChartCard(values: d.harian, labels: d.harianLabel),
                ]),
              ),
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
        const _Garis(),
        Row(children: [
          Expanded(child: _Angka(rpRingkas(d.labaKotor), 'laba kotor')),
          Expanded(child: _Angka(persen(margin), 'margin')),
          Expanded(child: _Angka('${d.invoiceBaru}', 'invoice')),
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
