// HPP per customer & standar (HppCustomerScreen.kt): modal cup/tutup dari stok; di sini sablon, fee, ongkir, diskon,
// bahan produksi, biaya tambahan, harga jual & target margin.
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
import '../widgets/indopack_bento_kit.dart';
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
          return GkPage(
            title: 'HPP per customer',
            subtitle: _namaPilihan(),
            back: true,
            bottom: StickyBar(children: [GkButton('Tambah barang', icon: Icons.add_rounded, wide: true, onTap: () => _tambah(context, kode))]),
            children: [
              IndoPackHeroCutoutCard(
                title: 'Kalkulator HPP & Margin',
                heroValue: '${kode.length} Resep',
                subtitle: _namaPilihan(),
                trendLabel: _pilihan == _standar ? 'Resep Standar' : 'Resep Khusus',
                metrics: [
                  (label: 'SKU', value: '${kode.length}'),
                  (label: 'Customer', value: '${adaResep.length}'),
                  (label: 'Mode', value: _pilihan == _standar ? 'Standar' : 'Khusus'),
                ],
              ),
              gap14,
              GkButton('Customer: ${_namaPilihan()}', kind: BtnKind.outline, icon: Icons.person_search_rounded, wide: true, onTap: () async {
                final c = gk.db.store.customers.values.toList()..sort((a, b) => (adaResep.contains(b.id) ? 1 : 0).compareTo(adaResep.contains(a.id) ? 1 : 0));
                final p = await pilihDariDaftar(context, 'Pilih customer', [
                  ('-', 'Standar (semua customer)'),
                  for (final x in c) (x.id, '${namaCustomer(x.id)}${adaResep.contains(x.id) ? '  · punya resep' : ''}'),
                ]);
                if (p != null) setState(() => _pilihan = p == '-' ? _standar : p);
              }),
              const SizedBox(height: 6),
              Note(_pilihan == _standar
                  ? 'Resep standar dipakai customer yang belum punya resep sendiri. Modal cup selalu dari harga beli di stok.'
                  : 'Resep khusus customer ini. Harga jual di sini otomatis jadi harga saat membuat invoice untuk customer ini.'),
              if (_pilihan != _standar && adaResep.any((c) => c != _pilihan))
                GkButton('Salin resep dari customer lain', kind: BtnKind.text, small: true, onTap: () async {
                  final dari = await pilihDariDaftar(context, 'Salin semua resep dari', [for (final c in adaResep.where((c) => c != _pilihan)) (c, namaCustomer(c))]);
                  if (dari == null || !context.mounted) return;
                  await gk.act(context, (r) async => '${await r.salinHppCustomer(dari, _pilihan)} resep disalin').then((m) {
                    if (m != null && context.mounted) toast(context, m);
                  });
                }),
              gap10,
              if (kode.isEmpty) const EmptyState(icon: Icons.calculate_outlined, title: 'Belum ada resep', message: 'Tekan "Tambah barang".'),
              if (kode.isNotEmpty)
                GkList(children: [
                  for (final k in kode)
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
                ]),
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
