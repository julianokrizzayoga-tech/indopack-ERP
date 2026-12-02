import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/entities.dart';
import '../../core/indopack_repository.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../widgets/indopack_bento_kit.dart';

const _namaSkema = {'BULANAN': 'Gaji tetap', 'HARIAN': 'Harian', 'BORONGAN': 'Borongan per pcs'};
const _peran = ['Operator', 'Admin', 'Gudang', 'Kurir', 'Lainnya'];

class _Isian {
  int? hariHadir;
  double jamLembur = 0, bonus = 0, potongan = 0;
  double? kasbon;
}

/// Payroll sederhana ala Odoo (Employees + Payslip): gaji tetap, harian, atau borongan per pcs dari tugas
/// produksi yang diselesaikan operator. Bayar = kas keluar kategori "Gaji"; kasbon terpotong otomatis.
class GajiScreen extends StatefulWidget {
  const GajiScreen({super.key});

  @override
  State<GajiScreen> createState() => _GajiScreenState();
}

class _GajiScreenState extends State<GajiScreen> {
  bool _mingguan = false;
  DateTime _acuan = DateTime.now();
  final _isian = <String, _Isian>{};
  bool _busy = false;

  (DateTime, DateTime) get _periode {
    final a = _acuan;
    if (_mingguan) {
      final senin = DateTime(a.year, a.month, a.day - (a.weekday - 1));
      return (senin, DateTime(senin.year, senin.month, senin.day + 6));
    }
    return (DateTime(a.year, a.month, 1), DateTime(a.year, a.month + 1, 0));
  }

  String get _label {
    final (d, s) = _periode;
    return _mingguan ? '${tglPendek(d)} – ${tglPendek(s)}' : '${bulanPendek[d.month - 1]} ${d.year}';
  }

  void _geser(int arah) => setState(() {
        _acuan = _mingguan ? _acuan.add(Duration(days: 7 * arah)) : DateTime(_acuan.year, _acuan.month + arah, 1);
        _isian.clear();
      });

  RincianGaji _rincian(KaryawanEntity k) {
    final (d, s) = _periode;
    final i = _isian[k.id] ?? _Isian();
    return gk.repo.hitungGaji(k, d, s,
        label: _label, hariHadir: i.hariHadir, jamLembur: i.jamLembur, bonus: i.bonus, potongan: i.potongan, kasbon: i.kasbon);
  }

  Future<void> _bayar(List<RincianGaji> l) async {
    final rek = gk.rekening.utama;
    setState(() => _busy = true);
    await gk.act(context, (r) async {
      for (final x in l) {
        await r.bayarGaji(x, sumberDana: rek?.nama, tunai: rek?.tunai ?? false);
      }
      return true;
    }, done: l.length == 1 ? 'Gaji ${l.single.karyawan.nama} dibayar' : '${l.length} gaji dibayar');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _ubahIsian(RincianGaji r) async {
    final i = _isian[r.karyawan.id] ?? _Isian();
    final hari = TextEditingController(text: '${i.hariHadir ?? r.hari}');
    final lembur = TextEditingController(text: i.jamLembur > 0 ? desimal(i.jamLembur) : '');
    final bonus = TextEditingController(text: i.bonus > 0 ? angka(i.bonus) : '');
    final potongan = TextEditingController(text: i.potongan > 0 ? angka(i.potongan) : '');
    final kasbon = TextEditingController(text: angka(r.kasbon));
    final sisa = gk.repo.sisaKasbon(r.karyawan);
    final ok = await showGkSheet<bool>(
      context,
      title: 'Isian gaji ${r.karyawan.nama}',
      builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (r.karyawan.skema == 'HARIAN') ...[GkField(label: 'Hari hadir', controller: hari, white: true, keyboard: TextInputType.number), gap10],
        Two(
          GkField(label: 'Jam lembur', controller: lembur, white: true, keyboard: TextInputType.number),
          GkField(label: 'Bonus', controller: bonus, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
        ),
        gap10,
        GkField(label: 'Potongan (denda, dll.)', controller: potongan, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
        if (sisa > 0) ...[
          gap10,
          GkField(label: 'Potong kasbon (sisa ${rp(sisa)})', controller: kasbon, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
        ],
        const SizedBox(height: 16),
        GkButton('Pakai', wide: true, onTap: () => Navigator.pop(context, true)),
      ]),
    );
    if (ok != true) return;
    setState(() {
      _isian[r.karyawan.id] = _Isian()
        ..hariHadir = r.karyawan.skema == 'HARIAN' ? parseAngka(hari.text).toInt() : null
        ..jamLembur = double.tryParse(lembur.text.replaceAll(',', '.')) ?? 0
        ..bonus = parseAngka(bonus.text).toDouble()
        ..potongan = parseAngka(potongan.text).toDouble()
        ..kasbon = sisa > 0 ? parseAngka(kasbon.text).toDouble().clamp(0, sisa) : 0;
    });
  }

  Future<void> _kasbon(KaryawanEntity k) async {
    final n = TextEditingController();
    final ok = await showGkSheet<bool>(
      context,
      title: 'Kasbon ${k.nama}',
      builder: (context) => Column(children: [
        GkField(label: 'Nominal kasbon', controller: n, white: true, autofocus: true, prefix: 'Rp ', keyboard: TextInputType.number),
        gap10,
        const Note('Kas keluar dari rekening Utama, dicatat sebagai piutang karyawan, dan dipotong otomatis saat gajian.'),
        const SizedBox(height: 16),
        GkButton('Catat kasbon', wide: true, onTap: () => Navigator.pop(context, true)),
      ]),
    );
    if (ok != true || !mounted) return;
    final rek = gk.rekening.utama;
    await gk.act(context, (r) async {
      await r.beriKasbon(k, parseAngka(n.text).toDouble(), sumberDana: rek?.nama, tunai: rek?.tunai ?? true);
      return true;
    }, done: 'Kasbon dicatat');
    if (mounted) setState(() {});
  }

  Future<void> _ubahKaryawan([KaryawanEntity? k]) async {
    final nama = TextEditingController(text: k?.nama);
    final nominal = TextEditingController(
        text: k == null ? '' : angka(switch (k.skema) { 'HARIAN' => k.upahHarian, 'BORONGAN' => k.tarifPcs, _ => k.gajiPokok }));
    final tunjangan = TextEditingController(text: (k?.tunjangan ?? 0) > 0 ? angka(k!.tunjangan) : '');
    final lembur = TextEditingController(text: (k?.tarifLembur ?? 0) > 0 ? angka(k!.tarifLembur) : '');
    final wa = TextEditingController(text: k?.wa);
    final rekening = TextEditingController(text: k?.rekening);
    final email = TextEditingController(text: k?.email);
    var peran = k?.peran ?? 'Operator', skema = k?.skema ?? 'BULANAN', siklus = k?.siklus ?? 'BULANAN';
    var operator = k?.namaOperator ?? '';
    var aktif = k?.aktif ?? true;
    final operatorTugas = {
      for (final t in gk.db.store.productionTasks.values)
        if ((t.operator ?? '').trim().isNotEmpty) t.operator!.trim(),
    }.toList()
      ..sort();
    final ok = await showGkSheet<bool>(
      context,
      title: k == null ? 'Karyawan baru' : 'Ubah karyawan',
      builder: (context) => StatefulBuilder(
        builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkField(label: 'Nama', controller: nama, white: true, autofocus: k == null),
          gap14,
          Text('Peran', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final p in _peran) ChoiceTag(p, selected: peran == p, onTap: () => set(() => peran = p))]),
          gap14,
          Text('Skema gaji', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in _namaSkema.entries) ChoiceTag(e.value, selected: skema == e.key, onTap: () => set(() => skema = e.key)),
          ]),
          gap10,
          Wrap(spacing: 6, runSpacing: 6, children: [
            ChoiceTag('Dibayar bulanan', selected: siklus == 'BULANAN', onTap: () => set(() => siklus = 'BULANAN')),
            ChoiceTag('Dibayar mingguan', selected: siklus == 'MINGGUAN', onTap: () => set(() => siklus = 'MINGGUAN')),
          ]),
          gap10,
          GkField(
            label: switch (skema) { 'HARIAN' => 'Upah per hari', 'BORONGAN' => 'Tarif per pcs cetak', _ => 'Gaji pokok per periode' },
            controller: nominal,
            white: true,
            prefix: 'Rp ',
            keyboard: TextInputType.number,
          ),
          if (skema == 'BORONGAN') ...[
            gap10,
            Text('Nama operator di tugas produksi', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            if (operatorTugas.isEmpty) Text('Belum ada tugas dengan nama operator; dipakai nama karyawan.', style: tSmall),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final o in operatorTugas) ChoiceTag(o, selected: operator == o, onTap: () => set(() => operator = o)),
            ]),
          ],
          gap10,
          Two(
            GkField(label: 'Tunjangan per periode', controller: tunjangan, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
            GkField(label: 'Lembur per jam', controller: lembur, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
          ),
          gap10,
          Two(
            GkField(label: 'WhatsApp', controller: wa, white: true, keyboard: TextInputType.phone),
            GkField(label: 'Rekening (bank · no)', controller: rekening, white: true),
          ),
          gap10,
          GkField(label: 'Email login (bila punya akun di app)', controller: email, white: true, keyboard: TextInputType.emailAddress),
          if (k != null) SwitchRow(title: 'Masih bekerja', value: aktif, onChanged: (v) => set(() => aktif = v)),
          const SizedBox(height: 16),
          GkButton('Simpan', wide: true, onTap: () => Navigator.pop(context, true)),
        ]),
      ),
    );
    if (ok != true || !mounted) return;
    final n = parseAngka(nominal.text).toDouble();
    await gk.act(context, (r) async {
      await r.simpanKaryawan(KaryawanEntity(
        id: k?.id ?? 'KRY-${DateTime.now().millisecondsSinceEpoch}',
        nama: nama.text.trim(),
        peran: peran,
        skema: skema,
        siklus: siklus,
        gajiPokok: skema == 'BULANAN' ? n : 0,
        upahHarian: skema == 'HARIAN' ? n : 0,
        tarifPcs: skema == 'BORONGAN' ? n : 0,
        tunjangan: parseAngka(tunjangan.text).toDouble(),
        tarifLembur: parseAngka(lembur.text).toDouble(),
        namaOperator: skema == 'BORONGAN' && operator.isNotEmpty ? operator : null,
        wa: wa.text.trim().isEmpty ? null : wa.text.trim(),
        rekening: rekening.text.trim().isEmpty ? null : rekening.text.trim(),
        aktif: aktif,
        createdAt: k?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
        email: email.text.trim().isEmpty ? null : email.text.trim().toLowerCase(),
      ));
      return true;
    }, done: 'Karyawan disimpan');
    if (mounted) setState(() {});
  }

  Widget _kartu(RincianGaji r) {
    final k = r.karyawan;
    final dibayar = gk.repo.keteranganGaji(r);
    final sisaKasbon = gk.repo.sisaKasbon(k);
    final usaha = gk.db.store.companyProfile?.namaPerusahaan ?? 'Indopack Lestari';
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => _ubahKaryawan(k),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(k.nama, style: tB),
                Text('${k.peran} · ${_namaSkema[k.skema] ?? k.skema}', style: tSmall),
              ]),
            ),
            if (dibayar != null) const Pill('Dibayar', soft: Soft.ok) else Icon(Icons.edit_outlined, size: 18, color: GK.hint),
          ]),
        ),
        const Divider(height: 20),
        if (dibayar != null)
          Text(dibayar, style: TextStyle(fontSize: 13, height: 1.4, color: GK.ink))
        else ...[
          KV('Pokok · ${r.ketPokok}', rp(r.pokok)),
          if (r.tunjangan > 0) KV('Tunjangan', rp(r.tunjangan)),
          if (r.lembur > 0) KV('Lembur', rp(r.lembur)),
          if (r.bonus > 0) KV('Bonus', rp(r.bonus)),
          if (r.potongan > 0) KV('Potongan', '− ${rp(r.potongan)}'),
          KV('Total gaji', rp(r.bruto), strong: true),
          if (r.kasbon > 0) KV('Potong kasbon', '− ${rp(r.kasbon)}'),
          KV('Diterima', rp(r.dibayar), strong: true),
        ],
        if (sisaKasbon > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Sisa kasbon ${rp(sisaKasbon)}', style: tSmall)),
        gap10,
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (dibayar == null) GkButton('Ubah isian', kind: BtnKind.outline, small: true, onTap: () => _ubahIsian(r)),
          if (dibayar == null && r.bruto > 0) GkButton('Bayar', small: true, onTap: _busy ? null : () => _bayar([r])),
          GkButton('Slip WA', kind: BtnKind.tonal, small: true, icon: Icons.share_outlined, onTap: () {
            SharePlus.instance.share(ShareParams(text: dibayar == null ? r.teksSlip(usaha) : '*SLIP GAJI · $usaha*\n$dibayar'));
          }),
          GkButton('Kasbon', kind: BtnKind.text, small: true, onTap: () => _kasbon(k)),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (gk.isOperator) {
      return GkPage(title: 'Gaji karyawan', back: true, children: const [Note('Hanya Owner dan Admin yang bisa membuka gaji.')]);
    }
    final semua = gk.db.store.karyawans.values.where((k) => k.aktif).toList()..sort((a, b) => a.nama.compareTo(b.nama));
    final list = semua.where((k) => (k.siklus == 'MINGGUAN') == _mingguan).toList();
    final rincian = [for (final k in list) _rincian(k)];
    final belum = rincian.where((r) => gk.repo.keteranganGaji(r) == null && r.bruto > 0).toList();
    return GkPage(
      title: 'Gaji karyawan',
      subtitle: _label,
      back: true,
      actions: [GkIconButton(icon: Icons.person_add_alt_1_rounded, label: 'Karyawan baru', onTap: () => _ubahKaryawan())],
      bottom: belum.isEmpty
          ? null
          : StickyBar(children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Belum dibayar', style: tSmall),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(rp(belum.fold(0.0, (a, r) => a + r.dibayar)), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    ),
                  ]),
                ),
                GkButton('Bayar semua (${belum.length})', busy: _busy, onTap: () => _bayar(belum)),
              ]),
            ]),
      children: [
        Row(children: [
          ChoiceTag('Bulanan', kecil: true, selected: !_mingguan, onTap: () => setState(() {
                _mingguan = false;
                _isian.clear();
              })),
          const SizedBox(width: 6),
          ChoiceTag('Mingguan', kecil: true, selected: _mingguan, onTap: () => setState(() {
                _mingguan = true;
                _isian.clear();
              })),
          const Spacer(),
          IconButton(onPressed: () => _geser(-1), icon: const Icon(Icons.chevron_left_rounded), tooltip: 'Periode sebelumnya'),
          IconButton(onPressed: () => _geser(1), icon: const Icon(Icons.chevron_right_rounded), tooltip: 'Periode berikutnya'),
        ]),
        gap10,
        IndoPackHeroCutoutCard(
          title: 'Payroll · $_label',
          heroValue: rp(rincian.fold(0.0, (a, r) => a + r.dibayar)),
          subtitle: '${list.length} karyawan aktif (${_mingguan ? 'Mingguan' : 'Bulanan'})',
          trendLabel: belum.isEmpty ? 'Semua Lunas' : '${belum.length} Belum Bayar',
          metrics: [
            (label: 'Belum Bayar', value: rpRingkas(belum.fold(0.0, (a, r) => a + r.dibayar))),
            (label: 'Dibayar', value: '${rincian.length - belum.length}'),
            (label: 'Karyawan', value: '${list.length}'),
          ],
        ),
        gap10,
        const Note('Borongan dihitung dari tugas produksi Selesai atas nama operator itu. Bayar mencatat kas keluar kategori "Gaji" (masuk Laba Rugi); kasbon terpotong otomatis. Kalau gaji sudah lewat sini, hapus "Gaji" dari Beban rutin supaya tidak dobel.'),
        gap10,
        if (list.isEmpty)
          GkCard(
            child: Text(
              semua.isEmpty ? 'Belum ada karyawan. Ketuk ikon tambah di atas.' : 'Tidak ada karyawan yang digaji ${_mingguan ? 'mingguan' : 'bulanan'}.',
              style: tMuted,
            ),
          ),
        for (final r in rincian) ...[_kartu(r), gap10],
      ],
    );
  }
}
