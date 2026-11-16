// Kontak (artboard H-*): customer, prospek, supplier — daftar, detail, form.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/akuntansi.dart' show normalTanggal;
import '../../core/entities.dart';
import '../../core/helpers.dart' show TAHAP_PROSPEK, galeriDesain;
import '../../core/indopack_repository.dart';
import '../../core/laporan_excel.dart';
import '../../core/pdf_service.dart';
import '../../core/tindak_lanjut.dart';
import 'tindak_lanjut.dart' show TugasSection;
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import '../nav.dart';
import '../widgets.dart';
import 'wilayah_sheet.dart' show TombolWilayah;
import 'buat_invoice.dart' show Termin, TerminX, namaMarketing, terminDariNama;
import 'ekspor.dart' show bagikanXlsx;
import 'invoices.dart' show KartuInvoice;
import 'uang.dart' show nomorWa;

Future<void> bukaWa(BuildContext context, String? hp, [String teks = '']) async {
  final n = nomorWa(hp);
  if (n.isEmpty) return toast(context, 'Nomor WA belum diisi.');
  await launchUrl(Uri.parse('https://wa.me/$n${teks.isEmpty ? '' : '?text=${Uri.encodeComponent(teks)}'}'), mode: LaunchMode.externalApplication);
}

bool _aktif(InvoiceEntity i) => i.statusApproval == 'Disetujui' && i.statusPesanan.toLowerCase() != 'batal';

List<InvoiceEntity> _invoicesCustomer(String id) =>
    gk.db.store.invoices.values.where((i) => i.customerId == id).toList()..sort((a, b) => normalTanggal(b.tanggal).compareTo(normalTanggal(a.tanggal)));

double _piutang(String id) => _invoicesCustomer(id).where(_aktif).fold(0.0, (a, i) => a + i.remainingAmount.clamp(0, double.infinity));

/// Hari sejak pesanan terakhir (null = belum pernah pesan).
int? _hariSejak(String id) {
  final last = _invoicesCustomer(id).where(_aktif).firstOrNull;
  final d = parseTgl(normalTanggal(last?.tanggal ?? ''));
  return d == null ? null : DateTime.now().difference(d).inDays;
}

/// Jarak rata-rata antar pesanan dalam hari (butuh ≥ 2 pesanan).
int? _jedaRata(String id) {
  final t = _invoicesCustomer(id).where(_aktif).map((i) => parseTgl(normalTanggal(i.tanggal))).whereType<DateTime>().toList();
  if (t.length < 2) return null;
  return (t.first.difference(t.last).inDays / (t.length - 1)).round();
}

String _namaTampil(CustomerEntity c) => (c.namaBisnis ?? '').trim().isNotEmpty ? c.namaBisnis!.trim() : c.namaCustomer;

// ───────────────────────── Customer ─────────────────────────

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _q = '', _f = 'Semua';

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.customers.values.toList()..sort((a, b) => _namaTampil(a).toLowerCase().compareTo(_namaTampil(b).toLowerCase()));
        final piutang = {for (final c in semua) c.id: _piutang(c.id)};
        bool repeat(CustomerEntity c) {
          final h = _hariSejak(c.id), j = _jedaRata(c.id);
          return h != null && j != null && h >= j && h <= 90;
        }

        bool tidakAktif(CustomerEntity c) => (_hariSejak(c.id) ?? 999) > 90;
        final q = _q.toLowerCase();
        final list = semua.where((c) {
          if (q.isNotEmpty && !'${c.namaCustomer} ${c.namaBisnis ?? ''} ${c.phone ?? ''}'.toLowerCase().contains(q)) return false;
          return switch (_f) { 'Punya piutang' => piutang[c.id]! > 0, 'Waktunya repeat' => repeat(c), 'Tidak aktif' => tidakAktif(c), _ => true };
        }).toList();
        final nPiutang = semua.where((c) => piutang[c.id]! > 0).length;
        return GkPage(
          title: 'Customer',
          subtitle: '${semua.where((c) => !tidakAktif(c)).length} aktif · $nPiutang punya piutang',
          back: true,
          actions: [GkIconButton(icon: Icons.campaign_outlined, label: 'Prospek', onTap: () => bukaRute(context, 'prospek'))],
          bottom: StickyBar(children: [GkButton('Customer baru', icon: Icons.person_add_alt_1_rounded, wide: true, onTap: () => bukaRute(context, 'customer_baru'))]),
          children: [
            GkSearch(hint: 'Cari nama, PIC, nomor WA', onChanged: (v) => setState(() => _q = v)),
            gap10,
            FilterChips<String>(
              items: [('Semua', 'Semua', null), ('Punya piutang', 'Punya piutang', nPiutang), ('Waktunya repeat', 'Waktunya repeat', null), ('Tidak aktif', 'Tidak aktif', null)],
              value: _f,
              onChanged: (v) => setState(() => _f = v),
            ),
            gap10,
            if (list.isEmpty) const EmptyState(icon: Icons.groups_outlined, title: 'Tidak ada customer', message: 'Coba kata kunci atau filter lain.'),
            if (list.isNotEmpty)
              GkList(children: [
                for (final c in list)
                  GkTile(
                    leading: Monogram(_namaTampil(c), tone: toneFor(_namaTampil(c)), small: true),
                    title: _namaTampil(c),
                    subWidget: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        [
                          '${c.semuaAlamat().length} alamat',
                          if ((c.namaBisnis ?? '').trim().isNotEmpty) c.namaCustomer,
                          if (_jedaRata(c.id) != null) 'repeat tiap ±${_jedaRata(c.id)} hari',
                        ].join(' · '),
                        style: tSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (piutang[c.id]! > 0 || repeat(c)) ...[
                        const SizedBox(height: 4),
                        Wrap(spacing: 6, runSpacing: 4, children: [
                          if (piutang[c.id]! > 0) Pill('Piutang ${rpRingkas(piutang[c.id]!)}', soft: Soft.amber),
                          if (repeat(c)) const Pill('Waktunya repeat', soft: Soft.sky),
                        ]),
                      ],
                    ]),
                    trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                    onTap: () => bukaRute(context, 'customer:${c.id}'),
                  ),
              ]),
          ],
        );
      });
}

class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen(this.id, {super.key});
  final String id;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  String _tab = 'Ringkas';

  @override
  Widget build(BuildContext context) => LiveFuture<(KebiasaanCustomer, List<SisaSablon>)>(
        load: () async => (await gk.repo.kebiasaanCustomer(widget.id), await gk.repo.sisaSablonCustomer(widget.id)),
        builder: (context, data) {
          final (kb, sisa) = data;
          final c = gk.db.store.customers[widget.id];
          if (c == null) return const Segera('Customer tidak ditemukan');
          final inv = _invoicesCustomer(c.id);
          final setahun = isoTgl(DateTime.now().subtract(const Duration(days: 365)));
          final omset = inv.where((i) => _aktif(i) && normalTanggal(i.tanggal).compareTo(setahun) >= 0).fold(0.0, (a, i) => a + i.totalAkhir);
          final piutang = _piutang(c.id);
          final jeda = _jedaRata(c.id), sejak = _hariSejak(c.id);
          final harga = gk.repo.daftarHargaKhususCustomer(c.id);
          final desain = galeriDesain(inv, [c], {for (final i in inv) i.id: gk.db.store.invoiceItems.values.where((x) => x.invoiceId == i.id).toList()});
          final dibuat = c.createdAt > 0 ? DateTime.fromMillisecondsSinceEpoch(c.createdAt) : null;
          return GkPage(
            title: _namaTampil(c),
            subtitle: dibuat == null ? c.namaCustomer : 'Customer sejak ${bulanPendek[dibuat.month - 1]} ${dibuat.year}',
            back: true,
            actions: [
              // ExcelService.exportCustomerOrderHistory Kotlin
              GkIconButton(
                icon: Icons.table_chart_outlined,
                label: 'Ekspor riwayat',
                onTap: () async {
                  final items = <String, List<InvoiceItemEntity>>{};
                  for (final x in gk.db.store.invoiceItems.values) {
                    items.putIfAbsent(x.invoiceId, () => []).add(x);
                  }
                  try {
                    await bagikanXlsx(LaporanExcel.riwayatPesanan(c, inv, items),
                        'Riwayat_${c.namaCustomer.replaceAll(RegExp('[^A-Za-z0-9]+'), '_')}_${DateTime.now().millisecondsSinceEpoch}.xlsx');
                  } catch (e) {
                    if (context.mounted) toast(context, 'Gagal export: $e');
                  }
                },
              ),
              GkIconButton(icon: Icons.edit_outlined, label: 'Ubah', onTap: () => bukaRute(context, 'customer_edit:${c.id}')),
            ],
            children: [
              GkCard(
                leafL: true,
                tone: Tone.ink,
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Omset 12 bulan', style: TextStyle(color: Color(0xFFD9D5CD), fontWeight: FontWeight.w600)),
                  Text(rp(omset), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                  Container(height: 1, color: const Color(0x38FFFFFF), margin: const EdgeInsets.fromLTRB(0, 12, 0, 10)),
                  Row(children: [
                    Expanded(child: _Angka('${inv.where(_aktif).length}', 'pesanan')),
                    Expanded(child: _Angka(rpRingkas(piutang), 'piutang')),
                    // Basket size seperti CustomerDetailScreen Kotlin; izin tanpa DP ada di Kebiasaan.
                    Expanded(child: _Angka(inv.where(_aktif).isEmpty ? '—' : rpRingkas(omset / inv.where(_aktif).length), 'rata per pesanan')),
                  ]),
                ]),
              ),
              gap10,
              Row(children: [
                Expanded(child: GkButton('WA ${c.namaCustomer.split(' ').first}', kind: BtnKind.outline, icon: Icons.chat_outlined, onTap: () => bukaWa(context, c.phone))),
                const SizedBox(width: 10),
                Expanded(child: GkButton('Invoice', icon: Icons.add_rounded, onTap: () => bukaRute(context, 'invoice_untuk:${c.id}'))),
              ]),
              gap14,
              UnderlineTabs<String>(items: const [('Ringkas', 'Ringkas'), ('Pesanan', 'Pesanan'), ('Harga', 'Harga khusus')], value: _tab, onChanged: (v) => setState(() => _tab = v)),
              gap10,
              if (_tab == 'Ringkas') ...[
                SectionHeader('Kebiasaan', trailing: Text('otomatis', style: tSmall)),
                GkCard(
                  child: Column(children: [
                    if (kb.barang.isNotEmpty) KV('Produk favorit', gk.db.store.products[kb.barang.first]?.namaBarang ?? kb.barang.first),
                    if ((kb.printSablon ?? '').isNotEmpty) KV('Sablon', [kb.printSablon, if ((kb.warnaSablon ?? '').isNotEmpty) kb.warnaSablon].join(' · ')),
                    KV('Pembayaran', c.bolehTanpaDp ? 'Boleh tanpa DP' : 'DP dulu'),
                    if (jeda != null) KV('Repeat', 'tiap ±$jeda hari'),
                    if (jeda != null && sejak != null) KV('Pesan lagi kira-kira', tgl(DateTime.now().add(Duration(days: (jeda - sejak).clamp(0, 365))))),
                    if (kb.barang.isEmpty && jeda == null) Text('Belum cukup riwayat pesanan.', style: tMuted),
                  ]),
                ),
                if (sisa.isNotEmpty) ...[
                  const SectionHeader('Sisa sablon'),
                  GkList(children: [
                    for (final x in sisa)
                      GkTile(
                        leading: const IconBox(Icons.layers_rounded, soft: Soft.amber),
                        title: x.namaBarang,
                        sub: 'Dipakai otomatis di pesanan berikutnya',
                        trailing: Text('${angka(x.qty)} pcs', style: tB),
                      ),
                  ]),
                ],
                if (desain.isNotEmpty) ...[
                  const SectionHeader('Desain / logo'),
                  GkList(children: [
                    for (final dz in desain)
                      GkTile(
                        leading: const IconBox(Icons.image_outlined, soft: Soft.sky),
                        title: dz.ringkasanBarang.isEmpty ? 'Logo' : dz.ringkasanBarang,
                        subWidget: Row(children: [DocNumber(dz.nomorInvoice), Text(' · ${tglDari(normalTanggal(dz.tanggal))}', style: tSmall)]),
                        onTap: () => bukaRute(context, 'order:${dz.invoiceId}'),
                      ),
                  ]),
                ],
                SectionHeader('Alamat kirim', action: 'Alamat', onAction: () => _tambahAlamat(context, c)),
                GkList(children: [
                  for (final (i, a) in c.semuaAlamat().indexed)
                    GkTile(
                      leading: const IconBox(Icons.location_on_outlined, soft: Soft.gray),
                      title: a,
                      trailing: i == 0 ? const Pill('utama', soft: Soft.gray) : null,
                    ),
                  if (c.semuaAlamat().isEmpty) const GkTile(title: 'Belum ada alamat'),
                ]),
                if ((c.lokasi ?? '').isNotEmpty || (c.phone ?? '').isNotEmpty) ...[
                  const SectionHeader('Kontak'),
                  GkCard(child: Column(children: [
                    KV('PIC', c.namaCustomer),
                    if ((c.phone ?? '').isNotEmpty) KV('WhatsApp', c.phone!),
                    if ((c.lokasi ?? '').isNotEmpty) KV('Kota', c.lokasi!),
                    if ((c.jenisUsaha ?? '').isNotEmpty) KV('Jenis usaha', c.jenisUsaha!),
                    if (terminDariNama(c.terminDefault) case final t?) KV('Default pembayaran', t.label),
                    if ((c.marketing ?? '').isNotEmpty) KV('Marketing', c.marketing!),
                    if ((c.email ?? '').isNotEmpty) KV('Email', c.email!),
                    if ((c.npwp ?? '').isNotEmpty) KV('NPWP', c.npwp!),
                  ])),
                ],
                OrangKontakSection(bacaOrangKontak(c.kontakLain), (l) => gk.repo.saveCustomer(c.copyWith(kontakLain: tulisOrangKontak(l)))),
                TugasSection(refTipe: refCustomer, refId: c.id),
                const SectionHeader('Riwayat perubahan'),
                RiwayatDokumen([c.id]),
              ],
              if (_tab == 'Pesanan') ...[
                if (inv.isEmpty) const EmptyState(icon: Icons.receipt_long_outlined, title: 'Belum ada pesanan', message: 'Buat invoice pertama dari tombol di atas.'),
                for (final i in inv.take(50)) ...[KartuInvoice(i), gap10],
              ],
              if (_tab == 'Harga') ...[
                GkButton('Atur HPP & harga customer ini', kind: BtnKind.outline, small: true, icon: Icons.calculate_outlined, wide: true, onTap: () => bukaRute(context, 'hpp_untuk:${c.id}')),
                gap10,
                if (harga.isEmpty) GkCard(child: Text('Belum ada harga khusus. Harga khusus tersimpan otomatis saat invoice disetujui.', style: tMuted)),
                if (harga.isNotEmpty)
                  GkList(children: [
                    for (final h in harga)
                      GkTile(
                        title: gk.db.store.products[h.kodeBarang]?.namaBarang ?? h.kodeBarang,
                        subWidget: CodeTag(h.kodeBarang),
                        trailing: Text(rp(h.hargaKhusus), style: tB),
                      ),
                  ]),
              ],
            ],
          );
        },
      );

  Future<void> _tambahAlamat(BuildContext context, CustomerEntity c) {
    final a = TextEditingController();
    return showGkSheet<void>(
      context,
      title: 'Tambah alamat kirim',
      builder: (context) => Column(children: [
        GkField(label: 'Alamat (cabang, jalan, kota)', controller: a, lines: 3, autofocus: true),
        TombolWilayah(alamat: a),
        const SizedBox(height: 16),
        GkButton('Simpan', wide: true, onTap: () async {
          if (a.text.trim().isEmpty) return;
          final ok = await gk.act(context, (r) async {
            await r.addCustomerAddress(c.id, a.text.trim());
            return true;
          }, done: 'Alamat ditambah');
          if (ok == true && context.mounted) Navigator.pop(context);
        }),
      ]),
    );
  }
}

class _Angka extends StatelessWidget {
  const _Angka(this.v, this.l);
  final String v, l;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(l, style: const TextStyle(color: Color(0xFFD9D5CD), fontSize: 12)),
      ]);
}

class CustomerFormScreen extends StatefulWidget {
  const CustomerFormScreen({super.key, this.id, this.dariProspek});
  final String? id;
  final ProspekEntity? dariProspek;

  @override
  State<CustomerFormScreen> createState() => _CustomerFormScreenState();
}

class _CustomerFormScreenState extends State<CustomerFormScreen> {
  late final CustomerEntity? _lama = widget.id == null ? null : gk.db.store.customers[widget.id];
  late final _usaha = TextEditingController(text: _lama?.namaBisnis ?? widget.dariProspek?.nama);
  late final _pic = TextEditingController(text: _lama?.namaCustomer);
  late final _wa = TextEditingController(text: _lama?.phone ?? widget.dariProspek?.wa);
  late final _kota = TextEditingController(text: _lama?.lokasi ?? widget.dariProspek?.lokasi);
  late final _alamat = TextEditingController(text: _lama?.alamat);
  late final _email = TextEditingController(text: _lama?.email);
  late final _npwp = TextEditingController(text: _lama?.npwp);
  final _cabang = TextEditingController();
  late bool _tanpaDp = _lama?.bolehTanpaDp ?? false;
  late String? _jenis = _lama?.jenisUsaha;
  late final _jenisLain = TextEditingController(text: _jenis != null && !jenisUsahaPilihan.contains(_jenis) ? _jenis : null);
  late Termin? _termin = terminDariNama(_lama?.terminDefault);
  late String? _marketing = _lama?.marketing;
  bool _busy = false;

  @override
  Widget build(BuildContext context) => GkPage(
        title: _lama == null ? 'Customer baru' : 'Ubah customer',
        subtitle: 'Wajib: nama & WA',
        back: true,
        // Bertumpuk dan selebar layar: bersebelahan, salah satu label selalu terpotong di HP.
        bottom: StickyBar(children: [
          if (_lama == null) GkButton('Simpan & buat invoice', wide: true, busy: _busy, onTap: () => _simpan(true)),
          GkButton('Simpan', kind: BtnKind.outline, wide: true, busy: _busy, onTap: () => _simpan(false)),
        ]),
        children: [
          // Pemilih kontak HP tidak ada di versi web.
          if (_lama == null && !kIsWeb) ...[
            gap10,
            GkList(children: [
              GkTile(
                leading: const IconBox(Icons.contacts_rounded, soft: Soft.sky),
                title: 'Ambil dari kontak HP',
                sub: 'Isi nama & nomor otomatis',
                trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                onTap: _dariKontak,
              ),
            ]),
          ],
          const SectionHeader('Usaha'),
          GkCard(
            child: Column(children: [
              GkField(label: 'Nama usaha *', controller: _usaha),
              gap10,
              Two(GkField(label: 'PIC', controller: _pic), GkField(label: 'WhatsApp *', controller: _wa, keyboard: TextInputType.phone)),
              gap10,
              GkField(label: 'Kota / area', controller: _kota),
              gap10,
              Two(GkField(label: 'Email', controller: _email, keyboard: TextInputType.emailAddress), GkField(label: 'NPWP (faktur pajak)', controller: _npwp)),
              const Note('Nomor WA wajib untuk kirim invoice & pengingat.'),
              gap10,
              const _Label('Jenis usaha'),
              SizedBox(width: double.infinity, child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final j in [...jenisUsahaPilihan, 'Lainnya'])
                  ChoiceTag(j, selected: j == 'Lainnya' ? (_jenis != null && !jenisUsahaPilihan.contains(_jenis)) : _jenis == j,
                      onTap: () => setState(() => _jenis = _jenis == j ? null : (j == 'Lainnya' ? _jenisLain.text : j))),
              ])),
              if (_jenis != null && !jenisUsahaPilihan.contains(_jenis)) ...[gap10, GkField(label: 'Jenis usaha lain', controller: _jenisLain)],
            ]),
          ),
          SectionHeader(_lama == null ? 'Cabang pertama' : 'Alamat kirim utama'),
          GkCard(
            child: Column(children: [
              if (_lama == null) ...[GkField(label: 'Nama cabang (opsional)', controller: _cabang, hint: 'mis. Pamulang'), gap10],
              GkField(label: 'Alamat kirim', controller: _alamat, lines: 3),
              TombolWilayah(alamat: _alamat, kota: _kota),
              if (_lama == null) const Note('Cabang lain bisa ditambah dari detail customer → Alamat.'),
            ]),
          ),
          const SectionHeader('Pembayaran'),
          GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const _Label('Default pembayaran (terisi otomatis di invoice)'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in Termin.values) ChoiceTag(t.label, selected: _termin == t, onTap: () => setState(() => _termin = _termin == t ? null : t)),
              ]),
              if (namaMarketing().isNotEmpty) ...[
                gap14,
                const _Label('Marketing (fee otomatis saat invoice lunas)'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final m in <String?>[null, ...namaMarketing()])
                    ChoiceTag(m ?? 'Tanpa marketing', selected: _marketing == m, onTap: () => setState(() => _marketing = m)),
                ]),
              ],
              gkDivider,
              SwitchRow(title: 'Boleh tanpa DP', sub: 'Pesanan langsung diproses tanpa menunggu DP', value: _tanpaDp, onChanged: (v) => setState(() => _tanpaDp = v), owner: true),
            ]),
          ),
        ],
      );

  /// Pemilih kontak bawaan HP (tanpa izin baca semua kontak).
  Future<void> _dariKontak() async {
    try {
      final k = await FlutterNativeContactPicker().selectPhoneNumber();
      if (k == null || !mounted) return;
      setState(() {
        if ((k.fullName ?? '').trim().isNotEmpty) {
          _pic.text = k.fullName!.trim();
          if (_usaha.text.trim().isEmpty) _usaha.text = k.fullName!.trim();
        }
        final no = k.selectedPhoneNumber ?? k.phoneNumbers?.firstOrNull;
        if (no != null) _wa.text = no;
      });
    } catch (e) {
      if (mounted) toast(context, 'Kontak tidak bisa dibuka: $e');
    }
  }

  Future<void> _simpan(bool lanjutInvoice) async {
    final usaha = _usaha.text.trim(), pic = _pic.text.trim();
    if (usaha.isEmpty && pic.isEmpty) return toast(context, 'Isi nama usaha.');
    if (_wa.text.trim().isEmpty) return toast(context, 'Isi nomor WA.');
    if (_tanpaDp != (_lama?.bolehTanpaDp ?? false) && !gk.isOwner) {
      return toast(context, 'Izin tanpa DP hanya bisa diubah Owner.');
    }
    setState(() => _busy = true);
    final c = CustomerEntity(
      id: _lama?.id ?? 'CUST-${DateTime.now().millisecondsSinceEpoch}',
      namaCustomer: pic.isEmpty ? usaha : pic,
      namaBisnis: usaha.isEmpty ? null : usaha,
      phone: _wa.text.trim(),
      // Alamat tetap satu teks (sama dengan Kotlin); nama cabang ditulis di depannya.
      alamat: _cabang.text.trim().isEmpty ? _alamat.text.trim() : '${_cabang.text.trim()} — ${_alamat.text.trim()}',
      lokasi: _kota.text.trim().isEmpty ? null : _kota.text.trim(),
      alamatLain: _lama?.alamatLain,
      bolehTanpaDp: _tanpaDp,
      batasKredit: _lama?.batasKredit ?? 0, // kolom lama, tidak dipakai lagi (batas kredit dihapus owner 2026-10-20)
      createdAt: _lama?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
      jenisUsaha: _jenis == null ? null : (jenisUsahaPilihan.contains(_jenis) ? _jenis : (_jenisLain.text.trim().isEmpty ? null : _jenisLain.text.trim())),
      terminDefault: _termin?.name,
      marketing: _marketing,
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      npwp: _npwp.text.trim().isEmpty ? null : _npwp.text.trim(),
      kontakLain: _lama?.kontakLain,
    );
    final ok = await gk.act(context, (r) async {
      await r.saveCustomer(c);
      final p = widget.dariProspek;
      if (p != null) await r.simpanProspek(p.copyWith(tahap: 'Deal', customerId: c.id));
      return true;
    }, done: 'Customer disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok != true) return;
    if (lanjutInvoice) {
      Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => halamanRuteId['invoice_untuk']!(c.id)));
    } else {
      Navigator.pop(context);
    }
  }
}

// ───────────────────────── Prospek ─────────────────────────

class ProspekScreen extends StatefulWidget {
  const ProspekScreen({super.key});

  @override
  State<ProspekScreen> createState() => _ProspekScreenState();
}

class _ProspekScreenState extends State<ProspekScreen> {
  late String _tahap = TAHAP_PROSPEK.firstWhere((t) => gk.db.store.prospeks.values.any((p) => p.tahap == t), orElse: () => 'Baru');

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.prospeks.values.toList();
        final hari = isoTgl(DateTime.now());
        final aktif = semua.where((p) => p.tahap != 'Deal' && p.tahap != 'Batal').toList();
        final hariIni = aktif.where((p) => (p.followUp ?? '').isNotEmpty && normalTanggal(p.followUp!).compareTo(hari) <= 0).length;
        final list = semua.where((p) => p.tahap == _tahap).toList()..sort((a, b) => (a.followUp ?? '9').compareTo(b.followUp ?? '9'));
        final batas = DateTime.now().subtract(const Duration(days: 90)).millisecondsSinceEpoch;
        final baru90 = semua.where((p) => p.createdAt >= batas).toList();
        final jadi90 = baru90.where((p) => p.tahap == 'Deal').length;
        return GkPage(
          title: 'Prospek',
          subtitle: '${aktif.length} prospek aktif',
          back: true,
          actions: [GkIconButton(icon: Icons.add_rounded, label: 'Prospek baru', onTap: () => _form(context, null))],
          children: [
            FilterChips<String>(
              items: [for (final t in TAHAP_PROSPEK) (t, t, semua.where((p) => p.tahap == t).length)],
              value: _tahap,
              onChanged: (v) => setState(() => _tahap = v),
            ),
            if (hariIni > 0) ...[gap10, GkBanner(icon: Icons.event_rounded, soft: Soft.amber, text: '$hariIni follow-up jatuh hari ini')],
            gap10,
            if (list.isEmpty) EmptyState(icon: Icons.campaign_outlined, title: 'Kosong', message: 'Tidak ada prospek di tahap $_tahap.'),
            for (final p in list) ...[_KartuProspek(p, onEdit: () => _form(context, p)), gap10],
            const SectionHeader('Konversi 90 hari'),
            GkCard(
              child: Row(children: [
                GkRing(value: baru90.isEmpty ? 0 : jadi90 / baru90.length, size: 64, center: Text(baru90.isEmpty ? '0%' : '${(jadi90 / baru90.length * 100).round()}%', style: tB)),
                const SizedBox(width: 14),
                Expanded(child: Text('$jadi90 dari ${baru90.length} prospek jadi customer', style: tB)),
              ]),
            ),
          ],
        );
      });

  Future<void> _form(BuildContext context, ProspekEntity? lama) {
    final nama = TextEditingController(text: lama?.nama), wa = TextEditingController(text: lama?.wa), lokasi = TextEditingController(text: lama?.lokasi);
    final minat = TextEditingController(text: lama?.produkMinat), catatan = TextEditingController(text: lama?.catatan);
    var sumber = lama?.sumber ?? 'WA';
    var follow = lama?.followUp;
    return showGkSheet<void>(
      context,
      title: lama == null ? 'Prospek baru' : 'Ubah prospek',
      builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Nama usaha *', controller: nama, white: true, autofocus: lama == null),
            gap10,
            Two(GkField(label: 'WhatsApp', controller: wa, keyboard: TextInputType.phone, white: true), GkField(label: 'Lokasi', controller: lokasi, white: true)),
            gap10,
            GkField(label: 'Minat (produk, jumlah)', controller: minat, white: true),
            Padding(padding: EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text('Sumber', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600))),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final s in const ['WA', 'Instagram', 'Referensi', 'Datang langsung', 'Lainnya']) ChoiceTag(s, selected: sumber == s, onTap: () => set(() => sumber = s))]),
            gap10,
            GkField(
              label: 'Follow-up',
              key: ValueKey(follow),
              initial: follow == null ? '' : tglDari(follow),
              readOnly: true,
              white: true,
              icon: Icons.event_outlined,
              onTap: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 30)), lastDate: DateTime.now().add(const Duration(days: 365)), initialDate: parseTgl(follow) ?? DateTime.now());
                if (d != null) set(() => follow = isoTgl(d));
              },
            ),
            gap10,
            GkField(label: 'Catatan', controller: catatan, white: true, lines: 2),
            const SizedBox(height: 16),
            Row(children: [
              if (lama != null) ...[
                Expanded(
                  flex: 10,
                  child: GkButton('Hapus', kind: BtnKind.text, onTap: () async {
                    if (!await confirmDialog(context, title: 'Hapus prospek?', message: lama.nama, yes: 'Hapus', danger: true)) return;
                    if (!context.mounted) return;
                    final ok = await gk.act(context, (r) async {
                      await r.hapusProspek(lama);
                      return true;
                    }, done: 'Dihapus');
                    if (ok == true && context.mounted) Navigator.pop(context);
                  }),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: 14,
                child: GkButton('Simpan', onTap: () async {
                  if (nama.text.trim().isEmpty) return toast(context, 'Isi nama.');
                  String? isi(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
                  final now = DateTime.now().millisecondsSinceEpoch;
                  final p = (lama ?? ProspekEntity(id: 'PRS-$now', nama: '', createdAt: now)).copyWith(
                    nama: nama.text.trim(),
                    wa: isi(wa),
                    lokasi: isi(lokasi),
                    produkMinat: isi(minat),
                    catatan: isi(catatan),
                    sumber: sumber,
                    followUp: follow,
                  );
                  final ok = await gk.act(context, (r) async {
                    await r.simpanProspek(p);
                    return true;
                  }, done: 'Prospek disimpan');
                  if (ok == true && context.mounted) Navigator.pop(context);
                }),
              ),
            ]),
          ])),
    );
  }
}

class _KartuProspek extends StatelessWidget {
  const _KartuProspek(this.p, {required this.onEdit});
  final ProspekEntity p;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final i = TAHAP_PROSPEK.indexOf(p.tahap);
    final berikut = i >= 0 && i < TAHAP_PROSPEK.indexOf('Deal') - 1 ? TAHAP_PROSPEK[i + 1] : null;
    final hari = isoTgl(DateTime.now());
    final fu = (p.followUp ?? '').isEmpty ? null : normalTanggal(p.followUp!);
    return GkCard(
      leaf: true,
      onTap: onEdit,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Monogram(p.nama, tone: toneFor(p.nama), small: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.nama, style: tB),
              Text([if ((p.lokasi ?? '').isNotEmpty) p.lokasi!, 'dari ${p.sumber}'].join(' · '), style: tSmall),
            ]),
          ),
          if (fu != null) Pill(fu == hari ? 'Hari ini' : tglDari(fu), soft: fu.compareTo(hari) <= 0 ? Soft.amber : Soft.gray),
        ]),
        if ((p.produkMinat ?? '').isNotEmpty || (p.catatan ?? '').isNotEmpty) ...[
          gap10,
          if ((p.produkMinat ?? '').isNotEmpty) KV('Minat', p.produkMinat!),
          if ((p.catatan ?? '').isNotEmpty) Text(p.catatan!, style: tMuted),
        ],
        if (p.tahap != 'Deal' && p.tahap != 'Batal') ...[
          gap10,
          Row(children: [
            Expanded(flex: 8, child: GkButton('WA', kind: BtnKind.outline, small: true, icon: Icons.chat_outlined, onTap: () => bukaWa(context, p.wa))),
            const SizedBox(width: 8),
            if (berikut != null)
              Expanded(
                flex: 13,
                child: GkButton('Geser ke $berikut', kind: BtnKind.tonal, small: true, onTap: () => gk.act(context, (r) async {
                      await r.simpanProspek(p.copyWith(tahap: berikut));
                      return true;
                    })),
              )
            else
              Expanded(
                flex: 13,
                child: GkButton('Jadi customer', small: true, icon: Icons.person_add_alt_1_rounded, onTap: () {
                  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CustomerFormScreen(dariProspek: p)));
                }),
              ),
          ]),
        ],
        if (p.customerId != null) ...[
          gap10,
          GkButton('Lihat customer', kind: BtnKind.text, small: true, onTap: () => bukaRute(context, 'customer:${p.customerId}')),
        ],
      ]),
    );
  }
}

// ───────────────────────── Supplier ─────────────────────────

String _jenisSupplier(SupplierEntity s) => s.isMarketing ? 'Marketing' : (s.tarifSablonPerPcs > 0 ? 'Jasa sablon' : 'Barang');

double _hutangSupplier(SupplierEntity s) =>
    gk.db.store.hutangPiutangs.values.where((h) => h.tipe == 'HUTANG' && h.status == 'Belum Lunas' && h.pihak == s.nama).fold(0.0, (a, h) => a + h.nominal);

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  String _q = '', _f = 'Semua';

  @override
  Widget build(BuildContext context) => Live(builder: (context) {
        final semua = gk.db.store.suppliers.values.toList()..sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));
        final hutang = {for (final s in semua) s.id: _hutangSupplier(s)};
        final total = hutang.values.fold(0.0, (a, b) => a + b);
        final q = _q.toLowerCase();
        final list = semua.where((s) => (_f == 'Semua' || _jenisSupplier(s) == _f) && (q.isEmpty || '${s.nama} ${s.pic ?? ''} ${s.catatan ?? ''}'.toLowerCase().contains(q))).toList();
        return GkPage(
          title: 'Supplier',
          subtitle: '${semua.length} supplier · hutang ${rpRingkas(total)}',
          back: true,
          actions: [GkIconButton(icon: Icons.swap_horiz_rounded, label: 'Hutang Piutang', onTap: () => bukaRute(context, 'hutang_piutang'))],
          bottom: StickyBar(children: [GkButton('Tambah supplier', icon: Icons.add_business_rounded, wide: true, onTap: () => bukaRute(context, 'supplier_baru'))]),
          children: [
            GkSearch(hint: 'Cari supplier', onChanged: (v) => setState(() => _q = v)),
            gap10,
            FilterChips<String>(items: [for (final j in const ['Semua', 'Barang', 'Jasa sablon', 'Marketing']) (j, j, null)], value: _f, onChanged: (v) => setState(() => _f = v)),
            gap10,
            if (_f == 'Marketing' && list.isNotEmpty) ...[
              GkCard(
                leaf: true,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    const IconBox(Icons.picture_as_pdf_rounded, soft: Soft.red),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Surat Penunjukan Marketing', style: tB),
                          Text('${list.length} personel marketing terdaftar · 1 halaman per orang', style: tSmall),
                        ],
                      ),
                    ),
                    GkButton(
                      'Cetak Semua',
                      icon: Icons.print_rounded,
                      small: true,
                      kind: BtnKind.tonal,
                      onTap: () {
                        final agents = list.map((m) => MarketingAgentData(
                          id: m.id,
                          nama: m.nama,
                          alamat: m.alamat.isEmpty ? 'Padang, Sumatera Barat' : m.alamat,
                          noHp: m.kontak ?? '-',
                          wilayah: (m.catatan != null && m.catatan!.trim().isNotEmpty) ? m.catatan! : 'SUMATERA BARAT',
                        )).toList();
                        PdfService.printSuratMarketingPdf(
                          daftarMarketing: agents,
                          template: SuratMarketingTemplate.load(localDb: gk.local, profile: gk.db.store.companyProfile, utama: gk.rekening.utama),
                        );
                      },
                    ),
                  ],
                ),
              ),
              gap10,
            ],
            if (list.isEmpty) const EmptyState(icon: Icons.store_outlined, title: 'Tidak ada supplier', message: 'Tambah supplier dari tombol di bawah.'),
            if (list.isNotEmpty)
              GkList(children: [
                for (final s in list)
                  GkTile(
                    leading: Monogram(s.nama, tone: toneFor(s.nama), small: true),
                    title: s.nama,
                    subWidget: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        [
                          _jenisSupplier(s),
                          if (s.tarifSablonPerPcs > 0) '${rp(s.tarifSablonPerPcs)}/cup',
                          s.terminHari > 0 ? 'tempo ${s.terminHari}' : 'COD',
                        ].join(' · '),
                        style: tSmall,
                      ),
                      if (hutang[s.id]! > 0) ...[const SizedBox(height: 4), Pill('Hutang ${rpRingkas(hutang[s.id]!)}', soft: Soft.red)],
                    ]),
                    trailing: Icon(Icons.chevron_right_rounded, color: GK.hint),
                    onTap: () => bukaRute(context, 'supplier:${s.id}'),
                  ),
              ]),
          ],
        );
      });
}

class SupplierDetailScreen extends StatelessWidget {
  const SupplierDetailScreen(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => LiveFuture<VendorSummary?>(
      load: () async => gk.db.store.suppliers[id] == null ? null : gk.repo.getVendorSummary(gk.db.store.suppliers[id]!),
      builder: (context, ringkas) {
        final s = gk.db.store.suppliers[id];
        if (s == null) return const Segera('Supplier tidak ditemukan');
        final setahun = isoTgl(DateTime.now().subtract(const Duration(days: 365)));
        final po = gk.db.store.purchaseOrders.values.where((p) => p.supplierId == s.id || p.supplierId == s.nama).toList()
          ..sort((a, b) => normalTanggal(b.tanggalPesan).compareTo(normalTanggal(a.tanggalPesan)));
        final beli = po.where((p) => p.status != 'Batal' && normalTanggal(p.tanggalPesan).compareTo(setahun) >= 0).fold(0.0, (a, p) => a + p.totalHarga);
        final hutang = _hutangSupplier(s);
        return GkPage(
          title: s.nama,
          subtitle: _jenisSupplier(s),
          back: true,
          actions: [GkIconButton(icon: Icons.edit_outlined, label: 'Ubah', onTap: () => bukaRute(context, 'supplier_edit:${s.id}'))],
          children: [
            GkCard(
              leafL: true,
              tone: Tone.ink,
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Pembelian 12 bulan', style: TextStyle(color: Color(0xFFD9D5CD), fontWeight: FontWeight.w600)),
                Text(rp(beli), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                Container(height: 1, color: const Color(0x38FFFFFF), margin: const EdgeInsets.fromLTRB(0, 12, 0, 10)),
                Row(children: [Expanded(child: _Angka('${po.length}', 'PO')), Expanded(child: _Angka(rpRingkas(hutang), 'hutang'))]),
              ]),
            ),
            gap10,
            Row(children: [
              Expanded(child: GkButton('WA ${(s.pic ?? s.nama).split(' ').first}', kind: BtnKind.outline, icon: Icons.chat_outlined, onTap: () => bukaWa(context, s.kontak))),
              if (_jenisSupplier(s) == 'Barang') ...[
                const SizedBox(width: 10),
                Expanded(child: GkButton('PO baru', icon: Icons.add_rounded, onTap: () => bukaRute(context, 'po_untuk:${s.id}'))),
              ],
            ]),
            const SectionHeader('Kontak & legal'),
            GkList(children: [
              GkTile(leading: const IconBox(Icons.person_outline_rounded, soft: Soft.gray), title: s.pic ?? '—', sub: 'PIC · ${s.kontak ?? '-'}'),
              GkTile(leading: const IconBox(Icons.location_on_outlined, soft: Soft.gray), title: s.alamat.isEmpty ? '—' : s.alamat),
              if ((s.npwp ?? '').isNotEmpty) GkTile(leading: const IconBox(Icons.badge_outlined, soft: Soft.gray), title: 'NPWP', sub: s.npwp),
              if ((s.rekening ?? '').isNotEmpty) GkTile(leading: const IconBox(Icons.account_balance_outlined, soft: Soft.gray), title: s.rekening!),
              if ((s.email ?? '').isNotEmpty) GkTile(leading: const IconBox(Icons.mail_outline_rounded, soft: Soft.gray), title: s.email!),
            ]),
            OrangKontakSection(bacaOrangKontak(s.kontakLain), (l) => gk.repo.saveSupplier(s.copyWith(kontakLain: tulisOrangKontak(l)))),
            if (s.isMarketing) ...[
              const SectionHeader('Surat Penunjukan Marketing', trailing: OwnerTag()),
              GkCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Surat Tugas Resmi Marketing Wilayah', style: tB),
                    const SizedBox(height: 4),
                    Text(
                      'Format resmi penunjukan marketing (wilayah ${s.catatan?.trim().isNotEmpty == true ? s.catatan! : 'Sumatera Barat'}) '
                      'dengan 4 ruang lingkup tugas, 4 ketentuan pemesanan, dan rekening resmi pembayaran.',
                      style: tSmall,
                    ),
                    gap14,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        GkButton(
                          'Cetak Surat Penunjukan',
                          icon: Icons.print_rounded,
                          small: true,
                          onTap: () {
                            final agent = MarketingAgentData(
                              id: s.id,
                              nama: s.nama,
                              alamat: s.alamat.isEmpty ? 'Padang, Sumatera Barat' : s.alamat,
                              noHp: s.kontak ?? '-',
                              wilayah: (s.catatan != null && s.catatan!.trim().isNotEmpty) ? s.catatan! : 'SUMATERA BARAT',
                            );
                            PdfService.printSuratMarketingPdf(
                              daftarMarketing: [agent],
                              template: SuratMarketingTemplate.load(localDb: gk.local, profile: gk.db.store.companyProfile, utama: gk.rekening.utama),
                            );
                          },
                        ),
                        GkButton(
                          'Bagikan PDF',
                          icon: Icons.share_rounded,
                          kind: BtnKind.outline,
                          small: true,
                          onTap: () {
                            final agent = MarketingAgentData(
                              id: s.id,
                              nama: s.nama,
                              alamat: s.alamat.isEmpty ? 'Padang, Sumatera Barat' : s.alamat,
                              noHp: s.kontak ?? '-',
                              wilayah: (s.catatan != null && s.catatan!.trim().isNotEmpty) ? s.catatan! : 'SUMATERA BARAT',
                            );
                            PdfService.shareSuratMarketingPdf(
                              daftarMarketing: [agent],
                              template: SuratMarketingTemplate.load(localDb: gk.local, profile: gk.db.store.companyProfile, utama: gk.rekening.utama),
                            );
                          },
                        ),
                        GkButton(
                          'Ubah Template',
                          icon: Icons.tune_rounded,
                          kind: BtnKind.text,
                          small: true,
                          onTap: () => _editTemplateMarketingSheet(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              gap10,
            ],
            const SectionHeader('Aturan beli'),
            GkCard(
              child: Column(children: [
                KV('Termin', s.terminHari > 0 ? 'Tempo ${s.terminHari} hari' : 'COD / tunai'),
                if (s.tarifSablonPerPcs > 0) KV('Tarif sablon', '${rp(s.tarifSablonPerPcs)} / cup'),
                if ((s.catatan ?? '').isNotEmpty) KV('Catatan', s.catatan!),
              ]),
            ),
            SectionHeader('Penawaran harga', action: 'Tambah', onAction: () => penawaranSheet(context, s.nama)),
            () {
              final hari = isoTgl(DateTime.now());
              final l = gk.db.store.penawaranSuppliers.values.where((p) => p.supplier.trim().toLowerCase() == s.nama.trim().toLowerCase()).toList()
                ..sort((a, b) => b.berlakuSampai.compareTo(a.berlakuSampai));
              if (l.isEmpty) return GkCard(child: Text('Belum ada penawaran. Catat harga yang dikirim supplier lewat WA supaya ikut dibandingkan.', style: tMuted));
              return GkList(children: [
                for (final p in l)
                  GkTile(
                    title: gk.db.store.products[p.kodeBarang]?.namaBarang ?? p.kodeBarang,
                    sub: '${p.diskonPersen > 0 ? 'diskon ${desimal(p.diskonPersen)}% · ' : ''}${p.minQty > 0 ? 'min ${angka(p.minQty)} pcs · ' : ''}${p.leadTimeHari > 0 ? 'sampai ${p.leadTimeHari} hari · ' : ''}s/d ${tglDari(p.berlakuSampai)}',
                    onTap: () => penawaranSheet(context, s.nama, lama: p),
                    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(rp(p.hargaSetelahDiskon), style: tB),
                      if (p.diskonPersen > 0) Text('dari ${rp(p.harga)}', style: tSmall),
                      if (p.berlakuSampai.compareTo(hari) < 0) const Pill('Kedaluwarsa', soft: Soft.gray),
                    ]),
                  ),
              ]);
            }(),
            const SectionHeader('Kinerja'),
            () {
              final k = gk.repo.skorSupplier(s);
              if (k.poDiterima == 0) return GkCard(child: Text('Belum ada PO yang diterima dari supplier ini.', style: tMuted));
              return GkCard(
                child: Column(children: [
                  KV('PO diterima', '${k.poDiterima}'),
                  KV('Tepat waktu', k.tepatWaktuPersen == null ? '— (tanpa estimasi)' : '${k.tepatWaktuPersen!.round()}%'),
                  KV('Reject QC saat diterima', k.rejectPersen == null ? '—' : '${desimal(k.rejectPersen!)}%'),
                  KV('Lead time rata-rata', k.leadTimeHari == null ? '—' : '${desimal(k.leadTimeHari!)} hari'),
                ]),
              );
            }(),
            if ((ringkas?.hargaTerakhir ?? const []).isNotEmpty) ...[
              const SectionHeader('Barang & harga terakhir'),
              GkList(children: [
                for (final h in ringkas!.hargaTerakhir)
                  GkTile(
                    title: h.namaBarang,
                    subWidget: Row(children: [Flexible(child: CodeTag(h.kodeBarang)), Text(' · ${tglDari(normalTanggal(h.tanggal))}', style: tSmall)]),
                    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(rp(h.hargaTerakhir), style: tB),
                      if (h.hargaSebelumnya != null && h.hargaSebelumnya != h.hargaTerakhir)
                        Text('${h.hargaTerakhir > h.hargaSebelumnya! ? '▲' : '▼'} dari ${rp(h.hargaSebelumnya!)}',
                            style: TextStyle(fontSize: 11, color: h.hargaTerakhir > h.hargaSebelumnya! ? GK.redDeep : GK.ok)),
                    ]),
                  ),
              ]),
            ],
            if (po.isNotEmpty) ...[
              const SectionHeader('Purchase order'),
              GkList(children: [
                for (final p in po.take(30))
                  GkTile(
                    title: p.nomorPO,
                    sub: '${tglDari(normalTanggal(p.tanggalPesan))} · ${p.status}',
                    trailing: Text(rpRingkas(p.totalHarga), style: tB),
                    onTap: () => bukaRute(context, 'po:${p.id}'),
                  ),
              ]),
            ],
          ],
        );
      },
    );
}

class SupplierFormScreen extends StatefulWidget {
  const SupplierFormScreen({super.key, this.id});
  final String? id;

  @override
  State<SupplierFormScreen> createState() => _SupplierFormScreenState();
}

class _SupplierFormScreenState extends State<SupplierFormScreen> {
  late final SupplierEntity? _lama = widget.id == null ? null : gk.db.store.suppliers[widget.id];
  late final _nama = TextEditingController(text: _lama?.nama);
  late final _pic = TextEditingController(text: _lama?.pic);
  late final _wa = TextEditingController(text: _lama?.kontak);
  late final _alamat = TextEditingController(text: _lama?.alamat);
  late final _email = TextEditingController(text: _lama?.email);
  late final _npwp = TextEditingController(text: _lama?.npwp);
  late final _rek = TextEditingController(text: _lama?.rekening);
  late final _catatan = TextEditingController(text: _lama?.catatan);
  late final _tarif = TextEditingController(text: (_lama?.tarifSablonPerPcs ?? 0) > 0 ? angka(_lama!.tarifSablonPerPcs) : '');
  late int _termin = _lama?.terminHari ?? 0;
  late String _jenis = _lama == null ? 'Barang' : _jenisSupplier(_lama);
  bool _busy = false;

  @override
  Widget build(BuildContext context) => GkPage(
        title: _lama == null ? 'Tambah supplier' : 'Ubah supplier',
        subtitle: 'Bisa dilengkapi nanti',
        back: true,
        bottom: StickyBar(children: [GkButton('Simpan supplier', wide: true, busy: _busy, onTap: _simpan)]),
        children: [
          const SectionHeader('Jenis'),
          SegmentedTabs<String>(items: const [('Barang', 'Barang'), ('Jasa sablon', 'Jasa sablon'), ('Marketing', 'Marketing')], value: _jenis, onChanged: (v) => setState(() => _jenis = v)),
          const SectionHeader('Identitas'),
          GkCard(
            child: Column(children: [
              GkField(label: 'Nama *', controller: _nama),
              gap10,
              Two(GkField(label: 'PIC', controller: _pic), GkField(label: 'WhatsApp', controller: _wa, keyboard: TextInputType.phone)),
              gap10,
              GkField(label: 'Alamat', controller: _alamat, lines: 2),
              TombolWilayah(alamat: _alamat),
              gap10,
              GkField(label: 'Email', controller: _email, keyboard: TextInputType.emailAddress),
              gap10,
              GkField(label: 'NPWP', controller: _npwp),
              gap10,
              GkField(label: 'Rekening (bank, nomor, a.n.)', controller: _rek),
            ]),
          ),
          const SectionHeader('Aturan'),
          GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_jenis == 'Barang') ...[
                Text('Termin', style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, children: [for (final (v, l) in const [(0, 'COD'), (14, 'Tempo 14'), (30, 'Tempo 30'), (45, 'Tempo 45')]) ChoiceTag(l, selected: _termin == v, onTap: () => setState(() => _termin = v))]),
              ],
              if (_jenis == 'Jasa sablon') GkField(label: 'Tarif per cup', controller: _tarif, prefix: 'Rp ', keyboard: TextInputType.number, help: 'Dipakai untuk hutang jasa sablon saat tugas selesai'),
              if (_jenis == 'Marketing') const Note('Fee marketing dicatat sebagai hutang saat invoice lunas.'),
              gap10,
              GkField(label: 'Catatan (kategori, lead time, minimal order)', controller: _catatan, lines: 2),
            ]),
          ),
        ],
      );

  Future<void> _simpan() async {
    if (_nama.text.trim().isEmpty) return toast(context, 'Isi nama supplier.');
    if (_jenis == 'Jasa sablon' && parseAngka(_tarif.text) <= 0) return toast(context, 'Isi tarif per cup.');
    String? isi(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    setState(() => _busy = true);
    final s = SupplierEntity(
      id: _lama?.id ?? 'SUP-${DateTime.now().millisecondsSinceEpoch}',
      nama: _nama.text.trim(),
      kontak: isi(_wa),
      alamat: _alamat.text.trim(),
      pic: isi(_pic),
      npwp: isi(_npwp),
      rekening: isi(_rek),
      terminHari: _jenis == 'Barang' ? _termin : 0,
      catatan: isi(_catatan),
      tarifSablonPerPcs: _jenis == 'Jasa sablon' ? parseAngka(_tarif.text).toDouble() : 0,
      isMarketing: _jenis == 'Marketing',
      createdAt: _lama?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
      email: isi(_email),
      kontakLain: _lama?.kontakLain,
    );
    final ok = await gk.act(context, (r) async {
      await r.saveSupplier(s);
      return true;
    }, done: 'Supplier disimpan');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok == true) Navigator.pop(context);
  }
}

/// Pilihan jenis usaha customer (Industry di Odoo), untuk laporan omzet per jenis usaha.
const jenisUsahaPilihan = ['Kedai kopi', 'Resto & kafe', 'Minuman (boba, jus, teh)', 'Bakery & dessert', 'Katering', 'Reseller kemasan'];

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        // Selebar kartu supaya rata kiri dengan pilihan di bawahnya.
        width: double.infinity,
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
      );
}

/// Catat / ubah penawaran harga supplier (Odoo: vendor pricelist).
Future<void> penawaranSheet(BuildContext context, String supplier, {PenawaranSupplierEntity? lama}) {
  String? kode = lama?.kodeBarang;
  final cari = TextEditingController();
  final harga = TextEditingController(text: lama == null ? '' : angka(lama.harga));
  final diskon = TextEditingController(text: (lama?.diskonPersen ?? 0) > 0 ? desimal(lama!.diskonPersen) : '');
  final minQty = TextEditingController(text: lama == null || lama.minQty == 0 ? '' : angka(lama.minQty));
  final catatan = TextEditingController(text: lama?.catatan);
  final lead = TextEditingController(text: (lama?.leadTimeHari ?? 0) > 0 ? '${lama!.leadTimeHari}' : '');
  var sampai = lama == null ? DateTime.now().add(const Duration(days: 30)) : (DateTime.tryParse(lama.berlakuSampai) ?? DateTime.now());
  return showGkSheet<void>(
    context,
    title: lama == null ? 'Penawaran harga baru' : 'Ubah penawaran',
    trailing: Text(supplier, style: tSmall),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final q = cari.text.trim().toLowerCase();
      final barang = gk.db.store.products.values
          .where((p) => !p.isArchived && (q.isEmpty || '${p.namaBarang} ${p.kodeBarang}'.toLowerCase().contains(q)))
          .take(8)
          .toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (kode == null) ...[
          GkField(label: 'Cari barang', controller: cari, white: true, autofocus: true, onChanged: (_) => set(() {})),
          gap10,
          GkList(children: [
            for (final p in barang) GkTile(title: p.namaBarang, sub: p.kodeBarang, onTap: () => set(() => kode = p.kodeBarang)),
          ]),
        ] else ...[
          GkTile(
            title: gk.db.store.products[kode]?.namaBarang ?? kode!,
            sub: kode,
            trailing: lama == null ? GkButton('Ganti', kind: BtnKind.text, small: true, onTap: () => set(() => kode = null)) : null,
          ),
          gap10,
          Two(
            GkField(label: 'Harga / pcs', controller: harga, white: true, prefix: 'Rp ', keyboard: TextInputType.number),
            GkField(label: 'Diskon %', controller: diskon, white: true, suffix: '%', keyboard: TextInputType.number),
          ),
          gap10,
          GkField(label: 'Minimal qty (opsional)', controller: minQty, white: true, keyboard: TextInputType.number),
          gap10,
          GkTile(
            title: 'Berlaku sampai',
            trailing: Text(tglHari(sampai), style: tB),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: sampai, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 730)));
              if (d != null) set(() => sampai = d);
            },
          ),
          gap10,
          GkField(label: 'Lead time: barang sampai berapa hari sejak PO (opsional)', controller: lead, white: true, keyboard: TextInputType.number, suffix: 'hari'),
          gap10,
          GkField(label: 'Catatan (opsional)', controller: catatan, white: true),
          const SizedBox(height: 16),
          GkButton('Simpan penawaran', wide: true, onTap: () async {
            final ok = await gk.act(context, (r) async {
              await r.simpanPenawaran(PenawaranSupplierEntity(
                id: lama?.id ?? 'PNW-${DateTime.now().millisecondsSinceEpoch}',
                supplier: supplier,
                kodeBarang: kode!,
                harga: parseAngka(harga.text).toDouble(),
                diskonPersen: double.tryParse(diskon.text.replaceAll(',', '.').trim()) ?? 0.0,
                minQty: parseAngka(minQty.text),
                berlakuSampai: isoTgl(sampai),
                catatan: catatan.text.trim().isEmpty ? null : catatan.text.trim(),
                tanggal: lama?.tanggal ?? isoTgl(DateTime.now()),
                leadTimeHari: parseAngka(lead.text),
              ));
              return true;
            }, done: 'Penawaran disimpan');
            if (ok == true && context.mounted) Navigator.pop(context);
          }),
          if (lama != null) ...[
            gap10,
            GkButton('Hapus penawaran', kind: BtnKind.text, icon: Icons.delete_outline_rounded, wide: true, onTap: () async {
              final ok = await gk.act(context, (r) async {
                await r.hapusPenawaran(lama.id);
                return true;
              }, done: 'Penawaran dihapus');
              if (ok == true && context.mounted) Navigator.pop(context);
            }),
          ],
        ],
      ]);
    }),
  );
}


/// Orang kontak tambahan (Odoo: Contacts & Addresses): owner, purchasing, keuangan, gudang; tiap orang bisa di-WA.
class OrangKontakSection extends StatelessWidget {
  const OrangKontakSection(this.daftar, this.simpan, {super.key});
  final List<OrangKontak> daftar;
  final Future<void> Function(List<OrangKontak>) simpan;

  static const _jabatan = ['Owner', 'Purchasing', 'Keuangan', 'Gudang', 'Barista / outlet'];

  Future<void> _ubah(BuildContext context, int? i) async {
    final lama = i == null ? null : daftar[i];
    final nama = TextEditingController(text: lama?.nama), wa = TextEditingController(text: lama?.wa), email = TextEditingController(text: lama?.email);
    final jabatan = TextEditingController(text: lama?.jabatan);
    await showGkSheet<void>(
      context,
      title: i == null ? 'Tambah orang kontak' : 'Ubah orang kontak',
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GkField(label: 'Nama', controller: nama, white: true, autofocus: i == null),
            gap10,
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final j in _jabatan) ChoiceTag(j, selected: jabatan.text == j, onTap: () => set(() => jabatan.text = j)),
            ]),
            gap10,
            GkField(label: 'Jabatan', controller: jabatan, white: true, onChanged: (_) => set(() {})),
            gap10,
            Two(GkField(label: 'WhatsApp', controller: wa, keyboard: TextInputType.phone, white: true),
                GkField(label: 'Email', controller: email, keyboard: TextInputType.emailAddress, white: true)),
            const SizedBox(height: 16),
            GkButton('Simpan', wide: true, onTap: () async {
              if (nama.text.trim().isEmpty) return;
              final baru = (nama: nama.text.trim(), jabatan: jabatan.text.trim(), wa: wa.text.trim(), email: email.text.trim());
              final l = [...daftar];
              i == null ? l.add(baru) : l[i] = baru;
              final ok = await gk.act(ctx, (_) async {
                await simpan(l);
                return true;
              }, done: 'Orang kontak disimpan');
              if (ok == true && ctx.mounted) Navigator.pop(ctx);
            }),
            if (i != null)
              GkButton('Hapus', kind: BtnKind.text, wide: true, onTap: () async {
                final ok = await gk.act(ctx, (_) async {
                  await simpan([...daftar]..removeAt(i));
                  return true;
                }, done: 'Orang kontak dihapus');
                if (ok == true && ctx.mounted) Navigator.pop(ctx);
              }),
          ])),
    );
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader('Orang kontak', action: 'Tambah', onAction: () => _ubah(context, null)),
        if (daftar.isEmpty)
          GkCard(child: Text('Simpan owner, purchasing, keuangan, dll. supaya jelas harus menghubungi siapa.', style: tMuted))
        else
          GkList(children: [
            for (var i = 0; i < daftar.length; i++)
              GkTile(
                leading: const IconBox(Icons.person_outline_rounded, soft: Soft.gray),
                title: daftar[i].nama,
                sub: [daftar[i].jabatan, daftar[i].wa, daftar[i].email].where((x) => x.isNotEmpty).join(' · '),
                trailing: daftar[i].wa.isEmpty ? null : IconButton(icon: const Icon(Icons.chat_outlined), tooltip: 'WhatsApp', onPressed: () => bukaWa(context, daftar[i].wa)),
                onTap: () => _ubah(context, i),
              ),
          ]),
      ]);
}

void _editTemplateMarketingSheet(BuildContext context) {
  final current = SuratMarketingTemplate.load(localDb: gk.local, profile: gk.db.store.companyProfile, utama: gk.rekening.utama);
  final penandatanganCtrl = TextEditingController(text: current.namaPenandatangan);
  final jabatanCtrl = TextEditingController(text: current.jabatanPenandatangan);
  final alamatUsahaCtrl = TextEditingController(text: current.alamatUsaha);
  final bankCtrl = TextEditingController(text: current.bankName);
  final rekCtrl = TextEditingController(text: current.accountNumber);
  final anCtrl = TextEditingController(text: current.accountHolder);
  final kotaCtrl = TextEditingController(text: current.kotaSurat);

  showGkSheet<void>(
    context,
    title: 'Template Surat Marketing',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Pengaturan format resmi surat penunjukan marketing wilayah.', style: tSmall),
        gap10,
        Two(
          GkField(label: 'Nama penandatangan', controller: penandatanganCtrl, white: true),
          GkField(label: 'Jabatan penandatangan', controller: jabatanCtrl, white: true),
        ),
        gap10,
        GkField(label: 'Alamat usaha', controller: alamatUsahaCtrl, lines: 2, white: true),
        gap10,
        Two(
          GkField(label: 'Bank rekening resmi', controller: bankCtrl, white: true),
          GkField(label: 'Nomor rekening resmi', controller: rekCtrl, white: true),
        ),
        gap10,
        Two(
          GkField(label: 'Atas nama rekening', controller: anCtrl, white: true),
          GkField(label: 'Kota surat', controller: kotaCtrl, white: true),
        ),
        gap10,
        GkButton('Simpan Template', wide: true, onTap: () async {
          final updated = SuratMarketingTemplate(
            companyName: current.companyName,
            street: current.street,
            cityPostal: current.cityPostal,
            phone: current.phone,
            instagram: current.instagram,
            namaPenandatangan: penandatanganCtrl.text.trim(),
            jabatanPenandatangan: jabatanCtrl.text.trim(),
            alamatUsaha: alamatUsahaCtrl.text.trim(),
            bankName: bankCtrl.text.trim(),
            accountNumber: rekCtrl.text.trim(),
            accountHolder: anCtrl.text.trim(),
            ruangLingkup: current.ruangLingkup,
            ketentuan: current.ketentuan,
            kotaSurat: kotaCtrl.text.trim(),
          );
          await SuratMarketingTemplate.save(gk.local, updated);
          if (ctx.mounted) Navigator.pop(ctx);
          if (context.mounted) toast(context, 'Template surat marketing berhasil disimpan');
        }),
      ]);
    }),
  );
}
