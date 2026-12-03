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
import 'order_detail.dart';

/// Owner 2026-11-09: target 3 hari kerja (libur dan akhir pekan dilewati).
const _deadlineBawaanHari = 3;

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
  late bool _ppnAktif = _profil?.pkp ?? false;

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
  double get _tarifPpn => _ppnAktif ? ((_profil?.tarifPpn ?? 0) > 0 ? _profil!.tarifPpn : 11.0) : 0.0;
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
      final bawaan = terminDariNama(c.terminDefault) ??
          switch (c.terminHari) {
            7 => Termin.tempo7,
            14 => Termin.tempo14,
            30 => Termin.tempo30,
            _ => null,
          };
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
      final h = await gk.repo.hargaBawaanCustomer(c.id, p.kodeBarang);
      if (h > 0) return h;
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

  // ───────── tampilan (Stitch 07_Buat_Invoice_Terpadu) ─────────
  @override
  Widget build(BuildContext context) {
    final c = _cust;
    final alasan = _alasanOwner;
    final piutangCust = c == null
        ? 0.0
        : gk.db.store.invoices.values
            .where((i) => i.customerId == c.id && i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal')
            .fold<double>(0, (a, i) => a + i.remainingAmount.clamp(0, double.infinity));
    final sisaPlafon = c == null ? 0.0 : (c.batasKredit - piutangCust).clamp(0.0, double.infinity);

    Widget dlChip(String label, int hari) {
      final target = JadwalProduksi.majuHariKerja(DateTime.now(), hari, gk.repo.aturanJadwal(gk.db.store.companyProfile));
      final on = _deadline.year == target.year && _deadline.month == target.month && _deadline.day == target.day;
      return SizedBox(
        height: 34,
        child: OutlinedButton(
          onPressed: () {
            setState(() => _deadline = target);
            _cekJadwal();
          },
          style: OutlinedButton.styleFrom(
            backgroundColor: on ? GK.red : GK.segBg,
            foregroundColor: on ? Colors.white : GK.ink,
            side: BorderSide(color: on ? GK.red : GK.line),
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: Text(label, style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: GK.ground,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: GK.surface,
          border: Border(top: BorderSide(color: GK.line)),
          boxShadow: const [BoxShadow(color: Color(0x1018181B), offset: Offset(0, -6), blurRadius: 20)],
        ),
        padding: EdgeInsets.fromLTRB(16, 10, 16, MediaQuery.paddingOf(context).bottom + 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (alasan.isNotEmpty) ...[
              GkBanner(icon: Icons.verified_user_rounded, soft: Soft.red, text: '${alasan.join(' · ')} · perlu persetujuan Owner'),
              const SizedBox(height: 8),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Estimasi Total Invoice', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: GK.muted)),
                Text(
                  rp(_total),
                  style: TextStyle(
                    fontFamily: GK.font,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: GK.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 35,
                  child: SizedBox(
                    height: 46,
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _simpan(draft: true),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: GK.surface,
                        foregroundColor: GK.ink,
                        side: BorderSide(color: GK.line),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Simpan Draft', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 65,
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: _busy ? null : () => _simpan(draft: false),
                      style: FilledButton.styleFrom(
                        backgroundColor: alasan.isEmpty ? GK.red : GK.ink,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(
                              alasan.isEmpty ? 'Terbitkan Invoice' : 'Kirim ke Owner',
                              style: const TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 768),
            child: Column(
              children: [
                Container(
                  constraints: const BoxConstraints(minHeight: 64),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: GK.surface,
                    border: Border(bottom: BorderSide(color: GK.line)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Kembali',
                        onPressed: () => Navigator.maybePop(context),
                        style: IconButton.styleFrom(
                          backgroundColor: GK.segBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: GK.line),
                          ),
                        ),
                        icon: Icon(Icons.arrow_back_rounded, size: 20, color: GK.ink),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Buat Invoice Baru',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink),
                            ),
                            Text(
                              'Nomor INV/IPL terbit otomatis',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: GK.muted),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: GK.amberSoft, borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          'Draft Baru',
                          style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.amber),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                    children: [
                      // Bento Card 1: Customer Mitra, Plafon, Deadline & Tanpa DP
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: GK.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: GK.line),
                          boxShadow: const [BoxShadow(color: Color(0x0D18181B), offset: Offset(0, 6), blurRadius: 16)],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: _bukaCustomer,
                              child: Container(
                                constraints: const BoxConstraints(minHeight: 48),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: GK.segBg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: GK.line),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(color: GK.redSoft, shape: BoxShape.circle),
                                      alignment: Alignment.center,
                                      child: Text(
                                        c == null
                                            ? '?'
                                            : namaCustomer(c.id).trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join(),
                                        style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.red),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        c == null ? 'Pilih Customer Mitra...' : namaCustomer(c.id),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink),
                                      ),
                                    ),
                                    Icon(Icons.expand_more_rounded, size: 20, color: GK.muted),
                                  ],
                                ),
                              ),
                            ),
                            if (c != null) ...[
                              if (_sumberKebiasaan != null) ...[
                                const SizedBox(height: 10),
                                GkBanner(icon: Icons.history_rounded, soft: Soft.sky, text: 'Diisi dari $_sumberKebiasaan: harga, sablon, termin. Bisa diubah.'),
                              ],
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: GK.segBg,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: GK.line),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Plafon Kredit', style: TextStyle(fontSize: 11, color: GK.muted)),
                                          const SizedBox(height: 2),
                                          Text(c.batasKredit > 0 ? rp(c.batasKredit) : 'Tanpa Limit', style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.ink)),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: GK.okSoft,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: GK.ok.withValues(alpha: 0.3)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(c.batasKredit > 0 ? 'Sisa Plafon Aman' : 'Piutang Aktif', style: TextStyle(fontSize: 11, color: GK.okDeep)),
                                          const SizedBox(height: 2),
                                          Text(c.batasKredit > 0 ? rp(sisaPlafon) : rp(piutangCust), style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  showGkSheet<void>(
                                    context,
                                    title: 'Pilih Alamat Kirim',
                                    builder: (ctx) => Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        for (final a in c.semuaAlamat())
                                          ListTile(
                                            dense: true,
                                            title: Text(a, style: tB),
                                            trailing: (_alamat ?? c.alamat.trim()) == a ? Icon(Icons.check_rounded, color: GK.red) : null,
                                            onTap: () {
                                              setState(() => _alamat = a);
                                              Navigator.pop(ctx);
                                            },
                                          ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            GkButton('+ Alamat baru', kind: BtnKind.outline, small: true, onTap: () {
                                              Navigator.pop(ctx);
                                              _alamatBaru();
                                            }),
                                            if (_alamat != null && _alamat != c.alamat.trim()) ...[
                                              const SizedBox(width: 8),
                                              GkButton('Hapus', kind: BtnKind.text, small: true, onTap: () {
                                                Navigator.pop(ctx);
                                                _hapusAlamat();
                                              }),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                                child: Container(
                                  height: 40,
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: GK.segBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: GK.line),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.location_on_outlined, size: 16, color: GK.muted),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          'Kirim: ${(_alamat ?? c.alamat.trim()).isEmpty ? 'Belum ada alamat' : (_alamat ?? c.alamat.trim())}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: GK.ink),
                                        ),
                                      ),
                                      Icon(Icons.expand_more_rounded, size: 18, color: GK.muted),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () async {
                                final d = await showDatePicker(context: context, initialDate: _deadline, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                                if (d != null) {
                                  setState(() => _deadline = d);
                                  _cekJadwal();
                                }
                              },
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
                                    Icon(Icons.calendar_today_rounded, size: 16, color: GK.red),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Deadline Target (DL): ${tglHari(_deadline)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: GK.ink),
                                      ),
                                    ),
                                    Icon(Icons.edit_calendar_rounded, size: 18, color: GK.muted),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(child: dlChip('+3 Hari', 3)),
                                const SizedBox(width: 8),
                                Expanded(child: dlChip('+7 Hari', 7)),
                                const SizedBox(width: 8),
                                Expanded(child: dlChip('+14 Hari', 14)),
                              ],
                            ),
                            if (_jadwal != null && _jadwal!.telat) ...[
                              const SizedBox(height: 8),
                              GkBanner(
                                icon: Icons.event_busy_rounded,
                                soft: Soft.red,
                                text: 'Lewat DL (${desimal(_jadwal!.jamPesanan)} jam produksi)',
                              ),
                            ],
                            if (_termin == Termin.dp && c?.bolehTanpaDp != true) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: GK.segBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: GK.line),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Ajukan Produksi Tanpa DP', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink)),
                                          Text('Memerlukan ACC Owner sebelum masuk mesin', style: TextStyle(fontSize: 11, color: GK.muted)),
                                        ],
                                      ),
                                    ),
                                    Switch(
                                      value: _tanpaDp,
                                      activeThumbColor: GK.red,
                                      onChanged: (v) => setState(() {
                                        _tanpaDp = v;
                                        if (v) _dpSekarang = false;
                                      }),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Bento Card 2: Paket Item Bundling
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: GK.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: GK.line),
                          boxShadow: const [BoxShadow(color: Color(0x0D18181B), offset: Offset(0, 6), blurRadius: 16)],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Paket Item Bundling', style: TextStyle(fontFamily: GK.font, fontSize: 16, fontWeight: FontWeight.w700, color: GK.ink)),
                                InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _bukaBarang,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(color: GK.amberSoft, borderRadius: BorderRadius.circular(12)),
                                    child: Text('+ Tambah SKU', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.amber)),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            for (final b in _baris) ...[_kartuBarang(b), const SizedBox(height: 12)],
                            if (_baris.isEmpty) ...[
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: GK.line)),
                                child: Column(
                                  children: [
                                    Icon(Icons.inventory_2_outlined, size: 36, color: GK.hint),
                                    const SizedBox(height: 8),
                                    Text('Belum ada item', style: tB),
                                    Text('Ketuk tombol di bawah untuk menambahkan', style: tSmall),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(child: GkButton('Body', icon: Icons.add_circle_outline_rounded, wide: true, onTap: _bukaBarang)),
                                  const SizedBox(width: 10),
                                  Expanded(child: GkButton('Tutup', icon: Icons.add_rounded, kind: BtnKind.outline, wide: true, onTap: () => _bukaBarang(tutup: true))),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            // Editable Invoice Note Section with 3 Default Presets (Stitch 07)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Catatan / Note Invoice', style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink)),
                                Text('Edit teks bebas', style: TextStyle(fontSize: 11, color: GK.muted)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                for (final preset in const [
                                  ('Note Produksi', 'Acc desain sablon sebelum naik mesin. Toleransi produksi ±3%.'),
                                  ('Note Syarat DP', 'DP minimal 50% wajib masuk sebelum antrean mesin sablon dijadwalkan.'),
                                  ('Note Packing', 'Packing dus standar dengan segel plastik dalam.'),
                                ]) ...[
                                  Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.only(right: preset.$1 == 'Note Packing' ? 0 : 6),
                                      child: SizedBox(
                                        height: 32,
                                        child: OutlinedButton(
                                          onPressed: () => setState(() => _catatanKhusus.text = preset.$2),
                                          style: OutlinedButton.styleFrom(
                                            backgroundColor: _catatanKhusus.text == preset.$2 ? GK.red : GK.segBg,
                                            foregroundColor: _catatanKhusus.text == preset.$2 ? Colors.white : GK.ink,
                                            side: BorderSide(color: _catatanKhusus.text == preset.$2 ? GK.red : GK.line),
                                            padding: const EdgeInsets.symmetric(horizontal: 6),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                          ),
                                          child: Text(preset.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700)),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: GK.surface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: GK.line),
                              ),
                              child: TextField(
                                controller: _catatanKhusus,
                                maxLines: 2,
                                style: TextStyle(fontSize: 12, color: GK.ink),
                                decoration: InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  hintText: 'Tulis catatan khusus untuk invoice ini...',
                                  hintStyle: TextStyle(fontSize: 12, color: GK.muted),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(color: GK.okSoft, borderRadius: BorderRadius.circular(12)),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('Subtotal Paket Item', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: GK.okDeep)),
                                  Text(rp(_subtotal), style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.okDeep)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _kartuBayar(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Kolom TUTUP pada kartu cup: Stitch 07 Dual-Column Bundling right card.
  Widget _kolomTutup(_Baris b) {
    final t = b.tutup;
    if (t == null) {
      final opsi = gk.db.store.products.values.where((p) => !p.isArchived && _isTutup(p)).toList();
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          if (opsi.isEmpty) return toast(context, 'Belum ada barang tutup di stok.');
          await _pilihTutup(b, opsi);
          if (mounted) setState(() {});
        },
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: GK.segBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GK.line),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(99)),
                  child: Text('Tutup / Lid', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
                ),
              ),
              const SizedBox(height: 18),
              Icon(Icons.add_circle_outline_rounded, color: GK.red, size: 22),
              const SizedBox(height: 4),
              Text('Tutup', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.red)),
              const SizedBox(height: 18),
            ],
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GK.segBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GK.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(99)),
                child: Text('Tutup / Lid', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
              ),
              GestureDetector(
                onTap: () => setState(() {
                  b.tutup = null;
                  b.tutupBundling = null;
                }),
                child: Icon(Icons.close_rounded, size: 16, color: GK.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(t.namaBarang, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink)),
          Text('Stok ${angka(t.stockQty)}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: t.stockQty >= b.qtyTutup ? GK.okDeep : GK.redDeep)),
          const SizedBox(height: 8),
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: GK.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: GK.line),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: () => setState(() => b.qtyTutup = (b.qtyTutup - 500).clamp(0, 9999999)),
                  child: Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(7)),
                    child: Text('−', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                  ),
                ),
                GestureDetector(
                  onTap: () => _ketik(b),
                  child: Text(angka(b.qtyTutup), style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink)),
                ),
                InkWell(
                  onTap: () => setState(() => b.qtyTutup += 500),
                  child: Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(7)),
                    child: Text('+', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            onTap: () => _ketik(b),
            child: Text('${rp(b.hargaTutup)} / pcs', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted)),
          ),
        ],
      ),
    );
  }

  Widget _kartuBarang(_Baris b) {
    final tersedia = b.p.stockQty;
    final warnaOpsi = gk.setelan.opsiWarna.where((o) => o.aktif).map((o) => o.nama).toList();
    for (final w in b.warna) {
      if (!warnaOpsi.contains(w)) warnaOpsi.add(w);
    }
    final cetakOpsi = gk.setelan.opsiCetak.where((o) => o.aktif).map((o) => o.nama).toList();
    if (!cetakOpsi.contains('Polos')) cetakOpsi.insert(0, 'Polos');
    final isPolos = b.cetak == 'Polos';
    final area = cekAreaCetak(b.ukuranLogo, b.p.areaCetak);
    final mBaris = b.adaModal ? Formatters.marginPersen(b.subtotal, b.modal) : null;

    Color inkColor(String nama) {
      final s = nama.toLowerCase();
      if (s.contains('merah') || s.contains('red') || s.contains('crimson')) return GK.red;
      if (s.contains('biru') || s.contains('blue') || s.contains('navy')) return GK.sky;
      if (s.contains('hijau') || s.contains('green')) return GK.ok;
      if (s.contains('kuning') || s.contains('emas') || s.contains('gold') || s.contains('amber')) return GK.amberMid;
      return GK.ink;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_baris.length > 1) ...[
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    CodeTag(b.p.kodeBarang),
                    if (mBaris != null) MarginBadge(mBaris),
                  ],
                ),
              ),
              GkIconButton(
                icon: Icons.delete_outline_rounded,
                label: 'Hapus ${b.p.namaBarang}',
                onTap: () {
                  setState(() => _baris.remove(b));
                  _cekJadwal();
                },
              ),
            ],
          ),
          if (_termin != Termin.dp && _termin != Termin.lunas) ...[
            const SizedBox(height: 8),
            () {
              final dueMillis = gk.repo.hitungDueDateTermin(Formatters.getCurrentDateStr(), _termin.kode, customer: _cust);
              if (dueMillis == null) return const SizedBox.shrink();
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Jatuh tempo bayar', style: TextStyle(fontSize: 11.5, color: GK.muted)),
                  Text(
                    tglHari(DateTime.fromMillisecondsSinceEpoch(dueMillis)),
                    style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                ],
              );
            }(),
          ],
          const SizedBox(height: 10),
        ],
        IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: GK.segBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: GK.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: GK.surface, borderRadius: BorderRadius.circular(99)),
                              child: Text(_isTutup(b.p) ? 'Tutup' : 'Body Cup', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: GK.muted)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: tersedia >= b.qty ? GK.okSoft : GK.redSoft, borderRadius: BorderRadius.circular(99)),
                              child: Text('Stok ${angka(tersedia)}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: tersedia >= b.qty ? GK.okDeep : GK.red)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(b.p.namaBarang, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink)),
                        const SizedBox(height: 8),
                        Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: GK.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: GK.line),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    final nv = (b.qty - 500).clamp(0, 9999999);
                                    if (b.tutup != null && b.qtyTutup == b.qty) b.qtyTutup = nv;
                                    b.qty = nv;
                                  });
                                  _cekJadwal();
                                },
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(7)),
                                  child: Text('−', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => _ketik(b),
                                child: Text(angka(b.qty), style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: GK.ink)),
                              ),
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    final nv = b.qty + 500;
                                    if (b.tutup != null && b.qtyTutup == b.qty) b.qtyTutup = nv;
                                    b.qty = nv;
                                  });
                                  _cekJadwal();
                                },
                                child: Container(
                                  width: 26,
                                  height: 26,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: GK.segBg, borderRadius: BorderRadius.circular(7)),
                                  child: Text('+', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () => _ketik(b),
                          child: Text('${rp(b.harga)} / pcs', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted)),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!_isTutup(b.p)) ...[const SizedBox(width: 8), Expanded(child: _kolomTutup(b))],
              ],
            ),
          ),
          if (b.dibawahMoq) ...[
            const SizedBox(height: 8),
            GkBanner(icon: Icons.error_rounded, soft: Soft.red, text: 'Di bawah MOQ ${angka(b.p.moq)} pcs · konfirmasi butuh persetujuan Owner'),
          ],
          if (tersedia < b.qty) ...[
            const SizedBox(height: 8),
            GkBanner(icon: Icons.inventory_2_outlined, soft: Soft.red, text: 'Stok kurang ${angka(b.qty - tersedia)} pcs · invoice tidak bisa diterbitkan'),
          ],
          const SizedBox(height: 12),
          Container(
            height: 42,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: GK.grid, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      final sablon = cetakOpsi.firstWhere((o) => o != 'Polos', orElse: () => 'Sablon 1 Warna');
                      setState(() {
                        b.cetak = sablon;
                        if (b.warna.length > b.maksWarna) b.warna = b.warna.take(b.maksWarna).toList();
                      });
                      _cekJadwal();
                    },
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: !isPolos ? GK.red : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Sablon Custom',
                        style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: !isPolos ? FontWeight.w700 : FontWeight.w500, color: !isPolos ? Colors.white : GK.muted),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => b.cetak = 'Polos');
                      _cekJadwal();
                    },
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isPolos ? GK.red : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Cup Polos (Bypass)',
                        style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: isPolos ? FontWeight.w700 : FontWeight.w500, color: isPolos ? Colors.white : GK.muted),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isPolos) ...[
            const SizedBox(height: 8),
            const Note('Polos: tidak disablon, langsung siap kirim dari stok setelah pesanan disetujui.'),
          ],
          if (!isPolos) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (final n in const [1, 2, 3, 4]) ...[
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: n == 4 ? 0 : 6),
                      child: SizedBox(
                        height: 36,
                        child: OutlinedButton(
                          onPressed: () {
                            final match = cetakOpsi.firstWhere(
                              (o) => o.contains('$n'),
                              orElse: () => n == 1 ? 'Sablon 1 Warna' : 'Sablon $n Warna',
                            );
                            setState(() {
                              b.cetak = match;
                              if (b.warna.length > b.maksWarna) b.warna = b.warna.take(b.maksWarna).toList();
                            });
                            _cekJadwal();
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor: b.maksWarna == n ? GK.red : GK.segBg,
                            foregroundColor: b.maksWarna == n ? Colors.white : GK.ink,
                            side: BorderSide(color: b.maksWarna == n ? GK.red : GK.line),
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text('$n Warna', style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: b.maksWarna == n ? FontWeight.w700 : FontWeight.w500)),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                showGkSheet<void>(
                  context,
                  title: 'Warna Tinta Sablon (maks ${b.maksWarna})',
                  builder: (ctx) => StatefulBuilder(
                    builder: (ctx, setSheet) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final w in warnaOpsi)
                              ChoiceTag(
                                w,
                                selected: b.warna.contains(w),
                                onTap: () {
                                  setState(() {
                                    if (b.warna.contains(w)) {
                                      b.warna.remove(w);
                                    } else if (b.maksWarna == 1) {
                                      b.warna = [w];
                                    } else if (b.warna.length < b.maksWarna) {
                                      b.warna.add(w);
                                    }
                                  });
                                  setSheet(() {});
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            GkButton('Hapus warna', kind: BtnKind.text, icon: Icons.delete_outline_rounded, onTap: () {
                              Navigator.pop(ctx);
                              _hapusWarna(b);
                            }),
                            const Spacer(),
                            GkButton('+ Warna baru', kind: BtnKind.outline, small: true, onTap: () {
                              Navigator.pop(ctx);
                              _warnaBaru(b);
                            }),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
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
                    if (b.warna.isNotEmpty) ...[
                      for (var i = 0; i < b.warna.length; i++)
                        Transform.translate(
                          offset: Offset(i * -4.0, 0),
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: inkColor(b.warna[i]),
                              shape: BoxShape.circle,
                              border: Border.all(color: GK.surface, width: 1.5),
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        'Warna Tinta Sablon (${b.warna.length} dipilih)',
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
            if (b.warna.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final w in b.warna)
                    InkWell(
                      borderRadius: BorderRadius.circular(99),
                      onTap: () => setState(() => b.warna.remove(w)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: GK.redSoft,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: GK.line),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(width: 8, height: 8, decoration: BoxDecoration(color: inkColor(w), shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Text(w, style: TextStyle(fontFamily: GK.font, fontSize: 11, fontWeight: FontWeight.w700, color: GK.red)),
                            const SizedBox(width: 4),
                            Icon(Icons.close_rounded, size: 13, color: GK.red),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: GK.segBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: GK.line),
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 60,
                    decoration: BoxDecoration(
                      color: GK.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: GK.line),
                    ),
                    child: CustomPaint(
                      painter: _Cup3dPreviewPainter([for (final w in b.warna) inkColor(w)]),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(child: Text('Pratinjau 3D Cup & Tinta', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink))),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: GK.redSoft, borderRadius: BorderRadius.circular(99)),
                              child: Text(b.cetak, style: TextStyle(fontFamily: GK.font, fontSize: 9.5, fontWeight: FontWeight.w700, color: GK.red)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${b.warna.length} Lapisan Tinta · ${b.ukuranLogo.isEmpty ? 'Posisi Tengah 360°' : 'Logo ${b.ukuranLogo} cm'}',
                          style: TextStyle(fontSize: 11, color: GK.muted),
                        ),
                      ],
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
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: GK.segBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: GK.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Area Cetak', style: TextStyle(fontSize: 10.5, color: GK.muted)),
                        Text(
                          (b.p.areaCetak ?? '').isEmpty ? 'Standar Cup' : 'Maks ${b.p.areaCetak} cm',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _desainSheet(b),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                      decoration: BoxDecoration(
                        color: GK.segBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: area == null ? GK.line : GK.red),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_photo_alternate_outlined, size: 17, color: area == null ? GK.red : GK.redDeep),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _desain == null ? '+ Desain Sablon' : 'Desain Ada',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: area == null ? GK.red : GK.redDeep),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
    );
  }

  Widget _kartuBayar() {
    final rekUtama = _rekDp ?? gk.rekening.utama;
    final bayarAwal = _termin == Termin.lunas ? _total : (_termin == Termin.dp ? _dp.toDouble() : 0.0);
    final sisaTagihan = (_total - bayarAwal).clamp(0.0, double.infinity);
    final ppnNilai = _ppn;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GK.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GK.line),
        boxShadow: const [BoxShadow(color: Color(0x0D18181B), offset: Offset(0, 6), blurRadius: 16)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Gunakan PPN 11% (Faktur Pajak)', style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w600, color: GK.ink)),
              ),
              Switch.adaptive(
                value: _ppnAktif,
                activeTrackColor: GK.red,
                onChanged: (v) => setState(() => _ppnAktif = v),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: GK.segBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: GK.line),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Diskon (Rp)', style: TextStyle(fontSize: 12, color: GK.muted)),
                Text('Rp 0', style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.ink)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Subtotal', style: TextStyle(fontSize: 11, color: GK.muted)),
                    Text(rp(_subtotal), style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_ppnAktif ? 'PPN ${_tarifPpn.toStringAsFixed(0)}%' : 'PPN (Non-PKP)', style: TextStyle(fontSize: 11, color: GK.muted)),
                    Text(rp(ppnNilai), style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w700, color: GK.ink)),
                  ],
                ),
              ),
            ],
          ),
          if (_termin != Termin.dp && _termin != Termin.lunas) ...[
            const SizedBox(height: 8),
            () {
              final dueMillis = gk.repo.hitungDueDateTermin(Formatters.getCurrentDateStr(), _termin.kode, customer: _cust);
              if (dueMillis == null) return const SizedBox.shrink();
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Jatuh tempo bayar', style: TextStyle(fontSize: 11.5, color: GK.muted)),
                  Text(
                    tglHari(DateTime.fromMillisecondsSinceEpoch(dueMillis)),
                    style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                ],
              );
            }(),
          ],
          const SizedBox(height: 10),
          Container(height: 1, color: GK.line),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Total Tagihan', style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.ink)),
              Text(rp(_total), style: TextStyle(fontFamily: GK.font, fontSize: 18, fontWeight: FontWeight.w800, color: GK.ink)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final opt in [
                ('Tanpa DP', 0.0),
                ('DP 30%', 0.3),
                ('DP 50%', 0.5),
                ('Lunas 100%', 1.0),
              ]) ...[
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: opt.$1 == 'Lunas 100%' ? 0 : 6),
                    child: SizedBox(
                      height: 36,
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() {
                            if (opt.$2 == 0) {
                              _termin = Termin.dp;
                              _dpManual = 0;
                              _tanpaDp = true;
                            } else if (opt.$2 == 1.0) {
                              _termin = Termin.lunas;
                              _dpManual = null;
                              _tanpaDp = false;
                            } else {
                              _termin = Termin.dp;
                              _dpManual = (_total * opt.$2).round();
                              _tanpaDp = false;
                            }
                          });
                        },
                        style: OutlinedButton.styleFrom(
                          backgroundColor: ((opt.$2 == 1.0 && _termin == Termin.lunas) ||
                                  (opt.$2 == 0.0 && _termin == Termin.dp && _dp == 0) ||
                                  (opt.$2 > 0 && opt.$2 < 1 && _termin == Termin.dp && (_dp - (_total * opt.$2).round()).abs() < 10))
                              ? GK.red
                              : GK.segBg,
                          foregroundColor: ((opt.$2 == 1.0 && _termin == Termin.lunas) ||
                                  (opt.$2 == 0.0 && _termin == Termin.dp && _dp == 0) ||
                                  (opt.$2 > 0 && opt.$2 < 1 && _termin == Termin.dp && (_dp - (_total * opt.$2).round()).abs() < 10))
                              ? Colors.white
                              : GK.ink,
                          side: BorderSide(color: GK.line),
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text(opt.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: GK.font, fontSize: 10.5, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () {
              showGkSheet<void>(
                context,
                title: 'Pilih Termin Pembayaran',
                builder: (ctx) => Column(
                  children: [
                    for (final t in Termin.values)
                      ListTile(
                        dense: true,
                        title: Text(t.label, style: tB),
                        trailing: _termin == t ? Icon(Icons.check_rounded, color: GK.red) : null,
                        onTap: () {
                          setState(() {
                            _termin = t;
                            _dpManual = null;
                            if (t != Termin.dp && t != Termin.lunas) _tanpaDp = true;
                          });
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              );
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: GK.segBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: GK.line),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Termin: ${_termin.label}', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w600, color: GK.ink)),
                  Icon(Icons.expand_more_rounded, size: 18, color: GK.muted),
                ],
              ),
            ),
          ),
          if (_termin != Termin.dp && _termin != Termin.lunas) ...[
            const SizedBox(height: 8),
            () {
              final dueMillis = gk.repo.hitungDueDateTermin(Formatters.getCurrentDateStr(), _termin.kode, customer: _cust);
              if (dueMillis == null) return const SizedBox.shrink();
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Jatuh tempo bayar', style: TextStyle(fontSize: 11.5, color: GK.muted)),
                  Text(
                    tglHari(DateTime.fromMillisecondsSinceEpoch(dueMillis)),
                    style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                ],
              );
            }(),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _termin == Termin.dp ? _ubahDp : null,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 50),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: GK.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: GK.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('Nominal Bayar (Rp)', style: TextStyle(fontSize: 10, color: GK.muted)),
                        Text(rp(bayarAwal), style: TextStyle(fontFamily: GK.font, fontSize: 13, fontWeight: FontWeight.w700, color: GK.ink)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () {
                    final opsi = gk.rekening.untuk('MASUK');
                    if (opsi.isEmpty) return;
                    showGkSheet<void>(
                      context,
                      title: 'Pilih Rekening Tujuan',
                      builder: (ctx) => Column(
                        children: [
                          for (final r in opsi)
                            ListTile(
                              dense: true,
                              title: Text(r.nama, style: tB),
                              trailing: _rekDp?.id == r.id ? Icon(Icons.check_rounded, color: GK.red) : null,
                              onTap: () {
                                setState(() {
                                  _rekDp = r;
                                  _dpSekarang = true;
                                });
                                Navigator.pop(ctx);
                              },
                            ),
                        ],
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 50),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: GK.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: GK.line),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: GK.sky, borderRadius: BorderRadius.circular(6)),
                          child: const Text('BANK', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white)),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            rekUtama?.nama ?? 'Pilih Bank',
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
          if (_termin != Termin.dp && _termin != Termin.lunas) ...[
            const SizedBox(height: 8),
            () {
              final dueMillis = gk.repo.hitungDueDateTermin(Formatters.getCurrentDateStr(), _termin.kode, customer: _cust);
              if (dueMillis == null) return const SizedBox.shrink();
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Jatuh tempo bayar', style: TextStyle(fontSize: 11.5, color: GK.muted)),
                  Text(
                    tglHari(DateTime.fromMillisecondsSinceEpoch(dueMillis)),
                    style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                ],
              );
            }(),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF2F4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: GK.red.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Sisa Tagihan Belum Lunas', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.red)),
                Text(rp(sisaTagihan), style: TextStyle(fontFamily: GK.font, fontSize: 14.5, fontWeight: FontWeight.w800, color: GK.red)),
              ],
            ),
          ),
          if (_termin != Termin.dp && _termin != Termin.lunas) ...[
            const SizedBox(height: 8),
            () {
              final dueMillis = gk.repo.hitungDueDateTermin(Formatters.getCurrentDateStr(), _termin.kode, customer: _cust);
              if (dueMillis == null) return const SizedBox.shrink();
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Jatuh tempo bayar', style: TextStyle(fontSize: 11.5, color: GK.muted)),
                  Text(
                    tglHari(DateTime.fromMillisecondsSinceEpoch(dueMillis)),
                    style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                ],
              );
            }(),
          ],
          const SizedBox(height: 10),
          if (_buktiDp == null)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final p = await ambilFotoBukti(context, judul: 'Bukti DP');
                if (p != null) {
                  setState(() {
                    _buktiDp = p;
                    _dpSekarang = true;
                  });
                }
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: GK.segBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GK.line),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.upload_file_outlined, size: 18, color: GK.red),
                    const SizedBox(width: 8),
                    Text('+ Upload Bukti Transfer (Opsional)', style: TextStyle(fontFamily: GK.font, fontSize: 12, fontWeight: FontWeight.w700, color: GK.ink)),
                  ],
                ),
              ),
            )
          else
            Row(
              children: [
                GkButton('Lihat Bukti DP', kind: BtnKind.tonal, icon: Icons.zoom_in_rounded, small: true, onTap: () => lihatFotoBukti(context, _buktiDp!, judul: 'Bukti Transfer DP')),
                const SizedBox(width: 8),
                GkButton('Ganti', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, small: true, onTap: () async {
                  final p = await ambilFotoBukti(context, judul: 'Bukti DP');
                  if (p != null) setState(() => _buktiDp = p);
                }),
              ],
            ),
          if (namaMarketing().isNotEmpty || _termin == Termin.dp || _termin == Termin.lunas || gk.setelan.catatan.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  showGkSheet<void>(
                    context,
                    title: 'Opsi Tambahan Invoice',
                    builder: (ctx) => StatefulBuilder(
                      builder: (ctx, setSheet) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (namaMarketing().isNotEmpty) ...[
                            Text('Marketing (fee otomatis saat lunas)', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 6),
                            Wrap(spacing: 6, runSpacing: 6, children: [
                              for (final m in <String?>[null, ...namaMarketing()])
                                ChoiceTag(m ?? 'Tanpa marketing', selected: _marketing == m, onTap: () {
                                  setState(() => _marketing = m);
                                  setSheet(() {});
                                }),
                            ]),
                            const SizedBox(height: 12),
                          ],
                          if (_termin == Termin.dp || _termin == Termin.lunas) ...[
                            SwitchRow(
                              title: _termin == Termin.lunas ? 'Sudah dibayar sekarang' : 'DP sudah diterima sekarang',
                              sub: 'Kalau belum, catat nanti dari detail pesanan',
                              value: _dpSekarang,
                              onChanged: (v) {
                                setState(() => _dpSekarang = v);
                                setSheet(() {});
                              },
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (gk.setelan.catatan.isNotEmpty) ...[
                            Text('Template catatan bawaan', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                            for (final n in gk.setelan.catatan)
                              CheckRow(
                                title: n,
                                value: _catatan.contains(n),
                                onChanged: (v) {
                                  setState(() => v ? _catatan.add(n) : _catatan.remove(n));
                                  setSheet(() {});
                                },
                              ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text('Opsi Tambahan (Marketing & Template)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: GK.muted)),
                ),
              ),
            ),
          ],
        ],
      ),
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
          if (_termin != Termin.dp && _termin != Termin.lunas) ...[
            const SizedBox(height: 8),
            () {
              final dueMillis = gk.repo.hitungDueDateTermin(Formatters.getCurrentDateStr(), _termin.kode, customer: _cust);
              if (dueMillis == null) return const SizedBox.shrink();
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Jatuh tempo bayar', style: TextStyle(fontSize: 11.5, color: GK.muted)),
                  Text(
                    tglHari(DateTime.fromMillisecondsSinceEpoch(dueMillis)),
                    style: TextStyle(fontFamily: GK.font, fontSize: 11.5, fontWeight: FontWeight.w700, color: GK.ink),
                  ),
                ],
              );
            }(),
          ],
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

class _Cup3dPreviewPainter extends CustomPainter {
  _Cup3dPreviewPainter(this.inks);
  final List<Color> inks;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = Path()
      ..moveTo(w * 0.22, h * 0.22)
      ..lineTo(w * 0.30, h * 0.84)
      ..quadraticBezierTo(w * 0.50, h * 0.90, w * 0.70, h * 0.84)
      ..lineTo(w * 0.78, h * 0.22)
      ..close();
    final grad = const LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [Color(0xFFE2E8F0), Color(0xFFFFFFFF), Color(0xFFCBD5E1)],
    ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(body, Paint()..shader = grad);
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final rim = Rect.fromCenter(center: Offset(w * 0.50, h * 0.20), width: w * 0.58, height: h * 0.10);
    canvas.drawOval(rim, Paint()..color = const Color(0xFFF8FAFC));
    canvas.drawOval(
      rim,
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    if (inks.isNotEmpty) {
      final band1 = Path()
        ..moveTo(w * 0.26, h * 0.44)
        ..quadraticBezierTo(w * 0.50, h * 0.50, w * 0.74, h * 0.44)
        ..lineTo(w * 0.72, h * 0.56)
        ..quadraticBezierTo(w * 0.50, h * 0.62, w * 0.28, h * 0.56)
        ..close();
      canvas.drawPath(band1, Paint()..color = inks[0]);
    }
    if (inks.length > 1) {
      final band2 = Path()
        ..moveTo(w * 0.28, h * 0.59)
        ..quadraticBezierTo(w * 0.50, h * 0.65, w * 0.72, h * 0.59)
        ..lineTo(w * 0.71, h * 0.66)
        ..quadraticBezierTo(w * 0.50, h * 0.72, w * 0.29, h * 0.66)
        ..close();
      canvas.drawPath(band2, Paint()..color = inks[1]);
    }
  }

  @override
  bool shouldRepaint(covariant _Cup3dPreviewPainter oldDelegate) => true;
}
