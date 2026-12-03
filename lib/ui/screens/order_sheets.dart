// Sheet & dialog dari Detail order: catat bayar, surat jalan, ongkir, retur, batal, kirim WA.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/entities.dart';
import '../../core/helpers.dart' show METODE_KREDIT_RETUR;
import '../../core/indopack_repository.dart';
import '../../core/payment_methods.dart';
import '../../core/template_chat.dart';
import '../../core/pesan_wa.dart';
import '../app.dart';
import '../bukti.dart';
import '../data.dart';
import '../format.dart';
import '../kit.dart';
import '../ocr.dart';
import '../widgets/stitch_exact_components.dart' show StitchTokens;

const _labelBayar = ['DP', 'Pembayaran 2', 'Pelunasan'];

Widget _label(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
      child: Text(t, style: TextStyle(fontSize: 12, color: GK.muted, fontWeight: FontWeight.w600)),
    );

/// Pilih tanggal; mengembalikan yyyy-MM-dd.
Future<String?> pilihTanggal(BuildContext context, String awal) async {
  final d = await showDatePicker(
    context: context,
    initialDate: parseTgl(awal) ?? DateTime.now(),
    firstDate: DateTime(2023),
    lastDate: DateTime.now().add(const Duration(days: 365)),
  );
  return d == null ? null : isoTgl(d);
}

// ───────────────────────── Catat bayar ─────────────────────────

Future<void> catatBayarSheet(BuildContext context, InvoiceWithDetails d) {
  final asal = context;
  final inv = d.invoice;
  final ke = d.payments.where((p) => p.metode != METODE_KREDIT_RETUR).length;
  final rekening = gk.rekening.untuk('MASUK');
  var pilih = gk.rekening.utama ?? (rekening.isNotEmpty ? rekening.first : null);
  final jumlah = TextEditingController(text: angka(d.remainingBalance));
  var tanggal = isoTgl(DateTime.now());
  String? bukti;
  var busy = false;
  final formRequestId = '${DateTime.now().millisecondsSinceEpoch}';

  return showGkSheet<void>(
    context,
    title: 'Catat bayar',
    trailing: DocNumber(inv.nomorInvoice),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final tunai = pilih?.tunai ?? false;
      final nilai = parseAngka(jumlah.text).toDouble();
      final lebih = nilai - d.remainingBalance;
      final terakhir = ke >= 2;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (ke >= 3)
          const GkBanner(icon: Icons.block_rounded, soft: Soft.red, text: 'Sudah 3 pembayaran. Pembayaran ke-3 harus melunasi.')
        else
          SegmentedTabs<int>(
            items: [for (var i = 0; i < 3; i++) (i, i < ke ? '${_labelBayar[i]} ✓' : _labelBayar[i])],
            value: ke,
            onChanged: (_) {},
          ),
        _label('Masuk ke rekening'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in rekening)
            ChoiceTag(
              m.nama,
              selected: pilih?.id == m.id,
              icon: m.tunai ? Icons.payments_outlined : Icons.account_balance_outlined,
              onTap: () => set(() => pilih = m),
            ),
        ]),
        const SizedBox(height: 14),
        if (!tunai) ...[
          _BuktiBox(path: bukti, onTap: () async {
            final p = await ambilFotoBukti(context, judul: 'Foto bukti transfer', onFotoLokal: (lokal) async {
              // Nominal dibaca dari foto (ML Kit) hanya bila kolom jumlah masih kosong; tetap dicek pengguna.
              final ocr = await bacaBuktiTransfer(lokal);
              final n = ocr?.nominal;
              if (n != null && n > 0 && jumlah.text.trim().isEmpty && context.mounted) set(() => jumlah.text = angka(n.round()));
            });
            if (p != null) set(() => bukti = p);
          }),
          Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text('Bukti transfer wajib. Cek lagi angkanya sebelum simpan.', style: tSmall),
          ),
        ] else
          const GkBanner(icon: Icons.info_outline_rounded, soft: Soft.gray, text: 'Tunai tidak perlu bukti.'),
        const SizedBox(height: 14),
        Two(
          GkField(label: 'Jumlah', controller: jumlah, prefix: 'Rp ', keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {})),
          GkField(
            label: 'Tanggal',
            initial: tglDari(tanggal),
            key: ValueKey(tanggal),
            readOnly: true,
            white: true,
            icon: Icons.calendar_month_rounded,
            onTap: () async {
              final t = await pilihTanggal(context, tanggal);
              if (t != null) set(() => tanggal = t);
            },
          ),
        ),
        if (lebih > 0.5) ...[
          const SizedBox(height: 12),
          GkBanner(
            icon: Icons.savings_rounded,
            soft: Soft.ok,
            text: 'Lebih ${rp(lebih)} → jadi kredit ${namaCustomer(inv.customerId)} (refund atau potong pesanan berikutnya)',
          ),
        ] else if (terakhir && nilai > 0 && lebih < -0.5) ...[
          const SizedBox(height: 12),
          const GkBanner(icon: Icons.warning_rounded, soft: Soft.red, text: 'Pembayaran ke-3 harus melunasi sisa tagihan.'),
        ],
        const SizedBox(height: 18),
        Row(children: [
          Expanded(flex: 10, child: GkButton('Batal', kind: BtnKind.outline, onTap: () => Navigator.pop(context))),
          const SizedBox(width: 12),
          Expanded(
            flex: 14,
            child: GkButton(
              lebih >= -0.5 ? 'Simpan · Lunas' : 'Simpan',
              icon: Icons.check_rounded,
              busy: busy,
              onTap: busy || ke >= 3 || pilih == null || nilai <= 0
                  ? null
                  : () async {
                      set(() => busy = true);
                      final m = pilih!;
                      final ok = await gk.act(
                        context,
                        (r) async {
                          await r.recordInvoicePaymentWithProof(
                            invoiceId: inv.id,
                            jumlah: nilai,
                            tanggal: tanggal,
                            metode: m.tunai ? 'Tunai' : 'Transfer Bank ${m.nama}',
                            buktiPath: bukti,
                            sumberDana: m.nama,
                            requestId: formRequestId,
                          );
                          return true;
                        },
                        done: 'Pembayaran ${rp(nilai)} dicatat',
                      );
                      if (!context.mounted) return;
                      if (ok == true) {
                        Navigator.pop(context);
                        if (asal.mounted) await kabariCustomer(asal, inv.id, hanyaLunas: true);
                      } else {
                        set(() => busy = false);
                      }
                    },
            ),
          ),
        ]),
      ]);
    }),
  );
}

class _BuktiBox extends StatelessWidget {
  const _BuktiBox({required this.path, required this.onTap});
  final String? path;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ada = path != null && path!.trim().isNotEmpty;
    return Material(
      color: ada ? GK.okSoft : GK.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: ada ? GK.ok : const Color(0xFFA5A29C), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            if (ada) ...[
              GestureDetector(
                onTap: () => lihatFotoBukti(context, path!, judul: 'Bukti Pembayaran'),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    GambarBukti(path, width: 44, height: 44, borderRadius: 8),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.black.withAlpha(50),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 20),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
            ] else ...[
              Icon(Icons.photo_camera_outlined, color: GK.muted),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ada ? 'Bukti terlampir' : 'Foto bukti transfer',
                    style: TextStyle(fontWeight: FontWeight.w700, color: ada ? GK.ok : GK.ink),
                  ),
                  if (ada)
                    Text(
                      path!.split(RegExp(r'[\\/]')).last,
                      style: TextStyle(fontSize: 11, color: GK.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            if (ada) ...[
              GkButton('Lihat', kind: BtnKind.tonal, small: true, onTap: () => lihatFotoBukti(context, path!, judul: 'Bukti Pembayaran')),
              const SizedBox(width: 6),
            ],
            GkButton(ada ? 'Ganti' : 'Ambil', kind: ada ? BtnKind.outline : BtnKind.filled, small: true, onTap: onTap),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Kirim pesanan (surat jalan terbit) ─────────────────────────

/// Serahkan ke kurir: nama kurir + foto kurir & barang (wajib). Surat jalan terbit saat disimpan.
Future<void> suratJalanSheet(BuildContext context, InvoiceWithDetails d) {
  final asal = context;
  final sj = d.suratJalan;
  var diambil = false;
  String? foto;
  final kurir = TextEditingController(text: sj?.namaKurir ?? '');
  final kurirLama = gk.db.store.suratJalans.values
      .map((s) => s.namaKurir?.trim() ?? '')
      .where((k) => k.isNotEmpty && k != 'Diambil sendiri')
      .toSet()
      .take(6)
      .toList();
  return showGkSheet<void>(
    context,
    title: 'Kirim pesanan',
    trailing: sj == null ? DocNumber(d.invoice.nomorInvoice) : DocNumber(sj.nomorSuratJalan),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _label('Cara kirim'),
        SegmentedTabs<bool>(
          items: const [(false, 'Kurir'), (true, 'Diambil sendiri')],
          value: diambil,
          onChanged: (v) => set(() => diambil = v),
        ),
        if (!diambil) ...[
          _label('Kurir'),
          if (kurirLama.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in kurirLama) ChoiceTag(k, selected: kurir.text == k, onTap: () => set(() => kurir.text = k)),
            ]),
          const SizedBox(height: 10),
          GkField(label: 'Nama kurir', controller: kurir, white: true, onChanged: (_) => set(() {})),
        ],
        const SizedBox(height: 14),
        GkCard(
          leaf: true,
          child: Column(children: [
            for (final it in d.items) KV(it.namaBarang, '${angka(it.qty)} pcs'),
          ]),
        ),
        const SizedBox(height: 12),
        _label(diambil ? 'Foto pengambil + barang (wajib)' : 'Foto kurir + barang (wajib)'),
        if (foto == null)
          GkButton('Ambil foto', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, wide: true, onTap: () async {
            final f = await ambilFotoBukti(context, judul: 'Foto kurir & barang', folder: 'surat_jalan');
            if (f != null) set(() => foto = f);
          })
        else
          Row(children: [
            Expanded(child: GkButton('Lihat foto', kind: BtnKind.tonal, icon: Icons.zoom_in_rounded, onTap: () => lihatFotoBukti(context, foto!, judul: 'Foto kurir & barang'))),
            const SizedBox(width: 8),
            GkButton('Ganti', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, onTap: () async {
              final f = await ambilFotoBukti(context, judul: 'Foto kurir & barang', folder: 'surat_jalan');
              if (f != null) set(() => foto = f);
            }),
          ]),
        const SizedBox(height: 12),
        GkBanner(
          icon: Icons.inventory_2_outlined,
          text: 'Surat jalan terbit dan stok keluar ${angka(d.items.fold(0, (a, it) => a + it.qty))} pcs saat disimpan. Reservasi dilepas.',
        ),
        const SizedBox(height: 18),
        GkButton(
          'Kirim',
          icon: Icons.local_shipping_rounded,
          wide: true,
          onTap: (!diambil && kurir.text.trim().isEmpty) || foto == null
              ? null
              : () async {
                  final nama = diambil ? 'Diambil sendiri' : kurir.text.trim();
                  final ok = await gk.act(context, (r) async {
                    await r.kirimPesanan(invoiceId: d.invoice.id, namaKurir: nama, fotoKurir: foto!);
                    return true;
                  }, done: 'Dikirim · surat jalan terbit · stok keluar');
                  if (ok == true && context.mounted) Navigator.pop(context);
                  if (ok == true && asal.mounted) await kabariCustomer(asal, d.invoice.id);
                },
        ),
      ]);
    }),
  );
}

// ───────────────────────── Ongkir ─────────────────────────

Future<void> ongkirSheet(BuildContext context, InvoiceEntity inv) {
  final nominal = TextEditingController();
  final rekening = gk.rekening.untuk('KELUAR');
  var pilih = rekening.where((m) => m.tunai).firstOrNull ?? (rekening.isNotEmpty ? rekening.first : null);
  return showGkSheet<void>(
    context,
    title: 'Ongkir pesanan',
    builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GkField(label: 'Ongkir', controller: nominal, prefix: 'Rp ', keyboard: TextInputType.number, white: true, onChanged: (_) => set(() {})),
          _label('Dibayar dari'),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in rekening) ChoiceTag(m.nama, selected: pilih?.id == m.id, onTap: () => set(() => pilih = m)),
          ]),
          const SizedBox(height: 10),
          const Note('Ongkir masuk biaya pesanan ini (mengurangi laba pesanan) dan kas keluar.'),
          const SizedBox(height: 18),
          GkButton('Simpan', wide: true, onTap: parseAngka(nominal.text) <= 0 || pilih == null
              ? null
              : () async {
                  final ok = await gk.act(context, (r) async {
                    await r.catatOngkirPesanan(inv.id, parseAngka(nominal.text).toDouble(), pilih!.nama);
                    return true;
                  }, done: 'Ongkir dicatat');
                  if (ok == true && context.mounted) Navigator.pop(context);
                }),
        ])),
  );
}

// ───────────────────────── Retur ─────────────────────────

Future<void> returSheet(BuildContext context, InvoiceWithDetails d) {
  final body = d.items.where((i) => i.itemType != 'TUTUP').toList();
  var item = body.isNotEmpty ? body.first : d.items.first;
  var jual = 0, rusak = 0;
  var alasan = 'Sablon luntur';
  const alasanList = ['Sablon luntur', 'Retak', 'Salah ukuran', 'Salah warna', 'Lainnya'];
  return showGkSheet<void>(
    context,
    title: 'Retur',
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final total = jual + rusak;
      final nilai = total * item.hargaSatuan * (1 - d.invoice.diskonPersen / 100);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: GK.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: GK.line),
          ),
          child: Row(
            children: [
              const IconBox(Icons.assignment_return_outlined, soft: Soft.red),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.namaBarang, maxLines: 1, overflow: TextOverflow.ellipsis, style: tB),
                    const SizedBox(height: 2),
                    Text('${d.invoice.nomorInvoice} · Terkirim ${angka(item.qty)} pcs', style: tSmall),
                  ],
                ),
              ),
              Pill('RMA Aktif', soft: Soft.red),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (d.items.length > 1) ...[
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final it in d.items) ChoiceTag(it.namaBarang, selected: it.id == item.id, onTap: () => set(() => item = it)),
          ]),
          const SizedBox(height: 12),
        ],
        GkCard(
          child: Column(children: [
            Row(children: [
              const IconBox(Icons.recycling_rounded, soft: Soft.ok, size: 36, tint: true),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Bisa dijual lagi', style: tB), Text('Kembali ke stok', style: tSmall)])),
            ]),
            const SizedBox(height: 10),
            GkCounter(label: 'Jumlah (pcs)', value: jual, step: 10, max: item.qty - rusak, onChanged: (v) => set(() => jual = v)),
            Padding(padding: EdgeInsets.symmetric(vertical: 14), child: gkDivider),
            Row(children: [
              const IconBox(Icons.delete_outline_rounded, soft: Soft.red, size: 36, tint: true),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Rusak', style: tB), Text('Masuk scrap · dicatat sebagai rugi', style: tSmall)])),
            ]),
            const SizedBox(height: 10),
            GkCounter(label: 'Jumlah (pcs)', value: rusak, step: 10, max: item.qty - jual, onChanged: (v) => set(() => rusak = v)),
          ]),
        ),
        _label('Alasan'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final a in alasanList) ChoiceTag(a, selected: alasan == a, onTap: () => set(() => alasan = a)),
        ]),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: StitchTokens.stubRose,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: StitchTokens.primary.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Potong Sisa Piutang (Credit Note)', style: TextStyle(fontFamily: GK.font, fontSize: 12.5, fontWeight: FontWeight.w700, color: StitchTokens.primary)),
                    const SizedBox(height: 2),
                    Text('Bila sudah lunas, selisihnya jadi kredit customer.', style: tSmall),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(total > 0 ? '−${rp(nilai)}' : 'Rp 0', style: TextStyle(fontFamily: GK.font, fontSize: 14, fontWeight: FontWeight.w800, color: StitchTokens.primary)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        GkButton(
          'Simpan retur ${angka(total)} pcs',
          wide: true,
          onTap: total <= 0
              ? null
              : () async {
                  final now = DateTime.now();
                  final ok = await gk.act(context, (r) async {
                    for (final (q, dijual) in [(jual, true), (rusak, false)]) {
                      if (q <= 0) continue;
                      await r.saveReturBarang(ReturBarangEntity(
                        id: 'RTR-${now.millisecondsSinceEpoch}-${dijual ? 'J' : 'R'}',
                        kodeBarang: item.kodeBarang,
                        qty: q,
                        tanggal: isoTgl(now),
                        alasan: alasan,
                        invoiceIdAsal: d.invoice.id,
                        status: 'Selesai',
                        bisaDijual: dijual,
                        createdAt: now.millisecondsSinceEpoch,
                      ));
                    }
                    return true;
                  }, done: 'Retur dicatat');
                  if (ok == true && context.mounted) Navigator.pop(context);
                },
        ),
      ]);
    }),
  );
}

// ───────────────────────── Batal ─────────────────────────

Future<void> batalDialog(BuildContext context, InvoiceWithDetails d) async {
  final inv = d.invoice;
  final mulai = await gk.repo.isProduksiDimulai(inv.id);
  if (!context.mounted) return;
  var sudah = mulai;
  final body = d.items.where((i) => i.itemType != 'TUTUP').toList();
  final qty = {for (final it in body) it.kodeBarang: mulai ? it.qty : 0};
  await showDialog<void>(
    context: context,
    barrierColor: const Color(0x7A2C2C2A),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      Widget opsi(bool v, String judul, String sub) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Material(
              color: GK.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: sudah == v ? GK.red : GK.line, width: 1.5),
              ),
              child: CheckRow(title: judul, sub: sub, radio: true, value: sudah == v, onChanged: (_) => set(() => sudah = v)),
            ),
          );
      return Dialog(
        backgroundColor: GK.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const IconBox(Icons.cancel_rounded, soft: Soft.red, size: 52, radius: 16, iconSize: 28),
            const SizedBox(height: 14),
            const Text('Batalkan pesanan?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Row(children: [Flexible(child: Text('${namaCustomer(inv.customerId)} · ', style: tMuted)), DocNumber(inv.nomorInvoice)]),
            const SizedBox(height: 12),
            Text('Cup sudah disablon?', style: tB),
            opsi(false, 'Belum', 'Reservasi dilepas ke stok'),
            opsi(true, 'Sudah, sebagian / semua', 'Cup tersablon dicatat rusak (scrap) dengan modal FIFO'),
            if (sudah)
              for (final it in body)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: GkCounter(
                    label: 'Sudah disablon · ${it.namaBarang}',
                    value: qty[it.kodeBarang] ?? 0,
                    step: 100,
                    max: it.qty,
                    onChanged: (v) => set(() => qty[it.kodeBarang] = v),
                  ),
                ),
            if (d.totalPaid > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: KV('Sudah dibayar ${rp(d.totalPaid)}', 'catat refund dulu'),
              ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: GkButton('Kembali', kind: BtnKind.outline, onTap: () => Navigator.pop(context))),
              const SizedBox(width: 10),
              Expanded(
                child: GkButton('Batalkan', kind: BtnKind.ink, onTap: () async {
                  final ok = await gk.act(context, (r) async {
                    await r.cancelInvoice(inv.id, qtyDisablon: sudah ? Map.of(qty) : const {});
                    return true;
                  }, done: 'Pesanan dibatalkan');
                  if (ok == true && context.mounted) Navigator.pop(context);
                }),
              ),
            ]),
          ]),
        ),
      );
    }),
  );
}

// ───────────────────────── Kirim WA ─────────────────────────

enum _JenisWa { penawaran, ingatDp, ingatLunas, invoice, siapKirim, dikirim, terimaKasih }

String _nomorWa(String? hp) {
  var n = (hp ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  if (n.startsWith('0')) n = '62${n.substring(1)}';
  return n;
}

String _tglDmy(DateTime t) => '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';

String _templateWa(_JenisWa j, InvoiceWithDetails d, PaymentMethod? rek) {
  final inv = d.invoice;
  final nama = d.customer?.namaCustomer ?? namaCustomer(inv.customerId);
  final barang = d.items.where((i) => i.itemType != 'TUTUP').map((i) => '${i.namaBarang} × ${angka(i.qty)}').join(', ');
  final rekTeks = (rek == null || rek.nomorRekening.trim().isEmpty)
      ? null
      : 'Transfer ke ${rek.nama} ${rek.nomorRekening}${rek.atasNama.trim().isNotEmpty ? ' a.n. ${rek.atasNama}' : ''}.';
  final tersimpan = gk.repo.templateChatTersimpan;
  final adaSisa = d.remainingBalance > 0.5;
  final alamat = inv.alamatTujuan(d.customer) ?? '';
  final kurir = d.suratJalan?.namaKurir ?? '';
  return switch (j) {
    // Penawaran & pengingat pelunasan memakai teks yang sama dengan app Kotlin (pesan_wa.dart = PenawaranHarga.kt).
    _JenisWa.penawaran => PenawaranHarga.buildPesan(d, _tglDmy(DateTime.now().add(const Duration(days: PenawaranHarga.berlakuHari))), tersimpan),
    _JenisWa.ingatDp => gk.repo.chat('ingat_dp', {
        'nama': nama,
        'barang': barang,
        'dp': rp(inv.downPayment > 0 ? inv.downPayment : inv.totalAkhir / 2),
        'rekening': rekTeks,
        'nomor': inv.nomorInvoice,
      }),
    _JenisWa.ingatLunas => PengingatTagihan.pesanPengingat(
        nama,
        'pesanan ${inv.nomorInvoice}',
        d.remainingBalance,
        inv.dueDate == null ? null : isoTgl(DateTime.fromMillisecondsSinceEpoch(inv.dueDate!)),
        isoTgl(DateTime.now()),
        rek == null || rek.nomorRekening.isEmpty ? null : RekeningWa(rek.nama, rek.nomorRekening, rek.atasNama),
        tersimpan,
      ),
    _JenisWa.invoice => gk.repo.chat('invoice', {
        'nama': nama,
        'nomor': inv.nomorInvoice,
        'barang': barang,
        'total': rp(inv.totalAkhir),
        'dibayar': rp(d.totalPaid),
        'sisa': rp(d.remainingBalance),
        'rekening': rekTeks,
      }),
    // Pesan per tahap pesanan (Fase 11.3): produksi selesai, dikirim, lunas.
    _JenisWa.siapKirim => gk.repo.chat('siap_kirim', {
        'nama': nama,
        'barang': barang,
        'nomor': inv.nomorInvoice,
        'alamat': alamat.isEmpty ? null : alamat,
        'sisa': adaSisa ? rp(d.remainingBalance) : null,
        'rekening': adaSisa ? rekTeks : null,
      }),
    _JenisWa.dikirim => gk.repo.chat('dikirim', {
        'nama': nama,
        'nomor': inv.nomorInvoice,
        'kurir': kurir.isEmpty ? '' : ' via $kurir',
        'sisa': adaSisa ? rp(d.remainingBalance) : null,
        'rekening': adaSisa ? rekTeks : null,
      }),
    _JenisWa.terimaKasih => gk.repo.chat('terima_kasih', {'nama': nama, 'nomor': inv.nomorInvoice}),
  };
}

/// Sesudah dikirim / lunas: buka sheet WA dengan pesan tahap terbaru (bisa ditutup bila tidak perlu).
Future<void> kabariCustomer(BuildContext context, String invoiceId, {bool hanyaLunas = false}) async {
  final d = await gk.repo.getInvoiceWithDetails(invoiceId);
  if (d == null || !context.mounted || (d.customer?.phone ?? '').trim().isEmpty) return;
  if (hanyaLunas && d.remainingBalance > 0.5) return;
  await kirimWaSheet(context, d);
}

Future<void> kirimWaSheet(BuildContext context, InvoiceWithDetails d) {
  final t = tahapInvoice(d.invoice);
  var jenis = switch (t) {
    Tahap.draft => _JenisWa.penawaran,
    Tahap.menungguDp => _JenisWa.ingatDp,
    Tahap.siapKirim => _JenisWa.siapKirim,
    Tahap.dikirim => _JenisWa.dikirim,
    Tahap.lunas => _JenisWa.terimaKasih,
    _ => d.remainingBalance > 0.5 ? _JenisWa.ingatLunas : _JenisWa.invoice,
  };
  final rek = gk.rekening.utama;
  final pesan = TextEditingController(text: _templateWa(jenis, d, rek));
  final hp = d.customer?.phone;
  return showGkSheet<void>(
    context,
    title: 'Kirim via WA',
    trailing: Text((hp ?? '').isEmpty ? 'nomor belum ada' : hp!, style: tSmall),
    builder: (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FilterChips<_JenisWa>(
            items: const [
              (_JenisWa.penawaran, 'Penawaran', null),
              (_JenisWa.ingatDp, 'Ingatkan DP', null),
              (_JenisWa.ingatLunas, 'Ingatkan pelunasan', null),
              (_JenisWa.invoice, 'Invoice', null),
              (_JenisWa.siapKirim, 'Siap kirim', null),
              (_JenisWa.dikirim, 'Dikirim', null),
              (_JenisWa.terimaKasih, 'Terima kasih', null),
            ],
            value: jenis,
            onChanged: (j) => set(() {
              jenis = j;
              pesan.text = _templateWa(j, d, rek);
            }),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFE7DED3), borderRadius: BorderRadius.circular(18)),
            child: Container(
              margin: const EdgeInsets.only(left: 24),
              decoration: const BoxDecoration(
                color: Color(0xFFDCF8C6),
                borderRadius: BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(4), bottomLeft: Radius.circular(14), bottomRight: Radius.circular(14)),
              ),
              child: TextField(
                controller: pesan,
                maxLines: null,
                style: const TextStyle(fontSize: 14, height: 1.5),
                decoration: const InputDecoration(border: InputBorder.none, contentPadding: EdgeInsets.all(12)),
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Note('Ketuk pesan untuk ubah sebelum dikirim.', icon: Icons.edit_outlined),
          const SizedBox(height: 18),
          GkButton(
            'Buka WhatsApp',
            kind: BtnKind.ok,
            icon: Icons.chat_rounded,
            wide: true,
            onTap: () async {
              final n = _nomorWa(hp);
              final uri = Uri.parse('https://wa.me/$n?text=${Uri.encodeComponent(pesan.text)}');
              final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
              if (!ok && context.mounted) toast(context, 'WhatsApp tidak bisa dibuka.');
              if (ok && context.mounted) Navigator.pop(context);
            },
          ),
        ])),
  );
}

/// Kirim sebagian: pilih pcs per barang (maks yang sudah jadi / ada di stok). Satu invoice, surat jalan per kiriman.
Future<void> kirimSebagianSheet(BuildContext context, InvoiceWithDetails d) {
  final asal = context;
  final siap = gk.repo.qtySiapKirim(d.invoice);
  final sudah = gk.repo.qtyTerkirim(d.invoice);
  final jumlah = {for (final e in siap.entries) e.key: e.value};
  var diambil = false;
  String? foto;
  final kurir = TextEditingController();
  final kurirLama = gk.db.store.suratJalans.values
      .map((s) => s.namaKurir?.trim() ?? '')
      .where((k) => k.isNotEmpty && k != 'Diambil sendiri')
      .toSet()
      .take(6)
      .toList();
  return showGkSheet<void>(
    context,
    title: 'Kirim sebagian',
    trailing: DocNumber(d.invoice.nomorInvoice),
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final total = jumlah.values.fold(0, (a, b) => a + b);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Satu invoice, surat jalan per kiriman. Sisa tetap di pesanan ini dan bisa dikirim berikutnya.', style: tSmall),
        const SizedBox(height: 10),
        for (final it in d.items)
          if (siap[it.id] != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GkCounter(
                label: '${it.namaBarang} · siap ${angka(siap[it.id]!)} · terkirim ${angka(sudah[it.id] ?? 0)}/${angka(it.qty)}',
                value: jumlah[it.id] ?? 0,
                step: 500,
                min: 0,
                max: siap[it.id],
                white: true,
                format: angka,
                onChanged: (v) => set(() => jumlah[it.id] = v),
              ),
            ),
        _label('Cara kirim'),
        SegmentedTabs<bool>(items: const [(false, 'Kurir'), (true, 'Diambil sendiri')], value: diambil, onChanged: (v) => set(() => diambil = v)),
        if (!diambil) ...[
          _label('Kurir'),
          if (kurirLama.isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in kurirLama) ChoiceTag(k, selected: kurir.text == k, onTap: () => set(() => kurir.text = k)),
            ]),
          const SizedBox(height: 10),
          GkField(label: 'Nama kurir', controller: kurir, white: true, onChanged: (_) => set(() {})),
        ],
        const SizedBox(height: 12),
        _label(diambil ? 'Foto pengambil + barang (wajib)' : 'Foto kurir + barang (wajib)'),
        GkButton(foto == null ? 'Ambil foto' : 'Ganti foto', kind: BtnKind.outline, icon: Icons.photo_camera_outlined, wide: true, onTap: () async {
          final f = await ambilFotoBukti(context, judul: 'Foto kurir & barang', folder: 'surat_jalan');
          if (f != null) set(() => foto = f);
        }),
        const SizedBox(height: 12),
        GkBanner(icon: Icons.inventory_2_outlined, text: 'Surat jalan terbit dan stok keluar ${angka(total)} pcs. Penjualan dicatat sebesar nilai barang yang dikirim.'),
        const SizedBox(height: 18),
        GkButton(
          'Kirim ${angka(total)} pcs',
          icon: Icons.local_shipping_rounded,
          wide: true,
          onTap: total <= 0 || (!diambil && kurir.text.trim().isEmpty) || foto == null
              ? null
              : () async {
                  final nama = diambil ? 'Diambil sendiri' : kurir.text.trim();
                  final ok = await gk.act(context, (r) async {
                    await r.kirimSebagian(invoiceId: d.invoice.id, qty: jumlah, namaKurir: nama, fotoKurir: foto!);
                    return true;
                  }, done: 'Terkirim ${angka(total)} pcs · surat jalan terbit');
                  if (ok == true && context.mounted) Navigator.pop(context);
                  if (ok == true && asal.mounted) await kabariCustomer(asal, d.invoice.id);
                },
        ),
      ]);
    }),
  );
}

