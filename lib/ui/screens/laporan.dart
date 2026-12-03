// Laporan (artboard G-*): hub, laba rugi, neraca, jurnal & buku besar, laba per pesanan, produksi, stok lambat, kunci periode.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/akuntansi.dart';
import '../../core/entities.dart';
import '../../core/indopack_repository.dart';
import '../../core/jadwal_produksi.dart' show JadwalAturan, LocalDate;
import '../app.dart';
import '../data.dart' show namaCustomer;
import '../format.dart';
import '../kit.dart';
import 'hpp.dart' show pilihDariDaftar;
import '../nav.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart';
import '../widgets/stitch_exact_components.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/excel_service.dart';
import '../../core/kemas.dart' show BarisOngkir;
import '../../core/status_jurnal.dart';
import '../../core/helpers.dart' show Formatters;

/// Rentang laporan: bulan lalu, bulan berjalan, atau tahun berjalan.
class Periode {
  const Periode(this.dari, this.sampai, this.label);
  final DateTime dari, sampai;
  final String label;

  String get dariIso => isoTgl(dari);
  String get sampaiIso => isoTgl(sampai);

  static Periode bulan(int tahun, int bulan) {
    final now = DateTime.now();
    final awal = DateTime(tahun, bulan), akhir = DateTime(tahun, bulan + 1, 0);
    final sampai = akhir.isAfter(now) ? DateTime(now.year, now.month, now.day) : akhir;
    return Periode(awal, sampai, '${bulanPendek[awal.month - 1]} ${awal.year}');
  }

  static List<Periode> pilihan() {
    final n = DateTime.now();
    final lalu = DateTime(n.year, n.month - 1);
    return [
      bulan(lalu.year, lalu.month),
      bulan(n.year, n.month),
      Periode(DateTime(n.year), DateTime(n.year, n.month, n.day), '${n.year}'),
    ];
  }

  static Periode bulanIni() => pilihan()[1];
}

class _PilihPeriode extends StatelessWidget {
  const _PilihPeriode(this.value, this.onChanged);
  final Periode value;
  final ValueChanged<Periode> onChanged;

  @override
  Widget build(BuildContext context) {
    final list = Periode.pilihan();
    return SegmentedTabs<String>(
      items: [for (final p in list) (p.label, p.label)],
      value: value.label,
      onChanged: (v) => onChanged(list.firstWhere((p) => p.label == v)),
    );
  }
}

bool _terkunci(String? tutup, Periode p) => tutup != null && p.sampaiIso.compareTo(tutup) <= 0;

Widget _menu(BuildContext context, IconData i, String t, String? s, String rute) => GkTile(
      leading: IconBox(i, soft: Soft.sky),
      title: t,
      sub: s,
      trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
      onTap: () => bukaRute(context, rute),
    );

// ───────────────────────── Hub ─────────────────────────

class LaporanScreen extends StatefulWidget {
  const LaporanScreen({super.key});

  @override
  State<LaporanScreen> createState() => _LaporanScreenState();
}

class _LaporanScreenState extends State<LaporanScreen> {
  Periode _p = Periode.bulanIni();

  @override
  Widget build(BuildContext context) {
    if (!gk.lihatSemua) return const _LaporanStaf();
    return LiveFuture<(LaporanJurnal?, String?)>(
      load: () async => (await gk.repo.laporanJurnal(_p.dariIso, _p.sampaiIso), await gk.repo.tanggalTutupBuku()),
      builder: (context, d) {
        final lap = d.$1?.laporan;
        final kunci = _terkunci(d.$2, _p);
        return GkPage(
          title: 'Laporan',
          under: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [OwnerTag(), Text('semua laporan di satu tempat', style: tSmall)]),
          back: true,
          actions: [
            GkIconButton(icon: Icons.ios_share_rounded, label: 'Ekspor', onTap: () => bukaRute(context, 'ekspor')),
          ],
          children: [
            _PilihPeriode(_p, (v) => setState(() => _p = v)),
            gap14,
            GestureDetector(
              onTap: () => bukaRute(context, 'laba_rugi'),
              child: _StitchLabaUsahaCard(
                title: 'Laba bersih · ${_p.label}',
                labaBersih: lap?.labaBersih,
                pendapatan: lap?.pendapatan,
                beban: lap?.beban,
                badgeText: kunci ? 'Dikunci' : 'Belum dikunci',
                kunci: kunci,
              ),
            ),
            if (lap == null) ...[gap10, const GkBanner(icon: Icons.info_outline_rounded, soft: Soft.sky, text: 'Jurnal belum ada. Jurnal dibuat otomatis di HP Owner yang mencatat stok.')],
            ..._statusJurnal(context),
            const SectionHeader('Keuangan'),
            GkList(children: [
              _menu(context, Icons.file_download_outlined, 'Ekspor Excel', '8 laporan: katalog, mutasi, kartu stok, buku kas, masterlist, restock, opname, operator', 'ekspor'),
              _menu(context, Icons.insights_rounded, 'Laba rugi bulanan', 'Omset, HPP, biaya, laba', 'laba_rugi'),
              _menu(context, Icons.balance_rounded, 'Neraca & neraca saldo', 'Aset, kewajiban, modal', 'neraca'),
              _menu(context, Icons.inventory_rounded, 'Nilai stok per tanggal', 'Qty & nilai persediaan pada tanggal tertentu', 'nilai_stok'),
              _menu(context, Icons.menu_book_rounded, 'Jurnal umum & buku besar', 'Otomatis dari transaksi', 'jurnal'),
              if (gk.db.store.companyProfile?.pkp ?? false) _menu(context, Icons.percent_rounded, 'PPN bulanan', 'Keluaran, masukan, kurang/lebih bayar', 'ppn'),
            ]),
            const SectionHeader('Penjualan'),
            GkList(children: [
              _menu(context, Icons.receipt_long_rounded, 'Laba per pesanan', 'Margin tiap invoice', 'laba_pesanan'),
              _menu(context, Icons.groups_rounded, 'Analisis customer', 'Omset, frekuensi, telat bayar', 'analisis_customer'),
              _menu(context, Icons.local_shipping_rounded, 'Biaya kirim', 'Ongkir per bulan, ekspedisi, provinsi, customer · % penjualan', 'laporan_ongkir'),
            ]),
            SectionHeader('Operasional', trailing: Text('juga untuk staf', style: tSmall)),
            GkList(children: [
              _menu(context, Icons.precision_manufacturing_rounded, 'Produksi & kinerja operator', 'Jam, reject, telat', 'laporan_produksi'),
              _menu(context, Icons.hourglass_empty_rounded, 'Stok lambat laku', '> 30 hari tidak keluar', 'stok_lambat'),
            ]),
            const SectionHeader('Tutup buku'),
            GkList(children: [
              _menu(context, Icons.lock_clock_rounded, 'Kunci periode', d.$2 == null ? 'Belum pernah dikunci' : 'Terkunci sampai ${tglDari(d.$2)}', 'kunci_periode'),
            ]),
          ],
        );
      },
    );
  }
}

/// Kapan jurnal terakhir diposting; peringatan kalau transaksi lebih baru dari jurnal (audit A1).
List<Widget> _statusJurnal(BuildContext context) {
  final s = gk.repo.statusJurnal();
  final waktu = s.dipostingPada == null ? null : DateTime.fromMillisecondsSinceEpoch(s.dipostingPada!);
  return [
    if (waktu != null) ...[
      gap10,
      Text('Jurnal terakhir diposting ${tglDari(isoTgl(waktu))} ${waktu.hour.toString().padLeft(2, '0')}.${waktu.minute.toString().padLeft(2, '0')}', style: tSmall),
    ],
    if (s.hariTertinggal >= 1) ...[
      gap10,
      GkBanner(
        icon: Icons.sync_problem_rounded,
        soft: Soft.amber,
        text: 'Laporan baru sampai ${tglDari(s.jurnalSampai)}, transaksi sudah sampai ${tglDari(s.transaksiSampai)}. '
            '${gk.repo.hpPembukuan ? 'Tekan Posting sekarang.' : 'Buka app di HP pembukuan supaya laporan terbaru.'}',
      ),
    ],
    if (gk.isOwner && gk.repo.hpPembukuan) ...[
      gap10,
      GkButton('Posting jurnal sekarang', kind: BtnKind.outline, small: true, icon: Icons.sync_rounded, onTap: () => gk.act(context, (r) => r.postingJurnal(), done: 'Jurnal diposting')),
    ],
  ];
}

/// Rekap PPN 12 bulan terakhir (Odoo: Tax Report): PPN Keluaran − PPN Masukan.
class PpnScreen extends StatelessWidget {
  const PpnScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    final rekap = [
      for (var i = 0; i < 12; i++)
        () {
          final b = DateTime(n.year, n.month - i);
          return (b, gk.repo.rekapPpn('${b.year}-${b.month.toString().padLeft(2, '0')}'));
        }(),
    ].where((x) => x.$2.keluaran > 0 || x.$2.masukan > 0).toList();
    final pkp = gk.db.store.companyProfile?.pkp ?? false;
    final totKeluar = rekap.fold(0.0, (a, x) => a + x.$2.keluaran);
    final totMasuk = rekap.fold(0.0, (a, x) => a + x.$2.masukan);
    return GkPage(
      title: 'PPN bulanan',
      subtitle: pkp ? 'PKP aktif' : 'PKP belum aktif',
      back: true,
      children: [
        GkCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Rekap PPN (${rekap.length} Bulan)', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: GK.ink)),
                      Text(pkp ? 'PKP Aktif · Keluaran vs Masukan' : 'Status Non-PKP', style: TextStyle(fontFamily: GK.font, fontSize: 11, color: GK.muted)),
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: pkp ? const Color(0xFFD1FAE5) : const Color(0xFFF4F5F7), borderRadius: BorderRadius.circular(999)),
                    child: Text(pkp ? 'PKP Aktif' : 'Non-PKP', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: pkp ? const Color(0xFF065F46) : GK.muted)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('PPN Keluaran', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: Color(0xFF065F46))),
                        Text(rpRingkas(totKeluar), style: const TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(12)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('PPN Masukan', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: GK.redDeep)),
                        Text(rpRingkas(totMasuk), style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: GK.redDeep)),
                      ]),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        gap14,
        const Note('Keluaran dari invoice yang sudah dikirim, masukan dari faktur pembelian. Lapor dan setor lewat e-Faktur/DJP; app ini bukan faktur pajak. Catat setoran di Kas dengan kategori "Setor PPN".'),
        gap10,
        if (rekap.isEmpty) GkCard(child: Text('Belum ada transaksi ber-PPN.', style: tMuted)),
        for (final (b, r) in rekap) ...[
          GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${bulanPendek[b.month - 1]} ${b.year}', style: tB),
              const SizedBox(height: 6),
              KV('PPN Keluaran', rp(r.keluaran)),
              KV('PPN Masukan', '− ${rp(r.masukan)}'),
              KV(r.keluaran >= r.masukan ? 'Kurang bayar (setor)' : 'Lebih bayar', rp((r.keluaran - r.masukan).abs()), strong: true),
            ]),
          ),
          gap10,
        ],
      ],
    );
  }
}

class _LaporanStaf extends StatelessWidget {
  const _LaporanStaf();

  @override
  Widget build(BuildContext context) => GkPage(
        title: 'Laporan',
        subtitle: '${gk.namaPanggil} · ${gk.peranLabel}',
        back: true,
        children: [
          const SectionHeader('Operasional'),
          GkList(children: [
            _menu(context, Icons.precision_manufacturing_rounded, 'Produksi & kinerja operator', 'Jam, reject, telat · Excel', 'laporan_produksi'),
            _menu(context, Icons.hourglass_empty_rounded, 'Stok lambat laku', null, 'stok_lambat'),
            _menu(context, Icons.receipt_long_rounded, 'Rekap invoice', 'Tanpa modal & laba · Excel', 'invoices'),
            _menu(context, Icons.call_received_rounded, 'Umur piutang', null, 'umur_piutang'),
          ]),
          const SectionHeader('Gudang'),
          GkList(children: [
            _menu(context, Icons.swap_vert_rounded, 'Pergerakan stok', 'Masuk, keluar, reservasi', 'stock'),
            _menu(context, Icons.fact_check_rounded, 'Stok opname', null, 'opname'),
          ]),
        ],
      );
}

// ───────────────────────── Laba rugi ─────────────────────────

class LabaRugiScreen extends StatefulWidget {
  const LabaRugiScreen({super.key});

  @override
  State<LabaRugiScreen> createState() => _LabaRugiScreenState();
}

class _LabaRugiScreenState extends State<LabaRugiScreen> {
  Periode _p = Periode.bulanIni();

  Future<(LaporanKeuangan?, List<(String, double, double)>, String?)> _muat() async {
    final n = DateTime.now();
    final tren = <(String, double, double)>[];
    for (var i = 5; i >= 0; i--) {
      final b = DateTime(n.year, n.month - i);
      final p = Periode.bulan(b.year, b.month);
      final l = (await gk.repo.laporanJurnal(p.dariIso, p.sampaiIso))?.laporan;
      tren.add((bulanPendek[b.month - 1], l?.pendapatan ?? 0, l?.labaBersih ?? 0));
    }
    return ((await gk.repo.laporanJurnal(_p.dariIso, _p.sampaiIso))?.laporan, tren, await gk.repo.tanggalTutupBuku());
  }

  @override
  Widget build(BuildContext context) => LiveFuture(
        load: _muat,
        builder: (context, d) {
          final (lap, tren, tutup) = d;
          List<SaldoAkun> gol(String g) => lap?.labaRugi.where((s) => s.akun.startsWith(g)).toList() ?? const [];
          final hpp = gol('5'), biaya = [...gol('6'), ...gol('7'), ...gol('8'), ...gol('9')];
          final totalHpp = hpp.fold(0.0, (a, s) => a + s.saldo), totalBiaya = biaya.fold(0.0, (a, s) => a + s.saldo);
          final kunci = _terkunci(tutup, _p);
          return GkPage(
            title: 'Laporan Keuangan',
            subtitle: 'Akuntansi Otomatis · ${_p.label}',
            back: true,
            children: [
              // Stitch 19B: Tab navigasi Laba Rugi | Neraca | Jurnal Umum
              StitchSegmentedPill<int>(
                value: 0,
                items: const [
                  (0, 'Laba Rugi'),
                  (1, 'Neraca'),
                  (2, 'Jurnal Umum'),
                ],
                onChanged: (v) {
                  if (v == 1) bukaRute(context, 'neraca');
                  if (v == 2) bukaRute(context, 'jurnal');
                },
              ),
              const SizedBox(height: 10),
              _PilihPeriode(_p, (v) => setState(() => _p = v)),
              gap14,
              // Stitch 19B: Kartu Laba Bersih Usaha + Ring Margin
              _StitchLabaUsahaCard(
                title: 'Laba Bersih Usaha',
                labaBersih: lap?.labaBersih,
                pendapatan: lap?.pendapatan,
                beban: lap == null ? null : (totalHpp + totalBiaya),
                badgeText: kunci ? 'Dikunci' : 'Berjalan',
                kunci: kunci,
              ),
              if (lap != null) ...[
                gap10,
                _StitchKomposisiLabaCard(
                  pendapatan: lap.pendapatan,
                  hpp: totalHpp,
                  biaya: totalBiaya,
                  labaBersih: lap.labaBersih,
                ),
                gap10,
                _StitchKomposisiBebanDonutCard(
                  hpp: totalHpp,
                  biaya: totalBiaya,
                ),
              ],
              gap10,
              GkCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('6 bulan terakhir', style: tB),
                  const SizedBox(height: 8),
                  _BarDua(tren),
                ]),
              ),
              SectionHeader('Rincian ${_p.label}', trailing: Pill(kunci ? 'Dikunci' : 'Berjalan', soft: Soft.gray, icon: kunci ? Icons.lock_rounded : Icons.lock_open_rounded)),
              if (lap == null) GkCard(child: Text('Belum ada jurnal pada periode ini.', style: tMuted)),
              if (lap != null) ...[
                GkCard(
                  child: Column(children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(14)),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('Laba Kotor', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF065F46))),
                              Text(rp(lap.labaKotor), style: const TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                            ]),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: lap.labaBersih >= 0 ? const Color(0xFFF0FDF4) : const Color(0xFFFFF1F2),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Laba Bersih', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: lap.labaBersih >= 0 ? const Color(0xFF065F46) : GK.redDeep)),
                              Text(rp(lap.labaBersih), style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: lap.labaBersih >= 0 ? const Color(0xFF065F46) : GK.redDeep)),
                            ]),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 22),
                    _Grup('Pendapatan', lap.pendapatan, [for (final s in gol('4')) (s.nama, -s.saldo)]),
                    const Divider(height: 24),
                    _Grup('HPP & biaya produksi', -totalHpp, [for (final s in hpp) (s.nama, s.saldo)]),
                    const Divider(height: 24),
                    KV('Laba kotor', rp(lap.labaKotor), strong: true),
                    if (lap.pendapatan > 0) KV('Margin kotor', persen(lap.labaKotor / lap.pendapatan)),
                    const Divider(height: 24),
                    _Grup('Biaya operasional', -totalBiaya, [for (final s in biaya) (s.nama, s.saldo)]),
                  ]),
                ),
                gap10,
                GkCard(
                  tone: lap.labaBersih >= 0 ? Tone.ok : Tone.red,
                  child: Row(children: [
                    const Expanded(child: Text('Laba bersih', style: TextStyle(fontWeight: FontWeight.w700))),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(rp(lap.labaBersih), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                      if (lap.pendapatan > 0) Text(persen(lap.labaBersih / lap.pendapatan), style: const TextStyle(fontSize: 12)),
                    ]),
                  ]),
                ),
                const SectionHeader('Anggaran beban', trailing: OwnerTag()),
                _Anggaran(lap, (_p.sampai.year - _p.dari.year) * 12 + _p.sampai.month - _p.dari.month + 1),
              ],
            ],
          );
        },
      );
}

/// Anggaran vs realisasi beban (Odoo: Budget). Anggaran per bulan × jumlah bulan periode.
class _Anggaran extends StatefulWidget {
  const _Anggaran(this.lap, this.bulan);
  final LaporanKeuangan lap;
  final int bulan;

  @override
  State<_Anggaran> createState() => _AnggaranState();
}

class _AnggaranState extends State<_Anggaran> {
  static final _akun = [for (final k in Akun.NAMA.keys) if (k.startsWith('6')) k];

  Future<void> _atur() async {
    final lama = gk.repo.anggaranBeban;
    final c = {for (final a in _akun) a: TextEditingController(text: lama[a] == null ? '' : angka(lama[a]!))};
    final ok = await showGkSheet<bool>(
      context,
      title: 'Anggaran beban per bulan',
      builder: (context) => Column(children: [
        for (final a in _akun) ...[GkField(label: Akun.NAMA[a]!, controller: c[a]!, white: true, prefix: 'Rp ', keyboard: TextInputType.number), gap10],
        const SizedBox(height: 6),
        GkButton('Simpan', wide: true, onTap: () => Navigator.pop(context, true)),
      ]),
    );
    if (ok != true || !mounted) return;
    await gk.act(context, (r) async {
      await r.simpanAnggaran({for (final a in _akun) a: parseAngka(c[a]!.text).toDouble()});
      return true;
    }, done: 'Anggaran disimpan');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final ang = gk.repo.anggaranBeban;
    if (ang.isEmpty) {
      return GkCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Belum ada anggaran. Atur batas biaya per bulan untuk tiap kelompok beban, lalu bandingkan dengan realisasi.', style: tMuted),
          gap10,
          GkButton('Atur anggaran', kind: BtnKind.outline, small: true, onTap: _atur),
        ]),
      );
    }
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final e in ang.entries) ...[
          () {
            final real = widget.lap.labaRugi.where((s) => s.akun == e.key).fold(0.0, (a, s) => a + s.saldo);
            final batas = e.value * widget.bulan;
            final lewat = real > batas;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(Akun.NAMA[e.key] ?? e.key, style: tB)),
                Text('${rpRingkas(real)} / ${rpRingkas(batas)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: lewat ? GK.red : GK.ink)),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: batas <= 0 ? 0 : (real / batas).clamp(0.0, 1.0), minHeight: 6, color: lewat ? GK.red : GK.ok, backgroundColor: GK.line),
              ),
              if (lewat) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Lewat ${rp(real - batas)}', style: TextStyle(fontSize: 12, color: GK.red))),
              gap10,
            ]);
          }(),
        ],
        GkButton('Ubah anggaran', kind: BtnKind.text, small: true, onTap: _atur),
      ]),
    );
  }
}

/// Nilai stok per tanggal (Odoo: Inventory Valuation at Date), untuk tutup buku akhir bulan.
class NilaiStokScreen extends StatefulWidget {
  const NilaiStokScreen({super.key});

  @override
  State<NilaiStokScreen> createState() => _NilaiStokScreenState();
}

class _NilaiStokScreenState extends State<NilaiStokScreen> {
  // Bawaan: akhir bulan lalu (posisi tutup buku).
  DateTime _t = DateTime(DateTime.now().year, DateTime.now().month, 0);

  @override
  Widget build(BuildContext context) {
    final iso = isoTgl(_t);
    final r = gk.repo.stokPadaTanggal(iso);
    final total = r.barang.fold(0.0, (a, x) => a + x.nilai);
    return GkPage(
      title: 'Nilai stok per tanggal',
      subtitle: tglDari(iso),
      back: true,
      children: [
        GkList(children: [
          GkTile(
            title: 'Tanggal',
            trailing: Text(tglDari(iso), style: tB),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _t, firstDate: DateTime(2020), lastDate: DateTime.now());
              if (d != null) setState(() => _t = d);
            },
          ),
        ]),
        gap10,
        GkCard(
          child: Column(children: [
            KV('Persediaan di jurnal', r.persediaanJurnal == null ? '—' : rp(r.persediaanJurnal!), strong: true),
            KV('Perkiraan qty × modal batch', rp(total)),
            const Note('Total resmi mengikuti jurnal (sama dengan Neraca). Nilai per barang adalah perkiraan dari rata-rata modal batch yang masuk sampai tanggal itu.'),
          ]),
        ),
        SectionHeader('${r.barang.length} barang'),
        if (r.barang.isEmpty) GkCard(child: Text('Tidak ada stok pada tanggal ini.', style: tMuted)),
        if (r.barang.isNotEmpty)
          GkList(children: [
            for (final x in r.barang.take(300))
              GkTile(title: x.p.namaBarang, sub: '${x.p.kodeBarang} · ${angka(x.qty)} pcs', trailing: Text(rp(x.nilai), style: tB)),
          ]),
      ],
    );
  }
}

class _Grup extends StatelessWidget {
  const _Grup(this.judul, this.total, this.baris);
  final String judul;
  final double total;
  final List<(String, double)> baris;

  @override
  Widget build(BuildContext context) => Column(children: [
        KV(judul, total < 0 ? '− ${rp(-total)}' : rp(total), strong: true),
        for (final (n, v) in baris)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 4),
            child: Row(children: [Expanded(child: Text(n, style: tMuted)), Text(rp(v), style: tMuted)]),
          ),
      ]);
}

/// Batang omset (abu) & laba (hijau/merah) per bulan.
class _BarDua extends StatelessWidget {
  const _BarDua(this.data);
  final List<(String, double, double)> data;

  @override
  Widget build(BuildContext context) {
    var maks = 1.0;
    for (final e in data) {
      if (e.$2 > maks) maks = e.$2;
      if (e.$3.abs() > maks) maks = e.$3.abs();
    }
    return Column(children: [
      Wrap(spacing: 14, children: [_Legenda(Color(0xFFD9D5CD), 'Omset'), _Legenda(GK.ok, 'Laba bersih')]),
      const SizedBox(height: 10),
      SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (b, omset, laba) in data)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text(omset > 0 ? ringkas(omset) : '', style: TextStyle(fontSize: 10, color: GK.muted), textScaler: TextScaler.noScaling, maxLines: 1),
                const SizedBox(height: 2),
                Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  _Batang(omset / maks * 110, const Color(0xFFD9D5CD)),
                  const SizedBox(width: 3),
                  _Batang(laba.abs() / maks * 110, laba >= 0 ? GK.ok : GK.red),
                ]),
                const SizedBox(height: 4),
                Text(b, style: tSmall, textScaler: TextScaler.noScaling, maxLines: 1),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

class _Batang extends StatelessWidget {
  const _Batang(this.h, this.c);
  final double h;
  final Color c;

  @override
  Widget build(BuildContext context) =>
      Container(width: 12, height: h < 2 ? 2 : h, decoration: BoxDecoration(color: c, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))));
}

/// Jam produksi per minggu (Senin) dari tugas selesai: screening vs cetak, dibandingkan kapasitas jam kerja.
class _JamMingguan extends StatelessWidget {
  const _JamMingguan(this.selesai, this.aturan);
  final List<BarisLaporanProduksi> selesai;
  final JadwalAturan aturan;

  @override
  Widget build(BuildContext context) {
    final minggu = <DateTime, (double, double)>{};
    for (final b in selesai) {
      final ms = b.task.selesaiTimestamp ?? b.task.mulaiTimestamp;
      if (ms == null) continue;
      final t = DateTime.fromMillisecondsSinceEpoch(ms);
      final senin = DateTime(t.year, t.month, t.day - (t.weekday - 1));
      final screen = b.task.logoBaru ? aturan.jamScreenBaru : aturan.jamScreenAda;
      final total = b.jamNyata ?? b.jamRencana;
      final (s, c) = minggu[senin] ?? (0.0, 0.0);
      minggu[senin] = (s + screen.clamp(0, total), c + (total - screen).clamp(0, double.infinity));
    }
    if (minggu.isEmpty) return Text('Belum ada tugas selesai di periode ini.', style: tMuted);
    final kunci = minggu.keys.toList()..sort();
    final kapasitas = aturan.jamKerjaPerHari * 5;
    var maks = kapasitas;
    for (final v in minggu.values) {
      if (v.$1 + v.$2 > maks) maks = v.$1 + v.$2;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 14, children: [
        _Legenda(GK.amberMid, 'Screening'),
        _Legenda(GK.sky, 'Cetak'),
        _Legenda(GK.hint, 'Kapasitas ${kapasitas.round()} j'),
      ]),
      const SizedBox(height: 10),
      SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final k in kunci)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text('${(minggu[k]!.$1 + minggu[k]!.$2).round()} j', style: TextStyle(fontSize: 10, color: GK.muted), textScaler: TextScaler.noScaling, maxLines: 1),
                const SizedBox(height: 2),
                SizedBox(
                  height: 110,
                  child: Stack(alignment: Alignment.bottomCenter, children: [
                    Positioned(left: 0, right: 0, bottom: kapasitas / maks * 110, child: Container(height: 1, color: GK.hint)),
                    Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      _Batang(minggu[k]!.$2 / maks * 110, GK.sky),
                      _Batang(minggu[k]!.$1 / maks * 110, GK.amberMid),
                    ]),
                  ]),
                ),
                const SizedBox(height: 4),
                Text(tglPendek(k), style: tSmall, textScaler: TextScaler.noScaling, maxLines: 1),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda(this.c, this.t);
  final Color c;
  final String t;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]);
}

// ───────────────────────── Neraca ─────────────────────────

class NeracaScreen extends StatefulWidget {
  const NeracaScreen({super.key});

  @override
  State<NeracaScreen> createState() => _NeracaScreenState();
}

class _NeracaScreenState extends State<NeracaScreen> {
  bool _saldo = false;

  @override
  Widget build(BuildContext context) {
    final hari = DateTime.now();
    const angkaKecil = TextStyle(fontSize: 12);
    return LiveFuture<LaporanJurnal?>(
      load: () => gk.repo.laporanJurnal('2000-01-01', isoTgl(hari)),
      builder: (context, lj) {
        final lap = lj?.laporan;
        final ns = lap?.neracaSaldo ?? const <SaldoAkun>[];
        List<SaldoAkun> gol(String g) => ns.where((s) => s.akun.startsWith(g) && s.saldo.abs() >= 1).toList();
        final selisih = lap == null ? 0.0 : lap.totalAset - lap.totalKewajiban - lap.totalEkuitas;
        final beda = lj?.cek.where((c) => !c.cocok).toList() ?? const <CekKonsistensi>[];
        return GkPage(
          title: 'Neraca',
          subtitle: 'Per ${tgl(hari)}',
          back: true,
          children: [
            SegmentedTabs<bool>(items: const [(false, 'Neraca'), (true, 'Neraca saldo')], value: _saldo, onChanged: (v) => setState(() => _saldo = v)),
            gap14,
            if (lap == null) GkCard(child: Text('Belum ada jurnal.', style: tMuted)),
            if (lap != null && !_saldo) ...[
              GkBanner(
                icon: selisih.abs() < 1 ? Icons.check_circle_rounded : Icons.error_rounded,
                soft: selisih.abs() < 1 ? Soft.ok : Soft.red,
                text: selisih.abs() < 1 ? 'Seimbang · Aset = Kewajiban + Ekuitas' : 'Tidak seimbang, selisih ${rp(selisih)}',
              ),
              gap10,
              GkCard(
                child: Column(children: [
                  _Grup('Aset', lap.totalAset, [for (final s in gol('1')) (s.nama, s.saldo)]),
                  const Divider(height: 24),
                  _Grup('Kewajiban', lap.totalKewajiban, [for (final s in gol('2')) (s.nama, -s.saldo)]),
                  const Divider(height: 24),
                  _Grup('Ekuitas', lap.totalEkuitas, [for (final s in gol('3')) (s.nama, -s.saldo), ('Laba ditahan & berjalan', lap.labaDitahan)]),
                ]),
              ),
              if (beda.isNotEmpty) ...[
                const SectionHeader('Cek jurnal vs data'),
                GkList(children: [
                  for (final c in beda)
                    GkTile(
                      leading: const IconBox(Icons.warning_amber_rounded, soft: Soft.amber),
                      title: c.nama,
                      sub: 'Jurnal ${rp(c.menurutJurnal)} · data ${rp(c.menurutData)}${c.catatan.isEmpty ? '' : ' · ${c.catatan}'}',
                    ),
                ]),
              ],
            ],
            if (lap != null && _saldo)
              GkCard(
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text('Akun', style: tSmall)),
                    SizedBox(width: 88, child: Text('Debit', style: tSmall, textAlign: TextAlign.right)),
                    SizedBox(width: 88, child: Text('Kredit', style: tSmall, textAlign: TextAlign.right)),
                  ]),
                  const Divider(),
                  for (final s in ns)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        SizedBox(width: 44, child: CodeTag(s.akun)),
                        Expanded(child: Text(s.nama, style: angkaKecil, overflow: TextOverflow.ellipsis)),
                        SizedBox(width: 88, child: Text(s.saldo > 0 ? angka(s.saldo) : '', style: angkaKecil, textAlign: TextAlign.right)),
                        SizedBox(width: 88, child: Text(s.saldo < 0 ? angka(-s.saldo) : '', style: angkaKecil, textAlign: TextAlign.right)),
                      ]),
                    ),
                  const Divider(),
                  Row(children: [
                    Expanded(child: Text('Jumlah', style: tB)),
                    SizedBox(width: 88, child: Text(angka(ns.where((s) => s.saldo > 0).fold(0.0, (a, s) => a + s.saldo)), style: tB, textAlign: TextAlign.right)),
                    SizedBox(width: 88, child: Text(angka(ns.where((s) => s.saldo < 0).fold(0.0, (a, s) => a - s.saldo)), style: tB, textAlign: TextAlign.right)),
                  ]),
                ]),
              ),
          ],
        );
      },
    );
  }
}

// ───────────────────────── Jurnal & buku besar ─────────────────────────

class JurnalScreen extends StatefulWidget {
  const JurnalScreen({super.key, this.referensi});
  final String? referensi;

  @override
  State<JurnalScreen> createState() => _JurnalScreenState();
}

class _JurnalScreenState extends State<JurnalScreen> {
  late Periode _p;
  bool _besar = false;
  late String _q;
  late final TextEditingController _searchCtrl;
  String _akun = Akun.KAS;

  @override
  void initState() {
    super.initState();
    _q = widget.referensi ?? '';
    _searchCtrl = TextEditingController(text: _q);
    final ref = widget.referensi?.trim() ?? '';
    if (ref.isNotEmpty) {
      final now = DateTime.now();
      _p = Periode(DateTime(now.year - 2), DateTime(now.year + 1), 'Semua');
    } else {
      _p = Periode.bulanIni();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _dalam(JurnalBaru j) => j.jurnal.tanggal.compareTo(_p.dariIso) >= 0 && j.jurnal.tanggal.compareTo(_p.sampaiIso) <= 0;

  @override
  Widget build(BuildContext context) => LiveFuture<LaporanJurnal?>(
        load: () => gk.repo.laporanJurnal(_p.dariIso, _p.sampaiIso),
        builder: (context, lj) {
          final semua = (lj?.jurnal ?? const <JurnalBaru>[]).where(_dalam).toList()..sort((a, b) => b.jurnal.tanggal.compareTo(a.jurnal.tanggal));
          final q = _q.trim().toLowerCase();
          final terkait = <String>{if (q.isNotEmpty) q};
          if (q.isNotEmpty) {
            for (final inv in gk.db.store.invoices.values) {
              if (inv.nomorInvoice.toLowerCase() == q || inv.id.toLowerCase() == q) {
                terkait.add(inv.id.toLowerCase());
                if (inv.nomorInvoice.isNotEmpty) terkait.add(inv.nomorInvoice.toLowerCase());
              }
            }
            for (final po in gk.db.store.purchaseOrders.values) {
              if (po.nomorPO.toLowerCase() == q || po.id.toLowerCase() == q) {
                final poIdLower = po.id.toLowerCase();
                terkait.add(poIdLower);
                if (po.nomorPO.isNotEmpty) terkait.add(po.nomorPO.toLowerCase());
                for (final h in gk.db.store.hutangPiutangs.values) {
                  if (h.poId == po.id) {
                    terkait.add(h.id.toLowerCase());
                    if ((h.nomorFaktur ?? '').isNotEmpty) {
                      terkait.add(h.nomorFaktur!.toLowerCase());
                    }
                  }
                }
              }
            }
          }
          final list = q.isEmpty
              ? semua
              : semua.where((j) {
                  final ref = j.jurnal.referensi.toLowerCase();
                  final ket = j.jurnal.keterangan.toLowerCase();
                  final id = j.jurnal.id.toLowerCase();
                  final kunci = j.jurnal.kunci.toLowerCase();
                  bool cocokTeks(String s) => terkait.any((t) => s.contains(t));
                  final diBaris = j.baris.any((b) =>
                      cocokTeks((b.pesanan ?? '').toLowerCase()) ||
                      b.akun.toLowerCase().contains(q) ||
                      (Akun.NAMA[b.akun] ?? '').toLowerCase().contains(q));
                  return cocokTeks(ref) || cocokTeks(ket) || cocokTeks(id) || cocokTeks(kunci) || diBaris;
                }).toList();
          return GkPage(
            title: _besar ? 'Buku besar' : 'Jurnal umum',
            subtitle: '${_p.label} · ${semua.length} entri otomatis',
            back: true,
            children: [
              _PilihPeriode(_p, (v) => setState(() => _p = v)),
              gap10,
              UnderlineTabs<bool>(items: const [(false, 'Jurnal umum'), (true, 'Buku besar')], value: _besar, onChanged: (v) => setState(() => _besar = v)),
              gap10,
              if (!_besar) ...[
                GkSearch(hint: 'Cari nomor dokumen atau akun', controller: _searchCtrl, onChanged: (v) => setState(() => _q = v)),
                if (list.isEmpty) const EmptyState(icon: Icons.menu_book_outlined, title: 'Belum ada jurnal', message: 'Jurnal dibuat otomatis dari transaksi.'),
                for (final j in list.take(100)) ...[gap10, _KartuJurnal(j)],
              ],
              if (_besar) ..._bukuBesar(lj),
              gap14,
              const Note('Entri di periode terkunci tidak bisa diubah; koreksi lewat jurnal di periode berjalan.', icon: Icons.lock_outline_rounded),
            ],
          );
        },
      );

  List<Widget> _bukuBesar(LaporanJurnal? lj) {
    // Saldo dibaca menurut saldo normal akun: Aset, HPP, Beban (1, 5, 6) bertambah di debit; lainnya di kredit.
    final normalDebit = const {'1', '5', '6'}.contains(_akun.substring(0, 1));
    final arah = normalDebit ? 1.0 : -1.0;
    final awal = (lj?.saldoAwal[_akun] ?? 0) * arah;
    final mutasi = <(JurnalEntity, double)>[];
    for (final j in (lj?.jurnal ?? const <JurnalBaru>[]).where(_dalam)) {
      final v = j.baris.where((b) => b.akun == _akun).fold(0.0, (a, b) => a + b.debit - b.kredit) * arah;
      if (v != 0) mutasi.add((j.jurnal, v));
    }
    mutasi.sort((a, b) => a.$1.tanggal.compareTo(b.$1.tanggal));
    final total = mutasi.fold(0.0, (a, m) => a + m.$2);
    var saldo = awal;
    return [
      _KartuAkun(
        kode: _akun,
        normalDebit: normalDebit,
        onTap: () async {
          final k = await pilihDariDaftar(context, 'Pilih akun', [for (final e in Akun.NAMA.entries) (e.key, '${e.key} · ${e.value}')]);
          if (k != null) setState(() => _akun = k);
        },
      ),
      gap10,
      GkCard(
        child: Row(children: [
          Expanded(child: _Angka('Saldo awal', awal)),
          Expanded(child: _Angka('Mutasi', total, tanda: true)),
          Expanded(child: _Angka('Saldo akhir', awal + total, tebal: true)),
        ]),
      ),
      gap10,
      if (mutasi.isEmpty)
        const EmptyState(icon: Icons.menu_book_outlined, title: 'Tidak ada mutasi', message: 'Akun ini tidak bergerak di periode yang dipilih.')
      else
        GkCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('TANGGAL & KETERANGAN', style: tSmall.copyWith(fontWeight: FontWeight.w700, letterSpacing: .4))),
              Text('MUTASI · SALDO', style: tSmall.copyWith(fontWeight: FontWeight.w700, letterSpacing: .4)),
            ]),
            const SizedBox(height: 6),
            for (final (i, (j, v)) in mutasi.indexed) ...[
              if (i > 0) Divider(height: 1, color: GK.line),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tglDari(j.tanggal), style: tSmall),
                      const SizedBox(height: 2),
                      Text(j.keterangan, style: const TextStyle(fontSize: 13, height: 1.3), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('${v >= 0 ? '+' : '−'}${angka(v.abs())}', style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()], color: GK.ink)),
                    const SizedBox(height: 2),
                    Text(angka(saldo += v), style: TextStyle(fontFamily: GK.font, fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()], color: GK.muted)),
                  ]),
                ]),
              ),
            ],
          ]),
        ),
    ];
  }
}

/// Kartu pemilih akun buku besar: kode, nama, golongan dan saldo normal; ketuk untuk ganti.
class _KartuAkun extends StatelessWidget {
  const _KartuAkun({required this.kode, required this.normalDebit, required this.onTap});
  final String kode;
  final bool normalDebit;
  final VoidCallback onTap;

  static const _golongan = {'1': 'Aset', '2': 'Kewajiban', '3': 'Ekuitas', '4': 'Pendapatan', '5': 'Harga pokok', '6': 'Beban'};

  @override
  Widget build(BuildContext context) => GkCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          CodeTag(kode),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(Akun.NAMA[kode] ?? kode, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text('${_golongan[kode.substring(0, 1)] ?? 'Akun'} · saldo normal ${normalDebit ? 'debit' : 'kredit'}', style: tSmall),
            ]),
          ),
          Text('Ganti', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: GK.red)),
          Icon(Icons.chevron_right_rounded, color: GK.red, semanticLabel: 'Ganti akun'),
        ]),
      );
}

/// Satu angka ringkasan buku besar: label kecil di atas, nilai dengan angka selebar sama.
class _Angka extends StatelessWidget {
  const _Angka(this.label, this.nilai, {this.tanda = false, this.tebal = false});
  final String label;
  final double nilai;
  final bool tanda, tebal;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(right: 10), // angka panjang di HP 360 tidak menempel ke kolom sebelah
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: tSmall),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('${tanda ? (nilai >= 0 ? '+' : '−') : (nilai < 0 ? '−' : '')}${angka(nilai.abs())}',
              style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: tebal ? FontWeight.w800 : FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()], color: GK.ink)),
        ),
      ]));
}

class _KartuJurnal extends StatelessWidget {
  const _KartuJurnal(this.j);
  final JurnalBaru j;

  @override
  Widget build(BuildContext context) => GkCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: DocNumber(j.jurnal.referensi)),
            if (j.jurnal.dibalikDari != null) const Pill('Pembalik', soft: Soft.amber),
            const SizedBox(width: 6),
            Text(tglDari(j.jurnal.tanggal), style: tSmall),
          ]),
          Text(j.jurnal.keterangan, style: tMuted),
          const SizedBox(height: 6),
          for (final b in j.baris)
            Padding(
              padding: EdgeInsets.only(left: b.kredit > 0 ? 20 : 0, top: 3),
              child: Row(children: [
                CodeTag(b.akun),
                const SizedBox(width: 8),
                Expanded(child: Text(Akun.NAMA[b.akun] ?? b.akun, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
                Text(angka(b.debit > 0 ? b.debit : b.kredit), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              ]),
            ),
        ]),
      );
}

// ───────────────────────── Laba per pesanan & analisis customer ─────────────────────────

class LabaPesananScreen extends StatefulWidget {
  const LabaPesananScreen({super.key, this.customer = false});
  final bool customer;

  @override
  State<LabaPesananScreen> createState() => _LabaPesananScreenState();
}

class _LabaPesananScreenState extends State<LabaPesananScreen> {
  Periode _p = Periode.bulanIni();
  late bool _cust = widget.customer;

  Future<(List<(InvoiceEntity, LabaPesanan)>, List<AnalisisCustomer>)> _muat() async {
    final out = <(InvoiceEntity, LabaPesanan)>[];
    for (final inv in gk.db.store.invoices.values) {
      final t = normalTanggal(inv.tanggal);
      if (t.compareTo(_p.dariIso) < 0 || t.compareTo(_p.sampaiIso) > 0 || inv.statusPesanan.toLowerCase() == 'batal') continue;
      final l = await gk.repo.labaPesanan(inv.id);
      if (l != null && l.pendapatan > 0) out.add((inv, l));
    }
    out.sort((a, b) => a.$2.marginPersen.compareTo(b.$2.marginPersen));
    final n = DateTime.now();
    final cust = await gk.repo.analisisCustomer(isoTgl(DateTime(n.year - 1, n.month, n.day)), isoTgl(n));
    return (out, cust..sort((a, b) => b.omzet.compareTo(a.omzet)));
  }

  @override
  Widget build(BuildContext context) => LiveFuture(
        load: _muat,
        builder: (context, d) {
          final (list, cust) = d;
          int n(bool Function(double) f) => list.where((e) => f(e.$2.marginPersen)).length;
          final rentang = [
            ('<10%', GK.redDeep, n((m) => m < 10)),
            ('10–15%', GK.amberMid, n((m) => m >= 10 && m < 15)),
            ('15–25%', GK.ok, n((m) => m >= 15 && m < 25)),
            ('>25%', GK.sky, n((m) => m >= 25)),
          ];
          return GkPage(
            title: _cust ? 'Analisis customer' : 'Laba per pesanan',
            subtitle: _cust ? '12 bulan terakhir · ${cust.length} customer' : '${_p.label} · ${list.length} invoice',
            back: true,
            actions: [
              if (_cust && cust.isNotEmpty)
                GkIconButton(
                  icon: Icons.table_chart_outlined,
                  label: 'Ekspor ranking ke Excel',
                  onTap: () async {
                    final bytes = await ExcelService.exportRankingCustomer(cust, gk.db.store.customers);
                    final nama = 'Ranking_Customer_${Formatters.getCurrentDateStr()}.xlsx';
                    await SharePlus.instance.share(ShareParams(
                      files: [XFile.fromData(bytes, name: nama, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
                      fileNameOverrides: [nama],
                    ));
                  },
                ),
            ],
            children: [
              SegmentedTabs<bool>(items: const [(false, 'Per pesanan'), (true, 'Per customer')], value: _cust, onChanged: (v) => setState(() => _cust = v)),
              gap10,
              if (!_cust) ...[
                _PilihPeriode(_p, (v) => setState(() => _p = v)),
                gap14,
                Builder(builder: (context) {
                  final totOmzet = list.fold(0.0, (a, e) => a + e.$2.pendapatan);
                  final totLaba = list.fold(0.0, (a, e) => a + e.$2.laba);
                  final totHppBiaya = totOmzet - totLaba;
                  final avgMargin = totOmzet <= 0 ? 0.0 : totLaba / totOmzet;
                  return IndoPackHeroCutoutCard(
                    title: 'Laba Kotor Periode ${_p.label}',
                    heroValue: rp(totLaba),
                    subtitle: '${list.length} invoice · Analisis Margin per Pesanan (FIFO)',
                    trendLabel: 'Margin ${persen(avgMargin)}',
                    metrics: [
                      (label: 'Total Omzet', value: rpRingkas(totOmzet)),
                      (label: 'HPP FIFO + Biaya', value: rpRingkas(totHppBiaya)),
                      (label: 'Invoice', value: '${list.length}'),
                    ],
                  );
                }),
                gap14,
                GkCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Sebaran margin', style: tB),
                    const SizedBox(height: 10),
                    StackedBar([for (final (_, c, v) in rentang) (v, c)]),
                    const SizedBox(height: 8),
                    Wrap(spacing: 12, runSpacing: 4, children: [for (final (l, c, v) in rentang) _Legenda(c, '$l · $v')]),
                  ]),
                ),
                const SectionHeader('Profitabilitas per Invoice'),
                if (list.isEmpty) GkCard(child: Text('Belum ada pesanan pada periode ini.', style: tMuted)),
                for (final (inv, l) in list) ...[
                  _StitchProfitInvoiceCard(
                    inv: inv,
                    customerName: namaCustomer(inv.customerId),
                    laba: l,
                    onTap: () => bukaRute(context, 'order:${inv.id}'),
                  ),
                  gap10,
                ],
              ],
              if (_cust) ...[
                if (cust.isEmpty) GkCard(child: Text('Belum ada pesanan.', style: tMuted)),
                // Seperti laporan penjualan per Industry di Odoo: jenis usaha mana yang paling banyak beli.
                if (cust.any((c) => (gk.db.store.customers[c.customerId]?.jenisUsaha ?? '').isNotEmpty)) ...[
                  GkCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Omzet per jenis usaha', style: tB),
                      const SizedBox(height: 6),
                      for (final e in () {
                        final m = <String, double>{};
                        for (final c in cust) {
                          final j = gk.db.store.customers[c.customerId]?.jenisUsaha;
                          final k = (j == null || j.isEmpty) ? 'Belum diisi' : j;
                          m[k] = (m[k] ?? 0) + c.omzet;
                        }
                        return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
                      }())
                        KV(e.key, rpRingkas(e.value)),
                    ]),
                  ),
                  const SectionHeader('Per customer'),
                ],
                for (final c in cust) ...[
                  GkCard(
                    onTap: () => bukaRute(context, 'customer:${c.customerId}'),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Monogram(c.nama, tone: toneFor(c.nama), small: true),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(c.nama, style: tB), Text('${c.jumlahPesanan} pesanan', style: tSmall)])),
                        Text(rpRingkas(c.omzet), style: tB),
                      ]),
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        if (c.jumlahPesanan > 0) Pill('Rata ${rpRingkas(c.omzet / c.jumlahPesanan)}/pesanan', soft: Soft.gray),
                        if (c.marginPersen != null) Pill('Margin rata ${c.marginPersen!.round()}%', soft: Soft.gray),
                        if (c.rataHariBayar != null) Pill('Bayar rata ${c.rataHariBayar!.round()} hari', soft: c.rataHariBayar! > 14 ? Soft.amber : Soft.gray),
                        if (c.piutang > 0) Pill('Piutang ${rpRingkas(c.piutang)}', soft: Soft.amber),
                      ]),
                    ]),
                  ),
                  gap10,
                ],
              ],
            ],
          );
        },
      );
}

// ───────────────────────── Laporan produksi ─────────────────────────

class LaporanProduksiScreen extends StatefulWidget {
  const LaporanProduksiScreen({super.key});

  @override
  State<LaporanProduksiScreen> createState() => _LaporanProduksiScreenState();
}

class _LaporanProduksiScreenState extends State<LaporanProduksiScreen> {
  Periode _p = Periode.bulanIni();

  @override
  Widget build(BuildContext context) => LiveFuture<LaporanProduksi>(
        load: () => gk.repo.laporanProduksi(LocalDate.fromDateTime(_p.dari), LocalDate.fromDateTime(_p.sampai)),
        builder: (context, l) {
          final selesai = l.baris.where((b) => b.task.status == 'Selesai').toList();
          final cup = selesai.fold(0, (a, b) => a + b.task.qtyTarget);
          final reject = selesai.fold(0, (a, b) => a + b.task.qtyReject);
          final jamNyata = selesai.fold(0.0, (a, b) => a + (b.jamNyata ?? 0));
          final jamRencana = selesai.fold(0.0, (a, b) => a + b.jamRencana);
          final telat = l.baris.where((b) => b.telat).length;
          final op = <String, List<BarisLaporanProduksi>>{};
          for (final b in selesai) {
            final nama = b.task.operator?.trim() ?? '';
            op.putIfAbsent(nama.isEmpty ? 'Tanpa nama' : nama, () => []).add(b);
          }
          final alasan = l.alasanTelat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
          final rej = l.reject.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
          return GkPage(
            title: 'Laporan produksi',
            subtitle: '${tglPendek(_p.dari)}–${tglPendek(_p.sampai)} · ${l.baris.length} tugas',
            back: true,
            children: [
              _PilihPeriode(_p, (v) => setState(() => _p = v)),
              gap14,
              Two(
                StatCard(icon: Icons.local_cafe_rounded, soft: Soft.sky, value: angka(cup), label: 'Cup tersablon'),
                StatCard(icon: Icons.schedule_rounded, soft: Soft.ink, value: '${jamNyata.round()} / ${jamRencana.round()} j', label: 'Jam nyata / rencana'),
              ),
              gap10,
              Two(
                StatCard(icon: Icons.verified_rounded, soft: Soft.ok, value: cup + reject == 0 ? '0%' : persen(reject / (cup + reject)), label: 'Reject rata-rata'),
                StatCard(icon: Icons.alarm_rounded, soft: telat > 0 ? Soft.red : Soft.gray, value: '$telat tugas', label: 'Telat'),
              ),
              const SectionHeader('Jam terpakai per minggu'),
              GkCard(child: _JamMingguan(selesai, gk.repo.aturanJadwal(gk.db.store.companyProfile))),
              const SectionHeader('Efektivitas mesin (OEE)'),
              for (final o in gk.repo.oee(_p.dari, _p.sampai)) ...[
                GkCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(o.nama, style: tB)),
                      Text(o.oee == null ? '—' : persen(o.oee!), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: o.oee == null ? GK.muted : (o.oee! >= 0.6 ? GK.ok : GK.red))),
                    ]),
                    gap10,
                    KV('Ketersediaan', o.ketersediaan == null ? '—' : persen(o.ketersediaan!)),
                    KV('Kinerja (kecepatan)', o.kinerja == null ? '—' : persen(o.kinerja!)),
                    KV('Kualitas (lolos QC)', o.kualitas == null ? '—' : persen(o.kualitas!)),
                    KV('Mesin berhenti', '${desimal(o.jamBerhenti)} jam'),
                    if (o.alasan.isNotEmpty)
                      Text('Terbanyak: ${(o.alasan.entries.toList()..sort((x, y) => y.value.compareTo(x.value))).take(3).map((e) => '${e.key} ${desimal(e.value)} j').join(' · ')}', style: tSmall),
                  ]),
                ),
                gap10,
              ],
              const Note('OEE = ketersediaan × kinerja × kualitas. Rata-rata industri ±60%, kelas dunia ±85%. Catat "Mesin berhenti" di Produksi dan tap Mulai/Selesai supaya angkanya terukur.'),
              const SectionHeader('Kinerja operator'),
              if (op.isEmpty) GkCard(child: Text('Belum ada tugas selesai.', style: tMuted)),
              if (op.isNotEmpty)
                GkList(children: [
                  for (final e in op.entries)
                    Builder(builder: (context) {
                      final q = e.value.fold(0, (a, b) => a + b.task.qtyTarget), r = e.value.fold(0, (a, b) => a + b.task.qtyReject);
                      final j = e.value.fold(0.0, (a, b) => a + (b.jamNyata ?? 0));
                      final t = e.value.where((b) => b.telat).length;
                      return GkTile(
                        leading: Monogram(e.key, tone: toneFor(e.key), small: true),
                        title: e.key,
                        sub: '${angka(q)} cup · ${j.round()} j${t > 0 ? ' · telat $t×' : ''}',
                        trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(j > 0 ? '${(q / j).round()}/j' : '—', style: tB),
                          Text('reject ${q + r == 0 ? '0%' : persen(r / (q + r))}', style: tSmall),
                        ]),
                      );
                    }),
                ]),
              if (alasan.isNotEmpty) ...[
                const SectionHeader('Alasan telat terbanyak'),
                GkList(children: [for (final a in alasan) GkTile(title: a.key, trailing: Text('${a.value}×', style: tB))]),
              ],
              if (rej.isNotEmpty) ...[
                const SectionHeader('Penyebab reject'),
                GkList(children: [for (final a in rej) GkTile(title: a.key, trailing: Text(angka(a.value), style: tB))]),
              ],
              if (l.rejectSupplier.isNotEmpty) ...[
                const SectionHeader('Reject per supplier cup'),
                const Note('Bahan klaim ke supplier. Supplier = barang masuk terakhir sebelum tugas selesai; cek alasannya, reject karena sablon bukan salah supplier.'),
                gap10,
                GkList(children: [
                  for (final r in l.rejectSupplier)
                    GkTile(
                      title: r.supplier,
                      sub: [for (final a in r.alasan.entries) '${a.key} ${angka(a.value)}'].join(' · '),
                      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                        Text('${angka(r.qty)} pcs', style: tB),
                        Text(rp(r.nilai), style: tSmall),
                      ]),
                    ),
                ]),
              ],
            ],
          );
        },
      );
}

// ───────────────────────── Stok lambat laku ─────────────────────────

class StokLambatScreen extends StatelessWidget {
  const StokLambatScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final batas = isoTgl(DateTime.now().subtract(const Duration(days: 30)));
        final terakhir = <String, String>{};
        for (final m in gk.db.stockMovements.where((m) => m.tipe == 'KELUAR')) {
          final t = normalTanggal(m.tanggal);
          if ((terakhir[m.kodeBarang] ?? '').compareTo(t) < 0) terakhir[m.kodeBarang] = t;
        }
        final list = gk.db.store.products.values.where((p) => p.stockQty > 0 && (terakhir[p.kodeBarang] ?? '').compareTo(batas) < 0).toList()
          ..sort((a, b) => (terakhir[a.kodeBarang] ?? '').compareTo(terakhir[b.kodeBarang] ?? ''));
        return GkPage(
          title: 'Stok lambat laku',
          subtitle: 'Tidak keluar > 30 hari · ${list.length} produk',
          back: true,
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GK.line)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('SKU Diam', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: GK.muted)),
                      Text('${list.length} SKU', style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.ink)),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GK.line)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Total Pcs', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: GK.muted)),
                      Text(angka(list.fold(0, (a, p) => a + p.stockQty)), style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.amber)),
                    ]),
                  ),
                ),
              ],
            ),
            gap14,
            if (list.isEmpty) const EmptyState(icon: Icons.check_circle_outline_rounded, title: 'Semua stok bergerak', message: 'Tidak ada produk yang diam lebih dari 30 hari.'),
            if (list.isNotEmpty)
              GkList(children: [
                for (final p in list)
                  GkTile(
                    leading: const IconBox(Icons.hourglass_empty_rounded, soft: Soft.amber),
                    title: p.namaBarang,
                    sub: terakhir[p.kodeBarang] == null ? 'Belum pernah keluar' : 'Terakhir keluar ${tglDari(terakhir[p.kodeBarang])}',
                    onTap: () => bukaRute(context, 'produk:${p.kodeBarang}'),
                    trailing: Text('${angka(p.stockQty)} pcs', style: tB),
                  ),
              ]),
          ],
        );
      });
}

// ───────────────────────── Kunci periode ─────────────────────────

class KunciPeriodeScreen extends StatelessWidget {
  const KunciPeriodeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    final akhir = DateTime(n.year, n.month, 0);
    final p = Periode(DateTime(akhir.year, akhir.month), akhir, '${bulanPanjang[akhir.month - 1]} ${akhir.year}');
    final rentang = '1–${akhir.day} ${bulanPendek[akhir.month - 1]}';
    return LiveFuture<(String?, LaporanJurnal?)>(
      load: () async => (await gk.repo.tanggalTutupBuku(), await gk.repo.laporanJurnal('2000-01-01', p.sampaiIso)),
      builder: (context, d) {
        final (tutup, lj) = d;
        final sudah = _terkunci(tutup, p);
        final menunggu = gk.db.store.invoices.values.where((i) {
          final t = normalTanggal(i.tanggal);
          return t.compareTo(p.dariIso) >= 0 && t.compareTo(p.sampaiIso) <= 0 && i.statusApproval == 'Menunggu Persetujuan';
        }).length;
        final faktur = gk.db.store.hutangPiutangs.values.where((h) => h.statusFaktur == 'MENUNGGU').length;
        // Tutup buku ala Odoo: mutasi bank sudah tercatat semua & opname stok bulan itu sudah dilakukan.
        bool diPeriode(String tgl) {
          final t = normalTanggal(tgl);
          return t.compareTo(p.dariIso) >= 0 && t.compareTo(p.sampaiIso) <= 0;
        }
        final mutasiBelum = gk.db.bankMutations.where((m) => !m.isMatched && diPeriode(m.tanggal)).length;
        final bulan = p.sampaiIso.substring(0, 7);
        final sudahOpname = gk.db.activityLogs.any((l) => l.tipe == 'OPNAME_SESI' && normalTanggal(l.tanggal).startsWith(bulan)) ||
            gk.db.stockMovements.any((m) => m.tipe == 'OPNAME' && normalTanggal(m.tanggal).startsWith(bulan));
        final lap = lj?.laporan;
        final seimbang = lap != null && (lap.totalAset - lap.totalKewajiban - lap.totalEkuitas).abs() < 1;
        final beda = lj?.cek.where((c) => !c.cocok).length ?? 0;
        return GkPage(
          title: 'Kunci ${p.label}',
          under: const OwnerTag(),
          back: true,
          bottom: StickyBar(children: [
            GkButton(
              sudah ? 'Sudah dikunci' : 'Kunci periode',
              icon: Icons.lock_rounded,
              wide: true,
              onTap: sudah || !gk.isOwner || lap == null || menunggu > 0
                  ? null
                  : () async {
                      final ya = await confirmDialog(context, title: 'Kunci ${p.label}?', message: 'Transaksi $rentang tidak bisa diubah lagi.', yes: 'Kunci', icon: Icons.lock_rounded);
                      if (ya && context.mounted) await gk.act(context, (r) => r.tutupBuku(p.sampaiIso), done: '${p.label} dikunci');
                    },
            ),
          ]),
          children: [
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: GK.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Checklist Tutup Buku · ${p.label}', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                          Text('Periode $rentang', style: TextStyle(fontFamily: GK.font, fontSize: 11, color: GK.muted)),
                        ]),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: sudah ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          sudah ? 'Sudah Dikunci' : 'Belum Dikunci',
                          style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: sudah ? const Color(0xFF065F46) : const Color(0xFF92400E)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            gap10,
            GkCard(
              child: Column(children: [
                _Cek(menunggu == 0 ? _C.ok : _C.gagal, menunggu == 0 ? 'Semua invoice sudah diputuskan' : '$menunggu invoice menunggu persetujuan'),
                _Cek(lap != null ? _C.ok : _C.gagal, lap != null ? 'Jurnal sudah dibuat' : 'Belum ada jurnal'),
                _Cek(faktur == 0 ? _C.ok : _C.awas, faktur == 0 ? 'Faktur supplier lengkap' : '$faktur faktur supplier belum lengkap', faktur == 0 ? null : 'Hutang pakai harga PO · tetap boleh dikunci'),
                _Cek(mutasiBelum == 0 ? _C.ok : _C.awas, mutasiBelum == 0 ? 'Mutasi bank sudah tercatat' : '$mutasiBelum mutasi bank belum tercatat',
                    mutasiBelum == 0 ? 'Impor mutasi tiap rekening untuk cek saldo' : 'Buka Rekonsiliasi bank'),
                _Cek(sudahOpname ? _C.ok : _C.awas, sudahOpname ? 'Opname stok ${p.label} sudah dilakukan' : 'Belum ada opname stok ${p.label}', sudahOpname ? null : 'Persediaan di Neraca belum dicocokkan fisik'),
                _Cek(seimbang ? _C.ok : _C.gagal, seimbang ? 'Neraca seimbang' : 'Neraca belum seimbang'),
                if (beda > 0) _Cek(_C.awas, '$beda cek jurnal vs data berselisih', 'Lihat di Neraca'),
              ]),
            ),
            gap10,
            if (tutup != null) ...[Note('Saat ini terkunci sampai ${tglDari(tutup)}.', icon: Icons.lock_outline_rounded), gap10],
            Note('Setelah dikunci, transaksi $rentang tidak bisa diubah staf maupun Owner. Koreksi lewat jurnal di bulan berjalan.', icon: Icons.lock_outline_rounded),
          ],
        );
      },
    );
  }
}

enum _C { ok, awas, gagal }

class _Cek extends StatelessWidget {
  const _Cek(this.c, this.title, [this.sub]);
  final _C c;
  final String title;
  final String? sub;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          IconBox(
            switch (c) { _C.ok => Icons.check_rounded, _C.awas => Icons.warning_amber_rounded, _C.gagal => Icons.close_rounded },
            soft: switch (c) { _C.ok => Soft.ok, _C.awas => Soft.amber, _C.gagal => Soft.red },
            size: 32,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: tB),
              if (sub != null) Text(sub!, style: tSmall),
            ]),
          ),
        ]),
      );
}


/// Laporan biaya kirim (Odoo: shipping cost analysis): ongkir dibayar, ditagihkan ke customer, bersih, dan % penjualan terkirim.
class LaporanOngkirScreen extends StatefulWidget {
  const LaporanOngkirScreen({super.key});

  @override
  State<LaporanOngkirScreen> createState() => _LaporanOngkirScreenState();
}

class _LaporanOngkirScreenState extends State<LaporanOngkirScreen> {
  Periode _p = Periode.bulanIni();

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final l = gk.repo.laporanBiayaKirim(_p.dariIso, _p.sampaiIso);
        final bersih = l.ongkir - l.ditagih;
        String pct(double a, double b) => b <= 0 ? '—' : persen(a / b);
        String namaBulan(String k) {
          final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(k);
          return m == null ? k : '${bulanPendek[int.parse(m.group(2)!) - 1]} ${m.group(1)}';
        }

        List<Widget> tabel(String judul, List<BarisOngkir> baris, {bool bulan = false}) => baris.isEmpty
            ? const []
            : [
                SectionHeader(judul),
                GkList(children: [
                  for (final b in baris)
                    GkTile(
                      title: bulan ? namaBulan(b.nama) : b.nama,
                      sub: [
                        '${b.kirim} kiriman',
                        if (b.ditagih > 0) 'ditagih ${rp(b.ditagih)}',
                        if (b.penjualan > 0) '${pct(b.ongkir - b.ditagih, b.penjualan)} dari penjualan',
                      ].join(' · '),
                      trailing: Text(rp(b.ongkir - b.ditagih), style: tB),
                    ),
                ]),
              ];
        return GkPage(
          title: 'Biaya kirim',
          subtitle: _p.label,
          back: true,
          children: [
            _PilihPeriode(_p, (v) => setState(() => _p = v)),
            gap14,
            GkCard(
              leafL: true,
              tone: Tone.ink,
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Biaya ongkir bersih', style: TextStyle(color: Color(0xFFD9D5CD), fontWeight: FontWeight.w600)),
                Text(rp(bersih), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                Text('${pct(bersih, l.penjualan)} dari penjualan terkirim ${rpRingkas(l.penjualan)}', style: const TextStyle(color: Color(0xFFD9D5CD), fontSize: 12)),
              ]),
            ),
            gap10,
            GkCard(
              child: Column(children: [
                KV('Ongkir dibayar dari kas', rp(l.ongkir)),
                KV('Ditagihkan ke customer', rp(l.ditagih)),
                KV('Kiriman', '${l.kirim}'),
                KV('Ongkir dibayar penerima', '${l.dibayarPenerima} kiriman'),
              ]),
            ),
            if (l.kirim == 0 && l.ongkir == 0) ...[gap10, const Note('Belum ada kiriman atau ongkir di periode ini.')],
            ...tabel('Per bulan', l.perBulan, bulan: true),
            ...tabel('Per ekspedisi', l.perEkspedisi),
            ...tabel('Per provinsi tujuan', l.perProvinsi),
            ...tabel('Customer dengan ongkir terbesar', l.perCustomer.take(10).toList()),
          ],
        );
      });
}

// ───────────────────────── Widget Bantu Stitch (Laporan) ─────────────────────────

class _StitchLabaUsahaCard extends StatelessWidget {
  const _StitchLabaUsahaCard({
    required this.title,
    required this.labaBersih,
    required this.pendapatan,
    required this.beban,
    required this.badgeText,
    required this.kunci,
  });

  final String title;
  final double? labaBersih;
  final double? pendapatan;
  final double? beban;
  final String badgeText;
  final bool kunci;

  @override
  Widget build(BuildContext context) {
    final l = labaBersih ?? 0;
    final p = pendapatan ?? 0;
    final pct = (p > 0 && labaBersih != null) ? (l / p).clamp(-1.0, 1.0) : 0.0;
    final positif = l >= 0;
    final ringColor = positif ? const Color(0xFF047857) : GK.redDeep;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(title, style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w600, color: GK.muted)),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: kunci ? const Color(0xFFD1FAE5) : const Color(0xFFF4F5F7),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(badgeText, style: TextStyle(fontFamily: GK.font, fontSize: 10, fontWeight: FontWeight.w700, color: kunci ? const Color(0xFF065F46) : GK.muted)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        labaBersih == null ? '—' : rp(l),
                        style: TextStyle(
                          fontFamily: GK.font,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: labaBersih == null ? GK.ink : ringColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('Margin Bersih Usaha · Ketuk untuk detail', style: TextStyle(fontFamily: GK.font, fontSize: 11, color: GK.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 60,
                height: 60,
                child: CustomPaint(
                  painter: _RingGaugePainter(fraction: pct.abs(), color: ringColor),
                  child: Center(
                    child: Text(
                      p > 0 && labaBersih != null ? persen(l / p) : '—',
                      style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w800, color: ringColor),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (pendapatan != null || beban != null) ...[
            const SizedBox(height: 12),
            Container(height: 1, color: GK.line),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text('Omzet: ${pendapatan == null ? '—' : rpRingkas(pendapatan!)}', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink)),
                ),
                Text('Total Beban: ${beban == null ? '—' : rpRingkas(beban!)}', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.muted)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  _RingGaugePainter({required this.fraction, required this.color});
  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 5;
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFFF1F5F9)..style = PaintingStyle.stroke..strokeWidth = 6);
    if (fraction <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      fraction.clamp(0.0, 1.0) * math.pi * 2,
      false,
      Paint()..color = color..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeWidth = 6,
    );
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter old) => old.fraction != fraction || old.color != color;
}

class _StitchKomposisiLabaCard extends StatelessWidget {
  const _StitchKomposisiLabaCard({
    required this.pendapatan,
    required this.hpp,
    required this.biaya,
    required this.labaBersih,
  });

  final double pendapatan, hpp, biaya, labaBersih;

  @override
  Widget build(BuildContext context) {
    final maks = [pendapatan.abs(), hpp.abs(), biaya.abs(), labaBersih.abs(), 1.0].reduce(math.max);
    Widget colBar(String label, double val, Color color) {
      final frac = (val.abs() / maks).clamp(0.08, 1.0);
      return Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              rpRingkas(val),
              style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Container(
              height: 92,
              alignment: Alignment.bottomCenter,
              child: Container(
                width: 34,
                height: 82 * frac,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(14), bottom: Radius.circular(6)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    }

    return GkCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Komposisi Laba Rugi', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink))),
              Text('Ringkasan Periode', style: TextStyle(fontFamily: GK.font, fontSize: 11, color: GK.muted)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              colBar('Pendapatan', pendapatan, const Color(0xFF047857)),
              colBar('HPP FIFO', hpp, const Color(0xFF9B0B24)),
              colBar('Beban Ops', biaya, const Color(0xFFD97706)),
              colBar('Laba Bersih', labaBersih, labaBersih >= 0 ? const Color(0xFF2563EB) : GK.redDeep),
            ],
          ),
        ],
      ),
    );
  }
}

class _StitchKomposisiBebanDonutCard extends StatelessWidget {
  const _StitchKomposisiBebanDonutCard({required this.hpp, required this.biaya});
  final double hpp, biaya;

  @override
  Widget build(BuildContext context) {
    final total = hpp + biaya;
    final pctHpp = total <= 0 ? 0 : ((hpp / total) * 100).round();
    final pctBiaya = total <= 0 ? 0 : (100 - pctHpp);

    return GkCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Komposisi HPP & Beban', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink))),
              Text('Total ${rpRingkas(total)}', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.muted)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 80,
                height: 80,
                child: CustomPaint(
                  painter: _BebanDonutPainter(hpp: hpp, biaya: biaya),
                  child: Center(
                    child: Text(rpRingkas(total), style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w800, color: GK.ink)),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF9B0B24), shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Expanded(child: Text('HPP & Produksi ($pctHpp%)', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w600, color: GK.muted))),
                        Text(rpRingkas(hpp), style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w800, color: GK.ink)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF2563EB), shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Expanded(child: Text('Biaya Operasional ($pctBiaya%)', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w600, color: GK.muted))),
                        Text(rpRingkas(biaya), style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w800, color: GK.ink)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BebanDonutPainter extends CustomPainter {
  _BebanDonutPainter({required this.hpp, required this.biaya});
  final double hpp, biaya;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 6;
    const stroke = 10.0;
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFFF1F5F9)..style = PaintingStyle.stroke..strokeWidth = stroke);
    final total = hpp + biaya;
    if (total <= 0) return;
    final sweep1 = (hpp / total) * math.pi * 2;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep1,
      false,
      Paint()..color = const Color(0xFF9B0B24)..style = PaintingStyle.stroke..strokeWidth = stroke,
    );
    if (biaya > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2 + sweep1,
        (biaya / total) * math.pi * 2,
        false,
        Paint()..color = const Color(0xFF2563EB)..style = PaintingStyle.stroke..strokeWidth = stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BebanDonutPainter old) => old.hpp != hpp || old.biaya != biaya;
}

class _StitchProfitInvoiceCard extends StatelessWidget {
  const _StitchProfitInvoiceCard({
    required this.inv,
    required this.customerName,
    required this.laba,
    required this.onTap,
  });

  final InvoiceEntity inv;
  final String customerName;
  final LabaPesanan laba;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hppBiaya = laba.pendapatan - laba.laba;
    final ok = laba.marginPersen >= 15;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: GK.line),
            boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 10, offset: Offset(0, 3))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(inv.nomorInvoice, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                        Text(customerName, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, color: GK.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: ok ? const Color(0xFFD1FAE5) : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Margin ${desimal(laba.marginPersen)}%',
                      style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: ok ? const Color(0xFF065F46) : const Color(0xFF92400E)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(height: 1, color: GK.line),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Omzet ${rpRingkas(laba.pendapatan)} · HPP ${rpRingkas(hppBiaya)}',
                      style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    '${laba.laba >= 0 ? '+' : ''}${rp(laba.laba)}',
                    style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w800, color: laba.laba >= 0 ? const Color(0xFF047857) : GK.redDeep, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
