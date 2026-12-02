// Restock (artboard E-Restock, E-POBaru, E-BandingHarga, E-PODetail, E-TerimaBarang, E-Faktur).
// Alur terima barang sama dengan RestockScreen.kt: barang masuk (Ref nomor PO, ongkir dibagi ke modal),
// hutang "Menunggu Faktur" (tempo) atau kas keluar (tunai), ongkir pabrik kas keluar terpisah, PO jadi Diterima.
import 'hpp.dart' show pilihDariDaftar;
import '../../core/template_chat.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/helpers.dart' show Formatters;
import '../../core/indopack_repository.dart';
import '../../core/payment_methods.dart';
import '../../core/pembelian.dart';
import '../../core/selisih_faktur.dart' show BarisFaktur;
import '../../core/pdf_service.dart';
import '../app.dart';
import '../bukti.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../ocr.dart';
import '../widgets.dart';
import '../widgets/indopack_bento_kit.dart';
import 'order_sheets.dart' show pilihTanggal;

SupplierEntity? _supplier(String idAtauNama) =>
    gk.db.store.suppliers[idAtauNama] ?? gk.db.store.suppliers.values.where((s) => s.nama == idAtauNama).firstOrNull;

String _namaSupplier(PurchaseOrderEntity po) => _supplier(po.supplierId)?.nama ?? po.supplierId;

HutangPiutangEntity? _hutangPo(PurchaseOrderEntity po) =>
    gk.db.store.hutangPiutangs.values.where((h) => h.poId == po.id && h.tipe == 'HUTANG').firstOrNull;

/// Tahap PO: 1 Dibuat, 2 Deal supplier (PO dikirim), 3 Diterima menunggu faktur, 4 Faktur lengkap.
int _tahapPo(PurchaseOrderEntity po) {
  if (po.status == 'Diterima') {
    final h = _hutangPo(po);
    return h != null && h.statusFaktur == 'MENUNGGU' ? 3 : 4;
  }
  if (po.status == 'Dikirim Supplier') return 2;
  return 1;
}

(String, Soft) _labelPo(PurchaseOrderEntity po) => switch (po.status) {
      'Batal' => ('Batal', Soft.gray),
      'Diterima' => _tahapPo(po) == 3 ? ('Menunggu faktur', Soft.amber) : ('Selesai', Soft.ok),
      // Owner 2026-11-09: PO dikirim lewat WA = sudah deal dengan supplier.
      'Dikirim Supplier' => ('Deal supplier', Soft.sky),
      _ => ('Dibuat', Soft.gray),
    };

Future<void> kirimPoWa(BuildContext context, PurchaseOrderEntity po) async {
  final s = _supplier(po.supplierId);
  final items = gk.db.store.purchaseOrderItems.values.where((i) => i.poId == po.id).toList();
  final teks = gk.repo.chat('po', {
    'nama': s?.pic ?? s?.nama ?? '',
    'nomor': po.nomorPO,
    'rincian': items.map((i) => '- ${i.namaBarang}: ${angka(i.qty)} pcs @ ${rp(i.hargaSatuan)}').join('\n'),
    'total': rp(po.totalHarga),
    'tanggal': (po.estimasiTerima ?? '').isEmpty ? null : tglDari(normalTanggal(po.estimasiTerima!)),
  });
  final bytes = await PdfService.generatePurchaseOrderPdfBytes(
    po: po,
    items: items,
    supplier: s,
    profile: gk.db.store.companyProfile,
  );
  final safeNomor = po.nomorPO.replaceAll('/', '_').replaceAll('\\', '_');
  final filename = 'PO_$safeNomor.pdf';
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, name: filename, mimeType: 'application/pdf')],
    fileNameOverrides: [filename],
    text: teks,
  ));
  if (!context.mounted) return;
  if (po.status == 'Dipesan') {
    await gk.act(context, (r) async {
      gk.db.store.purchaseOrders[po.id] = po.copyWith(status: 'Dikirim Supplier');
      return true;
    }, done: 'PO dikirim ke supplier (deal)');
  }
}

// ───────────────────────── Daftar PO ─────────────────────────

enum _FilterPo { aktif, dikirim, faktur, selesai }

class RestockScreen extends StatefulWidget {
  const RestockScreen({super.key});

  @override
  State<RestockScreen> createState() => _RestockScreenState();
}

class _RestockScreenState extends State<RestockScreen> {
  var _f = _FilterPo.aktif;

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.purchaseOrders.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        bool cocok(PurchaseOrderEntity p, _FilterPo f) => switch (f) {
              _FilterPo.aktif => p.status != 'Batal' && _tahapPo(p) < 4,
              _FilterPo.dikirim => p.status == 'Dikirim Supplier',
              _FilterPo.faktur => _tahapPo(p) == 3,
              _FilterPo.selesai => _tahapPo(p) == 4 || p.status == 'Batal',
            };
        final list = semua.where((p) => cocok(p, _f)).toList();
        final menungguFaktur = semua.where((p) => cocok(p, _FilterPo.faktur)).length;
        return GkPage(
          title: 'Restock',
          subtitle: 'Purchase order ke supplier',
          back: true,
          actions: [
            GkIconButton(icon: Icons.document_scanner_rounded, label: 'Scan Surat Jalan (AI)', onTap: () => _scanSuratJalanAi(context)),
            GkIconButton(icon: Icons.storefront_outlined, label: 'Supplier', onTap: () => bukaRute(context, 'suppliers')),
          ],
          bottom: StickyBar(children: [GkButton('PO baru', icon: Icons.add_rounded, wide: true, onTap: () => go(context, const POBaruScreen()))]),
          children: [
            IndoPackHeroCutoutCard(
              title: 'Pengadaan & PO Supplier',
              heroValue: '${semua.where((p) => cocok(p, _FilterPo.aktif)).length} PO Aktif',
              subtitle: '$menungguFaktur menunggu faktur · ${semua.where((p) => cocok(p, _FilterPo.selesai)).length} selesai',
              trendLabel: menungguFaktur > 0 ? '$menungguFaktur Faktur' : 'Terkendali',
              metrics: [
                (label: 'Aktif', value: '${semua.where((p) => cocok(p, _FilterPo.aktif)).length}'),
                (label: 'Deal', value: '${semua.where((p) => cocok(p, _FilterPo.dikirim)).length}'),
                (label: 'Selesai', value: '${semua.where((p) => cocok(p, _FilterPo.selesai)).length}'),
              ],
            ),
            gap14,
            FilterChips<_FilterPo>(
              items: [
                for (final (f, l) in const [(_FilterPo.aktif, 'Aktif'), (_FilterPo.dikirim, 'Deal supplier'), (_FilterPo.faktur, 'Menunggu faktur'), (_FilterPo.selesai, 'Selesai')])
                  (f, l, semua.where((p) => cocok(p, f)).length),
              ],
              value: _f,
              onChanged: (f) => setState(() => _f = f),
            ),
            if (menungguFaktur > 0) ...[
              gap14,
              GkBanner(
                icon: Icons.receipt_outlined,
                text: '$menungguFaktur PO sudah diterima, faktur belum datang · hutang dicatat "Menunggu Faktur"',
                onTap: () => setState(() => _f = _FilterPo.faktur),
              ),
            ],
            gap14,
            if (list.isEmpty)
              const EmptyState(icon: Icons.shopping_cart_outlined, title: 'Belum ada PO', message: 'Buat PO dari saran restock atau tombol PO baru.'),
            for (final po in list) ...[_KartuPo(po), const SizedBox(height: 12)],
          ],
        );
      });

  Future<void> _scanSuratJalanAi(BuildContext context) async {
    String? localPath;
    final uploadedUrl = await ambilFotoBukti(
      context,
      judul: 'Scan Surat Jalan Supplier (AI)',
      onFotoLokal: (lp) => localPath = lp,
    );
    if (uploadedUrl == null || !context.mounted) return;

    final rawText = localPath != null ? await ekstrakTeksDokumen(localPath!) : null;

    if (rawText != null && rawText.isNotEmpty) {
      final activePos = gk.db.store.purchaseOrders.values.where((p) => p.status != 'Batal' && p.status != 'Diterima').toList();
      final itemsByPo = <String, List<PurchaseOrderItemEntity>>{};
      for (final it in gk.db.store.purchaseOrderItems.values) {
        (itemsByPo[it.poId] ??= []).add(it);
      }

      final matchedPo = cariPoDariTeksSuratJalan(
        rawText,
        activePos,
        suppliers: gk.db.store.suppliers,
        itemsByPo: itemsByPo,
      );

      if (matchedPo != null && context.mounted) {
        toast(context, 'Cocok dengan PO: ${matchedPo.nomorPO} (${_namaSupplier(matchedPo)})');
        await go(context, TerimaBarangScreen(poId: matchedPo.id, fotoAwal: uploadedUrl));
        return;
      }

      final matchSj = RegExp(r'(?:NO|NOMOR|SJ)[\s.:/-]*([A-Z0-9/-]{4,})', caseSensitive: false).firstMatch(rawText);
      final noSj = matchSj?.group(1);

      String? detectedSupplier;
      for (final s in gk.db.store.suppliers.values.where((s) => !s.isMarketing)) {
        if (s.nama.length >= 3 && rawText.toUpperCase().contains(s.nama.toUpperCase())) {
          detectedSupplier = s.nama;
          break;
        }
      }

      if (context.mounted) {
        toast(context, 'Tidak ada PO aktif cocok. Mengalihkan ke Barang Masuk...');
        await go(context, BarangMasukScreen(fotoAwal: uploadedUrl, supplierAwal: detectedSupplier, refAwal: noSj));
        return;
      }
    }

    if (context.mounted) {
      await go(context, BarangMasukScreen(fotoAwal: uploadedUrl));
    }
  }
}

class _KartuPo extends StatelessWidget {
  const _KartuPo(this.po);
  final PurchaseOrderEntity po;

  @override
  Widget build(BuildContext context) {
    final items = gk.db.store.purchaseOrderItems.values.where((i) => i.poId == po.id).toList();
    final (label, soft) = _labelPo(po);
    final t = _tahapPo(po);
    return Opacity(
      opacity: po.status == 'Batal' ? 0.6 : 1,
      child: GkCard(
        leaf: true,
        onTap: () => bukaRute(context, 'po:${po.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: DocNumber(po.nomorPO)), Pill(label, soft: soft)]),
          const SizedBox(height: 6),
          Text(_namaSupplier(po), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          Text(items.map((i) => '${i.namaBarang} ${angka(i.qty)}').join(' · '), style: tMuted, maxLines: 2, overflow: TextOverflow.ellipsis),
          if (po.status != 'Batal') ...[
            const SizedBox(height: 14),
            StageTrack(labels: const ['Dibuat', 'Deal', 'Diterima', 'Faktur'], done: t),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text(rp(po.totalHarga), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            if (po.status == 'Dipesan')
              GkButton('Kirim via WA', kind: BtnKind.tonal, small: true, icon: Icons.chat_outlined, onTap: () => kirimPoWa(context, po))
            else if (po.status == 'Dikirim Supplier')
              GkButton('Terima', kind: BtnKind.ok, small: true, icon: Icons.inventory_rounded, onTap: () => go(context, TerimaBarangScreen(poId: po.id)))
            else if (t == 3)
              GkButton('Faktur', kind: BtnKind.tonal, small: true, onTap: () => fakturSheet(context, po))
            else if ((po.diterimaTanggal ?? '').isNotEmpty)
              Text('diterima ${tglDari(normalTanggal(po.diterimaTanggal!.split(' ').first))}', style: tSmall),
          ]),
        ]),
      ),
    );
  }
}

// ───────────────────────── PO baru ─────────────────────────

class _BarisPo {
  _BarisPo(this.p, this.qty, this.harga);
  final ProductEntity p;
  int qty;
  double harga;
}

class POBaruScreen extends StatefulWidget {
  const POBaruScreen({super.key, this.supplierId});
  final String? supplierId;

  @override
  State<POBaruScreen> createState() => _POBaruScreenState();
}

class _POBaruScreenState extends State<POBaruScreen> {
  SupplierEntity? _sup;
  final List<_BarisPo> _baris = [];
  DateTime? _datang;
  double? _lead;
  bool _dariSaran = false, _busy = false;
  String _nomor = '';

  @override
  void initState() {
    super.initState();
    gk.repo.generateNextPONumber().then((n) => mounted ? setState(() => _nomor = n) : null);
    final sup = widget.supplierId == null ? null : gk.db.store.suppliers[widget.supplierId];
    if (sup != null) _pakaiSupplier(sup);
    _isiSaran();
  }

  void _pakaiSupplier(SupplierEntity s) {
    setState(() {
      _sup = s;
      // Lead time nyata dari PO yang sudah diterima; belum ada riwayat: janji di penawaran; tidak ada: 3 hari.
      _lead = gk.repo.leadTimeSupplier()[s.nama] ?? gk.repo.leadTimePenawaran(s.nama, kodeBarangs: _baris.map((b) => b.p.kodeBarang));
      _datang = DateTime.now().add(Duration(days: _lead?.ceil() ?? 3));
    });
  }

  Future<void> _isiSaran() async {
    final saran = await gk.repo.saranRestock();
    if (!mounted || saran.isEmpty || _baris.isNotEmpty) return;
    // Ambil saran untuk supplier termurah yang paling banyak muncul.
    final sup = widget.supplierId == null ? saran.first.supplier : gk.db.store.suppliers[widget.supplierId]?.nama;
    final pilih = saran.where((s) => sup == null || s.supplier == sup).toList();
    setState(() {
      for (final s in pilih) {
        final p = gk.db.store.products[s.kodeBarang];
        if (p != null) _baris.add(_BarisPo(p, s.qtySaran, s.hargaBeli > 0 ? s.hargaBeli : p.hargaBeli));
      }
      _dariSaran = _baris.isNotEmpty;
    });
    if (_sup == null && sup != null) {
      final s = _supplier(sup);
      if (s != null) _pakaiSupplier(s);
    }
  }

  double get _total => _baris.fold(0.0, (a, b) => a + b.qty * b.harga);

  Future<void> _simpan({required bool kirim}) async {
    final s = _sup;
    if (s == null) return toast(context, 'Pilih supplier dulu.');
    if (_baris.isEmpty) return toast(context, 'Tambah minimal 1 barang.');
    setState(() => _busy = true);
    final po = await gk.act<PurchaseOrderEntity>(context, (r) async {
      final now = DateTime.now();
      final id = 'PO-${now.millisecondsSinceEpoch}';
      final p = PurchaseOrderEntity(
        id: id,
        nomorPO: await r.ambilNomorPOResmi(),
        supplierId: s.id,
        tanggalPesan: Formatters.getCurrentDateStr(),
        estimasiTerima: _datang == null ? null : isoTgl(_datang!),
        status: 'Dipesan',
        totalHarga: _total,
        createdAt: now.millisecondsSinceEpoch,
      );
      await r.createPurchaseOrder(p, [
        for (var i = 0; i < _baris.length; i++)
          PurchaseOrderItemEntity(
            id: '$id-$i',
            poId: id,
            kodeBarang: _baris[i].p.kodeBarang,
            namaBarang: _baris[i].p.namaBarang,
            qty: _baris[i].qty,
            hargaSatuan: _baris[i].harga,
            subtotal: _baris[i].qty * _baris[i].harga,
          ),
      ]);
      return p;
    }, done: 'PO dibuat');
    if (!mounted) return;
    setState(() => _busy = false);
    if (po == null) return;
    if (kirim) await kirimPoWa(context, po);
    if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PODetailScreen(po.id)));
  }

  @override
  Widget build(BuildContext context) {
    final s = _sup;
    return GkPage(
      title: 'PO baru',
      subtitle: _nomor.isEmpty ? 'Draft' : 'Perkiraan nomor $_nomor',
      back: true,
      bottom: StickyBar(children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total PO', style: tSmall),
              Text(rp(_total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            ]),
          ),
          Pill('${angka(_baris.fold(0, (a, b) => a + b.qty))} pcs', soft: Soft.gray),
        ]),
        Row(children: [
          Expanded(flex: 10, child: GkButton('Simpan', kind: BtnKind.outline, onTap: _busy ? null : () => _simpan(kirim: false))),
          const SizedBox(width: 12),
          Expanded(flex: 14, child: GkButton('Kirim via WA', kind: BtnKind.ok, icon: Icons.chat_rounded, busy: _busy, onTap: () => _simpan(kirim: true))),
        ]),
      ]),
      children: [
        SectionHeader('Supplier', action: s == null ? null : 'Ganti', onAction: _pilihSupplier),
        GkCard(
          onTap: s == null ? _pilihSupplier : null,
          child: Row(children: [
            s == null ? const IconBox(Icons.storefront_rounded) : Monogram(s.nama, tone: Tone.sky),
            const SizedBox(width: 12),
            Expanded(
              child: s == null
                  ? Text('Pilih supplier', style: tB)
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.nama, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text([if ((s.pic ?? '').isNotEmpty) s.pic!, s.terminHari > 0 ? 'tempo ${s.terminHari} hari' : 'tunai'].join(' · '), style: tMuted),
                    ]),
            ),
          ]),
        ),
        const SectionHeader('Barang'),
        if (_dariSaran) ...[
          const GkBanner(icon: Icons.auto_awesome_rounded, soft: Soft.ok, text: 'Diisi dari saran restock (stok min/maks + PO berjalan)'),
          gap10,
        ],
        for (final b in _baris) ...[_kartu(b), gap10],
        Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFA5A29C), width: 1.5)),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _tambahBarang,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(children: [
                Icon(Icons.add_circle_rounded, color: GK.red),
                SizedBox(width: 12),
                Text('Tambah barang', style: TextStyle(color: GK.red, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
        const SectionHeader('Pengiriman & bayar'),
        GkCard(
          child: Column(children: [
            GkTile(
              title: 'Perkiraan datang',
              sub: _sup == null
                  ? null
                  : _lead == null
                      ? 'Belum ada riwayat PO diterima, kira-kira 3 hari'
                      : 'Biasanya ${desimal(_lead!)} hari sejak pesan (riwayat PO)',
              trailing: Text(_datang == null ? 'Pilih' : tglHari(_datang!), style: tB),
              onTap: () async {
                final t = await pilihTanggal(context, isoTgl(_datang ?? DateTime.now()));
                if (t != null) setState(() => _datang = parseTgl(t));
              },
            ),
            if (s != null) KV('Termin', s.terminHari > 0 ? 'Tempo ${s.terminHari} hari setelah faktur' : 'Tunai'),
            if ((s?.rekening ?? '').isNotEmpty) KV('Rekening supplier', s!.rekening!),
            const SizedBox(height: 6),
            const Note('Ongkir pabrik diisi saat barang diterima (dibagi ke modal per pcs).'),
          ]),
        ),
      ],
    );
  }

  Widget _kartu(_BarisPo b) {
    final tersedia = b.p.stockQty;
    return GkCard(
      leaf: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.p.namaBarang, style: tB),
              Text('Stok ${angka(tersedia)} · min ${angka(b.p.reorderPoint)}${b.p.stokMaks > 0 ? ' · maks ${angka(b.p.stokMaks)}' : ''}', style: tSmall),
            ]),
          ),
          if (tersedia <= 0) const Pill('Habis', soft: Soft.red) else if (tersedia < b.p.reorderPoint) const Pill('Menipis', soft: Soft.amber),
          GkIconButton(icon: Icons.close_rounded, label: 'Hapus', onTap: () => setState(() => _baris.remove(b))),
        ]),
        gap10,
        Two(
          GkCounter(label: 'Qty (pcs)', value: b.qty, step: b.p.uomDusToPcs > 0 ? b.p.uomDusToPcs : 1000, format: angka, onChanged: (v) => setState(() => b.qty = v)),
          GkCounter(label: 'Harga / pcs', value: b.harga.round(), step: 5, white: true, format: angka, onChanged: (v) => setState(() => b.harga = v.toDouble())),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: GkButton('Bandingkan harga', kind: BtnKind.text, icon: Icons.compare_arrows_rounded, onTap: () => _banding(b)),
        ),
      ]),
    );
  }

  Future<void> _banding(_BarisPo b) async {
    final list = await gk.repo.bandingHargaSupplier(b.p.kodeBarang);
    if (!mounted) return;
    final pilih = await showGkSheet<HargaSupplierBarang>(
      context,
      title: 'Bandingkan harga',
      trailing: Text(b.p.namaBarang, style: tSmall),
      builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (list.isEmpty) Text('Belum ada riwayat pembelian barang ini.', style: tMuted),
        for (var i = 0; i < list.length; i++) ...[
          GkCard(
            leaf: true,
            onTap: () => Navigator.pop(context, list[i]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(list[i].supplier, style: tB)),
                if (i == 0) const Pill('Terbaik') else Pill('+${desimal(list[i].hargaBersih / list[0].hargaBersih * 100 - 100)}%', soft: Soft.gray),
              ]),
              gap10,
              Row(children: [
                Expanded(child: _Kecil(list[i].diskonPersen > 0 ? 'Harga (-${desimal(list[i].diskonPersen)}%)' : 'Harga', rp(list[i].hargaBeli))),
                Expanded(child: _Kecil('Harga bersih', rp(list[i].hargaBersih))),
                Expanded(child: _Kecil('+ ongkir', rp(list[i].ongkirPerPcs))),
                Expanded(child: _Kecil('Reject QC', list[i].rejectPersen == null ? '—' : '${desimal(list[i].rejectPersen!)}%')),
              ]),
              const SizedBox(height: 6),
              Text('Harga bersih ${rp(list[i].hargaBersih)} / pcs bagus', style: tB),
              Text(list[i].penawaranSampai != null ? 'Penawaran berlaku s/d ${tglDari(list[i].penawaranSampai!)}' : 'Terakhir ${tglDari(normalTanggal(list[i].tanggal))}', style: tSmall),
            ]),
          ),
          gap10,
        ],
        const Note('Urut dari harga bersih: harga setelah diskon + ongkir, dikoreksi reject QC supplier itu saat barang diterima. Ketuk supplier untuk pakai harganya.'),
      ]),
    );
    if (pilih != null && mounted) {
      setState(() => b.harga = pilih.hargaBeli * (1 - pilih.diskonPersen / 100));
      final s = _supplier(pilih.supplier);
      if (s != null) _pakaiSupplier(s);
    }
  }

  Future<void> _pilihSupplier() async {
    final list = gk.db.store.suppliers.values.where((s) => !s.isMarketing && s.tarifSablonPerPcs <= 0).toList()..sort((a, b) => a.nama.compareTo(b.nama));
    final s = await showGkSheet<SupplierEntity>(
      context,
      title: 'Pilih supplier',
      builder: (context) => Column(children: [
        if (list.isEmpty) Padding(padding: EdgeInsets.all(12), child: Text('Belum ada supplier.', style: tMuted)),
        if (list.isNotEmpty)
          GkList(children: [
            for (final x in list)
              GkTile(
                leading: Monogram(x.nama, tone: Tone.sky, small: true),
                title: x.nama,
                sub: [x.terminHari > 0 ? 'Tempo ${x.terminHari} hari' : 'Tunai', gk.repo.skorSupplier(x).ringkas].where((t) => t.isNotEmpty).join(' · '),
                onTap: () => Navigator.pop(context, x),
              ),
          ]),
        gap10,
        GkButton('Supplier baru', kind: BtnKind.outline, icon: Icons.add_business_rounded, wide: true, onTap: () {
          Navigator.pop(context);
          bukaRute(context, 'supplier_baru');
        }),
      ]),
    );
    if (s != null) _pakaiSupplier(s);
  }

  Future<void> _tambahBarang() async {
    var q = '';
    final p = await showGkSheet<ProductEntity>(
      context,
      title: 'Tambah barang',
      builder: (context) => StatefulBuilder(builder: (context, set) {
        final list = gk.repo.getAllProducts().where((x) => q.isEmpty || x.namaBarang.toLowerCase().contains(q.toLowerCase())).take(40).toList();
        return Column(children: [
          GkSearch(hint: 'Cari barang', onChanged: (v) => set(() => q = v)),
          gap10,
          GkList(children: [
            for (final x in list)
              GkTile(title: x.namaBarang, sub: 'Stok ${angka(x.stockQty)} · beli ${rp(x.hargaBeli)}', onTap: () => Navigator.pop(context, x)),
          ]),
        ]);
      }),
    );
    if (p == null) return;
    final qty = p.uomDusToPcs > 0 ? p.uomDusToPcs * 5 : 5000;
    // Harga dari penawaran supplier yang masih berlaku (Odoo: vendor pricelist), selain itu harga beli master.
    final pw = _sup == null ? null : gk.repo.penawaranBerlaku(_sup!.nama, p.kodeBarang, qty: qty);
    setState(() => _baris.add(_BarisPo(p, qty, pw?.hargaSetelahDiskon ?? p.hargaBeli)));
  }
}

class _Kecil extends StatelessWidget {
  const _Kecil(this.l, this.v);
  final String l, v;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l, style: TextStyle(fontSize: 11, color: GK.muted)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800)),
      ]);
}

// ───────────────────────── Detail PO ─────────────────────────

class PODetailScreen extends StatelessWidget {
  const PODetailScreen(this.poId, {super.key});
  final String poId;

  @override
  Widget build(BuildContext context) => LiveFuture<List<SelisihPembelian>>(
        load: () => gk.repo.cocokPembelian(),
        builder: (context, selisihSemua) {
          final po = gk.db.store.purchaseOrders[poId];
          if (po == null) {
            return const GkPage(title: 'PO', back: true, children: [EmptyState(icon: Icons.search_off_rounded, title: 'PO tidak ditemukan', message: 'Mungkin sudah dihapus.')]);
          }
          final s = _supplier(po.supplierId);
          final items = gk.db.store.purchaseOrderItems.values.where((i) => i.poId == po.id).toList();
          final masuk = gk.db.stockMovements.where((m) => m.tipe == 'MASUK' && (m.catatan ?? '').contains('Ref: ${po.nomorPO}')).toList();
          final hutang = _hutangPo(po);
          final selisih = selisihSemua.where((x) => x.poId == po.id).expand((x) => x.masalah).toList();
          final (label, soft) = _labelPo(po);
          final t = _tahapPo(po);
          return GkPage(
            title: po.nomorPO,
            docTitle: true,
            subtitle: 'Dibuat ${tglDari(normalTanggal(po.tanggalPesan))}',
            back: true,
            actions: [
              GkIconButton(icon: Icons.menu_book_outlined, label: 'Lihat jurnal', onTap: () => bukaRute(context, 'jurnal:${po.nomorPO}')),
              if (po.status == 'Dipesan' || po.status == 'Dikirim Supplier')
                PopupMenuButton<String>(
                  tooltip: 'Menu lainnya',
                  onSelected: (_) async {
                    final ok = await confirmDialog(context, title: 'Batalkan PO?', message: 'PO tidak bisa diterima lagi.', yes: 'Batalkan', danger: true);
                    if (ok && context.mounted) {
                      await gk.act(context, (r) async {
                        gk.db.store.purchaseOrders[po.id] = po.copyWith(status: 'Batal');
                        return true;
                      }, done: 'PO dibatalkan');
                    }
                  },
                  itemBuilder: (_) => [PopupMenuItem(value: 'batal', child: Text('Batalkan PO', style: TextStyle(color: GK.redDeep)))],
                ),
              if (po.status == 'Batal')
                GkIconButton(
                  icon: Icons.delete_outline_rounded,
                  label: 'Hapus PO',
                  onTap: () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Hapus PO dibatalkan?',
                      message: 'PO ${po.nomorPO} akan dihapus permanen dari daftar.',
                      yes: 'Hapus',
                      danger: true,
                    );
                    if (ok && context.mounted) {
                      await gk.act(context, (r) async {
                        final items = gk.db.store.purchaseOrderItems.values.where((i) => i.poId == po.id).toList();
                        for (final i in items) {
                          gk.db.store.purchaseOrderItems.remove(i.id);
                        }
                        gk.db.store.purchaseOrders.remove(po.id);
                        return true;
                      }, done: 'PO berhasil dihapus');
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                ),
            ],
            bottom: po.status == 'Batal'
                ? StickyBar(children: [
                    GkButton(
                      'Hapus PO dibatalkan',
                      kind: BtnKind.outline,
                      icon: Icons.delete_outline_rounded,
                      
                      wide: true,
                      onTap: () async {
                        final ok = await confirmDialog(
                          context,
                          title: 'Hapus PO dibatalkan?',
                          message: 'PO ${po.nomorPO} akan dihapus permanen dari daftar.',
                          yes: 'Hapus',
                          danger: true,
                        );
                        if (ok && context.mounted) {
                          await gk.act(context, (r) async {
                            final items = gk.db.store.purchaseOrderItems.values.where((i) => i.poId == po.id).toList();
                            for (final i in items) {
                              gk.db.store.purchaseOrderItems.remove(i.id);
                            }
                            gk.db.store.purchaseOrders.remove(po.id);
                            return true;
                          }, done: 'PO berhasil dihapus');
                          if (context.mounted) Navigator.pop(context);
                        }
                      },
                    ),
                  ])
                : switch (t) {
                    1 || 2 => StickyBar(children: [
                        GkButton('Terima barang', kind: BtnKind.ok, icon: Icons.inventory_rounded, wide: true, onTap: () => go(context, TerimaBarangScreen(poId: po.id))),
                      ]),
                    3 => StickyBar(children: [GkButton('Lengkapi faktur supplier', icon: Icons.receipt_rounded, wide: true, onTap: () => fakturSheet(context, po))]),
                    _ => null,
                  },
            children: [
              GkCard(
                leafL: true,
                tone: Tone.ink,
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_namaSupplier(po), style: const TextStyle(color: Color(0xFFD9D5CD), fontWeight: FontWeight.w600)),
                        Text([if ((s?.pic ?? '').isNotEmpty) s!.pic!, if (s != null) (s.terminHari > 0 ? 'tempo ${s.terminHari} hari' : 'tunai')].join(' · '),
                            style: const TextStyle(color: Color(0xFFD9D5CD), fontSize: 12)),
                      ]),
                    ),
                    Pill(label, soft: soft),
                  ]),
                  Text(rp(hutang?.nominal ?? po.totalHarga), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  if (t == 3) const Text('Hutang dicatat sementara dari harga terima', style: TextStyle(color: Color(0xFFD9D5CD), fontSize: 12)),
                ]),
              ),
              gap14,
              if (po.status != 'Batal')
                GkCard(padding: const EdgeInsets.fromLTRB(8, 16, 8, 14), child: StageTrack(labels: const ['Dibuat', 'Deal', 'Diterima', 'Faktur'], done: t)),
              if (po.status != 'Batal') ...[
                gap14,
                GkCard(
                  leaf: true,
                  // Teks dan tombol dipisah baris: di HP keduanya tidak muat bersebelahan.
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const IconBox(Icons.picture_as_pdf_rounded, soft: Soft.red, size: 36, tint: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Surat Pesanan (PO)', style: tB),
                          Text('Cetak atau bagikan dokumen resmi ke supplier', style: tSmall),
                        ]),
                      ),
                    ]),
                    gap10,
                    Row(children: [
                      Expanded(
                        child: GkButton('Cetak', kind: BtnKind.outline, small: true, wide: true, icon: Icons.print_outlined, onTap: () => PdfService.printPurchaseOrderPdf(
                          po: po,
                          items: items,
                          supplier: s,
                          profile: gk.repo.getCompanyProfile(),
                        )),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GkButton('Bagikan', kind: BtnKind.tonal, small: true, wide: true, icon: Icons.share_outlined, onTap: () => PdfService.sharePurchaseOrderPdf(
                          po: po,
                          items: items,
                          supplier: s,
                          profile: gk.repo.getCompanyProfile(),
                        )),
                      ),
                    ]),
                  ]),
                ),
              ],
              const SectionHeader('Barang'),
              GkCard(
                leaf: true,
                child: Column(children: [
                  for (final i in items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(i.namaBarang, style: tB),
                        const SizedBox(height: 6),
                        Row(children: [
                          Expanded(child: _Kecil('Dipesan', angka(i.qty))),
                          Expanded(child: _Kecil('Diterima', angka(masuk.where((m) => m.kodeBarang == i.kodeBarang).fold(0, (a, m) => a + m.qty)))),
                          Expanded(child: _Kecil('Harga', rp(i.hargaSatuan))),
                        ]),
                      ]),
                    ),
                ]),
              ),
              if (po.status == 'Diterima') ...[
                const SectionHeader('Cocokkan pembelian'),
                GkCard(
                  child: selisih.isEmpty
                      ? Row(children: [Icon(Icons.check_circle_rounded, color: GK.ok), SizedBox(width: 10), Expanded(child: Text('PO, barang diterima, dan faktur cocok.', style: tB))])
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final m in selisih) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Note(m, icon: Icons.error_outline_rounded))]),
                ),
              ],
              SectionHeader('Biaya & hutang', action: 'Lihat jurnal', onAction: () => bukaRute(context, 'jurnal:${po.nomorPO}')),
              GkCard(
                child: Column(children: [
                  KV('Ongkir pabrik', rp(po.ongkir)),
                  if (po.ongkir > 0 && masuk.isNotEmpty) KV('Dibagi ke modal', '${rp(po.ongkir / masuk.fold(0, (a, m) => a + m.qty))} / pcs'),
                  if (hutang == null)
                    KV('Hutang', po.status == 'Diterima' ? 'dibayar tunai' : 'Muncul saat barang diterima')
                  else ...[
                    KV('Hutang', hutang.status),
                    if ((hutang.nomorFaktur ?? '').isNotEmpty) KV('Faktur', hutang.nomorFaktur!),
                    KV('Jatuh tempo', (hutang.jatuhTempo ?? '').isEmpty ? '${s?.terminHari ?? 0} hari setelah faktur' : tglDari(normalTanggal(hutang.jatuhTempo!))),
                  ],
                ]),
              ),
              const SectionHeader('Riwayat'),
              RiwayatDokumen([po.id, po.nomorPO, if (hutang != null) hutang.id]),
            ],
          );
        },
      );
}

// ───────────────────────── Terima barang ─────────────────────────

class _BarisTerima {
  _BarisTerima(this.item, this.baik);
  final PurchaseOrderItemEntity item;
  int baik;
  int reject = 0;
  final alasan = <String>{};
  bool perbaruiPenawaran = false;
}

class TerimaBarangScreen extends StatefulWidget {
  const TerimaBarangScreen({super.key, this.poId, this.fotoAwal, this.noSjAwal});
  final String? poId;
  final String? fotoAwal;
  final String? noSjAwal;

  @override
  State<TerimaBarangScreen> createState() => _TerimaBarangScreenState();
}

class _TerimaBarangScreenState extends State<TerimaBarangScreen> {
  PurchaseOrderEntity? _po;
  final List<_BarisTerima> _baris = [];
  final _ongkir = TextEditingController();
  bool _tempo = true, _fakturIkut = false, _busy = false, _ongkirRataPerPcs = false;
  int _hariFaktur = 3;
  final _noFaktur = TextEditingController();
  final _ppn = TextEditingController();
  PaymentMethod? _rek = gk.rekening.utama;
  String? _foto;

  /// Faktur baru boleh difoto kalau memang sudah ada; selain itu yang datang hanya surat jalan.
  String get _namaFoto => !_tempo || _fakturIkut ? 'Foto faktur supplier' : 'Foto surat jalan';
  String get _tanggalFaktur => isoTgl(DateTime.now().add(Duration(days: _hariFaktur)));

  List<PurchaseOrderEntity> get _menunggu => gk.db.store.purchaseOrders.values.where((p) => p.status == 'Dipesan' || p.status == 'Dikirim Supplier').toList();

  @override
  void initState() {
    super.initState();
    if (widget.fotoAwal != null) _foto = widget.fotoAwal;
    if (widget.noSjAwal != null && widget.noSjAwal!.isNotEmpty) _noFaktur.text = widget.noSjAwal!;
    final po = widget.poId == null ? (_menunggu.isEmpty ? null : _menunggu.first) : gk.db.store.purchaseOrders[widget.poId];
    if (po != null) _pilih(po);
  }

  void _pilih(PurchaseOrderEntity po) {
    final s = _supplier(po.supplierId);
    setState(() {
      _po = po;
      _tempo = (s?.terminHari ?? 0) > 0;
      _baris
        ..clear()
        ..addAll(gk.db.store.purchaseOrderItems.values.where((i) => i.poId == po.id).map((i) => _BarisTerima(i, i.qty)));
    });
  }

  int get _totalBaik => _baris.fold(0, (a, b) => a + b.baik);
  double get _nilai => _baris.fold(0.0, (a, b) => a + b.baik * b.item.hargaSatuan);

  Future<void> _simpan() async {
    final po = _po;
    if (po == null || _totalBaik <= 0) return;
    if (_foto == null) return toast(context, '$_namaFoto wajib untuk validasi barang datang.');
    setState(() => _busy = true);
    final s = _supplier(po.supplierId);
    final nama = s?.nama ?? po.supplierId;
    final ongkir = parseAngka(_ongkir.text).toDouble();
    final ok = await gk.act(context, (r) async {
      await terimaPo(
        r,
        po: po,
        supplier: nama,
        baris: [
          for (final b in _baris.where((b) => b.baik > 0))
            BarisTerima(b.item, b.baik, reject: b.reject, alasanReject: b.alasan.toList(), perbaruiPenawaran: b.perbaruiPenawaran),
        ],
        ongkir: ongkir,
        ongkirRataPerPcs: _ongkirRataPerPcs,
        tempo: _tempo,
        nomorFaktur: _fakturIkut ? _noFaktur.text.trim() : null,
        perkiraanFaktur: _tempo && !_fakturIkut ? _tanggalFaktur : null,
        rekening: _rek,
        penerima: gk.namaPanggil,
        foto: _foto,
        ppn: parseAngka(_ppn.text).toDouble(),
      );
      return true;
    }, done: '+${angka(_totalBaik)} pcs masuk stok');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => PODetailScreen(po.id)));
  }

  @override
  Widget build(BuildContext context) {
    final po = _po;
    final menunggu = _menunggu;
    final totalDipesan = _baris.fold(0, (a, b) => a + b.item.qty);
    final totalMasuk = _totalBaik;
    final sisaMenunggu = (totalDipesan - totalMasuk).clamp(0, totalDipesan);
    final pct = totalDipesan > 0 ? (totalMasuk / totalDipesan).clamp(0.0, 1.0) : 0.0;
    final skuMasukCount = _baris.where((b) => b.baik > 0).length;
    final ongkirVal = parseAngka(_ongkir.text).toDouble();
    final ongkirPerPcs = totalMasuk > 0 ? (ongkirVal / totalMasuk) : 0.0;

    return GkPage(
      title: 'Terima Barang PO',
      subtitle: po == null ? 'Pilih PO yang datang' : '${po.nomorPO} · ${_namaSupplier(po)}',
      back: true,
      actions: [
        if (po != null) Pill('${_baris.length} Item SKU', soft: Soft.amber),
      ],
      bottom: po == null
          ? null
          : StickyBar(
              children: [
                GkButton(
                  'Simpan Penerimaan ($skuMasukCount SKU · ${angka(totalMasuk)} pcs)',
                  icon: Icons.done_all_rounded,
                  wide: true,
                  busy: _busy,
                  onTap: _totalBaik <= 0 ? null : _simpan,
                ),
              ],
            ),
      children: [
        if (menunggu.isEmpty && po == null)
          EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'Tidak ada PO yang ditunggu',
            message: 'Buat PO dulu, lalu terima barangnya di sini.',
            action: GkButton('PO baru', icon: Icons.add_rounded, onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const POBaruScreen()))),
          ),
        if (menunggu.length > 1 || (po != null && widget.poId == null)) ...[
          Text('PO yang ditunggu', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in menunggu) ChoiceTag('${p.nomorPO.split('/').skip(2).join('/')} · ${_namaSupplier(p)}', selected: p.id == po?.id, onTap: () => _pilih(p)),
          ]),
          gap14,
        ],
        if (po != null) ...[
          // Hero PO Progress Banner Card (Royal Cobalt Gradient + Progress Ring)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF00529C), Color(0xFF003875)],
              ),
              boxShadow: const [BoxShadow(color: Color(0x3800529C), blurRadius: 20, offset: Offset(0, 8))],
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
                          Text(
                            _tempo && !_fakturIkut ? 'Penerimaan Parsial / Blind QC' : 'Penerimaan Barang PO',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFDCEBFF)),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Status Penerimaan PO',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: pct,
                            strokeWidth: 4.5,
                            backgroundColor: const Color(0x38FFFFFF),
                            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF34D399)),
                          ),
                          Text(
                            '${(pct * 100).round()}%',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _heroStatTile('Total Dipesan', '${angka(totalDipesan)} pcs')),
                    const SizedBox(width: 8),
                    Expanded(child: _heroStatTile('Sudah Masuk', '${angka(totalMasuk)} pcs')),
                    const SizedBox(width: 8),
                    Expanded(child: _heroStatTile('Sisa Menunggu', '${angka(sisaMenunggu)} pcs')),
                  ],
                ),
              ],
            ),
          ),
          gap14,
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Daftar Barang PO (${_baris.length} SKU)', style: tB),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() {
                  for (final b in _baris) {
                    b.baik = b.item.qty;
                    b.reject = 0;
                  }
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: const Color(0xFFECFDF3), borderRadius: BorderRadius.circular(999)),
                  child: const Text('Isi Semua Sisa ✓', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF065F46))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        for (final (idx, b) in _baris.indexed) ...[_kartu(b, idx), const SizedBox(height: 12)],
        if (po != null) ...[
          // Document & Freight Allocation Bento Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: GK.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFD5DCE4)),
              boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 14, offset: Offset(0, 4))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Two(
                  GkField(label: _fakturIkut ? 'No. Faktur Supplier' : 'No. Surat Jalan Supplier', controller: _noFaktur, white: true),
                  GkField(label: 'Ongkir pabrik (dibagi ke modal per pcs)', controller: _ongkir, prefix: 'Rp ', keyboard: TextInputType.number, white: true, onChanged: (_) => setState(() {})),
                ),
                if (ongkirVal > 0 && skuMasukCount > 0) ...[
                  gap10,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: const Color(0xFFECFDF3), borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFF065F46)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Otomatis menambah modal FIFO +${rp(ongkirPerPcs.round())} / pcs ke $skuMasukCount SKU masuk',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF065F46)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                gap10,
                SwitchRow(title: 'Tempo (hutang)', sub: _tempo ? 'Hutang dicatat, faktur boleh menyusul' : 'Dibayar tunai/transfer sekarang', value: _tempo, onChanged: (v) => setState(() => _tempo = v)),
                if (_tempo) ...[
                  gkDivider,
                  SwitchRow(title: 'Faktur ikut datang?', sub: _fakturIkut ? 'Isi nomor faktur dan foto fakturnya' : 'Belum: hutang menunggu faktur', value: _fakturIkut, onChanged: (v) => setState(() => _fakturIkut = v)),
                  if (!_fakturIkut)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Two(
                        GkCounter(label: 'Faktur datang (hari lagi)', value: _hariFaktur, step: 1, min: 0, format: angka, onChanged: (v) => setState(() => _hariFaktur = v)),
                        Padding(
                          padding: const EdgeInsets.only(top: 20),
                          child: GkField(
                            key: ValueKey(_tanggalFaktur),
                            label: 'Perkiraan tanggal',
                            initial: tglDari(_tanggalFaktur),
                            readOnly: true,
                            onTap: () async {
                              final pilih = await pilihTanggal(context, _tanggalFaktur);
                              final d = pilih == null ? null : parseTgl(pilih);
                              if (d == null) return;
                              final n = DateTime.now();
                              final selisih = d.difference(DateTime(n.year, n.month, n.day)).inDays;
                              setState(() => _hariFaktur = selisih < 0 ? 0 : selisih);
                            },
                          ),
                        ),
                      ),
                    ),
                ],
                if (ongkirVal > 0) ...[
                  gkDivider,
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Alokasi ongkir ke modal:', style: TextStyle(fontSize: 12, color: GK.muted)),
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, children: [
                          ChoiceTag('Menurut nilai barang', selected: !_ongkirRataPerPcs, onTap: () => setState(() => _ongkirRataPerPcs = false)),
                          ChoiceTag('Rata per pcs', selected: _ongkirRataPerPcs, onTap: () => setState(() => _ongkirRataPerPcs = true)),
                        ]),
                      ],
                    ),
                  ),
                ],
                if (gk.db.store.companyProfile?.pkp ?? false) ...[
                  gkDivider,
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: GkField(label: 'PPN Masukan di faktur pajak supplier', controller: _ppn, prefix: 'Rp ', keyboard: TextInputType.number),
                  ),
                ],
                if (!_tempo || ongkirVal > 0) ...[
                  gkDivider,
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final m in gk.rekening.untuk('KELUAR')) ChoiceTag(m.nama, selected: _rek?.id == m.id, onTap: () => setState(() => _rek = m)),
                    ]),
                  ),
                ],
                gap10,
                if (_foto == null)
                  GkButton('$_namaFoto (wajib)', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, wide: true, onTap: () async {
                    final f = await ambilFotoBukti(context, judul: _namaFoto);
                    if (f != null) setState(() => _foto = f);
                  })
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: const Color(0xFFF3F5F8), borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.description_outlined, size: 18, color: Color(0xFF9B0B24)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_namaFoto, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              const Text('Terlampir · Terverifikasi ✓', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF065F46))),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.zoom_in_rounded, size: 18),
                          tooltip: 'Lihat foto',
                          onPressed: () => lihatFotoBukti(context, _foto!, judul: _namaFoto),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          tooltip: 'Ganti / Hapus',
                          onPressed: () => setState(() => _foto = null),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          gap10,
          GkBanner(icon: Icons.inventory_rounded, soft: Soft.ok, text: '+${angka(_totalBaik)} pcs ke stok sebagai batch ${tglPendek(DateTime.now())} · nilai ${rp(_nilai)}'),
        ],
      ],
    );
  }

  Widget _heroStatTile(String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: const Color(0x24FFFFFF), borderRadius: BorderRadius.circular(12)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: Color(0xFFDCEBFF))),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      );

  Widget _kartu(_BarisTerima b, int idx) {
    const alasan = ['Retak', 'Kotor', 'Ukuran beda', 'Penyok'];
    final s = _po == null ? null : _supplier(_po!.supplierId);
    final supplierNama = s?.nama ?? _po?.supplierId ?? '';
    final pw = supplierNama.isEmpty
        ? null
        : (gk.repo.penawaranBerlaku(supplierNama, b.item.kodeBarang, qty: b.item.qty) ??
            gk.repo.penawaranBerlaku(supplierNama, b.item.kodeBarang));
    final bedaHarga = pw != null && (pw.harga - b.item.hargaSatuan).abs() >= 0.01;
    final lengkap = b.baik >= b.item.qty && b.reject == 0;
    final headerColors = lengkap
        ? const [Color(0xFFD1FAE5), Color(0xFFECFDF3)]
        : (idx.isEven ? const [Color(0xFFFEF3C7), Color(0xFFFFFBEB)] : const [Color(0xFFDBEAFE), Color(0xFFEFF6FF)]);
    final iconColor = lengkap ? const Color(0xFF065F46) : (idx.isEven ? const Color(0xFF92400E) : const Color(0xFF2563EB));

    return Container(
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: lengkap ? const Color(0x4D0D8A4E) : const Color(0xFFD5DCE4)),
        boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 14, offset: Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: headerColors)),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: iconColor.withValues(alpha: 0.25)),
                  ),
                  child: Icon(lengkap ? Icons.check_circle_outline_rounded : Icons.inventory_2_outlined, size: 20, color: iconColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${idx + 1}. ${b.item.namaBarang}', style: tB),
                      Text('Sisa PO: ${angka(b.item.qty)} pcs', style: tSmall),
                    ],
                  ),
                ),
                if (b.reject > 0)
                  Pill('Reject ${angka(b.reject)}', soft: Soft.red)
                else if (lengkap)
                  const Pill('Sudah Lengkap ✓', soft: Soft.ok)
                else
                  Pill('+${angka(b.baik)} pcs', soft: Soft.ok),
              ],
            ),
          ),
          Container(
            color: const Color(0xFFF3F5F8),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                      onPressed: () => setState(() => b.baik = (b.baik - 100).clamp(0, b.item.qty * 2)),
                    ),
                    Expanded(
                      child: Center(child: Text('${angka(b.baik)} pcs', style: tB)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add_circle_outline_rounded),
                      onPressed: () => setState(() => b.baik += 100),
                    ),
                    const SizedBox(width: 6),
                    ChoiceTag('+1rb', kecil: true, selected: false, onTap: () => setState(() => b.baik += 1000)),
                    const SizedBox(width: 4),
                    ChoiceTag('Sisa', kecil: true, selected: b.baik == b.item.qty, onTap: () => setState(() => b.baik = b.item.qty)),
                  ],
                ),
                gap10,
                Two(
                  GkCounter(label: 'Diterima baik', value: b.baik, step: 100, format: angka, onChanged: (v) => setState(() => b.baik = v)),
                  GkCounter(label: 'Reject QC', value: b.reject, step: 10, white: true, hot: b.reject > 0, format: angka, onChanged: (v) => setState(() => b.reject = v)),
                ),
                if (b.reject > 0) ...[
                  gap10,
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDF2F4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0x269B0B24)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Rusak / Reject: ${angka(b.reject)} pcs', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF9B0B24))),
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final a in alasan) ChoiceTag(a, selected: b.alasan.contains(a), onTap: () => setState(() => b.alasan.contains(a) ? b.alasan.remove(a) : b.alasan.add(a))),
                        ]),
                      ],
                    ),
                  ),
                ],
                if (bedaHarga) ...[
                  gap10,
                  CheckRow(
                    title: 'Perbarui penawaran supplier ke harga ini?',
                    sub: 'Penawaran aktif ${rp(pw.harga)} → PO ${rp(b.item.hargaSatuan)}',
                    value: b.perbaruiPenawaran,
                    onChanged: (v) => setState(() => b.perbaruiPenawaran = v),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Faktur supplier ─────────────────────────

Future<void> fakturSheet(BuildContext context, PurchaseOrderEntity po) {
  final h = _hutangPo(po);
  if (h == null) {
    toast(context, 'Hutang PO ini belum ada (dibayar tunai saat terima).');
    return Future.value();
  }
  final nomor = TextEditingController(text: h.nomorFaktur ?? '');
  var tanggal = isoTgl(DateTime.now());
  // 3-way match: total di faktur dibanding PO dan barang yang diterima.
  final tagihan = TextEditingController(text: angka(h.nominal));
  final alasan = TextEditingController();
  final cocok = gk.repo.cocokPo(po);
  // Faktur per barang (audit P4): harga di faktur dan diskon tiap barang; awalnya harga PO.
  final hargaF = [for (final c in cocok) TextEditingController(text: angka(c.item.hargaSatuan.round()))];
  final diskonF = [for (final _ in cocok) TextEditingController(text: '0')];
  List<BarisFaktur> barisFaktur() => [
        for (final (i, c) in cocok.indexed)
          BarisFaktur(c.item.kodeBarang, parseAngka(hargaF[i].text).toDouble(), diskonPersen: (double.tryParse(diskonF[i].text.replaceAll(',', '.')) ?? 0).clamp(0, 100)),
      ];
  double selisihBaris() => [for (final (i, f) in barisFaktur().indexed) (f.hargaBersih - cocok[i].item.hargaSatuan) * cocok[i].diterima].fold(0.0, (a, b) => a + b);
  String? foto;
  return showGkSheet<void>(
    context,
    title: 'Faktur supplier',
    trailing: DocNumber(po.nomorPO),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final total = parseAngka(tagihan.text).toDouble();
      final selisih = total - h.nominal;
      final sama = selisih.abs() <= 1000;
      final lebih = selisih > 1000;
      final bisaSimpan = nomor.text.trim().isNotEmpty && (sama || alasan.text.trim().isNotEmpty) && (!lebih || gk.isOwner);
      final s = _supplier(po.supplierId);
      final tempo = DateTime.now().add(Duration(days: s?.terminHari ?? 0));
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (foto == null)
          GkButton('Foto faktur (lampiran)', kind: BtnKind.outline, icon: Icons.document_scanner_outlined, wide: true, onTap: () async {
            final f = await ambilFotoBukti(context, judul: 'Foto faktur supplier');
            if (f != null) set(() => foto = f);
          })
        else
          Row(
            children: [
              Expanded(
                child: GkButton('Lihat Foto Faktur', kind: BtnKind.tonal, icon: Icons.zoom_in_rounded, onTap: () => lihatFotoBukti(context, foto!, judul: 'Foto Faktur Supplier')),
              ),
              const SizedBox(width: 8),
              GkButton('Ganti', kind: BtnKind.outline, icon: Icons.document_scanner_outlined, onTap: () async {
                final f = await ambilFotoBukti(context, judul: 'Foto faktur supplier');
                if (f != null) set(() => foto = f);
              }),
            ],
          ),
        gap10,
        Two(
          GkField(label: 'No. faktur', controller: nomor, white: true),
          GkField(
            label: 'Tanggal',
            key: ValueKey(tanggal),
            initial: tglDari(tanggal),
            readOnly: true,
            white: true,
            onTap: () async {
              final t = await pilihTanggal(context, tanggal);
              if (t != null) set(() => tanggal = t);
            },
          ),
        ),
        gap10,
        GkField(label: 'Total tagihan di faktur', controller: tagihan, prefix: 'Rp ', keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {})),
        gap14,
        Text('Cocokkan 3 arah: PO · barang diterima · faktur', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            for (final (i, c) in cocok.indexed) ...[
              KV(c.item.namaBarang, 'pesan ${angka(c.item.qty)} · terima ${angka(c.diterima)}${c.reject > 0 ? ' · reject ${angka(c.reject)}' : ''}'),
              Two(
                GkField(label: 'Harga di faktur / pcs', controller: hargaF[i], prefix: 'Rp ', keyboard: TextInputType.number, white: true,
                    onChanged: (_) => set(() => tagihan.text = angka((h.nominal + selisihBaris()).round()))),
                GkField(label: 'Diskon %', controller: diskonF[i], keyboard: TextInputType.number, white: true,
                    onChanged: (_) => set(() => tagihan.text = angka((h.nominal + selisihBaris()).round()))),
              ),
              const SizedBox(height: 6),
            ],
            const Divider(height: 14),
            KV('Nilai PO', rp(cocok.fold(0.0, (a, c) => a + c.item.qty * c.item.hargaSatuan))),
            KV(h.ppn > 0 ? 'Nilai diterima + PPN' : 'Nilai diterima', rp(h.nominal)),
            KV('Ditagih supplier', rp(total), strong: true),
          ]),
        ),
        gap10,
        if (sama)
          const GkBanner(icon: Icons.verified_rounded, soft: Soft.ok, text: 'Cocok: faktur sama dengan barang yang diterima.')
        else if (lebih)
          GkBanner(
            icon: Icons.warning_amber_rounded,
            soft: Soft.red,
            text: 'Ditagih lebih ${rp(selisih)} dari barang yang diterima (reject/kurang kirim ikut ditagih, atau harga naik).${gk.isOwner ? '' : ' Hanya Owner yang bisa menyetujui.'}',
          )
        else
          GkBanner(icon: Icons.info_outline_rounded, soft: Soft.amber, text: 'Ditagih kurang ${rp(-selisih)} (diskon/potongan supplier). Hutang ikut turun.'),
        if (!sama) ...[gap10, GkField(label: 'Alasan selisih (wajib)', controller: alasan, white: true, onChanged: (_) => set(() {}))],
        gap14,
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            KV('Dari barang diterima', rp(h.nominal)),
            KV('Hutang jadi', rp(total), strong: true),
            KV('Jatuh tempo', tgl(tempo)),
          ]),
        ),
        const SizedBox(height: 16),
        GkButton(lebih && !gk.isOwner ? 'Perlu Owner (ditagih lebih)' : 'Simpan & cocokkan', wide: true, onTap: !bisaSimpan
            ? null
            : () async {
                final ok = await gk.act(context, (r) async {
                  // Selisih per barang dicatat ke barangnya; sisanya (ongkir, pembulatan) dibagi rata seperti dulu.
                  final lain = selisih - selisihBaris();
                  await r.completeSupplierInvoice(h.id, nomor.text.trim(), tanggal,
                      baris: barisFaktur(), biayaTambahan: lain > 0 ? lain : 0, potongan: lain < 0 ? -lain : 0);
                  final hb = r.db.store.hutangPiutangs[h.id];
                  if (!sama && hb != null) {
                    await r.saveHutangPiutang(hb.copyWith(keterangan: '${hb.keterangan} | Selisih faktur ${selisih > 0 ? '+' : '−'}${rp(selisih.abs())}: ${alasan.text.trim()}'));
                  }
                  return true;
                }, done: sama ? 'Faktur cocok & dicatat' : 'Faktur dicatat dengan selisih');
                if (ok == true && context.mounted) Navigator.pop(context);
              }),
      ]);
    }),
  );
}

// ───────────────────────── Barang masuk tanpa PO ─────────────────────────

class _BarisMasukForm {
  _BarisMasukForm(this.p)
      : qty = TextEditingController(),
        dus = TextEditingController(),
        harga = TextEditingController(text: p.hargaBeli > 0 ? angka(p.hargaBeli.round()) : '');
  final ProductEntity p;
  final TextEditingController qty, dus, harga;
  bool perbarui = false, perbaruiPenawaran = false;

  /// Harga diisi per dus (seperti nota supplier); disimpan per pcs.
  bool hargaPerDus = false;
  int get isi => p.uomDusToPcs > 0 ? p.uomDusToPcs : 1;
  int get pcs => parseAngka(qty.text);
  double get hargaPcs => hargaPerDus ? parseAngka(harga.text) / isi : parseAngka(harga.text).toDouble();
}

/// Barang masuk tanpa PO (Restock manual di Kotlin): sampel, retur pengganti, konsinyasi,
/// atau beli langsung tanpa PO. Keuangan: hutang supplier (bawaan) atau bayar sekarang.
/// Owner 2026-10-28: pilihan "tanpa pencatatan uang" dihapus; foto surat jalan/faktur wajib.
class BarangMasukScreen extends StatefulWidget {
  const BarangMasukScreen({super.key, this.kode, this.fotoAwal, this.supplierAwal, this.refAwal});
  final String? kode;
  final String? fotoAwal;
  final String? supplierAwal;
  final String? refAwal;

  @override
  State<BarangMasukScreen> createState() => _BarangMasukScreenState();
}

class _BarangMasukScreenState extends State<BarangMasukScreen> {
  final List<_BarisMasukForm> _baris = [];
  final _ref = TextEditingController();
  final _ppnMasuk = TextEditingController();
  String _supplier = '';
  String _bayar = 'TEMPO';
  PaymentMethod? _rek = gk.rekening.utama;
  String _tanggal = Formatters.getCurrentDateStr();
  String? _foto;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.fotoAwal != null) _foto = widget.fotoAwal;
    if (widget.supplierAwal != null && widget.supplierAwal!.isNotEmpty) _supplier = widget.supplierAwal!;
    if (widget.refAwal != null && widget.refAwal!.isNotEmpty) _ref.text = widget.refAwal!;
    final p = widget.kode == null ? null : gk.db.store.products[widget.kode];
    if (p != null) _baris.add(_BarisMasukForm(p));
  }

  double get _nilai => _baris.fold(0.0, (a, b) => a + b.pcs * b.hargaPcs);

  Future<void> _tambah() async {
    var q = '';
    final p = await showGkSheet<ProductEntity>(
      context,
      title: 'Pilih barang',
      builder: (context) => StatefulBuilder(builder: (context, set) {
        final list = gk.repo
            .getAllProducts()
            .where((x) => !x.isArchived && (q.isEmpty || '${x.namaBarang} ${x.kodeBarang}'.toLowerCase().contains(q.toLowerCase())))
            .take(40)
            .toList();
        return Column(children: [
          GkSearch(hint: 'Cari nama atau kode', onChanged: (v) => set(() => q = v)),
          gap10,
          GkList(children: [
            for (final x in list) GkTile(title: x.namaBarang, sub: '${x.kodeBarang} · stok ${angka(x.stockQty)}', onTap: () => Navigator.pop(context, x)),
          ]),
        ]);
      }),
    );
    if (p != null) setState(() => _baris.add(_BarisMasukForm(p)));
  }

  Future<void> _simpan() async {
    if (_bayar == 'TEMPO' && _supplier.isEmpty) return toast(context, 'Pilih supplier untuk hutang, atau pilih Bayar sekarang.');
    if (_foto == null) return toast(context, 'Foto surat jalan / faktur supplier wajib untuk validasi barang datang.');
    setState(() => _busy = true);
    final ok = await gk.act(context, (r) async {
      await barangMasukManual(
        r,
        baris: [
          for (final b in _baris)
            BarisMasuk(b.p.kodeBarang, b.pcs, b.hargaPcs, perbaruiHargaBeli: b.perbarui, perbaruiPenawaran: b.perbaruiPenawaran),
        ],
        supplier: _supplier,
        pembayaran: _bayar,
        rekening: _rek,
        referensi: _ref.text,
        foto: _foto,
        tanggal: _tanggal,
        ppn: parseAngka(_ppnMasuk.text).toDouble(),
      );
      return true;
    }, done: 'Barang masuk dicatat');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = gk.db.store.suppliers.values.where((s) => !s.isMarketing).map((s) => s.nama).toList()..sort();
    return GkPage(
      title: 'Barang masuk',
      subtitle: 'Tanpa PO',
      back: true,
      bottom: StickyBar(children: [
        GkButton('Simpan · ${rp(_nilai)}', icon: Icons.check_rounded, wide: true, busy: _busy, onTap: _baris.isEmpty ? null : _simpan),
      ]),
      children: [
        IndoPackHeroCutoutCard(
          title: 'Barang Masuk Non-PO',
          heroValue: rp(_nilai),
          subtitle: '${_baris.length} SKU dipilih · ${_baris.fold(0, (a, b) => a + b.pcs)} pcs total',
          trendLabel: 'FIFO Aktif',
          metrics: [
            (label: 'SKU', value: '${_baris.length}'),
            (label: 'Total Pcs', value: angka(_baris.fold(0, (a, b) => a + b.pcs))),
            (label: 'Bayar', value: _bayar),
          ],
        ),
        gap14,
        const Note('Untuk barang yang datang tanpa PO: sampel, retur pengganti dari supplier, konsinyasi, atau beli langsung. Barang dari PO diterima lewat PO-nya.'),
        const SectionHeader('Barang'),
        for (final b in _baris) ...[
          GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b.p.namaBarang, style: tB), CodeTag(b.p.kodeBarang)])),
                IconButton(tooltip: 'Hapus baris', icon: Icon(Icons.close_rounded, color: GK.muted), onPressed: () => setState(() => _baris.remove(b))),
              ]),
              gap10,
              // Konversi dus <-> pcs (Kotlin RestockScreen): isi dus, pcs terisi otomatis; isi pcs, dus menyesuaikan.
              Two(
                GkField(
                    label: b.isi > 1 ? 'Jumlah dus (1 dus = ${angka(b.isi)} pcs)' : 'Jumlah dus',
                    controller: b.dus,
                    keyboard: TextInputType.number,
                    onChanged: (_) => setState(() {
                          final d = parseAngka(b.dus.text);
                          b.qty.text = d > 0 ? '${d * b.isi}' : '';
                        })),
                GkField(
                    label: 'Jumlah (pcs)',
                    controller: b.qty,
                    keyboard: TextInputType.number,
                    onChanged: (_) => setState(() => b.dus.text = b.pcs > 0 && b.pcs % b.isi == 0 ? '${b.pcs ~/ b.isi}' : '')),
              ),
              if (b.isi > 1 && b.pcs > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('= ${angka(b.pcs ~/ b.isi)} dus${b.pcs % b.isi > 0 ? ' + ${angka(b.pcs % b.isi)} pcs' : ''} · ${angka(b.pcs)} pcs',
                      style: tSmall),
                ),
              gap10,
              Wrap(spacing: 6, children: [
                ChoiceTag('Harga per pcs', selected: !b.hargaPerDus, onTap: () => setState(() => b.hargaPerDus = false)),
                if (b.isi > 1) ChoiceTag('Harga per dus', selected: b.hargaPerDus, onTap: () => setState(() => b.hargaPerDus = true)),
              ]),
              const SizedBox(height: 6),
              GkField(
                  label: b.hargaPerDus ? 'Harga beli / dus' : 'Harga beli / pcs',
                  controller: b.harga,
                  prefix: 'Rp ',
                  keyboard: TextInputType.number,
                  onChanged: (_) => setState(() {})),
              if (b.hargaPerDus && b.hargaPcs > 0)
                Padding(padding: const EdgeInsets.only(top: 6), child: Text('= ${rp(b.hargaPcs)} / pcs (HPP satuan)', style: tSmall)),
              if (b.pcs > 0 && b.hargaPcs > 0)
                Padding(padding: const EdgeInsets.only(top: 4), child: Text('Nilai baris ${rp(b.pcs * b.hargaPcs)}', style: tB)),
              CheckRow(title: 'Perbarui harga beli di master barang', value: b.perbarui, onChanged: (v) => setState(() => b.perbarui = v)),
              if (_supplier.isNotEmpty)
                CheckRow(
                  title: 'Jadikan penawaran terbaru $_supplier',
                  sub: () {
                    final pw = gk.repo.penawaranBerlaku(_supplier, b.p.kodeBarang);
                    return pw == null ? 'Harga ini dipakai otomatis di PO berikutnya' : 'Penawaran sekarang ${rp(pw.harga)}';
                  }(),
                  value: b.perbaruiPenawaran,
                  onChanged: (v) => setState(() => b.perbaruiPenawaran = v),
                ),
            ]),
          ),
          gap10,
        ],
        GkButton('Tambah barang', kind: BtnKind.outline, icon: Icons.add_rounded, wide: true, onTap: _tambah),
        if (_baris.isNotEmpty) ...() {
          final pcs = _baris.fold(0, (a, b) => a + b.pcs);
          final dus = _baris.fold(0.0, (a, b) => a + (b.isi > 1 ? b.pcs / b.isi : 0));
          return [
            const SectionHeader('Ringkasan penilaian aset'),
            GkCard(
              child: Column(children: [
                KV('Jenis barang', '${_baris.length}'),
                KV('Total fisik masuk', '+${angka(pcs)} pcs${dus > 0 ? ' (±${desimal(double.parse(dus.toStringAsFixed(1)))} dus)' : ''}'),
                KV('Rata-rata HPP / pcs', pcs > 0 ? rp(_nilai / pcs) : '—'),
                KV('Nilai aset masuk (persediaan)', rp(_nilai), strong: true, color: GK.ok),
              ]),
            ),
          ];
        }(),
        const SectionHeader('Dari supplier'),
        GkField(
          key: ValueKey(_supplier),
          label: 'Supplier',
          initial: _supplier.isEmpty ? 'Tanpa supplier' : _supplier,
          readOnly: true,
          icon: Icons.arrow_drop_down_rounded,
          onTap: () async {
            final s = await pilihDariDaftar(context, 'Pilih supplier', [('', 'Tanpa supplier'), for (final x in suppliers) (x, x)]);
            if (s == null) return;
            setState(() {
              _supplier = s;
              if (s.isEmpty) _bayar = 'TUNAI';
            });
          },
        ),
        const SectionHeader('Pencatatan keuangan'),
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              ChoiceTag('Tempo (hutang supplier)', selected: _bayar == 'TEMPO', onTap: _supplier.isEmpty ? () => toast(context, 'Pilih supplier dulu untuk hutang.') : () => setState(() => _bayar = 'TEMPO')),
              ChoiceTag('Bayar sekarang (tunai)', selected: _bayar == 'TUNAI', onTap: () => setState(() => _bayar = 'TUNAI')),
            ]),
            const SizedBox(height: 8),
            Text(
              switch (_bayar) {
                'TUNAI' => 'Kas keluar ${rp(_nilai)} dicatat sebagai Pembelian Stok.',
                _ => _supplier.isEmpty ? 'Pilih supplier untuk mencatat hutang.' : 'Hutang ${rp(_nilai)} ke $_supplier, menunggu faktur.',
              },
              style: tSmall,
            ),
            if (gk.db.store.companyProfile?.pkp ?? false) ...[
              gap10,
              GkField(label: 'PPN Masukan di faktur pajak supplier', controller: _ppnMasuk, prefix: 'Rp ', keyboard: TextInputType.number),
            ],
            if (_bayar == 'TUNAI') ...[
              gap10,
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in gk.rekening.all.where((m) => m.aktif)) ChoiceTag(m.nama, selected: _rek?.id == m.id, onTap: () => setState(() => _rek = m)),
              ]),
            ],
          ]),
        ),
        const SectionHeader('Dokumen'),
        GkCard(
          child: Column(children: [
            GkField(label: 'No. surat jalan / referensi (opsional)', controller: _ref),
            GkTile(
              title: 'Tanggal masuk',
              trailing: Text(tglDari(_tanggal), style: tB),
              onTap: () async {
                final t = await pilihTanggal(context, _tanggal);
                if (t != null) setState(() => _tanggal = t);
              },
            ),
            GkTile(
              title: _foto == null ? 'Foto surat jalan / faktur (wajib)' : 'Foto terlampir',
              trailing: Text(_foto == null ? 'Ambil' : 'Ganti', style: TextStyle(color: GK.red, fontWeight: FontWeight.w700)),
              onTap: () async {
                final f = await ambilFotoBukti(context, judul: 'Surat jalan supplier');
                if (f != null) setState(() => _foto = f);
              },
            ),
          ]),
        ),
      ],
    );
  }
}

// ───────────────────────── Riwayat restock ─────────────────────────

/// Riwayat barang datang: tanggal + jam, supplier, barang, jumlah, nilai, dan foto SJ/faktur.
class RiwayatRestockScreen extends StatefulWidget {
  const RiwayatRestockScreen({super.key});

  @override
  State<RiwayatRestockScreen> createState() => _RiwayatRestockScreenState();
}

class _RiwayatRestockScreenState extends State<RiwayatRestockScreen> {
  String _periode = '30 hari';
  String _q = '';

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final s = gk.db.store;
        final hari = switch (_periode) { '7 hari' => 7, '30 hari' => 30, _ => null };
        final batas = hari == null ? null : DateTime.now().subtract(Duration(days: hari));
        String nama(String? id) => id == null || id.isEmpty ? 'Tanpa supplier' : (s.suppliers[id]?.nama ?? id);
        final q = _q.toLowerCase();
        final list = kelompokPenerimaan(gk.repo.getAllStockMovements()).where((p) {
          if (batas != null && p.waktu.isBefore(batas)) return false;
          if (q.isEmpty) return true;
          final teks = [nama(p.supplierId), p.referensi, for (final m in p.baris) '${m.kodeBarang} ${s.products[m.kodeBarang]?.namaBarang ?? ''}'].join(' ').toLowerCase();
          return teks.contains(q);
        }).toList();
        String jam(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
        return GkPage(
          title: 'Riwayat restock',
          subtitle: '${list.length} kedatangan · ${angka(list.fold(0, (a, p) => a + p.totalQty))} pcs',
          back: true,
          children: [
            IndoPackHeroCutoutCard(
              title: 'Riwayat Barang Masuk',
              heroValue: '${angka(list.fold(0, (a, p) => a + p.totalQty))} pcs',
              subtitle: '${list.length} kedatangan barang · Filter $_periode',
              trendLabel: _periode,
              metrics: [
                (label: 'Kedatangan', value: '${list.length}'),
                (label: 'Total Pcs', value: angka(list.fold(0, (a, p) => a + p.totalQty))),
                (label: 'Dengan Foto', value: '${list.where((p) => p.foto != null).length}'),
              ],
            ),
            gap14,
            GkSearch(hint: 'Cari supplier, barang, atau no. referensi', onChanged: (v) => setState(() => _q = v)),
            gap10,
            Wrap(spacing: 6, children: [
              for (final p in const ['7 hari', '30 hari', 'Semua']) ChoiceTag(p, kecil: true, selected: _periode == p, onTap: () => setState(() => _periode = p)),
            ]),
            gap14,
            if (list.isEmpty) GkCard(child: Text('Belum ada barang masuk di periode ini.', style: tMuted)),
            for (final p in list) ...[
              GkCard(
                leaf: true,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('${tglPendek(p.waktu)} ${p.waktu.year} · ${jam(p.waktu)}', style: tB)),
                    if (p.foto != null)
                      IconButton(
                        icon: Icon(Icons.photo_rounded, color: GK.sky),
                        tooltip: 'Foto surat jalan / faktur',
                        onPressed: () => lihatFotoBukti(context, p.foto!, judul: 'Surat jalan / faktur supplier'),
                      )
                    else
                      const Pill('Tanpa foto', soft: Soft.amber),
                  ]),
                  Text('${nama(p.supplierId)}${p.referensi.isEmpty ? '' : ' · ${p.referensi}'}', style: tSmall),
                  gap10,
                  for (final m in p.baris) KV(s.products[m.kodeBarang]?.namaBarang ?? m.kodeBarang, '+${angka(m.qty)} pcs'),
                  if (p.nilai > 0) KV('Nilai', rp(p.nilai)),
                ]),
              ),
              gap10,
            ],
          ],
        );
      });
}
