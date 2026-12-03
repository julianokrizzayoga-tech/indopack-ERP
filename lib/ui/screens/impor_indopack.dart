// Impor dari Excel Indopack: pilih dua file template asli (PEMBUKUAN + STOCK CUP), cek, lalu simpan.
// Hanya Owner. Logika di core/impor_indopack.dart; layar ini hanya memilih dan menampilkan.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/impor_indopack.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../widgets.dart';
import '../widgets/stitch_exact_components.dart';

class ImporIndopackScreen extends StatefulWidget {
  const ImporIndopackScreen({super.key, this.data, this.owner});

  /// Hasil baca yang sudah ada (untuk render uji); biasanya null dan owner memilih file.
  final DataImporIndopack? data;

  /// Null = ikut akun login.
  final bool? owner;

  @override
  State<ImporIndopackScreen> createState() => _ImporIndopackScreenState();
}

class _ImporIndopackScreenState extends State<ImporIndopackScreen> {
  ({String nama, List<int> isi})? _pembukuan, _stok;
  DataImporIndopack? _d;
  PilihanImpor? _p;
  bool _busy = false;

  bool get _owner => widget.owner ?? gk.isOwner;

  @override
  void initState() {
    super.initState();
    if (widget.data != null) _pakai(widget.data!);
  }

  void _pakai(DataImporIndopack d) {
    _d = d;
    _p = PilihanImpor.awal(d);
  }

  Future<void> _pilih(bool pembukuan) async {
    try {
      final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
      if (f.isEmpty) return;
      final isi = (nama: f.first.name, isi: await f.first.xFile.readAsBytes());
      setState(() => pembukuan ? _pembukuan = isi : _stok = isi);
    } catch (e) {
      if (mounted) toast(context, 'Gagal membuka file: $e');
    }
  }

  void _baca() {
    try {
      setState(() => _pakai(bacaImporIndopack(_pembukuan!.isi, _stok!.isi)));
    } catch (e) {
      toast(context, 'File tidak terbaca: $e');
    }
  }

  Set<String> get _kodeAda => {...gk.db.store.products.keys, ..._d!.barang.map((b) => b.kode)};

  Future<void> _simpan() async {
    final d = _d!, p = _p!;
    final ya = await confirmDialog(
      context,
      title: 'Simpan impor pembukaan?',
      message: '${gk.repo.appSudahBerisiData ? 'App sudah berisi data. Barang, customer, supplier, dan saldo awal yang sudah ada tidak diubah. ' : ''}'
          'Semua data diberi tanda "$PENANDA_IMPOR" dan bisa dihapus lagi dengan Batalkan impor.',
      yes: 'Simpan',
      icon: Icons.upload_file_rounded,
    );
    if (!ya || !mounted) return;
    setState(() => _busy = true);
    final h = await gk.act(context, (r) => r.simpanImporIndopack(d, p, owner: _owner));
    if (!mounted) return;
    setState(() => _busy = false);
    if (h == null) return;
    setState(() => _d = null);
    await showGkSheet<void>(
      context,
      title: 'Impor tersimpan',
      builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${h.barang} barang, ${h.customer} customer, ${h.invoice} invoice terbuka (${h.pembayaran} pembayaran pembukaan, ${h.tugas} tugas produksi), '
            '${h.supplier} supplier, ${h.hutang} hutang, ${h.rekening} saldo awal rekening.'),
        for (final x in h.dilewati) Padding(padding: const EdgeInsets.only(top: 6), child: Note(x)),
      ]),
    );
  }

  Future<void> _batalkan() async {
    final ya = await confirmDialog(
      context,
      title: 'Batalkan impor pembukaan?',
      message: 'Semua barang, invoice, pembayaran pembukaan, hutang, customer, supplier, dan saldo awal hasil impor dihapus. '
          'Stok barang impor dikeluarkan dulu supaya jurnalnya ikut kembali. Tidak bisa diurungkan.',
      yes: 'Hapus hasil impor',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (ya && mounted) await gk.act(context, (r) => r.batalkanImporIndopack(owner: _owner), done: 'Impor pembukaan dibatalkan');
  }

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final List<Widget> isi;
        if (!_owner) {
          isi = [const GkBanner(icon: Icons.lock_outline_rounded, text: 'Hanya Owner yang bisa mengimpor dari Excel Indopack.')];
        } else if (_d != null) {
          isi = _cek();
        } else if (gk.repo.sudahAdaImporPembukaan) {
          isi = _sudahDiimpor();
        } else {
          isi = _pilihFile();
        }
        return GkPage(
          title: 'Impor dari Excel Indopack',
          subtitle: 'Saldo awal, stok, piutang, hutang',
          back: true,
          bottom: _d != null && _owner
              ? StickyBar(children: [
                  GkButton('Simpan impor', icon: Icons.check_rounded, wide: true, busy: _busy, onTap: masalahPilihan(_d!, _p!, _kodeAda).isEmpty ? _simpan : null),
                ])
              : null,
          children: [
            // Stitch 73: Soft info banner + 3 compact counters replacing unwanted hero cutout
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF1D4ED8)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Pembukuan & Stock Cup Excel · Saldo awal, stok, piutang & hutang tanpa mengubah data berjalan.',
                      style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w600, color: const Color(0xFF1E40AF)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: GK.line)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Invoice', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: GK.muted)),
                      Text('${_d?.invoice.length ?? 0} Baris', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFA7F3D0))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Hutang', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: Color(0xFF065F46))),
                      Text('${_d?.hutang.length ?? 0} Baris', style: const TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF065F46))),
                    ]),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFFECDD3))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Barang', style: TextStyle(fontFamily: GK.font, fontSize: 10.5, color: GK.redDeep)),
                      Text('${_d?.barang.length ?? 0} SKU', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.redDeep)),
                    ]),
                  ),
                ),
              ],
            ),
            gap14,
            ...isi,
          ],
        );
      });

  List<Widget> _sudahDiimpor() {
    final alasan = gk.repo.alasanTidakBisaBatal();
    return [
      const GkBanner(icon: Icons.check_circle_outline_rounded, soft: Soft.ok, text: 'Impor pembukaan sudah disimpan.'),
      gap14,
      const Note('Status kirim invoice hasil impor bisa diubah dari detail invoice, selama belum ada pembayaran baru, surat jalan, atau tugas yang dikerjakan.'),
      gap14,
      if (alasan.isNotEmpty) ...[
        const GkBanner(icon: Icons.block_rounded, soft: Soft.red, text: 'Batalkan impor tidak bisa: sudah ada aktivitas baru.'),
        for (final a in alasan) Padding(padding: const EdgeInsets.only(top: 6), child: Note(a)),
        gap14,
      ],
      GkButton('Batalkan impor', icon: Icons.delete_outline_rounded, kind: BtnKind.outline, wide: true, onTap: alasan.isEmpty ? _batalkan : null),
    ];
  }

  List<Widget> _pilihFile() => [
        if (gk.repo.appSudahBerisiData) ...[
          const GkBanner(icon: Icons.warning_amber_rounded, text: 'App sudah berisi data. Data yang sudah ada tidak diubah; cek hasilnya baik-baik.'),
          const SizedBox(height: 12),
        ],
        StitchCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('1. Siapkan & Unggah Berkas', style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                  ),
                  const Pill('Template .XLSX', soft: Soft.gray),
                ],
              ),
              const SizedBox(height: 12),
              _FileTile('File pembukuan', 'PEMBUKUAN INDOPACK LESTARI.xlsx', _pembukuan?.nama, () => _pilih(true)),
              const SizedBox(height: 10),
              _FileTile('File stok', 'STOCK_CUP_INDOPACK_LESTARI.xlsx', _stok?.nama, () => _pilih(false)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GkButton('Baca & cek', icon: Icons.fact_check_outlined, wide: true, onTap: _pembukuan != null && _stok != null ? _baca : null),
      ];

  List<Widget> _cek() {
    final d = _d!, p = _p!;
    final r = ringkasImpor(d, p);
    final masalah = masalahPilihan(d, p, _kodeAda);
    final bca = d.kas.where((k) => k.rekening == REKENING_UTAMA_IMPOR).fold(0.0, (a, k) => a + k.nominal);
    return [
      if (gk.repo.appSudahBerisiData) ...[
        const GkBanner(icon: Icons.warning_amber_rounded, text: 'App sudah berisi data. Barang, customer, supplier, dan saldo awal yang sudah ada tidak diubah.'),
        gap10,
      ],
      GkBanner(icon: Icons.event_rounded, soft: Soft.sky, text: 'Mulai dipakai per ${tglDari(d.tanggalMulai)}'),
      const SectionHeader('Dibandingkan dengan Excel'),
      GkList(children: [
        _Banding('Kas $REKENING_UTAMA_IMPOR', bca, d.excel.kas),
        _Banding('Piutang (${r.invoice} invoice)', r.piutang, d.excel.piutang),
        _Banding('Hutang (${r.hutang} faktur)', r.totalHutang, d.excel.hutang),
        _Banding('Nilai stok (${r.barang} barang)', r.nilaiStok, d.excel.nilaiStok),
      ]),
      gap10,
      for (final k in d.kas) Padding(padding: const EdgeInsets.only(bottom: 4), child: Note('${k.rekening}: ${rp(k.nominal)} · ${k.sumber}', icon: Icons.account_balance_outlined)),
      Note('Total saldo awal kas: ${rp(r.kas)}', icon: Icons.functions_rounded),
      const SectionHeader('Yang akan dibuat'),
      GkList(children: [
        _Jumlah('Barang + stok awal', r.barang),
        _Jumlah('Mutasi harian sesudah mulai', r.mutasi),
        _Jumlah('Customer', r.customer),
        _Jumlah('Invoice belum lunas', r.invoice),
        _Jumlah('Pembayaran pembukaan', r.pembayaran),
        _Jumlah('Supplier', r.supplier),
        _Jumlah('Hutang supplier', r.hutang),
        _Jumlah('Saldo awal rekening', r.rekening),
      ]),
      gap10,
      const Note('Baris kas di CASHFLOW tidak diimpor sebagai pembayaran, supaya tidak dobel dengan saldo awal. '
          'Sheet hitungan (DASHBOARD, SUMMARY CF, UANG MASUK/KELUAR, TOTAL BELANJA) tidak diimpor.'),
      if (d.peringatan.isNotEmpty) ...[
        SectionHeader('Peringatan', trailing: Text('${d.peringatan.length}', style: tSmall)),
        GkCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final w in d.peringatan) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Note(w, icon: Icons.warning_amber_rounded)),
          ]),
        ),
      ],
      SectionHeader('Status kirim invoice', trailing: Text('${d.invoice.length}', style: tSmall)),
      const Note('Sudah dikirim / sudah diproduksi: stok tidak dipotong lagi. Belum diproduksi: dibuat tugas produksi dan stok ditahan; '
          'barang tiap baris wajib dipilih dari master.'),
      gap10,
      for (final i in d.invoice) ...[_InvoiceCek(i, p, d, () => setState(() {})), gap10],
      SectionHeader('Customer', trailing: Text('${r.customer} customer', style: tSmall)),
      const Note('Nama mirip digabung otomatis. Ganti pilihan untuk menggabung atau memisah.'),
      gap10,
      _CustomerCek(d, p, () => setState(() {})),
      if (masalah.isNotEmpty) ...[
        gap14,
        for (final m in masalah) Padding(padding: const EdgeInsets.only(bottom: 6), child: GkBanner(icon: Icons.error_outline_rounded, soft: Soft.red, text: m)),
      ],
    ];
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile(this.judul, this.contoh, this.nama, this.onTap);
  final String judul, contoh;
  final String? nama;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ready = nama != null;
    return Material(
      color: ready ? StitchTokens.successContainer : StitchTokens.stubRose,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: ready ? const Color(0xFF86EFAC) : const Color(0xFFFDA4AF), width: 1.2),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ready ? const Color(0xFFBBF7D0) : const Color(0xFFFECDD3)),
                ),
                child: Icon(
                  ready ? Icons.check_circle_rounded : Icons.upload_file_rounded,
                  size: 20,
                  color: ready ? StitchTokens.successDeep : StitchTokens.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(judul, style: TextStyle(fontFamily: GK.font, fontSize: 13.5, fontWeight: FontWeight.w800, color: GK.ink)),
                    const SizedBox(height: 2),
                    Text(nama ?? contoh, maxLines: 1, overflow: TextOverflow.ellipsis, style: tSmall),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GkButton(ready ? 'Ganti' : 'Pilih', kind: ready ? BtnKind.outline : BtnKind.filled, small: true, onTap: onTap),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banding extends StatelessWidget {
  const _Banding(this.label, this.app, this.excel);
  final String label;
  final double app;
  final double? excel;

  @override
  Widget build(BuildContext context) {
    final cocok = excel != null && (app - excel!).abs() < 1;
    return GkTile(
      leading: IconBox(cocok ? Icons.check_rounded : Icons.priority_high_rounded, soft: cocok ? Soft.ok : Soft.red),
      title: label,
      sub: excel == null ? 'Angka Excel tidak terbaca' : (cocok ? 'Sama dengan Excel' : 'Excel ${rp(excel!)}'),
      trailing: Text(rp(app), style: tB),
    );
  }
}

class _Jumlah extends StatelessWidget {
  const _Jumlah(this.label, this.n);
  final String label;
  final int n;

  @override
  Widget build(BuildContext context) => GkTile(title: label, trailing: Text(angka(n), style: tB));
}

InputDecoration _dekor(String label) =>
    InputDecoration(labelText: label, filled: true, fillColor: GK.surface, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)));

/// Pilih barang master untuk satu baris invoice ([barang] = kode, nama).
Widget _pilihBarang(String label, String? nilai, List<(String, String)> barang, ValueChanged<String?> onChanged) => DropdownButtonFormField<String>(
      initialValue: barang.any((b) => b.$1 == nilai) ? nilai : null,
      isExpanded: true,
      decoration: _dekor(label),
      items: [for (final b in barang) DropdownMenuItem(value: b.$1, child: Text(b.$2, overflow: TextOverflow.ellipsis))],
      onChanged: onChanged,
    );

class _InvoiceCek extends StatelessWidget {
  const _InvoiceCek(this.i, this.p, this.d, this.ubah);
  final InvoiceImpor i;
  final PilihanImpor p;
  final DataImporIndopack d;
  final VoidCallback ubah;

  @override
  Widget build(BuildContext context) {
    final status = p.status[i.nomor] ?? StatusPembukaan.dikirim;
    // Barang dari file stok (akan diimpor) + barang master yang sudah ada.
    final barang = [
      for (final b in d.barang) (b.kode, b.nama),
      for (final x in gk.db.store.products.values)
        if (!x.isArchived && !d.barang.any((b) => b.kode == x.kodeBarang)) (x.kodeBarang, x.namaBarang),
    ];
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(i.nomor, style: tB),
        Text('${i.customer} · ${tglDari(i.tanggal)}', style: tSmall),
        Text('Total ${rp(i.total)} · dibayar ${rp(i.sudahBayar)} · sisa ${rp(i.sisa)}', style: tSmall),
        Text(i.barang.isEmpty ? 'Tanpa rincian barang (satu baris saldo)' : i.barang.map((b) => '${b.nama} ${angka(b.qty)} pcs').join(', '), style: tSmall),
        gap10,
        for (final s in StatusPembukaan.values)
          if (s != StatusPembukaan.belumProduksi || i.barang.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ChoiceTag(s.label, selected: status == s, onTap: () {
                p.status[i.nomor] = s;
                ubah();
              }),
            ),
        if (status == StatusPembukaan.belumProduksi)
          for (var n = 0; n < i.barang.length; n++)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _pilihBarang('${i.barang[n].nama} (${angka(i.barang[n].qty)} pcs)', p.tautan[PilihanImpor.kunciBaris(i.nomor, n)], barang, (k) {
                if (k != null) p.tautan[PilihanImpor.kunciBaris(i.nomor, n)] = k;
                ubah();
              }),
            ),
      ]),
    );
  }
}

class _CustomerCek extends StatelessWidget {
  const _CustomerCek(this.d, this.p, this.ubah);
  final DataImporIndopack d;
  final PilihanImpor p;
  final VoidCallback ubah;

  @override
  Widget build(BuildContext context) {
    final tujuan = {for (final n in d.customer) p.customer[n] ?? n, ...d.customer}.toList()..sort();
    final digabung = [
      for (final n in d.customer)
        if ((p.customer[n] ?? n) != n || d.customer.any((m) => m != n && p.customer[m] == n)) n,
    ];
    Widget baris(String n) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: DropdownButtonFormField<String>(
            initialValue: p.customer[n] ?? n,
            isExpanded: true,
            decoration: _dekor(n),
            items: [for (final t in tujuan) DropdownMenuItem(value: t, child: Text(t == n ? '$t (sendiri)' : t, overflow: TextOverflow.ellipsis))],
            onChanged: (t) {
              if (t != null) p.customer[n] = t;
              ubah();
            },
          ),
        );
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (digabung.isEmpty) const Note('Tidak ada nama yang digabung otomatis.') else ...digabung.map(baris),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Semua customer (${d.customer.length} nama)', style: tB),
            children: [for (final n in d.customer) baris(n)],
          ),
        ),
      ]),
    );
  }
}

/// Banner + aksi "Ubah status pembukaan" di detail invoice hasil impor.
class BannerPembukaan extends StatelessWidget {
  const BannerPembukaan(this.invoiceId, {super.key});
  final String invoiceId;

  @override
  Widget build(BuildContext context) {
    final inv = gk.db.store.invoices[invoiceId];
    final penanda = bacaPenanda(inv?.catatan);
    if (inv == null || !invoiceImpor(inv) || penanda == null) return const SizedBox.shrink();
    final bisa = gk.isOwner && gk.repo.alasanTidakBisaUbahStatus(invoiceId).isEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GkBanner(icon: Icons.upload_file_rounded, soft: Soft.sky, text: '$PENANDA_IMPOR per ${tglDari(penanda.tanggal)}: ${penanda.status.label}'),
        if (bisa) ...[
          const SizedBox(height: 8),
          GkButton('Ubah status pembukaan', icon: Icons.swap_horiz_rounded, kind: BtnKind.outline, small: true, wide: true,
              onTap: () => ubahStatusPembukaanSheet(context, invoiceId)),
        ],
      ]),
    );
  }
}

Future<void> ubahStatusPembukaanSheet(BuildContext context, String invoiceId) {
  final inv = gk.db.store.invoices[invoiceId]!;
  var status = bacaPenanda(inv.catatan)?.status ?? StatusPembukaan.dikirim;
  final items = gk.db.store.invoiceItems.values.where((i) => i.invoiceId == invoiceId).toList()..sort((a, b) => a.no.compareTo(b.no));
  final adaRincian = items.every((i) => i.itemType != 'LAINNYA');
  final tautan = {for (final i in items) if (i.kodeBarang.isNotEmpty) i.id: i.kodeBarang};
  final barang = [for (final x in gk.db.store.products.values) if (!x.isArchived) (x.kodeBarang, x.namaBarang)];
  return showGkSheet<void>(
    context,
    title: 'Ubah status pembukaan',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(inv.nomorInvoice, style: tSmall),
        gap10,
        for (final s in StatusPembukaan.values)
          if (s != StatusPembukaan.belumProduksi || adaRincian)
            Padding(padding: const EdgeInsets.only(bottom: 6), child: ChoiceTag(s.label, selected: status == s, onTap: () => set(() => status = s))),
        if (status == StatusPembukaan.belumProduksi)
          for (final it in items)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _pilihBarang('${it.namaBarang} (${angka(it.qty)} pcs)', tautan[it.id], barang, (k) => set(() {
                    if (k != null) tautan[it.id] = k;
                  })),
            ),
        gap14,
        GkButton('Simpan status', wide: true, onTap: () async {
          final ok = await gk.act(ctx, (r) async {
            await r.ubahStatusPembukaan(invoiceId, status, tautan: tautan);
            return true;
          }, done: 'Status pembukaan diubah');
          if (ok == true && ctx.mounted) Navigator.pop(ctx);
        }),
      ]),
    ),
  );
}
