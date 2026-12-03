// Stok (artboard E-Stok, E-ProdukDetail, E-ProdukForm, E-StokOpname, E-MasterList).
import 'package:file_picker/file_picker.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/excel_service.dart';
import '../../core/laporan_excel.dart';
import '../../core/helpers.dart' show Formatters, KATEGORI_BAHAN, kodeSkuOtomatis;
import '../../core/indopack_repository.dart';
import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';
import '../../core/ongkir.dart' show Kemasan;
import 'kemasan_sheet.dart';
import 'opname_acc.dart';
import '../../core/opname.dart';
import '../../core/retur_supplier.dart';
import '../../core/catat_galat.dart';
import '../../core/opname_bersama.dart';
import '../../core/opname_berkala.dart';
import 'ekspor.dart' show bagikanXlsx, pilihPeriodeEkspor;
import 'restock.dart' show BarangMasukScreen;
import 'hpp.dart' show pilihDariDaftar;

enum _Saring { semua, menipis, habis, lambat }

class _DataStok {
  _DataStok(this.dipesan, this.saran, this.lambat);
  final Map<String, int> dipesan;
  final List<SaranRestock> saran;
  final Map<String, StokLambat> lambat;

  static Future<_DataStok> load() async {
    final dipesan = await gk.repo.stokDipesan();
    return _DataStok(
      dipesan,
      await gk.repo.saranRestock(denganSupplier: false),
      // Barang yang sedang dipesan pesanan aktif tidak dianggap lambat laku.
      {for (final s in await gk.repo.stokLambatLaku(30)) if ((dipesan[s.kodeBarang] ?? 0) == 0) s.kodeBarang: s},
    );
  }
}

class StokScreen extends StatefulWidget {
  const StokScreen({super.key});

  @override
  State<StokScreen> createState() => _StokScreenState();
}

class _StokScreenState extends State<StokScreen> {
  var _saring = _Saring.semua;
  String _kat = 'Semua';
  String _q = '';
  bool _donutByNilai = true;

  void _menuGudang(BuildContext context) {
    showGkSheet<void>(
      context,
      title: 'Operasional Gudang & Excel',
      builder: (ctx) => Column(
        children: [
          GkTile(
            leading: const IconBox(Icons.fact_check_outlined, soft: Soft.sky),
            title: 'Stok opname fisik',
            onTap: () {
              Navigator.pop(ctx);
              bukaRute(context, 'opname');
            },
          ),
          if (!gk.isOperator)
            GkTile(
              leading: const IconBox(Icons.move_to_inbox_outlined, soft: Soft.ok),
              title: 'Barang masuk tanpa PO',
              onTap: () {
                Navigator.pop(ctx);
                go(context, const BarangMasukScreen());
              },
            ),
          GkTile(
            leading: const IconBox(Icons.history_rounded, soft: Soft.amber),
            title: 'Riwayat restock & mutasi',
            onTap: () {
              Navigator.pop(ctx);
              bukaRute(context, 'riwayat_restock');
            },
          ),
          GkTile(
            leading: const IconBox(Icons.table_chart_outlined, soft: Soft.gray),
            title: 'Kelola Excel Master & Stok',
            onTap: () {
              Navigator.pop(ctx);
              _menuExcel(context);
            },
          ),
        ],
      ),
    );
  }

  void _pilihKategori(List<String> opsi) {
    showGkSheet<void>(
      context,
      title: 'Filter Kategori SKU',
      builder: (ctx) => Column(
        children: [
          for (final k in opsi)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _kat == k ? GK.redSoft : null,
              title: Text(
                k == 'Semua' ? 'Semua Kategori' : k,
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 13,
                  fontWeight: _kat == k ? FontWeight.w700 : FontWeight.w500,
                  color: _kat == k ? GK.red : GK.ink,
                ),
              ),
              trailing: _kat == k ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() => _kat = k);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  void _pilihStatus(List<ProductEntity> semua, _DataStok d, bool Function(ProductEntity) tipis) {
    final opsi = [
      (_Saring.semua, 'Semua (${semua.length})'),
      (_Saring.menipis, 'Menipis (${semua.where(tipis).length})'),
      (_Saring.habis, 'Habis (${semua.where((p) => p.stockQty <= 0).length})'),
      (_Saring.lambat, 'Lambat Laku (${d.lambat.length})'),
    ];
    showGkSheet<void>(
      context,
      title: 'Filter Status Stok',
      builder: (ctx) => Column(
        children: [
          for (final o in opsi)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _saring == o.$1 ? GK.redSoft : null,
              title: Text(
                o.$2,
                style: TextStyle(
                  fontFamily: GK.font,
                  fontSize: 13,
                  fontWeight: _saring == o.$1 ? FontWeight.w700 : FontWeight.w500,
                  color: _saring == o.$1 ? GK.red : GK.ink,
                ),
              ),
              trailing: _saring == o.$1 ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() => _saring = o.$1);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LiveFuture<_DataStok>(
        load: _DataStok.load,
        builder: (context, d) {
          final semua = gk.repo.getAllProducts();
          bool tipis(ProductEntity p) => p.stockQty > 0 && p.stockQty - (d.dipesan[p.kodeBarang] ?? 0) < p.reorderPoint;
          final list = semua.where((p) {
            if (_q.isNotEmpty && !'${p.namaBarang} ${p.kodeBarang}'.toLowerCase().contains(_q.toLowerCase())) return false;
            if (_kat != 'Semua' && _grup(p) != _kat) return false;
            return switch (_saring) {
              _Saring.semua => true,
              _Saring.menipis => tipis(p),
              _Saring.habis => p.stockQty <= 0,
              _Saring.lambat => d.lambat.containsKey(p.kodeBarang),
            };
          }).toList();
          final grup = <String, List<ProductEntity>>{};
          for (final p in list..sort((a, b) => _urutGrup(a).compareTo(_urutGrup(b)))) {
            grup.putIfAbsent(_grup(p), () => []).add(p);
          }
          final nilaiSaran = d.saran.fold(0.0, (a, s) => a + s.qtySaran * s.hargaBeli);
          final aset = gk.repo.ringkasanAsetStok();

          var pcsBody = 0;
          var kritisBody = 0;
          var pcsLid = 0;
          var amanLid = 0;
          final katVal = <String, double>{'Cup PET': 0, 'Cup PP': 0, 'Tutup': 0, 'Lainnya': 0};
          for (final p in semua) {
            final g = _grup(p);
            final metric = _donutByNilai ? (p.stockQty * p.hargaBeli) : p.stockQty.toDouble();
            if (g == 'Tutup') {
              pcsLid += p.stockQty;
              if (!tipis(p) && p.stockQty > 0) amanLid++;
              katVal['Tutup'] = katVal['Tutup']! + metric;
            } else if (g == 'Cup PET' || g == 'Cup PP' || g == 'Paper') {
              pcsBody += p.stockQty;
              if (tipis(p) || p.stockQty <= 0) kritisBody++;
              if (g == 'Cup PET') {
                katVal['Cup PET'] = katVal['Cup PET']! + metric;
              } else if (g == 'Cup PP') {
                katVal['Cup PP'] = katVal['Cup PP']! + metric;
              } else {
                katVal['Lainnya'] = katVal['Lainnya']! + metric;
              }
            } else {
              katVal['Lainnya'] = katVal['Lainnya']! + metric;
            }
          }
          final totalKat = katVal.values.fold(0.0, (a, b) => a + b);
          final setPaket = math.min(pcsBody, pcsLid);
          final selisihPaket = (pcsBody - pcsLid).abs();
          final katOpsi = ['Semua', 'Cup PP', 'Cup PET', 'Paper', 'Tutup', 'Bahan produksi'];
          final statusLabel = switch (_saring) {
            _Saring.semua => 'Status: Semua',
            _Saring.menipis => 'Status: Menipis',
            _Saring.habis => 'Status: Habis',
            _Saring.lambat => 'Status: Lambat',
          };

          return Scaffold(
            backgroundColor: GK.ground,
            body: SafeArea(
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    decoration: BoxDecoration(
                      color: GK.surface,
                      border: Border(bottom: BorderSide(color: GK.line)),
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () => Navigator.maybePop(context),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: GK.segBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: GK.line),
                            ),
                            child: Icon(Icons.arrow_back_rounded, size: 20, color: GK.ink),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Gudang & Stok FIFO',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w700, color: GK.ink),
                              ),
                              Text(
                                '${semua.length} SKU · Valuasi Layer Batch',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11, color: GK.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () => _menuGudang(context),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: GK.segBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: GK.line),
                            ),
                            child: Icon(Icons.swap_horiz_rounded, size: 19, color: GK.ink),
                          ),
                        ),
                        if (!gk.isOperator) ...[
                          const SizedBox(width: 6),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: GK.red,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              shape: const StadiumBorder(),
                              textStyle: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                            onPressed: () => go(context, const ProdukFormScreen()),
                            child: const Text('+ Tambah SKU'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                      children: [
                        if (!gk.isOperator) ...[
                          InkWell(
                            onTap: () => bukaRute(context, 'nilai_stok'),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [GK.red, GK.redDeep],
                                ),
                                boxShadow: const [BoxShadow(color: Color(0x389B0B24), blurRadius: 18, offset: Offset(0, 8))],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text('Total Nilai Stok FIFO', style: TextStyle(fontSize: 11.5, color: Color(0xD9FFFFFF), fontWeight: FontWeight.w600)),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(99)),
                                        child: Text('${semua.length} SKU Aktif', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(rp(aset.modal), style: TextStyle(fontFamily: GK.font, fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white)),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${angka(aset.pcs)} pcs · ±${angka(aset.dus.round())} dus · Potensi Jual ${rpRingkas(aset.jual)}',
                                    style: const TextStyle(fontSize: 11, color: Color(0xD9FFFFFF)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: GK.amberSoft,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: const Color(0x40D97706)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Stok Body Cup', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.amber)),
                                      const SizedBox(height: 3),
                                      Text('${angka(pcsBody)} pcs', style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w800, color: GK.ink)),
                                      const SizedBox(height: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(99)),
                                        child: Text('$kritisBody SKU Kritis', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: GK.amber)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: GK.okSoft,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: const Color(0x400D8A4E)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Stok Tutup / Lid', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.okDeep)),
                                      const SizedBox(height: 3),
                                      Text('${angka(pcsLid)} pcs', style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w800, color: GK.ink)),
                                      const SizedBox(height: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(99)),
                                        child: Text('$amanLid SKU Aman', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: GK.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: GK.line),
                              boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Komposisi Stok Kategori',
                                        style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: GK.segBg,
                                        borderRadius: BorderRadius.circular(99),
                                        border: Border.all(color: GK.line),
                                      ),
                                      child: Row(
                                        children: [
                                          GestureDetector(
                                            onTap: () => setState(() => _donutByNilai = true),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: _donutByNilai ? GK.red : Colors.transparent,
                                                borderRadius: BorderRadius.circular(99),
                                              ),
                                              child: Text('Nilai Rp', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: _donutByNilai ? Colors.white : GK.muted)),
                                            ),
                                          ),
                                          GestureDetector(
                                            onTap: () => setState(() => _donutByNilai = false),
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: !_donutByNilai ? GK.red : Colors.transparent,
                                                borderRadius: BorderRadius.circular(99),
                                              ),
                                              child: Text('Qty pcs', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: !_donutByNilai ? Colors.white : GK.muted)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 104,
                                      height: 104,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          CustomPaint(
                                            size: const Size(104, 104),
                                            painter: _StokDonutPainter([
                                              (katVal['Cup PET']!, GK.red),
                                              (katVal['Cup PP']!, GK.blue),
                                              (katVal['Tutup']!, GK.ok),
                                              (katVal['Lainnya']!, GK.amberMid),
                                            ]),
                                          ),
                                          Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text('Total', style: TextStyle(fontSize: 9.5, color: GK.muted)),
                                              Text(
                                                _donutByNilai ? rpRingkas(aset.modal) : angka(aset.pcs),
                                                style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w800, color: GK.ink),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        children: [
                                          for (final row in [
                                            ('Cup PET', GK.red, katVal['Cup PET']!),
                                            ('Cup PP', GK.blue, katVal['Cup PP']!),
                                            ('Tutup / Lid', GK.ok, katVal['Tutup']!),
                                            ('Bahan & Lain', GK.amberMid, katVal['Lainnya']!),
                                          ])
                                            Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 3),
                                              child: Row(
                                                children: [
                                                  Container(width: 9, height: 9, decoration: BoxDecoration(color: row.$2, shape: BoxShape.circle)),
                                                  const SizedBox(width: 7),
                                                  Expanded(child: Text(row.$1, style: TextStyle(fontSize: 11.5, color: GK.ink))),
                                                  Text(
                                                    totalKat <= 0 ? '0%' : '${(row.$3 / totalKat * 100).round()}%',
                                                    style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: GK.segBg,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: GK.line),
                                  ),
                                  child: Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text('Siap Jual Paket: ${angka(setPaket)} Set', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                          Text('Selisih: ${angka(selisihPaket)}', style: TextStyle(fontSize: 10.5, color: GK.amber)),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ProgressBar(
                                        (pcsBody + pcsLid) <= 0 ? 0 : (setPaket * 2) / (pcsBody + pcsLid),
                                        color: GK.ok,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        GkSearch(hint: 'Cari nama SKU atau kode barang...', onChanged: (v) => setState(() => _q = v)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => _pilihKategori(katOpsi),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: GK.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: GK.line),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Kategori: $_kat',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w600, color: GK.ink),
                                        ),
                                      ),
                                      Icon(Icons.expand_more_rounded, size: 18, color: GK.muted),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: InkWell(
                                onTap: () => _pilihStatus(semua, d, tipis),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: GK.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: GK.line),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          statusLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w600, color: GK.ink),
                                        ),
                                      ),
                                      Icon(Icons.expand_more_rounded, size: 18, color: GK.muted),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (d.saran.isNotEmpty && !gk.isOperator) ...[
                          gap14,
                          GkCard(
                            leaf: true,
                            tone: Tone.ok,
                            onTap: () => bukaRute(context, 'po_baru'),
                            child: Row(children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
                                child: const Icon(Icons.auto_awesome_rounded),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('Saran restock: ${d.saran.length} barang', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  Text('Dari stok min/maks + PO berjalan · ±${rpRingkas(nilaiSaran)}', style: TextStyle(fontSize: 12, color: GK.okSoft)),
                                ]),
                              ),
                              const Icon(Icons.chevron_right_rounded),
                            ]),
                          ),
                        ],
                        if (list.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 14),
                            child: EmptyState(icon: Icons.inventory_2_outlined, title: 'Tidak ada barang', message: 'Coba ganti filter atau kata kunci.'),
                          ),
                        for (final e in grup.entries) ...[
                          SectionHeader(e.key, trailing: Text('${e.value.length} SKU', style: tSmall)),
                          for (final p in e.value) ...[_KartuStok(p, d), const SizedBox(height: 12)],
                        ],
                      ],
                    ),
                  ),
                  if (context.findAncestorWidgetOfExactType<Scaffold>() == null)
                    StitchBottomSummaryDock(
                      overline: gk.isOperator ? 'STOK GUDANG AKTIF · ${semua.length} SKU' : 'TOTAL VALUASI FIFO · ${semua.length} SKU',
                      value: gk.isOperator ? '${angka(aset.pcs)} pcs' : rp(aset.modal),
                      action: StitchHeaderCtaPill(
                        label: 'Stok Opname',
                        icon: Icons.arrow_forward_rounded,
                        onTap: () => bukaRute(context, 'opname'),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );

  static int _urutGrup(ProductEntity p) => const ['Cup PP', 'Cup PET', 'Paper', 'Tutup', 'Bahan produksi'].indexOf(_grup(p)) & 0xff;

  static String _grup(ProductEntity p) {
    if (p.kategori.toUpperCase() == 'TUTUP') return 'Tutup';
    if (p.kategori == KATEGORI_BAHAN) return 'Bahan produksi';
    final m = p.material.toUpperCase();
    if (m.contains('PET')) return 'Cup PET';
    if (m.contains('PAPER')) return 'Paper';
    if (m.contains('PP')) return 'Cup PP';
    return p.material;
  }

  void _menuExcel(BuildContext context) {
    showGkSheet<void>(
      context,
      title: 'Kelola Excel Master & Stok',
      builder: (ctx) => GkList(children: [
        GkTile(
          leading: const IconBox(Icons.download_rounded, soft: Soft.sky),
          title: 'Unduh Template Excel',
          sub: 'Format resmi untuk input SKU dan stok awal massal',
          onTap: () async {
            Navigator.pop(ctx);
            try {
              final bytes = await ExcelService.generateTemplateMasterBarang();
              final filename = 'Template_Master_Barang_Indopack.xlsx';
              await SharePlus.instance.share(ShareParams(
                files: [
                  XFile.fromData(
                    bytes,
                    name: filename,
                    mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                  ),
                ],
                fileNameOverrides: [filename],
              ));
              if (context.mounted) toast(context, 'Template Excel siap diunduh/dibagikan.');
            } catch (e) {
              if (context.mounted) toast(context, 'Gagal membuat template: $e');
            }
          },
        ),
        GkTile(
          leading: const IconBox(Icons.price_change_outlined, soft: Soft.amber),
          title: 'Update harga dari Excel',
          sub: 'Kolom Kode + Harga Beli / Harga Jual. Dicek dulu sebelum diterapkan',
          onTap: () async {
            Navigator.pop(ctx);
            try {
              final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
              if (f.isEmpty || !context.mounted) return;
              final hasil = parseUpdateHargaExcel(await f.first.xFile.readAsBytes(), gk.repo.getAllProducts());
              if (context.mounted) _pratinjauHarga(context, hasil);
            } catch (e) {
              if (context.mounted) toast(context, 'Gagal membaca Excel: $e');
            }
          },
        ),
        GkTile(
          leading: const IconBox(Icons.upload_file_rounded, soft: Soft.ok),
          title: 'Impor Master & Stok (.xlsx)',
          sub: 'Tambah produk baru atau perbarui stok dari file Excel',
          onTap: () async {
            Navigator.pop(ctx);
            try {
              final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
              if (f.isEmpty || !context.mounted) return;
              final bytes = await f.first.xFile.readAsBytes();
              final hasil = ExcelService.parseImportMasterBarangExcel(bytes, gk.repo.getAllProducts(), kataTutup: gk.setelan.kataTutup);
              if (hasil.errors.isNotEmpty && hasil.totalProcessed == 0) {
                if (context.mounted) {
                  showDialog<void>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('Gagal Membaca Excel'),
                      content: Text(hasil.errors.join('\n')),
                      actions: [TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Tutup'))],
                    ),
                  );
                }
                return;
              }
              if (hasil.totalProcessed == 0) {
                if (context.mounted) toast(context, 'Tidak ada baris data barang yang valid ditemukan.');
                return;
              }
              if (context.mounted) {
                _konfirmasiImporSheet(context, hasil);
              }
            } catch (e) {
              if (context.mounted) toast(context, 'Gagal membaca berkas Excel: $e');
            }
          },
        ),
        GkTile(
          leading: const IconBox(Icons.sync_alt_rounded, soft: Soft.sky),
          title: 'Impor Keluar/Masuk Harian (.xlsx)',
          sub: 'Impor log mutasi stok masuk/keluar harian dari Excel',
          onTap: () async {
            Navigator.pop(ctx);
            try {
              final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
              if (f.isEmpty || !context.mounted) return;
              final hasil = parseImportStokHarianExcel(await f.first.xFile.readAsBytes(), gk.repo.getAllProducts());
              if (hasil.baris.isEmpty) {
                if (context.mounted) toast(context, hasil.galat.isNotEmpty ? hasil.galat.first : 'Tidak ada baris mutasi valid.');
                return;
              }
              if (context.mounted) _konfirmasiImporHarianSheet(context, hasil);
            } catch (e) {
              if (context.mounted) toast(context, 'Gagal membaca Excel harian: $e');
            }
          },
        ),
        GkTile(
          leading: const IconBox(Icons.ios_share_rounded, soft: Soft.amber),
          title: 'Ekspor Katalog Barang (.xlsx)',
          sub: 'Unduh seluruh master data barang dan posisi stok saat ini',
          onTap: () async {
            Navigator.pop(ctx);
            try {
              // Template Kotlin exportMasterDataBarang (18 kolom + TOTAL)
              final bytes = await LaporanExcel.buat(gk.repo, ModulLaporan.masterKatalog, '2020-01-01', '2030-12-31');
              await bagikanXlsx(bytes, 'CODE_IPL_BARANG_${DateTime.now().millisecondsSinceEpoch}.xlsx');
              if (context.mounted) toast(context, 'Katalog barang berhasil diekspor.');
            } catch (e) {
              if (context.mounted) toast(context, 'Gagal ekspor katalog: $e');
            }
          },
        ),
        GkTile(
          leading: const IconBox(Icons.outbox_rounded, soft: Soft.amber),
          title: 'Ekspor Barang Keluar (.xlsx)',
          sub: 'Log barang keluar per periode, harga beli atau jual',
          onTap: () async {
            Navigator.pop(ctx);
            final p = await pilihPeriodeEkspor(context, basis: true);
            if (p == null) return;
            try {
              final keluar = gk.repo
                  .getAllStockMovements()
                  .where((m) => m.tipe.toUpperCase() == 'KELUAR')
                  .where((m) => normalTanggal(m.tanggal).compareTo(p.dari) >= 0 && normalTanggal(m.tanggal).compareTo(p.sampai) <= 0)
                  .toList();
              final bytes = LaporanExcel.logTransaksi(keluar, {for (final x in gk.repo.getAllProducts()) x.kodeBarang: x}, basisHarga: p.basis);
              await bagikanXlsx(bytes, 'Log_Transaksi_${p.basis}_Keluar_${p.label.replaceAll(' ', '_')}.xlsx');
            } catch (e) {
              if (context.mounted) toast(context, 'Gagal export: $e');
            }
          },
        ),
      ]),
    );
  }

  /// Pratinjau update harga (PriceUpdateDialogs Kotlin): yang mencurigakan tidak dicentang otomatis.
  void _pratinjauHarga(BuildContext context, HasilUpdateHarga h) {
    showGkSheet<void>(
      context,
      title: 'Update harga dari Excel',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final pilih = h.berubah.where((x) => x.dipilih).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${h.berubah.length} berubah · ${h.tidakBerubah} sama${h.tidakDikenal.isEmpty ? '' : ' · ${h.tidakDikenal.length} kode tidak dikenal'}', style: tSmall),
          if (h.tidakDikenal.isNotEmpty) Note('Kode tidak ada di master: ${h.tidakDikenal.take(8).join(', ')}${h.tidakDikenal.length > 8 ? ', …' : ''}'),
          gap10,
          if (h.berubah.isEmpty) GkCard(child: Text('Tidak ada harga yang berubah.', style: tMuted)),
          for (final x in h.berubah)
            CheckRow(
              title: x.namaBarang,
              sub: [
                if (x.ubahBeli) 'Beli ${rp(x.beliLama)} → ${rp(x.beliBaru)}',
                if (x.ubahJual) 'Jual ${rp(x.jualLama)} → ${rp(x.jualBaru)}',
                if (x.alasanMencurigakan.isNotEmpty) '⚠ ${x.alasanMencurigakan}',
              ].join(' · '),
              value: x.dipilih,
              onChanged: (v) => set(() => x.dipilih = v),
            ),
          const SizedBox(height: 16),
          GkButton('Terapkan $pilih harga', wide: true, onTap: pilih == 0
              ? null
              : () async {
                  final ok = await gk.act(ctx, (r) async {
                    await r.terapkanUpdateHarga(h.berubah);
                    return true;
                  }, done: '$pilih harga diperbarui');
                  if (ok == true && ctx.mounted) Navigator.pop(ctx);
                }),
        ]);
      }),
    );
  }

  void _konfirmasiImporSheet(BuildContext context, ParsedImportMasterBarang hasil) {
    showGkSheet<void>(
      context,
      title: 'Konfirmasi Impor Barang',
      trailing: Text('${hasil.totalProcessed} barang', style: tSmall),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GkCard(
            child: Row(
              children: [
                const IconBox(Icons.inventory_2_rounded, soft: Soft.ok, size: 36, tint: true),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${hasil.newProducts.length} SKU Baru · ${hasil.updatedProducts.length} SKU Diperbarui',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Stok awal dan HPP otomatis dicatat ke batch FIFO & mutasi stok.',
                        style: TextStyle(fontSize: 12, color: GK.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (hasil.errors.isNotEmpty) ...[
            const SizedBox(height: 10),
            Note('Catatan: ${hasil.errors.join("; ")}'),
          ],
          const SizedBox(height: 12),
          const SectionHeader('Contoh Data yang Diimpor'),
          GkList(
            children: [
              for (final p in [...hasil.newProducts, ...hasil.updatedProducts].take(5))
                GkTile(
                  title: p.namaBarang,
                  sub: '${p.kodeBarang} · ${p.kategori} · Stok: ${angka(p.stockQty)} pcs',
                  trailing: Text(rp(p.hargaJual), style: tB),
                ),
              if (hasil.totalProcessed > 5)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                    child: Text(
                      '+ ${hasil.totalProcessed - 5} barang lainnya',
                      style: TextStyle(fontSize: 12, color: GK.muted),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          GkButton(
            'Impor ${hasil.totalProcessed} Barang Sekarang',
            wide: true,
            onTap: () async {
              Navigator.pop(ctx);
              final ok = await gk.act(context, (r) async {
                await r.importMasterBarang([...hasil.newProducts, ...hasil.updatedProducts]);
                return true;
              }, done: 'Berhasil mengimpor ${hasil.totalProcessed} barang!');
              if (ok == true && context.mounted) {
                toast(context, 'Data master barang dan stok berhasil diperbarui.');
                setState(() {});
              }
            },
          ),
        ],
      ),
    );
  }

  void _konfirmasiImporHarianSheet(BuildContext context, HasilImporStokHarian hasil) {
    final masuk = hasil.baris.where((b) => b.tipe == 'MASUK').length;
    final keluar = hasil.baris.where((b) => b.tipe == 'KELUAR' || b.tipe == 'RETUR').length;
    showGkSheet<void>(
      context,
      title: 'Konfirmasi Impor Keluar/Masuk',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GkCard(
            child: Column(children: [
              KV('Total mutasi valid', '${hasil.baris.length} baris', strong: true),
              KV('Barang masuk', '$masuk baris'),
              KV('Barang keluar / retur', '$keluar baris'),
              if (hasil.galat.isNotEmpty) KV('Baris dilewati', '${hasil.galat.length}'),
            ]),
          ),
          gap10,
          GkList(
            children: [
              for (final b in hasil.baris.take(5))
                GkTile(
                  title: '${b.tipe} · ${b.namaBarang}',
                  sub: '${b.kodeBarang} · ${b.tanggal} · ${b.referensi}',
                  trailing: Text('${b.tipe == 'MASUK' ? '+' : '-'}${angka(b.qty)} pcs', style: tB),
                ),
            ],
          ),
          const SizedBox(height: 16),
          GkButton(
            'Terapkan ${hasil.baris.length} Mutasi',
            wide: true,
            onTap: () async {
              Navigator.pop(ctx);
              final ok = await gk.act(context, (r) async {
                for (final b in hasil.baris) {
                  await r.recordManualStockMovement(
                    kodeBarang: b.kodeBarang,
                    qty: b.qty,
                    tipe: b.tipe,
                    referensi: b.referensi,
                    hargaSatuan: b.hargaSatuan,
                    tanggal: b.tanggal,
                    catatan: 'Impor mutasi harian Excel',
                  );
                }
                return true;
              }, done: 'Berhasil mengimpor ${hasil.baris.length} mutasi stok harian');
              if (ok == true && mounted) setState(() {});
            },
          ),
        ],
      ),
    );
  }
}

class _KartuStok extends StatelessWidget {
  const _KartuStok(this.p, this.d);
  final ProductEntity p;
  final _DataStok d;

  @override
  Widget build(BuildContext context) {
    final pesan = d.dipesan[p.kodeBarang] ?? 0;
    final tersedia = p.stockQty - pesan;
    final habis = p.stockQty <= 0;
    final tipis = !habis && tersedia < p.reorderPoint;
    final lambat = d.lambat[p.kodeBarang];
    final statusLabel = habis ? 'Stok Habis' : (tipis ? 'Stok Menipis' : (lambat != null ? 'Lambat Laku' : 'Stok Aman'));
    final statusBg = habis ? GK.redSoft : (tipis ? GK.amberSoft : (lambat != null ? GK.segBg : GK.okSoft));
    final statusFg = habis ? GK.red : (tipis ? GK.amber : (lambat != null ? GK.muted : GK.okDeep));

    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Column(
          children: [
            InkWell(
              onTap: () => bukaRute(context, 'produk:${p.kodeBarang}'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: GK.segBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: GK.line),
                      ),
                      child: Icon(
                        p.kategori.toUpperCase() == 'TUTUP' ? Icons.album_outlined : Icons.local_drink_outlined,
                        size: 22,
                        color: GK.muted,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.namaBarang,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink, height: 1.25),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${p.kodeBarang} · ${p.material}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontFeatures: const [FontFeature.tabularFigures()], color: GK.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(99)),
                      child: Text(statusLabel, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700, color: statusFg)),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 12,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Column(children: [
                    Expanded(child: Container(color: GK.surface)),
                    Expanded(child: Container(color: GK.segBg)),
                  ]),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: CustomPaint(painter: _StokDashedPainter(GK.line)),
                    ),
                  ),
                  Positioned(
                    left: -6,
                    child: Container(width: 12, height: 12, decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle, border: Border.all(color: GK.line))),
                  ),
                  Positioned(
                    right: -6,
                    child: Container(width: 12, height: 12, decoration: BoxDecoration(color: GK.ground, shape: BoxShape.circle, border: Border.all(color: GK.line))),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              color: GK.segBg,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(child: _Angka('Fisik', angka(p.stockQty))),
                  Expanded(child: _Angka('Reservasi', angka(pesan), warna: pesan > 0 ? GK.amber : null)),
                  Expanded(child: _Angka('Bebas Jual', angka(tersedia), warna: habis ? GK.red : (tipis ? GK.amber : GK.okDeep))),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Modal FIFO', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                        Text(gk.isOperator ? '—' : rp(p.hargaBeli), style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w800, color: GK.ink)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StokDonutPainter extends CustomPainter {
  _StokDonutPainter(this.slices);
  final List<(double, Color)> slices;

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold(0.0, (a, s) => a + math.max(0, s.$1));
    final rect = Offset.zero & size;
    final stroke = 13.0;
    final drawRect = rect.deflate(stroke / 2);
    final bg = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(drawRect, 0, math.pi * 2, false, bg);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final s in slices) {
      if (s.$1 <= 0) continue;
      final sweep = (s.$1 / total) * math.pi * 2;
      final p = Paint()
        ..color = s.$2
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke;
      canvas.drawArc(drawRect, start, sweep, false, p);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _StokDonutPainter oldDelegate) => true;
}

class _StokDashedPainter extends CustomPainter {
  _StokDashedPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..strokeWidth = 1;
    final y = size.height / 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset((x + 4).clamp(0, size.width), y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _StokDashedPainter oldDelegate) => oldDelegate.color != color;
}

class _Angka extends StatelessWidget {
  const _Angka(this.l, this.v, {this.warna});
  final String l, v;
  final Color? warna;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l, style: TextStyle(fontSize: 11, color: GK.muted)),
        Text(v, style: TextStyle(fontWeight: FontWeight.w800, color: warna)),
      ]);
}

// ───────────────────────── Detail produk ─────────────────────────

enum _Tab { info, batch, riwayat, harga }

class ProdukDetailScreen extends StatefulWidget {
  const ProdukDetailScreen(this.kode, {super.key});
  final String kode;

  @override
  State<ProdukDetailScreen> createState() => _ProdukDetailScreenState();
}

class _ProdukDetailScreenState extends State<ProdukDetailScreen> {
  bool _semuaMutasi = false;
  var _tab = _Tab.info;

  @override
  Widget build(BuildContext context) => LiveFuture<(Map<String, int>, RincianHpp)>(
        load: () async => (await gk.repo.stokDipesan(), await gk.repo.rincianHpp(null, widget.kode)),
        builder: (context, x) {
          final p = gk.db.store.products[widget.kode];
          if (p == null) {
            return const GkPage(title: 'Barang', back: true, children: [EmptyState(icon: Icons.search_off_rounded, title: 'Barang tidak ditemukan', message: 'Mungkin sudah dihapus.')]);
          }
          final pesan = x.$1[p.kodeBarang] ?? 0;
          final tersedia = p.stockQty - pesan;
          final keluar30 = gk.repo
              .getStockMovementsByProduct(p.kodeBarang)
              .where((m) => m.tipe == 'KELUAR' && DateTime.now().difference(parseTgl(normalTanggal(m.tanggal)) ?? DateTime(2000)).inDays <= 30)
              .fold(0, (a, m) => a + m.qty);
          final habisDalam = keluar30 <= 0 ? null : (tersedia / (keluar30 / 30)).floor();
          final owner = gk.lihatSemua;
          return GkPage(
            title: p.namaBarang,
            under: CodeTag(p.kodeBarang),
            back: true,
            actions: [
              if (!gk.isOperator) GkIconButton(icon: Icons.edit_outlined, label: 'Ubah barang', onTap: () => go(context, ProdukFormScreen(produk: p))),
            ],
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: GK.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: GK.line),
                  boxShadow: const [BoxShadow(color: Color(0x0A18181B), blurRadius: 12, offset: Offset(0, 4))],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: StitchTokens.surfaceSubtle,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: GK.line),
                          ),
                          child: Icon(
                            p.kategori.toUpperCase() == 'TUTUP' ? Icons.radio_button_unchecked_rounded : Icons.local_cafe_outlined,
                            size: 22,
                            color: GK.red,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.namaBarang,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: GK.font, fontSize: 15, fontWeight: FontWeight.w800, color: GK.ink),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  Pill(
                                    tersedia <= 0 ? 'Stok Habis' : (tersedia < p.reorderPoint ? 'Stok Menipis' : 'Stok Aman'),
                                    soft: tersedia <= 0 ? Soft.red : (tersedia < p.reorderPoint ? Soft.amber : Soft.ok),
                                  ),
                                  if (habisDalam != null) Pill('Habis ±$habisDalam hr', soft: Soft.sky),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _BentoStatCell(
                            label: 'Fisik',
                            value: angka(p.stockQty),
                            unit: 'pcs total',
                            bg: StitchTokens.infoContainer,
                            border: const Color(0xFFBFDBFE),
                            fg: StitchTokens.info,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _BentoStatCell(
                            label: 'Reservasi',
                            value: angka(pesan),
                            unit: 'pcs WO',
                            bg: StitchTokens.warningContainer,
                            border: const Color(0xFFFDE68A),
                            fg: StitchTokens.warningInk,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _BentoStatCell(
                            label: 'Bebas Jual',
                            value: angka(tersedia),
                            unit: 'pcs siap',
                            bg: StitchTokens.successContainer,
                            border: const Color(0xFFBBF7D0),
                            fg: StitchTokens.successDeep,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: [
                    for (final (i, (tabVal, tabLbl)) in [
                      (_Tab.info, 'Info'),
                      if (owner) (_Tab.batch, 'Batch FIFO'),
                      (_Tab.riwayat, 'Kartu stok'),
                      if (owner) (_Tab.harga, 'Harga & HPP'),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      StitchPillChoice(
                        label: tabLbl,
                        selected: _tab == tabVal,
                        compact: true,
                        onTap: () => setState(() => _tab = tabVal),
                      ),
                    ],
                  ],
                ),
              ),
              ...switch (_tab) {
                _Tab.info => _info(context, p),
                _Tab.batch => _batch(p),
                _Tab.riwayat => _riwayat(p),
                _Tab.harga => _harga(p, x.$2),
              },
            ],
          );
        },
      );

  List<Widget> _info(BuildContext context, ProductEntity p) {
    final tutup = gk.db.store.products.values.where((t) => t.kategori.toUpperCase() == 'TUTUP' && !t.isArchived).toList();
    return [
      const SectionHeader('Ukuran & cetak'),
      GkCard(
        child: Column(children: [
          KV('Material', p.material),
          KV('Ukuran', p.ukuran),
          KV('Bentuk', p.bottomType),
          KV('Warna', p.warna),
          if ((p.gramasi ?? '').isNotEmpty) KV('Gramasi', p.gramasi!),
          if (p.diameterAtas > 0 || p.diameterBawah > 0 || p.tinggiCup > 0 || p.beratPerPcs > 0)
            KV('Spesifikasi', [
              if (p.diameterAtas > 0) 'Ø atas ${desimal(p.diameterAtas)} mm',
              if (p.diameterBawah > 0) 'Ø bawah ${desimal(p.diameterBawah)} mm',
              if (p.tinggiCup > 0) 'tinggi ${desimal(p.tinggiCup)} mm',
              if (p.beratPerPcs > 0) '${desimal(p.beratPerPcs)} gr',
            ].join(' · ')),
          KV('Area cetak', (p.areaCetak ?? '').isEmpty ? 'belum diisi' : '${p.areaCetak} cm', color: (p.areaCetak ?? '').isEmpty ? GK.muted : GK.ok),
          KV('Isi per dus', '${angka(p.uomDusToPcs)} pcs'),
          ...() {
            final e = gk.repo.produkKirim(p);
            return [
              if (namaKemasan(p) case final n?) KV('Kemasan', n),
              if (p.beratPerPcs > 0) KV('Berat per pcs', '${desimal(p.beratPerPcs)} gr'),
              KV('Kardus', e.dusLengkap
                  ? '${desimal(e.dusPanjang)}×${desimal(e.dusLebar)}×${desimal(e.dusTinggi)} cm · ${desimal(double.parse(e.dusBerat.toStringAsFixed(2)))} kg'
                  : 'belum diisi', color: e.dusLengkap ? GK.ok : GK.muted),
              if (e.packLengkap)
                KV('Pack', '${angka(e.packIsi)} pcs · ${desimal(e.packPanjang)}×${desimal(e.packLebar)}×${desimal(e.packTinggi)} cm · ${angka((e.packBerat * 1000).round())} gr'),
            ];
          }(),
        ]),
      ),
      const StitchSectionHeader('Aturan jual'),
      StitchCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(children: [
          if (!gk.isOperator) ...[
            GkTile(leading: const IconBox(Icons.sell_outlined, soft: Soft.gray), title: 'Harga jual standar', trailing: Text(rp(p.hargaJual > 0 ? p.hargaJual : p.harga), style: tB)),
            Divider(height: 1, color: GK.line),
          ],
          GkTile(
            leading: const IconBox(Icons.production_quantity_limits_rounded, soft: Soft.amber),
            title: 'MOQ',
            sub: 'Di bawah ini perlu persetujuan Owner',
            trailing: Text(angka(p.moq), style: tB),
          ),
          Divider(height: 1, color: GK.line),
          GkTile(
            leading: const IconBox(Icons.tune_rounded, soft: Soft.sky),
            title: 'Min / maks stok',
            trailing: Text('${angka(p.reorderPoint)} / ${p.stokMaks > 0 ? angka(p.stokMaks) : '—'}', style: tB),
          ),
        ]),
      ),
      if (p.kategori.toUpperCase() != 'TUTUP' && tutup.isNotEmpty) ...[
        const StitchSectionHeader('Tutup yang tersedia'),
        StitchCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            for (final (i, t) in tutup.take(5).indexed) ...[
              if (i > 0) Divider(height: 1, color: GK.line),
              GkTile(
                leading: const IconBox(Icons.local_cafe_outlined, soft: Soft.sky),
                title: t.namaBarang,
                sub: 'Stok ${angka(t.stockQty)}${gk.isOperator ? '' : ' · ${rp(t.hargaJual > 0 ? t.hargaJual : t.harga)}'}',
                trailing: Icon(Icons.chevron_right_rounded, size: 18, color: GK.muted),
                onTap: () => bukaRute(context, 'produk:${t.kodeBarang}'),
              ),
            ],
          ]),
        ),
      ],
      if (!gk.isOperator) ...[
        const StitchSectionHeader('Aksi stok & arsip'),
        StitchCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: GkButton('Barang masuk', kind: BtnKind.tonal, small: true, icon: Icons.move_to_inbox_outlined, onTap: () => go(context, BarangMasukScreen(kode: p.kodeBarang)))),
                const SizedBox(width: 8),
                Expanded(child: GkButton('Barang keluar', kind: BtnKind.tonal, small: true, icon: Icons.outbox_outlined, onTap: () => _barangKeluarManualSheet(context, p))),
              ]),
              const SizedBox(height: 8),
              GkButton('Koreksi salah input', kind: BtnKind.outline, small: true, wide: true, icon: Icons.tune_rounded, onTap: () => _koreksiSalahInputSheet(context, p)),
              const SizedBox(height: 8),
              GkButton('Retur ke supplier', kind: BtnKind.outline, small: true, wide: true, icon: Icons.assignment_return_outlined, onTap: () => _returSupplier(context, p)),
              const SizedBox(height: 8),
              GkButton(
                p.isArchived ? 'Pulihkan dari arsip' : 'Arsipkan barang',
                kind: BtnKind.outline,
                small: true,
                icon: Icons.archive_outlined,
                wide: true,
                onTap: () async {
                  if (p.isArchived) {
                    await gk.act(context, (r) => r.restoreProduct(p.kodeBarang), done: 'Barang dipulihkan');
                    return;
                  }
                  final ok = await confirmDialog(context, title: 'Arsipkan barang?', message: 'Barang arsip tidak muncul di pilihan invoice. Riwayat tetap ada.', yes: 'Arsipkan');
                  if (ok && context.mounted) await gk.act(context, (r) => r.deleteProduct(p), done: 'Barang diarsipkan');
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        const StitchInfoBanner(text: 'Barang yang belum pernah dipakai dihapus, yang sudah dipakai diarsip.'),
      ],
    ];
  }

  /// Barang keluar manual (pakai internal / sampel / rusak / lainnya).
  Future<void> _barangKeluarManualSheet(BuildContext context, ProductEntity p) async {
    final qty = TextEditingController(), tujuan = TextEditingController(), catatan = TextEditingController();
    var kategori = 'Pemakaian internal';
    await showGkSheet<void>(
      context,
      title: 'Barang keluar manual',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p.namaBarang} · stok ${angka(p.stockQty)}', style: tSmall),
          gap10,
          FilterChips<String>(
            items: const [
              ('Pemakaian internal', 'Pakai internal', null),
              ('Sampel', 'Sampel', null),
              ('Rusak / afkir', 'Rusak', null),
              ('Lainnya', 'Lainnya', null),
            ],
            value: kategori,
            onChanged: (v) => set(() => kategori = v),
          ),
          gap10,
          GkField(label: 'Jumlah keluar (pcs)', controller: qty, keyboard: TextInputType.number, white: true, autofocus: true),
          gap10,
          GkField(label: 'Tujuan / PIC (opsional)', controller: tujuan, hint: 'mis. Divisi sablon / Customer A', white: true),
          gap10,
          GkField(label: 'Keterangan', controller: catatan, hint: 'mis. Sampel cetak 100 pcs', white: true),
          const SizedBox(height: 16),
          GkButton('Catat barang keluar', wide: true, onTap: () async {
            final n = parseAngka(qty.text).toInt();
            if (n <= 0) return toast(ctx, 'Jumlah keluar harus > 0.');
            if (n > p.stockQty) return toast(ctx, 'Stok hanya ${angka(p.stockQty)} pcs.');
            final ok = await gk.act(ctx, (r) async {
              await r.recordManualStockMovement(
                kodeBarang: p.kodeBarang,
                qty: n,
                tipe: 'KELUAR',
                referensi: 'Keluar manual ($kategori)',
                kategoriKeluarManual: kategori,
                tujuanManual: tujuan.text.trim().isEmpty ? null : tujuan.text.trim(),
                catatan: catatan.text.trim().isEmpty ? null : catatan.text.trim(),
              );
              return true;
            }, done: 'Barang keluar dicatat');
            if (ok == true && ctx.mounted) Navigator.pop(ctx);
            if (ok == true && mounted) setState(() {});
          }),
        ]),
      ),
    );
  }

  /// Koreksi salah input barang (penyesuaian MASUK/KELUAR dengan jejak audit).
  Future<void> _koreksiSalahInputSheet(BuildContext context, ProductEntity p) async {
    final qty = TextEditingController(), alasan = TextEditingController();
    var arah = 'KELUAR';
    await showGkSheet<void>(
      context,
      title: 'Koreksi salah input barang',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p.namaBarang} · stok saat ini ${angka(p.stockQty)} pcs', style: tSmall),
          gap10,
          SegmentedTabs<String>(
            items: const [('KELUAR', 'Kurangi stok (−)'), ('MASUK', 'Tambah stok (+)')],
            value: arah,
            onChanged: (v) => set(() => arah = v),
          ),
          gap10,
          GkField(label: 'Jumlah koreksi (pcs)', controller: qty, keyboard: TextInputType.number, white: true, autofocus: true),
          gap10,
          GkField(label: 'Alasan koreksi (wajib)', controller: alasan, hint: 'mis. Salah input qty masuk sebelumnya', white: true),
          const SizedBox(height: 16),
          GkButton('Simpan koreksi', wide: true, onTap: () async {
            final n = parseAngka(qty.text).toInt();
            if (n <= 0 || alasan.text.trim().isEmpty) return toast(ctx, 'Isi jumlah koreksi dan alasan.');
            if (arah == 'KELUAR' && n > p.stockQty) return toast(ctx, 'Stok hanya ${angka(p.stockQty)} pcs.');
            final ok = await gk.act(ctx, (r) async {
              await r.recordManualStockMovement(
                kodeBarang: p.kodeBarang,
                qty: n,
                tipe: arah,
                referensi: 'Koreksi salah input',
                catatan: alasan.text.trim(),
              );
              return true;
            }, done: 'Koreksi stok dicatat');
            if (ok == true && ctx.mounted) Navigator.pop(ctx);
            if (ok == true && mounted) setState(() {});
          }),
        ]),
      ),
    );
  }

  /// Retur ke supplier (ReturBarangDialog Kotlin): stok keluar, dicatat sebagai RETUR.
  Future<void> _returSupplier(BuildContext context, ProductEntity p) async {
    final qty = TextEditingController(), alasan = TextEditingController(), ref = TextEditingController();
    final daftarSupplier = gk.db.store.suppliers.values.where((s) => !s.isMarketing && s.tarifSablonPerPcs <= 0).map((s) => s.nama).toList()..sort();
    // Bawaan: supplier batch tertua yang masih ada (batch itu yang keluar duluan saat retur, FIFO).
    final batchTertua = gk.repo.getBatchesForProduct(p.kodeBarang).where((b) => b.qtyTersisa > 0).firstOrNull;
    final supplier = TextEditingController(
        text: batchTertua?.supplierId == null ? '' : (gk.db.store.suppliers[batchTertua!.supplierId]?.nama ?? batchTertua.supplierId!));
    await showGkSheet<void>(
      context,
      title: 'Retur ke supplier',
      trailing: Pill('Potong AP', soft: Soft.ok),
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: StitchTokens.stubRose,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFECACA)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(child: Text(p.namaBarang, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.red))),
                Pill('Maks ${angka(p.stockQty)} pcs', soft: Soft.red),
              ],
            ),
            const SizedBox(height: 4),
            Text('${p.kodeBarang} · Modal ${rp(p.hargaBeli)} / pcs', style: tSmall),
            gap10,
            GkField(label: 'Jumlah (pcs)', controller: qty, keyboard: TextInputType.number, white: true, autofocus: true),
            gap10,
            GkField(label: 'Alasan', controller: alasan, hint: 'mis. cacat bibir, gramasi kurang', white: true),
          ]),
        ),
        gap10,
        GkPilihan(label: 'Supplier', controller: supplier, pilihan: daftarSupplier),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('Nilai retur memotong hutang ke supplier ini; kalau hutangnya sudah lunas, jadi piutang ke supplier.', style: tSmall)),
        gap10,
        GkField(label: 'No. dokumen retur (opsional)', controller: ref, white: true),
        const SizedBox(height: 16),
        GkButton('Catat retur', wide: true, onTap: () async {
          final n = parseAngka(qty.text).toInt();
          if (n <= 0 || alasan.text.trim().isEmpty || supplier.text.trim().isEmpty) return toast(ctx, 'Isi jumlah, alasan, dan supplier.');
          final ok = await gk.act(ctx, (r) async {
            await r.returKeSupplier(kodeBarang: p.kodeBarang, qty: n, supplier: supplier.text.trim(), alasan: alasan.text.trim(), referensiDoc: ref.text.trim());
            return true;
          }, done: '${angka(n)} pcs diretur ke supplier');
          if (ok == true && ctx.mounted) Navigator.pop(ctx);
        }),
      ]),
    );
  }

  List<Widget> _batch(ProductEntity p) {
    final semua = gk.repo.getBatchesForProduct(p.kodeBarang);
    final b = semua.where((x) => x.qtyTersisa > 0).toList();
    final habis = semua.where((x) => x.qtyTersisa <= 0).toList().reversed.take(5).toList();
    final sisa = semua.fold(0, (s, x) => s + x.qtyTersisa);
    final stok = p.stockQty < 0 ? 0 : p.stockQty;
    // Kartu batch + pesanan yang memakainya (lacak ke customer untuk klaim/recall).
    Widget kartu(StockBatchEntity x, String status, Soft soft) {
      final pakai = gk.repo.pemakaianBatch(x);
      return GkCard(
        leaf: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('Batch ${tgl(DateTime.fromMillisecondsSinceEpoch(x.tanggalMasuk))}', style: tB)),
            Pill(status, soft: soft),
          ]),
          if ((x.noPoPabrik ?? '').isNotEmpty) DocNumber(x.noPoPabrik!),
          if ((x.supplierId ?? '').isNotEmpty) Text('Supplier ${gk.db.store.suppliers[x.supplierId]?.nama ?? x.supplierId}', style: tSmall),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _Angka('Sisa', angka(x.qtyTersisa))),
            Expanded(child: _Angka('Masuk', angka(x.qtyMasuk))),
            Expanded(child: _Angka('Modal/pcs', rp(x.hargaBeliPabrik))),
          ]),
          if (pakai.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Dipakai di ${pakai.length} pesanan', style: tSmall),
            for (final (inv, q) in pakai.take(8))
              InkWell(
                onTap: () => bukaRute(context, 'order:${inv.id}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    DocNumber(inv.nomorInvoice),
                    const SizedBox(width: 8),
                    Expanded(child: Text(namaCustomer(inv.customerId), style: tSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Text('${angka(q)} pcs', style: tSmall),
                  ]),
                ),
              ),
          ],
        ]),
      );
    }

    return [
      const SectionHeader('Batch FIFO', trailing: OwnerTag()),
      if (sisa != stok) ...[
        GkBanner(
          icon: Icons.sync_problem_rounded,
          soft: Soft.amber,
          text: 'Sisa batch ${angka(sisa)} tidak sama dengan stok ${angka(stok)}. Biasanya batch lama dari HP lain atau stok sebelum FIFO. Selaraskan setelah semua HP memakai versi baru.',
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          GkButton('Selaraskan barang ini', kind: BtnKind.outline, small: true, icon: Icons.sync_rounded, onTap: () async {
            await gk.act(context, (r) async {
              await r.selaraskanBatch(p.kodeBarang);
              return true;
            }, done: 'Batch diselaraskan');
          }),
          GkButton('Selaraskan semua barang', kind: BtnKind.text, small: true, onTap: () async {
            await gk.act(context, (r) async {
              await r.selaraskanBatch();
              return true;
            }, done: 'Semua batch diselaraskan');
          }),
        ]),
        gap10,
      ],
      if (b.isEmpty) GkCard(child: Text('Belum ada batch. Batch dibuat saat barang masuk (terima PO / stok awal).', style: tMuted)),
      for (var i = 0; i < b.length; i++) ...[
        kartu(b[i], i == 0 ? 'Dipakai dulu' : 'Antre', i == 0 ? Soft.ok : Soft.gray),
        const SizedBox(height: 10),
      ],
      if (habis.isNotEmpty) ...[
        SectionHeader('Batch habis', trailing: Text('5 terakhir', style: tSmall)),
        for (final x in habis) ...[kartu(x, 'Habis', Soft.gray), const SizedBox(height: 10)],
      ],
    ];
  }

  List<Widget> _riwayat(ProductEntity p) {
    final m = gk.repo.getStockMovementsByProduct(p.kodeBarang).toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    (IconData, Soft, String) gaya(String t) => switch (t) {
          'MASUK' => (Icons.south_west_rounded, Soft.ok, 'Masuk'),
          'KELUAR' => (Icons.north_east_rounded, Soft.red, 'Keluar'),
          'RETUR_MASUK' => (Icons.assignment_return_outlined, Soft.ok, 'Retur bisa dijual'),
          'OPNAME' => (Icons.fact_check_outlined, Soft.gray, 'Opname'),
          'SCRAP' => (Icons.delete_outline_rounded, Soft.red, 'Scrap'),
          'REJECT' => (Icons.do_not_disturb_on_outlined, Soft.red, 'Reject'),
          _ => (Icons.swap_vert_rounded, Soft.gray, t),
        };
    final masuk = {'MASUK', 'RETUR_MASUK', 'SABLON_PAKAI'};
    final sebulan = isoTgl(DateTime.now().subtract(const Duration(days: 30)));
    final baru = m.where((x) => normalTanggal(x.tanggal).compareTo(sebulan) >= 0);
    final totalMasuk = baru.where((x) => masuk.contains(x.tipe)).fold(0, (a, x) => a + x.qty);
    final totalKeluar = baru.where((x) => !masuk.contains(x.tipe) && x.tipe != 'OPNAME').fold(0, (a, x) => a + x.qty);
    final tampil = _semuaMutasi ? m : m.take(40).toList();
    return [
      SectionHeader('Kartu stok', trailing: Text('${m.length} mutasi', style: tSmall)),
      GkCard(
        child: Column(children: [
          KV('Stok sekarang', '${angka(p.stockQty)} pcs', strong: true),
          KV('Masuk 30 hari', '+${angka(totalMasuk)}'),
          KV('Keluar 30 hari', '−${angka(totalKeluar)}'),
        ]),
      ),
      gap10,
      Align(
        alignment: Alignment.centerLeft,
        child: GkButton('Ekspor kartu stok (Excel)', icon: Icons.table_chart_outlined, kind: BtnKind.text, small: true, onTap: () async {
          try {
            await bagikanXlsx(LaporanExcel.kartuStokBarang(gk.repo, p.kodeBarang), 'Kartu_Stok_${p.kodeBarang}_${DateTime.now().millisecondsSinceEpoch}.xlsx');
          } catch (e) {
            if (mounted) toast(context, 'Gagal export: $e');
          }
        }),
      ),
      if (m.isEmpty) GkCard(child: Text('Belum ada pergerakan.', style: tMuted)),
      if (m.isNotEmpty)
        GkList(children: [
          for (final x in tampil)
            GkTile(
              leading: IconBox(gaya(x.tipe).$1, soft: gaya(x.tipe).$2),
              title: gaya(x.tipe).$3,
              sub: [
                x.referensi,
                tglDari(normalTanggal(x.tanggal)),
                if (x.hargaSatuan > 0) '@ ${rp(x.hargaSatuan)}',
                if ((x.catatan ?? '').trim().isNotEmpty) x.catatan!.trim(),
              ].join(' · ') + tandaOleh(x.oleh),
              trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(
                  x.tipe == 'OPNAME' ? 'opname' : '${masuk.contains(x.tipe) ? '+' : '−'}${angka(x.qty)}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: masuk.contains(x.tipe) ? GK.ok : (x.tipe == 'OPNAME' ? GK.ink : GK.redDeep)),
                ),
                Text('saldo ${angka(x.saldoSetelah)}', style: tSmall),
              ]),
            ),
        ]),
      if (m.length > 40 && !_semuaMutasi)
        GkButton('Tampilkan semua ${m.length} mutasi', kind: BtnKind.text, wide: true, onTap: () => setState(() => _semuaMutasi = true)),
    ];
  }

  List<Widget> _harga(ProductEntity p, RincianHpp h) {
    final jual = p.hargaJual > 0 ? p.hargaJual : p.harga;
    final m = Formatters.marginPersen(jual, h.total);
    final riwayat = gk.db.priceHistories.where((x) => x.kodeBarang == p.kodeBarang).toList()..sort((a, b) => b.id.compareTo(a.id));
    final mapKhusus = <String, double>{};
    for (final hc in gk.db.store.hppCustomers.values.where((x) => x.kodeBarang == p.kodeBarang && x.hargaJual > 0)) {
      mapKhusus[hc.customerId] = hc.hargaJual;
    }
    for (final sp in gk.db.specialPrices.values.where((x) => x.kodeBarang == p.kodeBarang && x.hargaKhusus > 0)) {
      mapKhusus.putIfAbsent(sp.customerId, () => sp.hargaKhusus);
    }
    final khusus = [for (final e in mapKhusus.entries) (e.key, e.value)];
    final hargaBeliRiwayat = [for (final r in riwayat) if (r.jenis == 'BELI' && r.hargaBaru > 0) r.hargaBaru, if (p.hargaBeli > 0) p.hargaBeli];
    final termurah = hargaBeliRiwayat.isEmpty ? 0.0 : hargaBeliRiwayat.reduce(math.min);
    final tertinggi = hargaBeliRiwayat.isEmpty ? 0.0 : hargaBeliRiwayat.reduce(math.max);
    final terakhir = hargaBeliRiwayat.isEmpty ? 0.0 : hargaBeliRiwayat.first;
    return [
      if (hargaBeliRiwayat.isNotEmpty) ...[
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _BentoStatCell(label: 'Termurah', value: rp(termurah), unit: 'riwayat beli', bg: StitchTokens.successContainer, border: const Color(0xFFBBF7D0), fg: StitchTokens.successDeep)),
            const SizedBox(width: 8),
            Expanded(child: _BentoStatCell(label: 'Tertinggi', value: rp(tertinggi), unit: 'riwayat beli', bg: StitchTokens.primaryContainer, border: const Color(0xFFFECACA), fg: StitchTokens.primary)),
            const SizedBox(width: 8),
            Expanded(child: _BentoStatCell(label: 'Terakhir', value: rp(terakhir), unit: 'modal terkini', bg: StitchTokens.infoContainer, border: const Color(0xFFBFDBFE), fg: StitchTokens.info)),
          ],
        ),
      ],
      const SectionHeader('HPP (masterlist)', trailing: OwnerTag()),
      GkCard(
        child: Column(children: [
          for (final (l, v) in [
            ('Modal cup', h.modalCup),
            ('Modal tutup', h.modalTutup),
            ('Modal sablon', h.modalSablon),
            ('Bahan', h.bahan),
            ('Tinta/cat (belanja bulan lalu)', h.bahanSablon),
            ('Bahan kemas (belanja bulan lalu)', h.bahanKemas),
            ('Fee marketing', h.feeMarketing),
            ('Ongkir', h.ongkirKirim),
            ('Biaya lain', h.biayaLain),
          ])
            if (v.abs() > 0.004) KV(l, rp(v)),
          if (h.diskon.abs() > 0.004) KV('Diskon', '+${rp(h.diskon)}'),
          const Divider(),
          KV('HPP per pcs (${h.sumber})', rp(h.total), strong: true),
          KV('Harga beli', rp(p.hargaBeli)),
          KV('Harga jual standar', rp(jual)),
          if (m != null) Row(children: [Expanded(child: Text('Margin standar', style: tSmall)), MarginBadge(m)]),
          KV('Harga saran (target ${desimal(h.targetMargin)}%)', rp(h.hargaSaran)),
        ]),
      ),
      const SectionHeader('Riwayat harga'),
      if (riwayat.isEmpty) GkCard(child: Text('Belum ada perubahan harga.', style: tMuted)),
      if (riwayat.isNotEmpty)
        GkList(children: [
          for (final r in riwayat.take(20))
            GkTile(
              leading: IconBox(r.jenis == 'BELI' ? Icons.shopping_cart_outlined : Icons.sell_outlined, soft: r.hargaBaru > r.hargaLama ? Soft.red : Soft.ok),
              title: 'Harga ${r.jenis == 'BELI' ? 'beli' : 'jual'} ${rp(r.hargaLama)} → ${rp(r.hargaBaru)}',
              sub: '${tglDari(normalTanggal(r.tanggal))} · ${r.sumber.toLowerCase()}',
            ),
        ]),
      const SectionHeader('Harga khusus customer'),
      if (khusus.isEmpty) GkCard(child: Text('Belum ada harga khusus. Atur dari detail customer.', style: tMuted)),
      if (khusus.isNotEmpty)
        GkList(children: [
          for (final (cid, harga) in khusus)
            GkTile(
              leading: Monogram(namaCustomer(cid), tone: toneFor(namaCustomer(cid)), small: true),
              title: namaCustomer(cid),
              trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(rp(harga), style: tB),
                if (Formatters.marginPersen(harga, h.total) != null) MarginBadge(Formatters.marginPersen(harga, h.total)!),
              ]),
            ),
        ]),
      const SectionHeader('Riwayat perubahan'),
      RiwayatDokumen([p.kodeBarang]),
    ];
  }
}

class _BentoStatCell extends StatelessWidget {
  const _BentoStatCell({
    required this.label,
    required this.value,
    required this.unit,
    required this.bg,
    required this.border,
    required this.fg,
  });
  final String label, value, unit;
  final Color bg, border, fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
          ),
          const SizedBox(height: 1),
          Text(unit, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9.5, color: GK.muted)),
        ],
      ),
    );
  }
}

// ───────────────────────── Form barang ─────────────────────────

class ProdukFormScreen extends StatefulWidget {
  const ProdukFormScreen({super.key, this.produk});
  final ProductEntity? produk;

  @override
  State<ProdukFormScreen> createState() => _ProdukFormScreenState();
}

class _ProdukFormScreenState extends State<ProdukFormScreen> {
  late final ProductEntity? p = widget.produk;
  late String _kat = p == null ? 'BODY' : (p!.kategori.toUpperCase() == 'TUTUP' ? 'TUTUP' : (p!.kategori == KATEGORI_BAHAN ? KATEGORI_BAHAN : 'BODY'));
  late final _nama = TextEditingController(text: p?.namaBarang ?? '');
  late final _material = TextEditingController(text: p?.material ?? 'PP');
  late final _ukuran = TextEditingController(text: p?.ukuran ?? '');
  late final _bentuk = TextEditingController(text: p?.bottomType ?? 'Flat');
  late final _warna = TextEditingController(text: p?.warna ?? 'BENING');
  late final _merk = TextEditingController(text: p?.merk ?? 'Indopack');
  late final _kode = TextEditingController(text: p?.kodeBarang ?? '');
  late final _beli = TextEditingController(text: p == null ? '' : '${p!.hargaBeli.round()}');
  late final _jual = TextEditingController(text: p == null ? '' : '${(p!.hargaJual > 0 ? p!.hargaJual : p!.harga).round()}');
  late final _min = TextEditingController(text: '${p?.reorderPoint ?? 1000}');
  late final _maks = TextEditingController(text: '${p?.stokMaks ?? 0}');
  late final _moq = TextEditingController(text: '${p?.moq ?? 1000}');
  late final _area = TextEditingController(text: p?.areaCetak ?? '');
  late int _stokAwal = 0;
  late int _isiDus = p?.uomDusToPcs ?? 1000;
  late final _dusP = TextEditingController(text: (p?.dusPanjang ?? 0) > 0 ? desimal(p!.dusPanjang) : '');
  late final _dusL = TextEditingController(text: (p?.dusLebar ?? 0) > 0 ? desimal(p!.dusLebar) : '');
  late final _dusT = TextEditingController(text: (p?.dusTinggi ?? 0) > 0 ? desimal(p!.dusTinggi) : '');
  late final _dusB = TextEditingController(text: (p?.dusBerat ?? 0) > 0 ? desimal(p!.dusBerat) : '');
  late final _packIsi = TextEditingController(text: (p?.packIsi ?? 0) > 0 ? '${p!.packIsi}' : '');
  late final _packP = TextEditingController(text: (p?.packPanjang ?? 0) > 0 ? desimal(p!.packPanjang) : '');
  late final _packL = TextEditingController(text: (p?.packLebar ?? 0) > 0 ? desimal(p!.packLebar) : '');
  late final _packT = TextEditingController(text: (p?.packTinggi ?? 0) > 0 ? desimal(p!.packTinggi) : '');
  late final _packGr = TextEditingController(text: (p?.packBerat ?? 0) > 0 ? '${(p!.packBerat * 1000).round()}' : '');
  late String _kemasan = p?.kemasanId ?? '';
  late final _dAtas = TextEditingController(text: (p?.diameterAtas ?? 0) > 0 ? desimal(p!.diameterAtas) : '');
  late final _dBawah = TextEditingController(text: (p?.diameterBawah ?? 0) > 0 ? desimal(p!.diameterBawah) : '');
  late final _tinggi = TextEditingController(text: (p?.tinggiCup ?? 0) > 0 ? desimal(p!.tinggiCup) : '');
  late final _gr = TextEditingController(text: (p?.beratPerPcs ?? 0) > 0 ? desimal(p!.beratPerPcs) : '');
  Kemasan? get _km => _kemasan.isEmpty ? null : gk.repo.kemasan().where((k) => k.id == _kemasan).firstOrNull;
  double _d(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;
  bool _busy = false;

  // SKU otomatis = buildKodeAndNama di ProductDialogs.kt:
  // cup   MAT-MATUK-MODEL-BENTUK-WARNA  (mis. PET-PET16-C001-F-CKL)
  // tutup LID-MATUK-MODEL-WARNA         (mis. LID-PET16-L001-BNG)
  // MODEL naik otomatis per material + ukuran + kategori (C001, C002 / L001 ...).
  late String _model = p?.model ?? '';
  late final _modelC = TextEditingController(text: p?.model ?? '');
  bool _modelManual = false;
  static const _namaKategori = {'BODY': 'Body Wadah', 'TUTUP': 'Tutup Lid', KATEGORI_BAHAN: 'Bahan Produksi'};
  String _namaOto = '';

  @override
  void initState() {
    super.initState();
    _perbaruiOtomatis();
  }

  /// Pilihan bawaan + nilai yang sudah dipakai di master barang, supaya penulisan seragam.
  List<String> _pilihan(String Function(ProductEntity) ambil, List<String> bawaan) {
    final nilai = {...bawaan, for (final p in gk.repo.getAllProducts()) ambil(p).trim()}..remove('');
    return nilai.toList()..sort();
  }

  String _kodeOtomatis() => kodeSkuOtomatis(
        material: _material.text,
        ukuran: _ukuran.text,
        bentuk: _bentuk.text,
        warna: _warna.text,
        model: _model,
        kategori: _kat,
      );

  String _namaOtomatis() {
    final isi = [_material.text.trim().toUpperCase(), _ukuran.text.trim(), _bentuk.text.trim()].where((x) => x.isNotEmpty).join(' ');
    return _kat == 'TUTUP' ? 'Tutup LID $isi'.trim() : isi;
  }

  /// Nomor model berikutnya dari master + isi nama otomatis bila nama belum diketik sendiri.
  Future<void> _perbaruiOtomatis() async {
    if (p != null) return;
    final mat = _material.text.trim().toUpperCase(), uk = _ukuran.text.trim();
    final model = mat.isNotEmpty && uk.isNotEmpty && _kat != KATEGORI_BAHAN
        ? await gk.repo.generateNextModelNumber(mat, uk, _kat)
        : (_kat == 'TUTUP' ? 'L001' : 'C001');
    if (!mounted) return;
    setState(() {
      if (!_modelManual) {
        _model = model;
        _modelC.text = model;
      }
      if (_nama.text.trim().isEmpty || _nama.text.trim() == _namaOto) {
        _namaOto = _namaOtomatis();
        _nama.text = _namaOto;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final beli = parseAngka(_beli.text).toDouble(), jual = parseAngka(_jual.text).toDouble();
    final m = Formatters.marginPersen(jual, beli);
    final baru = p == null;
    return GkPage(
      title: baru ? 'Barang baru' : 'Ubah barang',
      subtitle: baru ? 'Kode dibuat otomatis, bisa diubah' : p!.kodeBarang,
      back: true,
      bottom: StickyBar(children: [
        GkButton('Simpan', icon: Icons.check_rounded, wide: true, busy: _busy, onTap: _simpan),
      ]),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: GK.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GK.line),
            boxShadow: const [BoxShadow(color: Color(0x0A18181B), blurRadius: 10, offset: Offset(0, 3))],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: StitchTokens.infoContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: const Icon(Icons.local_cafe_outlined, size: 22, color: StitchTokens.info),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        CodeTag(baru ? _kodeOtomatis() : p!.kodeBarang),
                        if (m != null) Pill('${m >= 0 ? '+' : ''}${m.toStringAsFixed(1)}% Margin', soft: m >= 0 ? Soft.ok : Soft.red),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _nama.text.trim().isEmpty ? (_namaKategori[_kat] ?? 'Master SKU Baru') : _nama.text.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w700, color: GK.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'HPP ${rp(beli)}/pcs · Jual ${rp(jual)}/pcs',
                      style: TextStyle(fontSize: 11.5, color: GK.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SectionHeader('1. Identitas & Kode SKU'),
        GkCard(
          child: Column(children: [
            GkField(
              key: ValueKey(_kat),
              label: 'Kategori Produk',
              initial: _namaKategori[_kat] ?? _kat,
              readOnly: true,
              icon: baru ? Icons.arrow_drop_down_rounded : null,
              onTap: !baru
                  ? null
                  : () async {
                      final v = await pilihDariDaftar(context, 'Kategori Produk', [for (final e in _namaKategori.entries) (e.key, e.value)]);
                      if (v == null) return;
                      setState(() => _kat = v);
                      _perbaruiOtomatis();
                    },
            ),
            gap10,
            GkField(
              label: baru ? 'Kode SKU (otomatis)' : 'Kode SKU',
              controller: _kode,
              readOnly: !baru,
              hint: _kodeOtomatis(),
              help: baru ? 'Kosongkan untuk pakai ${_kodeOtomatis()}' : 'Kode tidak bisa diubah setelah dipakai',
            ),
            gap10,
            GkField(label: baru ? 'Nama Barang (otomatis)' : 'Nama Barang', controller: _nama),
            gap10,
            Two(
              GkPilihan(label: 'Merk', controller: _merk, pilihan: _pilihan((p) => p.merk, const []), onChanged: (_) => setState(() {})),
              GkPilihan(label: 'Material', controller: _material, pilihan: _pilihan((p) => p.material, const ['PP', 'PP Inject', 'PET', 'Paper']), onChanged: (_) => _perbaruiOtomatis()),
            ),
            gap10,
            Two(
              GkPilihan(label: 'Ukuran', controller: _ukuran, pilihan: _pilihan((p) => p.ukuran, const ['8 oz', '10 oz', '12 oz', '14 oz', '16 oz', '18 oz', '22 oz']), onChanged: (_) => _perbaruiOtomatis()),
              GkPilihan(label: 'Warna', controller: _warna, pilihan: _pilihan((p) => p.warna, const ['Bening', 'Natural', 'Putih', 'Hitam']), onChanged: (_) => _perbaruiOtomatis()),
            ),
            gap10,
            Two(
              GkPilihan(label: 'Tipe Bawah', controller: _bentuk, pilihan: _pilihan((p) => p.bottomType, const ['Flat', 'Oval']), onChanged: (_) => _perbaruiOtomatis()),
              GkPilihan(
                label: 'Model',
                controller: _modelC,
                pilihan: _pilihan((p) => p.model, const []),
                onChanged: (v) => setState(() {
                  _model = v.trim();
                  _modelManual = v.trim().isNotEmpty;
                }),
              ),
            ),
          ]),
        ),
        if (!gk.isOperator) ...[
          const SectionHeader('Harga'),
          GkCard(
            child: Column(children: [
              Two(
                GkField(label: 'Harga beli / pcs', controller: _beli, prefix: 'Rp ', keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
                GkField(label: 'Harga jual / pcs', controller: _jual, prefix: 'Rp ', keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
              ),
              if (m != null) ...[gap10, Row(children: [Expanded(child: Text('Margin dari harga jual', style: tSmall)), MarginBadge(m)])],
              gap10,
              const Note('Modal di invoice tetap dari batch FIFO; harga beli di sini hanya perkiraan sampai barang masuk.'),
            ]),
          ),
        ],
        const SectionHeader('Spesifikasi'),
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: GkField(label: 'Ø atas (mm)', controller: _dAtas, keyboard: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'Ø bawah (mm)', controller: _dBawah, keyboard: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'Tinggi (mm)', controller: _tinggi, keyboard: TextInputType.number)),
            ]),
            const SizedBox(height: 6),
            Text('Gramatur diisi di "Berat per pcs" bagian kardus. Bisa disalin ke SKU sejenis saat disimpan.', style: tSmall),
          ]),
        ),
        const SectionHeader('Kardus & kemasan'),
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Gramatur / berat per pcs (gram)', controller: _gr, keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
            gap10,
            Row(children: [
              Expanded(
                child: GkField(
                  key: ValueKey(_kemasan),
                  label: 'Kemasan',
                  initial: _km?.nama ?? 'Isi manual di bawah',
                  readOnly: true,
                  icon: Icons.arrow_drop_down_rounded,
                  onTap: () async {
                    final k = await pilihDariDaftar(context, 'Pilih kemasan', [('', 'Isi manual di bawah'), for (final x in gk.repo.kemasan()) (x.id, x.nama)]);
                    if (k == null || !mounted) return;
                    setState(() {
                      _kemasan = k;
                      if (_km != null) _isiDus = _km!.isiDus;
                    });
                  },
                ),
              ),
              IconButton(
                tooltip: 'Kelola kemasan',
                icon: const Icon(Icons.inventory_2_outlined),
                onPressed: () async {
                  await kelolaKemasanSheet(context);
                  if (mounted) setState(() {});
                },
              ),
            ]),
            if (_km != null) ...[gap10, ...ringkasKemasan(_km!, _d(_gr))] else ...[
            gap10,
            GkCounter(label: 'Isi per dus (pcs)', value: _isiDus, step: 50, min: 1, format: angka, onChanged: (v) => setState(() => _isiDus = v)),
            gap10,
            Row(children: [
              Expanded(child: GkField(label: 'P (cm)', controller: _dusP, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'L (cm)', controller: _dusL, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'T (cm)', controller: _dusT, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
            ]),
            gap10,
            GkField(label: 'Berat 1 dus penuh (kg)', controller: _dusB, keyboard: TextInputType.number, onChanged: (_) => setState(() {})),
            gap10,
            Text(
              _d(_dusP) * _d(_dusL) * _d(_dusT) > 0
                  ? 'Volume ${(_d(_dusP) * _d(_dusL) * _d(_dusT) / 1e6).toStringAsFixed(3)} m³ · berat volumetrik ${(_d(_dusP) * _d(_dusL) * _d(_dusT) / 6000).toStringAsFixed(1)} kg (÷6000)'
                  : 'Isi ukuran luar kardus; volume & berat volumetrik dihitung otomatis.',
              style: tSmall,
            ),
            const Divider(height: 24),
            Text('Pack di dalam dus (opsional): sisa pesanan dikirim per pack kalau ongkirnya lebih murah', style: tSmall),
            gap10,
            Row(children: [
              Expanded(child: GkField(label: 'Isi per pack (pcs)', controller: _packIsi, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'Berat 1 pack (gram)', controller: _packGr, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
            ]),
            gap10,
            Row(children: [
              Expanded(child: GkField(label: 'P (cm)', controller: _packP, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'L (cm)', controller: _packL, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'T (cm)', controller: _packT, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
            ]),
            if (_d(_packIsi) > 0 && _d(_packP) * _d(_packL) * _d(_packT) > 0) ...[
              gap10,
              Text(
                '1 dus = ${desimal(_isiDus / _d(_packIsi))} pack · berat volumetrik 1 pack ${(_d(_packP) * _d(_packL) * _d(_packT) / 6).round()} gr (÷6000)',
                style: tSmall,
              ),
            ],
            ],
          ]),
        ),
        const SectionHeader('Stok & aturan'),
        GkCard(
          child: Column(children: [
            if (baru) ...[
              GkCounter(label: 'Stok awal (pcs)', value: _stokAwal, step: 500, format: angka, onChanged: (v) => setState(() => _stokAwal = v)),
              gap10,
            ],
            Row(children: [
              Expanded(child: GkField(label: 'Min', controller: _min, keyboard: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'Maks', controller: _maks, keyboard: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(child: GkField(label: 'MOQ', controller: _moq, keyboard: TextInputType.number)),
            ]),
            if (_kat == 'BODY') ...[gap10, GkField(label: 'Area cetak (cm), mis. 7x6', controller: _area)],
          ]),
        ),
        if (!baru && !gk.isOperator) ...[
          const SectionHeader('Ubah harga banyak barang'),
          GkCard(
            onTap: () => ubahHargaSheet(context),
            child: Row(children: [
              IconBox(Icons.price_change_rounded, soft: Soft.sky, size: 36, tint: true),
              SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Ubah harga sekaligus', style: tB), Text('Pilih barang, naik/turun % atau Rp', style: tSmall)])),
              Icon(Icons.chevron_right_rounded, color: GK.hint),
            ]),
          ),
        ],
      ],
    );
  }

  Future<void> _simpan() async {
    if (_nama.text.trim().isEmpty) return toast(context, 'Isi nama barang.');
    setState(() => _busy = true);
    final baru = p == null;
    final kode = baru ? (_kode.text.trim().isEmpty ? _kodeOtomatis() : _kode.text.trim().toUpperCase()) : p!.kodeBarang;
    final jual = parseAngka(_jual.text).toDouble();
    final data = (p ?? ProductEntity(kodeBarang: kode, namaBarang: '')).copyWith(
      kodeBarang: kode,
      namaBarang: _nama.text.trim(),
      material: _material.text.trim().toUpperCase(),
      model: baru && _kat != KATEGORI_BAHAN ? (_model.isEmpty ? (_kat == 'TUTUP' ? 'L001' : 'C001') : _model) : null,
      ukuran: _ukuran.text.trim(),
      bottomType: _bentuk.text.trim(),
      warna: _warna.text.trim().toUpperCase(),
      merk: _merk.text.trim(),
      kategori: _kat,
      hargaBeli: parseAngka(_beli.text).toDouble(),
      hargaJual: jual,
      harga: jual,
      reorderPoint: parseAngka(_min.text),
      stokMaks: parseAngka(_maks.text),
      moq: parseAngka(_moq.text),
      areaCetak: _area.text.trim().isEmpty ? null : _area.text.trim(),
      stockQty: baru ? _stokAwal : null,
      uomDusToPcs: _isiDus,
      dusPanjang: _d(_dusP),
      dusLebar: _d(_dusL),
      dusTinggi: _d(_dusT),
      dusBerat: _d(_dusB),
      packIsi: _d(_packIsi).round(),
      packPanjang: _d(_packP),
      packLebar: _d(_packL),
      packTinggi: _d(_packT),
      packBerat: _d(_packGr) / 1000,
      kemasanId: _kemasan,
      beratPerPcs: _d(_gr),
      diameterAtas: _d(_dAtas),
      diameterBawah: _d(_dBawah),
      tinggiCup: _d(_tinggi),
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    final ok = await gk.act(context, (r) async {
      await r.saveProduct(data, isNew: baru);
      return true;
    }, done: 'Barang disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    // Spesifikasi sama untuk varian warna lain: tawarkan salin supaya tidak diisi satu per satu.
    final sejenis = ok == true && (data.diameterAtas > 0 || data.tinggiCup > 0 || data.beratPerPcs > 0) ? gk.repo.skuSejenis(data) : <ProductEntity>[];
    final beda = sejenis
        .where((x) => x.diameterAtas != data.diameterAtas || x.diameterBawah != data.diameterBawah || x.tinggiCup != data.tinggiCup || x.beratPerPcs != data.beratPerPcs)
        .toList();
    if (beda.isNotEmpty) {
      final ya = await confirmDialog(
        context,
        title: 'Salin ke ${beda.length} SKU sejenis?',
        message: 'Spesifikasi, gramatur, area cetak, dan kemasan disalin ke: ${beda.take(5).map((x) => x.namaBarang).join(', ')}${beda.length > 5 ? ', …' : ''}',
        yes: 'Salin',
        icon: Icons.copy_all_rounded,
      );
      if (ya && mounted) await gk.act(context, (r) => r.terapkanSpesifikasi(data, beda.map((x) => x.kodeBarang).toList()), done: '${beda.length} SKU diperbarui');
    }
    if (ok == true && mounted) Navigator.pop(context);
  }
}

/// Ubah harga jual beberapa barang sekaligus (naik/turun persen atau rupiah).
Future<void> ubahHargaSheet(BuildContext context) {
  final pilih = <String>{};
  var persen = true;
  final nilai = TextEditingController();
  return showGkSheet<void>(
    context,
    title: 'Ubah harga sekaligus',
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final semua = gk.repo.getAllProducts();
      final n = parseAngka(nilai.text) * (nilai.text.trim().startsWith('-') ? -1 : 1);
      double baru(ProductEntity p) {
        final lama = p.hargaJual > 0 ? p.hargaJual : p.harga;
        return (persen ? lama * (1 + n / 100) : lama + n).roundToDouble();
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SegmentedTabs<bool>(items: const [(true, 'Persen'), (false, 'Rupiah')], value: persen, onChanged: (v) => set(() => persen = v)),
        gap10,
        GkField(label: persen ? 'Naik/turun (%), mis. 5 atau -3' : 'Naik/turun (Rp), mis. 50 atau -25', controller: nilai, keyboard: const TextInputType.numberWithOptions(signed: true), onChanged: (_) => set(() {})),
        gap10,
        Row(children: [
          Expanded(child: Text('${pilih.length} barang dipilih', style: tB)),
          GkButton(pilih.length == semua.length ? 'Kosongkan' : 'Pilih semua', kind: BtnKind.text, onTap: () => set(() => pilih.length == semua.length ? pilih.clear() : pilih.addAll(semua.map((p) => p.kodeBarang)))),
        ]),
        GkList(children: [
          for (final p in semua)
            CheckRow(
              title: p.namaBarang,
              sub: '${rp(p.hargaJual > 0 ? p.hargaJual : p.harga)}${pilih.contains(p.kodeBarang) && n != 0 ? ' → ${rp(baru(p))}' : ''}',
              value: pilih.contains(p.kodeBarang),
              onChanged: (v) => set(() => v ? pilih.add(p.kodeBarang) : pilih.remove(p.kodeBarang)),
            ),
        ]),
        const SizedBox(height: 16),
        GkButton('Terapkan', wide: true, onTap: pilih.isEmpty || n == 0
            ? null
            : () async {
                final ok = await gk.act(context, (r) async {
                  for (final p in semua.where((p) => pilih.contains(p.kodeBarang))) {
                    final h = baru(p);
                    await r.saveProduct(p.copyWith(hargaJual: h, harga: h, updatedAt: DateTime.now().millisecondsSinceEpoch), isNew: false);
                  }
                  return true;
                }, done: 'Harga ${pilih.length} barang diubah');
                if (ok == true && context.mounted) Navigator.pop(context);
              }),
      ]);
    }),
  );
}

// ───────────────────────── Stok opname ─────────────────────────

class StokOpnameScreen extends StatefulWidget {
  const StokOpnameScreen({super.key});

  @override
  State<StokOpnameScreen> createState() => _StokOpnameScreenState();
}

enum _TabOpname { semua, jadwal, belum, selisih, cocok }

class _StokOpnameScreenState extends State<StokOpnameScreen> {
  // Hitungan sesi disimpan di HP supaya bisa dijeda & dilanjut (sama seperti app Kotlin).
  late final Map<String, int> _hitung = {
    for (final e in ((gk.local.box.get('opname_sesi') as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt(),
  };
  // Stok sistem saat barang dihitung, supaya mutasi sesudahnya tidak tertimpa saat sesi ditutup.
  late final Map<String, int> _sistem = {
    for (final e in ((gk.local.box.get('opname_sistem') as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt(),
  };
  late var _tab = _jadwal().isNotEmpty ? _TabOpname.jadwal : _TabOpname.semua;
  String _q = '';

  List<ProductEntity> _jadwal() =>
      gk.repo.jadwalOpnameHariIni().map((j) => j.produk).where((p) => !_hitung.containsKey(p.kodeBarang)).toList();

  Future<void> _simpanSesi() async {
    await gk.local.box.put('opname_sesi', Map<String, int>.of(_hitung));
    await gk.local.box.put('opname_sistem', Map<String, int>.of(_sistem));
  }

  // Opsi hitung bersama (bawaan mati): selama nyala, isi sesi mengikuti dokumen cloud.
  bool _bersama = false;
  Map<String, HitungBersama> _awan = const {};
  StreamSubscription<Map<String, HitungBersama>>? _langganan;

  @override
  void initState() {
    super.initState();
    if (gk.local.box.get('opname_bersama') == true) _mulaiBersama();
  }

  @override
  void dispose() {
    _langganan?.cancel();
    super.dispose();
  }

  void _mulaiBersama() {
    _bersama = true;
    _langganan = SesiOpnameBersama.dengar().listen((baris) {
      if (!mounted) return;
      setState(() {
        _awan = baris;
        _hitung
          ..clear()
          ..addAll(baris.map((k, v) => MapEntry(k, v.hitungan)));
        _sistem
          ..clear()
          ..addAll(baris.map((k, v) => MapEntry(k, v.sistem)));
      });
      unawaited(_simpanSesi());
    }, onError: (Object e) => catatGalat('dengar opname_bersama', e));
  }

  Future<void> _gantiBersama() async {
    final nyala = !_bersama;
    final ya = await confirmDialog(
      context,
      title: nyala ? 'Nyalakan hitung bersama?' : 'Matikan hitung bersama?',
      message: nyala
          ? 'Beberapa HP mengisi satu sesi opname lewat cloud. Semua penghitung harus menyalakan opsi ini, dan menutup sesi perlu internet.'
          : 'HP ini kembali menyimpan hitungan sendiri. Hitungan yang sudah masuk tetap ada.',
      yes: nyala ? 'Nyalakan' : 'Matikan',
      icon: Icons.groups_outlined,
    );
    if (!ya || !mounted) return;
    if (nyala) {
      final ok = await gk.act(context, (_) async {
        final awan = await SesiOpnameBersama.baca();
        final unggah = barisUntukDiunggah(_hitung, _sistem, awan, gk.email);
        if (unggah.isNotEmpty) await SesiOpnameBersama.simpan(unggah);
        return true;
      });
      if (ok != true || !mounted) return;
      _mulaiBersama();
    } else {
      await _langganan?.cancel();
      _langganan = null;
      _bersama = false;
      _awan = const {};
    }
    await gk.local.box.put('opname_bersama', nyala);
    if (mounted) setState(() {});
  }

  Future<void> _simpanHitungan(ProductEntity p, int nilai) async {
    final ada = _awan[p.kodeBarang];
    if (_bersama && konflikHitung(ada, nilai, gk.email)) {
      final ganti = await confirmDialog(
        context,
        title: 'Sudah dihitung ${ada!.oleh}',
        message: 'Hitungannya ${angka(ada.hitungan)}, hitunganmu ${angka(nilai)}. Pakai hitunganmu?',
        yes: 'Pakai hitunganku',
      );
      if (!ganti || !mounted) return;
    }
    setState(() {
      _hitung[p.kodeBarang] = nilai;
      _sistem[p.kodeBarang] = p.stockQty;
    });
    unawaited(_simpanSesi());
    if (!_bersama) return;
    try {
      await SesiOpnameBersama.simpan({p.kodeBarang: HitungBersama(hitungan: nilai, sistem: p.stockQty, oleh: gk.email)});
    } catch (e) {
      catatGalat('simpan opname_bersama', e);
    }
  }

  String _labelFilter(
    _TabOpname t, {
    required int totalCount,
    required int jadwalCount,
    required int belumCount,
    required int selisihCount,
    required int cocokCount,
    required bool buta,
  }) =>
      switch (t) {
        _TabOpname.semua => 'Semua SKU Gudang ($totalCount)',
        _TabOpname.jadwal => 'Jadwal Hari Ini ($jadwalCount)',
        _TabOpname.belum => 'Belum Dihitung ($belumCount)',
        _TabOpname.selisih => 'Ditemukan Selisih ($selisihCount)',
        _TabOpname.cocok => '${buta ? 'Sudah Dihitung' : 'Klop / Cocok'} ($cocokCount)',
      };

  void _pilihFilter(
    BuildContext context, {
    required int totalCount,
    required int jadwalCount,
    required int belumCount,
    required int selisihCount,
    required int cocokCount,
    required bool buta,
  }) {
    final opsi = <_TabOpname>[
      _TabOpname.semua,
      _TabOpname.jadwal,
      _TabOpname.belum,
      if (!buta) _TabOpname.selisih,
      _TabOpname.cocok,
    ];
    showGkSheet<void>(
      context,
      title: 'Pilih Filter & Zona Opname',
      builder: (ctx) => Column(
        children: [
          for (final o in opsi)
            ListTile(
              dense: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              tileColor: _tab == o ? GK.redSoft : null,
              title: Text(
                _labelFilter(o, totalCount: totalCount, jadwalCount: jadwalCount, belumCount: belumCount, selisihCount: selisihCount, cocokCount: cocokCount, buta: buta),
                style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: _tab == o ? FontWeight.w700 : FontWeight.w500, color: _tab == o ? GK.red : GK.ink),
              ),
              trailing: _tab == o ? Icon(Icons.check_rounded, size: 18, color: GK.red) : null,
              onTap: () {
                setState(() => _tab = o);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.repo.getAllProducts();
        // Operator menghitung buta: tidak melihat stok sistem maupun selisih.
        final buta = gk.isOperator;
        final selisih = buta ? <ProductEntity>[] : semua.where((p) => _hitung.containsKey(p.kodeBarang) && _hitung[p.kodeBarang] != p.stockQty).toList();
        final cocok = semua.where((p) => buta ? _hitung.containsKey(p.kodeBarang) : _hitung[p.kodeBarang] == p.stockQty).toList();
        final belum = semua.where((p) => !_hitung.containsKey(p.kodeBarang)).toList();
        final jadwal = _jadwal();
        final effectiveTab = (buta && _tab == _TabOpname.selisih) ? _TabOpname.semua : _tab;
        final list = switch (effectiveTab) {
          _TabOpname.semua => semua,
          _TabOpname.jadwal => jadwal,
          _TabOpname.belum => belum,
          _TabOpname.selisih => selisih,
          _TabOpname.cocok => cocok,
        }
            .where((p) => _q.isEmpty || '${p.namaBarang} ${p.kodeBarang}'.toLowerCase().contains(_q.toLowerCase()))
            .toList();

        final now = DateTime.now();
        var netSelisihPcs = 0;
        var netSelisihRp = 0.0;
        if (!buta) {
          for (final p in semua) {
            final n = _hitung[p.kodeBarang];
            if (n != null && n != p.stockQty) {
              final d = n - p.stockQty;
              netSelisihPcs += d;
              netSelisihRp += d * p.hargaBeli;
            }
          }
        }

        return Scaffold(
          backgroundColor: GK.ground,
          body: SafeArea(
            child: Column(
              children: [
                StitchSubPageHeader(
                  title: 'Stok Opname & QR',
                  subtitle: '#OPN-${now.year}-${now.month.toString().padLeft(2, '0')} · ${_bersama ? 'Hitung Bersama' : 'Rak & Gudang'}',
                  actions: [
                    StitchHeaderIconBtn(
                      icon: _bersama ? Icons.groups_rounded : Icons.groups_outlined,
                      tooltip: 'Hitung bersama',
                      active: _bersama,
                      onTap: _gantiBersama,
                    ),
                  ],
                  cta: StitchHeaderCtaPill(
                    label: 'Scan QR',
                    icon: Icons.qr_code_scanner_rounded,
                    onTap: () => bukaRute(context, 'lacak_batch'),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                    children: [
                      StitchFilterDropdownPill(
                        label: 'Zona / Filter: ${_labelFilter(effectiveTab, totalCount: semua.length, jadwalCount: jadwal.length, belumCount: belum.length, selisihCount: selisih.length, cocokCount: cocok.length, buta: buta)}',
                        onTap: () => _pilihFilter(
                          context,
                          totalCount: semua.length,
                          jadwalCount: jadwal.length,
                          belumCount: belum.length,
                          selisihCount: selisih.length,
                          cocokCount: cocok.length,
                          buta: buta,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: GK.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: GK.line),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Terhitung: ${_hitung.length} / ${semua.length} SKU',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: StitchTokens.successDeep),
                            ),
                            if (!buta)
                              Text(
                                'Ditemukan Selisih: ${selisih.length} SKU',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: StitchTokens.primary),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      GkSearch(
                        hint: 'Cari nama SKU atau kode barang',
                        onChanged: (v) => setState(() => _q = v),
                      ),
                      const SizedBox(height: 12),
                      if (effectiveTab == _TabOpname.jadwal && jadwal.isNotEmpty) ...[
                        const Note('Barang laris dihitung tiap $hariOpnameLaris hari, lainnya tiap $hariOpnameBiasa hari. Boleh menutup sesi walau baru sebagian.'),
                        const SizedBox(height: 10),
                      ],
                      for (final p in list) ...[
                        _BarisOpname(
                          key: ValueKey(p.kodeBarang),
                          p: p,
                          nilai: _hitung[p.kodeBarang],
                          oleh: _awan[p.kodeBarang]?.oleh,
                          onSimpan: (v) => _simpanHitungan(p, v),
                        ),
                        const SizedBox(height: 10),
                      ],
                      const Note('Selisih jadi penyesuaian stok saat sesi ditutup. Barang keluar-masuk sesudah dihitung tetap diperhitungkan.'),
                    ],
                  ),
                ),
                if (!buta && _hitung.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: StitchTokens.stubRose,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Selisih Bersih: ${netSelisihPcs == 0 ? '0 pcs' : '${netSelisihPcs > 0 ? '+' : '−'}${angka(netSelisihPcs.abs())} pcs'}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: StitchTokens.primary),
                        ),
                        Text(
                          'Estimasi Nilai: ${netSelisihRp < 0 ? '−' : ''}${rp(netSelisihRp.abs())}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: StitchTokens.primary),
                        ),
                      ],
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  decoration: const BoxDecoration(
                    color: StitchTokens.surface,
                    border: Border(top: BorderSide(color: StitchTokens.border)),
                    boxShadow: [BoxShadow(color: Color(0x1418181B), blurRadius: 16, offset: Offset(0, -4))],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Row(
                      children: [
                        Expanded(
                          flex: 9,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: GK.surface,
                              foregroundColor: GK.ink,
                              side: BorderSide(color: GK.line),
                              minimumSize: const Size(0, 44),
                              shape: const StadiumBorder(),
                              textStyle: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            onPressed: () async {
                              await _simpanSesi();
                              if (context.mounted) Navigator.pop(context);
                            },
                            child: const Text('Jeda sesi'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 15,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: StitchTokens.successDeep,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 44),
                              shape: const StadiumBorder(),
                              textStyle: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                            onPressed: _hitung.isEmpty
                                ? null
                                : () async {
                                    final selesai = await tutupOpnameSheet(
                                      context,
                                      gk.repo.barisOpname(_hitung, _sistem),
                                      sebelumTutup: _bersama ? SesiOpnameBersama.klaimTutup : null,
                                    );
                                    if (!selesai) return;
                                    _hitung.clear();
                                    _sistem.clear();
                                    await _simpanSesi();
                                    if (context.mounted) Navigator.pop(context);
                                  },
                            child: const Text('Tutup & sesuaikan'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      });
}

class _BarisOpname extends StatefulWidget {
  const _BarisOpname({super.key, required this.p, required this.nilai, required this.onSimpan, this.oleh});
  final String? oleh;
  final ProductEntity p;
  final int? nilai;
  final ValueChanged<int> onSimpan;

  @override
  State<_BarisOpname> createState() => _BarisOpnameState();
}

class _BarisOpnameState extends State<_BarisOpname> {
  // Hitung fisik per dus + pcs eceran (SesiOpnameDialog Kotlin) bila barang punya isi per dus.
  late final int _isi = widget.p.uomDusToPcs > 1 ? widget.p.uomDusToPcs : 1;
  late final TextEditingController _dus;
  late final TextEditingController _c;

  void _syncControllers(int? v) {
    if (v == null) {
      _dus.text = '';
      _c.text = '';
    } else if (_isi > 1) {
      _dus.text = '${v ~/ _isi}';
      _c.text = '${v % _isi}';
    } else {
      _dus.text = '';
      _c.text = '$v';
    }
  }

  @override
  void initState() {
    super.initState();
    _dus = TextEditingController();
    _c = TextEditingController();
    _syncControllers(widget.nilai);
  }

  @override
  void didUpdateWidget(covariant _BarisOpname oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nilai != widget.nilai) {
      _syncControllers(widget.nilai);
    }
  }

  @override
  void dispose() {
    _dus.dispose();
    _c.dispose();
    super.dispose();
  }

  Future<void> _editManual(BuildContext context) async {
    final dusC = TextEditingController(text: _dus.text);
    final pcsC = TextEditingController(text: _c.text);
    await showGkSheet<void>(
      context,
      title: widget.p.namaBarang,
      trailing: CodeTag(widget.p.kodeBarang),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isi > 1) ...[
            GkField(label: 'Dus (${angka(_isi)} ${widget.p.unit})', controller: dusC, keyboard: TextInputType.number, white: true),
            gap10,
          ],
          GkField(label: _isi > 1 ? 'Pcs eceran' : 'Jumlah fisik (${widget.p.unit})', controller: pcsC, keyboard: TextInputType.number, white: true, autofocus: true),
          const SizedBox(height: 16),
          GkButton(
            'Simpan hitungan',
            wide: true,
            onTap: () {
              final total = parseAngka(dusC.text).toInt() * _isi + parseAngka(pcsC.text).toInt();
              _syncControllers(total);
              widget.onSimpan(total);
              Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final n = widget.nilai;
    final buta = gk.isOperator;
    final beda = n == null ? null : n - p.stockQty;
    final hasSelisih = !buta && beda != null && beda != 0;
    final klop = !buta && beda == 0;
    final current = n ?? p.stockQty;
    final step = _isi > 1 ? _isi : 10;

    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: hasSelisih ? const Color(0xFFFECACA) : GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0A18181B), blurRadius: 10, offset: Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: StitchTokens.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: GK.line),
                  ),
                  child: const Icon(Icons.inventory_2_outlined, size: 20, color: StitchTokens.muted),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.namaBarang, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w700, color: GK.ink)),
                      const SizedBox(height: 2),
                      Text(
                        '${p.kodeBarang}${!buta ? ' · Stok Sistem: ${angka(p.stockQty)} ${p.unit}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: GK.muted),
                      ),
                      if (widget.oleh != null && widget.oleh != gk.email)
                        Text('Dihitung ${widget.oleh}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: GK.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (beda == null)
                  const Pill('Belum', soft: Soft.gray)
                else if (buta)
                  const Pill('Dihitung', icon: Icons.check_rounded)
                else if (beda == 0)
                  const Pill('Klop 0', soft: Soft.ok)
                else
                  Pill('Selisih ${beda > 0 ? '+' : '−'}${angka(beda.abs())}', soft: Soft.red),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
            decoration: BoxDecoration(
              color: hasSelisih ? StitchTokens.stubRose : StitchTokens.surface,
              border: Border(top: BorderSide(color: hasSelisih ? const Color(0xFFFCE7F3) : StitchTokens.surfaceSubtle)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (!buta)
                  InkWell(
                    onTap: () {
                      _syncControllers(p.stockQty);
                      widget.onSimpan(p.stockQty);
                    },
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: klop ? StitchTokens.successContainer : Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: klop ? const Color(0xFFBBF7D0) : (hasSelisih ? const Color(0xFFFCA5A5) : GK.line),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: klop ? StitchTokens.successDeep : (hasSelisih ? StitchTokens.primary : GK.ink),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Sesuai Sistem',
                            style: TextStyle(
                              fontFamily: GK.font,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: klop ? StitchTokens.successDeep : (hasSelisih ? StitchTokens.primary : GK.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  InkWell(
                    onTap: () => _editManual(context),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: StitchTokens.surfaceSubtle,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: GK.line),
                      ),
                      child: Text('Ketik Hitungan', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink)),
                    ),
                  ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: hasSelisih ? StitchTokens.primary.withValues(alpha: 0.35) : GK.line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _StepperCircleBtn(
                        icon: Icons.remove_rounded,
                        onTap: () {
                          final next = (current - step).clamp(0, 1 << 30);
                          _syncControllers(next);
                          widget.onSimpan(next);
                        },
                      ),
                      InkWell(
                        onTap: () => _editManual(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          child: Text(
                            n == null ? 'Isi (${angka(p.stockQty)})' : '${angka(n)} ${p.unit}',
                            style: TextStyle(
                              fontFamily: GK.font,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: n == null ? GK.muted : (hasSelisih ? StitchTokens.primary : GK.ink),
                            ),
                          ),
                        ),
                      ),
                      _StepperCircleBtn(
                        icon: Icons.add_rounded,
                        onTap: () {
                          final base = n ?? p.stockQty;
                          final next = base + step;
                          _syncControllers(next);
                          widget.onSimpan(next);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepperCircleBtn extends StatelessWidget {
  const _StepperCircleBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 26,
        height: 26,
        decoration: const BoxDecoration(
          color: StitchTokens.surfaceSubtle,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 15, color: StitchTokens.obsidian),
      ),
    );
  }
}

// ───────────────────────── Master List ─────────────────────────

class MasterListScreen extends StatelessWidget {
  const MasterListScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final boms = gk.db.store.productBoms.values.toList();
        final produk = gk.repo.getAllProducts();
        final grup = <String, List<ProductEntity>>{};
        for (final p in produk) {
          grup.putIfAbsent(_StokScreenState._grup(p), () => []).add(p);
        }
        return GkPage(
          title: 'Master List',
          subtitle: 'Kategori & HPP standar per produk',
          back: true,
          actions: [GkIconButton(icon: Icons.calculate_outlined, label: 'HPP per customer', onTap: () => bukaRute(context, 'hpp_customer'))],
          children: [
            const StitchSectionHeader('HPP standar (BOM)', trailing: OwnerTag()),
            if (boms.isEmpty) const StitchInfoBanner(text: 'Belum ada HPP standar. Tambah lewat tombol HPP di atas.'),
            for (final b in boms) ...[
              StitchCard(
                onTap: () => bukaRute(context, 'produk:${b.kodeBarang}'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(gk.db.store.products[b.kodeBarang]?.namaBarang ?? b.kodeBarang, style: TextStyle(fontFamily: GK.font, fontWeight: FontWeight.w800, fontSize: 14.5))),
                    const Pill('per pcs', soft: Soft.gray),
                  ]),
                  Padding(padding: const EdgeInsets.only(top: 10, bottom: 2), child: gkDivider),
                  KV('Cup', rp(b.modalCup)),
                  if (b.modalTutup > 0) KV('Tutup', rp(b.modalTutup)),
                  if (b.modalSablon > 0) KV('Sablon', rp(b.modalSablon)),
                  if (b.feeMarketing > 0) KV('Fee marketing', rp(b.feeMarketing)),
                  if (b.ongkirEst > 0) KV('Ongkir', rp(b.ongkirEst)),
                  if (b.diskon > 0) KV('Diskon', rp(b.diskon)),
                  KV('HPP standar', rp(b.totalHpp), strong: true),
                ]),
              ),
              const SizedBox(height: 10),
            ],
            const StitchSectionHeader('Kategori'),
            StitchCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(children: [
                for (final (i, e) in grup.entries.indexed) ...[
                  if (i > 0) Divider(height: 1, color: GK.line),
                  GkTile(
                    leading: const IconBox(Icons.category_outlined, soft: Soft.sky),
                    title: e.key,
                    sub: e.value.map((p) => p.ukuran).where((u) => u.isNotEmpty && u != '-').toSet().take(5).join(' · '),
                    trailing: Pill('${e.value.length} SKU', soft: Soft.gray),
                  ),
                ],
              ]),
            ),
          ],
        );
      });
}

/// Chip nilai yang sudah pernah dipakai di master barang; ketuk untuk mengisi kolom.
/// Barang yang datanya belum lengkap, dikelompokkan per kolom; ketuk untuk langsung mengisi.
class KelengkapanBarangScreen extends StatelessWidget {
  const KelengkapanBarangScreen({super.key});

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final m = gk.repo.kelengkapanBarang();
        final total = {for (final l in m.values) ...l.map((p) => p.kodeBarang)}.length;
        return GkPage(
          title: 'Kelengkapan data barang',
          subtitle: total == 0 ? 'Semua lengkap' : '$total barang perlu dilengkapi',
          back: true,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: total == 0 ? StitchTokens.successContainer : StitchTokens.warningContainer,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: total == 0 ? const Color(0xFFBBF7D0) : const Color(0xFFFDE68A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          total == 0 ? 'Data & Pasangan SKU 100% Siap' : 'Kelengkapan & Validasi Pasangan SKU',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: GK.font,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: total == 0 ? StitchTokens.successDeep : StitchTokens.warningInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Pill(total == 0 ? 'Presisi' : '$total Perlu Isi', soft: total == 0 ? Soft.ok : Soft.amber),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: GK.line),
                    ),
                    child: Builder(builder: (_) {
                      final prods = gk.repo.getAllProducts();
                      final body = prods.where((p) => p.kategori.toUpperCase() != 'TUTUP' && p.diameterAtas > 0).firstOrNull;
                      final lid = prods.where((p) => p.kategori.toUpperCase() == 'TUTUP' && p.diameterAtas > 0).firstOrNull;
                      final dCup = body?.diameterAtas ?? 92.5;
                      final dLid = lid?.diameterAtas ?? dCup;
                      return Column(
                        children: [
                          Text(
                            lid != null ? 'Lid Ø ${desimal(dLid)} mm  ↔  Cup Ø ${desimal(dCup)} mm' : 'Standar Presisi Bibir Cup & Lid (${m.length} Kategori)',
                            style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Toleransi selisih diameter ≤ 0,2 mm untuk segel tutup rapat & akurasi volumetrik.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: GK.muted),
                          ),
                        ],
                      );
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const StitchInfoBanner(
              text: 'Data yang kosong membuat HPP, saran restock, cek area cetak, berat kirim, dan spesifikasi di web memakai angka bawaan. '
                  'Barang dikelompokkan per model (beda warna saja): isi sekali untuk semua SKU-nya.',
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: GkButton('Isi banyak lewat Excel', icon: Icons.table_chart_outlined, kind: BtnKind.tonal, small: true, onTap: () => kelolaKemasanSheet(context)),
            ),
            if (m.isEmpty) const Padding(padding: EdgeInsets.only(top: 10), child: StitchInfoBanner(text: 'Semua data barang sudah lengkap.', icon: Icons.check_circle_outline_rounded)),
            for (final e in m.entries) ...() {
              final grup = <String, List<ProductEntity>>{};
              for (final p in e.value) {
                grup.putIfAbsent(gk.repo.kunciModel(p), () => []).add(p);
              }
              return [
                StitchSectionHeader('${e.key} (${e.value.length})'),
                GkList(children: [
                  for (final g in grup.values.take(30))
                    if (g.length == 1)
                      GkTile(
                        title: g.first.namaBarang,
                        sub: g.first.kodeBarang,
                        trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                        onTap: () => go(context, ProdukFormScreen(produk: g.first)),
                      )
                    else
                      GkTile(
                        leading: const IconBox(Icons.copy_all_rounded, soft: Soft.sky),
                        title: _namaModel(g.first),
                        sub: '${g.length} SKU · ${g.take(3).map((p) => _labelVarian(p, g)).join(', ')}${g.length > 3 ? ', …' : ''}',
                        trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                        onTap: () => isiModelSheet(context, [g.first, ...gk.repo.skuSejenis(g.first)]),
                      ),
                ]),
              ];
            }(),
          ],
        );
      });
}

/// Warna sebagai pembeda varian; kode SKU bila warna kosong atau sama dengan varian lain.
String _labelVarian(ProductEntity p, List<ProductEntity> grup) =>
    p.warna.isEmpty || grup.where((x) => x.warna == p.warna).length > 1 ? p.kodeBarang : p.warna;

String _namaModel(ProductEntity p) {
  final n = [p.ukuran, p.material, p.bottomType].where((x) => x.trim().isNotEmpty).join(' ');
  return n.isEmpty ? p.namaBarang : '${p.kategori.isEmpty ? '' : '${p.kategori} '}$n';
}

/// Isi kemasan, gramatur, dan spesifikasi sekali untuk semua SKU satu model.
Future<void> isiModelSheet(BuildContext context, List<ProductEntity> grup) async {
  double ada(double Function(ProductEntity) f) => grup.map(f).firstWhere((v) => v > 0, orElse: () => 0);
  String isi(double v) => v > 0 ? desimal(v) : '';
  double d(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;
  final gr = TextEditingController(text: isi(ada((p) => p.beratPerPcs)));
  final dA = TextEditingController(text: isi(ada((p) => p.diameterAtas)));
  final dB = TextEditingController(text: isi(ada((p) => p.diameterBawah)));
  final t = TextEditingController(text: isi(ada((p) => p.tinggiCup)));
  var kemasanId = grup.map((p) => p.kemasanId ?? '').firstWhere((v) => v.isNotEmpty, orElse: () => '');
  final ok = await showGkSheet<bool>(
    context,
    title: _namaModel(grup.first),
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final daftar = gk.repo.kemasan();
      final km = daftar.where((k) => k.id == kemasanId).firstOrNull;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Berlaku untuk ${grup.length} SKU: ${grup.map((p) => _labelVarian(p, grup)).join(', ')}', style: tSmall),
        gap10,
        Text('Kemasan (dus)', style: tB),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final k in daftar) ChoiceTag(k.nama, selected: k.id == kemasanId, onTap: () => set(() => kemasanId = k.id)),
          ChoiceTag('+ Kemasan', selected: false, onTap: () async {
            await kelolaKemasanSheet(ctx);
            set(() {});
          }),
        ]),
        gap10,
        GkField(label: 'Gramatur / berat per pcs (gram)', controller: gr, keyboard: TextInputType.number, onChanged: (_) => set(() {})),
        if (km != null) ...[gap10, ...ringkasKemasan(km, d(gr))],
        gap10,
        Row(children: [
          Expanded(child: GkField(label: 'Ø atas (mm)', controller: dA, keyboard: TextInputType.number)),
          const SizedBox(width: 8),
          Expanded(child: GkField(label: 'Ø bawah (mm)', controller: dB, keyboard: TextInputType.number)),
          const SizedBox(width: 8),
          Expanded(child: GkField(label: 'Tinggi (mm)', controller: t, keyboard: TextInputType.number)),
        ]),
        const SizedBox(height: 16),
        GkButton('Simpan ke ${grup.length} SKU', icon: Icons.done_all_rounded, wide: true, onTap: () => Navigator.pop(ctx, true)),
      ]);
    }),
  );
  if (ok != true || !context.mounted) return;
  await gk.act(
      context,
      (r) => r.isiSpesifikasiModel(grup.map((p) => p.kodeBarang).toList(),
          kemasanId: kemasanId, gram: d(gr), dAtas: d(dA), dBawah: d(dB), tinggi: d(t)),
      done: '${grup.length} SKU diperbarui');
}
