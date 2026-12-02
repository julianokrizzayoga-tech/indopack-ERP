// Ekspedisi per surat jalan (Odoo: carrier di delivery order + vendor rating): bandingkan tarif Biteship dan tarif manual,
// urutkan menurut harga, kecepatan janji, dan ketepatan nyata dari riwayat sendiri; pilih -> simpan ekspedisi/ongkir/resi,
// catat bayar ongkir ke kas (biaya pesanan, akun 6100), lacak resi.
import '../../core/catat_galat.dart' show catatGalat;
import 'hpp.dart' show pilihDariDaftar;
import '../../core/template_chat.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/entities.dart';
import '../../core/indopack_repository.dart' show IndopackRepository;
import '../../core/kemas.dart';
import '../../core/ongkir.dart';
import '../../core/pdf_service.dart';
import '../app.dart';
import '../format.dart';
import '../kit.dart';
import 'kemas_sheet.dart';
import 'surat_jalan.dart' show terimaSheet;
import 'uang.dart' show nomorWa;
import 'wilayah_sheet.dart' show pilihWilayah;

Future<String?> _token() async {
  try {
    return await FirebaseAuth.instance.currentUser?.getIdToken();
  } catch (_) {
    return null;
  }
}

int get _pembagi => gk.repo.aturanUntukEkspedisi(null).pembagi;

/// Tanpa [sj]: bandingkan tarif seluruh pesanan. Dengan [sj]: tarif sesuai isi SJ, lalu pilih, simpan, bayar, lacak.
Future<void> ekspedisiSheet(BuildContext context, String invoiceId, {SuratJalanEntity? sj}) async {
  final inv = gk.db.store.invoices[invoiceId];
  if (inv == null) return;
  final customer = gk.db.store.customers[inv.customerId];
  final koli = sj == null ? koliDariBarang(gk.repo.kardusPesanan(invoiceId, pembagi: _pembagi), ditimbang: gk.repo.kodeDitimbang()) : gk.repo.koliSj(sj);
  await _tarifSheet(
    context,
    koli: koli,
    // Label sesuai isi surat jalan ini (kirim sebagian ikut benar).
    cetakLabel: sj == null
        ? null
        : () async {
            final s = gk.db.store.suratJalans[sj.id] ?? sj;
            await cetakLabelDus(
                context,
                invoice: inv,
                customer: customer,
                koli: gk.repo.koliSj(s),
                nomorSj: s.nomorSuratJalan,
                aturan: gk.repo.aturanUntukEkspedisi(s.ekspedisi),
                ongkirDibayarPenerima: s.kasOngkirId == 'CUSTOMER');
          },
    judul: sj == null ? 'Bandingkan ongkir' : 'Ekspedisi ${sj.nomorSuratJalan}',
    tujuan: kodePosDari(inv.alamatTujuan(customer) ?? customer?.alamat) ?? '',
    sj: sj,
    penerima: (
      nama: customer?.namaCustomer ?? '',
      telp: customer?.phone ?? '',
      alamat: inv.alamatTujuan(customer) ?? customer?.alamat ?? '',
      kodePos: '',
    ),
    // Penerima bisa diganti ke orang kontak customer (mis. bagian gudang) untuk kurir & WA resi.
    pilihanPenerima: [
      for (final o in bacaOrangKontak(customer?.kontakLain))
        if (o.wa.isNotEmpty) (nama: o.nama, telp: o.wa, alamat: inv.alamatTujuan(customer) ?? customer?.alamat ?? '', kodePos: ''),
    ],
    nomorInvoice: inv.nomorInvoice,
  );
}

/// Web J&T Cargo yang biasa dipakai admin (cek tarif, pesan, lacak). Disimpan di HP; diisi sekali.
Future<void> _bukaWebJntCargo(BuildContext context, String resi) async {
  var url = (gk.local.box.get('url_jtcargo') as String?) ?? '';
  if (url.isEmpty) {
    final c = TextEditingController(text: 'https://');
    final ok = await showGkSheet<bool>(
      context,
      title: 'Alamat web J&T Cargo',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Tempel alamat web J&T Cargo yang biasa dipakai (cukup sekali).', style: tSmall),
        gap10,
        GkField(label: 'Alamat web', controller: c, keyboard: TextInputType.url, white: true),
        const SizedBox(height: 16),
        GkButton('Simpan', wide: true, onTap: () => Navigator.pop(ctx, true)),
      ]),
    );
    url = c.text.trim();
    if (ok != true || !url.startsWith('http')) return;
    await gk.local.box.put('url_jtcargo', url);
  }
  if (resi.isNotEmpty) await Clipboard.setData(ClipboardData(text: resi));
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (resi.isNotEmpty && context.mounted) toast(context, 'No. resi disalin, tempel di kolom lacak');
}

/// Kalkulator tanpa pesanan: pilih barang + jumlah + kode pos tujuan, lalu bandingkan ekspedisi.
/// Cetak label dus. Koli kosong atau kegagalan cetak disampaikan ke pengguna, tidak diam saja.
Future<void> cetakLabelDus(
  BuildContext context, {
  required InvoiceEntity invoice,
  required CustomerEntity? customer,
  required List<KoliKirim> koli,
  String? nomorSj,
  AturanEkspedisi aturan = aturanBawaan,
  bool ongkirDibayarPenerima = false,
}) async {
  if (koli.isEmpty) return toast(context, 'Belum ada dus untuk dicetak. Isi kemasan barang dulu.');
  try {
    final bytes = await PdfService.labelDusPdf(
        invoice: invoice, customer: customer, koli: koli, profile: gk.db.store.companyProfile, nomorSj: nomorSj, aturan: aturan, ongkirDibayarPenerima: ongkirDibayarPenerima);
    await Printing.layoutPdf(onLayout: (_) => bytes);
  } catch (e) {
    catatGalat('cetak label dus', e);
    if (context.mounted) toast(context, 'Label gagal dicetak: $e');
  }
}

Future<void> bandingkanOngkirSheet(BuildContext context) async {
  final produk = gk.repo.getAllProducts().map(gk.repo.produkKirim).where((p) => p.dusLengkap).toList()..sort((a, b) => a.namaBarang.compareTo(b.namaBarang));
  if (produk.isEmpty) {
    toast(context, 'Isi ukuran & berat kardus di data barang dulu');
    return;
  }
  var p = produk.first;
  final qty = TextEditingController(text: '${p.uomDusToPcs}');
  final tujuan = TextEditingController();
  final lanjut = await showGkSheet<bool>(
    context,
    title: 'Hitung muatan',
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final q = parseAngka(qty.text);
      final k = q > 0 ? gk.repo.susunKoli(p, q, _pembagi) : null;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GkField(
          key: ValueKey(p.kodeBarang),
          label: 'Barang',
          initial: p.namaBarang,
          readOnly: true,
          white: true,
          icon: Icons.arrow_drop_down_rounded,
          onTap: () async {
            final v = await pilihDariDaftar(ctx, 'Pilih barang', [for (final x in produk) (x.kodeBarang, x.namaBarang)]);
            if (v != null) set(() => p = produk.firstWhere((x) => x.kodeBarang == v));
          },
        ),
        gap10,
        Row(children: [
          Expanded(child: GkField(label: 'Jumlah (pcs)', controller: qty, keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {}))),
          const SizedBox(width: 8),
          Expanded(child: GkField(label: 'Kode pos tujuan', controller: tujuan, keyboard: TextInputType.number, white: true)),
        ]),
        if (k != null) ...[
          gap10,
          GkCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              KV('Susunan', [if (k.koli > 0) '${k.koli} dus', if (k.pack > 0) '${k.pack} pack'].join(' + ')),
              KV('Berat', '${desimal(k.beratKg)} kg', strong: true),
              KV('Volume', '${(k.volumeCm3 / 1e6).toStringAsFixed(3)} m³', strong: true),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        GkButton('Bandingkan ekspedisi (opsional)', kind: BtnKind.outline, wide: true, onTap: q <= 0 ? null : () => Navigator.pop(ctx, true)),
      ]);
    }),
  );
  if (lanjut != true || !context.mounted) return;
  await _tarifSheet(context, koli: koliDariBarang([gk.repo.susunKoli(p, parseAngka(qty.text), _pembagi)], ditimbang: gk.repo.kodeDitimbang()), judul: 'Bandingkan ongkir', tujuan: tujuan.text.trim());
}

Future<void> _tarifSheet(BuildContext context,
    {required List<KoliKirim> koli,
    required String judul,
    String tujuan = '',
    SuratJalanEntity? sj,
    PihakKirim? penerima,
    List<PihakKirim> pilihanPenerima = const [],
    Future<void> Function()? cetakLabel,
    String nomorInvoice = ''}) async {
  var penerimaAktif = penerima;
  final kinerja = gk.repo.kinerjaEkspedisi();

  final asal = TextEditingController(text: kodePosDari(gk.db.store.companyProfile?.alamat) ?? (gk.local.box.get('kode_pos_asal') as String?) ?? '');
  final ke = TextEditingController(text: tujuan);
  final ekspedisi = TextEditingController(text: sj?.ekspedisi ?? '');
  final layanan = TextEditingController(text: sj?.layananEkspedisi ?? '');
  final ongkir = TextEditingController(text: (sj?.ongkir ?? 0) > 0 ? angka(sj!.ongkir!.round()) : '');
  final resi = TextEditingController(text: sj?.noResi ?? '');
  final beratResi = TextEditingController(text: (sj?.beratResi ?? 0) > 0 ? desimal(sj!.beratResi!) : '');
  // Koli & aturan berat terkini: hasil kemas surat jalan bisa diubah dari sheet ini.
  List<KoliKirim> koliKini() => sj == null ? koli : gk.repo.koliSj(gk.db.store.suratJalans[sj.id] ?? sj);
  AturanEkspedisi aturanKini() => gk.repo.aturanUntukEkspedisi(ekspedisi.text.trim().isEmpty ? sj?.ekspedisi : ekspedisi.text);
  var estimasiHari = sj?.estimasiHari;
  TarifKurir? dipilih;
  final manualNama = TextEditingController(), manualHarga = TextEditingController(), manualHari = TextEditingController();
  var bobot = BobotOngkir.values.firstWhere((b) => b.name == gk.local.box.get('bobot_ongkir'), orElse: () => BobotOngkir.seimbang);
  List<TarifKurir>? online;
  final manual = <TarifKurir>[];
  var formManual = false;
  StatusResi? lacak;
  String? galat;
  var muat = false;
  var tagihCustomer = false;
  final rekening = gk.rekening.untuk('KELUAR').map((m) => m.nama).toList();

  String kinerjaTeks(KinerjaKurir k) =>
      '${k.kirim}x kirim · rata ${desimal(k.rataHari)} hari${k.tepatWaktu == null ? '' : ' · ${(k.tepatWaktu! * 100).round()}% tepat waktu'}';

  await showGkSheet<void>(
    context,
    title: judul,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      void ubah(VoidCallback f) {
        if (ctx.mounted) set(f);
      }

      Future<void> jalankan(Future<void> Function() kerja) async {
        ubah(() {
          muat = true;
          galat = null;
        });
        try {
          await kerja();
        } catch (e) {
          ubah(() => galat = '$e'.replaceFirst('Exception: ', ''));
        } finally {
          ubah(() => muat = false);
        }
      }

      Future<void> cekTarif() async {
        final a = asal.text.trim(), t = ke.text.trim();
        if (!RegExp(r'^\d{5}$').hasMatch(a) || !RegExp(r'^\d{5}$').hasMatch(t)) {
          ubah(() => galat = 'Isi kode pos asal dan tujuan (5 angka)');
          return;
        }
        await jalankan(() async {
          await gk.local.box.put('kode_pos_asal', a);
          final r = await cekTarifOnline(asal: a, tujuan: t, items: itemBiteshipKoli(koliKini()), token: await _token());
          ubah(() => online = r);
        });
      }

      final pilihan = rangkingTarif([...?online, ...manual], kinerja, bobot);
      final kini = sj == null ? null : gk.db.store.suratJalans[sj.id] ?? sj;
      final kodeKurir = kodeKurirDari(ekspedisi.text);
      final belumBayar = kini != null && (kini.ongkir ?? 0) > 0 && (kini.kasOngkirId ?? '').isEmpty;
      final bayarDiTujuan = kini?.kasOngkirId == 'CUSTOMER';
      final pickup = kini != null && IndopackRepository.diambilSendiri(kini);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _volumetrikDuelCard(koliKini(), aturanKini()),
        gap10,
        Text('${koliKini().length} koli · berat ditagih ${tagihTotal(koliKini(), aturanKini())} kg (÷${aturanKini().pembagi})', style: tSmall),
        if (sj != null) ...[
          gap10,
          Wrap(spacing: 8, runSpacing: 8, children: [
            GkButton('Kemas (atur dus)', icon: Icons.inventory_2_outlined, kind: BtnKind.outline, small: true, onTap: () async {
              await kemasSheet(ctx, gk.db.store.suratJalans[sj.id] ?? sj);
              ubah(() {});
            }),
            GkButton('Aturan berat', icon: Icons.tune_rounded, kind: BtnKind.text, small: true, onTap: () async {
              await aturanEkspedisiSheet(ctx);
              ubah(() {});
            }),
          ]),
        ],
        if (cetakLabel != null) ...[
          gap10,
          GkButton('Cetak label dus (ukuran & berat untuk loket)', icon: Icons.label_outline_rounded, kind: BtnKind.outline, wide: true, onTap: cetakLabel),
        ],
        gap10,
        Row(children: [
          Expanded(child: GkField(label: 'Kode pos asal', controller: asal, keyboard: TextInputType.number, white: true)),
          const SizedBox(width: 8),
          Expanded(child: GkField(label: 'Kode pos tujuan', controller: ke, keyboard: TextInputType.number, white: true)),
          IconButton(
            tooltip: 'Cari kecamatan tujuan',
            icon: const Icon(Icons.search_rounded),
            onPressed: () async {
              final w = await pilihWilayah(ctx);
              if (w != null) ubah(() => ke.text = w.kodePos);
            },
          ),
        ]),
        gap10,
        GkButton('Cek tarif ekspedisi', kind: BtnKind.tonal, wide: true, busy: muat, onTap: muat ? null : cekTarif),
        if (galat != null) ...[gap10, GkBanner(icon: Icons.error_outline_rounded, soft: Soft.red, text: galat!)],
        gap10,
        Text('Prioritas', style: tSmall),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final b in BobotOngkir.values)
            ChoiceTag(b.label, selected: bobot == b, onTap: () {
              gk.local.box.put('bobot_ongkir', b.name);
              ubah(() => bobot = b);
            }),
        ]),
        if (pilihan.isNotEmpty) ...[
          gap10,
          for (final p in pilihan) ...[
            () {
              final best = p.label.contains('Rekomendasi');
              final selected = dipilih?.kurir == p.tarif.kurir && dipilih?.layanan == p.tarif.layanan;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: GK.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: (best || selected) ? const Color(0xFF065F46) : const Color(0xFFD5DCE4),
                    width: (best || selected) ? 1.8 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: best ? const Color(0x1F0D8A4E) : const Color(0x0D0F172A),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: sj == null
                      ? null
                      : () => ubah(() {
                            ekspedisi.text = p.tarif.kurir;
                            layanan.text = p.tarif.layanan;
                            ongkir.text = angka(p.tarif.harga.round());
                            estimasiHari = hariMaks(p.tarif.estimasi);
                            dipilih = p.tarif;
                          }),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: best
                                ? const [Color(0xFFD1FAE5), Color(0xFFECFDF3)]
                                : const [Color(0xFFF3F5F8), Color(0xFFFFFFFF)],
                          ),
                        ),
                        child: Row(
                          children: [
                            IconBox(
                              best ? Icons.star_rounded : Icons.local_shipping_outlined,
                              soft: best ? Soft.ok : Soft.sky,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${p.tarif.kurir} ${p.tarif.layanan}', style: tB),
                                  if (p.label.isNotEmpty)
                                    Text(
                                      p.label.join(' · '),
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: best ? const Color(0xFF065F46) : GK.muted),
                                    ),
                                ],
                              ),
                            ),
                            Text(rp(p.tarif.harga), style: tB),
                          ],
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        color: const Color(0xFFF3F5F8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Text(
                          [
                            if (p.tarif.estimasi.isNotEmpty) p.tarif.estimasi,
                            if (p.kinerja != null) kinerjaTeks(p.kinerja!) else 'belum ada riwayat',
                            if (sj != null) 'ketuk untuk pakai',
                          ].join(' · '),
                          style: tSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }(),
          ],
        ] else if (online != null) ...[
          gap10,
          Text('Tidak ada ekspedisi online untuk rute ini. Tambahkan tarif manual.', style: tSmall),
        ],
        gap10,
        if (!formManual)
          GkButton('Tambah tarif manual (J&T Cargo loket, kurir sendiri, dll.)', icon: Icons.add_rounded, kind: BtnKind.text, small: true, onTap: () => ubah(() => formManual = true))
        else ...[
          GkField(label: 'Ekspedisi & layanan', controller: manualNama, white: true),
          gap10,
          Row(children: [
            Expanded(child: GkField(label: 'Harga', controller: manualHarga, prefix: 'Rp ', keyboard: TextInputType.number, white: true)),
            const SizedBox(width: 8),
            Expanded(child: GkField(label: 'Estimasi (hari)', controller: manualHari, keyboard: TextInputType.number, white: true)),
          ]),
          gap10,
          GkButton('Masukkan ke perbandingan', kind: BtnKind.outline, wide: true, onTap: () {
            final nama = manualNama.text.trim(), harga = parseAngka(manualHarga.text);
            if (nama.isEmpty || harga <= 0) {
              ubah(() => galat = 'Isi nama ekspedisi dan harga');
              return;
            }
            final hari = parseAngka(manualHari.text);
            ubah(() {
              manual.add((kurir: nama, kode: kodeKurirDari(nama) ?? '', layanan: 'Manual', kodeLayanan: '', harga: harga.toDouble(), estimasi: hari > 0 ? '$hari hari' : ''));
              manualNama.clear();
              manualHarga.clear();
              manualHari.clear();
              formManual = false;
              galat = null;
            });
          }),
        ],
        if (pickup) ...[
          const Divider(height: 28),
          const GkBanner(icon: Icons.storefront_rounded, soft: Soft.ok, text: 'Diambil sendiri oleh customer: tanpa ongkir dan ekspedisi.'),
        ],
        if (sj != null && !pickup) ...[
          if ((kini?.kasOngkirId ?? '').isEmpty || bayarDiTujuan) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: bayarDiTujuan,
              title: const Text('Ongkir dibayar penerima saat tiba'),
              subtitle: Text('Tanpa kas keluar; label dus diberi tanda untuk ekspedisi', style: tSmall),
              onChanged: (v) async {
                await gk.repo.ongkirDibayarPenerima(sj.id, v);
                ubah(() {});
              },
            ),
            Row(children: [
              Expanded(
                child: Text(
                  () {
                    final p = gk.repo.provinsiTujuan(sj.invoiceId);
                    if (p == null) return 'Provinsi tujuan belum diketahui: pilih kecamatan di alamat customer supaya otomatis.';
                    return 'Tujuan $p · aturan: ${gk.repo.provinsiOngkirGratis(p) ? 'ongkir gratis' : 'dibayar penerima'}';
                  }(),
                  style: tSmall,
                ),
              ),
              GkButton('Aturan ongkir', kind: BtnKind.text, small: true, onTap: () async {
                await aturanOngkirSheet(ctx);
                ubah(() {});
              }),
            ]),
            gap10,
          ],
          if (penerima != null && pilihanPenerima.isNotEmpty) ...[
            Text('Penerima', style: tSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in [penerima, ...pilihanPenerima])
                ChoiceTag(p.nama, selected: penerimaAktif?.telp == p.telp && penerimaAktif?.nama == p.nama, onTap: () => ubah(() => penerimaAktif = p)),
            ]),
            gap10,
          ],
          GkField(label: 'Ekspedisi', controller: ekspedisi, white: true, onChanged: (_) => ubah(() {})),
          gap10,
          Row(children: [
            Expanded(child: GkField(label: 'Layanan', controller: layanan, white: true)),
            const SizedBox(width: 8),
            Expanded(child: GkField(label: 'Ongkir', controller: ongkir, prefix: 'Rp ', keyboard: TextInputType.number, white: true)),
          ]),
          gap10,
          GkField(label: 'No. resi', controller: resi, white: true, onChanged: (_) => ubah(() {})),
          gap10,
          GkField(label: 'Berat ditagih di resi (kg, opsional)', controller: beratResi, keyboard: TextInputType.number, white: true, onChanged: (_) => ubah(() {})),
          if ((double.tryParse(beratResi.text.trim().replaceAll(',', '.')) ?? 0) > 0) ...() {
            final r = double.parse(beratResi.text.trim().replaceAll(',', '.'));
            final kita = tagihTotal(koliKini(), aturanKini());
            final persen = kita <= 0 ? 0.0 : (r - kita) / kita * 100;
            return [
              const SizedBox(height: 6),
              Text('Label $kita kg · resi ${desimal(r)} kg · selisih ${persen >= 0 ? '+' : ''}${persen.round()}%',
                  style: TextStyle(color: persen.abs() <= 5 ? GK.ok : GK.amberMid, fontWeight: FontWeight.w700)),
            ];
          }(),
          gap10,
          GkButton('Simpan', wide: true, onTap: () async {
            if (ekspedisi.text.trim().isEmpty) {
              ubah(() => galat = 'Isi nama ekspedisi');
              return;
            }
            await gk.act(
                ctx,
                (r) => r.simpanEkspedisiSj(sj.id,
                    ekspedisi: ekspedisi.text,
                    layanan: layanan.text,
                    ongkir: parseAngka(ongkir.text).toDouble(),
                    resi: resi.text,
                    estimasiHari: estimasiHari,
                    beratResi: double.tryParse(beratResi.text.trim().replaceAll(',', '.'))),
                done: 'Ekspedisi disimpan');
            ubah(() {});
          }),
          if (dipilih != null && dipilih!.kodeLayanan.isNotEmpty && bayarDiTujuan) ...[
            gap10,
            Text('Order Biteship dibayar dari saldo kita. Untuk ongkir dibayar penerima, pesan lewat loket / web ekspedisi.', style: tSmall),
          ],
          if (dipilih != null && dipilih!.kodeLayanan.isNotEmpty && !bayarDiTujuan && (kini?.biteshipOrderId ?? '').isEmpty && penerimaAktif != null) ...[
            gap10,
            GkButton('Pesan & jemput lewat Biteship (${rp(dipilih!.harga)})', icon: Icons.local_shipping_rounded, kind: BtnKind.tonal, wide: true, busy: muat,
                onTap: muat
                    ? null
                    : () async {
                        final t = dipilih!;
                        final profil = gk.db.store.companyProfile;
                        final pengirim = (
                          nama: (profil?.namaPerusahaan ?? '').trim().isEmpty ? 'Indopack Lestari' : profil!.namaPerusahaan.trim(),
                          telp: profil?.telepon ?? '',
                          alamat: profil?.alamat ?? '',
                          kodePos: asal.text.trim(),
                        );
                        final ke2 = (nama: penerimaAktif!.nama, telp: penerimaAktif!.telp, alamat: penerimaAktif!.alamat, kodePos: ke.text.trim());
                        final kurang = [
                          if (pengirim.telp.trim().isEmpty || pengirim.alamat.trim().isEmpty) 'telepon & alamat usaha (Profil perusahaan)',
                          if (ke2.telp.trim().isEmpty || ke2.alamat.trim().isEmpty) 'telepon & alamat customer',
                          if (!RegExp(r'^\d{5}$').hasMatch(pengirim.kodePos) || !RegExp(r'^\d{5}$').hasMatch(ke2.kodePos)) 'kode pos asal & tujuan',
                        ];
                        if (kurang.isNotEmpty) {
                          ubah(() => galat = 'Lengkapi dulu: ${kurang.join(', ')}');
                          return;
                        }
                        final ya = await confirmDialog(ctx,
                            title: 'Pesan ${t.kurir} ${t.layanan}?',
                            message: 'Kurir akan dijemput ke alamat usaha. Ongkir ${rp(t.harga)} dipotong dari saldo Biteship. '
                                'Pastikan barang & label dus sudah siap.',
                            yes: 'Pesan sekarang',
                            icon: Icons.local_shipping_rounded);
                        if (!ya) return;
                        await jalankan(() async {
                          final o = await pesanBiteship(
                              asal: pengirim, tujuan: ke2, tarif: t, items: itemBiteshipKoli(koliKini()), referensi: sj.nomorSuratJalan, catatan: nomorInvoice, token: await _token());
                          await gk.repo.simpanEkspedisiSj(sj.id,
                              ekspedisi: t.kurir, layanan: t.layanan, ongkir: o.harga, resi: o.resi, estimasiHari: hariMaks(t.estimasi), biteshipOrderId: o.id);
                          ubah(() {
                            ekspedisi.text = t.kurir;
                            layanan.text = t.layanan;
                            ongkir.text = angka(o.harga.round());
                            resi.text = o.resi;
                          });
                          if (ctx.mounted) toast(ctx, o.resi.isEmpty ? 'Order dibuat, resi menyusul (cek Lacak nanti)' : 'Order dibuat · resi ${o.resi}');
                        });
                      }),
          ],
          if ((kini?.biteshipOrderId ?? '').isNotEmpty) ...[
            gap10,
            Text('Dipesan lewat Biteship · order ${kini!.biteshipOrderId}', style: tSmall),
            if ((kini.kasOngkirId ?? '').isEmpty)
              GkButton('Batalkan order Biteship', icon: Icons.cancel_outlined, kind: BtnKind.text, small: true, onTap: () async {
                final ya = await confirmDialog(ctx,
                    title: 'Batalkan order?', message: 'Hanya bisa sebelum kurir menjemput.', yes: 'Batalkan order', danger: true, icon: Icons.cancel_outlined);
                if (!ya) return;
                await jalankan(() async {
                  await batalBiteship(kini.biteshipOrderId!, token: await _token());
                  await gk.repo.simpanEkspedisiSj(sj.id, ekspedisi: ekspedisi.text, layanan: layanan.text, ongkir: 0, resi: '', biteshipOrderId: '');
                  ubah(() {
                    resi.clear();
                    ongkir.clear();
                  });
                });
              }),
          ],
          if (belumBayar) ...[
            gap10,
            GkBanner(icon: Icons.payments_outlined, soft: Soft.amber, text: 'Ongkir ${rp(kini.ongkir!)} belum dicatat.'),
            const SizedBox(height: 8),
            Text('Siapa yang menanggung?', style: tSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              ChoiceTag('Gratis (kita tanggung)', selected: !tagihCustomer, onTap: () => ubah(() => tagihCustomer = false)),
              ChoiceTag('Tagihkan ke customer', selected: tagihCustomer, onTap: () => ubah(() => tagihCustomer = true)),
            ]),
            const SizedBox(height: 8),
            Text('Kita bayar ke ekspedisi dari:', style: tSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final r in rekening)
                ChoiceTag(r, selected: false, onTap: () async {
                  await gk.act(ctx, (x) => x.bayarOngkirSj(sj.id, r, tagihCustomer: tagihCustomer),
                      done: tagihCustomer ? 'Ongkir dicatat & ditagihkan ke customer' : 'Ongkir dicatat ke kas ($r)');
                  ubah(() {});
                }),
            ]),
          ],
          if ((kini?.kasOngkirId ?? '').isNotEmpty && !bayarDiTujuan) ...[
            gap10,
            Text(
                gk.repo.ongkirDitagih(sj.id)
                        ? 'Ongkir sudah dibayar & ditagihkan ke customer (piutang)'
                        : 'Ongkir sudah dicatat di kas (gratis untuk customer)',
                style: tSmall),
          ],
          if (resi.text.trim().isNotEmpty && (penerimaAktif?.telp ?? '').isNotEmpty) ...[
            gap10,
            GkButton('Kirim resi ke customer (WA)', icon: Icons.chat_outlined, kind: BtnKind.outline, wide: true, onTap: () {
              final teks = gk.repo.chat('resi', {
                'nama': penerimaAktif!.nama,
                'nomor': nomorInvoice,
                'ekspedisi': '${ekspedisi.text.trim()} ${layanan.text.trim()}',
                'resi': resi.text.trim(),
                'catatan_ongkir': bayarDiTujuan ? 'Ongkir dibayar saat barang tiba ke petugas ekspedisi.' : null,
                'perusahaan': gk.db.store.companyProfile?.namaPerusahaan ?? 'Indopack Lestari',
              });
              launchUrl(Uri.parse('https://wa.me/${nomorWa(penerimaAktif!.telp)}?text=${Uri.encodeComponent(teks)}'), mode: LaunchMode.externalApplication);
            }),
          ],
          if (kodeKurir == 'jntcargo') ...[
            gap10,
            GkButton('Buka web J&T Cargo', icon: Icons.open_in_new_rounded, kind: BtnKind.text, small: true, onTap: () => _bukaWebJntCargo(ctx, resi.text.trim())),
          ],
          if (resi.text.trim().isNotEmpty) ...[
            gap10,
            GkButton(kodeKurir == null ? 'Lacak resi (ekspedisi tidak dikenali)' : 'Lacak resi', icon: Icons.travel_explore_rounded, kind: BtnKind.outline, wide: true, busy: muat,
                onTap: muat || kodeKurir == null
                    ? null
                    : () => jalankan(() async {
                          final r = await lacakResi(resi: resi.text.trim(), kodeKurir: kodeKurir, token: await _token());
                          ubah(() => lacak = r);
                        })),
          ],
          if (lacak != null) ...[
            gap10,
            KV('Status', lacak!.status.isEmpty ? '-' : lacak!.status, strong: true, color: lacak!.terkirim ? GK.ok : null),
            for (final h in lacak!.riwayat.take(6)) KV(h.waktu, h.catatan),
            if (lacak!.terkirim && kini?.status != 'DITERIMA') ...[
              gap10,
              GkButton('Tandai diterima', icon: Icons.check_rounded, wide: true, onTap: () {
                Navigator.pop(ctx);
                terimaSheet(context, kini!);
              }),
            ],
          ],
        ],
      ]);
    }),
  );
}

Widget _volumetrikDuelCard(List<KoliKirim> koli, AturanEkspedisi aturan) {
  final first = koli.isEmpty ? null : koli.first;
  final p = first?.p.round() ?? 0;
  final l = first?.l.round() ?? 0;
  final t = first?.t.round() ?? 0;
  final totalVolCm3 = koli.fold(0.0, (a, k) => a + volumeKoli(k));
  final totalM3 = totalVolCm3 / 1e6;
  final beratAktual = koli.fold(0.0, (a, k) => a + k.kg);
  final daratKg = totalVolCm3 / 4000.0;
  final udaraKg = totalVolCm3 / 6000.0;
  final selisihKg = daratKg - udaraKg;

  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: GK.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFD5DCE4)),
      boxShadow: const [BoxShadow(color: Color(0x0D0F172A), blurRadius: 14, offset: Offset(0, 4))],
    ),
    child: Column(
      children: [
        Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F5F8),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD5DCE4)),
              ),
              child: CustomPaint(painter: _IsometricBoxPainter()),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [
                  Row(children: [
                    Expanded(child: _dimPill('Panjang', '$p cm')),
                    const SizedBox(width: 6),
                    Expanded(child: _dimPill('Lebar', '$l cm')),
                  ]),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: _dimPill('Tinggi', '$t cm')),
                    const SizedBox(width: 6),
                    Expanded(child: _dimPill('${koli.length} Dus', '${totalM3.toStringAsFixed(2)} m³', accent: true)),
                  ]),
                ],
              ),
            ),
          ],
        ),
        gap10,
        Stack(
          alignment: Alignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDF2F4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF9B0B24), width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Kargo Darat (/4.000)', style: TextStyle(fontSize: 11, color: Color(0xFF52525B))),
                        const SizedBox(height: 2),
                        Text('${desimal(daratKg)} kg', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF9B0B24))),
                        Text('Berat Aktual: ${desimal(beratAktual)} kg', style: const TextStyle(fontSize: 11, color: Color(0xFF52525B))),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x4D2563EB)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Kargo Udara (/6.000)', style: TextStyle(fontSize: 11, color: Color(0xFF52525B))),
                        const SizedBox(height: 2),
                        Text('${desimal(udaraKg)} kg', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF2563EB))),
                        Text('Selisih -${desimal(selisihKg)} kg', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF2563EB))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF18181B),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Text('VS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ],
        ),
      ],
    ),
  );
}

Widget _dimPill(String label, String value, {bool accent = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: accent ? const Color(0xFFFDF2F4) : const Color(0xFFF3F5F8),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 10.5, color: accent ? const Color(0xFF9B0B24) : const Color(0xFF52525B))),
          Text(value, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: accent ? const Color(0xFF9B0B24) : const Color(0xFF18181B))),
        ],
      ),
    );

class _IsometricBoxPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final top = Path()
      ..moveTo(w * 0.50, h * 0.14)
      ..lineTo(w * 0.86, h * 0.32)
      ..lineTo(w * 0.50, h * 0.50)
      ..lineTo(w * 0.14, h * 0.32)
      ..close();
    final left = Path()
      ..moveTo(w * 0.14, h * 0.32)
      ..lineTo(w * 0.50, h * 0.50)
      ..lineTo(w * 0.50, h * 0.82)
      ..lineTo(w * 0.14, h * 0.64)
      ..close();
    final right = Path()
      ..moveTo(w * 0.86, h * 0.32)
      ..lineTo(w * 0.50, h * 0.50)
      ..lineTo(w * 0.50, h * 0.82)
      ..lineTo(w * 0.86, h * 0.64)
      ..close();

    final stroke = Paint()
      ..color = const Color(0xFF2563EB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(top, Paint()..color = const Color(0xFFDBEAFE));
    canvas.drawPath(left, Paint()..color = const Color(0xFFEFF6FF));
    canvas.drawPath(right, Paint()..color = const Color(0xFFBFDBFE));
    canvas.drawPath(top, stroke);
    canvas.drawPath(left, stroke);
    canvas.drawPath(right, stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
