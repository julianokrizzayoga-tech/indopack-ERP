// HPP per customer & standar (HppCustomerScreen.kt): modal cup/tutup dari stok; di sini sablon, fee, ongkir, diskon,
// bahan produksi, biaya tambahan, harga jual & target margin.
import 'dart:math' as math;

import '../../core/template_chat.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/entities.dart';
import '../../core/helpers.dart' show BahanResep, BomPillarHelper, CustomBomPillar, TARGET_MARGIN_BAWAAN;
import '../../core/indopack_repository.dart';
import '../app.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';
import 'uang.dart' show nomorWa;

const _standar = '';

bool _tutup(ProductEntity p) => p.kategori.toUpperCase() == 'TUTUP';
bool _bahan(ProductEntity p) => p.kategori.toLowerCase().contains('bahan');

/// Pilih satu dari daftar (dengan pencarian). Mengembalikan kunci pilihan.
Future<String?> pilihDariDaftar(BuildContext context, String judul, List<(String, String)> pilihan) {
  var q = '';
  return showGkSheet<String>(
    context,
    title: judul,
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final list = pilihan.where((p) => p.$2.toLowerCase().contains(q.toLowerCase())).take(60).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GkSearch(hint: 'Cari', onChanged: (v) => set(() => q = v)),
        gap10,
        if (list.isEmpty) Padding(padding: EdgeInsets.all(12), child: Text('Tidak ada pilihan.', style: tMuted)),
        for (final (k, l) in list) GkTile(title: l, onTap: () => Navigator.pop(context, k)),
      ]);
    }),
  );
}

class HppCustomerScreen extends StatefulWidget {
  const HppCustomerScreen({super.key, this.customerId});
  final String? customerId;

  @override
  State<HppCustomerScreen> createState() => _HppCustomerScreenState();
}

class _HppCustomerScreenState extends State<HppCustomerScreen> {
  late String _pilihan = widget.customerId ?? _standar;
  String? _previewKode;
  int _marginPct = 30;
  int _tab = 0;

  String _namaPilihan() => _pilihan == _standar ? 'Standar (semua customer)' : namaCustomer(_pilihan);

  List<String> _kode() => _pilihan == _standar
      ? gk.db.store.productBoms.keys.toList()
      : gk.db.store.hppCustomers.values.where((h) => h.customerId == _pilihan).map((h) => h.kodeBarang).toList();

  @override
  Widget build(BuildContext context) => LiveFuture<Map<String, RincianHpp>>(
        load: () async => {for (final k in _kode()) k: await gk.repo.rincianHpp(_pilihan == _standar ? null : _pilihan, k)},
        builder: (context, rincian) {
          final kode = rincian.keys.toList()..sort((a, b) => (gk.db.store.products[a]?.namaBarang ?? a).compareTo(gk.db.store.products[b]?.namaBarang ?? b));
          final adaResep = {for (final h in gk.db.store.hppCustomers.values) h.customerId};
          final previewKode = (_previewKode != null && rincian.containsKey(_previewKode)) ? _previewKode! : (kode.isNotEmpty ? kode.first : null);
          final preview = previewKode == null ? null : rincian[previewKode];
          return GkPage(
            title: 'Kalkulator HPP & Harga Jual',
            subtitle: 'Simulasi Margin & Master List',
            back: true,
            bottom: StitchBottomCta(
              label: 'Tambah barang resep',
              icon: Icons.add_rounded,
              onTap: () => _tambah(context, kode),
            ),
            children: [
              StitchSegmentedPill<int>(
                items: const [(0, 'Simulasi HPP / BOM'), (1, 'Master List Harga')],
                value: _tab,
                onChanged: (v) => setState(() => _tab = v),
              ),
              const SizedBox(height: 12),
              StitchCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                onTap: () async {
                  final c = gk.db.store.customers.values.toList()..sort((a, b) => (adaResep.contains(b.id) ? 1 : 0).compareTo(adaResep.contains(a.id) ? 1 : 0));
                  final p = await pilihDariDaftar(context, 'Pilih customer', [
                    ('-', 'Standar (semua customer)'),
                    for (final x in c) (x.id, '${namaCustomer(x.id)}${adaResep.contains(x.id) ? '  · punya resep' : ''}'),
                  ]);
                  if (p != null) {
                    setState(() {
                      _pilihan = p == '-' ? _standar : p;
                      _previewKode = null;
                    });
                  }
                },
                child: Row(
                  children: [
                    const IconBox(Icons.person_outline_rounded, soft: Soft.sky, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Customer / Profil Harga', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
                          Text(_namaPilihan(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                        ],
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down_rounded, color: StitchTokens.muted),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (_tab == 0) ...[
                if (preview != null && previewKode != null) ...[
                  _StitchHppSimulatorSection(
                    kodeBarang: previewKode,
                    namaBarang: gk.db.store.products[previewKode]?.namaBarang ?? previewKode,
                    rincian: preview,
                    marginPct: _marginPct,
                    onPickSku: kode.length > 1
                        ? () async {
                            final picked = await pilihDariDaftar(context, 'Pilih Paket SKU', [
                              for (final k in kode) (k, gk.db.store.products[k]?.namaBarang ?? k),
                            ]);
                            if (picked != null && mounted) setState(() => _previewKode = picked);
                          }
                        : null,
                    onMarginChanged: (m) => setState(() => _marginPct = m),
                    onEditResep: () => _edit(context, previewKode),
                  ),
                  const SizedBox(height: 10),
                ] else
                  const EmptyState(icon: Icons.calculate_outlined, title: 'Belum ada resep', message: 'Tekan "Tambah barang resep" di bawah.'),
              ] else ...[
                if (kode.isEmpty)
                  const EmptyState(icon: Icons.calculate_outlined, title: 'Belum ada resep', message: 'Tekan "Tambah barang resep" di bawah.')
                else
                  StitchCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    child: Column(
                      children: [
                        for (final (idx, k) in kode.indexed) ...[
                          if (idx > 0) Divider(height: 1, color: GK.line),
                          Builder(builder: (context) {
                            final r = rincian[k]!;
                            final m = r.marginPersen;
                            return GkTile(
                              title: gk.db.store.products[k]?.namaBarang ?? k,
                              sub: 'HPP ${rp(r.total)}/pcs · modal cup ${rp(r.modalCup)}',
                              onTap: () => _edit(context, k),
                              trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                if (r.hargaJual != null) Text(rp(r.hargaJual!), style: tB),
                                if (m != null) MarginBadge(m),
                                if (_pilihan != _standar)
                                  Text('${r.dibawahTarget ? 'di bawah target · ' : ''}saran ${rp(r.hargaSaran)}', style: TextStyle(fontSize: 11, color: r.dibawahTarget ? GK.redDeep : GK.muted)),
                              ]),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
              ],
              if (_pilihan != _standar && adaResep.any((c) => c != _pilihan)) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: GkButton('Salin resep dari customer lain', kind: BtnKind.text, small: true, onTap: () async {
                    final dari = await pilihDariDaftar(context, 'Salin semua resep dari', [for (final c in adaResep.where((c) => c != _pilihan)) (c, namaCustomer(c))]);
                    if (dari == null || !context.mounted) return;
                    await gk.act(context, (r) async => '${await r.salinHppCustomer(dari, _pilihan)} resep disalin').then((m) {
                      if (m != null && context.mounted) toast(context, m);
                    });
                  }),
                ),
              ],
              const SizedBox(height: 10),
              StitchInfoBanner(
                text: _pilihan == _standar
                    ? 'Resep standar dipakai customer yang belum punya resep sendiri. Modal cup selalu dari harga beli di stok.'
                    : 'Resep khusus customer ini. Harga jual di sini otomatis jadi harga saat membuat invoice untuk customer ini.',
              ),
            ],
          );
        },
      );

  Future<void> _tambah(BuildContext context, List<String> ada) async {
    final p = gk.repo.getAllProducts().where((p) => !p.isArchived && !_tutup(p) && !_bahan(p) && !ada.contains(p.kodeBarang)).toList();
    final k = await pilihDariDaftar(context, 'Pilih barang', [for (final x in p) (x.kodeBarang, '${x.namaBarang} (${x.kodeBarang})')]);
    if (k != null && context.mounted) await _edit(context, k);
  }

  Future<void> _edit(BuildContext context, String kode) async {
    final bawaan = await gk.repo.bawaanHpp(_pilihan == _standar ? null : _pilihan);
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _EditorHpp(kode: kode, customerId: _pilihan == _standar ? null : _pilihan, bawaan: bawaan)));
  }
}

class _EditorHpp extends StatefulWidget {
  const _EditorHpp({required this.kode, required this.customerId, required this.bawaan});
  final String kode;
  final String? customerId;
  final (double, double?) bawaan;

  @override
  State<_EditorHpp> createState() => _EditorHppState();
}

class _EditorHppState extends State<_EditorHpp> {
  late final HppCustomerEntity? _c = widget.customerId == null ? null : gk.db.store.hppCustomers['${widget.customerId}|${widget.kode}'];
  late final ProductBomEntity? _s = gk.db.store.productBoms[widget.kode];
  late final ProductEntity? _produk = gk.db.store.products[widget.kode];
  late final List<ProductEntity> _tutupList = gk.repo.getAllProducts().where((p) => _tutup(p) && !p.isArchived).toList();
  late final List<ProductEntity> _bahanList = gk.repo.getAllProducts().where((p) => _bahan(p) && !p.isArchived).toList();
  late final _awal = BomPillarHelper.parseCustomPillars(_c?.catatan ?? _s?.catatan);

  static String _t(double? v) => v != null && v > 0 ? angka(v.round()) : '';
  static double _d(String t) => double.tryParse(t.replaceAll(',', '.')) ?? 0;
  static String _dt(double v) => v.toString().replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');

  late ProductEntity? _tutupPilih = _c?.kodeTutup != null
      ? gk.db.store.products[_c!.kodeTutup]
      : ((_s?.modalTutup ?? 0) > 0 ? _tutupList.where((t) => (t.hargaBeli - _s!.modalTutup).abs() < 0.5).firstOrNull : null);
  late final _sablon = TextEditingController(text: _t((_c?.modalSablon ?? 0) > 0 ? _c!.modalSablon : ((_s?.modalSablon ?? 0) > 0 ? _s!.modalSablon : widget.bawaan.$1)));
  late final _fee = TextEditingController(text: _t(_c?.feeMarketing ?? _s?.feeMarketing));
  late final _ongkir = TextEditingController(text: _t((_c?.ongkirKirim ?? 0) > 0 ? _c!.ongkirKirim : ((_s?.ongkirEst ?? 0) > 0 ? _s!.ongkirEst : widget.bawaan.$2)));
  late final _diskon = TextEditingController(text: _t(_c?.diskon ?? _s?.diskon));
  late final _jual = TextEditingController(text: _t(_c?.hargaJual ?? _produk?.hargaJual));
  late final _target = TextEditingController(text: _dt((_c?.targetMargin ?? 0) > 0 ? _c!.targetMargin : TARGET_MARGIN_BAWAAN));
  late final _catatan = TextEditingController(text: _awal.freeNote);
  late final List<(TextEditingController, TextEditingController)> _tambahan = [
    for (final p in _awal.pillars) (TextEditingController(text: p.name), TextEditingController(text: _t(p.amount))),
  ];
  late final List<(String, TextEditingController)> _bahanResep = [
    for (final b in BomPillarHelper.parseBahan(_c?.catatan ?? _s?.catatan)) (b.kode, TextEditingController(text: _dt(b.perPcs))),
  ];
  bool _busy = false;
  int _volume = 1000;

  bool get _std => widget.customerId == null;

  double get _total {
    final bahan = _bahanResep.fold(0.0, (a, b) => a + _d(b.$2.text) * (gk.db.store.products[b.$1]?.hargaBeli ?? 0));
    final tambah = _tambahan.fold(0.0, (a, b) => a + parseAngka(b.$2.text));
    return (_produk?.hargaBeli ?? 0) + (_tutupPilih?.hargaBeli ?? 0) + parseAngka(_sablon.text) + parseAngka(_fee.text) + parseAngka(_ongkir.text) + tambah + bahan + parseAngka(_diskon.text);
  }

  @override
  Widget build(BuildContext context) {
    final total = _total, jual = parseAngka(_jual.text).toDouble();
    final margin = jual > 0 ? (jual - total) / jual * 100 : null;
    final target = _d(_target.text).clamp(0.0, 90.0);
    // Pricelist Odoo: harga = HPP / (1 − target margin), dibulatkan ke atas per Rp 5.
    final saran = target > 0 ? (total / (1 - target / 100) / 5).ceilToDouble() * 5 : 0.0;
    void ubah(String _) => setState(() {});
    Widget uang(String l, TextEditingController c) => GkField(label: l, controller: c, prefix: 'Rp ', keyboard: TextInputType.number, onChanged: ubah);
    return GkPage(
      title: _produk?.namaBarang ?? widget.kode,
      subtitle: _std ? 'Resep standar' : namaCustomer(widget.customerId!),
      back: true,
      bottom: StickyBar(children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('HPP / pcs', style: tSmall), Text(rp(total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))])),
          if (margin != null) MarginBadge(margin, label: true),
        ]),
        Row(children: [
          if (_c != null || (_std && _s != null)) ...[
            Expanded(flex: 10, child: GkButton('Hapus', kind: BtnKind.text, onTap: _hapus)),
            const SizedBox(width: 10),
          ],
          Expanded(flex: 14, child: GkButton('Simpan', busy: _busy, onTap: _simpan)),
        ]),
      ]),
      children: [
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            KV('Modal cup (harga beli terakhir)', '${rp(_produk?.hargaBeli ?? 0)}/pcs'),
            Text('Ubah lewat harga beli barang di Stok, bukan di sini.', style: tSmall),
            gap10,
            GkButton(_tutupPilih == null ? 'Tanpa tutup' : 'Tutup: ${_tutupPilih!.namaBarang} · ${rp(_tutupPilih!.hargaBeli)}', kind: BtnKind.outline, small: true, wide: true, onTap: () async {
              final k = await pilihDariDaftar(context, 'Pilih tutup', [('-', 'Tanpa tutup'), for (final t in _tutupList) (t.kodeBarang, '${t.namaBarang} · ${rp(t.hargaBeli)}')]);
              if (k != null) setState(() => _tutupPilih = k == '-' ? null : gk.db.store.products[k]);
            }),
          ]),
        ),
        const SectionHeader('Biaya per pcs'),
        GkCard(
          child: Column(children: [
            Two(uang('Modal sablon', _sablon), uang('Fee marketing', _fee)),
            gap10,
            Two(uang('Ongkir kirim', _ongkir), uang('Diskon', _diskon)),
          ]),
        ),
        SectionHeader('Bahan produksi per pcs', action: 'Tambah bahan', onAction: () async {
          if (_bahanList.isEmpty) return toast(context, 'Belum ada bahan. Buat dulu di Stok > Barang baru, pilih jenis Bahan.');
          final k = await pilihDariDaftar(context, 'Pilih bahan produksi', [
            for (final b in _bahanList.where((b) => _bahanResep.every((x) => x.$1 != b.kodeBarang))) (b.kodeBarang, '${b.namaBarang} · ${rp(b.hargaBeli)}/${b.unit}'),
          ]);
          if (k != null) setState(() => _bahanResep.add((k, TextEditingController())));
        }),
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Dipotong otomatis dari stok saat produksi selesai. Isi dalam satuan stok bahan, mis. 0,25 gram.', style: tSmall),
            for (final (i, (k, q)) in _bahanResep.indexed) ...[
              gap10,
              Row(children: [
                Expanded(child: Text(gk.db.store.products[k]?.namaBarang ?? k, style: tB)),
                SizedBox(width: 110, child: GkField(label: '${gk.db.store.products[k]?.unit ?? ''}/pcs', controller: q, keyboard: const TextInputType.numberWithOptions(decimal: true), onChanged: ubah)),
                GkIconButton(icon: Icons.close_rounded, label: 'Hapus', onTap: () => setState(() => _bahanResep.removeAt(i))),
              ]),
            ],
          ]),
        ),
        SectionHeader('Biaya tambahan', action: 'Biaya', onAction: () => setState(() => _tambahan.add((TextEditingController(), TextEditingController())))),
        GkCard(
          child: Column(children: [
            if (_tambahan.isEmpty) Text('Dus, sedotan, packing, dll.', style: tMuted),
            for (final (i, (n, v)) in _tambahan.indexed) ...[
              if (i > 0) gap10,
              Row(children: [
                Expanded(flex: 13, child: GkField(label: 'Nama', controller: n)),
                const SizedBox(width: 8),
                Expanded(flex: 10, child: uang('Rp/pcs', v)),
                GkIconButton(icon: Icons.close_rounded, label: 'Hapus', onTap: () => setState(() => _tambahan.removeAt(i))),
              ]),
            ],
          ]),
        ),
        if (!_std) ...[
          const SectionHeader('Harga jual'),
          GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Two(uang('Harga jual / pcs', _jual), GkField(label: 'Target margin', controller: _target, suffix: '%', keyboard: TextInputType.number, onChanged: ubah)),
              gap10,
              Row(children: [
                Expanded(child: Text('Harga saran ${rp(saran)}/pcs', style: tB)),
                GkButton('Pakai', kind: BtnKind.tonal, small: true, onTap: () => setState(() => _jual.text = angka(saran.round()))),
              ]),
            ]),
          ),
        ],
        // Simulasi volume order (MasterListBomScreen Kotlin): omzet, modal, dan laba untuk qty pilihan.
        const SectionHeader('Simulasi volume order'),
        GkCard(
          child: Builder(builder: (context) {
            final harga = jual > 0 ? jual : (_produk?.hargaJual ?? 0);
            final omzet = harga * _volume, modal = total * _volume;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final q in const [1000, 2000, 5000, 10000]) ChoiceTag('${angka(q)} pcs', kecil: true, selected: _volume == q, onTap: () => setState(() => _volume = q)),
              ]),
              gap10,
              KV('Omzet (${rp(harga)}/pcs)', rp(omzet)),
              KV('Modal (HPP)', rp(modal)),
              KV('Estimasi laba', rp(omzet - modal), strong: true, color: omzet - modal < 0 ? GK.red : GK.ok),
              if (harga <= 0) const Note('Isi harga jual untuk melihat omzet dan laba.'),
            ]);
          }),
        ),
        gap10,
        GkField(label: 'Catatan / spesifikasi', controller: _catatan, lines: 2),
      ],
    );
  }

  String? _catatanGabung() => BomPillarHelper.encodeCustomPillars(
        _catatan.text,
        [for (final (n, v) in _tambahan) if (n.text.trim().isNotEmpty) CustomBomPillar(n.text.trim(), parseAngka(v.text).toDouble())],
        [for (final (k, q) in _bahanResep) BahanResep(k, _d(q.text))],
      );

  Future<void> _simpan() async {
    setState(() => _busy = true);
    final target = _d(_target.text).clamp(0.0, 90.0);
    final ok = await gk.act(context, (r) async {
      if (_std) {
        await r.simpanHppStandar(widget.kode, _tutupPilih?.hargaBeli ?? 0, parseAngka(_sablon.text).toDouble(), parseAngka(_fee.text).toDouble(), parseAngka(_ongkir.text).toDouble(),
            parseAngka(_diskon.text).toDouble(), _catatanGabung());
      } else {
        await r.simpanHppCustomer(HppCustomerEntity(
          customerId: widget.customerId!,
          kodeBarang: widget.kode,
          kodeTutup: _tutupPilih?.kodeBarang,
          modalSablon: parseAngka(_sablon.text).toDouble(),
          feeMarketing: parseAngka(_fee.text).toDouble(),
          ongkirKirim: parseAngka(_ongkir.text).toDouble(),
          diskon: parseAngka(_diskon.text).toDouble(),
          hargaJual: parseAngka(_jual.text).toDouble(),
          targetMargin: target == TARGET_MARGIN_BAWAAN ? 0 : target,
          catatan: _catatanGabung(),
        ));
      }
      return true;
    }, done: 'Resep disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pop(context);
  }

  Future<void> _hapus() async {
    if (!await confirmDialog(context, title: 'Hapus resep?', message: _produk?.namaBarang ?? widget.kode, yes: 'Hapus', danger: true)) return;
    if (!mounted) return;
    final ok = await gk.act(context, (r) async {
      if (_std) {
        await r.deleteProductBom(widget.kode);
      } else {
        await r.hapusHppCustomer('${widget.customerId}|${widget.kode}');
      }
      return true;
    }, done: 'Resep dihapus');
    if (ok == true && mounted) Navigator.pop(context);
  }
}

/// Penyesuaian harga customer saat HPP naik (Odoo: pricelist dihitung ulang): pakai harga saran, kirim penawaran WA.
class PenyesuaianHargaScreen extends StatelessWidget {
  const PenyesuaianHargaScreen({super.key});

  Future<void> _kirimWa(BuildContext context, String cust, List<PenyesuaianHarga> l) async {
    final c = gk.db.store.customers[cust];
    final baris = [
      for (final p in l) '• ${gk.db.store.products[p.kodeBarang]?.namaBarang ?? p.kodeBarang}: ${rp(p.hargaSaran)}/pcs (sebelumnya ${rp(p.harga)})',
    ].join('\n');
    final teks = gk.repo.chat('penyesuaian_harga', {'nama': c?.namaCustomer ?? '', 'rincian': baris});
    final ok = await launchUrl(Uri.parse('https://wa.me/${nomorWa(c?.phone)}?text=${Uri.encodeComponent(teks)}'), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) toast(context, 'WhatsApp tidak bisa dibuka.');
  }

  @override
  Widget build(BuildContext context) => LiveFuture<List<PenyesuaianHarga>>(
        load: () => gk.repo.penyesuaianHarga(),
        builder: (context, l) {
          final perCust = <String, List<PenyesuaianHarga>>{};
          for (final p in l) {
            perCust.putIfAbsent(p.customerId, () => []).add(p);
          }
          return GkPage(
            title: 'Penyesuaian harga',
            subtitle: '${l.length} harga di bawah target margin',
            back: true,
            children: [
              const Note('Harga customer yang margin-nya turun di bawah target karena HPP terbaru. Harga saran = HPP ÷ (1 − target margin), dibulatkan ke Rp 5.'),
              gap10,
              if (l.isEmpty) GkCard(child: Text('Semua harga customer masih di atas target margin.', style: tMuted)),
              for (final e in perCust.entries) ...[
                SectionHeader(namaCustomer(e.key), action: 'Kirim penawaran WA', onAction: () => _kirimWa(context, e.key, e.value)),
                GkList(children: [
                  for (final p in e.value)
                    GkTile(
                      title: gk.db.store.products[p.kodeBarang]?.namaBarang ?? p.kodeBarang,
                      sub: 'Sekarang ${rp(p.harga)} · HPP ${rp(p.hpp)} · margin ${desimal(p.marginPersen)}% (target ${desimal(p.target)}%)',
                      trailing: GkButton('Pakai ${rp(p.hargaSaran)}', kind: BtnKind.tonal, small: true, onTap: () async {
                        await gk.act(context, (r) async {
                          await r.pakaiHargaSaran(p);
                          return true;
                        }, done: 'Harga diganti ${rp(p.hargaSaran)}');
                      }),
                    ),
                ]),
              ],
            ],
          );
        },
      );
}

class _StitchHppSimulatorSection extends StatelessWidget {
  const _StitchHppSimulatorSection({
    required this.kodeBarang,
    required this.namaBarang,
    required this.rincian,
    required this.marginPct,
    this.onPickSku,
    required this.onMarginChanged,
    required this.onEditResep,
  });

  final String kodeBarang;
  final String namaBarang;
  final RincianHpp rincian;
  final int marginPct;
  final VoidCallback? onPickSku;
  final ValueChanged<int> onMarginChanged;
  final VoidCallback onEditResep;

  @override
  Widget build(BuildContext context) {
    final sablonBahan = rincian.modalSablon + rincian.bahan + rincian.bahanSablon + rincian.bahanKemas;
    final lainnya = rincian.feeMarketing + rincian.ongkirKirim + rincian.biayaLain + rincian.diskon;
    final total = rincian.total;
    final pctUse = marginPct == 0 ? rincian.targetMargin.clamp(5, 85) : marginPct.toDouble();
    final hargaRekom = total <= 0 ? 0.0 : (total / (1 - pctUse / 100) / 5).ceilToDouble() * 5;
    final laba5k = (hargaRekom - total) * 5000;

    return Column(
      children: [
        // Kartu 1: Paket SKU selector
        GkCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: onPickSku,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: GK.line),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Paket SKU: $namaBarang',
                          style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (onPickSku != null) Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: GK.muted),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        children: [
                          Text('Kode:', style: TextStyle(fontFamily: GK.font, fontSize: 11, color: GK.muted)),
                          const Spacer(),
                          Text(kodeBarang, style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        children: [
                          Text('Harga Jual:', style: TextStyle(fontFamily: GK.font, fontSize: 11, color: GK.muted)),
                          const Spacer(),
                          Text(rincian.hargaJual != null ? rp(rincian.hargaJual!) : '—', style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Kartu 2: Komposisi Modal HPP per Pcs Donut Chart
        GkCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Komposisi Modal HPP per Pcs', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(999)),
                    child: Text('Total HPP: ${rp(total)}', style: const TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF0369A1))),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  SizedBox(
                    width: 88,
                    height: 88,
                    child: CustomPaint(
                      painter: _HppDonutPainter(
                        cup: rincian.modalCup,
                        tutup: rincian.modalTutup,
                        sablon: sablonBahan,
                        lain: lainnya,
                      ),
                      child: Center(
                        child: Text(
                          rp(total),
                          style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w800, color: GK.ink),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      children: [
                        _hppBaris(const Color(0xFF9B0B24), 'Body Cup FIFO', rincian.modalCup, total),
                        const SizedBox(height: 6),
                        _hppBaris(const Color(0xFF2563EB), 'Tutup / Lid', rincian.modalTutup, total),
                        const SizedBox(height: 6),
                        _hppBaris(const Color(0xFF15803D), 'Sablon & Bahan', sablonBahan, total),
                        const SizedBox(height: 6),
                        _hppBaris(const Color(0xFFD97706), 'Ongkir, Fee & Lain', lainnya, total),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Kartu 3: Margin +20% / +30% / +35% + Rekomendasi Harga Jual
        GkCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  for (final m in const [(20, '+20%'), (30, '+30%'), (35, '+35%'), (0, 'Target')]) ...[
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onMarginChanged(m.$1),
                        child: Container(
                          margin: EdgeInsets.only(right: m.$1 == 0 ? 0 : 6),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: marginPct == m.$1 ? GK.redDeep : const Color(0xFFF4F5F7),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            m.$2,
                            style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: marginPct == m.$1 ? Colors.white : GK.ink),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Rekomendasi Harga Jual', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF065F46))),
                          Text('${rp(hargaRekom)} / pcs', style: const TextStyle(fontFamily: GK.font, fontSize: 15.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Proyeksi Laba (5.000 pcs)', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF065F46))),
                        Text('+${rp(laba5k)}', style: const TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF047857))),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: StitchHeaderCtaPill(
                  label: 'Ubah & Terapkan Resep SKU',
                  icon: Icons.tune_rounded,
                  onTap: onEditResep,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _hppBaris(Color c, String label, double val, double total) {
    final pct = total <= 0 ? 0 : ((val / total) * 100).round();
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Expanded(child: Text(label, style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted), overflow: TextOverflow.ellipsis)),
        Text('${rp(val)} · $pct%', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.ink)),
      ],
    );
  }
}

class _HppDonutPainter extends CustomPainter {
  _HppDonutPainter({required this.cup, required this.tutup, required this.sablon, required this.lain});
  final double cup, tutup, sablon, lain;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 7;
    const stroke = 10.0;
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFFF1F5F9)..style = PaintingStyle.stroke..strokeWidth = stroke);
    final total = cup + tutup + sablon + lain;
    if (total <= 0) return;
    var start = -math.pi / 2;
    void drawSeg(double val, Color color) {
      if (val <= 0) return;
      final sweep = (val / total) * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        Paint()..color = color..style = PaintingStyle.stroke..strokeCap = StrokeCap.butt..strokeWidth = stroke,
      );
      start += sweep;
    }

    drawSeg(cup, const Color(0xFF9B0B24));
    drawSeg(tutup, const Color(0xFF2563EB));
    drawSeg(sablon, const Color(0xFF15803D));
    drawSeg(lain, const Color(0xFFD97706));
  }

  @override
  bool shouldRepaint(covariant _HppDonutPainter old) => old.cup != cup || old.tutup != tutup || old.sablon != sablon || old.lain != lain;
}
