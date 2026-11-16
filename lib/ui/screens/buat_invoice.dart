// Buat invoice (artboard C-BuatInvoice) + sheet pilih customer, pilih barang (C-PilihBarang), sablon (C-SablonSheet).
// Logika isian otomatis mengikuti InvoicesViewModel.kt di app Kotlin.
import 'package:flutter/material.dart';

import '../../core/entities.dart';
import '../../core/helpers.dart' show alasanBarangTidakBisaDipilih, Formatters, cekAreaCetak;
import '../../core/indopack_repository.dart';
import '../../core/batas_kredit.dart';
import '../../core/jadwal_produksi.dart' show JadwalProduksi;
import '../../core/pengaturan_lokal.dart' show OpsiSablon;
import '../../core/payment_methods.dart';
import '../app.dart';
import '../bukti.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import 'order_detail.dart';

/// Owner 2026-11-09: target 3 hari kerja, paling lambat 5 hari kerja (libur dan akhir pekan dilewati).
const _deadlineBawaanHari = 3, _deadlinePalingLambatHari = 5;

bool _isTutup(ProductEntity p) => p.kategori.toUpperCase() == 'TUTUP';

class _Baris {
  _Baris(this.p, {required this.qty, required this.harga, required this.cetak, required this.warna});

  final String id = 'B${DateTime.now().microsecondsSinceEpoch}';
  final ProductEntity p;
  int qty;
  double harga;
  String cetak;
  List<String> warna;
  String ukuranLogo = '';
  ProductEntity? tutup;
  int qtyTutup = 0;
  /// Tutup bundling (seperti app lama owner): ikut harga cup, qty = qty cup, stok tutup terpotong saat kirim.
  ProductEntity? tutupBundling;
  double hargaTutup = 0;

  // Modal per pcs (perkiraan dari HPP) untuk badge margin.
  double modalBody = 0, porsiTutupBom = 0, modalTutup = 0;

  double get subtotal => qty * harga + (tutup == null ? 0 : qtyTutup * hargaTutup);
  double get modal =>
      qty * (modalBody - (tutup == null ? 0 : porsiTutupBom)) +
      (tutup == null ? 0 : qtyTutup * modalTutup) +
      // Bundling: modal tutup ikut, kecuali HPP standar cup sudah memuat tutup.
      (tutupBundling != null && porsiTutupBom <= 0 ? qty * modalTutup : 0);
  bool get adaModal => modalBody > 0;
  bool get dibawahMoq => p.moq > 0 && qty < p.moq;
  int get maksWarna => cetak.toLowerCase().contains('2 warna') ? 2 : (cetak == 'Polos' ? 0 : 1);
}

/// Termin pembayaran; nama enum juga disimpan sebagai termin bawaan customer.
enum Termin { dp, lunas, tempo7, tempo14, tempo30 }

/// Termin dari nama tersimpan; "dp50"/"dp30" lama dibaca sebagai DP (owner 2026-11-09: DP tanpa persen tetap).
Termin? terminDariNama(String? nama) => nama == 'dp50' || nama == 'dp30' ? Termin.dp : Termin.values.where((t) => t.name == nama).firstOrNull;

extension TerminX on Termin {
  String get label => switch (this) {
        Termin.dp => 'DP',
        Termin.lunas => 'Lunas di depan',
        Termin.tempo7 => 'Tempo 7 hari',
        Termin.tempo14 => 'Tempo 14 hari',
        Termin.tempo30 => 'Tempo 30 hari',
      };
  String get kode => switch (this) {
        Termin.dp => 'DP_COD',
        Termin.lunas => 'CASH',
        Termin.tempo7 => 'TEMPO_7',
        Termin.tempo14 => 'TEMPO_14',
        Termin.tempo30 => 'TEMPO_30',
      };
}

Termin terminDari(String kode) => switch (kode) {
      'CASH' => Termin.lunas,
      'TEMPO_7' => Termin.tempo7,
      'TEMPO_14' => Termin.tempo14,
      'TEMPO_30' => Termin.tempo30,
      _ => Termin.dp,
    };

class BuatInvoiceScreen extends StatefulWidget {
  const BuatInvoiceScreen({super.key, this.customerId, this.dariInvoice});
  final String? customerId;

  /// Pesan lagi dari invoice lama (isi barang sama).
  final String? dariInvoice;

  @override
  State<BuatInvoiceScreen> createState() => _BuatInvoiceScreenState();
}

class _BuatInvoiceScreenState extends State<BuatInvoiceScreen> {
  CustomerEntity? _cust;

  /// Produksi tanpa menunggu DP untuk invoice ini (perlu ACC Owner bila customer tidak bertanda boleh tanpa DP).
  bool _tanpaDp = false;
  KebiasaanCustomer? _kebiasaan;
  String? _sumberKebiasaan;
  String? _alamat;
  final List<_Baris> _baris = [];
  var _termin = Termin.dp;
  String? _marketing;
  int? _dpManual;
  late DateTime _deadline = JadwalProduksi.majuHariKerja(DateTime.now(), _deadlineBawaanHari, gk.repo.aturanJadwal(gk.db.store.companyProfile));
  late final Set<String> _catatan = gk.setelan.catatan.toSet();
  final _catatanKhusus = TextEditingController();
  String? _desain;
  bool _dpSekarang = false;
  PaymentMethod? _rekDp = gk.rekening.utama;
  String? _buktiDp;
  CekJadwal? _jadwal;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final cid = widget.customerId;
    if (cid != null) {
      final c = gk.db.store.customers[cid];
      if (c != null) _pilihCustomer(c);
    }
    if (widget.dariInvoice != null) _isiDari(widget.dariInvoice!);
  }

  // ───────── hitungan ─────────
  CompanyProfileEntity? get _profil => gk.db.store.companyProfile;
  double get _tarifPpn => (_profil?.pkp ?? false) ? _profil!.tarifPpn : 0.0;
  bool get _ppnTermasuk => _profil?.ppnTermasuk ?? false;
  double get _subtotal => _baris.fold(0.0, (a, b) => a + b.subtotal);
  /// Total tagihan; bila PKP dan harga belum termasuk PPN, PPN ditambahkan di atasnya.
  double get _total => _tarifPpn > 0 && !_ppnTermasuk ? (_subtotal * (1 + _tarifPpn / 100)).roundToDouble() : _subtotal;
  double get _ppn => _tarifPpn > 0 ? (_total * _tarifPpn / (100 + _tarifPpn)).roundToDouble() : 0.0;
  // DP diisi nominal oleh admin; persennya hanya ditampilkan.
  int get _dp => switch (_termin) { Termin.dp => _dpManual ?? 0, Termin.lunas => _total.round(), _ => 0 };
  double? get _margin {
    if (_baris.isEmpty || _baris.any((b) => !b.adaModal)) return null;
    return Formatters.marginPersen(_total - _ppn, _baris.fold(0.0, (a, b) => a + b.modal));
  }

  List<String> get _alasanOwner => [
        if (_margin != null && _margin! < Formatters.MARGIN_MIN_PERSEN) 'Margin ${desimal(_margin!)}%',
        for (final b in _baris.where((b) => b.dibawahMoq)) '${b.p.namaBarang} di bawah MOQ ${angka(b.p.moq)}',
        if (_cust != null && (_cust!.batasKredit) > 0 && gk.repo.piutangCustomer(_cust!.id) + _total - _dp > _cust!.batasKredit)
          'Lewat batas kredit ${rp(_cust!.batasKredit)} (piutang ${rp(gk.repo.piutangCustomer(_cust!.id))})',
      ];

  // ───────── isian otomatis ─────────
  Future<void> _pilihCustomer(CustomerEntity c) async {
    setState(() {
      _cust = c;
      _alamat = null;
    });
    final k = await gk.repo.kebiasaanCustomer(c.id);
    final terakhir = invoicesTerbaru().where((i) => i.customerId == c.id && i.statusApproval != 'Draft').firstOrNull;
    if (!mounted) return;
    setState(() {
      _kebiasaan = k;
      _sumberKebiasaan = terakhir?.nomorInvoice;
      // Seperti Odoo: termin & marketing bawaan customer dulu, lalu kebiasaan invoice terakhir.
      final bawaan = terminDariNama(c.terminDefault);
      if (bawaan != null) {
        _termin = bawaan;
      } else if (terakhir != null) {
        _termin = terminDari(terakhir.paymentTerms);
      }
      if (_termin != Termin.dp && _termin != Termin.lunas) _tanpaDp = true;
      _marketing = c.marketing ?? terakhir?.marketing;
    });
    for (final b in _baris) {
      await _hitungModal(b);
    }
    _cekJadwal();
  }

  Future<double> _hargaAwal(ProductEntity p) async {
    final c = _cust;
    if (c != null) {
      final khusus = await gk.repo.getCustomerPriceForProduct(c.id, p.kodeBarang);
      if (khusus != null && khusus > 0) return khusus;
      final lalu = _kebiasaan?.hargaTerakhir[p.kodeBarang];
      if (lalu != null && lalu > 0) return lalu;
    }
    return p.hargaJual > 0 ? p.hargaJual : p.harga;
  }

  Future<void> _hitungModal(_Baris b) async {
    final h = await gk.repo.rincianHpp(_cust?.id, b.p.kodeBarang);
    b.modalBody = h.total;
    b.porsiTutupBom = h.modalTutup;
    final lid = b.tutup ?? b.tutupBundling;
    if (lid != null) b.modalTutup = (await gk.repo.rincianHpp(_cust?.id, lid.kodeBarang)).total;
    if (mounted) setState(() {});
  }

  Future<void> _tambah(ProductEntity p) async {
    final ada = _baris.where((b) => b.p.kodeBarang == p.kodeBarang).firstOrNull;
    if (ada != null) {
      setState(() => ada.qty += 1000);
      _cekJadwal();
      return;
    }
    final cetakAktif = gk.setelan.opsiCetak.where((o) => o.aktif).map((o) => o.nama).toList();
    final warnaAktif = gk.setelan.opsiWarna.where((o) => o.aktif).map((o) => o.nama).toList();
    final k = _kebiasaan;
    // Semua pesanan disablon (tidak ada jual polos): cetak dari pesanan terakhir, atau opsi sablon pertama + Hitam.
    final cetak = (k?.printSablon != null && cetakAktif.contains(k!.printSablon))
        ? k.printSablon!
        : cetakAktif.firstWhere((c) => c != 'Polos', orElse: () => 'Sablon 1 Warna');
    final warna = (k?.warnaSablon != null && warnaAktif.contains(k!.warnaSablon))
        ? k.warnaSablon!
        : warnaAktif.firstWhere((w) => w.toLowerCase() == 'hitam', orElse: () => warnaAktif.isEmpty ? 'Hitam' : warnaAktif.first);
    // Tutup saja: polos dari stok, tidak masuk antrean sablon.
    final b = _Baris(p, qty: p.moq > 0 ? p.moq : 1000, harga: await _hargaAwal(p), cetak: _isTutup(p) ? 'Polos' : cetak, warna: [warna]);
    setState(() => _baris.add(b));
    await _hitungModal(b);
    _cekJadwal();
  }

  Future<void> _isiDari(String invoiceId) async {
    final d = await gk.repo.getInvoiceWithDetails(invoiceId);
    if (d == null || d.customer == null) return;
    await _pilihCustomer(d.customer!);
    for (final it in d.items.where((i) => i.itemType != 'TUTUP')) {
      final p = gk.db.store.products[it.kodeBarang];
      if (p == null) continue;
      final b = _Baris(p, qty: it.qty, harga: it.hargaSatuan, cetak: it.printSablon ?? 'Sablon 1 Warna', warna: [
        if ((it.warnaSablon ?? '').isNotEmpty && it.warnaSablon != '-') it.warnaSablon!,
        if ((it.warnaSablon2 ?? '').isNotEmpty) it.warnaSablon2!,
      ]);
      final lid = d.items.where((x) => x.itemType == 'TUTUP' && x.kodeBarang == it.pairedKodeBarang).firstOrNull;
      if (lid != null) {
        b.tutup = gk.db.store.products[lid.kodeBarang];
        b.qtyTutup = lid.qty;
        b.hargaTutup = lid.hargaSatuan;
      } else if (it.qtyTutup > 0 && it.pairedKodeBarang != null) {
        b.tutupBundling = gk.db.store.products[it.pairedKodeBarang!];
      }
      _baris.add(b);
      await _hitungModal(b);
    }
    _desain = d.invoice.desainPath;
    _cekJadwal();
  }

  Future<void> _cekJadwal() async {
    final barang = [for (final b in _baris) if (b.qty > 0 && b.cetak != 'Polos') (b.p.namaBarang, b.qty)];
    if (barang.isEmpty) {
      setState(() => _jadwal = null);
      return;
    }
    final j = await gk.repo.cekJadwalPesanan(barang, _cust?.id, _deadlineSimpan);
    if (mounted) setState(() => _jadwal = j);
  }

  /// Format deadline sama dengan app Kotlin (dd/MM/yyyy).
  String get _deadlineSimpan =>
      '${_deadline.day.toString().padLeft(2, '0')}/${_deadline.month.toString().padLeft(2, '0')}/${_deadline.year}';

  // ───────── simpan ─────────
  Future<void> _simpan({required bool draft}) async {
    final c = _cust;
    if (c == null) return toast(context, 'Pilih customer dulu.');
    if (_baris.isEmpty) return toast(context, 'Tambah minimal 1 barang.');
    if (!draft && _dpSekarang && _dp > 0 && !(_rekDp?.tunai ?? false) && _buktiDp == null) {
      return toast(context, 'DP transfer wajib dengan foto bukti.');
    }
    setState(() => _busy = true);
    final id = await gk.act<String>(context, (r) async {
      if (!draft) {
        final diminta = <String, int>{};
        for (final b in _baris) {
          diminta[b.p.kodeBarang] = (diminta[b.p.kodeBarang] ?? 0) + b.qty;
          if (b.tutup != null && b.qtyTutup > 0) diminta[b.tutup!.kodeBarang] = (diminta[b.tutup!.kodeBarang] ?? 0) + b.qtyTutup;
          if (b.tutupBundling != null) diminta[b.tutupBundling!.kodeBarang] = (diminta[b.tutupBundling!.kodeBarang] ?? 0) + b.qty;
        }
        await r.pastikanStokCukup(diminta);
      }
      final invoiceId = 'INV-${DateTime.now().millisecondsSinceEpoch}';
      final nomor = await r.ambilNomorInvoiceResmi();
      final items = <InvoiceItemEntity>[];
      var no = 1;
      for (final b in _baris) {
        items.add(InvoiceItemEntity(
          id: 'INV-ITEM-${DateTime.now().millisecondsSinceEpoch}-$no',
          invoiceId: invoiceId,
          no: no++,
          kodeBarang: b.p.kodeBarang,
          namaBarang: b.p.namaBarang,
          qty: b.qty,
          unit: b.p.unit,
          hargaSatuan: b.harga,
          subtotal: b.qty * b.harga,
          printSablon: b.cetak,
          warnaSablon: b.warna.isEmpty ? '-' : b.warna.first,
          warnaSablon2: b.warna.length > 1 ? b.warna[1] : null,
          pairedKodeBarang: b.tutup?.kodeBarang ?? b.tutupBundling?.kodeBarang,
          warnaTutup: b.tutupBundling?.namaBarang,
          qtyTutup: b.tutupBundling == null ? 0 : b.qty,
          itemType: b.p.kategori,
          ukuranLogo: b.ukuranLogo.trim().isEmpty ? null : b.ukuranLogo.trim(),
        ));
        if (b.tutup != null && b.qtyTutup > 0) {
          items.add(InvoiceItemEntity(
            id: 'INV-ITEM-${DateTime.now().millisecondsSinceEpoch}-$no',
            invoiceId: invoiceId,
            no: no++,
            kodeBarang: b.tutup!.kodeBarang,
            namaBarang: b.tutup!.namaBarang,
            qty: b.qtyTutup,
            unit: b.tutup!.unit,
            hargaSatuan: b.hargaTutup,
            subtotal: b.qtyTutup * b.hargaTutup,
            printSablon: 'Polos',
            itemType: 'TUTUP',
          ));
        }
      }
      final catatan = [
        ...gk.setelan.catatan.where(_catatan.contains),
        if (_catatanKhusus.text.trim().isNotEmpty) _catatanKhusus.text.trim(),
      ].join('\n');
      final tglInv = Formatters.getCurrentDateStr();
      final inv = InvoiceEntity(
        id: invoiceId,
        nomorInvoice: nomor,
        tanggal: tglInv,
        customerId: c.id,
        subtotal: _subtotal,
        ppnPersen: _tarifPpn,
        ppnTermasuk: _ppnTermasuk,
        downPayment: _dp.toDouble(),
        totalAkhir: _total,
        remainingAmount: _total,
        statusPesanan: 'Diproses',
        deadlineTanggal: _deadlineSimpan,
        catatan: catatan,
        desainPath: _desain,
        alamatKirim: (_alamat == null || _alamat == c.alamat.trim()) ? null : _alamat,
        paymentTerms: _termin.kode,
        dueDate: r.hitungDueDateTermin(tglInv, _termin.kode, customer: c),
        marketing: _marketing,
        produksiTanpaDp: _tanpaDp && _cust?.bolehTanpaDp != true,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
      if (draft) {
        await r.saveDraftInvoice(inv, items);
      } else {
        await r.createInvoiceAtomic(
          inv,
          items,
          buktiDpPath: _buktiDp,
          catatKeCashflow: _dpSekarang && _dp > 0,
          rekeningSumber: _rekDp?.nama ?? 'Kas Tunai',
        );
      }
      return invoiceId;
    }, done: draft ? 'Draft disimpan' : 'Invoice dibuat');
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(id)));
    }
  }

  // ───────── tampilan ─────────
  @override
  Widget build(BuildContext context) {
    final c = _cust;
    final m = _margin;
    final alasan = _alasanOwner;
    return GkPage(
      title: widget.dariInvoice == null ? 'Buat invoice' : 'Pesan lagi',
      subtitle: 'Nomor terbit saat disimpan',
      back: true,
      actions: [GkIconButton(icon: Icons.chat_outlined, label: 'Simpan draft lalu kirim penawaran WA', onTap: () => _simpan(draft: true))],
      bottom: StickyBar(children: [
        if (alasan.isNotEmpty) GkBanner(icon: Icons.verified_user_rounded, soft: Soft.red, text: '${alasan.join(' · ')} · perlu persetujuan Owner'),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total invoice', style: tSmall),
              FittedBox(fit: BoxFit.scaleDown, child: Text(rp(_total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
              if (_ppn > 0) Text('${_ppnTermasuk ? 'Termasuk' : 'Sudah ditambah'} PPN ${desimal(_tarifPpn)}% · ${rp(_ppn)}', style: tSmall),
            ]),
          ),
          if (m != null) MarginBadge(m),
        ]),
        Row(children: [
          Expanded(flex: 10, child: GkButton('Simpan draft', kind: BtnKind.outline, onTap: _busy ? null : () => _simpan(draft: true))),
          const SizedBox(width: 12),
          Expanded(
            flex: 14,
            child: GkButton(
              alasan.isEmpty ? 'Konfirmasi' : 'Kirim ke Owner',
              kind: alasan.isEmpty ? BtnKind.filled : BtnKind.ink,
              icon: alasan.isEmpty ? Icons.check_rounded : Icons.send_rounded,
              busy: _busy,
              onTap: () => _simpan(draft: false),
            ),
          ),
        ]),
      ]),
      children: [
        SectionHeader('Customer', action: c == null ? null : 'Ganti', onAction: _bukaCustomer),
        if (c == null)
          GkCard(
            onTap: _bukaCustomer,
            child: Row(children: [
              IconBox(Icons.person_search_rounded),
              SizedBox(width: 12),
              Expanded(child: Text('Pilih customer', style: tB)),
              Icon(Icons.chevron_right_rounded, color: GK.hint),
            ]),
          )
        else ...[
          GkCard(
            child: Row(children: [
              Monogram(namaCustomer(c.id), tone: toneFor(namaCustomer(c.id))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(namaCustomer(c.id), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text([c.namaCustomer, c.phone].whereType<String>().where((s) => s.isNotEmpty).join(' · '), style: tMuted),
                ]),
              ),
              Pill(_termin.label, soft: Soft.gray),
            ]),
          ),
          if (_sumberKebiasaan != null) ...[
            const SizedBox(height: 10),
            GkBanner(icon: Icons.history_rounded, soft: Soft.sky, text: 'Diisi dari $_sumberKebiasaan: harga, sablon, termin. Bisa diubah.'),
          ],
          Padding(padding: EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text('Alamat kirim', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600))),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final a in c.semuaAlamat()) ChoiceTag(a, selected: (_alamat ?? c.alamat.trim()) == a, onTap: () => setState(() => _alamat = a)),
            ChoiceTag('Alamat baru', icon: Icons.add_rounded, selected: false, onTap: _alamatBaru),
          ]),
          if (_alamat != null && _alamat != c.alamat.trim())
            Align(
              alignment: Alignment.centerLeft,
              child: GkButton('Hapus alamat ini', kind: BtnKind.text, small: true, icon: Icons.delete_outline_rounded, onTap: _hapusAlamat),
            ),
        ],
        SectionHeader('Daftar item', trailing: Text('${_baris.length} item', style: tSmall)),
        for (final b in _baris) ...[_kartuBarang(b), const SizedBox(height: 12)],
        if (_baris.isEmpty) ...[
          GkCard(
            child: Column(children: [
              Icon(Icons.inventory_2_outlined, size: 40, color: GK.hint),
              const SizedBox(height: 8),
              Text('Belum ada item', style: tB),
              Text('Ketuk tombol di bawah untuk menambahkan', style: tSmall),
            ]),
          ),
          const SizedBox(height: 12),
        ],
        Row(children: [
          Expanded(child: GkButton('Body', icon: Icons.add_circle_outline_rounded, wide: true, onTap: _bukaBarang)),
          const SizedBox(width: 10),
          Expanded(child: GkButton('Tutup', icon: Icons.add_rounded, kind: BtnKind.outline, wide: true, onTap: () => _bukaBarang(tutup: true))),
        ]),
        if (_jadwal != null) ...[
          SectionHeader('Jadwal produksi', action: 'Lihat jadwal', onAction: () => bukaRute(context, 'production')),
          _kartuJadwal(_jadwal!),
        ],
        const SectionHeader('Pembayaran'),
        _kartuBayar(),
      ],
    );
  }

  /// Kolom TUTUP pada kartu cup: sebelum dipilih satu tombol, sesudahnya jumlah dan harga sendiri (seperti app owner).
  Widget _kolomTutup(_Baris b) {
    final t = b.tutup;
    if (t == null) {
      final opsi = gk.db.store.products.values.where((p) => !p.isArchived && _isTutup(p)).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('TUTUP', style: tBagianKartu),
        const SizedBox(height: 6),
        Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: GK.line, width: 1.5)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              if (opsi.isEmpty) return toast(context, 'Belum ada barang tutup di stok.');
              await _pilihTutup(b, opsi);
              if (mounted) setState(() {});
            },
            child: SizedBox(
              height: 132,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.add_rounded, color: GK.red),
                const SizedBox(height: 4),
                Text('Tutup', style: TextStyle(fontWeight: FontWeight.w700, color: GK.red)),
              ]),
            ),
          ),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text('TUTUP', style: tBagianKartu)),
        GkIconButton(icon: Icons.close_rounded, label: 'Lepas ${t.namaBarang}', onTap: () => setState(() {
              b.tutup = null;
              b.tutupBundling = null;
            })),
      ]),
      Text(t.namaBarang, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800), maxLines: 2, overflow: TextOverflow.ellipsis),
      Text('Stok ${angka(t.stockQty)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.stockQty >= b.qtyTutup ? GK.ok : GK.redDeep)),
      const SizedBox(height: 6),
      GkCounter(label: 'Jumlah (pcs)', value: b.qtyTutup, step: 500, min: 0, format: angka, onChanged: (v) => setState(() => b.qtyTutup = v)),
      const SizedBox(height: 8),
      _KotakHarga(label: 'Harga / pcs', nilai: rp(b.hargaTutup), onTap: () => _ketik(b)),
    ]);
  }

  Widget _kartuBarang(_Baris b) {
    final tersedia = b.p.stockQty;
    final warnaOpsi = gk.setelan.opsiWarna.where((o) => o.aktif).map((o) => o.nama).toList();
    for (final w in b.warna) {
      if (!warnaOpsi.contains(w)) warnaOpsi.add(w);
    }
    // Polos: cup tanpa sablon, diambil langsung dari stok (tidak masuk antrean produksi).
    final cetakOpsi = gk.setelan.opsiCetak.where((o) => o.aktif).map((o) => o.nama).toList();
    if (!cetakOpsi.contains('Polos')) cetakOpsi.insert(0, 'Polos');
    final area = cekAreaCetak(b.ukuranLogo, b.p.areaCetak);
    final mBaris = b.adaModal ? Formatters.marginPersen(b.subtotal, b.modal) : null;
    return GkCard(
      leaf: true,
      footer: Ribbon(label: b.tutup == null ? 'Total' : 'Body ${rp(b.qty * b.harga)} + Tutup ${rp(b.qtyTutup * b.hargaTutup)}', value: rp(b.subtotal), trailing: mBaris == null ? null : MarginBadge(mBaris)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.p.namaBarang, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [
                CodeTag(b.p.kodeBarang),
                if (b.p.material.isNotEmpty) Pill('Material: ${b.p.material}', soft: Soft.gray),
                if (b.p.warna.isNotEmpty) Pill('Warna: ${b.p.warna}', soft: Soft.gray),
                if (b.p.ukuran.isNotEmpty) Pill('Ukuran: ${b.p.ukuran}', soft: Soft.gray),
                if (b.p.moq > 0) Pill('MOQ ${angka(b.p.moq)}', soft: Soft.gray),
              ]),
            ]),
          ),
          GkIconButton(icon: Icons.delete_outline_rounded, label: 'Hapus ${b.p.namaBarang}', onTap: () {
            setState(() => _baris.remove(b));
            _cekJadwal();
          }),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(_isTutup(b.p) ? 'TUTUP' : 'BODY', style: tBagianKartu),
              Text('Stok ${angka(tersedia)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tersedia >= b.qty ? GK.ok : GK.redDeep)),
              const SizedBox(height: 6),
              GkCounter(
                label: 'Jumlah (pcs)',
                value: b.qty,
                step: 500,
                min: 0,
                format: angka,
                onChanged: (v) {
                  setState(() {
                    // Qty tutup ikut qty cup selama belum dibuat berbeda.
                    if (b.tutup != null && b.qtyTutup == b.qty) b.qtyTutup = v;
                    b.qty = v;
                  });
                  _cekJadwal();
                },
              ),
              const SizedBox(height: 8),
              _KotakHarga(label: 'Harga / pcs', nilai: rp(b.harga), onTap: () => _ketik(b)),
            ]),
          ),
          if (!_isTutup(b.p)) ...[const SizedBox(width: 10), Expanded(child: _kolomTutup(b))],
        ]),
        if (b.dibawahMoq) ...[
          const SizedBox(height: 8),
          GkBanner(icon: Icons.error_rounded, soft: Soft.red, text: 'Di bawah MOQ ${angka(b.p.moq)} pcs · konfirmasi butuh persetujuan Owner'),
        ],
        if (tersedia < b.qty) ...[
          const SizedBox(height: 8),
          GkBanner(icon: Icons.inventory_2_outlined, soft: Soft.red, text: 'Stok kurang ${angka(b.qty - tersedia)} pcs · invoice tidak bisa diterbitkan'),
        ],
        const SizedBox(height: 14),
        // Sablon
        const Text('Jenis sablon', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final o in cetakOpsi)
            ChoiceTag(o, selected: b.cetak == o, onTap: () {
              setState(() {
                b.cetak = o;
                if (b.warna.length > b.maksWarna) b.warna = b.warna.take(b.maksWarna).toList();
              });
              _cekJadwal();
            }),
        ]),
        if (b.cetak == 'Polos') ...[
          const SizedBox(height: 10),
          const Note('Polos: tidak disablon, tidak masuk antrean produksi. Langsung siap kirim dari stok setelah pesanan disetujui.'),
        ],
        if (b.cetak != 'Polos') ...[
        const SizedBox(height: 12),
        Text('Warna sablon (maks ${b.maksWarna})', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        Wrap(spacing: 4, children: [
          GkButton('Hapus', kind: BtnKind.text, icon: Icons.delete_outline_rounded, onTap: () => _hapusWarna(b)),
          GkButton('Warna baru', kind: BtnKind.text, icon: Icons.add_rounded, onTap: () => _warnaBaru(b)),
        ]),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final w in warnaOpsi)
            ChoiceTag(w, selected: b.warna.contains(w), onTap: () => setState(() {
                  if (b.warna.contains(w)) {
                    b.warna.remove(w);
                  } else if (b.maksWarna == 1) {
                    b.warna = [w];
                  } else if (b.warna.length < b.maksWarna) {
                    b.warna.add(w);
                  }
                })),
        ]),
        const SizedBox(height: 12),
        Material(
          color: GK.ground,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _desainSheet(b),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                IconBox(Icons.image_rounded, soft: area == null ? Soft.ok : Soft.red, size: 36, tint: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_desain == null ? 'Desain & ukuran logo' : 'Desain terlampir', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    Text(
                      area ??
                          (b.ukuranLogo.isEmpty
                              ? 'Isi ukuran logo untuk cek area cetak${(b.p.areaCetak ?? '').isEmpty ? '' : ' (maks ${b.p.areaCetak} cm)'}'
                              : 'Logo ${b.ukuranLogo} cm · muat area cetak'),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: area == null ? GK.ok : GK.redDeep),
                    ),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: GK.hint),
              ]),
            ),
          ),
        ),
        ],
      ]),
    );
  }

  Widget _kartuJadwal(CekJadwal j) {
    final ok = !j.telat;
    final selesai = j.selesai?.toDateTime();
    final batas = JadwalProduksi.majuHariKerja(DateTime.now(), _deadlinePalingLambatHari, gk.repo.aturanJadwal(gk.db.store.companyProfile));
    final lama = selesai != null && DateTime(selesai.year, selesai.month, selesai.day).isAfter(DateTime(batas.year, batas.month, batas.day));
    return GkCard(
      child: Row(children: [
        IconBox(ok ? Icons.event_available_rounded : Icons.event_busy_rounded, soft: ok ? Soft.ok : Soft.red, size: 44, radius: 14),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              selesai == null ? 'Belum masuk jadwal' : '${ok ? 'Muat' : 'Lewat deadline'} · bisa selesai ${tglHari(selesai)}',
              style: tB,
            ),
            Text(
              '${desimal(j.jamPesanan)} jam produksi${ok ? '' : ' · kurang ${desimal(j.jamKurang)} jam'} · mulai setelah DP',
              style: tSmall,
            ),
            if (gk.repo.isOrderBesar(j.jamPesanan))
              Text('Order besar (> 2 hari kapasitas, ${desimal(j.jamPesanan)} jam): pertimbangkan pecah jadi beberapa lot.', style: TextStyle(fontSize: 12, color: GK.amberMid, fontWeight: FontWeight.w600)),
            if (lama) Text('Lewat $_deadlinePalingLambatHari hari kerja: kabari customer, atau lembur / pecah pesanan.', style: TextStyle(fontSize: 12, color: GK.red)),
          ]),
        ),
      ]),
    );
  }

  Widget _kartuBayar() {
    final rekUtama = gk.rekening.utama;
    return GkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Termin', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final t in Termin.values)
            ChoiceTag(t.label, keterangan: t == Termin.lunas ? rp(_total) : null, selected: _termin == t, onTap: () => setState(() {
                  _termin = t;
                  _dpManual = null;
                  // Tempo biasanya tanpa DP: centang otomatis, tetap bisa dilepas.
                  if (t != Termin.dp && t != Termin.lunas) _tanpaDp = true;
                })),
        ]),
        if (_cust?.bolehTanpaDp == true)
          const Padding(padding: EdgeInsets.only(top: 8), child: Note('Customer ini boleh produksi tanpa DP (izin Owner).'))
        else
          CheckRow(
            title: 'Produksi tanpa DP',
            sub: gk.isOwner ? 'Langsung diproduksi setelah Owner menyetujui pesanan' : 'Pesanan masuk persetujuan Owner dulu, lalu langsung diproduksi',
            value: _tanpaDp,
            onChanged: (v) => setState(() => _tanpaDp = v),
          ),
        const SizedBox(height: 10),
        if (_termin == Termin.dp) ...[
          KV('DP sebelum produksi', _dp > 0 ? '${rp(_dp)} · ${_total > 0 ? (_dp / _total * 100).round() : 0}%' : 'Belum diisi'),
          KV('Pelunasan saat terima', rp(_total - _dp)),
          Align(alignment: Alignment.centerRight, child: GkButton(_dp > 0 ? 'Ubah DP' : 'Isi nominal DP', kind: BtnKind.text, onTap: _ubahDp)),
        ] else ...[
          KV(_termin == Termin.lunas ? 'Dibayar di depan' : 'Ditagih setelah kirim', rp(_total)),
          if (gk.repo.hitungDueDateTermin(Formatters.getCurrentDateStr(), _termin.kode, customer: _cust) case final jt?)
            KV('Jatuh tempo bayar', tglHari(DateTime.fromMillisecondsSinceEpoch(jt))),
        ],
        GkTile(
          title: 'Deadline',
          sub: 'Otomatis +$_deadlineBawaanHari hari kerja, ketuk untuk ubah',
          trailing: Text(tglHari(_deadline), style: tB),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: _deadline, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
            if (d != null) {
              setState(() => _deadline = d);
              _cekJadwal();
            }
          },
        ),
        KV('Rekening tujuan', rekUtama == null ? 'Belum diatur' : '${rekUtama.nama} · Utama'),
        if (namaMarketing().isNotEmpty) ...[
          gkDivider,
          Padding(padding: EdgeInsets.only(top: 10, bottom: 6), child: Text('Marketing (fee otomatis saat lunas)', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600))),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in <String?>[null, ...namaMarketing()])
              ChoiceTag(m ?? 'Tanpa marketing', selected: _marketing == m, onTap: () => setState(() => _marketing = m)),
          ]),
          gap10,
        ],
        if (_termin == Termin.dp || _termin == Termin.lunas) ...[
          gkDivider,
          SwitchRow(
            title: _termin == Termin.lunas ? 'Sudah dibayar sekarang' : 'DP sudah diterima sekarang',
            sub: 'Kalau belum, catat nanti dari detail pesanan',
            value: _dpSekarang,
            onChanged: (v) => setState(() => _dpSekarang = v),
          ),
          if (_dpSekarang) ...[
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final r in gk.rekening.untuk('MASUK')) ChoiceTag(r.nama, selected: _rekDp?.id == r.id, onTap: () => setState(() => _rekDp = r)),
            ]),
            const SizedBox(height: 10),
            if (!(_rekDp?.tunai ?? false))
              if (_buktiDp == null)
                GkButton(
                  'Foto bukti transfer DP',
                  kind: BtnKind.outline,
                  icon: Icons.photo_camera_outlined,
                  small: true,
                  onTap: () async {
                    final p = await ambilFotoBukti(context, judul: 'Bukti DP');
                    if (p != null) setState(() => _buktiDp = p);
                  },
                )
              else
                Row(
                  children: [
                    GkButton(
                      'Lihat Bukti DP',
                      kind: BtnKind.tonal,
                      icon: Icons.zoom_in_rounded,
                      small: true,
                      onTap: () => lihatFotoBukti(context, _buktiDp!, judul: 'Bukti Transfer DP'),
                    ),
                    const SizedBox(width: 8),
                    GkButton(
                      'Ganti',
                      kind: BtnKind.outline,
                      icon: Icons.photo_camera_outlined,
                      small: true,
                      onTap: () async {
                        final p = await ambilFotoBukti(context, judul: 'Bukti DP');
                        if (p != null) setState(() => _buktiDp = p);
                      },
                    ),
                  ],
                ),
          ],
        ],
        Padding(padding: EdgeInsets.symmetric(vertical: 8), child: gkDivider),
        Text('Catatan di invoice', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
        for (final n in gk.setelan.catatan)
          CheckRow(title: n, value: _catatan.contains(n), onChanged: (v) => setState(() => v ? _catatan.add(n) : _catatan.remove(n))),
        const SizedBox(height: 8),
        GkField(label: 'Catatan khusus (opsional)', controller: _catatanKhusus, lines: 2),
      ]),
    );
  }

  // ───────── sheet & dialog ─────────
  Future<void> _ketik(_Baris b) async {
    final q = TextEditingController(text: '${b.qty}');
    final h = TextEditingController(text: b.harga.round().toString());
    final qt = TextEditingController(text: '${b.qtyTutup}');
    final ht = TextEditingController(text: b.hargaTutup.round().toString());
    final ok = await showGkSheet<bool>(
      context,
      title: b.p.namaBarang,
      builder: (context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Two(
          GkField(label: 'Jumlah (pcs)', controller: q, keyboard: TextInputType.number, autofocus: true),
          GkField(label: 'Harga / pcs', controller: h, prefix: 'Rp ', keyboard: TextInputType.number),
        ),
        if (b.tutup != null) ...[
          const SizedBox(height: 14),
          Text('Tutup · ${b.tutup!.namaBarang}', style: tB),
          const SizedBox(height: 8),
          Two(
            GkField(label: 'Jumlah tutup (pcs)', controller: qt, keyboard: TextInputType.number),
            GkField(label: 'Harga tutup / pcs', controller: ht, prefix: 'Rp ', keyboard: TextInputType.number),
          ),
        ],
        const SizedBox(height: 16),
        GkButton('Pakai', wide: true, onTap: () => Navigator.pop(context, true)),
      ]),
    );
    if (ok == true) {
      setState(() {
        final lama = b.qty;
        b.qty = parseAngka(q.text);
        b.harga = parseAngka(h.text).toDouble();
        if (b.tutup != null) {
          final t = parseAngka(qt.text);
          // Jumlah tutup tidak diubah: ikut jumlah cup yang baru.
          b.qtyTutup = t == lama ? b.qty : t;
          b.hargaTutup = parseAngka(ht.text).toDouble();
        }
      });
      _cekJadwal();
    }
  }

  /// Pilih tutup: yang materialnya sama dengan cup dan cocok ukurannya ditaruh paling atas.
  Future<void> _pilihTutup(_Baris b, List<ProductEntity> opsi) async {
    int skor(ProductEntity t) =>
        (t.material.toLowerCase() == b.p.material.toLowerCase() ? 2 : 0) +
        (b.p.ukuran.isNotEmpty && '${t.namaBarang} ${t.ukuran}'.toLowerCase().contains(b.p.ukuran.toLowerCase()) ? 1 : 0);
    final urut = [...opsi]..sort((x, y) => skor(y).compareTo(skor(x)));
    final t = await showGkSheet<ProductEntity>(
      context,
      title: 'Pilih tutup',
      builder: (ctx) => GkList(children: [
        for (final x in urut)
          GkTile(
            leading: IconBox(Icons.layers_outlined, soft: skor(x) >= 2 ? Soft.ok : Soft.gray),
            title: x.namaBarang,
            sub: '${x.kodeBarang} · stok ${angka(x.stockQty)}${skor(x) >= 2 ? ' · cocok' : ''}',
            trailing: b.tutup?.kodeBarang == x.kodeBarang ? Icon(Icons.check_rounded, color: GK.ok) : null,
            onTap: () {
              if (x.stockQty <= 0) return toast(ctx, '${x.namaBarang}: Barang habis');
              Navigator.pop(ctx, x);
            },
          ),
      ]),
    );
    if (t == null) return;
    final baru = b.tutup == null;
    b
      ..tutup = t
      ..tutupBundling = null
      ..qtyTutup = baru ? b.qty : b.qtyTutup
      ..hargaTutup = await _hargaAwal(t);
    await _hitungModal(b);
  }

  Future<void> _ubahDp() async {
    final t = TextEditingController(text: '$_dp');
    final ok = await showGkSheet<bool>(
      context,
      title: 'Jumlah DP',
      builder: (context) => Column(children: [
        GkField(label: 'DP', controller: t, prefix: 'Rp ', keyboard: TextInputType.number, autofocus: true),
        const SizedBox(height: 16),
        GkButton('Pakai', wide: true, onTap: () => Navigator.pop(context, true)),
      ]),
    );
    if (ok == true) setState(() => _dpManual = parseAngka(t.text).clamp(0, _total.round()));
  }

  /// Hapus warna dari daftar warna sablon (pasangan "Warna baru"). Warna dinonaktifkan, pesanan lama tetap menyimpan namanya.
  Future<void> _hapusWarna(_Baris b) async {
    final hapus = await showGkSheet<String>(
      context,
      title: 'Hapus warna dari daftar',
      builder: (context) => GkList(children: [
        for (final o in gk.setelan.opsiWarna.where((o) => o.aktif))
          GkTile(
            title: o.nama,
            trailing: Icon(Icons.delete_outline_rounded, color: GK.red),
            onTap: () => Navigator.pop(context, o.nama),
          ),
      ]),
    );
    if (hapus == null) return;
    await gk.setelan.simpanWarna([
      for (final o in gk.setelan.opsiWarna) o.nama == hapus ? OpsiSablon(o.nama, aktif: false, hex: o.hex) : o,
    ]);
    if (!mounted) return;
    setState(() {
      for (final x in _baris) {
        x.warna.remove(hapus);
      }
    });
    toast(context, 'Warna $hapus dihapus dari daftar.');
  }

  Future<void> _warnaBaru(_Baris b) async {
    final t = TextEditingController();
    final ok = await showGkSheet<bool>(
      context,
      title: 'Warna sablon baru',
      builder: (context) => Column(children: [
        GkField(label: 'Nama warna (mis. Cokelat Kopi 7533C)', controller: t, autofocus: true),
        const SizedBox(height: 10),
        const Note('Warna disimpan di daftar warna dan bisa dipakai pesanan lain.'),
        const SizedBox(height: 16),
        GkButton('Tambah', wide: true, onTap: () => Navigator.pop(context, true)),
      ]),
    );
    final nama = t.text.trim();
    if (ok == true && nama.isNotEmpty) {
      await gk.setelan.tambahWarna(nama);
      setState(() {
        if (b.maksWarna == 1) {
          b.warna = [nama];
        } else if (b.warna.length < b.maksWarna) {
          b.warna.add(nama);
        }
      });
    }
  }

  Future<void> _desainSheet(_Baris b) async {
    final ukuran = TextEditingController(text: b.ukuranLogo);
    await showGkSheet<void>(
      context,
      title: 'Sablon & desain',
      trailing: Text(b.p.namaBarang, style: tSmall),
      builder: (context) => StatefulBuilder(builder: (context, set) {
        final area = cekAreaCetak(ukuran.text, b.p.areaCetak);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkCard(
            leaf: true,
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Text(_desain == null ? 'Belum ada file desain' : 'Desain: ${_desain!.split(RegExp(r'[\\/]')).last}',
                      style: tB, overflow: TextOverflow.ellipsis),
                ),
                GkButton(_desain == null ? 'Upload' : 'Ganti', kind: BtnKind.text, icon: Icons.upload_rounded, onTap: () async {
                  final p = await ambilFotoBukti(context, judul: 'File desain / logo');
                  if (p != null) {
                    setState(() => _desain = p);
                    set(() {});
                  }
                }),
              ]),
              KV('Area cetak maks', (b.p.areaCetak ?? '').isEmpty ? 'belum diisi di barang' : '${b.p.areaCetak} cm'),
            ]),
          ),
          const SizedBox(height: 12),
          GkField(label: 'Ukuran logo (cm), mis. 6x5', controller: ukuran, onChanged: (_) => set(() {})),
          const SizedBox(height: 10),
          if (ukuran.text.trim().isNotEmpty)
            GkBanner(
              icon: area == null ? Icons.check_circle_rounded : Icons.error_rounded,
              soft: area == null ? Soft.ok : Soft.red,
              text: area ?? 'Muat area cetak',
            ),
          const SizedBox(height: 10),
          const Note('Logo baru (belum pernah dicetak untuk customer ini) menambah 2 jam screening di jadwal produksi.', icon: Icons.schedule_rounded),
          const SizedBox(height: 16),
          GkButton('Pakai', wide: true, onTap: () {
            setState(() => b.ukuranLogo = ukuran.text.trim());
            Navigator.pop(context);
          }),
        ]);
      }),
    );
  }

  Future<void> _hapusAlamat() async {
    final c = _cust, a = _alamat;
    if (c == null || a == null) return;
    final baru = await gk.act(context, (r) => r.hapusAlamatCustomer(c.id, a), done: 'Alamat dihapus');
    if (baru != null && mounted) {
      setState(() {
        _cust = baru;
        _alamat = null;
      });
    }
  }

  Future<void> _alamatBaru() async {
    final c = _cust;
    if (c == null) return;
    final t = TextEditingController();
    final ok = await showGkSheet<bool>(
      context,
      title: 'Alamat kirim baru',
      builder: (context) => Column(children: [
        GkField(label: 'Alamat / cabang', controller: t, lines: 2, autofocus: true),
        const SizedBox(height: 16),
        GkButton('Simpan ke customer', wide: true, onTap: () => Navigator.pop(context, true)),
      ]),
    );
    if (ok == true && t.text.trim().isNotEmpty && mounted) {
      final baru = await gk.act(context, (r) => r.addCustomerAddress(c.id, t.text.trim()));
      if (baru != null) {
        setState(() {
          _cust = baru;
          _alamat = t.text.trim();
        });
      }
    }
  }

  Future<void> _bukaCustomer() async {
    final c = await showGkSheet<CustomerEntity>(context, title: 'Pilih customer', builder: (context) => const _PilihCustomer());
    if (c != null) await _pilihCustomer(c);
  }

  Future<void> _bukaBarang({bool tutup = false}) async {
    final dipesan = await gk.repo.stokDipesan();
    if (!mounted) return;
    final dipilih = await showGkSheet<List<ProductEntity>>(
      context,
      title: tutup ? 'Pilih tutup' : 'Pilih body',
      trailing: _cust == null ? null : Text('Harga ${namaCustomer(_cust!.id)}', style: tSmall),
      builder: (context) => _PilihBarang(dipesan: dipesan, barangCustomer: _kebiasaan?.barang ?? const [], tutup: tutup),
    );
    for (final p in dipilih ?? const <ProductEntity>[]) {
      await _tambah(p);
    }
  }
}

class _PilihCustomer extends StatefulWidget {
  const _PilihCustomer();

  @override
  State<_PilihCustomer> createState() => _PilihCustomerState();
}

class _PilihCustomerState extends State<_PilihCustomer> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final semua = gk.repo.getAllCustomers();
    final list = semua
        .where((c) => '${c.namaCustomer} ${c.namaBisnis ?? ''} ${c.phone ?? ''} ${c.lokasi ?? ''}'.toLowerCase().contains(_q.toLowerCase()))
        .take(40)
        .toList();
    return Column(children: [
      GkSearch(hint: 'Cari nama, usaha, WA', onChanged: (v) => setState(() => _q = v)),
      const SizedBox(height: 12),
      if (list.isEmpty)
        Padding(padding: EdgeInsets.all(16), child: Text('Tidak ada customer yang cocok.', style: tMuted))
      else
        GkList(children: [
          for (final c in list)
            GkTile(
              leading: Monogram(namaCustomer(c.id), tone: toneFor(namaCustomer(c.id)), small: true),
              title: namaCustomer(c.id),
              sub: [c.namaCustomer, c.lokasi].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
              onTap: () => Navigator.pop(context, c),
            ),
        ]),
      const SizedBox(height: 12),
      GkButton('Customer baru', kind: BtnKind.outline, icon: Icons.person_add_alt_rounded, wide: true, onTap: () async {
        final c = await showGkSheet<CustomerEntity>(context, title: 'Customer baru', builder: (context) => const _CustomerCepat());
        if (c != null && context.mounted) Navigator.pop(context, c);
      }),
    ]);
  }
}

/// Isian singkat customer baru dari form invoice (lengkapnya di layar Customer).
class _CustomerCepat extends StatefulWidget {
  const _CustomerCepat();

  @override
  State<_CustomerCepat> createState() => _CustomerCepatState();
}

class _CustomerCepatState extends State<_CustomerCepat> {
  final _usaha = TextEditingController(), _nama = TextEditingController(), _wa = TextEditingController();
  final _alamat = TextEditingController(), _kota = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final kota = gk.repo.getAllCustomers().map((c) => c.lokasi?.trim() ?? '').where((k) => k.isNotEmpty).toSet().take(6).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GkField(label: 'Nama usaha', controller: _usaha, autofocus: true, white: true),
      gap10,
      GkField(label: 'Nama kontak', controller: _nama, white: true),
      gap10,
      GkField(label: 'No. WA', controller: _wa, keyboard: TextInputType.phone, white: true),
      gap10,
      GkField(label: 'Alamat', controller: _alamat, lines: 2, white: true),
      gap10,
      GkField(label: 'Kota', controller: _kota, white: true, onChanged: (_) => setState(() {})),
      if (kota.isNotEmpty) ...[
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final k in kota) ChoiceTag(k, selected: _kota.text == k, onTap: () => setState(() => _kota.text = k))]),
      ],
      const SizedBox(height: 16),
      GkButton('Simpan', wide: true, onTap: () async {
        if (_nama.text.trim().isEmpty && _usaha.text.trim().isEmpty) return toast(context, 'Isi nama usaha atau nama kontak.');
        final c = CustomerEntity(
          id: 'CUST-${DateTime.now().millisecondsSinceEpoch}',
          namaCustomer: _nama.text.trim().isEmpty ? _usaha.text.trim() : _nama.text.trim(),
          namaBisnis: _usaha.text.trim().isEmpty ? null : _usaha.text.trim(),
          phone: _wa.text.trim().isEmpty ? null : _wa.text.trim(),
          alamat: _alamat.text.trim(),
          lokasi: _kota.text.trim().isEmpty ? null : _kota.text.trim(),
          createdAt: DateTime.now().millisecondsSinceEpoch,
        );
        final ok = await gk.act(context, (r) async {
          await r.saveCustomer(c);
          return true;
        }, done: 'Customer disimpan');
        if (ok == true && context.mounted) Navigator.pop(context, c);
      }),
    ]);
  }
}

class _PilihBarang extends StatefulWidget {
  const _PilihBarang({required this.dipesan, required this.barangCustomer, this.tutup = false});
  final bool tutup;
  final Map<String, int> dipesan;
  final List<String> barangCustomer;

  @override
  State<_PilihBarang> createState() => _PilihBarangState();
}

class _PilihBarangState extends State<_PilihBarang> {
  String _q = '';
  String? _material;
  final _pilih = <String>{};

  @override
  Widget build(BuildContext context) {
    final semua = gk.repo.getAllProducts().where((p) => p.kategori.toUpperCase() != 'BAHAN PRODUKSI' && (p.kategori.toUpperCase() == 'TUTUP') == widget.tutup).toList();
    // Barang yang pernah dipesan customer ini paling atas.
    semua.sort((a, b) {
      final ia = widget.barangCustomer.indexOf(a.kodeBarang), ib = widget.barangCustomer.indexOf(b.kodeBarang);
      if (ia >= 0 || ib >= 0) return (ia < 0 ? 999 : ia).compareTo(ib < 0 ? 999 : ib);
      return a.namaBarang.compareTo(b.namaBarang);
    });
    final materials = semua.map((p) => p.material).toSet().toList()..sort();
    final list = semua
        .where((p) => (_material == null || p.material == _material) && '${p.namaBarang} ${p.kodeBarang} ${p.ukuran}'.toLowerCase().contains(_q.toLowerCase()))
        .take(60)
        .toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GkSearch(hint: 'Cari nama, kode, ukuran', onChanged: (v) => setState(() => _q = v)),
      const SizedBox(height: 12),
      FilterChips<String?>(items: [(null, 'Semua', null), for (final m in materials) (m, m, null)], value: _material, onChanged: (m) => setState(() => _material = m)),
      const SizedBox(height: 12),
      GkList(children: [
        for (final p in list)
          Opacity(
            opacity: _alasan(p) != null ? 0.55 : 1,
            child: CheckRow(
              title: p.namaBarang,
              sub: _keterangan(p),
              value: _pilih.contains(p.kodeBarang),
              onChanged: (v) {
                final alasan = _alasan(p);
                if (alasan != null) return toast(context, '${p.namaBarang}: $alasan');
                setState(() => v ? _pilih.add(p.kodeBarang) : _pilih.remove(p.kodeBarang));
              },
              trailing: Text(rp(p.hargaJual > 0 ? p.hargaJual : p.harga), style: tB),
            ),
          ),
      ]),
      const SizedBox(height: 10),
      const Note('Tersedia = stok fisik − sudah dipesan pesanan lain yang belum dikirim.'),
      const SizedBox(height: 14),
      GkButton(
        _pilih.isEmpty ? 'Pilih barang' : 'Tambah ${_pilih.length} barang',
        icon: Icons.add_rounded,
        wide: true,
        onTap: _pilih.isEmpty ? null : () => Navigator.pop(context, semua.where((p) => _pilih.contains(p.kodeBarang)).toList()),
      ),
    ]);
  }

  String? _alasan(ProductEntity p) => alasanBarangTidakBisaDipilih(p.stockQty, widget.dipesan[p.kodeBarang] ?? 0, p.moq);

  String _keterangan(ProductEntity p) {
    final pesan = widget.dipesan[p.kodeBarang] ?? 0;
    final tersedia = p.stockQty - pesan;
    final alasan = _alasan(p);
    if (alasan != null) return alasan;
    final kata = tersedia < p.reorderPoint ? 'Menipis · tersedia' : 'Tersedia';
    return '$kata ${angka(tersedia)}${pesan > 0 ? ' · dipesan ${angka(pesan)}' : ''}${p.moq > 0 ? ' · MOQ ${angka(p.moq)}' : ''}';
  }
}

/// Nama kontak bertanda Marketing (penerima fee), seperti marketingList di Kotlin.
List<String> namaMarketing() => (gk.db.store.suppliers.values.where((s) => s.isMarketing).map((s) => s.nama).toList()..sort());


TextStyle get tBagianKartu => TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: GK.muted, letterSpacing: .5);

/// Kotak harga: ketuk untuk mengetik (harga tidak cocok pakai tombol tambah/kurang).
class _KotakHarga extends StatelessWidget {
  const _KotakHarga({required this.label, required this.nilai, required this.onTap});
  final String label, nilai;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Material(
          color: GK.surface,
          shape: StadiumBorder(side: BorderSide(color: GK.line, width: 1.5)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                Expanded(child: Text(nilai, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis)),
                Icon(Icons.edit_outlined, size: 18, color: GK.muted),
              ]),
            ),
          ),
        ),
      ]);
}
