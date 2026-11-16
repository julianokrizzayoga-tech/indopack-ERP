// Jembatan rekonsiliasi laba Master List vs Laba Rugi Jurnal (J2).
import 'dart:math' as math;

import 'akuntansi.dart';
import 'entities.dart';
import 'indopack_repository.dart';

class RekonsiliasiLabaBulanan {
  final String dari;
  final String sampai;
  final double labaMasterList;
  final double koreksiBiayaNyata;
  final double koreksiWaktuDanDiskon;
  final double selisihFakturDanLain;
  final double labaRugiJurnal;

  const RekonsiliasiLabaBulanan({
    required this.dari,
    required this.sampai,
    required this.labaMasterList,
    required this.koreksiBiayaNyata,
    required this.koreksiWaktuDanDiskon,
    required this.selisihFakturDanLain,
    required this.labaRugiJurnal,
  });

  double get totalPenyesuaian =>
      koreksiBiayaNyata + koreksiWaktuDanDiskon + selisihFakturDanLain;

  double get selisihAkhir => (labaMasterList + totalPenyesuaian) - labaRugiJurnal;
}

extension RekonsiliasiLabaExtension on IndopackRepository {
  /// Menghitung jembatan antara Laba Kotor Master List dan Laba Bersih Laba Rugi Jurnal pada periode [dari]..[sampai].
  /// Dijamin seimbang: labaMasterList + totalPenyesuaian == labaRugiJurnal (selisihAkhir == 0).
  Future<RekonsiliasiLabaBulanan> rekonsiliasiLaba(
    String dari,
    String sampai,
  ) async {
    final s = db.store;
    final produk = s.products;
    final boms = s.productBoms;
    final daftar = <InvoiceWithDetails>[];
    for (final inv in s.invoices.values) {
      if (inv.statusApproval != 'Disetujui' ||
          inv.statusPesanan.toLowerCase() == 'batal') {
        continue;
      }
      final t = normalTanggal(inv.tanggal);
      if (t.compareTo(dari) < 0 || t.compareTo(sampai) > 0) continue;
      final d = await getInvoiceWithDetails(inv.id);
      if (d != null) {
        daftar.add(InvoiceWithDetails(
          invoice: d.invoice,
          customer: d.customer,
          items: gabungTutupKeCup(d.items),
          payments: d.payments,
          suratJalan: d.suratJalan,
          totalPaid: d.totalPaid,
          remainingBalance: d.remainingBalance,
          paymentStatus: d.paymentStatus,
        ));
      }
    }

    final nyata = await biayaNyataPerBaris(daftar.map((d) => d.invoice.id));

    bool isTutup(InvoiceItemEntity i) =>
        i.itemType == 'TUTUP' ||
        i.namaBarang.toLowerCase().contains('tutup') ||
        i.namaBarang.toLowerCase().contains('lid');

    ProductEntity? produkTutup(InvoiceItemEntity itm) =>
        isTutup(itm) || itm.pairedKodeBarang == null
            ? null
            : produk[itm.pairedKodeBarang];

    double omsetMl = 0.0;
    double hppMl = 0.0;
    double diskonInvoiceMl = 0.0;

    for (final d in daftar) {
      final sub = d.items.fold<double>(0.0, (a, i) => a + i.hargaSatuan * i.qty);
      final rasioDiskon = sub > 0 ? d.invoice.diskonNominal / sub : 0.0;
      diskonInvoiceMl += d.invoice.diskonNominal;
      for (final itm in d.items) {
        final p = produk[itm.kodeBarang];
        final b = boms[itm.kodeBarang];
        final n = nyata[itm.id];
        final pt = produkTutup(itm);
        final nyataCup = n?.cup ?? (itm.hppFifoPerPcs > 0 ? itm.hppFifoPerPcs : null);
        final cup = nyataCup ??
            (itm.modalCup > 0
                ? itm.modalCup
                : (b?.modalCup ?? (p?.hargaBeli ?? 0)));
        final tt = n?.tutup ??
            (itm.modalTutup > 0 || itm.totalModalPerPcs > 0
                ? itm.modalTutup
                : (b?.modalTutup ?? (pt?.hargaBeli ?? 0)));
        final sab =
            n?.sablon ?? (itm.modalSablon > 0 ? itm.modalSablon : (b?.modalSablon ?? 0));
        final mkt =
            n?.marketing ?? (itm.feeMarketing > 0 ? itm.feeMarketing : (b?.feeMarketing ?? 0));
        final ong =
            n?.ongkir ?? (itm.ongkirKirim > 0 ? itm.ongkirKirim : (b?.ongkirEst ?? 0));
        final diskonInvoice = itm.hargaSatuan * rasioDiskon;
        final dis =
            (itm.diskonItem > 0 ? itm.diskonItem : (b?.diskon ?? 0)) + diskonInvoice;

        double beda(double? nyataV, double taksiran) =>
            nyataV == null ? 0.0 : nyataV - taksiran;
        final koreksiNyata = beda(nyataCup, itm.modalCup) +
            (n == null
                ? 0.0
                : beda(n.tutup, itm.modalTutup) +
                    beda(n.sablon, itm.modalSablon) +
                    beda(n.marketing, itm.feeMarketing) +
                    beda(n.ongkir, itm.ongkirKirim));
        final hppPcs = itm.totalModalPerPcs > 0
            ? itm.totalModalPerPcs + koreksiNyata + diskonInvoice
            : math.max(0.0, cup + tt + sab + mkt + ong + dis);

        omsetMl += itm.hargaSatuan * itm.qty;
        hppMl += hppPcs * itm.qty;
      }
    }

    final labaMasterList = omsetMl - hppMl;

    final lj = await laporanJurnal(dari, sampai);
    final labaRugiJurnal = lj?.laporan.labaBersih ?? 0.0;

    var pendapatanOrderJurnal = 0.0;
    var pendapatanLainJurnal = 0.0;
    var bebanOrderJurnal = 0.0;
    var selisihFaktur5100 = 0.0;
    var bebanOperasionalDanSusutJurnal = 0.0;

    if (lj != null) {
      for (final j in lj.jurnal) {
        final isSelisihFaktur =
            j.jurnal.referensi.startsWith('Selisih faktur') ||
            j.jurnal.keterangan.contains('Selisih faktur');
        for (final b in j.baris) {
          final gol = b.akun.isNotEmpty ? b.akun[0] : '';
          final netDebit = b.debit - b.kredit;
          final netCredit = b.kredit - b.debit;
          if (b.akun == Akun.PENJUALAN) {
            pendapatanOrderJurnal += netCredit;
          } else if (gol == '4') {
            pendapatanLainJurnal += netCredit;
          } else if (b.akun == Akun.HPP && isSelisihFaktur) {
            selisihFaktur5100 += netDebit;
          } else if (b.akun == Akun.HPP ||
              b.akun == Akun.JASA_SABLON ||
              b.akun == Akun.ONGKIR_KIRIM ||
              b.akun == Akun.FEE_MARKETING) {
            bebanOrderJurnal += netDebit;
          } else if (gol.isNotEmpty &&
              gol.codeUnitAt(0) >= '5'.codeUnitAt(0) &&
              gol.codeUnitAt(0) <= '9'.codeUnitAt(0)) {
            bebanOperasionalDanSusutJurnal += netDebit;
          }
        }
      }
    }

    final koreksiWaktuDanDiskon =
        pendapatanOrderJurnal - (omsetMl - diskonInvoiceMl);
    final koreksiBiayaNyata = (hppMl - diskonInvoiceMl) - bebanOrderJurnal;
    final selisihFakturDanLain =
        pendapatanLainJurnal - selisihFaktur5100 - bebanOperasionalDanSusutJurnal;

    return RekonsiliasiLabaBulanan(
      dari: dari,
      sampai: sampai,
      labaMasterList: labaMasterList,
      koreksiBiayaNyata: koreksiBiayaNyata,
      koreksiWaktuDanDiskon: koreksiWaktuDanDiskon,
      selisihFakturDanLain: selisihFakturDanLain,
      labaRugiJurnal: labaRugiJurnal,
    );
  }
}
